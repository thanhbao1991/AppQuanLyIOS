import XCTest
@testable import AppMobileIOS

final class MoiCaiAppTests: XCTestCase {
    func test_soZalo() {
        XCTAssertEqual(MoiCaiApp.soZalo("0901.234 567"), "0901234567")
        XCTAssertEqual(MoiCaiApp.soZalo("+84 901 234 567"), "0901234567")
        XCTAssertNil(MoiCaiApp.soZalo("12345"))
        XCTAssertNil(MoiCaiApp.soZalo(""))
        XCTAssertNil(MoiCaiApp.soZalo(nil))
    }

    func test_posterDongGoi_coSan() throws {
        let anh = try XCTUnwrap(PosterMoiApp.anh())
        XCTAssertEqual(anh.size.width / anh.size.height, 0.8, accuracy: 0.01)
    }
}
