import Combine
import Foundation
import JavaScriptCore
import UIKit

/// Các file giao diện chạy trong trang web. Nằm sẵn trong app; bản mới hơn tải thẳng từ GitHub,
/// không phải cài lại app.
struct WebFiles {
    /// Tăng số này khi Swift và app.js đổi cách nói chuyện với nhau, để app cũ không tải nhầm script mới.
    static let nativeLevel = 1
    static let names = ["web.json", "duoplay.user.js", "app.js", "blocklist.json"]
    static let downloads = URL.applicationSupportDirectory.appending(path: "web", directoryHint: .isDirectory)

    struct Info: Decodable {
        let version: Int
        /// `nativeLevel` tối thiểu mà các file này cần.
        let requires: Int
    }

    let info: Info
    let core: String
    let app: String
    let blocklist: String

    init?(directory: URL) {
        func read(_ name: String) -> String? {
            try? String(contentsOf: directory.appending(path: name), encoding: .utf8)
        }
        guard let json = read("web.json"),
              let info = try? JSONDecoder().decode(Info.self, from: Data(json.utf8)),
              let core = read("duoplay.user.js"), let app = read("app.js"),
              let blocklist = read("blocklist.json") else { return nil }
        self.info = info
        self.core = core
        self.app = app
        self.blocklist = blocklist
    }

    static var bundled: WebFiles {
        guard let files = WebFiles(directory: Bundle.main.bundleURL) else {
            fatalError("Thiếu file giao diện trong app")
        }
        return files
    }

    /// Bản mới nhất đang có trên máy.
    static func current() -> WebFiles {
        let bundled = Self.bundled
        guard let downloaded = WebFiles(directory: downloads),
              downloaded.info.version > bundled.info.version,
              downloaded.info.requires <= nativeLevel else { return bundled }
        return downloaded
    }
}

/// Kiểm tra và tải bản mới từ GitHub của người dùng.
@MainActor
final class Updater: ObservableObject {
    enum Status: Equatable {
        case idle, checking, latest, webUpdated, failed(String)
    }

    struct Release: Equatable {
        let version: String
        let downloadURL: URL
    }

    static let repository = "Tranngocbao231/MUSIC"
    static let downloadPage = URL(string: "https://github.com/\(repository)/releases/latest")!

    @Published private(set) var status: Status = .idle
    /// Bản app mới, phải cài qua SideStore.
    @Published private(set) var newApp: Release?
    @Published private(set) var needsSideStore = false
    @Published private(set) var webVersion = WebFiles.current().info.version

    /// GitHub ghi số phiên bản vào file riêng khi build. Không đọc ở Info.plist vì SideStore bản mới,
    /// khi cập nhật app, chép lại Info.plist của lần cài trước.
    let appVersion: String = {
        let file = Bundle.main.url(forResource: "app-version", withExtension: "txt")
        let text = file.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return text?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }()
    var usesDownloadedFiles: Bool { webVersion > WebFiles.bundled.info.version }

    /// Trả về true nếu vừa tải được giao diện mới.
    @discardableResult
    func check() async -> Bool {
        guard status != .checking else { return false }
        status = .checking
        needsSideStore = false
        do {
            let hasNewFiles = try await downloadWebFiles()
            newApp = try await findNewApp()
            status = hasNewFiles ? .webUpdated : .latest
            return hasNewFiles
        } catch {
            status = .failed(error.localizedDescription)
            return false
        }
    }

    func didApplyFiles() {
        webVersion = WebFiles.current().info.version
    }

    /// Bỏ bản đã tải và không tải lại đúng bản đó nữa; bản sau nó thì vẫn nhận.
    func removeDownloadedFiles() {
        UserDefaults.standard.set(WebFiles.current().info.version, forKey: Self.skippedKey)
        try? FileManager.default.removeItem(at: WebFiles.downloads)
        status = .idle
    }
    private static let skippedKey = "skippedWebVersion"

