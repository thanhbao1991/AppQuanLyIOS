import SwiftUI

/// Công tắc bot voucher Shopee (Menu › Công cụ, chỉ tài khoản admin, 27/12/2026). Bot chạy trên MÁY DEV
/// (scripts/telegram-bark-watcher.py trong repo chính), đọc kênh Telegram rồi đẩy Bark về iPhone chủ quán; nó hỏi máy chủ
/// mỗi phút nên bật/tắt có hiệu lực trong khoảng 1 phút. Máy dev tắt thì bật ở đây cũng chưa chạy — dòng phụ nói rõ.
/// GET/PUT api/bot-voucher.
struct BotVoucherRow: View {
    @State private var trangThai: BotVoucherDto?
    @State private var daTai = false
    @State private var dangLuu = false
    @State private var baoLoi: String?

    var body: some View {
        Toggle(isOn: binding) {
            HStack(spacing: 12) {
                Image(systemName: "ticket").font(.body.weight(.semibold)).foregroundStyle(Color.brandPrimary).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bot voucher Shopee").font(.body.weight(.medium))
                    Text(dongPhu.chu).font(.caption).foregroundStyle(dongPhu.mau)
                }
            }
        }
        .tint(.brandPrimary)
        .disabled(trangThai == nil || dangLuu)
        .task { await tai() }
        .alert("Không lưu được", isPresented: Binding(get: { baoLoi != nil }, set: { if !$0 { baoLoi = nil } })) {
            Button("Đóng", role: .cancel) {}
        } message: { Text(baoLoi ?? "") }
    }

    private var binding: Binding<Bool> {
        Binding(
            get: { trangThai?.bat ?? false },
            set: { bat in Task { await dat(bat) } }
        )
    }

    private var dongPhu: (chu: String, mau: Color) {
        guard let t = trangThai else {
            return (daTai ? "Không tải được trạng thái" : "Đang tải…", .secondary)
        }
        if !t.mayDangChay {
            let lanCuoi = t.mayHoiLuc.map { " · lần cuối \(Self.gioNgan($0))" } ?? ""
            return ("Máy dev không chạy bot\(lanCuoi)", .orange)
        }
        // Vừa gạt mà bot chưa hỏi lại lần nào → chưa có hiệu lực.
        if let sua = t.suaLuc, let hoi = t.mayHoiLuc, sua > hoi {
            return ("Máy dev sẽ nhận trong khoảng 1 phút", .secondary)
        }
        if !t.bat { return ("Đang tắt", .secondary) }
        if t.loi != nil { return ("Không đọc được kênh Telegram", .red) }
        return ("Đang báo voucher về điện thoại", .secondary)
    }

    private func tai() async {
        trangThai = await APIClient.shared.getBotVoucherOrNil()
        daTai = true
    }

    private func dat(_ bat: Bool) async {
        dangLuu = true
        if let moi = await APIClient.shared.datBotVoucher(bat: bat) {
            trangThai = moi
        } else {
            baoLoi = "Chưa lưu được, thử lại."
        }
        dangLuu = false
    }

    /// "2026-12-27T23:20:05.123" → "23:20 27/12".
    private static func gioNgan(_ s: String) -> String {
        let phan = s.split(separator: "T")
        guard phan.count == 2 else { return s }
        let ngay = phan[0].split(separator: "-")
        let gio = phan[1].prefix(5)
        guard ngay.count == 3 else { return String(gio) }
        return "\(gio) \(ngay[2])/\(ngay[1])"
    }
}
