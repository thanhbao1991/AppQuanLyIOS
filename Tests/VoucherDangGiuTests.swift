import XCTest
@testable import AppMobileIOS

/// GET /api/Voucher/dang-giu: đọc đúng dữ liệu máy chủ gửi; máy chủ bản cũ (404/405) báo nhẹ, không coi là danh sách trống.
final class VoucherDangGiuTests: XCTestCase {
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

    private func tai(_ ma: Int, _ json: String) async -> Result<VoucherDangGiuDto, VoucherDangGiuLoi> {
        MockURLProtocol.handler = { _ in (ma, Data(json.utf8)) }
        return await APIClient.shared.getVoucherDangGiu()
    }

    func test_docDanhSach() async throws {
        let kq = try await tai(200, """
        {"isSuccess":true,"message":null,"data":{"soKhach":1,"tongTien":70000.00,"hanDung":"2027-01-31T00:00:00","khachs":[
        {"khachHangId":"a","ten":"Lan","soDienThoai":null,"tongTien":70000.00,"vouchers":[
        {"ten":"Voucher Tích Điểm Tháng 12","soTien":40000.00},{"ten":"Voucher Top 3 Tháng 12","soTien":30000.00}]}]}}
        """).get()
        XCTAssertEqual(kq.hanNgan, "31/01")
        XCTAssertEqual(kq.khachs.first?.vouchers.map(\.soTien), [40_000, 30_000])
    }

    func test_mayChuCu_baoChuaCapNhat() async {
        for ma in [404, 405] {
            guard case .failure(.mayChuChuaCo) = await tai(ma, "") else { return XCTFail("mã \(ma)") }
        }
    }

    func test_loiKhac_baoChuaTaiDuoc() async {
        guard case .failure(.taiLoi) = await tai(500, "") else { return XCTFail("500") }
    }
}
