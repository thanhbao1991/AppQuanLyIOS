import SwiftUI

/// Công cụ tính lương shipper (Trợ lý ảo > Chi Phí, trước 28/10/2026 ở Menu > Công cụ) — không lưu gì lên server, chỉ đọc doanh thu đơn ship/
/// chi xăng/chi ứng của shipper trong 1 tháng (GET /api/ThongKe/luong-shipper-thang), phần tỉ lệ lợi
/// nhuận và lương hiện tại là input tại chỗ để thử nhiều kịch bản.
/// Từ 03/12/2026 công thức theo TaiKhoans.KieuLuong ("TheoDoanhThu" = kiểu Khánh, "CoDinh" = kiểu Nhã), áp cho mọi
/// nhân viên giao (thêm Hân). 2 kiểu tính KHÁC công thức hẳn nhau (không phải cùng 1 công thức đổi tham số):
///   - Khánh: doanhThuShip * tỉLệ - (lươngHiệnTại + thưởng + chiỨng)  — Khánh ứng trước lương/tỉ lệ, đối
///     soát bằng doanh thu ship trừ lại phần đã ứng.
///   - Nhã:   lươngHiệnTại + thưởng - chiỨng               — không liên quan doanh thu ship, không có tỉ lệ lợi nhuận.
/// ⛔ Chi xăng KHÔNG còn liên quan lương (chủ quán 31/12/2026) — bỏ khỏi công thức + dòng hiện, khớp AppNhanVienIOS (đã bỏ từ
/// 22/09/2026). Lương cứng ⛔ không lưu máy chủ: lưu trên máy này (AppStorage), mặc định theo `luongTheoTen` (y hệt AppNhanVien).
/// Dùng chung 1 view cho cả "Tính lương Khánh"/"Tính lương Nhã", chỉ khác `shipperTen` truyền vào.
/// 01/11/2026 (user): bung ngay trong Trợ lý ảo, không mở màn riêng; bỏ biểu đồ 6 tháng, bỏ sheet chi tiết từng
/// khoản. Đổi tháng bằng nút ‹ › tại chỗ (không dùng sheet chọn tháng — sheet gắn trong List bị đóng khi List vẽ lại).
/// Ô tỉ lệ / lương hiện tại giấu sau nút "⋯" (rất ít khi sửa).
struct TinhLuongView: View {
    let shipperTen: String

    /// Lương cố định (kiểu Nhã) hay theo doanh thu ship (kiểu Khánh) — lấy từ tài khoản (03/12/2026); server cũ chưa
    /// trả kieuLuong thì đoán theo tên như trước.
    private var isNha: Bool {
        if let k = luong?.kieuLuong { return k == "CoDinh" }
        return shipperTen == "Nhã"
    }

    @State private var currentDate = Date()
    @State private var luong: LuongShipperDto?
    @State private var hasLoaded = false
    /// Chặn lượt load cũ (đổi tháng nhanh) ghi đè, và báo khi tải lỗi thay vì hiện 0đ.
    @State private var loadFailed = false
    @State private var loadGeneration = 0
    /// Tỉ lệ + lương hiện tại: rất ít khi sửa (user 01/11/2026) — giấu sau nút "⋯", lưu trên máy theo từng shipper
    /// để lần sau mở không phải gõ lại.
    @AppStorage private var tiLeText: String
    @AppStorage private var luongHienTaiText: String
    @State private var moCaiDat = false

    init(shipperTen: String) {
        self.shipperTen = shipperTen
        _tiLeText = AppStorage(wrappedValue: "40", "tinhLuong.tiLe.\(shipperTen)")
        _luongHienTaiText = AppStorage(wrappedValue: Self.formatThousands(String(Int(Self.luongTheoTen[shipperTen] ?? 10_000_000))),
                                       "tinhLuong.luong.\(shipperTen)")
    }

    /// Lương cứng mặc định (chưa sửa ở "⋯" trên máy này) — chủ quán 30/12/2026: Hân 7tr. Y hệt CauHinhTaiKhoan.luongTheoTen bên
    /// AppNhanVienIOS để hai app ra cùng số. ⛔ Không đưa lên máy chủ (chủ quán 31/12/2026).
    static let luongTheoTen: [String: Double] = ["Hân": 7_000_000]

    private var tiLe: Double { (Double(tiLeText) ?? 0) / 100 }
    private var luongHienTai: Double { Double(luongHienTaiText.filter(\.isNumber)) ?? 0 }

    /// Gõ tới đâu format dấu chấm ngăn cách tới đó (kiểu "10.000.000") — chỉ giữ lại chữ số rồi
    /// nhóm lại bằng chính moneyFormatter đang dùng chung toàn app, không tạo formatter riêng.
    private static func formatThousands(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        guard let value = Int(digits) else { return "" }
        return HoaDonFormatting.moneyFormatter.string(from: NSNumber(value: value)) ?? digits
    }

