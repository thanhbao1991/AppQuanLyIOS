import Foundation
import CoreLocation

// Port 1:1 từ AppMobileAndroid/Dtos.kt — field name phải khớp tuyệt đối JSON backend trả về
// (không có CodingKeys riêng, tên property Swift = tên field JSON).

struct ApiEnvelope<T: Decodable>: Decodable {
    let isSuccess: Bool
    let message: String?
    let data: T?
    let warnings: [String]?
}

/// Một mục ICE server (STUN/TURN) cho cuộc gọi bộ đàm — GET /api/bo-dam/ice.
struct BoDamIceServer: Decodable {
    let urls: [String]
    let username: String?
    let credential: String?
}

// ---- Auth ----

struct LoginRequest: Encodable { let taiKhoan: String; let matKhau: String; let thietBi: String?; let nenTang: String?; let thietBiId: String? }
struct RefreshRequest: Encodable { let refreshToken: String; let thietBi: String?; let nenTang: String?; let thietBiId: String? }

struct LoginResponse: Decodable {
    let thanhCong: Bool?
    let message: String?
    let token: String?
    let tenHienThi: String?
    let vaiTro: String?
    let refreshToken: String?
}

enum LoginResult {
    case success(LoginResponse)
    case rejected(String)
    case networkError
}

// Danh sách thiết bị đang đăng nhập (màn hình "Thiết bị đăng nhập") — giống trang Tài khoản Apple.
struct PhienDangNhapDto: Decodable, Identifiable {
    let id: String
    let thietBi: String?
    let nenTang: String?
    let tenTaiKhoan: String?
    let ngayTao: String
    let hetHan: String
    let laThietBiHienTai: Bool
    /// Backend từ 16/12/2026 — màn Quản lý tài khoản nhóm phiên theo đây (backend cũ không có thì khớp tenTaiKhoan).
    let taiKhoanId: String?
    /// UTC — lần cuối máy làm mới đăng nhập (≈ lần cuối dùng app, lệch tối đa ~1 giờ). Backend cũ không có.
    let lanCuoiHoatDong: String?
    /// Số bản app nhân viên máy đó tự báo (30/12/2026); nil = chưa báo (bản cũ, hoặc không phải app nhân viên).
    var banApp: Int? = nil
    /// Bundle id app của phiên — "com.denncoffee.appnhanvien" = app nhân viên; nil = AppQuanLy/Desktop/Android.
    var maUngDung: String? = nil
}

/// GET /api/nhan-vien-app/quan-ly (chỉ chủ quán): bản app nhân viên mới nhất máy chủ từng thấy + mức đang bắt cập nhật.
struct TrangThaiPhienBanNhanVienDto: Decodable {
    let moiNhat: Int?
    let toiThieu: Int?
}

// ---- Hoá đơn ----

struct HoaDonListDto: Decodable, Identifiable {
    let id: String
    let khachHangId: String?
    let tenKhachHangText: String?
    let tenBan: String?
    let phanLoai: String?
    let ngayGio: String?
    let lastModified: String?
    let ngayShip: String?
    let ngayNo: String?
    let ngayIn: String?
    let ngayXacNhanOnline: String?
    let ngayThanhToan: String?
    let nguoiShip: String?
    let ghiChu: String?
    let ghiChuShipper: String?
    let diaChiText: String?
    let soDienThoaiText: String?
    let isBank: Bool?
    /// true = trả TOÀN BỘ bằng Ví Xu; coXu = có ít nhất 1 khoản Xu (trả lẫn → nhãn "Tiền mặt + Xu").
    let isXu: Bool?
    var coXu: Bool? = nil
    /// true = có dòng chuyển khoản do SePay webhook tự thu — hiện icon robot trên badge "Chuyển khoản"
    /// để phân biệt với thu tay. Xem ChiTietHoaDonThanhToanDto.tuDongLuc.
    let isAutoBank: Bool?
    let thanhTien: Double
    let conLai: Double
    let tenMonSummary: String?
    /// "HD" + 8 ký tự đầu Id, tính sẵn bên Backend — dùng ghép nội dung QR khi gộp nhiều đơn
    /// (xem CongNoListView.copyBillImage), khỏi tự cắt chuỗi id ở client.
    let maHoaDon: String?
    /// true = đơn khách đặt qua app: AppDatHang, hoặc Mua hộ shipper tự đặt — cùng quy tắc tính hạng
    /// bên Backend (HoaDonListDto.DatQuaApp). nil khi backend cũ chưa trả field này.
    var datQuaApp: Bool? = nil
    /// Phần khách trả bằng Xu QUÁN TẶNG — đã trừ khỏi doanh thu thống kê (05/12/2026). Chỉ danh sách đơn của
    /// card Doanh thu (doanh-thu-chi-tiet-thang) có, chỗ khác 0/nil.
    var xuQuanTang: Double? = nil
    /// Số tiền đã thu theo từng phương thức (09/12/2026) — nhãn trả lẫn "25k CK + 5k Xu tặng".
    /// xuThu = tổng Ví Xu (nạp + tặng). nil khi backend cũ.
    var tienMatThu: Double? = nil
    var chuyenKhoanThu: Double? = nil
    var xuThu: Double? = nil
}

struct ChiTietHoaDonToppingResponseDto: Decodable, Identifiable {
    var id: String { ten }
    let ten: String
    let soLuong: Int
    let gia: Double
}

struct ChiTietHoaDonResponseDto: Decodable, Identifiable {
    let id: String
    let sanPhamId: String?
    let tenSanPham: String
    let tenBienThe: String?
    let soLuong: Int
    let donGia: Double
    let noteText: String?
    let toppingText: String?
    /// Mã size (SanPhamBienThe) của dòng — màn Sửa đơn ghép thực đơn theo MÃ, không theo tên: món đổi tên
    /// ("Trà Olong Trân Châu Olong" → "Trà Olong Trân Châu", 11/2026) vẫn ghép được.
    var sanPhamBienTheId: String? = nil
    /// Topping của dòng kèm mã (ChiTietHoaDonDto.ToppingDtos) — ghép theo mã: topping đổi tên (Kem Flan → Bánh
    /// Plan 24/11, Topping Khác → Topping Yêu Cầu 07/12/2026) không còn bị rơi khi sửa đơn. nil = backend cũ.
    var toppingDtos: [ChiTietToppingDongDto]? = nil
}

/// 1 topping trên 1 dòng món của chi tiết đơn (ChiTietHoaDonDto.ToppingDtos): mã topping + tên/giá lúc bán.
struct ChiTietToppingDongDto: Decodable {
    var id: String? = nil
    var ten: String? = nil
    var gia: Double? = nil
    var soLuong: Int? = nil
}

/// Thiết bị khách đang đăng nhập app khách — GET /api/KhachHang/{id}/thiet-bi-app (mới nhất trước).
struct KhachHangThietBiAppDto: Decodable {
    let nenTang: String?
    let thietBi: String?
    let heDieuHanh: String?
    let phienBanApp: String?
    let lanCuoiHoatDong: String?
    let ngayTao: String?
    let batThongBao: Bool
}

/// GET /api/KhachHang/{id}/xu-app — khớp số app khách đang thấy.
struct KhachHangXuAppDto: Decodable {
    let xuTichLuy: Double
    let xuHienTai: Double
    /// 09/12/2026 (chủ quán): khách đã đăng ký tài khoản app → không cho nhân viên dùng Xu hộ (ẩn công tắc). Backend cũ = nil.
    var coTaiKhoanApp: Bool? = nil
    /// Từ 01/01/2027 (chủ quán 22/12/2026): số tiền voucher tháng nhân viên áp hộ được (0 = không có/đã dùng/khách có app).
    var voucherThang: Double? = nil
    /// Hỏi kèm mã đơn: đơn đó đang được voucher tháng giảm bao nhiêu (nằm trong giamGia). nil = đơn không áp / không gỡ được nữa.
    var voucherThangDaGiam: Double? = nil
    /// Máy chủ nhận `apVoucherThang` lúc tạo/sửa đơn. nil = bản cũ → màn tạo/sửa đơn không hiện nút voucher.
    var apVoucherLucLuuDon: Bool? = nil
    /// Câu hỏi khi đơn nhỏ hơn voucherThang (phần dư mất, chủ quán 28/12/2026). nil = không hỏi.
    var canhBaoDu: VoucherCanhBaoDuDto? = nil
}

/// Câu chữ do backend gửi (VoucherCanhBaoDu.cs) — sửa ở máy chủ, không build lại app. {ten} = tên khách, {tien} = phần dư.
struct VoucherCanhBaoDuDto: Decodable {
    let tieuDe: String
    let noiDung: String
    let nutDeDanh: String
    let nutVanDung: String

    func cau(ten: String, tien: String) -> String {
        "\(tieuDe) \(noiDung)".replacingOccurrences(of: "{ten}", with: ten).replacingOccurrences(of: "{tien}", with: tien)
    }
}

struct HoaDonPaymentBriefDto: Decodable, Identifiable {
    let id: String
    let phuongThucThanhToanId: String
    let soTien: Double
    /// null = thu tay; có giá trị = SePay webhook tự thu — không cho "Đổi phương thức"/"Hoàn tác"
    /// (khớp guard Backend HoaDonTrangThaiService.RollbackAsync/ChiTietHoaDonThanhToanService.DoiPhuongThucAsync).
    let tuDongLuc: String?
    /// Dòng Xu nhân viên trừ hộ khách, còn hoàn được (hôm nay) — nil với backend cũ.
    let hoanXuDuoc: Bool?
}

