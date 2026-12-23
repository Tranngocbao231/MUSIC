import XCTest

/// Đặt widget thật lên màn hình chính rồi bấm thử các nút trên đó.
final class WidgetTests: XCTestCase {
    private let app = XCUIApplication()
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    /// Thư mục trên máy Mac để lưu ảnh chụp (biến TEST_RUNNER_OUT của xcodebuild).
    private let output = ProcessInfo.processInfo.environment["OUT"].map { URL(fileURLWithPath: $0) }

    override func setUp() {
        continueAfterFailure = false
        skipIdleWaits()
    }

    override func tearDown() {
        if testRun?.hasSucceeded == false { record("loi") }
    }

    func testWidget() {
        app.launchArguments = ["--demo"]
        app.launch()
        XCTAssert(app.staticTexts["Trang thử"].waitForExistence(timeout: 60), "App không mở được trang thử")
        sleep(4)
        record("1-app")

        XCUIDevice.shared.press(.home)
        sleep(3)
        addWidget()
        XCTAssert(home.staticTexts["Bài thử số 1"].firstMatch.waitForExistence(timeout: 30), "Widget không nhận bài")
        sleep(2)
        record("2-dang-phat")
        continueAfterFailure = true // từ đây một nút hỏng thì vẫn thử tiếp các nút sau

        press("Dừng", thenExpect: home.buttons["Phát"])
        record("3-da-dung")
        press("Phát", thenExpect: home.buttons["Dừng"])
        press("Bài tiếp theo", thenExpect: home.staticTexts["Bài thử số 2"])
        sleep(2)
        record("4-bai-tiep")

        // App bị tắt đột ngột: bấm nút thì widget phải đổi thành "mở app".
        app.terminate()
        sleep(1)
        let button = home.buttons["Dừng"].firstMatch
        guard button.exists else { return XCTFail("Không thấy nút Dừng") }
        button.tap()
        let isGone = home.buttons["Dừng"].firstMatch.waitForNonExistence(timeout: 30)
        record("5-app-da-tat")
        XCTAssert(isGone, "Widget không biết app đã tắt")
    }

    private func press(_ label: String, thenExpect element: XCUIElement) {
        let button = home.buttons[label].firstMatch
        guard button.exists else { return XCTFail("Không thấy nút \(label)") }
        button.tap()
        if !element.firstMatch.waitForExistence(timeout: 20) {
            record("bam-lai-\(label)")
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.12)
            XCTAssert(element.firstMatch.waitForExistence(timeout: 20), "Bấm \(label) không có tác dụng")
        }
        sleep(1)
    }

    // MARK: Thêm widget

    private func addWidget() {
        // iOS 18: giữ biểu tượng app rồi chọn cỡ, biểu tượng biến thành widget ngay tại chỗ.
        let icon = home.icons["DuoPlay"].firstMatch
        XCTAssert(icon.waitForExistence(timeout: 20), "Không thấy biểu tượng DuoPlay")
        icon.press(forDuration: 1.5)
        sleep(3)
        record("0-giu-bieu-tuong")
        let medium = home.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'medium' OR identifier CONTAINS[c] 'medium'")).firstMatch
        if medium.exists {
            medium.tap()
            sleep(3)
            record("0-da-doi-co")
        } else {
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65)).tap() // đóng bảng vừa mở
            sleep(2)
            addWidgetFromGallery()
        }
    }

    private func addWidgetFromGallery() {
        let edit = home.buttons["Edit"].firstMatch
        for y in [0.62, 0.72, 0.5] where !edit.exists {
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y)).press(forDuration: 1.5)
            _ = edit.waitForExistence(timeout: 5)
        }
        tap(edit)
        record("0-bam-sua")
        tap(home.buttons["Add Widget"].firstMatch)
        let search = home.searchFields.firstMatch
        tap(search)
        search.typeText("DuoPlay")
        sleep(3)
        record("0-tim-widget")
        let results = home.staticTexts.matching(identifier: "DuoPlay").allElementsBoundByIndex
            + home.cells.matching(NSPredicate(format: "label CONTAINS 'DuoPlay'")).allElementsBoundByIndex
        guard let result = results.last(where: \.isHittable) else { return XCTFail("Không tìm thấy widget DuoPlay") }
        result.tap()
        sleep(3)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
        sleep(2)
        record("0-chon-co")
        tap(home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch)
        tap(home.buttons["Done"].firstMatch)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssert(element.waitForExistence(timeout: 20), "Không thấy \(element)")
        element.tap()
        sleep(2)
    }

    // MARK: Phụ trợ

    /// XCTest chờ màn hình đứng yên sau mỗi lần chạm. Ở chế độ sửa, biểu tượng rung liên tục nên nó chờ gần
    /// nửa phút, tới lúc đó chế độ sửa đã tự đóng. Các bước ở đây đều tự chờ thứ mình cần nên bỏ đoạn chờ đó.
    private func skipIdleWaits() {
        guard let process = NSClassFromString("XCUIApplicationProcess") else { return }
        let nothing: @convention(block) (AnyObject, Bool, Bool) -> Void = { _, _, _ in }
        for name in ["waitForQuiescenceIncludingAnimationsIdle:",
                     "waitForQuiescenceIncludingAnimationsIdle:isPreEvent:"] {
            guard let method = class_getInstanceMethod(process, NSSelectorFromString(name)) else { continue }
            method_setImplementation(method, imp_implementationWithBlock(nothing))
        }
    }

    /// Lưu ảnh chụp và danh sách những gì đang có trên màn hình chính.
    private func record(_ name: String) {
        guard let output else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: output.appendingPathComponent("\(name).png"))
        try? home.debugDescription.write(to: output.appendingPathComponent("\(name).txt"),
                                         atomically: true, encoding: .utf8)
    }
}
