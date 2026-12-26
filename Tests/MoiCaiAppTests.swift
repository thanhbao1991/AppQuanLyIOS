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

    func test_layMauKe_xoayDu5MauRoiQuayLai() throws {
        let ten = "MoiCaiAppTests"
        let luu = try XCTUnwrap(UserDefaults(suiteName: ten))
        luu.removePersistentDomain(forName: ten)
        defer { luu.removePersistentDomain(forName: ten) }

        XCTAssertEqual(MoiCaiAppText.mau.count, 5)
        XCTAssertEqual(Set(MoiCaiAppText.mau).count, 5)
        XCTAssertEqual((0..<6).map { _ in MoiCaiAppText.layMauKe(luu) }, MoiCaiAppText.mau + [MoiCaiAppText.mau[0]])

        luu.set(99, forKey: MoiCaiAppText.khoaLuot) // lượt lưu ngoài khoảng (sau này bớt mẫu) → về mẫu đầu
        XCTAssertEqual(MoiCaiAppText.layMauKe(luu), MoiCaiAppText.mau[0])
    }
}
