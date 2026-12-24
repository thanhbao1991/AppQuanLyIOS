import Foundation

// Model khớp DTO /api/suc-khoe/* (TraSuaApp.Share/Dtos/SucKhoeDtos.cs, JSON camelCase). Ngày giữ dạng chuỗi
// "yyyy-MM-ddTHH:mm:ss" giờ Việt Nam như máy chủ trả (đọc/ghi qua SKNgay), số thập phân là Double.

struct SKThanhVien: Codable, Identifiable, Hashable {
    var id: String?
    var hoTen: String
    var tenGoi: String?
    var namSinh: Int?
    var gioiTinh: String?
    var nhomMau: String?
    var chieuCaoCm: Double?
    var canNangKg: Double?
    var diUng: String?
    var benhNen: String?
    var ghiChu: String?
    var thuTu: Int?
    var soLanKham: Int?
    var lanKhamGanNhat: String?
    var ngayTaiKhamToi: String?

    var tenHienThi: String {
        if let tenGoi, !tenGoi.trimmingCharacters(in: .whitespaces).isEmpty { return tenGoi }
        return hoTen
    }

    var tuoi: Int? {
        guard let namSinh else { return nil }
        return Calendar.current.component(.year, from: Date()) - namSinh
    }
}

struct SKLanKhamTomTat: Codable, Identifiable, Hashable {
    let id: String
    let thanhVienId: String
    let ngayKham: String
    let coSoYTe: String?
    let bacSi: String?
    let chanDoan: String?
    let ngayBenh: Int?
    let ngayTaiKham: String?
    let soChiSo: Int
    let soBatThuong: Int
    let mucDoCaoNhat: Int
    let soTep: Int
}

struct SKLanKham: Codable {
    var id: String?
    var thanhVienId: String
    var ngayKham: String
    var coSoYTe: String?
    var bacSi: String?
    var chanDoan: String?
    var ngayKhoiPhat: String?
    var ngayTaiKham: String?
    var ghiChu: String?
    var ketQuas: [SKKetQua]
    var ngayBenh: Int?
    var teps: [SKTep]?
}

struct SKKetQua: Codable, Hashable {
    var id: String?
    var maChiSo: String
    var tenChiSo: String
    var tenTrenPhieu: String?
    var giaTri: Double?
    var giaTriChu: String?
    var donVi: String?
    var thamChieuThap: Double?
    var thamChieuCao: Double?
    var thamChieuChu: String?
    var thuTu: Int
    // máy chủ tính
    var daNhanDien: Bool?
    var nhom: String?
    var mucDo: Int?
    var mucDoTen: String?
    var giaiThich: String?
    var thamChieuThapDung: Double?
    var thamChieuCaoDung: Double?
    var thamChieuMacDinh: Bool?
    var giaTriTruoc: Double?
    var ngayTruoc: String?
    var chenhLech: Double?
    var phanTramThayDoi: Double?
    var xuHuong: String?

    /// Chữ hiện ở ô kết quả: giữ nguyên chữ in trên phiếu nếu có ("Âm tính", "< 5"), không thì số.
    var chuKetQua: String {
        if let giaTriChu, !giaTriChu.isEmpty { return giaTriChu }
        return SKSo.chu(giaTri)
    }

    /// "150 – 400", "≤ 5,2", "≥ 1" — khoảng đang dùng để đánh giá (của phiếu, hoặc mặc định).
    var chuThamChieu: String? {
        if let thamChieuChu, !thamChieuChu.isEmpty { return thamChieuChu }
        return SKSo.khoang(thamChieuThapDung ?? thamChieuThap, thamChieuCaoDung ?? thamChieuCao)
    }
}

struct SKTep: Codable, Identifiable, Hashable {
    let id: String
    let tenTep: String
    let loaiNoiDung: String
    let kichThuoc: Int
    let ngayTao: String

    var laPdf: Bool { loaiNoiDung.lowercased().contains("pdf") }
}

struct SKPhieuDoc: Codable {
    let ngayKham: String?
    let coSoYTe: String?
    let bacSi: String?
    let chanDoan: String?
    let hoTenTrenPhieu: String?
    let namSinhTrenPhieu: Int?
    let gioiTinhTrenPhieu: String?
    let ketQuas: [SKKetQua]
    let ghiChu: [String]
}

