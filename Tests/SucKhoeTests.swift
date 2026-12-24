import XCTest
@testable import AppMobileIOS

/// Sổ sức khoẻ (Sources/SucKhoe): đọc/ghi ngày giờ VN, hiển thị số, chuyển dòng nhập → DTO, gọi API qua cổng giả.
final class SucKhoeTests: XCTestCase {

    // MARK: Ngày giờ

    private func thanhPhan(_ d: Date?) -> DateComponents? {
        guard let d else { return nil }
        return SKNgay.lich.dateComponents([.year, .month, .day, .hour, .minute], from: d)
    }

    func testDocNgay_NhieuDang_DeuTheoGioVietNam() {
        for s in ["2026-12-25T08:30:00", "2026-12-25T08:30:00.1234567", "2026-12-25T08:30:00Z", "2026-12-25T08:30:00+07:00"] {
            let c = thanhPhan(SKNgay.doc(s))
            XCTAssertEqual(c?.year, 2026, s)
            XCTAssertEqual(c?.month, 12, s)
            XCTAssertEqual(c?.day, 25, s)
            XCTAssertEqual(c?.hour, 8, s)
            XCTAssertEqual(c?.minute, 30, s)
        }
        let chiNgay = thanhPhan(SKNgay.doc("2026-03-07"))
        XCTAssertEqual(chiNgay?.day, 7)
        XCTAssertEqual(chiNgay?.hour, 0)
        XCTAssertNil(SKNgay.doc(nil))
        XCTAssertNil(SKNgay.doc("abc"))
    }

    func testVietNgay_KhuHuDocLai() {
        let d = SKNgay.doc("2026-12-25T19:05:00")!
        XCTAssertEqual(SKNgay.viet(d), "2026-12-25T19:05:00")
        XCTAssertEqual(SKNgay.vietNgay(d), "2026-12-25T00:00:00")
        XCTAssertEqual(SKNgay.chuNgay("2026-12-25T19:05:00"), "25/12/2026")
        XCTAssertEqual(SKNgay.chuGio("2026-12-25T19:05:00"), "19:05")
    }

    // MARK: Số

    func testHienSo_DauPhayThapPhan_KhongChamNghin() {
        XCTAssertEqual(SKSo.chu(150), "150")
        XCTAssertEqual(SKSo.chu(1500), "1500")
        XCTAssertEqual(SKSo.chu(12.34), "12,3")
        XCTAssertEqual(SKSo.chu(1.234), "1,23")
        XCTAssertEqual(SKSo.chu(nil), "")
        XCTAssertEqual(SKSo.chuDayDu(0.12346), "0,1235")
        XCTAssertEqual(SKSo.khoang(150, 400), "150 – 400")
        XCTAssertEqual(SKSo.khoang(nil, 5.2), "≤ 5,2")
        XCTAssertEqual(SKSo.khoang(1, nil), "≥ 1")
        XCTAssertNil(SKSo.khoang(nil, nil))
    }

    func testDocSoNguoiDungGo() {
        XCTAssertEqual(SKSo.doc("37,5"), 37.5)
        XCTAssertEqual(SKSo.doc(" 37.5 "), 37.5)
        XCTAssertNil(SKSo.doc(""))
        XCTAssertNil(SKSo.doc("ba bảy"))
        XCTAssertEqual(SKSo.docNguyen("98"), 98)
        XCTAssertNil(SKSo.docNguyen("98,5"))
    }

    // MARK: Dòng nhập → DTO

