import XCTest
@testable import AppMobileIOS

final class MoiCaiAppTests: XCTestCase {
    func test_posterDongGoi_coSan() throws {
        let anh = try XCTUnwrap(PosterMoiApp.anh())
        XCTAssertEqual(anh.size.width / anh.size.height, 0.8, accuracy: 0.01)
    }
}
