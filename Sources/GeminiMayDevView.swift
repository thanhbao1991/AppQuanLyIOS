import SwiftUI

/// "Gemini máy dev" (07/12/2026): chat với Antigravity CLI (`agy`, gói Google AI Pro) chạy trên máy dev,
/// CHỈ qua wifi quán (máy chủ nhỏ `C:\Tools\webterm` trên máy dev, cổng 7681). Không đi qua backend/VPS.
/// Khoá bằng đường dẫn bí mật: lần đầu dán địa chỉ (chỉ chủ quán có), app lưu trong máy này.
/// agy chạy KHÔNG hỏi Yes (chủ quán chọn) — tự sửa code/chạy lệnh được.
/// Việc chạy nằm ở máy chủ: tắt app giữa chừng vẫn chạy tiếp, mở lại thấy kết quả.
struct GeminiMayDevView: View {
    @AppStorage("geminiMayDevURL") private var diaChi: String = ""

    var body: some View {
        Group {
            if let base = GeminiMayDevAPI.chuanHoa(diaChi) {
                GeminiChatView(api: GeminiMayDevAPI(base: base), doiDiaChi: { diaChi = "" })
            } else {
                GeminiNhapDiaChiView(diaChi: $diaChi)
            }
        }
        .navigationTitle("Gemini máy dev")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

// MARK: - API

struct GeminiTin: Decodable, Identifiable, Equatable {
    let id: String
    let role: String
    let text: String
    let tools: [String]?
    let status: String
    let loi: String?
}

struct GeminiTrangThai: Decodable {
    let rev: Int
    let running: Bool
    let messages: [GeminiTin]
}

struct GeminiMayDevAPI {
    let base: URL

    /// Nhận "http://192.168.1.21:7681/khoa/" (dán từ máy dev) → URL gốc không có "/" cuối.
    static func chuanHoa(_ s: String) -> URL? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasSuffix("/") { t.removeLast() }
        guard t.hasPrefix("http://") || t.hasPrefix("https://"),
              let u = URL(string: t), u.host != nil, u.path.count > 1 else { return nil }
        return u
    }

    private func req(_ path: String, method: String = "GET", body: [String: String]? = nil, timeout: TimeInterval = 15) -> URLRequest {
        var r = URLRequest(url: base.appendingPathComponent(path))
        r.httpMethod = method
        r.timeoutInterval = timeout
        r.cachePolicy = .reloadIgnoringLocalCacheData
        if let body {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return r
    }

    private func goi(_ r: URLRequest) async throws -> GeminiTrangThai {
        let (data, resp) = try await URLSession.shared.data(for: r)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 200, let s = try? JSONDecoder().decode(GeminiTrangThai.self, from: data) { return s }
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let loi = obj["loi"] as? String {
            throw GeminiLoi.thongBao(loi)
        }
        throw GeminiLoi.thongBao(code == 404 ? "Sai địa chỉ (đường dẫn bí mật không đúng)" : "Máy dev trả lỗi \(code)")
    }

    /// Long-poll: máy chủ giữ tối đa 25 giây, trả ngay khi có thay đổi so với `rev`.
    func trangThai(rev: Int) async throws -> GeminiTrangThai {
        var r = req("api/state", timeout: 35)
        r.url = URL(string: r.url!.absoluteString + "?rev=\(rev)")
        return try await goi(r)
    }
    func gui(_ text: String) async throws -> GeminiTrangThai { try await goi(req("api/send", method: "POST", body: ["text": text], timeout: 20)) }
    func cuocMoi() async throws -> GeminiTrangThai { try await goi(req("api/new", method: "POST", body: [:])) }
    func dung() async { _ = try? await URLSession.shared.data(for: req("api/stop", method: "POST", body: [:])) }
}

enum GeminiLoi: LocalizedError {
    case thongBao(String)
    var errorDescription: String? { if case .thongBao(let s) = self { return s }; return nil }
}

// MARK: - Nhập địa chỉ lần đầu

private struct GeminiNhapDiaChiView: View {
    @Binding var diaChi: String
    @State private var nhap = ""

    var body: some View {
        List {
            Section {
                TextField("http://192.168.1.21:7681/…", text: $nhap)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .font(.system(.callout, design: .monospaced))
                Button("Lưu") { diaChi = nhap }
                    .disabled(GeminiMayDevAPI.chuanHoa(nhap) == nil)
            } header: {
                Text("Địa chỉ máy dev")
            } footer: {
                Text("Dán địa chỉ có đường dẫn bí mật (file C:\\Tools\\webterm\\dang-nhap.txt trên máy dev). Chỉ dùng được khi điện thoại bắt wifi quán.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.appNen)
    }
}

// MARK: - Chat

private struct GeminiChatView: View {
    let api: GeminiMayDevAPI
    let doiDiaChi: () -> Void

    @State private var tin: [GeminiTin] = []
    @State private var dangChay = false
    @State private var rev = 0
    @State private var nhap = ""
    @State private var loiKetNoi: String?
    @State private var dangGui = false
    @State private var hoiCuocMoi = false
    @State private var daTai = false
    @FocusState private var dangGo: Bool

    private var nhapRong: Bool { nhap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                if !daTai {
                    HStack { Spacer(); ProgressView(); Spacer() }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else if tin.isEmpty {
                    Text("Hỏi hay giao việc cho Gemini trên máy dev (đọc code D:\\Code, chạy lệnh, sửa file…).")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                ForEach(tin) { m in
                    GeminiDongTin(tin: m)
                        .id(m.id)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                }
                Color.clear.frame(height: 1).id("cuoi")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.appNen)
            .onChange(of: tin) { _ in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo("cuoi", anchor: .bottom) }
            }
            .onChange(of: daTai) { _ in proxy.scrollTo("cuoi", anchor: .bottom) }
        }
        .safeAreaInset(edge: .bottom) { oNhap }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { hoiCuocMoi = true } label: { Label("Cuộc trò chuyện mới", systemImage: "square.and.pencil") }
                    Button(role: .destructive) { doiDiaChi() } label: { Label("Đổi địa chỉ máy dev", systemImage: "link") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog("Bắt đầu cuộc trò chuyện mới?", isPresented: $hoiCuocMoi, titleVisibility: .visible) {
            Button("Cuộc mới", role: .destructive) { Task { await cuocMoi() } }
            Button("Huỷ", role: .cancel) {}
        } message: {
            Text("Gemini sẽ không nhớ nội dung cuộc hiện tại.")
        }
        .task { await theoDoi() }
    }

    private var oNhap: some View {
        VStack(spacing: 0) {
            if let loiKetNoi {
                Text(loiKetNoi)
                    .font(.footnote)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Color.red.opacity(0.85))
            }
            if dangChay {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Gemini đang làm…").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Button("Dừng") { Task { await api.dung() } }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.red)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Nhắn cho Gemini…", text: $nhap, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($dangGo)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 18))
                Button {
                    Task { await gui() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(nhapRong || dangChay || dangGui ? Color.textMuted : Color.brandPrimary)
                }
                .disabled(nhapRong || dangChay || dangGui)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private func apDung(_ s: GeminiTrangThai) {
        rev = s.rev
        dangChay = s.running
        if tin != s.messages { tin = s.messages }
        daTai = true
        loiKetNoi = nil
    }

    /// Vòng hỏi trạng thái suốt lúc màn hình mở (long-poll, không tốn pin khi không có gì mới).
    private func theoDoi() async {
        while !Task.isCancelled {
            do {
                apDung(try await api.trangThai(rev: rev))
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled { return }
                loiKetNoi = "Không nối được máy dev — điện thoại đã bắt wifi quán chưa?"
                daTai = true
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    private func gui() async {
        let t = nhap.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        dangGui = true
        defer { dangGui = false }
        do {
            apDung(try await api.gui(t))
            nhap = ""
        } catch {
            loiKetNoi = error.localizedDescription
        }
    }

    private func cuocMoi() async {
        do { apDung(try await api.cuocMoi()) } catch { loiKetNoi = error.localizedDescription }
    }
}

// MARK: - Một tin

private struct GeminiDongTin: View {
    let tin: GeminiTin

    var body: some View {
        if tin.role == "user" {
            HStack {
                Spacer(minLength: 40)
                Text(tin.text)
                    .textSelection(.enabled)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.brandPrimary, in: RoundedRectangle(cornerRadius: 16))
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let tools = tin.tools, !tools.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(tools.enumerated()), id: \.offset) { _, t in
                            Text("▸ " + t)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                }
                ForEach(Array(GeminiDongTin.tachDoan(tin.text).enumerated()), id: \.offset) { _, doan in
                    if doan.laCode {
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(doan.noiDung)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(8)
                        }
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                    } else {
                        Text(GeminiDongTin.markdown(doan.noiDung))
                            .textSelection(.enabled)
                    }
                }
                if tin.status == "running" && tin.text.isEmpty && (tin.tools ?? []).isEmpty {
                    Text("Đang nghĩ…").font(.callout).foregroundStyle(.secondary)
                }
                if tin.status == "stopped" {
                    Text("Đã dừng").font(.caption).foregroundStyle(.orange)
                }
                if tin.status == "error" {
                    Text(tin.loi ?? "Lỗi").font(.caption).foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    struct Doan { let noiDung: String; let laCode: Bool }

    /// Tách khối ``` code ``` ra để hiện chữ đơn cách, cuộn ngang.
    static func tachDoan(_ s: String) -> [Doan] {
        var kq: [Doan] = []
        let phan = s.components(separatedBy: "```")
        for (i, p) in phan.enumerated() {
            if i % 2 == 1 {
                var dong = p.components(separatedBy: "\n")
                if let dau = dong.first, !dau.contains(" "), dong.count > 1 { dong.removeFirst() } // bỏ tên ngôn ngữ
                let code = dong.joined(separator: "\n").trimmingCharacters(in: .newlines)
                if !code.isEmpty { kq.append(Doan(noiDung: code, laCode: true)) }
            } else {
                let t = p.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { kq.append(Doan(noiDung: t, laCode: false)) }
            }
        }
        return kq
    }

    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}