struct SKDiem: Codable, Hashable {
    let lanKhamId: String
    let ngay: String
    let giaTri: Double
    let mucDo: Int
    let ngayBenh: Int?
}

struct SKXuHuong: Codable, Identifiable, Hashable {
    let maChiSo: String
    let tenChiSo: String
    let tenNgan: String
    let nhom: String?
    let donVi: String?
    let thamChieuThap: Double?
    let thamChieuCao: Double?
    let xuHuong: String
    let xuHuongTen: String
    let mucDoMoiNhat: Int
    let quanTrong: Bool
    let diem: [SKDiem]

    var id: String { maChiSo }
}

struct SKCanhBao: Codable, Hashable {
    let mucDo: Int
    let tieuDe: String
    let noiDung: String
}

struct SKDongTomTat: Codable, Hashable {
    let maChiSo: String
    let tenChiSo: String
    let noiDung: String
    let mucDo: Int
    let xuHuong: String?
}

struct SKTomTat: Codable {
    let tongQuan: String
    let mucDoTongQuan: Int
    let lanKhamMoiNhat: String?
    let ngayBenh: Int?
    let nghiSotXuatHuyet: Bool
    let canhBao: [SKCanhBao]
    let dong: [SKDongTomTat]
    let cauHoiBacSi: [String]
}

struct SKThuoc: Codable, Identifiable, Hashable {
    var id: String?
    var thanhVienId: String
    var lanKhamId: String?
    var tenThuoc: String
    var hoatChat: String?
    var hamLuong: String?
    var lieuDung: String?
    var gioUong: [String]
    var ngayBatDau: String
    var ngayKetThuc: String?
    var nhacUong: Bool
    var ghiChu: String?
    var dangDung: Bool?
    var nhomThuoc: [String]?
}

struct SKCanhBaoThuoc: Codable, Hashable {
    let mucDo: Int
    let tieuDe: String
    let noiDung: String
    let thuocIds: [String]
}

struct SKTuThuoc: Codable {
    let thuocs: [SKThuoc]
    let canhBao: [SKCanhBaoThuoc]
}

struct SKHoatChatGoiY: Codable, Hashable {
    let hoatChat: String
    let nhomThuoc: [String]
}

struct SKNhatKy: Codable, Identifiable, Hashable {
    var id: String?
    var thanhVienId: String
    var thoiGian: String
    var nhietDo: Double?
    var canNangKg: Double?
    var nhipTim: Int?
    var huyetApTamThu: Int?
    var huyetApTamTruong: Int?
    var spO2: Int?
    var nuocTieu: String?
    var phatBan: Bool
    var phuTayChan: Bool
    var xuatHuyet: Bool
    var dauBung: Bool
    var nonNhieu: Bool
    var luDu: Bool
    var khoTho: Bool
    var trieuChungKhac: String?
    var ghiChu: String?
    var mucDo: Int?
    var canhBao: [String]?
}

struct SKMuiTiem: Codable, Identifiable, Hashable {
    var id: String?
    var thanhVienId: String
    var tenVacXin: String
    var phongBenh: String?
    var muiThu: Int?
    var ngayTiem: String
    var soLo: String?
    var hangSanXuat: String?
    var noiTiem: String?
    var ngayHenMuiSau: String?
    var nhacHen: Bool
    var ghiChu: String?
}

struct SKNhacHen: Codable, Identifiable, Hashable {
    let loai: String
    let id: String
    let thanhVienId: String
    let tenThanhVien: String
    let thoiGian: String?
    let tieuDe: String
    let noiDung: String?
    let gioUong: [String]
    let ngayKetThuc: String?
}

struct SKChiSo: Codable, Identifiable, Hashable {
    let ma: String
    let ten: String
    let tenNgan: String
    let nhom: String
    let donVi: String?
    let dinhTinh: Bool
    let thamChieuThap: Double?
    let thamChieuCao: Double?

    var id: String { ma }
}

// MARK: - Ngày giờ

/// Máy chủ trả giờ Việt Nam KHÔNG kèm múi ("2026-12-25T08:30:00", có thể kèm phần lẻ giây) — đọc/ghi theo giờ VN.
enum SKNgay {
    static let vn: TimeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? TimeZone(secondsFromGMT: 7 * 3600)!