    func testDongNhap_DoiTenThiBoMa_DeMayChuNhanDienLai() {
        var d = SKDongNhap(ma: "PLT", ten: "Tiểu cầu", donVi: "G/L", thamChieu: "150 - 400", daNhanDien: true)
        d.ketQua = "85"
        XCTAssertEqual(d.sangKetQua(thuTu: 0)?.maChiSo, "PLT")
        XCTAssertEqual(d.sangKetQua(thuTu: 0)?.giaTriChu, "85")
        XCTAssertEqual(d.sangKetQua(thuTu: 0)?.thamChieuChu, "150 - 400")
        d.ten = "Số lượng tiểu cầu"
        XCTAssertEqual(d.sangKetQua(thuTu: 0)?.maChiSo, "")
        d.ketQua = "  "
        XCTAssertNil(d.sangKetQua(thuTu: 0), "dòng không có kết quả thì bỏ")
    }

    func testDongNhap_TuKetQuaMayChu_GiuChuTrenPhieu() {
        let k = SKKetQua(id: "1", maChiSo: "X:dengue ns1", tenChiSo: "Dengue NS1", tenTrenPhieu: "NS1Ag", giaTri: nil,
                         giaTriChu: "Dương tính", donVi: nil, thamChieuThap: nil, thamChieuCao: nil, thamChieuChu: "Âm tính",
                         thuTu: 3)
        let d = SKDongNhap(tu: k)
        XCTAssertEqual(d.ketQua, "Dương tính")
        XCTAssertEqual(d.thamChieu, "Âm tính")
        XCTAssertFalse(d.daNhanDien)
        let so = SKKetQua(id: "2", maChiSo: "WBC", tenChiSo: "Bạch cầu", tenTrenPhieu: nil, giaTri: 4.25, giaTriChu: nil,
                          donVi: "G/L", thamChieuThap: 4, thamChieuCao: 10, thamChieuChu: nil, thuTu: 0)
        let d2 = SKDongNhap(tu: so)
        XCTAssertEqual(d2.ketQua, "4,25")
        XCTAssertEqual(d2.thamChieu, "4 – 10")
    }

    // MARK: Giải mã JSON máy chủ

    func testGiaiMaTomTat_ThieuTruongTuyChon() throws {
        let json = """
        {"tongQuan":"Cần theo dõi","mucDoTongQuan":3,"lanKhamMoiNhat":"2026-12-20T00:00:00","ngayBenh":4,
         "nghiSotXuatHuyet":true,"canhBao":[{"mucDo":4,"tieuDe":"Tiểu cầu thấp","noiDung":"..."}],
         "dong":[{"maChiSo":"PLT","tenChiSo":"Tiểu cầu","noiDung":"85 G/L","mucDo":3}],"cauHoiBacSi":["Có cần nhập viện?"]}
        """
        let tt = try JSONDecoder().decode(SKTomTat.self, from: Data(json.utf8))
        XCTAssertEqual(tt.ngayBenh, 4)
        XCTAssertEqual(tt.canhBao.first?.mucDo, 4)
        XCTAssertNil(tt.dong.first?.xuHuong)
    }

    func testGiaiMaNhatKy_SpO2ViettheoCamelCaseCuaMayChu() throws {
        let json = """
        {"id":"a","thanhVienId":"b","thoiGian":"2026-12-25T07:00:00","nhietDo":38.6,"spO2":96,"phatBan":false,
         "phuTayChan":false,"xuatHuyet":true,"dauBung":false,"nonNhieu":false,"luDu":false,"khoTho":false,
         "mucDo":4,"canhBao":["Chảy máu"]}
        """
        let n = try JSONDecoder().decode(SKNhatKy.self, from: Data(json.utf8))
        XCTAssertEqual(n.spO2, 96)
        XCTAssertEqual(n.nhietDo, 38.6)
        let ra = String(data: try JSONEncoder().encode(n), encoding: .utf8) ?? ""
        XCTAssertTrue(ra.contains("\"spO2\":96"))
    }

    // MARK: Gọi API qua cổng giả

    private final class CongGia: SKCong {
        var tra: (Data?, Int?) = (nil, nil)
        var duongDan = ""
        var phuongThuc = ""
        var than: Data?
        var loai: String?

