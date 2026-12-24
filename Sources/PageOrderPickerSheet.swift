import SwiftUI

/// "Bắt đơn Page" (19/12/2026) — danh sách khách vừa nhắn Page Facebook Đenn Coffee (giống "Bắt đơn App": khách đã
/// lưu, "AI bắt đơn" (tím) / "Đã bắt đơn" (xanh, nhập tay) + tổng tiền). Bấm 1 khách: mở NGAY đoạn chat, AI đọc đơn ngầm (chủ quán 19/12 chọn A — nhân viên
/// đọc chat trong lúc chờ thay vì nhìn vòng xoay); đọc xong TỰ mở form tạo đơn (20/12 chủ quán: "quá nhiều lần bấm"). Khỏi chụp màn hình Messenger / gõ tay
/// (19/12 khách gọi "sữa chua thốt nốt" bị nhập 2 lần thành "sữa tươi").
/// Chỉ XEM: Meta chưa duyệt quyền gửi tin, nhân viên vẫn trả lời khách bằng Meta Business Suite.
struct PageOrderPickerSheet: View {
    /// (items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon) — cùng kiểu "Bắt đơn từ ảnh".
    let onPick: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hoiThoais: [FbHoiThoaiDto] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var xemChat: FbHoiThoaiDto?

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
                        Button { xemChat = ht } label: { row(ht) }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color.appNen)
                    .softScrollEdgeTop()
                    .refreshable { await load(moi: true) }
                }
            }
            .navigationTitle("Bắt đơn Page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .navigationDestination(isPresented: Binding(get: { xemChat != nil }, set: { if !$0 { xemChat = nil } })) {
                if let ht = xemChat {
                    // Chưa có đơn cho lượt nhắn này → AI đọc luôn; đã bắt đơn thì để nhân viên tự bấm (khỏi tốn 1 lượt AI).
                    PageChatView(hoiThoai: ht, tuDongDoc: ht.daBatDon != true) { items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon in
                        dismiss()
                        onPick(items, ghiChu, warnings, tenKhach, sdt, diaChi, khachHangId, chuaChon)
                    }
                }
            }
        }
        .task { await load() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ ht: FbHoiThoaiDto) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(ht.tenKhach).font(.subheadline.bold()).lineLimit(1)
                if ht.daBatDon == true {
                    // 24/12/2026 chủ quán: tách "AI bắt đơn" (nhân viên cho AI đọc chat rồi tạo đơn) khỏi "Đã bắt đơn" (nhập tay) — hai màu.
                    Text(ht.aiBatDon == true ? "AI bắt đơn" : "Đã bắt đơn")
                        .font(.caption2.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(ht.aiBatDon == true ? Color.purple : Color.successColor)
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

/// Đoạn chat 1 khách (chỉ xem). tuDongDoc: AI đọc đơn ngầm ngay khi mở (song song lúc tải chat), đọc xong tự mở form
/// tạo đơn — khỏi bấm "Tạo đơn". Câu hỏi đổi tên hiện ngay đầu màn (không chặn), trả lời trong lúc chờ AI.
private struct PageChatView: View {
    let hoiThoai: FbHoiThoaiDto
    let tuDongDoc: Bool
    let onPick: ([DraftChiTiet], String, [String], String?, String?, String?, String?, [String]) -> Void

    @State private var chiTiet: FbHoiThoaiChiTietDto?
    @State private var loadError: String?
    @State private var dangDoc = false
    @State private var docLoi: String?
    @State private var ketQua: PageBatDon.KetQua?
    @State private var docTask: Task<Void, Never>?
    @State private var dangDoiTen = false
    @State private var traLoiTen = false   // đã bấm Đổi / Giữ ở thẻ hỏi đổi tên
    @State private var tenDaDoi: String?
    @State private var daGui = false

    private var khachHangId: String? { chiTiet?.khachHangId ?? hoiThoai.khachHangId }
    private var tenHeThong: String? { tenDaDoi ?? chiTiet?.tenKhachHang ?? hoiThoai.tenKhachHang }
    private var canHoiTen: Bool { !traLoiTen && DoiTenPage.nenHoi(khachHangId, tenHeThong, hoiThoai.tenKhach) }

    var body: some View {
        VStack(spacing: 0) {
            if canHoiTen {
                theHoiDoiTen
            } else if let ten = tenHeThong {
                Label("Khách đã lưu: \(ten)", systemImage: "person.crop.circle.badge.checkmark")
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.successColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(Color.successColor.opacity(0.1))
            }
            if let chiTiet {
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
        // Nút nổi đáy: safeAreaInset + nền đặc (Material chớp khi view re-render — xem HoaDonCreateFormView).
        .safeAreaInset(edge: .bottom) { nutTaoDon }
        .navigationTitle(hoiThoai.tenKhach)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if tuDongDoc { batDauDoc() }   // AI đọc song song lúc tải đoạn chat
            await load()
        }
        .onDisappear { docTask?.cancel() }   // quay lại danh sách giữa chừng → bỏ lượt đọc
    }

    /// Chủ quán 19/12: tên trên hệ thống khác tên Facebook → hỏi có đổi cho giống không (mỗi cặp tên chỉ hỏi 1 lần; chỉ
    /// khác dấu thì không hỏi). 20/12: thành thẻ đầu màn, hỏi ngay lúc mở — chưa trả lời mà AI đọc xong thì giữ tên cũ.
    private var theHoiDoiTen: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Đổi tên khách cho giống Page?").font(.subheadline.bold())
            Text("Hệ thống: \(tenHeThong ?? "")  ·  Page: \(hoiThoai.tenKhach)")
                .font(.footnote).foregroundColor(.textMuted)
            HStack {
                Button("Đổi thành “\(hoiThoai.tenKhach)”") {
                    traLoiTen = true
                    Task { if await doiTen() { tiepTuc() } }
                }
                .buttonStyle(.borderedProminent)
                Button("Giữ tên cũ") {
                    traLoiTen = true
                    DoiTenPage.daHoi(khachHangId, hoiThoai.tenKhach)
                }
                .buttonStyle(.bordered)
            }
            .tint(.brandPrimary)
            .font(.subheadline)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.12))
    }

    private var nutTaoDon: some View {
        VStack(spacing: 6) {
            if let docLoi {
                Text(docLoi).font(.footnote).foregroundColor(.dangerColor).multilineTextAlignment(.center)
            }
            Button {
                if ketQua != nil { guiDon() } else { batDauDoc() }
            } label: {
                Group {
                    if dangDoc {
                        HStack { ProgressView().tint(.white); Text("AI đang đọc đơn… (~10 giây)") }
                    } else if dangDoiTen {
                        HStack { ProgressView().tint(.white); Text("Đang đổi tên khách…") }
                    } else if let ketQua {
                        Text("Tạo đơn (\(ketQua.items.count + ketQua.chuaChon.count) món)").fontWeight(.bold)
                    } else {
                        Text(docLoi == nil ? "Tạo đơn từ đoạn chat" : "Đọc lại").fontWeight(.bold)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.brandPrimary)
            .controlSize(.large)
            .disabled(dangDoc || dangDoiTen || (chiTiet?.vanBanChoAi.isEmpty ?? false))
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

    private func batDauDoc() {
        guard !dangDoc else { return }
        docTask = Task { await doc() }
    }

    private func doc() async {
        dangDoc = true
        docLoi = nil
        defer { if !Task.isCancelled { dangDoc = false } }
        let (kq, loi) = await PageBatDon.doc(id: hoiThoai.id)
        guard !Task.isCancelled else { return }
        if let kq {
            ketQua = kq
            if kq.items.isEmpty && kq.chuaChon.isEmpty { docLoi = "AI không thấy món nào trong đoạn chat." } else { tiepTuc() }
        } else { docLoi = loi }
    }

    /// AI đọc xong → tự mở form tạo đơn (đang đổi tên thì chờ đổi xong rồi doiTen gọi lại).
    private func tiepTuc() {
        guard let kq = ketQua, !dangDoiTen, !(kq.items.isEmpty && kq.chuaChon.isEmpty) else { return }
        guiDon()
    }

    private func doiTen() async -> Bool {
        guard let id = khachHangId else { return false }
        dangDoiTen = true
        defer { dangDoiTen = false }
        guard let kh = await APIClient.shared.getKhachHangById(id) else { docLoi = "Không tải được khách để đổi tên."; return false }
        let moi = KhachHangDto(id: kh.id, ten: hoiThoai.tenKhach, tenHienThi: kh.tenHienThi, soDu: kh.soDu,
                               duocNhanVoucher: kh.duocNhanVoucher, phones: kh.phones, addresses: kh.addresses,
                               facebookThreadId: kh.facebookThreadId, nguonKhach: kh.nguonKhach)
        let r = await APIClient.shared.updateKhachHang(moi)
        guard r.success else { docLoi = r.message ?? "Đổi tên thất bại."; return false }
        tenDaDoi = hoiThoai.tenKhach
        return true
    }

    private func guiDon() {
        guard let kq = ketQua, !daGui else { return }
        daGui = true
        let ten = tenDaDoi ?? (khachHangId != nil && !DoiTenPage.khac(tenHeThong, hoiThoai.tenKhach) ? hoiThoai.tenKhach : kq.tenKhach)
        onPick(kq.items, kq.ghiChu, kq.warnings, ten, kq.sdt, kq.diaChi, kq.khachHangId, kq.chuaChon)
    }
}

/// Ghi nhớ đã hỏi đổi tên (UserDefaults) — nhân viên chọn "Giữ" thì lần sau cùng khách/cùng tên Page không hỏi lại.
private enum DoiTenPage {
    private static func khoa(_ id: String, _ tenPage: String) -> String { "pageGiuTen.\(id).\(tenPage)" }

    static func khac(_ a: String?, _ b: String) -> Bool {
        let gon = { (s: String) in
            s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
                .replacingOccurrences(of: "đ", with: "d")
                .split(separator: " ").joined(separator: " ")
        }
        return gon(a ?? "") != gon(b)
    }

    static func nenHoi(_ id: String?, _ tenHeThong: String?, _ tenPage: String) -> Bool {
        guard let id, let tenHeThong, !tenPage.isEmpty, khac(tenHeThong, tenPage) else { return false }
        return !UserDefaults.standard.bool(forKey: khoa(id, tenPage))
    }

    static func daHoi(_ id: String?, _ tenPage: String) {
        guard let id else { return }
        UserDefaults.standard.set(true, forKey: khoa(id, tenPage))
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