struct HoaDonDetailDto: Decodable {
    let id: String
    let khachHangId: String?
    let phanLoai: String?
    let tenBan: String?
    let ngayGio: String?
    let tenKhachHangText: String?
    let soDienThoaiText: String?
    let diaChiText: String?
    let ghiChu: String?
    let ghiChuShipper: String?
    let nguoiShip: String?
    let ngayNo: String?
    /// Lúc quán bấm "Nhận đơn" cho đơn AppDatHang (PUT xac-nhan-online) — null = khách đang chờ quán nhận.
    let ngayXacNhanOnline: String?
    let tongTien: Double
    let giamGia: Double
    /// Nguồn gốc khoản giảm (voucher/5% tự động/nhập tay) — Backend suy ra, null với backend cũ.
    let lyDoGiamGia: String?
    let thanhTien: Double
    let daThu: Double
    let conLai: Double
    let tongNoKhachHang: Double?
    /// Đơn khác của cùng khách CHƯA ghi nợ (NgayNo == null) — khác tongNoKhachHang (đã ghi nợ).
    /// Khớp HoaDonDto.TongDonKhacDangGiao (Backend/Desktop) — thiếu field này khiến app bỏ sót
    /// hoàn toàn tiền đơn khác khi khách có 2+ đơn cùng lúc chưa thanh toán.
    let tongDonKhacDangGiao: Double?
    let maHoaDonNoKhac: [String]?
    /// Nội dung chuyển khoản QR tính sẵn ("TEN HD1234 DEN HD9999") — Backend build (khớp
    /// BankQrConfig.BuildAddInfo / HoaDonPrinter Desktop), không tự ghép lại ở client nữa.
    let billAddInfo: String?
    /// Thông tin tài khoản nhận tiền — đọc thẳng từ Backend (BankQrConfig), không hardcode lại ở
    /// client, khớp nguyên tắc "1 nguồn duy nhất" (xem HoaDonDto.cs). Dùng để soạn SMS/hiển thị.
    let bankName: String?
    let bankAccountNo: String?
    let bankAccountName: String?
    let chiTietHoaDons: [ChiTietHoaDonResponseDto]?
    let chiTietHoaDonToppings: [ChiTietHoaDonToppingResponseDto]?
    let payments: [HoaDonPaymentBriefDto]?
    /// Tài khoản đã tạo đơn — nil nếu đơn khách tự đặt qua app (không phải nhân viên).
    let tenTaiKhoan: String?
    /// Toạ độ đã ghim của địa chỉ đơn (KhachHangAddresses) — nil = chưa ghim / backend cũ.
    var diaChiLat: Double? = nil
    var diaChiLong: Double? = nil
    /// Đơn store: khách thật (tra theo SĐT trong ghi chú) + địa chỉ đã ghim của họ.
    var diaChiGhimKhachHangId: String? = nil
    var diaChiGhimText: String? = nil
    /// Đơn store tách từ ghi chú: ghi chú thật + tên/SĐT khách thật.
    var ghiChuNote: String? = nil
    var khachThatTen: String? = nil
    var khachThatSdt: String? = nil
    /// Nguồn đơn do backend tính (Zalo/Messenger/Page/App/Khac/Store) + kênh nhân viên đã chọn cho khách (24/12/2026).
    var nguonDon: String? = nil
    var kenhLienHe: String? = nil

    var toaDoGhim: CLLocationCoordinate2D? {
        guard let diaChiLat, let diaChiLong else { return nil }
        return CLLocationCoordinate2D(latitude: diaChiLat, longitude: diaChiLong)
    }
}

// ---- Thao tác nhanh trên hoá đơn ----
// Route + body xác nhận từ TraSuaApp.Desktop/Controls/HoaDonTabControl.Actions.cs, giống hệt
// AppMobileAndroid/ApiClient.kt — KHÔNG đoán, API động vào tiền thật.

enum PaymentMethod {
    static let tienMatId = "0121fc04-0469-4908-8b9a-7002f860fb5c"
    static let chuyenKhoanId = "2cf9a88f-3bc0-4d4b-940d-f8ffa4affa02"
    static let viXuId = "5b6f0c1e-8d3a-4c7b-9e21-4a7d6b3f2c10"
}

struct ThanhToanRequest: Encodable {
    let ten: String
    let hoaDonId: String
    let soTien: Double
    let ngayGio: String
    let ngay: String
    let khachHangId: String?
    let phuongThucThanhToanId: String
    let viTien: Bool = false
}

// ---- Thanh toán (chi tiết) ----

struct ChiTietHoaDonThanhToanDto: Decodable, Identifiable {
    let id: String
    let ten: String
    let loaiThanhToan: String?
    let soTien: Double
    let ngayGio: String?
    let ngay: String?
    let hoaDonId: String
    let ghiChu: String?
    let tenMonSummary: String?
    let phuongThucThanhToanId: String?
    /// null = thu tay; có giá trị = SePay webhook tự thu — hiện icon robot phân biệt trên badge.
    let tuDongLuc: String?
    /// Tài khoản đã bấm thu tiền — nil nếu dòng do hệ thống tự thu (SePay webhook, xem tuDongLuc).
    let tenTaiKhoan: String?
    /// Dòng Ví Xu: phần là Xu QUÁN TẶNG, còn lại (soTien − phần này) là Xu khách nạp (07/12/2026).
    var phanXuThuong: Double? = nil
}

// ---- Chi tiêu hằng ngày ----

struct ChiTieuHangNgayDto: Decodable, Identifiable {
    let id: String
    let ten: String
    let soLuong: Double
    let donGia: Double
    let thanhTien: Double
    let ghiChu: String?
    let ngay: String?
    let ngayGio: String?
    let nguyenLieuId: String
    let billThang: Bool
    /// Tài khoản đã thêm dòng chi tiêu này — nil ở dữ liệu cũ trước khi có field.
    let tenTaiKhoan: String?
    /// Mã đơn Shopee nếu nhập qua "Nhập từ Shopee" (ShopeeImportView) — nil với chi tiêu thường.
    let nguonShopeeOrderId: String?
}

/// Đề xuất ngày mua tiếp theo của 1 nguyên liệu (GET /api/ChiTieuHangNgay/de-xuat-mua) — nguonAI=false
/// nghĩa là backend rơi về ước lượng thống kê (AI lỗi/hết quota), UI không gắn nhãn AI.
struct MuaHangDeXuatDto: Decodable, Identifiable {
    /// Chỉ có ở danh sách cần mua (GET /api/ChiTieuHangNgay/can-mua); thẻ 1 nguyên liệu để nil.
    let nguyenLieuId: String?
    let ten: String?
    var id: String { nguyenLieuId ?? ngayDeXuat }
    let ngayDeXuat: String
    let soNgayConLai: Int
    let soLuongDeXuat: Double?
    let lyDo: String
    let nguonAI: Bool
    let soLanMuaDaDung: Int
}

/// Việc nên làm sớm, đề xuất từ lịch sử tick xong (GET /api/CongViecNoiBo/de-xuat).
struct ChiTieuHangNgayCreateRequest: Encodable {
    let ten: String
    let soLuong: Double
    let donGia: Double
    let thanhTien: Double
    let ghiChu: String?
    let ngay: String
    let ngayGio: String
    let nguyenLieuId: String
    let billThang: Bool
}

// ---- Thêm chi tiêu từ ảnh hoá đơn (Gemini) ----

struct ReceiptParseLineDto: Decodable, Identifiable {
    var id: String { rawText }
    let rawText: String
    let soLuong: Double
    let donGia: Double
    let suggestedNguyenLieuId: String?
    let suggestedNguyenLieuTen: String?
    let suggestedFromLearnedAlias: Bool
    /// Backend tự quy đổi "set/combo/lốc N" → N đơn vị lẻ (soLuong/donGia ở trên đã là số sau quy đổi) — 06/12/2026.
    var quyDoi: String? = nil
    /// Đơn giá lệch hẳn lần mua trước → hiện cảnh báo để kiểm tra số lượng.
    var canhBaoGia: String? = nil
}

struct ReceiptParseResultDto: Decodable {
    let lines: [ReceiptParseLineDto]
    let tongTrenPhieu: Double?
}

// ---- Nhập chi tiêu từ đơn Shopee (ShopeeImportView) ----

struct ReceiptMatchLineRequest: Encodable {
    let ten: String
    /// Phân loại Shopee đã chọn (vd "Vải") — Backend ưu tiên khớp theo đây vì tên sản phẩm Shopee hay
    /// liệt kê đủ các vị bán.
    let phanLoai: String?
    let soLuong: Double
    let donGia: Double
}

struct ReceiptMatchRequest: Encodable {
    let lines: [ReceiptMatchLineRequest]
}

struct ShopeeDaNhapRequest: Encodable {
    let orderIds: [String]
}

// ---- "Bắt đơn từ Page" — tin nhắn Page Facebook (xem FacebookPageService, Backend) ----

struct FbHoiThoaiDto: Decodable, Identifiable, Hashable {
    let id: String
    let tenKhach: String
    let tinCuoi: String?
    /// Giờ VN "yyyy-MM-ddTHH:mm:ss".
    let thoiGian: String
    let chuaDoc: Int
    let tinCuoiTuKhach: Bool?
    /// Khách đã lưu — nhận qua người nhắn đã gắn khách / SĐT khách gõ trong chat.
    let khachHangId: String?
    let tenKhachHang: String?
    /// Khách đã có đơn trong lượt nhắn gần nhất.
    let daBatDon: Bool?
    let tongTienDon: Double?
    /// Đơn lên qua AI đọc chat (24/12/2026) — badge "AI bắt đơn"; false/nil = nhập tay ("Đã bắt đơn").
    let aiBatDon: Bool?
    /// AI đã đọc sẵn đơn của lượt nhắn này — bấm vào là ra đơn ngay.
    let daDocSan: Bool?
}

struct FbTinNhanDto: Decodable, Hashable {
    let tuKhach: Bool
    let noiDung: String
    let thoiGian: String
    let coDinhKem: Bool
}

struct FbHoiThoaiChiTietDto: Decodable {
    let id: String
    let tenKhach: String
    /// Cũ → mới.
    let tinNhans: [FbTinNhanDto]
    /// Khách đã lưu, nhận ra qua SĐT khách gõ trong chat.
    let khachHangId: String?
    let tenKhachHang: String?
    let vanBanChoAi: String
}

// ---- "Bắt đơn từ ảnh" — đọc chat khách đặt món qua AI (xem OrderFromImageService, Backend) ----

struct OrderFromImageLineDto: Decodable {
    let rawText: String
    let soLuong: Int
    let noteText: String?
    let sanPhamBienTheId: String?
    let tenSanPham: String?
    let tenBienThe: String?
    let donGia: Double
    /// Topping thêm (04/12/2026) — soLuong là tổng cả dòng. Backend cũ không có → nil.
    let toppings: [OrderFromImageToppingDto]?
    /// Khách nhờ quán chọn món ("1 sinh tố, chị chọn cho em").
    let khachNhoChon: Bool?
}

