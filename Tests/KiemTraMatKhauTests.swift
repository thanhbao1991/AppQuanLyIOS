import XCTest
@testable import AppMobileIOS

/// Luật mật khẩu màn Đổi mật khẩu (16/12/2026): chặn đúng mấy kiểu kẻ dò thử đầu tiên + chữ có dấu/khoảng trắng đầu
/// cuối (máy khác gõ ra khác, không đăng nhập được) — không chặn mật khẩu bình thường.
final class KiemTraMatKhauTests: XCTestCase {
    func testMatKhauBinhThuong_KhongLoi() {
        XCTAssertNil(KiemTraMatKhau.loi("CaPhe#Sua9", tenDangNhap: "admin"))
        XCTAssertNil(KiemTraMatKhau.loi("tra sua 2026!", tenDangNhap: "ty"), "khoảng trắng ở giữa vẫn được")
        XCTAssertNil(KiemTraMatKhau.loi("beauty-2026", tenDangNhap: "ty"), "tên đăng nhập 2 ký tự không tính là chứa tên")
    }

    func testNganQua_BiChan() {
        XCTAssertNotNil(KiemTraMatKhau.loi("Ab1!xyz", tenDangNhap: "admin"))
        XCTAssertNotNil(KiemTraMatKhau.loi("", tenDangNhap: "admin"))
    }

    func testDeDoan_BiChan() {
        let deDoan = ["12345678", "123456789", "87654321", "11111111", "abababab", "x123456x",
                      "Password1", "denncoffee", "Admin2026!"]
        for mk in deDoan {
            XCTAssertNotNil(KiemTraMatKhau.loi(mk, tenDangNhap: "admin"), mk)
        }
    }

    func testKhoangTrangDauCuoi_ChuCoDau_BiChan() {
        XCTAssertNotNil(KiemTraMatKhau.loi(" CaPhe#Sua9", tenDangNhap: "admin"))
        XCTAssertNotNil(KiemTraMatKhau.loi("CaPhe#Sua9 ", tenDangNhap: "admin"))
        XCTAssertNotNil(KiemTraMatKhau.loi("càphêsữa99", tenDangNhap: "admin"))
    }

    func testDaiQua_BiChan() {
        XCTAssertNotNil(KiemTraMatKhau.loi(String(repeating: "aB3$", count: 51), tenDangNhap: "admin"))
    }
}
