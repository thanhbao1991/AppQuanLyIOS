import SwiftUI

/// "Bắt đơn từ Page" (19/12/2026) — danh sách khách vừa nhắn Page Facebook Đenn Coffee (giống "Bắt đơn App": khách đã
/// lưu, "Đã bắt đơn" + tổng tiền). Bấm 1 khách: đoạn chat lượt gần nhất (backend dựng sẵn, FacebookPageService) đưa thẳng
/// vào Bắt đơn AI rồi mở form đơn; vuốt/nhấn giữ để xem đoạn chat trước. Khỏi chụp màn hình Messenger / gõ tay
/// (19/12 khách gọi "sữa chua thốt nốt" bị nhập 2 lần thành "sữa tươi").
/// Chỉ XEM: Meta chưa duyệt quyền gửi tin, nhân viên vẫn trả lời khách bằng Meta Business Suite.
struct PageOrderPickerSheet: View {
    /// (items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon) — cùng kiểu "Bắt đơn từ ảnh".
    let onPick: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hoiThoais: [FbHoiThoaiDto] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var dangDocId: String?
    @State private var docLoi: String?
    @State private var xemChat: FbHoiThoaiDto?
    /// Lượt AI đang đọc — đóng màn hình thì huỷ, kẻo đọc xong form đơn tự bật lên khi nhân viên đã làm việc khác.
    @State private var docTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Group {
                if loading && hoiThoais.isEmpty {
                    fullScreenLoading()
                } else if let loadError, hoiThoais.isEmpty {
                    Text(loadError).foregroundColor(.dangerColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if hoiThoais.isEmpty {
                    Text("Chưa có tin nhắn nào.").foregroundColor(.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(hoiThoais) { ht in
                        // Giống "Bắt đơn App": bấm 1 khách là AI đọc đoạn chat rồi mở form đơn luôn.
                        Button { docTask = Task { await batDon(ht) } } label: { row(ht) }
                            .disabled(dangDocId != nil)
                            .contextMenu {
                                Button { xemChat = ht } label: { Label("Xem đoạn chat", systemImage: "text.bubble") }
                            }
                            .swipeActions(edge: .trailing) {
                                Button { xemChat = ht } label: { Label("Xem chat", systemImage: "text.bubble") }
                                    .tint(.brandPrimary)
                            }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()
                    .refreshable { await load(moi: true) }
                }
            }
            .overlay {
                if let id = dangDocId {
                    dangDocOverlay(hoiThoais.first(where: { $0.id == id })?.tenKhach ?? "khách")
                }
            }
            .navigationTitle("Bắt đơn từ Page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        docTask?.cancel()
                        dismiss()
                    }
                }
            }
            .navigationDestination(isPresented: Binding(get: { xemChat != nil }, set: { if !$0 { xemChat = nil } })) {
                if let ht = xemChat {
                    PageChatView(hoiThoai: ht) { items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon in
                        dismiss()
                        onPick(items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon)
                    }
                }
            }
            .alert("Không bắt được đơn", isPresented: Binding(get: { docLoi != nil }, set: { if !$0 { docLoi = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(docLoi ?? "")
            }
        }
        .task {
            await load()
            await capNhatDaDocSan()
        }
        .onDisappear { docTask?.cancel() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    /// Cùng kiểu "Đang đọc ảnh bằng AI..." của Bắt đơn từ ảnh — AI đọc mất ~10–15 giây, chấm nhỏ trong dòng dễ tưởng treo.
    private func dangDocOverlay(_ ten: String) -> some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text("AI đang đọc tin nhắn của \(ten)…")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Thường mất 10–15 giây")
                    .font(.footnote)
                    .foregroundColor(.textMuted)
                Button("Huỷ", role: .cancel) {
                    docTask?.cancel()
                    dangDocId = nil
                }
                .font(.subheadline.weight(.semibold))
            }
            .padding(24)
            .frame(maxWidth: 300)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    private func row(_ ht: FbHoiThoaiDto) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(ht.tenKhach).font(.subheadline.bold()).lineLimit(1)
                if ht.daBatDon == true {
                    Text("Đã bắt đơn")
                        .font(.caption2.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.successColor)
                        .clipShape(Capsule())
                } else if ht.chuaDoc > 0 {
                    Circle().fill(Color.dangerColor).frame(width: 8, height: 8)
                }
                Spacer()
                if let tong = ht.tongTienDon, ht.daBatDon == true {
                    Text(HoaDonFormatting.money(tong)).font(.subheadline.bold()).foregroundColor(.primary)
                }
            }
            if let tin = ht.tinCuoi, !tin.isEmpty {
                Text(tin).font(.caption).foregroundColor(.textMuted).lineLimit(1)
            }
            HStack {
                Text(PageGio.ngan(ht.thoiGian)).font(.caption2).foregroundColor(.textMuted)
                Spacer()
                if let ten = ht.tenKhachHang, !ten.isEmpty {
                    Text(ten).font(.caption.bold()).foregroundColor(.brandPrimary).lineLimit(1)
                } else if ht.tinCuoiTuKhach == true {
                    Text("Chưa trả lời").font(.caption.bold()).foregroundColor(.dangerColor)
                }
                if ht.daDocSan == true && ht.daBatDon != true {
                    Label("AI đã đọc", systemImage: "bolt.fill")
                        .font(.caption2.bold())
                        .foregroundColor(.brandPrimary)
                }
            }
        }
    }

    private func load(moi: Bool = false) async {
        loading = true
        defer { loading = false }
        let (data, loi) = await APIClient.shared.getFbHoiThoai(moi: moi)
        if let data { hoiThoais = data; loadError = nil } else { loadError = loi }
    }

    /// Mở danh sách là máy chủ cho AI đọc trước vài khách vừa nhắn (~12 giây) — tải lại nhẹ 1 lần để hiện dấu "AI đã đọc".
    private func capNhatDaDocSan() async {
        try? await Task.sleep(nanoseconds: 14_000_000_000)
        guard !Task.isCancelled, dangDocId == nil else { return }
        if let data = await APIClient.shared.getFbHoiThoai().data { hoiThoais = data }
    }

    /// Lấy đoạn chat lượt gần nhất (backend dựng sẵn) → Bắt đơn AI → mở form đơn.
    private func batDon(_ ht: FbHoiThoaiDto) async {
        dangDocId = ht.id
        // Lượt đã huỷ (Huỷ/Đóng tự xoá trạng thái) không được xoá dangDocId của lượt mới bấm sau đó.
        defer { if !Task.isCancelled { dangDocId = nil } }
        let (kq, loiAi) = await PageBatDon.doc(id: ht.id)
        guard !Task.isCancelled else { return }
        guard let kq else {
            docLoi = loiAi
            return
        }
        dismiss()
        onPick(kq.items, kq.ghiChu, kq.warnings, kq.tenKhach, kq.sdt, kq.diaChi, kq.khachHangId, kq.chuaChon)
    }
}

/// Gửi đoạn chat Page cho Bắt đơn AI (HoaDon/parse-order-text, Claude Opus — cùng bộ đọc với "Bắt đơn từ ảnh").
enum PageBatDon {
    struct KetQua {
        let items: [DraftChiTiet]
        let ghiChu: String
        let warnings: [String]
        let tenKhach: String?
        let sdt: String?
        let diaChi: String?
        let khachHangId: String?
        let chuaChon: [String]
    }