struct OrderFromImageToppingDto: Decodable {
    let toppingId: String
    let ten: String
    let gia: Double
    let soLuong: Int
}

struct OrderFromImageResultDto: Decodable {
    let tenKhach: String?
    let soDienThoai: String?
    let diaChi: String?
    let ghiChu: String?
    let items: [OrderFromImageLineDto]
    let warnings: [String]
    /// Khớp qua alias tên khách ĐÃ HỌC trước (xem KhachHangController.LearnAlias) — khác nil khi tên
    /// hiển thị chat trùng 1 alias đã lưu, cho phép chọn thẳng KhachHang thay vì chỉ điền text.
    let khachHangId: String?
}

extension OrderFromImageResultDto {
    /// Món đã khớp món thật → dòng nháp, kèm topping có giá (trước 04/12 topping chỉ nằm trong ghi chú → thu thiếu tiền).
    var draftItems: [DraftChiTiet] {
        items.compactMap { line in
            guard let btId = line.sanPhamBienTheId else { return nil }
            return DraftChiTiet(
                sanPhamBienTheId: btId,
                tenSanPham: line.tenSanPham ?? line.rawText,
                tenBienThe: line.tenBienThe ?? "",
                soLuong: line.soLuong,
                donGia: line.donGia,
                noteText: line.noteText ?? "",
                toppings: (line.toppings ?? []).map {
                    DraftTopping(toppingId: $0.toppingId, ten: $0.ten, gia: $0.gia, soLuong: $0.soLuong)
                }
            )
        }
    }

    /// Món AI đọc được nhưng chưa có món thật (khách nhờ quán chọn / không ghép được) — form tạo đơn hiện ngay trong
    /// danh sách món và hỏi lại trước khi lưu, để không sót món.
    var chuaChon: [String] {
        items.filter { $0.sanPhamBienTheId == nil }.map { line in
            var s = "\(line.soLuong) \(line.rawText)"
            if line.khachNhoChon == true { s += " — khách nhờ quán chọn" }
            if let n = line.noteText, !n.isEmpty { s += " (\(n))" }
            return s
        }
    }

    /// Cảnh báo còn lại — bỏ các dòng món chưa chọn (đã hiện ở chuaChon).
    var canhBaoKhac: [String] {
        warnings.filter { !$0.hasPrefix("Khách nhờ quán chọn:") && !$0.hasPrefix("Chưa ghép được món:") }
    }
}

struct ChiTieuHangNgayBulkItemRequest: Encodable {
    let nguyenLieuId: String
    let ten: String?
    let soLuong: Double
    let donGia: Double
    let thanhTien: Double?
    let ghiChu: String?
    let billThang: Bool
    /// Có giá trị thì Backend tự học/ghi đè alias RawText → nguyenLieuId cho lần đọc ảnh sau —
    /// xem ChiTieuHangNgayBulkItemDto.RawText (Backend).
    let rawText: String?
    /// Chỉ luồng "Nhập từ Shopee" set — Backend lưu vào cột ChiTieuHangNgays.NguonShopeeOrderId.
    var nguonShopeeOrderId: String? = nil
}

struct ChiTieuHangNgayBulkCreateRequest: Encodable {
    let ngay: String
    let ngayGio: String?
    let billThang: Bool
    /// Tài khoản ghi nhận — nil = tài khoản đang đăng nhập (Backend tự lấy).
    var taiKhoanId: String? = nil
    let items: [ChiTieuHangNgayBulkItemRequest]
}

/// GET /api/TaiKhoan — chỉ lấy field cần cho combobox chọn tài khoản + màn Đổi mật khẩu.
struct TaiKhoanDto: Decodable, Identifiable {
    let id: String
    let tenDangNhap: String
    let tenHienThi: String?
    let isActive: Bool
    /// Admin | NhanVien | Shipper — màn Đổi mật khẩu gửi lại nguyên giá trị (PUT ghi đè cả vai trò).
    let vaiTro: String?

    var tenHienThiHoacDangNhap: String {
        if let t = tenHienThi, !t.isEmpty { return t }
        return tenDangNhap
    }
}

/// PUT /api/TaiKhoan/{id} của màn Đổi mật khẩu. Backend (TaiKhoanService.UpdateAsync) ghi đè TenHienThi/VaiTro/IsActive
/// bằng giá trị gửi lên → gửi lại ĐÚNG giá trị vừa đọc ở danh sách; `ten` chỉ để qua kiểm tra bắt buộc của DTO.
struct TaiKhoanDoiMatKhauRequest: Encodable {
    let id: String
    let ten: String
    let tenDangNhap: String
    let tenHienThi: String?
    let vaiTro: String
    let isActive: Bool
    let matKhau: String
}

struct NguyenLieuBanHangDto: Decodable, Identifiable {
    let id: String
    let ten: String
    let donViTinh: String?
    /// Tồn kho theo đơn vị bán — backend luôn trả, optional để an toàn với bản backend cũ.
    let tonKho: Double?
    let dangSuDung: Bool?
    /// ⭐ ghim lên đầu màn Tồn kho — optional để không vỡ khi backend cũ chưa trả field.
    let yeuThich: Bool?
    /// Còn bán được bao nhiêu ly size chuẩn (backend tính) — nil khi tồn < 0 (−9999 = chưa theo dõi).
    let soLyConLai: Int?
    /// Ước còn bán được bao nhiêu ngày theo lượng dùng 7 ngày qua — nil khi chưa theo dõi/chưa bán.
    var soNgayConLai: Double?
    /// Ngưỡng an toàn (đơn vị bán) — dưới ngưỡng thì push "Sắp hết hàng".
    var canhBaoDuoi: Double?
    /// Vật tư (ly, bao bì…) — ẩn khỏi bảng sửa công thức, vẫn trừ kho. nil = backend cũ, coi như không phải.
    var laVatTu: Bool?
}

/// Nhịp doanh thu cộng dồn của 1 kỳ so với kỳ trước — GET /api/ThongKe/nhip-doanh-thu-{ngay,thang}.
struct NhipDoanhThuDto: Decodable {
    struct Diem: Decodable {
        /// Giờ (kỳ ngày) hoặc ngày trong tháng (kỳ tháng).
        let x: Int
        let giaTri: Double
        /// "nay" | "truoc"
        let nhom: String
    }
    let tong: Double
    let soDon: Int
    let tongKyTruoc: Double
    let soDonKyTruoc: Int
    let nhanKyTruoc: String
    let diem: [Diem]
}

/// Body PUT /api/NguyenLieuBanHang/{id}/adjust — khớp DieuChinhTonKhoDto bên Backend.
struct DieuChinhTonKhoRequest: Encodable {
    let tonKhoThucTe: Double
    let ghiChu: String?
}

// ---- Công thức / Định lượng (quản trị — CongThucListView, thay CongThucWindow bên Desktop) ----
// Mỗi biến thể sản phẩm chỉ có đúng 1 công thức (IsDefault luôn true, khớp Desktop) — công thức
// gồm nhiều dòng SuDungNguyenLieuDto (nguyên liệu bán hàng + số lượng), dùng để trừ tồn kho khi
// bán. Backend GetAll không join sẵn tên sản phẩm/nguyên liệu — client tự ghép như Desktop.

struct CongThucDto: Codable, Identifiable {
    var id: String = "00000000-0000-0000-0000-000000000000"
    var ten: String = ""
    var sanPhamBienTheId: String
    var loai: String?
    var isDefault: Bool = true
    var tenSanPham: String?
    var tenBienThe: String?
}

/// Một dòng mục Duyệt công thức L/XL (Trợ lý ảo) — GET /api/CongThuc/duyet-size. Ngày duyệt để String (chỉ cần
/// biết có/không + hiện ra), tránh lệch định dạng ngày của backend.
struct CongThucDuyetSizeDto: Decodable, Identifiable {
    let sanPhamBienTheId: String
    let sanPhamId: String
    let tenSanPham: String
    let tenBienThe: String
    let tenNhom: String?
    let congThucId: String?
    let ngayDuyet: String?
    let nguoiDuyet: String?
    let congThucChuanId: String?
    let soLyBan30Ngay: Int
    /// Giờ hoá đơn gần nhất trong 30 ngày — nil = không bán trong 30 ngày.
    let lanBanCuoi: String?
    var id: String { sanPhamBienTheId }
}

struct SuDungNguyenLieuDto: Codable, Identifiable {
    var id: String = "00000000-0000-0000-0000-000000000000"
    var congThucId: String
    var nguyenLieuId: String
    var soLuong: Double
    var tenNguyenLieu: String?
    var donViTinh: String?
    /// Ghi chú/cách dùng ("xay", "để trên"…) — 1 công thức có thể có 2 dòng cùng nguyên liệu khác ghi chú.
    /// nil khi gửi = backend giữ nguyên (CongThucEditSheet cũ không đụng tới).
    var ghiChu: String?
}

/// Nguyên liệu NHẬP (mục để chi, vd "Shoppee A ty") — /api/NguyenLieu, khác hẳn NguyenLieuBanHangDto
/// (nguyên liệu công thức bán hàng). Khớp TraSuaApp.Desktop/Controls/ChiTieuInputPanel dùng NguyenLieuDto.
struct NguyenLieuDto: Decodable, Identifiable {
    let id: String
    let ten: String
    let donViTinh: String?
    let giaNhap: Double
    var ngungSuDung: Bool
    let thuTu: Int
    /// Liên kết tồn kho bán hàng — màn sửa nguyên liệu (NguyenLieuEditSheet) KHÔNG cho sửa 2
    /// field này, chỉ đọc rồi gửi lại y nguyên khi Update, tránh vô tình xoá mất liên kết tồn kho
    /// (UpdateAsync bên Backend ghi đè toàn bộ field, thiếu 2 field này sẽ set về null/0).
    let nguyenLieuBanHangId: String?
    let heSoQuyDoiBanHang: Double?
    /// Mua qua Shopee (giỏ cam), ghim lên đầu màn Giá nguyên liệu — optional để không vỡ khi backend cũ chưa trả field.
    var muaShopee: Bool?
    /// Đang quản lý số lượng realtime — optional để không vỡ khi backend cũ chưa trả field.
    var quanLyTonKho: Bool?
    /// Tồn kho của nguyên liệu bán hàng đã nối, theo ĐƠN VỊ BÁN (vd 48 lon) — chỉ đọc, nil khi chưa nối.
    var tonKhoBanHang: Double?
    let donViTinhBanHang: String?
    /// Còn bán được bao nhiêu ly size chuẩn (backend tính) — nil khi tồn < 0 (−9999 = chưa theo dõi).
    var soLyConLai: Int?
    /// 1 = Nguyên liệu (đồ ăn/uống), 2 = Vật liệu (vật tư/bao bì/máy móc), 3 = Chi phí khác. Nil = chưa phân loại.
    var phanLoai: Int?
}

