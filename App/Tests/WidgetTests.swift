import XCTest

/// Đặt widget thật lên màn hình chính rồi bấm thử các nút trên đó.
final class WidgetTests: XCTestCase {
    private let app = XCUIApplication()
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    /// Thư mục trên máy Mac để lưu ảnh chụp (biến TEST_RUNNER_OUT của xcodebuild).
    private let output = ProcessInfo.processInfo.environment["OUT"].map { URL(fileURLWithPath: $0) }

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        guard testRun?.hasSucceeded == false, let output else { return }
        shoot("loi")
        try? home.debugDescription.write(to: output.appendingPathComponent("man-hinh-chinh.txt"),
                                         atomically: true, encoding: .utf8)
    }

    func testWidget() {
        app.launchArguments = ["--demo"]
        app.launch()
        sleep(8)
        shoot("1-app")

        XCUIDevice.shared.press(.home)
        addWidget()
        XCTAssert(home.staticTexts["Bài thử số 1"].firstMatch.waitForExistence(timeout: 20), "Widget không nhận bài")
        sleep(2)
        shoot("2-dang-phat")

        press("Dừng", thenExpect: home.buttons["Phát"])
        shoot("3-da-dung")
        press("Phát", thenExpect: home.buttons["Dừng"])
        press("Bài tiếp theo", thenExpect: home.staticTexts["Bài thử số 2"])
        sleep(2)
        shoot("4-bai-tiep")

        // App bị tắt đột ngột: bấm nút thì widget phải đổi thành "mở app".
        app.terminate()
        home.buttons["Dừng"].firstMatch.tap()
        let isGone = home.buttons["Dừng"].firstMatch.waitForNonExistence(withTimeout: 30)
        shoot("5-app-da-tat")
        XCTAssert(isGone, "Widget không biết app đã tắt")
    }

    private func press(_ label: String, thenExpect element: XCUIElement) {
        home.buttons[label].firstMatch.tap()
        XCTAssert(element.firstMatch.waitForExistence(timeout: 20), "Bấm \(label) không có tác dụng")
    }

    private func addWidget() {
        let edit = home.buttons["Edit"].firstMatch
        for y in [0.62, 0.72, 0.5] where !edit.exists {
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).press(forDuration: 1.5)
            _ = edit.waitForExistence(timeout: 5)
        }
        tap(edit)
        tap(home.buttons["Add Widget"].firstMatch)
        let search = home.searchFields.firstMatch
        tap(search)
        search.typeText("DuoPlay")
        sleep(3)
        shoot("0-tim-widget")
        let results = home.staticTexts.matching(identifier: "DuoPlay").allElementsBoundByIndex
            + home.cells.matching(NSPredicate(format: "label CONTAINS 'DuoPlay'")).allElementsBoundByIndex
        guard let result = results.last(where: \.isHittable) else { return XCTFail("Không tìm thấy widget DuoPlay") }
        result.tap()
        sleep(3)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
        sleep(2)
        shoot("0-chon-co")
        tap(home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch)
        tap(home.buttons["Done"].firstMatch)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssert(element.waitForExistence(timeout: 20), "Không thấy \(element)")
        element.tap()
    }

    private func shoot(_ name: String) {
        guard let output else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: output.appendingPathComponent("\(name).png"))
    }
}
