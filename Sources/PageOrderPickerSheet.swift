import SwiftUI

/// "Bắt đơn từ Page" (19/12/2026) — chọn khách vừa nhắn Page Facebook Đenn Coffee, xem đoạn chat rồi bấm
/// "Tạo đơn": đoạn chat lượt gần nhất (backend dựng sẵn, FacebookPageService) đưa thẳng vào Bắt đơn AI —
/// khỏi chụp màn hình Messenger / gõ tay (19/12 khách gọi "sữa chua thốt nốt" bị nhập 2 lần thành "sữa tươi").
/// Chỉ XEM: Meta chưa duyệt quyền gửi tin, nhân viên vẫn trả lời khách bằng Meta Business Suite.
struct PageOrderPickerSheet: View {
    /// (items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon) — cùng kiểu "Bắt đơn từ ảnh".
    let onPick: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hoiThoais: [FbHoiThoaiDto] = []
    @State private var loading = true
    @State private var loadError: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading && hoiThoais.isEmpty {
                    ProgressView("Đang tải tin nhắn Page...")
                } else if let loadError, hoiThoais.isEmpty {
                    VStack(spacing: 12) {
                        Text(loadError).foregroundColor(.dangerColor).multilineTextAlignment(.center)
                        Button("Thử lại") { Task { await load() } }
                    }
                    .padding()
                } else {
                    List(hoiThoais) { ht in
                        NavigationLink(value: ht) { HoiThoaiRow(ht: ht) }
                    }
                    .listStyle(.plain)
                    .refreshable { await load() }
                }
            }
            .navigationTitle("Bắt đơn từ Page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .navigationDestination(for: FbHoiThoaiDto.self) { ht in
                PageChatView(hoiThoai: ht) { items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon in
                    dismiss()
                    onPick(items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        let (data, loi) = await APIClient.shared.getFbHoiThoai()
        if let data { hoiThoais = data; loadError = nil } else { loadError = loi }
    }
}

private struct HoiThoaiRow: View {
    let ht: FbHoiThoaiDto

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(ht.tenKhach).font(.headline).lineLimit(1)
                if ht.chuaDoc > 0 {
                    Circle().fill(Color.dangerColor).frame(width: 9, height: 9)
                }
                Spacer()
                Text(PageGio.ngan(ht.thoiGian)).font(.caption).foregroundColor(.textMuted)
            }
            Text(ht.tinCuoi ?? "").font(.subheadline).foregroundColor(.textMuted).lineLimit(2)
        }
        .padding(.vertical, 4)
    }
}

/// Đoạn chat 1 khách (chỉ xem) + nút "Tạo đơn" ở đáy.
private struct PageChatView: View {
    let hoiThoai: FbHoiThoaiDto
    let onPick: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @State private var chiTiet: FbHoiThoaiChiTietDto?
    @State private var loadError: String?
    @State private var dangDoc = false
    @State private var docLoi: String?

    var body: some View {
        VStack(spacing: 0) {
            if let chiTiet {
                if let ten = chiTiet.tenKhachHang {
                    Label("Khách đã lưu: \(ten)", systemImage: "person.crop.circle.badge.checkmark")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.successColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .background(Color.successColor.opacity(0.1))
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(Array(chiTiet.tinNhans.enumerated()), id: \.offset) { i, tn in
                                TinNhanBubble(tn: tn, hienGio: i == 0 || !PageGio.gan(chiTiet.tinNhans[i - 1].thoiGian, tn.thoiGian))
                                    .id(i)
                            }
                        }
                        .padding()
                    }
                    .onAppear { proxy.scrollTo(chiTiet.tinNhans.count - 1, anchor: .bottom) }
                }
                VStack(spacing: 6) {
                    if let docLoi {
                        Text(docLoi).font(.footnote).foregroundColor(.dangerColor).multilineTextAlignment(.center)
                    }
                    Button {
                        Task { await taoDon(chiTiet) }
                    } label: {
                        Group {
                            if dangDoc {
                                HStack { ProgressView().tint(.white); Text("Đang đọc đơn bằng AI...") }
                            } else {
                                Text("Tạo đơn từ đoạn chat").fontWeight(.bold)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.brandPrimary)
                    .controlSize(.large)
                    .disabled(dangDoc || chiTiet.vanBanChoAi.isEmpty)
                }
                .padding()
                .background(.bar)
            } else if let loadError {
                Spacer()
                Text(loadError).foregroundColor(.dangerColor).padding()
                Button("Thử lại") { Task { await load() } }
                Spacer()
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .navigationTitle(hoiThoai.tenKhach)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        loadError = nil
        let (data, loi) = await APIClient.shared.getFbHoiThoaiChiTiet(id: hoiThoai.id)
        if let data { chiTiet = data } else { loadError = loi }
    }

    private func taoDon(_ ct: FbHoiThoaiChiTietDto) async {
        guard !dangDoc else { return }
        dangDoc = true
        docLoi = nil
        defer { dangDoc = false }
        let (result, message) = await APIClient.shared.parseOrderText(ct.vanBanChoAi)
        guard let result, !result.items.isEmpty else {
            docLoi = message ?? "Không đọc được đơn nào trong đoạn chat."
            return
        }
        let draftItems = result.draftItems
        if draftItems.isEmpty && result.chuaChon.isEmpty {
            docLoi = "Không khớp được món nào với thực đơn — thử thêm tay."
            return
        }
        // Tên khách: ưu tiên khách đã lưu (nhận qua SĐT), không thì tên Facebook.
        onPick(draftItems, result.ghiChu ?? "", result.canhBaoKhac, result.tenKhach ?? ct.tenKhach,
               result.soDienThoai, result.diaChi, result.khachHangId ?? ct.khachHangId, result.chuaChon)
    }
}

private struct TinNhanBubble: View {
    let tn: FbTinNhanDto
    let hienGio: Bool

    var body: some View {
        VStack(alignment: tn.tuKhach ? .leading : .trailing, spacing: 2) {
            if hienGio {
                Text(PageGio.ngan(tn.thoiGian)).font(.caption2).foregroundColor(.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
            }
            HStack {
                if !tn.tuKhach { Spacer(minLength: 48) }
                Text(noiDung)
                    .font(.body)
                    .italic(tn.noiDung.isEmpty)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .foregroundColor(tn.tuKhach ? .primary : .white)
                    .background(tn.tuKhach ? Color(.systemGray5) : Color.brandPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .textSelection(.enabled)
                if tn.tuKhach { Spacer(minLength: 48) }
            }
        }
    }

    private var noiDung: String {
        if tn.noiDung.isEmpty { return tn.coDinhKem ? "[Ảnh / tệp đính kèm]" : "…" }
        return tn.coDinhKem ? tn.noiDung + "\n[Ảnh / tệp đính kèm]" : tn.noiDung
    }
}

/// Giờ VN dạng "yyyy-MM-ddTHH:mm:ss" từ backend.
private enum PageGio {
    private static var homNay: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        return f.string(from: Date())
    }

    /// "18:35" nếu hôm nay, "16/12 18:35" nếu ngày khác.
    static func ngan(_ s: String) -> String {
        guard s.count >= 16 else { return s }
        let a = Array(s)
        let gio = String(a[11..<16])
        return s.hasPrefix(homNay) ? gio : "\(String(a[8..<10]))/\(String(a[5..<7])) \(gio)"
    }

    /// Hai tin cách nhau dưới 10 phút → không lặp lại dòng giờ.
    static func gan(_ a: String, _ b: String) -> Bool {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        guard let x = f.date(from: a), let y = f.date(from: b) else { return false }
        return y.timeIntervalSince(x) < 600
    }
}