    static var lich: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = vn
        c.locale = Locale(identifier: "vi_VN")
        return c
    }

    private static func bo(_ mau: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = vn
        f.dateFormat = mau
        return f
    }

    private static let giay = bo("yyyy-MM-dd'T'HH:mm:ss")
    private static let ngay = bo("yyyy-MM-dd")

    static func doc(_ s: String?) -> Date? {
        guard let s, s.count >= 10 else { return nil }
        if s.count >= 19, let d = giay.date(from: String(s.prefix(19))) { return d }
        return ngay.date(from: String(s.prefix(10)))
    }

    /// Ghi để gửi máy chủ.
    static func viet(_ d: Date) -> String { giay.string(from: d) }

    /// Ghi phần ngày (00:00) để gửi máy chủ.
    static func vietNgay(_ d: Date) -> String { giay.string(from: lich.startOfDay(for: d)) }

    private static func hien(_ mau: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.timeZone = vn
        f.dateFormat = mau
        return f
    }

    private static let fNgay = hien("dd/MM/yyyy")
    private static let fNgayNgan = hien("dd/MM")
    private static let fGio = hien("HH:mm")
    private static let fThu = hien("EEEE")

    static func chuNgay(_ s: String?) -> String { doc(s).map { fNgay.string(from: $0) } ?? "" }
    static func chuNgay(_ d: Date) -> String { fNgay.string(from: d) }
    static func chuNgayNgan(_ s: String?) -> String { doc(s).map { fNgayNgan.string(from: $0) } ?? "" }
    static func chuNgayNgan(_ d: Date) -> String { fNgayNgan.string(from: d) }
    static func chuGio(_ s: String?) -> String { doc(s).map { fGio.string(from: $0) } ?? "" }

    /// "Hôm nay", "Ngày mai", "Thứ hai 30/12", "12/01/2027".
    static func chuGan(_ s: String?) -> String {
        guard let d = doc(s) else { return "" }
        let c = lich
        let lech = c.dateComponents([.day], from: c.startOfDay(for: Date()), to: c.startOfDay(for: d)).day ?? 0
        switch lech {
        case 0: return "Hôm nay"
        case 1: return "Ngày mai"
        case -1: return "Hôm qua"
        case 2...6: return fThu.string(from: d).capitalized(with: Locale(identifier: "vi_VN")) + " " + fNgayNgan.string(from: d)
        default: return fNgay.string(from: d)
        }
    }

    /// Số ngày từ hôm nay tới ngày đó (âm = đã qua).
    static func conMayNgay(_ s: String?) -> Int? {
        guard let d = doc(s) else { return nil }
        let c = lich
        return c.dateComponents([.day], from: c.startOfDay(for: Date()), to: c.startOfDay(for: d)).day
    }
}

// MARK: - Số

enum SKSo {
    private static func bo(_ le: Int) -> NumberFormatter {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = le
        return f
    }

    private static let le0 = bo(0)
    private static let le1 = bo(1)
    private static let le2 = bo(2)
    private static let le4 = bo(4)

    /// Hiển thị: làm tròn theo độ lớn (≥100: số nguyên, ≥10: 1 lẻ, còn lại 2 lẻ), dấu phẩy thập phân, không chấm nghìn.
    static func chu(_ v: Double?) -> String {
        guard let v else { return "" }
        let a = abs(v)
        let f = a >= 100 ? le0 : (a >= 10 ? le1 : le2)
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }

    /// Đủ 4 lẻ — dùng khi đưa số vào ô sửa (không mất chữ số khi lưu lại).
    static func chuDayDu(_ v: Double?) -> String {
        guard let v else { return "" }
        return le4.string(from: NSNumber(value: v)) ?? String(v)
    }

    static func khoang(_ thap: Double?, _ cao: Double?) -> String? {
        switch (thap, cao) {
        case let (t?, c?): return "\(chu(t)) – \(chu(c))"
        case let (t?, nil): return "≥ \(chu(t))"
        case let (nil, c?): return "≤ \(chu(c))"
        default: return nil
        }
    }

    /// Đọc số người dùng gõ ("37,5" hoặc "37.5"); rỗng/sai → nil.
    static func doc(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty else { return nil }
        return Double(t)
    }

    static func docNguyen(_ s: String) -> Int? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return nil }
        return Int(t)
    }
}

extension String {
    /// Chuỗi rỗng/toàn khoảng trắng → nil (gửi máy chủ).
    var skNil: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