        func goiTho(_ path: String, method: String, body: Data?, contentType: String?) async -> (Data?, Int?) {
            duongDan = path
            phuongThuc = method
            than = body
            loai = contentType
            return tra
        }
    }

    func testApi_403_BaoChiChuQuan() async {
        let cong = CongGia()
        cong.tra = (Data("{}".utf8), 403)
        let kq = await SKApi(cong: cong).thanhViens()
        guard case .failure(let e) = kq else { return XCTFail("phải lỗi") }
        XCTAssertTrue(e.thongBao.contains("chủ quán"))
        XCTAssertEqual(cong.duongDan, "/api/suc-khoe/thanh-vien")
    }

    func testApi_MatMang_VaLoiNghiepVu() async {
        let cong = CongGia()
        let api = SKApi(cong: cong)
        if case .success = await api.thanhViens() { XCTFail("không có dữ liệu phải lỗi") }
        cong.tra = (Data(#"{"isSuccess":false,"message":"Nhập họ tên."}"#.utf8), 400)
        guard case .failure(let e) = await api.luuThanhVien(SKThanhVien(id: nil, hoTen: "")) else { return XCTFail() }
        XCTAssertEqual(e.thongBao, "Nhập họ tên.")
        XCTAssertEqual(cong.phuongThuc, "POST")
    }

    func testApi_ThanhCong_GiaiMaVoBoc_VaSuaDungDuongDan() async {
        let cong = CongGia()
        cong.tra = (Data(#"{"isSuccess":true,"data":{"id":"tv1","hoTen":"Nguyễn Văn A","thuTu":0,"soLanKham":2}}"#.utf8), 200)
        let api = SKApi(cong: cong)
        guard case .success(let tv) = await api.luuThanhVien(SKThanhVien(id: "tv1", hoTen: "Nguyễn Văn A")) else {
            return XCTFail()
        }
        XCTAssertEqual(tv.soLanKham, 2)
        XCTAssertEqual(cong.duongDan, "/api/suc-khoe/thanh-vien/tv1")
        XCTAssertEqual(cong.phuongThuc, "PUT")
    }

    func testApi_DocPhieu_GuiMultipartDuAnhVaThanhVien() async {
        let cong = CongGia()
        cong.tra = (Data(#"{"isSuccess":true,"data":{"ketQuas":[],"ghiChu":["Ảnh mờ"]}}"#.utf8), 200)
        let kq = await SKApi(cong: cong).docPhieu(anh: [Data([0xFF, 0xD8]), Data([0xFF, 0xD8])], thanhVienId: "tv1")
        guard case .success(let p) = kq else { return XCTFail() }
        XCTAssertEqual(p.ghiChu, ["Ảnh mờ"])
        XCTAssertEqual(cong.duongDan, "/api/suc-khoe/doc-phieu")
        XCTAssertTrue(cong.loai?.hasPrefix("multipart/form-data; boundary=") == true)
        let than = String(decoding: cong.than ?? Data(), as: UTF8.self)
        XCTAssertTrue(than.contains("name=\"anh\"; filename=\"trang1.jpg\""))
        XCTAssertTrue(than.contains("name=\"anh\"; filename=\"trang2.jpg\""))
        XCTAssertTrue(than.contains("name=\"thanhVienId\"\r\n\r\ntv1"))
    }

    func testApi_GoiYHoatChat_MaHoaTenTrongQuery() async {
        let cong = CongGia()
        cong.tra = (Data(#"{"isSuccess":true,"data":[]}"#.utf8), 200)
        _ = await SKApi(cong: cong).goiYHoatChat("Panadol & Co")
        XCTAssertTrue(cong.duongDan.hasPrefix("/api/suc-khoe/thuoc/hoat-chat?ten="))
        XCTAssertFalse(cong.duongDan.contains(" "))
        XCTAssertFalse(cong.duongDan.dropFirst(34).contains("&"), "dấu & trong tên phải được mã hoá")
    }
}
