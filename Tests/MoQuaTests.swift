import XCTest
import UIKit
@testable import AppMobileIOS

/// Bé mở quà (Sources/MoQua): con nào cũng đủ ảnh, tên và giọng đọc cả 5 tiếng; bốc hết túi mới lặp; câu đố luôn có đáp án.
final class MoQuaTests: XCTestCase {
    func testConNaoCungDuAnhTenVaGiongDoc() {
        XCTAssertEqual(MQDongVat.tatCa.count, 60)
        XCTAssertEqual(Set(MQDongVat.tatCa.map(\.id)).count, 60)
        for con in MQDongVat.tatCa {
            XCTAssertNotNil(UIImage(named: con.anh(that: false)), "Thiếu hình vẽ \(con.id)")
            if con.that { XCTAssertNotNil(UIImage(named: "MQT_" + con.id), "Thiếu hình thật \(con.id)") }
            for ngu in MQNgu.allCases {
                XCTAssertFalse(con.ten(ngu).isEmpty, "Thiếu tên \(ngu) \(con.id)")
                XCTAssertNotNil(Bundle.main.url(forResource: con.tiengDoc(ngu), withExtension: "m4a"), "Thiếu giọng \(con.tiengDoc(ngu))")
            }
        }
        for ngu in MQNgu.allCases {
            XCTAssertEqual(Set(MQDongVat.tatCa.map { $0.ten(ngu) }).count, 60, "Trùng tên tiếng \(ngu)")
        }
        for ten in ["MQQuaDong", "MQThan", "MQThanTruoc", "MQNap"] { XCTAssertNotNil(UIImage(named: ten), ten) }
        for ten in ["mq_nhac", "mq_mo", "mq_dung", "mq_sai"] {
            XCTAssertNotNil(Bundle.main.url(forResource: ten, withExtension: "m4a"), ten)
        }
    }

    func testBocHetTuiMoiLap_KhongRaHaiLanLien() throws {
        for that in [false, true] {
            var tui = MQTui()
            let n = MQDongVat.dung(that: that).count
            var truoc: MQDongVat?
            for _ in 0..<20 {
                var daRa = Set<String>()
                for _ in 0..<n {
                    let con = try XCTUnwrap(tui.boc(that: that))
                    XCTAssertNotEqual(con, truoc)
                    if that { XCTAssertTrue(con.that) }
                    truoc = con
                    daRa.insert(con.id)
                }
                XCTAssertEqual(daRa.count, n)
            }
        }
    }

    func testCauDo_BonConKhacNhauCoDapAn() {
        for dap in MQDongVat.tatCa where dap.that {
            let cau = MQCauDo(dap: dap, that: true)
            XCTAssertEqual(Set(cau.chon.map(\.id)).count, 4)
            XCTAssertTrue(cau.chon.contains(dap))
            XCTAssertTrue(cau.chon.allSatisfy(\.that))
        }
    }
}