    /// Nhờ SideStore tải, ký và cài đè bản mới.
    func install(_ release: Release) {
        var link = URLComponents(string: "sidestore://install")!
        link.queryItems = [URLQueryItem(name: "url", value: release.downloadURL.absoluteString)]
        UIApplication.shared.open(link.url!) { [weak self] opened in
            self?.needsSideStore = !opened
        }
    }

    // MARK: Giao diện web

    private func downloadWebFiles() async throws -> Bool {
        // Lấy mọi file ở cùng một bản lưu, để không trộn file cũ với file mới.
        let commit = try await fetchText("https://api.github.com/repos/\(Self.repository)/commits/main",
                                         accept: "application/vnd.github.sha")
        let base = "https://raw.githubusercontent.com/\(Self.repository)/\(commit)/App/Resources/"

        guard let data = try await fetch(base + "web.json", optional: true) else { return false }
        let info = try JSONDecoder().decode(WebFiles.Info.self, from: data)
        let known = max(WebFiles.current().info.version, UserDefaults.standard.integer(forKey: Self.skippedKey))
        guard info.version > known, info.requires <= WebFiles.nativeLevel else { return false }

        let manager = FileManager.default
        let staging = manager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: staging) }
        for name in WebFiles.names {
            let text = try await fetchText(base + name)
            if name.hasSuffix(".js"), !Self.isValidScript(text) { throw UpdateError.brokenScript(name) }
            try Data(text.utf8).write(to: staging.appending(path: name))
        }

        try manager.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? manager.removeItem(at: WebFiles.downloads)
        try manager.moveItem(at: staging, to: WebFiles.downloads)
        return true
    }

    /// Chỉ kiểm tra cú pháp, không chạy script.
    private static func isValidScript(_ source: String) -> Bool {
        guard let context = JSContext() else { return false }
        context.setObject(source, forKeyedSubscript: "source" as NSString)
        context.evaluateScript("new Function(source)")
        return context.exception == nil
    }

    // MARK: Bản app

    /// Nguồn cài đặt mà GitHub Actions tạo cùng mỗi bản app; SideStore cũng đọc được file này.
    private struct Source: Decodable {
        struct App: Decodable {
            struct Version: Decodable {
                let version: String
                let downloadURL: URL
            }
            let versions: [Version]
        }
        let apps: [App]
    }

    private func findNewApp() async throws -> Release? {
        let address = "https://github.com/\(Self.repository)/releases/latest/download/apps.json"
        guard let data = try await fetch(address, optional: true) else { return nil } // chưa có bản phát hành nào
        guard let latest = try JSONDecoder().decode(Source.self, from: data).apps.first?.versions.first,
              latest.version.compare(appVersion, options: .numeric) == .orderedDescending else { return nil }
        return Release(version: latest.version, downloadURL: latest.downloadURL)
    }

    // MARK: Mạng

    private enum UpdateError: LocalizedError {
        case server(Int), brokenScript(String)

        var errorDescription: String? {
            switch self {
            case .server(403), .server(429): return "GitHub đang giới hạn lượt kiểm tra, thử lại sau ít phút."
            case .server(let code): return "GitHub báo lỗi \(code)."
            case .brokenScript(let name): return "Bản mới của \(name) bị lỗi nên không cài."
            }
        }
    }

    /// `optional`: trả về nil khi GitHub báo không có file đó.
    private func fetch(_ address: String, accept: String? = nil, optional: Bool = false) async throws -> Data? {
        var request = URLRequest(url: URL(string: address)!, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 20)
        if let accept { request.setValue(accept, forHTTPHeaderField: "Accept") }
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 404, optional { return nil }
        guard code == 200 else { throw UpdateError.server(code) }
        return data
    }

    private func fetchText(_ address: String, accept: String? = nil) async throws -> String {
        let data = try await fetch(address, accept: accept) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