struct NguyenLieuCreateRequest: Encodable {
    let ten: String
}

/// Dùng cho Create/Update đầy đủ field (NguyenLieuEditSheet) — khác NguyenLieuCreateRequest (chỉ có
/// Ten, dùng cho flow thêm nhanh trong AddExpenseSheet).
struct NguyenLieuUpdateRequest: Encodable {
    let ten: String
    let donViTinh: String?
    let giaNhap: Double
    let ngungSuDung: Bool
    let thuTu: Int
    let nguyenLieuBanHangId: String?
    let heSoQuyDoiBanHang: Double?
    let phanLoai: Int?
}

// ---- Công việc nội bộ ----

struct CongViecNoiBoDto: Decodable, Identifiable {
    let id: String
    let ten: String
    let daHoanThanh: Bool
    let ngayGio: String?
    /// Ngày hư = lúc tick xong + xNgayCanhBao (server tính). nil khi chưa xong hoặc không đặt số ngày.
    var ngayCanhBao: String? = nil
    /// Số ngày từ lúc hoàn thành tới khi hư (nil/0 = không cảnh báo).
    var xNgayCanhBao: Int? = nil
    /// Lần sửa gần nhất (server ghi). Việc đang "cần làm" ≈ lúc bỏ tick (đổi tên/số ngày cũng cập nhật).
    var lastModified: String? = nil
}

struct CongViecNoiBoRequest: Encodable {
    let ten: String
    let daHoanThanh: Bool
    let ngayGio: String?
    /// nil = không gửi → server giữ giá trị cũ; 0 = tắt cảnh báo.
    var xNgayCanhBao: Int? = nil
}

// ---- Lịch sử thông báo nội bộ (icon chuông, tab Hoá đơn) — thay Discord từ 2026-10-03 ----

struct ThongBaoNoiBoDto: Decodable, Identifiable {
    let id: String
    let loai: String
    let noiDung: String
    let mau: Int
    let hoaDonId: String?
    let taoLuc: String
    let daXem: Bool
}

// ---- Thông báo/khuyến mãi (app khách AppDatHangIOS đọc qua ThongBaoService, quản trị ở đây) ----

struct ThongBaoQuanDto: Codable, Identifiable {
    let id: String
    var tieude: String
    var noiDung: String
    var dangHoatDong: Bool
    let ngayTao: String?
}

struct ThongBaoQuanRequest: Encodable {
    let tieude: String
    let noiDung: String
    let dangHoatDong: Bool
}

// Phân bố số đơn/doanh thu theo giờ trong ngày — dùng để nhận ra khung giờ vắng khách trước khi
// cấu hình voucher DieuKien=KhungGioThapDiem. Xem GioThapDiemView + ThongKeService.
struct PhanBoDonTheoGioItemDto: Codable, Identifiable {
    var id: Int { gio }
    let gio: Int
    let soDon: Int
    let doanhThu: Double
}

// Phân bố doanh thu theo thứ trong tuần (1=Thứ Hai...7=Chủ Nhật, ISO) — xem GioThapDiemView.
struct PhanBoDoanhThuTheoThuItemDto: Codable, Identifiable {
    var id: Int { thu }
    let thu: Int
    let soDon: Int
    let doanhThu: Double
}

// Doanh thu theo tháng (N tháng gần đây) — xem BaoHoaView + ThongKeService.GetDoanhThuTheoThangAsync.
struct DoanhThuTheoThangItemDto: Codable, Identifiable {
    var id: String { "\(nam)-\(thang)" }
    let thang: Int
    let nam: Int
    let soDon: Int
    let doanhThu: Double
}

// Tỷ lệ khách có đơn ở tháng N-1 quay lại đặt tiếp ở tháng N — xem BaoHoaView +
// ThongKeService.GetTyLeKhachQuayLaiTheoThangAsync.
struct TyLeKhachQuayLaiThangItemDto: Codable, Identifiable {
    var id: String { "\(nam)-\(thang)" }
    let thang: Int
    let nam: Int
    let soKhachThangTruoc: Int
    let soKhachQuayLai: Int
    let tyLeQuayLai: Double
}

// Bán kính ship trung bình theo tháng — đọc từ data.json của Bản đồ khách hàng (field
// shipRadiusTrend, tính sẵn ở scripts/build-customer-map.py), KHÔNG qua Backend API. Xem BaoHoaView.
struct ShipRadiusThangItemDto: Codable, Identifiable {
    var id: String { "\(nam)-\(thang)" }
    let thang: Int
    let nam: Int
    let soDon: Int
    let banKinhTrungBinhKm: Double
}

// Vị trí khách hàng cho Bản đồ khách hàng — đọc thẳng từ DB (KhachHangAddresses.Lat/Long) qua
// GET /api/Map/customers, KHÔNG qua crawl ngoài platform nữa (xem MapService.GetCustomersAsync).
struct MapCustomerDto: Codable {
    let lat: Double
    let long: Double
    let seasonal: Bool
    // 18/11/2026: thẻ khách khi chạm chấm + tên khi phóng to. Optional: bản khach.json lưu máy cũ không có.
    var khachHangId: String?
    var ten: String?
    var soDienThoai: String?
    var diaChi: String?
    var nguonKhach: String?
    var soDon: Int?
    /// ISO "2026-11-18T14:08:58.93" (giờ VN) — chỉ dùng phần ngày.
    var muaGanNhat: String?
}

/// Địa danh gán tay trên bản đồ offline (công an, UBND, cây xăng, chuỗi bán lẻ…) — id nil = thêm.
/// PUT /api/Map/toa-do-khach — GPS máy (đứng tại nhà khách) → địa chỉ khách.
struct LuuToaDoKhachRequest: Encodable {
    let khachHangId: String
    let diaChi: String
    let lat: Double
    let long: Double
}

struct LuuDiaDanhBanDoRequest: Encodable {
    var id: String?
    var ten: String
    var loai: String
    var lat: Double
    var long: Double
    /// 18/12/2026 — "" = xoá; server bản cũ bỏ qua.
    var soNha: String
    var tenDuong: String
}

/// Lớp tên đường trên Bản đồ khách hàng — GET /api/Map/ten-duong. `diem` là các cặp [lat, lng]:
/// 1 điểm = chỉ đặt nhãn, nhiều điểm = đường. `tuDong` = server tự suy từ địa chỉ khách (chỉ đặt
/// nhãn dọc đường, không vẽ nét vì điểm là nhà khách, không phải tim đường); false = nhân viên vẽ tay.
struct MapTenDuongDto: Decodable, Identifiable, Equatable {
    let id: String
    let ten: String
    let diem: [[Double]]
    let tuDong: Bool
    let soKhach: Int
}

/// PUT /api/Map/ban-do/gan-ten — đặt tên cho đoạn đường OSM (noiDai: cả các đoạn thẳng nối tiếp).
struct GanTenDuongOsmRequest: Encodable {
    var wayId: Int64
    var noiDai: Bool = true
    var tenDuongId: String?
    var ten: String?
    /// true = đoạn này không phải đường đó (bỏ tên tự suy sai).
    var khongTen: Bool = false
    /// Chọn nhiều khúc: server gán đúng các khúc này (bỏ qua wayId/noiDai).
    var wayIds: [Int64]? = nil
}

/// Số nhà gán tay trên bản đồ offline. id nil = thêm mới.
struct LuuSoNhaBanDoRequest: Encodable {
    var id: String?
    var so: String
    var lat: Double
    var long: Double
}

/// Đường/hẻm OSM còn thiếu, nhân viên vẽ trên bản đồ offline (id nil = thêm). diem = [[lat, lng], ...].
struct LuuDuongVeBanDoRequest: Encodable {
    var id: String?
    var diem: [[Double]]
    /// Có thì đặt luôn tên (khoá) — lưu từ gợi ý hẻm.
    var ten: String? = nil
}

/// Tẩy đường sai (02/12/2026): net = các nét ngón tay quét [[lat, lng]…]; wayId (net rỗng) = xoá cả 1 khúc.
struct TayDuongBanDoRequest: Encodable {
    var net: [[[Double]]] = []
    var banKinhM: Double = 0
    var wayId: Int64? = nil
}

struct LuuDuongVeRequest: Encodable {
    var tenDuongId: String?
    var ten: String?
    /// Rỗng = xoá nét vẽ tay (trở về tự suy).
    var diem: [[Double]]
}

// ---- Voucher app khách (AppDatHangIOS) ----

