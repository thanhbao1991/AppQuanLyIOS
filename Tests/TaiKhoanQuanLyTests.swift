import XCTest
@testable import AppMobileIOS

/// Màn Quản lý tài khoản (16/12/2026): nhóm phiên đăng nhập đúng tài khoản (kể cả backend cũ chưa trả TaiKhoanId), máy
/// này lên đầu rồi tới máy hoạt động gần nhất, đọc giờ backend theo UTC.
final class TaiKhoanQuanLyTests: XCTestCase {
    private func taiKhoan(_ id: String, _ ten: String) -> TaiKhoanDto {
        TaiKhoanDto(id: id, tenDangNhap: ten, tenHienThi: nil, isActive: true, vaiTro: "NhanVien")
    }

    private func phien(_ id: String, taiKhoanId: String?, ten: String?, mayNay: Bool = false,
                       hoatDong: String? = nil) -> PhienDangNhapDto {
        PhienDangNhapDto(id: id, thietBi: "May \(id)", nenTang: "iOS", tenTaiKhoan: ten,
                         ngayTao: "2026-12-14T01:00:00", hetHan: "2027-03-14T01:00:00",
                         laThietBiHienTai: mayNay, taiKhoanId: taiKhoanId, lanCuoiHoatDong: hoatDong)
    }

    func testNhomTheoTaiKhoanId_KhongLanTaiKhoanKhac() {
        let ds = [phien("1", taiKhoanId: "A-1", ten: "admin"),
                  phien("2", taiKhoanId: "b-2", ten: "ty"),
                  phien("3", taiKhoanId: "a-1", ten: "admin")]
        let kq = TaiKhoanQuanLyStore.phien(cua: taiKhoan("a-1", "admin"), trong: ds)
        XCTAssertEqual(kq.map(\.id).sorted(), ["1", "3"])
    }

    func testBackendCuChuaCoTaiKhoanId_KhopTheoTenDangNhap() {
        let ds = [phien("1", taiKhoanId: nil, ten: "Admin"), phien("2", taiKhoanId: nil, ten: "ty")]
        let kq = TaiKhoanQuanLyStore.phien(cua: taiKhoan("x", "admin"), trong: ds)
        XCTAssertEqual(kq.map(\.id), ["1"])
    }

    func testMayNayLenDau_RoiMayHoatDongGanNhat() {
        let ds = [phien("cu", taiKhoanId: "a", ten: "admin", hoatDong: "2026-12-15T02:00:00"),
                  phien("moi", taiKhoanId: "a", ten: "admin", hoatDong: "2026-12-16T02:00:00.5"),
                  phien("nay", taiKhoanId: "a", ten: "admin", mayNay: true, hoatDong: "2026-12-14T00:00:00")]
        let kq = TaiKhoanQuanLyStore.phien(cua: taiKhoan("a", "admin"), trong: ds)
        XCTAssertEqual(kq.map(\.id), ["nay", "moi", "cu"])
    }

    func testGioPhien_DocTheoUtc() throws {
        XCTAssertEqual(GioPhien.date("2026-12-16T03:04:05.1234567"),
                       ISO8601DateFormatter().date(from: "2026-12-16T03:04:05Z"))
        XCTAssertNil(GioPhien.date("khong-phai-ngay"))
        let moc = try XCTUnwrap(GioPhien.date("2026-12-16T03:04:05"))
        XCTAssertEqual(GioPhien.truoc("2026-12-16T03:04:05", so: moc.addingTimeInterval(30)), "vừa xong")
    }
}
