import XCTest
@testable import AppMobileIOS

/// Số tiền voucher tháng hiện trong màn Tạo/Sửa đơn phải đúng bằng số máy chủ trừ lúc lưu (GanVoucherThangAsync:
/// max(0, min(voucher, tổng tiền − giảm tay − đã thu))) — lệch là nhân viên đọc sai tiền cho khách.
final class VoucherThangFormTests: XCTestCase {

    private func voucher(_ giaTri: Double, bat: Bool = true, daGiam: Double? = nil) -> VoucherThangForm {
        VoucherThangForm(giaTri: giaTri, bat: bat, daGiam: daGiam)
    }

    func test_giam_chiTruKhiDaBam_vaKhongQuaSoKhachConPhaiTra() {
        XCTAssertEqual(voucher(32_000, bat: false).giam(tongTien: 45_000, giamGia: 0), 0)
        XCTAssertEqual(voucher(32_000).giam(tongTien: 45_000, giamGia: 0), 32_000)
        XCTAssertEqual(voucher(32_000).giam(tongTien: 45_000, giamGia: 5_000), 32_000)
        XCTAssertEqual(voucher(32_000).giam(tongTien: 20_000, giamGia: 0), 20_000)
        XCTAssertEqual(voucher(32_000).giam(tongTien: 45_000, giamGia: 0, daThu: 20_000), 25_000)
        XCTAssertEqual(voucher(32_000).giam(tongTien: 45_000, giamGia: 0, daThu: 45_000), 0)
        XCTAssertEqual(voucher(32_000).giam(tongTien: 45_000, giamGia: 60_000), 0)
        XCTAssertEqual(voucher(32_000).giam(tongTien: 0, giamGia: 0), 0)
    }

    func test_tenTrongLyDo_layTenTrongNgoac_dangKhacGiuNguyen() {
        XCTAssertEqual(VoucherThangForm.tenTrongLyDo(#"Voucher "Voucher Tích Điểm Tháng 12""#), "Voucher Tích Điểm Tháng 12")
        XCTAssertEqual(VoucherThangForm.tenTrongLyDo("Quà Tích Luỹ Tháng 11"), "Quà Tích Luỹ Tháng 11")
        XCTAssertEqual(VoucherThangForm.tenTrongLyDo("Voucher \"\""), "Voucher \"\"")
        XCTAssertNil(VoucherThangForm.tenTrongLyDo(""))
        XCTAssertNil(VoucherThangForm.tenTrongLyDo(nil))
    }

    func test_hienNut_chuaCoMonVanHien_thuDuTienThiAn() {
        XCTAssertTrue(voucher(32_000, bat: false).hienNut(tongTien: 0, giamGia: 0))
        XCTAssertFalse(voucher(0, bat: false).hienNut(tongTien: 45_000, giamGia: 0))
        XCTAssertTrue(voucher(32_000, bat: false).hienNut(tongTien: 45_000, giamGia: 0, daThu: 20_000))
        XCTAssertFalse(voucher(32_000, bat: false).hienNut(tongTien: 45_000, giamGia: 0, daThu: 45_000))
        // Đang áp mà đơn đã thu đủ phần còn lại (45k − 32k = 13k): vẫn hiện để gỡ được.
        XCTAssertTrue(voucher(32_000, daGiam: 32_000).hienNut(tongTien: 45_000, giamGia: 0, daThu: 13_000))
    }

    func test_phanMat_chiHoiKhiVoucherDu_khongHoiLaiSoDaApTruocDo() {
        XCTAssertNil(voucher(32_000).phanMat(khiGiam: 32_000))
        XCTAssertNil(voucher(32_000).phanMat(khiGiam: 0))
        XCTAssertEqual(voucher(32_000).phanMat(khiGiam: 20_000), 12_000)
        XCTAssertNil(voucher(32_000, daGiam: 20_000).phanMat(khiGiam: 20_000))
        XCTAssertEqual(voucher(32_000, daGiam: 20_000).phanMat(khiGiam: 15_000), 17_000)
    }

    private func xuApp(_ json: String) throws -> KhachHangXuAppDto {
        try JSONDecoder().decode(KhachHangXuAppDto.self, from: Data(json.utf8))
    }

    func test_tuMayChu_donMoi_donDangApVoucher_mayChuBanCu() throws {
        let moi = VoucherThangForm(try xuApp(#"{"xuTichLuy":0,"xuHienTai":0,"voucherThang":32000,"voucherThangDaGiam":null,"apVoucherLucLuuDon":true}"#))
        XCTAssertEqual(moi.giaTri, 32_000)
        XCTAssertFalse(moi.bat)
        XCTAssertNil(moi.daGiam)

        let dangAp = VoucherThangForm(try xuApp(#"{"xuTichLuy":0,"xuHienTai":0,"voucherThang":32000,"voucherThangDaGiam":20000,"apVoucherLucLuuDon":true}"#))
        XCTAssertTrue(dangAp.bat)
        XCTAssertEqual(dangAp.daGiam, 20_000)

        // Máy chủ bản cũ không biết áp lúc lưu → không hiện nút, kẻo lưu đơn mà âm thầm bỏ voucher.
        let banCu = VoucherThangForm(try xuApp(#"{"xuTichLuy":0,"xuHienTai":0,"voucherThang":32000}"#))
        XCTAssertEqual(banCu.giaTri, 0)
        XCTAssertFalse(banCu.bat)
    }

    func test_guiLen_khongDungVoucherThiKhongKemCo() throws {
        func chuoi(_ co: Bool?) throws -> String {
            var body = HoaDonFullCreateRequest(
                phanLoai: "Ship", tenBan: nil, khachHangId: nil, tenKhachHangText: nil, soDienThoaiText: nil, diaChiText: nil,
                ghiChu: nil, giamGia: 0, chiTietHoaDons: [], chiTietHoaDonToppings: [])
            body.apVoucherThang = co
            return String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        }
        XCTAssertFalse(try chuoi(nil).contains("apVoucherThang"))
        XCTAssertTrue(try chuoi(true).contains(#""apVoucherThang":true"#))
        XCTAssertTrue(try chuoi(false).contains(#""apVoucherThang":false"#))
    }

    func test_loaiDon_donCuaShipperVaDonKhachTuDat_khongApHo() {
        for loai in ["Ship", "Mv", "Tại Chỗ"] { XCTAssertTrue(VoucherThangForm.loaiDonApDuoc(loai), loai) }
        for loai in ["App", "Mh", "AppDatHang"] { XCTAssertFalse(VoucherThangForm.loaiDonApDuoc(loai), loai) }
    }
}
