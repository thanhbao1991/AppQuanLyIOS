import SwiftUI

/// Voucher tháng nhân viên áp hộ khách CHƯA có app, ngay trong màn Tạo đơn và Sửa đơn (chủ quán 01/01/2027: trước đó phải lưu
/// xong rồi vào lại đơn mới áp được). Đây chỉ là trạng thái trên màn hình: bấm Tạo đơn/Lưu thì app gửi "có áp" hay "không áp",
/// máy chủ kiểm luật rồi trừ tiền cùng lúc lưu đơn (HoaDonCrudService.GanVoucherThangAsync — `giam` phải cùng công thức).
struct VoucherThangForm {
    /// Voucher của khách đang chọn. 0 = không có / đã dùng / khách có app / loại đơn không áp được → không hiện công tắc.
    var giaTri: Double = 0
    /// Nhân viên đã bật. Không bật = không áp (nhân viên áp tuỳ khách).
    var bat = false
    /// Màn Sửa: đơn trên máy chủ đang được voucher giảm bao nhiêu. nil = đơn chưa áp.
    var daGiam: Double? = nil
    /// Câu hỏi khi đơn nhỏ hơn voucher (máy chủ gửi). nil = không hỏi.
    var hoi: VoucherCanhBaoDuDto? = nil

    /// Đơn App/Mua hộ: khách của đơn là shipper. Đơn khách tự đặt: khách tự chọn voucher trong app.
    static func loaiDonApDuoc(_ phanLoai: String) -> Bool {
        !["App", "Mh", "AppDatHang"].contains(phanLoai)
    }

    /// Số tiền voucher trừ vào đơn: không quá số khách còn phải trả.
    func giam(tongTien: Double, giamGia: Double, daThu: Double = 0) -> Double {
        bat ? min(giaTri, max(0, tongTien - giamGia - daThu)) : 0
    }

    /// Đơn đã thu đủ tiền thì không còn gì để giảm → không hiện nút (như trong chi tiết đơn).
    func hienNut(tongTien: Double, giamGia: Double, daThu: Double = 0) -> Bool {
        giaTri > 0 && (bat || daThu == 0 || tongTien - giamGia - daThu > 0)
    }

    /// Phần voucher mất đi nếu lưu với số giảm này. nil = khỏi hỏi: trừ hết voucher, hoặc đơn vốn đã giảm đúng số đó.
    func phanMat(khiGiam soTien: Double) -> Double? {
        soTien > 0 && soTien < giaTri && soTien != daGiam ? giaTri - soTien : nil
    }

    /// Lý do giảm giá máy chủ gửi `Voucher "Voucher Tích Điểm Tháng 12"` → lấy tên trong ngoặc. Dạng khác thì giữ nguyên cả câu.
    static func tenTrongLyDo(_ lyDo: String?) -> String? {
        guard let lyDo, !lyDo.isEmpty else { return nil }
        let dau = "Voucher \""
        guard lyDo.hasPrefix(dau), lyDo.hasSuffix("\""), lyDo.count > dau.count + 1 else { return lyDo }
        return String(lyDo.dropFirst(dau.count).dropLast())
    }

    /// Hỏi máy chủ voucher của khách cho đơn này. Không tải được, hoặc máy chủ bản cũ chưa biết áp lúc lưu → rỗng, không hiện
    /// nút (vẫn áp được trong chi tiết đơn như trước).
    static func tai(khachHangId: String, phanLoai: String, hoaDonId: String? = nil) async -> VoucherThangForm {
        guard loaiDonApDuoc(phanLoai),
              let xu = await APIClient.shared.getXuAppKhach(khachHangId, hoaDonId: hoaDonId) else { return VoucherThangForm() }
        return VoucherThangForm(xu)
    }
}

extension VoucherThangForm {
    init(_ xu: KhachHangXuAppDto) {
        guard xu.apVoucherLucLuuDon == true else { return }
        giaTri = xu.voucherThang ?? 0
        daGiam = xu.voucherThangDaGiam
        bat = daGiam != nil
        hoi = xu.canhBaoDu
    }
}

/// Công tắc "Voucher tháng" trên ô vàng — một mẫu cho chi tiết đơn, màn Tạo đơn và màn Sửa đơn (chủ quán 02/01/2027: "làm
/// công tắc toggle đi", trước là nút chạm cả ô). Cùng dáng công tắc "Dùng Xu" ở chi tiết đơn.
struct CongTacVoucherThang: View {
    @Binding var bat: Bool
    /// Tắt: số tiền voucher. Bật: số đang giảm, 0 = không ghi số.
    let soTien: Double
    /// Tên voucher đã gắn vào đơn (chi tiết đơn). nil = ghi chung "Voucher tháng".
    var ten: String? = nil

    private var tieuDe: String {
        let ten = ten ?? "Voucher tháng"
        return soTien > 0 ? "\(ten) \(bat ? "-" : "")\(HoaDonFormatting.money(soTien))" : ten
    }

    var body: some View {
        Toggle(isOn: $bat) {
            HStack(spacing: 10) {
                Image(systemName: "ticket.fill").font(.title3)
                Text(tieuDe).font(.subheadline.bold())
            }
            .foregroundColor(HoaDonDetailView.xuChu)
        }
        .tint(HoaDonDetailView.xuChu)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(HoaDonDetailView.xuNen)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(HoaDonDetailView.xuVien, lineWidth: 1.2))
    }
}

extension View {
    /// Đơn nhỏ hơn voucher thì phần dư mất → hỏi trước khi lưu, câu chữ như nút trong chi tiết đơn (chủ quán 28/12/2026).
    /// "Để dành" = bỏ voucher ra, ở lại màn để thấy số tiền mới rồi mới lưu.
    func hoiVoucherDu(_ cau: Binding<String?>, voucher: Binding<VoucherThangForm>, vanAp: @escaping () -> Void) -> some View {
        popupHost { host in
            host.confirmationDialog(
                cau.wrappedValue ?? "",
                isPresented: Binding(get: { cau.wrappedValue != nil }, set: { if !$0 { cau.wrappedValue = nil } }),
                titleVisibility: .visible
            ) {
                Button(voucher.wrappedValue.hoi?.nutVanDung ?? "Vẫn áp") { vanAp() }
                Button(voucher.wrappedValue.hoi?.nutDeDanh ?? "Để dành", role: .cancel) { voucher.wrappedValue.bat = false }
            }
        }
    }
}
