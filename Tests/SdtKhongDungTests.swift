import XCTest
@testable import AppMobileIOS

/// Thẻ "gọi đọc mã": 2 nút "Gọi" / "SĐT không đúng" (02/01/2027).
final class SdtKhongDungTests: XCTestCase {
    override func setUp() {
        super.setUp()
        URLProtocol.registerClass(MockURLProtocol.self)
        MockURLProtocol.reset()
        Prefs.clear()
        Prefs.token = "token-con-han"
    }

    override func tearDown() {
        URLProtocol.unregisterClass(MockURLProtocol.self)
        MockURLProtocol.reset()
        Prefs.clear()
        super.tearDown()
    }

    private func the(_ sdt: String) -> String {
        """
        {"id":"a","loai":"HeThong","tieuDe":"Khách","noiDung":null,"chiTiet":null,"soLan":1,"taoLuc":"2027-01-02T10:00:00",
        "lanCuoiLuc":"2027-01-02T10:00:00","daXuLy":false,"xuLyLuc":null,"khoaGop":"k"\(sdt)}
        """
    }

    func test_chiTheGoiDocMaMoiCoSo() throws {
        func doc(_ s: String) throws -> CanhBaoHeThong { try JSONDecoder().decode(CanhBaoHeThong.self, from: Data(the(s).utf8)) }
        XCTAssertEqual(try doc(#","sdtGoiDocMa":"0849496752""#).urlGoi?.absoluteString, "tel:0849496752")
        XCTAssertNil(try doc(#","sdtGoiDocMa":null"#).sdtGoiDocMa)
        XCTAssertNil(try doc("").sdtGoiDocMa, "máy chủ cũ chưa gửi trường này")
        XCTAssertNil(try doc(#","sdtGoiDocMa":"084***6752""#).urlGoi, "tài khoản xem thử: số bị che thì không có nút Gọi")
    }

    func test_bamSdtKhongDung_goiDungApi() async {
        var goi: [String] = []
        MockURLProtocol.handler = { r in
            goi.append("\(r.httpMethod ?? "") \(r.url?.path ?? "")")
            return (200, Data(#"{"isSuccess":true,"message":null,"data":"ok"}"#.utf8))
        }
        let kq = await APIClient.shared.baoSdtKhongDung(canhBaoId: "abc")
        XCTAssertTrue(kq.success)
        XCTAssertEqual(goi, ["POST /api/TroLy/canh-bao/abc/sdt-khong-dung"])
    }
}
