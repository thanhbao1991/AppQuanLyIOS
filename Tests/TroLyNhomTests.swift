import XCTest
@testable import AppMobileIOS

/// Quy tắc 02/01/2027: Trợ lý ảo chỉ xem, xếp 4 nhóm; câu mới máy chủ thêm sau này không được mất.
final class TroLyNhomTests: XCTestCase {
    private func cau(_ ma: String, _ nhom: String?) -> TroLyCauHoi { TroLyCauHoi(ma: ma, noiDung: ma, nhom: nhom) }

    private var ds: [TroLyCauHoi] {
        ["can-nhap", "lay-hang", "ton-kho"].map { cau($0, "Hàng Hoá") }
            + ["doanh-thu", "ban-chay", "ban-chay-30-ngay", "khach-quen-vang", "bat-don-ai"].map { cau($0, "Bán Hàng") }
            + ["app-phan-tich", "app-thong-ke-ngay", "cau-moi"].map { cau($0, "App Đặt Hàng") }
            + [cau("man-gio-vang-khach", "Bán Hàng"), cau("man-bao-hoa", "Bán Hàng"),
               cau("man-luong-nha", "Chi Phí"), cau("man-voucher-dang-giu", "Chi Phí"), cau("so-du-ai", "Chi Phí")]
    }

    func test_xepNhom() {
        XCTAssertEqual(TroLyNhom.tienLuong.loc(ds).map(\.ma), ["man-luong-nha", "man-voucher-dang-giu", "so-du-ai"])
        XCTAssertEqual(TroLyNhom.homNay.loc(ds).map(\.ma), ["doanh-thu", "ban-chay"])
        XCTAssertEqual(TroLyNhom.hangHoa.loc(ds).map(\.ma), ["can-nhap", "ton-kho", "ban-chay-30-ngay", "man-bao-hoa"])
        XCTAssertEqual(TroLyNhom.khachApp.loc(ds).map(\.ma),
                       ["khach-quen-vang", "man-gio-vang-khach", "app-phan-tich", "app-thong-ke-ngay", "bat-don-ai", "cau-moi"])
    }

    func test_khongMatCauNao_truViecDaSangMenu() {
        let hien = TroLyNhom.allCases.flatMap { $0.loc(ds) }.map(\.ma)
        XCTAssertEqual(Set(hien), Set(ds.map(\.ma)).subtracting(["lay-hang"]))
        XCTAssertEqual(hien.count, ds.count - 1, "không câu nào hiện hai lần")
    }
}