struct VoucherDto: Codable, Identifiable {
    let id: String
    var ma: String
    var ten: String
    var moTa: String?
    var soTienGiam: Double
    // "SoTien" (mặc định) | "PhanTram" — xem VoucherLoaiGiam bên Backend.
    var loaiGiam: String = "SoTien"
    var phanTramGiam: Double?
    // Trần giảm tối đa — chỉ có ý nghĩa khi loaiGiam == "PhanTram".
    var giamToiDa: Double?
    var donToiThieu: Double?
    // "DonDauTien" | "SinhNhat" | "DonToiThieu" | "KhongDieuKien" | "DonThuN" | "QuayLai" |
    // "KhungGioThapDiem" — xem VoucherDieuKien bên Backend.
    var dieuKien: String
    // Chỉ có ý nghĩa khi dieuKien == "DonThuN" — áp dụng đúng đơn thứ N (N>=2, N=1 dùng DonDauTien).
    var soDonApDung: Int?
    // Chỉ có ý nghĩa khi dieuKien == "KhungGioThapDiem" — giờ trong ngày, 0-23.
    var gioBatDau: Int?
    var gioKetThuc: Int?
    // Chỉ có ý nghĩa khi dieuKien == "KhungGioThapDiem" — "1,3,5" = T2/T4/T6 (1=T2...7=CN), nil/rỗng
    // = mọi thứ. Xem VoucherEntity.ThuTrongTuan bên Backend.
    var thuTrongTuan: String?
    // Chỉ có ý nghĩa khi dieuKien == "SoLuongToiThieu" — số ly tối thiểu (không tính topping). Xem
    // VoucherEntity.SoLuongToiThieu bên Backend.
    var soLuongToiThieu: Int?
    // Điều kiện PHỤ khác — true = đơn phải có ít nhất 1 dòng biến thể Size L. Xem
    // VoucherEntity.YeuCauSizeL bên Backend.
    var yeuCauSizeL: Bool = false
    // Điều kiện PHỤ cộng thêm vào dieuKien — nil = không giới hạn hạng. "Kim Cương"|"Vàng"|"Bạc"|
    // "Thành Viên", xem HangKhachHang bên Backend.
    var hangToiThieu: String?
    // "TangDoanhThu" | "GiuChan" — nhãn kinh doanh, không ảnh hưởng logic áp dụng. Xem
    // VoucherMucDich bên Backend.
    var mucDich: String?
    var dangHoatDong: Bool
    // Khoảng NGÀY hiệu lực — nil = không giới hạn. Dạng "yyyy-MM-dd" (KHÔNG dùng kiểu Date: JSONDecoder
    // trần không set dateDecodingStrategy, 1 field Date lỗi decode là hỏng cả struct — xem
    // VoucherDto.cs bên Backend / DateNavFormat.queryDate).
    var ngayBatDau: String?
    var ngayKetThuc: String?
    // Số ngày hiện trước cho khách thấy dạng "sắp diễn ra" — chỉ có ý nghĩa khi có ngayBatDau.
    var soNgayHienTruoc: Int?
    // true = khoảng ngày lặp lại hằng năm, chỉ ngày/tháng có nghĩa (năm trong ngayBatDau/ngayKetThuc
    // bị bỏ qua bên Backend).
    var lapLaiHangNam: Bool = false
    /// Số thứ tự staff tự nhập để xếp voucher ở tab Ưu đãi app khách (nhỏ trước), nil = chưa đặt.
    var thuTu: Int?
    // 2 field Backend TÍNH SẴN (VoucherService.GiaiThichDieuKienChoStaff/CanhBaoSoLanChoStaff) — CHỈ
    // HIỂN THỊ Ở ĐÂY, đừng tự switch theo dieuKien để suy diễn lại (bài học 2026-09-28: bản cũ từng tự
    // hardcode các mô tả này trong VoucherListView, lệch khỏi logic thật ở Backend mà không ai phát
    // hiện tới khi staff thấy label sai ngay trên app).
    var giaiThichDieuKien: String?
    var canhBaoSoLan: String?
    // Cũng do Backend tính sẵn (VoucherService.NhanGiamChoStaff, 28/12/2026): "-5.000đ", "-10%", "đến -30.000đ" (Voucher Tết
    // theo bậc), "Theo từng khách"… — trước app tự ghép "-{soTienGiam}đ" nên voucher tiền riêng từng khách hiện "-0đ".
    var nhanGiam: String?
    // true = số tiền gán riêng từng khách lúc phát (tích điểm/Top tháng, Mời bạn, trò chơi) — soTienGiam chỉ là 0.
    var soTienTheoKhach: Bool?
    // Bậc giảm theo giá trị đơn (Voucher Tết) — đặt trên máy chủ, form chỉ hiện, không sửa. nil = một mức.
    var bacGiam: [VoucherBacGiamDto]?
}

/// Khách đang giữ voucher tháng / Top (VoucherDangGiuDto bên Backend, 02/01/2027).
struct VoucherDangGiuDto: Decodable {
    let soKhach: Int
    let tongTien: Double
    /// "2027-01-31T00:00:00"
    let hanDung: String?
    let khachs: [VoucherDangGiuKhachDto]

    /// "31/01"
    var hanNgan: String? {
        guard let phan = hanDung?.prefix(10).split(separator: "-"), phan.count == 3 else { return nil }
        return "\(phan[2])/\(phan[1])"
    }
}

struct VoucherDangGiuKhachDto: Decodable, Identifiable {
    let khachHangId: String
    let ten: String
    let soDienThoai: String?
    let tongTien: Double
    let vouchers: [VoucherDangGiuDongDto]
    var id: String { khachHangId }
}

struct VoucherDangGiuDongDto: Decodable {
    let ten: String
    let soTien: Double
}

enum VoucherDangGiuLoi: Error {
    case mayChuChuaCo, taiLoi

    var cau: String {
        switch self {
        case .mayChuChuaCo: return "Máy chủ chưa cập nhật mục này"
        case .taiLoi: return "Chưa tải được danh sách"
        }
    }
}

/// 1 bậc của voucher giảm theo giá trị đơn: đơn từ donTu thì giảm giam (VoucherBacGiamDto bên Backend).
struct VoucherBacGiamDto: Codable, Hashable {
    let donTu: Double
    let giam: Double
}

struct VoucherRequest: Encodable {
    let ma: String
    let ten: String
    let moTa: String?
    let soTienGiam: Double
    let loaiGiam: String
    let phanTramGiam: Double?
    let giamToiDa: Double?
    let donToiThieu: Double?
    let dieuKien: String
    let soDonApDung: Int?
    let gioBatDau: Int?
    let gioKetThuc: Int?
    let thuTrongTuan: String?
    let soLuongToiThieu: Int?
    let yeuCauSizeL: Bool
    let mucDich: String?
    let hangToiThieu: String?
    let dangHoatDong: Bool
    let ngayBatDau: String?
    let ngayKetThuc: String?
    let soNgayHienTruoc: Int?
    let lapLaiHangNam: Bool
    let thuTu: Int?
}

// ---- Cấu hình ngưỡng/số tiền gamification (app khách AppDatHangIOS) ----

struct VongQuayPhanThuongDto: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var label: String
    var trongSo: Int
    var thuong: Double
}

/// GET/PUT api/cau-hinh/thong-bao-nhan-vien — push + chuông của AppNhanVienIOS. phanLoai = khoá đang
/// BẬT (Ship, AppDatHang, App, Mh, Mv, TaiCho, Khac).
struct CauHinhThongBaoNhanVienDto: Codable {
    var phanLoai: [String]
    var tao: Bool
    var sua: Bool
    var xoa: Bool
    /// Chỉ đọc (30/12/2026): true = bộ riêng của người đang chọn; false = người đó đang theo bộ chung ("Khác").
    var rieng: Bool?
}

/// GET api/cau-hinh/thong-bao-nhan-vien/tai-khoan — nhân viên đang được đăng nhập, để chỉnh thông báo từng người.
struct TaiKhoanThongBaoNhanVienDto: Codable, Hashable {
    let tenDangNhap: String
    let ten: String
}

/// GET api/thong-bao-may — các loại push của máy này, nhóm + chữ do backend trả.
struct ThongBaoMayDto: Codable {
    var nhom: [ThongBaoMayNhomDto]
}

struct ThongBaoMayNhomDto: Codable {
    var ten: String
    var muc: [ThongBaoMayMucDto]
}

struct ThongBaoMayMucDto: Codable {
    var khoa: String
    var ten: String
    var bat: Bool
}

struct GamificationConfigDto: Codable {
    var vongQuayPhanThuong: [VongQuayPhanThuongDto]
    // Phí ship app khách (28/12/2026) — optional như Mời bạn: backend cũ chưa có thì nil, màn ẩn mục này.
    var shipPhiMoiDon: Double? = nil
    var shipSoLyMienPhi: Int? = nil
    var shipMienPhiMoiDon: Bool? = nil
    var shipMienPhiDenNgay: String? = nil // "yyyy-MM-dd", miễn phí đến HẾT ngày này
    // Giờ mở/đóng cửa (0-24) — app khách dùng chặn đặt hàng ngoài giờ, GioThapDiemView dùng tính
    // gợi ý khung giờ vắng khách chính xác hơn.
    var gioMoCua: Int
    var gioDongCua: Int
    var phutMoCua: Int? = nil
    var phutDongCua: Int? = nil
    // Điểm danh nhận Xu (chu kỳ 7 ngày) — ngày 1-6 giống nhau, ngày 7 thưởng đậm hơn.
    var diemDanhThuongThuong: Double
    var diemDanhThuongNgay7: Double
    // Hotline quán — app khách (AppDatHangIOS) hiện cho khách gọi khi cần huỷ đơn (2026-09-28, khách
    // không tự huỷ đơn được nữa, giống Long Châu: chỉ có thể liên hệ nhân viên).
    var hotlineQuan: String
    // Mời bạn (02/12/2026) — "xu…" là giá trị VOUCHER từ 22/12/2026, giữ tên cũ theo backend. Optional: backend cũ chưa có thì nil, gửi lại bỏ qua (giữ nguyên ở server).
    var moiBanBat: Bool? = nil
    var moiBanXuNguoiMoi: Double? = nil
    var moiBanXuNguoiDuocMoi: Double? = nil
    var moiBanDonToiThieu: Double? = nil
    var moiBanToiDaMoiThang: Int? = nil
}

// ---- Thống kê (port từ TraSuaApp.Desktop ThongKeTabControl — nguồn chính xác, KHÔNG dùng
// TraSuaApp.Mobile/Pages/ThongKe.cshtml vì trang đó không còn liên kết từ navbar) ----

struct NamedAmountDto: Decodable, Identifiable {
    let ten: String
    let soTien: Double
    /// Khoá gộp thật (ChiTieuItemDto.NguyenLieuId ở backend) — dùng để khớp lại đúng nhóm khi bấm
    /// xem chi tiết, KHÔNG so bằng `ten` (chữ tự do, có thể lệch hoa/thường giữa các lần nhập).
    var nguyenLieuId: String? = nil
    var id: String { ten }
}

