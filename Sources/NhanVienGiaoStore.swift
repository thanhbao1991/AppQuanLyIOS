import SwiftUI

/// Người giao hàng (03/12/2026) — đọc từ tài khoản (GET /api/TaiKhoan/nhan-vien-giao, TaiKhoans.DiGiao), không viết cứng
/// Khánh/Nhã. Dùng chung cho hộp chọn shipper (HoaDonDetailView), ảnh đại diện (ShipperAvatarView) và thẻ Tính lương
/// (TroLyView). Lưu bản gần nhất trên máy để mở app là có ngay; thêm nhân viên = thêm tài khoản trên server.
@MainActor
final class NhanVienGiaoStore: ObservableObject {
    static let shared = NhanVienGiaoStore()

    /// Cùng khoá TroLyView dùng trước đây — giữ để không mất bản đã lưu.
    static let khoaLuu = "troLy.nhanVienGiao.v1"

    static let macDinh: [NhanVienGiaoDto] = [
        NhanVienGiaoDto(id: "khanh", ten: "Khánh", thuTu: 1, kieuLuong: "CoDinh", anhDaiDien: nil),
        NhanVienGiaoDto(id: "nha", ten: "Nhã", thuTu: 2, kieuLuong: "CoDinh", anhDaiDien: nil),
    ]

    @Published private(set) var danhSach: [NhanVienGiaoDto]

    private init() {
        if let d = UserDefaults.standard.string(forKey: Self.khoaLuu)?.data(using: .utf8),
           let ds = try? JSONDecoder().decode([NhanVienGiaoDto].self, from: d), !ds.isEmpty {
            danhSach = ds
        } else {
            danhSach = Self.macDinh
        }
    }

    /// Lỗi mạng thì giữ danh sách đang có.
    func taiLai() async {
        guard let ds = await APIClient.shared.getNhanVienGiao(), !ds.isEmpty else { return }
        let sapXep = ds.sorted { $0.thuTu < $1.thuTu }
        if sapXep != danhSach { danhSach = sapXep }
        if let d = try? JSONEncoder().encode(sapXep), let s = String(data: d, encoding: .utf8) {
            UserDefaults.standard.set(s, forKey: Self.khoaLuu)
        }
    }

    func nguoi(_ ten: String) -> NhanVienGiaoDto? {
        danhSach.first { $0.ten.compare(ten, options: [.caseInsensitive]) == .orderedSame }
    }
}