    /// Máy chủ tự lấy đoạn chat lượt gần nhất + AI đọc (có sẵn thì trả ngay), điền tên Facebook / khách đã nhận ra.
    static func doc(id: String) async -> (KetQua?, String?) {
        let (result, message) = await APIClient.shared.batDonTuPage(id: id)
        guard let result, !result.items.isEmpty else {
            return (nil, message ?? "AI không thấy món nào trong đoạn chat gần nhất.")
        }
        let draftItems = result.draftItems
        if draftItems.isEmpty && result.chuaChon.isEmpty {
            return (nil, "Không khớp được món nào với thực đơn — thử thêm tay.")
        }
        return (KetQua(items: draftItems, ghiChu: result.ghiChu ?? "", warnings: result.canhBaoKhac,
                       tenKhach: result.tenKhach, sdt: result.soDienThoai, diaChi: result.diaChi,
                       khachHangId: result.khachHangId, chuaChon: result.chuaChon), nil)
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
    @State private var docTask: Task<Void, Never>?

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
                    // Nút nổi đáy: safeAreaInset + nền đặc (Material chớp khi view re-render — xem HoaDonCreateFormView).
                    .safeAreaInset(edge: .bottom) { nutTaoDon(chiTiet) }
                }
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
        .onDisappear { docTask?.cancel() }   // quay lại danh sách giữa chừng → bỏ lượt đọc
    }

    private func nutTaoDon(_ chiTiet: FbHoiThoaiChiTietDto) -> some View {
        VStack(spacing: 6) {
            if let docLoi {
                Text(docLoi).font(.footnote).foregroundColor(.dangerColor).multilineTextAlignment(.center)
            }
            Button {
                docTask = Task { await taoDon(chiTiet) }
            } label: {
                Group {
                    if dangDoc {
                        HStack { ProgressView().tint(.white); Text("AI đang đọc đơn… (~10–15 giây)") }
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
        .frame(maxWidth: .infinity)
        .background(Color(.systemBackground))
        .overlay(Divider(), alignment: .top)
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
        let (kq, loi) = await PageBatDon.doc(id: ct.id)
        guard !Task.isCancelled else { return }
        guard let kq else {
            docLoi = loi
            return
        }
        onPick(kq.items, kq.ghiChu, kq.warnings, kq.tenKhach, kq.sdt, kq.diaChi, kq.khachHangId, kq.chuaChon)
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