struct DoanhThuItemDto: Decodable, Identifiable {
    let ten: String
    let doanhThu: Double
    var id: String { ten }
}

struct KhachTienDto: Decodable, Identifiable {
    let khachHangId: String?
    let tenKhachHang: String
    let soTien: Double
    var id: String { tenKhachHang }
}

struct CongNoItemDto: Decodable, Identifiable {
    let khachHangId: String?
    let hoaDonId: String?
    let ngayGio: String?
    let tenKhachHang: String
    let soTienNo: Double
    var id: String { hoaDonId ?? (khachHangId ?? tenKhachHang) }
}

struct DonChuaThanhToanItemDto: Decodable, Identifiable {
    let khachHangId: String?
    let hoaDonId: String?
    let tenKhachHang: String
    let soTien: Double
    var id: String { hoaDonId ?? (khachHangId ?? tenKhachHang) }
}

struct TongNoItemDto: Decodable, Identifiable {
    let khachHangId: String?
    let tenKhachHang: String
    let tongConLai: Double
    var id: String { khachHangId ?? tenKhachHang }
}

struct ThongKeChiTieuDto: Decodable {
    let chiTieuNgay: Double
    let danhSachChiTieuNgay: [NamedAmountDto]
    let chiTieuThang: Double
    let danhSachChiTieuThang: [NamedAmountDto]
}

struct ThongKeCongNoDto: Decodable {
    let tongCongNoNgay: Double
    let danhSachCongNoNgay: [CongNoItemDto]
}

struct ThongKeThanhToanDto: Decodable {
    let tongTienMat: Double
    let tongChuyenKhoan: Double
    /// Phần khách trả bằng Xu (ví) — không phải tiền thật, KHÔNG cộng vào tổng thẻ Thanh toán.
    /// Optional: backend cũ chưa trả trường này.
    let tongViXu: Double?
    /// Tiền thật khách nạp Xu qua chuyển khoản (không gắn hoá đơn) — CK + Nạp Xu = tiền vào ngân hàng.
    /// KHÔNG cộng vào tổng thẻ Thanh toán, không liên quan Kiểm tiền. Optional như trên.
    let tongNapXu: Double?
    /// Nạp Xu bằng TIỀN MẶT qua nhân viên lúc SePay dừng (mã NVTM-) — tiền nằm trong két nhưng không thuộc đơn nào.
    /// Hiện trong dòng "Nạp Xu" gộp (NapXuRow, bấm mở tiền mặt/chuyển khoản); KHÔNG cộng vào tổng thẻ, KHÔNG cộng vào Kiểm tiền (chủ quán 31/12/2026).
    var tongNapXuTienMat: Double? = nil
    let danhSachTienMat: [NamedAmountDto]
    /// Trong tongViXu: phần Xu QUÁN TẶNG (05/12/2026, không tính doanh thu); còn lại là Xu khách nạp. nil = backend cũ.
    var tongViXuThuong: Double? = nil
}

/// Card "Xu quán tặng" (05/12/2026) — GET /api/ThongKe/xu-quan-tang-{ngay,thang}: phần khách trả bằng Xu quán tặng của
/// các đơn trong kỳ, đúng số đã trừ khỏi Doanh thu. Nhóm theo loại đơn như card Giảm giá.
struct ThongKeXuQuanTangDto: Decodable {
    let tong: Double
    let nhom: [GiamGiaNhomDto]
}

struct ThanhToanChiTietItemDto: Decodable, Identifiable {
    let hoaDonId: String
    let tenKhachHang: String
    let ngayGio: String
    let soTien: Double
    var id: String { hoaDonId + ngayGio }
}

struct ThongKeDoanhThuNgayDto: Decodable {
    let tongDoanhThu: Double
    let danhSach: [DoanhThuItemDto]
}

struct ThongKeTraNoNgayDto: Decodable {
    let tongTraNoTaiQuan: Double
    let tongTraNoShipper: Double
    let traNoTaiQuan: [KhachTienDto]
    let traNoShipper: [KhachTienDto]
}

struct LuongShipperDto: Decodable {
    let doanhThuShip: Double
    let chiXang: Double
    let chiUng: Double
    /// false = người này không có mục "Ứng (Tên)" trừ vào lương (Khánh bỏ 27/12/2026) → ẩn dòng Ứng; nil = server cũ.
    let coUng: Bool?
    /// "TheoDoanhThu" | "CoDinh" | nil (server cũ chưa có) — lấy từ tài khoản của người đó.
    let kieuLuong: String?
    /// Thưởng làm đủ tháng, không nghỉ ngày nào (28/12/2026) — máy chủ tính sẵn, app chỉ cộng vào kết quả.
    let thuongDuThang: Double?
    /// Lý do hiện dưới dòng thưởng ("Nghỉ 2 ngày (5/1, 12/1)"); nil = tháng này không có dòng thưởng.
    let ghiChuDuThang: String?
}

/// GET /api/ngay-nghi/cau-hoi — xem HoiNgayNghiView. `ngay` gửi trả nguyên văn khi trả lời.
struct CauHoiNgayNghiDto: Decodable {
    let ngay: String
    let cauHoi: String
    let nhanViens: [NhanVienGiaoDto]
}

/// Người giao hàng = tài khoản có DiGiao (GET /api/TaiKhoan/nhan-vien-giao, 03/12/2026). Có kieuLuong thì có thẻ
/// "Tính lương <tên>" trong Trợ lý ảo — thêm nhân viên không phải sửa app.
struct NhanVienGiaoDto: Codable, Hashable {
    let id: String
    let ten: String
    let thuTu: Int
    let kieuLuong: String?
    let anhDaiDien: String?
}

struct ThongKeDonChuaThanhToanDto: Decodable {
    let tongChuaThanhToan: Double
    let danhSach: [DonChuaThanhToanItemDto]
}

struct GiamGiaItemDto: Decodable, Identifiable {
    let hoaDonId: String
    let tenKhachHang: String
    let soTien: Double
    var id: String { hoaDonId }
}

struct ThongKeGiamGiaDto: Decodable {
    let tongGiamGia: Double
    let tongDonQuan: Double
    let danhSachDonQuan: [GiamGiaItemDto]
    let tongDonApp: Double
    let danhSachDonApp: [GiamGiaItemDto]
    let tongDonMuaHo: Double
    let danhSachDonMuaHo: [GiamGiaItemDto]
    let nhom: [GiamGiaNhomDto]?
}

struct GiamGiaNhomDto: Decodable {
    let ten: String
    let tong: Double
    let danhSach: [GiamGiaItemDto]
}

struct TongNoDto: Decodable {
    let tongConLai: Double
    let danhSach: [TongNoItemDto]
}

struct IdOnlyRequest: Encodable { let id: String }
struct GanShipperRequest: Encodable { let id: String; let nguoiShip: String; let ngayShip: String; let ngayIn: String }

struct ActionResult { let success: Bool; let message: String?; var warnings: [String] = [] }

// ---- Khách hàng (tìm/tạo trong form thêm hoá đơn) ----

struct KhachHangPhoneDto: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    let soDienThoai: String
    let isDefault: Bool
}

struct KhachHangAddressDto: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    let diaChi: String
    let isDefault: Bool
    var ngayTao: String? = nil
}

/// KHÔNG dùng field "dienThoai"/"diaChi" (computed property phía server) — với kết quả từ
/// /api/KhachHang/search, backend build Phones/Addresses thủ công (KhachHangQueryService.SearchAsync)
/// và không set IsDefault, khiến 2 getter đó trả rỗng dù phones/addresses có dữ liệu. Luôn lấy trực
/// tiếp từ phones[0]/addresses[0] (server đã OrderByDescending IsDefault/LastModified sẵn).
extension KhachHangDto {
    /// Địa chỉ mặc định cho hoá đơn MỚI: cũ nhất theo ngayTao (nil = tạo trước khi có cột → cũ nhất).
    /// Hoà thì so id theo thứ tự SQL Server (nhóm cuối trước) — SequentialGuid mang mốc thời gian tạo.
    /// Khớp Desktop (RenderKhachChips).
    var diaChiCuNhat: String? {
        func sqlKey(_ id: String) -> String { id.lowercased().split(separator: "-").reversed().joined() }
        return addresses.min {
            let a = ($0.ngayTao ?? "", sqlKey($0.id)), b = ($1.ngayTao ?? "", sqlKey($1.id))
            return a < b
        }?.diaChi
    }
}

struct KhachHangDto: Codable, Identifiable {
    let id: String
    let ten: String
    let tenHienThi: String?
    let soDu: Double
    let duocNhanVoucher: Bool
    let phones: [KhachHangPhoneDto]
    let addresses: [KhachHangAddressDto]
    let facebookThreadId: String?
    /// Khách đến từ đâu: "Store" | "Quay" | "App" | "Shipper" (backend NguonKhachHang, 17/11/2026). Optional: bản
    /// backend cũ không trả. `var` có mặc định để 3 chỗ dựng payload bằng memberwise init không phải sửa (Decodable
    /// vẫn đọc `var` có giá trị mặc định).
    var nguonKhach: String? = nil
    /// Kênh khách nhóm Quầy hay đặt (Zalo/GoiDien/Messenger/Page/App) — backend tính, nil = chưa biết (24/12/2026).
    var kenhDat: String? = nil

    /// Khớp KhachHangTenHelper.TenHoaDon (Backend): ưu tiên tên hệ thống nếu KHÔNG phải là SĐT, rồi
    /// mới đến tên khách tự đặt trong app (TenHienThi) — khách đăng ký qua app mặc định Ten = SĐT.
    var tenHienThiUuTien: String {
        let tenHeThong = ten.trimmingCharacters(in: .whitespaces)
        if !tenHeThong.isEmpty, !KhachHangDto.laSoDienThoai(tenHeThong) { return tenHeThong }
        let tenTuDat = (tenHienThi ?? "").trimmingCharacters(in: .whitespaces)
        if !tenTuDat.isEmpty { return tenTuDat }
        return tenHeThong
    }

    private static func laSoDienThoai(_ s: String) -> Bool {
        var digits = 0
        for c in s {
            if c.isNumber { digits += 1 }
            else if c != "+" && c != " " && c != "." && c != "-" { return false }
        }
        return digits >= 8
    }
}