    private var ketQua: Double? {
        guard let luong else { return nil }
        let thuong = luong.thuongDuThang ?? 0
        if isNha { return luongHienTai + thuong - luong.chiUng }
        return luong.doanhThuShip * tiLe - (luongHienTai + thuong + luong.chiUng)
    }

    private var tieuDeThang: String {
        let cal = Calendar.current
        return "Tháng \(cal.component(.month, from: currentDate))/\(cal.component(.year, from: currentDate))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { doiThang(-1) } label: { Image(systemName: "chevron.left") }
                    .disabled(!coTheLui)
                Spacer()
                Text(tieuDeThang).font(.subheadline.weight(.semibold))
                Spacer()
                Button { doiThang(1) } label: { Image(systemName: "chevron.right") }
                Button { khongHieuUng { moCaiDat.toggle() } } label: {
                    Image(systemName: moCaiDat ? "ellipsis.circle.fill" : "ellipsis.circle")
                }
                .padding(.leading, 8)
            }
            .buttonStyle(.borderless)
            .tint(.brandPrimary)

            if !hasLoaded {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                if loadFailed {
                    Text("Chưa tải được số liệu tháng này — kéo xuống để thử lại.")
                        .font(.caption).foregroundColor(.dangerColor)
                }
                if !isNha {
                    AmountRow(label: "Đơn \(shipperTen) ship", value: luong?.doanhThuShip ?? 0)
                }
                if luong?.coUng != false {
                    AmountRow(label: "Ứng \(shipperTen)", value: luong?.chiUng ?? 0)
                }
                if let ghiChu = luong?.ghiChuDuThang {
                    AmountRow(label: "Thưởng chuyên cần", sub: ghiChu, value: luong?.thuongDuThang ?? 0)
                }
                Divider()
                if moCaiDat {
                    caiDat
                    Divider()
                }
                if let ketQua {
                    let mau: Color = ketQua > 0 ? .successColor : ketQua == 0 ? .warningColor : .dangerColor
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Kết quả").font(.subheadline.weight(.semibold))
                            Text(ketQua > 0 ? "Có lời" : ketQua == 0 ? "Hoà vốn" : "Lỗ vốn")
                                .font(.caption).foregroundColor(mau)
                        }
                        Spacer()
                        Text(HoaDonFormatting.money(ketQua))
                            .font(.title3.weight(.bold)).monospacedDigit()
                            .foregroundColor(mau)
                    }
                }
            }
        }
        .task { if !hasLoaded { await load() } }
    }

    /// Ô sửa tỉ lệ / lương hiện tại + công thức — chỉ hiện khi bấm "⋯".
    @ViewBuilder private var caiDat: some View {
        if !isNha {
            HStack {
                Text("Tỉ lệ lợi nhuận").font(.subheadline)
                Spacer()
                TextField("40", text: $tiLeText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 60)
                Text("%").foregroundColor(.textMuted)
            }
        }
        HStack {
            Text("Lương hiện tại").font(.subheadline)
            Spacer()
            TextField("10.000.000", text: $luongHienTaiText)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 120)
                .onChange(of: luongHienTaiText) { newValue in
                    let formatted = Self.formatThousands(newValue)
                    if formatted != newValue { luongHienTaiText = formatted }
                }
            Text("đ").foregroundColor(.textMuted)
        }
        Text(isNha
             ? "Kết quả = Lương hiện tại + Thưởng chuyên cần − Ứng \(shipperTen)"
             : "Kết quả = Đơn ship × tỉ lệ − (Lương hiện tại + Thưởng chuyên cần + Ứng \(shipperTen))")
            .font(.caption2).foregroundColor(.textMuted)
    }

    /// Server chỉ giữ tiền ứng tháng này + tháng trước (PhienKhachDonDepService.MocGiu) — lùi nữa là thiếu tiền ứng,
    /// ra số sai, nên không cho xem (chủ quán 02/12/2026).
    private var coTheLui: Bool {
        let cal = Calendar.current
        guard let moc = cal.date(byAdding: .month, value: -1, to: Date()) else { return false }
        return cal.compare(currentDate, to: moc, toGranularity: .month) == .orderedDescending
    }

    private func doiThang(_ buoc: Int) {
        if buoc < 0 && !coTheLui { return }
        guard let d = Calendar.current.date(byAdding: .month, value: buoc, to: currentDate) else { return }
        currentDate = d
        Task { await load() }
    }

    private func load() async {
        let cal = Calendar.current
        let thang = cal.component(.month, from: currentDate)
        let nam = cal.component(.year, from: currentDate)

        loadGeneration += 1
        let generation = loadGeneration

        let l = await APIClient.shared.getLuongShipperThang(ten: shipperTen, thang: thang, nam: nam)
        guard generation == loadGeneration else { return }   // đã đổi sang tháng khác — bỏ kết quả cũ
        luong = l
        loadFailed = l == nil
        hasLoaded = true
    }
}
