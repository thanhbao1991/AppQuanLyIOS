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

    func test_layMauKe_dungHet30MauMoiLap() throws {
        let ten = "MoiCaiAppTests"
        let luu = try XCTUnwrap(UserDefaults(suiteName: ten))
        luu.removePersistentDomain(forName: ten)
        defer { luu.removePersistentDomain(forName: ten) }

        XCTAssertEqual(MoiCaiAppText.mau.count, 30)
        var truoc = ""
        for _ in 0..<20 {
            let vong = (0..<30).map { _ in MoiCaiAppText.layMauKe(luu) }
            XCTAssertEqual(Set(vong).count, 30)
            XCTAssertNotEqual(vong[0], truoc) // sang vòng mới không lặp ngay mẫu vừa dùng
            XCTAssertTrue(vong.allSatisfy { $0.contains("20%") && $0.hasSuffix("\n\n👉 https://appdathang.denncoffee.com") })
            truoc = vong[29]
        }

        luu.set([99], forKey: MoiCaiAppText.khoaConLai) // số lưu ngoài khoảng (sau này bớt mẫu) → xáo lại, không văng
        XCTAssertFalse(MoiCaiAppText.layMauKe(luu).isEmpty)
    }
}