/// Khớp GraylistDto (Backend, 25/12/2026) — khách bị hạn chế Xu hộp quà. Xem GraylistView.
struct GraylistDto: Decodable {
    let xuHopQua: Int
    let khachs: [GraylistKhachDto]
}

/// Khớp BotVoucherDto (Backend, 27/12/2026) — công tắc bot voucher Shopee chạy trên máy dev. Giờ là giờ VN dạng
/// "2026-12-27T23:20:05.123" (không múi giờ).
struct BotVoucherDto: Decodable {
    let bat: Bool
    let suaLuc: String?
    /// Lần cuối bot trên máy dev hỏi máy chủ (bot hỏi mỗi phút).
    let mayHoiLuc: String?
    /// Bot hỏi trong 3 phút gần nhất.
    let mayDangChay: Bool
    /// Bot báo lỗi (vd không đọc được kênh Telegram). App không hiện nguyên văn — câu do bot soạn không dấu.
    let loi: String?
}

struct GraylistKhachDto: Decodable, Identifiable {
    var id: String { khachHangId }
    let khachHangId: String
    let ten: String
    let soDienThoai: String
    let ngayVao: String

    /// "2026-12-25T10:05:00" → "25/12/2026".
    var ngayVaoNgan: String { ngayVao.prefix(10).split(separator: "-").reversed().joined(separator: "/") }
}

/// Khớp GraylistDeXuatDto (Backend) — khách máy đề xuất cho Graylist; lyDo là số liệu máy chủ soạn sẵn, mỗi ý một dòng.
struct GraylistDeXuatDto: Decodable, Identifiable {
    var id: String { khachHangId }
    let khachHangId: String
    let ten: String
    let soDienThoai: String
    let lyDo: [String]
}

/// Khớp AnhKhachChoDuyetDto (Backend) — ảnh khách tự đặt trong app, chờ chủ quán duyệt (31/12/2026).
struct AnhKhachChoDuyetDto: Decodable, Identifiable {
    var id: String { khachHangId }
    let khachHangId: String
    let ten: String
    let soDienThoai: String
    let anhUrl: String
}

struct DuyetAnhKhachRequest: Encodable {
    let anhUrl: String
    let duyet: Bool
}

struct KhachHangCreateRequest: Encodable {
    let ten: String
    let duocNhanVoucher: Bool
    let phones: [KhachHangPhoneDto]
    let addresses: [KhachHangAddressDto]
}

/// Khớp MergeKhachHangDto (Backend) — gộp nhiều khách trùng làm 1, dùng cho màn quản trị Khách
/// hàng (KhachHangListView, thay GomKhach trong KhachHangWindow bên Desktop). Không thể hoàn tác.
struct MergeKhachHangRequest: Encodable {
    let keepId: String
    let mergeIds: [String]
    let ten: String
    let soDienThoais: [String]
    let diaChis: [String]
}

/// Lịch sử giao dịch Ví (Xu) của khách — CHỈ ĐỌC, không còn cho chỉnh tay từ 27/9 (mọi thay đổi số
/// dư đi qua nghiệp vụ tự động: thanh toán/hoàn tiền/gamification). Khớp ViGiaoDichDto (Backend).
struct ViGiaoDichDto: Decodable, Identifiable {
    let id: String
    let soTienThayDoi: Double
    let soDuTruoc: Double
    let soDuSau: Double
    let tenLoai: String
    let thoiGian: String
    let ghiChu: String?
}

/// Khớp KhachHangLichSuItemDto (Backend) — 1 dòng món đã mua trong màn Lịch sử mua hàng theo khách.
struct KhachHangLichSuItemDto: Decodable, Identifiable {
    var id: String { "\(hoaDonId)|\(tenSanPham)|\(tenBienThe)|\(ngayGio)" }
    let hoaDonId: String
    let ngayGio: String
    let tenSanPham: String
    let tenBienThe: String
    let soLuong: Double
    let donGia: Double
    let thanhTien: Double
    let noteText: String?
}

struct KhachHangFavoriteItemDto: Decodable, Identifiable {
    var id: String { "\(tenSanPham)|\(tenBienThe)" }
    let tenSanPham: String
    let tenBienThe: String
}

/// Khách hay gọi trước 7h (nút "Đơn 7h") — khớp HoaDonTabControl.Board.cs (Desktop):
/// KhachGoiSomAsync + OpenKhachGoiSom (SetPhanLoai(Ship) + PreFillKhachHang kèm món cuối).
struct KhachHangGoiSomDto: Decodable, Identifiable {
    let khachHangId: String
    let ten: String
    let soLan: Int
    let tenSanPham: String
    let tenBienThe: String
    let laKhachMoi: Bool
    /// Ảnh khách hoặc hình con vật — máy chủ chọn (ConVatKhach); máy chủ bản cũ chưa gửi thì nil.
    var anh: String? = nil
    var id: String { khachHangId }
}

// ---- Bắt đơn App (store shippershipping) ----
// Khớp GetDonAsync (Desktop, HoaDonTabControl.Board.cs): /api/AppOrder/list → chọn 1 đơn →
// /api/AppOrder/detail/{id} trả sẵn HoaDonDto với ChiTietHoaDons đã map SanPhamBienTheId thật
// (AppOrderService.ParseHoaDon/MapBienThe phía server) — client chỉ cần add thẳng, không tự map lại.

struct AppOrderSummaryDto: Decodable, Identifiable {
    let id: String
    let code: String
    let customerName: String
    let address: String
    let note: String
    let total: Double
    let displayTime: String
    /// Đã có HoaDon nào (MaHoaDon = code, PhanLoai App) trong hệ thống chưa — đơn đã "bắt" rồi.
    let isImported: Bool
    /// Tên shipper (driver store) đã nhận đơn — nil nếu đơn chưa có ai nhận.
    let shipperName: String?
}

struct AppOrderChiTietToppingDto: Decodable {
    let id: String
    let ten: String
    let gia: Double
    let soLuong: Int
}

struct AppOrderChiTietDto: Decodable {
    let sanPhamBienTheId: String
    let tenSanPham: String
    let tenBienThe: String
    let donGia: Double
    let soLuong: Int
    let toppingDtos: [AppOrderChiTietToppingDto]?
}

struct AppOrderDetailDto: Decodable {
    let ghiChu: String?
    let chiTietHoaDons: [AppOrderChiTietDto]?
    /// Khách "<Tên> App" nội bộ đã khớp được driver store (MapShipperAsync, Backend) — nil nếu
    /// server chưa nhận diện được shipper. Thiếu field này khiến đơn bắt qua iOS trống shipper so
    /// với Desktop (vốn đọc thẳng cả HoaDonDto nên có sẵn).
    let khachHangId: String?
    /// Mã đơn store (= AppOrderSummaryDto.code) — PHẢI gửi lại khi tạo HoaDon, vì
    /// AppOrderService.MarkImportedAsync dò "Đã bắt đơn" bằng HoaDons.MaHoaDon. Thiếu field này
    /// làm mọi đơn bắt qua iOS lưu MaHoaDon=NULL, không bao giờ hiện badge (lỗi tới 14/10).
    let maHoaDon: String?
    /// Khách THẬT của đơn store (AppOrderService điền) — PHẢI gửi lại khi tạo HoaDon để backend tự
    /// thêm khách + địa chỉ + toạ độ (MapService.UpsertCustomerLocationAsync). Thiếu thì backend báo
    /// "Bắt đơn store thiếu SĐT khách" (lỗi tới 14/11, cùng kiểu vụ Desktop CopyFrom 12/11).
    let khachPhone: String?
    let khachTen: String?
    let khachDiaChi: String?
    let khachLat: Double?
    let khachLong: Double?

    var khachStore: AppOrderKhachStore {
        AppOrderKhachStore(khachPhone: khachPhone, khachTen: khachTen, khachDiaChi: khachDiaChi,
                           khachLat: khachLat, khachLong: khachLong)
    }
}

/// Khách thật của đơn store, chuyển nguyên từ AppOrderDetailDto sang HoaDonFullCreateRequest.
struct AppOrderKhachStore {
    let khachPhone: String?
    let khachTen: String?
    let khachDiaChi: String?
    let khachLat: Double?
    let khachLong: Double?
}

/// Khớp KhachHangInfoDto (Backend) — thông tin điểm/nợ/ví/voucher/món yêu thích khi chọn khách
/// trong form thêm hoá đơn. Field "soDu"/"tongNo"/"donKhac" khác tên với HoaDonDto (soDuVi/
/// tongNoKhachHang/tongDonKhacDangGiao) vì đây là 2 DTO backend riêng biệt — không đoán gộp.
struct KhachHangInfoDto: Decodable {
    let khachHangId: String
    let duocNhanVoucher: Bool
    let daNhanVoucher: Bool
    let diemThangNay: Int
    let diemThangTruoc: Int
    let soDu: Double
    let tongNo: Double
    let donKhac: Double
    let monGanDay: [KhachHangFavoriteItemDto]
    let monHayMua: [KhachHangFavoriteItemDto]
}

/// Giá riêng đã lưu theo khách (KhachHangGiaBan) — chỉ cần 2 field để build map áp giá tự động,
/// không cần fetch riêng theo khách vì backend không có filter, tải hết 1 lần rồi lọc local.
struct KhachHangGiaBanDto: Decodable {
    let khachHangId: String
    let sanPhamBienTheId: String
    let giaBan: Double
}

/// Bản đầy đủ cho màn quản trị Giá riêng (GiaRiengListView, thay GiaRiengWindow bên Desktop) —
/// khác KhachHangGiaBanDto (nhẹ, chỉ 3 field dùng để tự áp giá khi tạo đơn) ở chỗ có sẵn tên hiển
/// thị (server tự join) + giá hệ thống để so sánh, không cần tự join lại ở client.
struct GiaRiengAdminDto: Decodable, Identifiable {
    let id: String
    let khachHangId: String
    let sanPhamBienTheId: String
    let giaBan: Double
    let tenKhachHang: String?
    let tenSanPham: String?
    let tenBienThe: String?
    let giaBanHeThong: Double
}

/// Khớp KhachHangGiaBanDto (Backend) khi gửi lên POST /api/KhachHangGiaBan/upsert — server tự
/// khớp theo (khachHangId, sanPhamBienTheId): có rồi thì cập nhật giá, chưa có thì tạo mới với id
/// tự sinh (KhachHangGiaBanService.UpsertAsync), không cần gửi id.
struct GiaRiengUpsertRequest: Encodable {
    let khachHangId: String
    let sanPhamBienTheId: String
    let giaBan: Double
}

// ---- Sản phẩm / Topping (chọn món trong form thêm hoá đơn) ----

struct SanPhamBienTheDto: Decodable, Identifiable, Hashable {
    let id: String
    let sanPhamId: String
    let tenBienThe: String
    let giaBan: Double
    let macDinh: Bool
}

/// Ảnh menu chờ nhân viên chọn món — GET /api/SanPham/anh-cho-duyet.
struct AnhChoDuyetDto: Decodable, Identifiable {
    let ma: String
    let url: String
    /// Có = ảnh ĐƯA LẠI để duyệt lại (tên ảnh đang dùng) — tick sẵn các món đang dùng ảnh đó.
    var nguon: String? = nil
    var id: String { ma }
}

struct SanPhamDto: Decodable, Identifiable {
    let id: String
    let ten: String
    let ngungBan: Bool
    let tenNhomSanPham: String?
    let thuTu: Int
    let bienThe: [SanPhamBienTheDto]
    /// Chuỗi token đã chuẩn hoá sẵn từ server (SanPhamSearchHelper.BuildTimKiem: tên không dấu +
    /// tên liền không cách + viết tắt tự nhận diện ("ts") + VietTat tự đặt tay ("cfk"...), nối bằng
    /// ";"). Dùng để tìm món khớp Desktop (SanPhamMatchHelper.Search) thay vì so trực tiếp `ten`.
    let timKiem: String?
    /// Ảnh menu cho AppDatHangIOS (app khách đặt hàng) — nil nếu chưa có ảnh khớp/upload.
    let hinhAnh: String?
    /// Hiện trong dải "Món quán đề xuất" đầu tab Thực đơn của app khách — tối đa 5 món cùng lúc, đổi
    /// qua PATCH {id}/noi-bat (SanPhamCrudService.SetNoiBatAsync chặn số lượng ở server).
    let noiBat: Bool
    /// Ảnh NHỎ server tạo sẵn (rộng 320px) cho thumbnail/danh sách, ảnh GỐC nét cho chỗ xem to (19/11/2026, chủ quán:
    /// "chỗ nào hiển thị to thì dùng ảnh gốc, chỗ nào nhỏ thì ảnh nhỏ — không tải ảnh to rồi thu nhỏ"). Chỉ đọc từ server.
    var hinhAnhNho: String? = nil
    var hinhAnhGoc: String? = nil
    var anhNho: String? { hinhAnhNho ?? hinhAnh }
    var anhLon: String? { hinhAnhGoc ?? hinhAnh }
}

/// `Codable` (không chỉ Decodable) + `stt` để dùng chung cho cả chọn topping khi tạo hoá đơn
/// (chỉ đọc) và màn quản trị ToppingListView (thêm/sửa/xoá, thay ToppingWindow bên Desktop).
struct ToppingDto: Codable, Identifiable, Hashable {
    var id: String = "00000000-0000-0000-0000-000000000000"
    var ten: String
    var gia: Double
    var ngungBan: Bool
    var stt: Int = 0
}

// ---- Sản phẩm (quản trị — Menu > Sản phẩm, thay SanPhamWindow bên Desktop) ----

struct NhomSanPhamDto: Decodable, Identifiable, Hashable {
    let id: String
    let ten: String
}

/// Id = "00000000-0000-0000-0000-000000000000" cho biến thể MỚI chưa lưu — khớp quy ước server
/// (SanPhamCrudService.UpdateAsync coi Id rỗng là dòng cần insert, xem CLAUDE.md/EF migration liên quan).
struct SanPhamBienTheAdminDto: Codable, Identifiable, Hashable {
    var id: String = "00000000-0000-0000-0000-000000000000"
    var tenBienThe: String
    var giaBan: Double
    var macDinh: Bool
}

/// DTO đầy đủ cho màn quản trị Sản phẩm (SanPhamListView) — khác SanPhamDto (nhẹ, chỉ đọc, dùng
/// khi tạo hoá đơn) ở chỗ có đủ field để sửa (VietTat/KhongLenStore/NhomSanPhamId...).
struct SanPhamAdminDto: Codable, Identifiable {
    let id: String
    var ten: String
    var vietTat: String?
    var thuTu: Int
    var ngungBan: Bool
    var khongLenStore: Bool
    /// null/"" = "ly". Xem SanPhamDto.DonViTinh (Backend).
    var donViTinh: String?
    var nhomSanPhamId: String?
    var tenNhomSanPham: String?
    var storeStatus: String?
    var bienThe: [SanPhamBienTheAdminDto]
}

/// Khớp PushSanPhamToStoreRequestDto (Backend) — FinalPrice = giá biến thể rẻ nhất (Size chuẩn).
struct PushSanPhamToStoreRequest: Encodable {
    let sanPhamId: String
    let ten: String
    let finalPrice: Double
    let tenNhomSanPham: String?
}

/// Gợi ý tên đường khi nhập địa chỉ khách — cùng bảng TenDuong Desktop dùng cho TenDuongBox, xem
/// TenDuongTextField.swift.
/// `Codable` (không chỉ Decodable) để dùng chung cho gợi ý địa chỉ (TenDuongTextField, chỉ đọc)
/// và màn quản trị TenDuongListView (thêm/sửa/xoá, thay TenDuongWindow bên Desktop).
struct TenDuongDto: Codable, Identifiable, Hashable {
    var id: String = "00000000-0000-0000-0000-000000000000"
    var ten: String
}

// ---- Tạo hoá đơn đầy đủ (món + khách + giảm giá) ----
// Payload khớp HoaDonChiTietService.AddAsync (Backend): "id" của từng dòng chỉ dùng để liên kết
// topping cùng dòng qua chiTietHoaDonToppings[].chiTietHoaDonId, KHÔNG phải Id thật sẽ lưu (server
// tự sinh SequentialGuid riêng) — dùng UUID() cục bộ là đủ.

struct ChiTietHoaDonToppingCreateDto: Encodable {
    let chiTietHoaDonId: String
    let toppingId: String
    let ten: String
    let soLuong: Int
    let gia: Double
}

struct ChiTietHoaDonCreateDto: Encodable {
    let id: String
    let sanPhamBienTheId: String
    let soLuong: Int
    let donGia: Double
    let tenSanPham: String
    let tenBienThe: String
    let toppingText: String?
    let noteText: String?
}

struct HoaDonFullCreateRequest: Encodable {
    let phanLoai: String
    /// Chỉ có khi bắt đơn App — mã đơn store, xem AppOrderDetailDto.maHoaDon.
    var maHoaDon: String? = nil
    let tenBan: String?
    let khachHangId: String?
    let tenKhachHangText: String?
    let soDienThoaiText: String?
    let diaChiText: String?
    let ghiChu: String?
    let giamGia: Double
    let chiTietHoaDons: [ChiTietHoaDonCreateDto]
    let chiTietHoaDonToppings: [ChiTietHoaDonToppingCreateDto]
    /// Chỉ có khi bắt đơn App — khách thật từ store, xem AppOrderDetailDto.khachPhone.
    var khachPhone: String? = nil
    var khachTen: String? = nil
    var khachDiaChi: String? = nil
    var khachLat: Double? = nil
    var khachLong: Double? = nil
    /// Voucher tháng áp hộ khách (01/01/2027): true = áp, false = không áp (đơn đang áp thì gỡ) — khi đó giamGia KHÔNG gồm voucher,
    /// máy chủ tự cộng. nil = không đụng tới voucher.
    var apVoucherThang: Bool? = nil
}

// ---- Tạo hoá đơn mới ----
// Backend (HoaDonCrudService.CreateAsync) tự sinh Id (SequentialGuid) khi thiếu, tự set
// Ngay/NgayGio = giờ hiện tại. TenBan bắt buộc riêng cho "Tại Chỗ" (RequireTableMessage phía server).
struct IdOnlyDto: Decodable { let id: String }
struct CreateActionResult { let success: Bool; let message: String?; let id: String? }

// ---- Số dư AI (OpenRouter) — tab Menu ----
struct AiModelUsageDto: Decodable, Identifiable {
    let tinhNang: String
    let model: String
    var id: String { tinhNang }
}

struct AiBalanceDto: Decodable {
    let totalCredits: Double
    let totalUsage: Double
    let remaining: Double
    let moiThang: Double?      // tiêu 30 ngày gần nhất (backend 26/12/2026; server cũ không có → nil)
    let ngayConLai: Int?       // với tốc độ đó còn dùng được khoảng bao nhiêu ngày
    let modelUsages: [AiModelUsageDto]
}

/// GET /api/dashboard/sepay-han-muc — hạn mức giao dịch gói năm SePay, hiện dưới Số dư AI (26/12/2026).
struct SePayHanMucDto: Decodable {
    let daDung: Int
    let hanMuc: Int
    let conLai: Int
    let moiNgay: Double
    let ngayHet: String?       // "2027-07-21T00:00:00"
    let ngayConLai: Int?
}

// ---- Công tắc thông minh Tuya/Smart Life — GET /api/cong-tac (màn "Công tắc" ở Menu) ----

struct CongTacNutDto: Decodable, Hashable {
    let ma: String   // "switch_1"... — gửi nguyên lên backend khi bật/tắt
    let so: Int
    var bat: Bool
}

struct CongTacThietBiDto: Decodable, Identifiable, Hashable {
    let id: String
    let ten: String
    let online: Bool
    var nuts: [CongTacNutDto]
}

// ---- SQL nhanh (chỉ Admin) — POST /api/admin/query (màn "SQL nhanh" ở Menu > Công cụ) ----

struct AdminQueryRequestDto: Encodable { let sql: String }

struct AdminQueryResultDto: Decodable {
    let columns: [String]
    let rows: [[String: String?]]
    let coBiCat: Bool
}
