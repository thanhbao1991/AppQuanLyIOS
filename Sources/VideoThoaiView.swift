import AVFoundation
import AVKit
import Photos
import SwiftUI

// ---- DTO /api/video-thoai ----
struct VideoThoaiMonDto: Decodable, Identifiable, Hashable {
    let sanPhamId: String
    let ten: String
    let soThoai: Int
    let soDaTao: Int
    var id: String { sanPhamId }
}

struct VideoThoaiLoiDto: Decodable, Identifiable, Hashable {
    let lyDoMuaId: String
    let tinhHuong: String
    let caiCo: String
    let nhomCo: String
    let diem: Int
    /// Câu về người thân/bạn bè/cảm xúc — server xếp lên đầu (chủ quán 03/12).
    let tinhCam: Bool?
    /// Đã có giọng sẵn trên server (không sửa lời thì khỏi gọi Vivibe).
    let coGiong: Bool?
    var id: String { lyDoMuaId }
}

struct VideoThoaiDaTaoDto: Decodable, Identifiable, Hashable {
    let lyDoMuaId: String
    let tinhHuong: String
    let caiCo: String
    let ngayTao: String?
    let tenFile: String
    let giay: Double?
    /// Mô tả + hashtag TikTok soạn sẵn ở server (nút "Đăng TikTok" chép vào bộ nhớ tạm).
    let moTa: String?
    var id: String { tenFile }
}

/// Menu › Công cụ › Video Thoại (03/12/2026). Chọn món → chọn thoại → server dựng Video Thoại (ảnh chân dung ở quầy +
/// giọng Quang Hùng + phụ đề + tên món) → xem, lưu vào Ảnh, chia sẻ TikTok. Chủ quán chốt: CHỈ hiện món đã có ảnh chân
/// dung và CHỈ thoại đã có giọng (Claude tạo sẵn từ kho "cái cớ tiêu dùng" LyDoMuas). Mỗi cặp món + thoại chỉ tạo 1 lần —
/// tạo xong cặp đó chuyển sang mục "Đã tạo" (tải lại được), không bao giờ lặp.
struct VideoThoaiView: View {
    @State private var mon: [VideoThoaiMonDto] = []
    @State private var dangTai = true
    @State private var loi: String?

    var body: some View {
        List {
            if dangTai && mon.isEmpty {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if let loi {
                Text(loi).foregroundStyle(.red)
            } else if mon.isEmpty {
                Text("Chưa có món nào sẵn sàng. Nhắn Claude chụp ảnh chân dung món và tạo thêm thoại.")
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(mon) { m in
                        NavigationLink {
                            VideoThoaiMonView(mon: m) { Task { await tai() } }
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(m.ten).font(.body.weight(.medium))
                                Text(moTa(m)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } footer: {
                    Text("Chỉ hiện món đã có ảnh chân dung ở quầy và thoại đã có giọng Quang Hùng.")
                }
            }
        }
        .navigationTitle("Video Thoại")
        .refreshable { await tai() }
        .task { await tai() }
    }

    private func moTa(_ m: VideoThoaiMonDto) -> String {
        var s = "\(m.soThoai) thoại chưa dùng"
        if m.soDaTao > 0 { s += " · \(m.soDaTao) video đã tạo" }
        return s
    }

    private func tai() async {
        dangTai = true
        let r = await APIClient.shared.getVideoThoaiMon()
        if let d = r.data { mon = d; loi = nil } else { loi = r.loi }
        dangTai = false
    }
}

struct VideoThoaiMonView: View {
    let mon: VideoThoaiMonDto
    var daThayDoi: () -> Void = {}

    private enum Loc: String, CaseIterable { case tatCa = "Tất cả", tinhCam = "Tình cảm", xam = "Xàm xàm", coGiong = "Có giọng" }

    @State private var thoai: [VideoThoaiLoiDto] = []
    @State private var daTao: [VideoThoaiDaTaoDto] = []
    @State private var dangTai = true
    @State private var loi: String?
    @State private var xem: VideoThoaiDaTaoDto?
    @State private var sua: VideoThoaiLoiDto?
    @State private var tim = ""
    @State private var loc: Loc = .tatCa

    private var dsLoc: [VideoThoaiLoiDto] {
        let q = tim.trimmingCharacters(in: .whitespaces).lowercased()
        return thoai.filter { t in
            switch loc {
            case .tatCa: break
            case .tinhCam: if t.tinhCam != true { return false }
            case .xam: if t.nhomCo != "Xam" { return false }
            case .coGiong: if t.coGiong != true { return false }
            }
            return q.isEmpty || (t.tinhHuong + " " + t.caiCo).lowercased().contains(q)
        }
    }

    var body: some View {
        List {
            Section {
                Picker("Lọc", selection: $loc) {
                    ForEach(Loc.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section {
                if dangTai && thoai.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if dsLoc.isEmpty {
                    Text(thoai.isEmpty ? "Kho đã hết thoại chưa dùng. Nhắn Claude viết thêm." : "Không có thoại khớp.")
                        .foregroundStyle(.secondary)
                }
                ForEach(dsLoc) { t in
                    Button { sua = t } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t.tinhHuong).font(.body.weight(.medium)).foregroundStyle(.primary)
                            Text(t.caiCo).foregroundStyle(.primary)
                            HStack(spacing: 4) {
                                if t.tinhCam == true { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                                if t.coGiong == true { Image(systemName: "waveform").foregroundStyle(.green) }
                                Text(tenNhom(t.nhomCo) + " · " + String(repeating: "★", count: max(0, min(5, t.diem))))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.caption)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } header: {
                Text("Chọn thoại (\(dsLoc.count))")
            } footer: {
                Text("Bấm vào thoại để sửa lời rồi tạo video. Sóng xanh = đã có giọng sẵn (không sửa thì tạo nhanh hơn, không tốn credit).")
            }

            if let loi {
                Section { Text(loi).foregroundStyle(.red) }
            }

            if !daTao.isEmpty {
                Section("Đã tạo") {
                    ForEach(daTao) { v in
                        Button { xem = v } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(v.tinhHuong + " " + v.caiCo).foregroundStyle(.primary)
                                    if let n = v.ngayTao { Text(ngay(n)).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Image(systemName: "play.circle").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $tim, prompt: "Tìm thoại")
        .navigationTitle(mon.ten)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sua) { t in
            VideoThoaiSuaView(mon: mon, thoai: t) { v in
                sua = nil
                Task {
                    await tai()
                    daThayDoi()
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    xem = v
                }
            }
        }
        .sheet(item: $xem) { v in VideoThoaiXemView(video: v, tenMon: mon.ten) }
        .refreshable { await tai() }
        .task { await tai() }
    }

    private func tenNhom(_ n: String) -> String {
        ["TuThuong": "Tự thưởng", "TinhTao": "Tỉnh táo", "NghiNgoi": "Nghỉ ngơi", "MoiNguoiKhac": "Mời người khác",
         "BanNenDatShip": "Bận nên đặt ship", "SucKhoe": "Sức khoẻ", "ThoiTiet": "Thời tiết", "GanKet": "Gắn kết",
         "QuaTang": "Quà tặng", "ThoiQuen": "Thói quen", "Xam": "Xàm xàm"][n] ?? "Khác"
    }

    private func ngay(_ s: String) -> String {
        // "2026-12-03T21:10:00.123" → "21:10 03/12"
        let p = s.split(separator: "T")
        guard p.count == 2 else { return s }
        let d = p[0].split(separator: "-"), t = p[1].prefix(5)
        return d.count == 3 ? "\(t) \(d[2])/\(d[1])" : s
    }

    private func tai() async {
        dangTai = true
        async let a = APIClient.shared.getVideoThoaiLoi(sanPhamId: mon.sanPhamId)
        async let b = APIClient.shared.getVideoThoaiDaTao(sanPhamId: mon.sanPhamId)
        let (t, d) = await (a, b)
        if let t { thoai = t }
        if let d { daTao = d }
        loi = (t == nil || d == nil) ? "Không tải được dữ liệu, kéo xuống để thử lại." : nil
        dangTai = false
    }
}

/// Sửa lời 1 thoại rồi tạo video (chủ quán 04/12: "để tôi có thể sửa thoại, và tạo video từ thoại đã sửa"). Không sửa +
/// đã có giọng → server dùng giọng sẵn; sửa lời / chưa có giọng → server tạo giọng Quang Hùng qua Vivibe (tốn credit).
struct VideoThoaiSuaView: View {
    let mon: VideoThoaiMonDto
    let thoai: VideoThoaiLoiDto
    var xong: (VideoThoaiDaTaoDto) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var cau1 = ""
    @State private var cau2 = ""
    @State private var dangTao = false
    @State private var loi: String?

    private var daSua: Bool {
        cau1.trimmingCharacters(in: .whitespacesAndNewlines) != thoai.tinhHuong
            || cau2.trimmingCharacters(in: .whitespacesAndNewlines) != thoai.caiCo
    }

    /// Đếm tiếng (từ) — video <= ~10 giây ứng với <= ~17 tiếng (thoại xàm cho tới ~22).
    private var soTieng: Int {
        (cau1 + " " + cau2).replacingOccurrences(of: "…", with: " ").split(whereSeparator: { $0.isWhitespace }).count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Câu 1 (tình huống)", text: $cau1, axis: .vertical).lineLimit(1...4)
                    TextField("Câu 2 (câu chốt)", text: $cau2, axis: .vertical).lineLimit(1...4)
                } header: {
                    Text("Lời thoại")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(soTieng) tiếng" + (soTieng > 22 ? " — hơi dài, video có thể quá 10 giây" : ""))
                            .foregroundStyle(soTieng > 22 ? .orange : .secondary)
                        if daSua || thoai.coGiong != true {
                            Text("Sẽ tạo giọng Quang Hùng mới (tốn credit Vivibe). Lời đã sửa được lưu lại vào kho.")
                        } else {
                            Text("Dùng giọng đã có sẵn.")
                        }
                    }
                }
                if let loi { Section { Text(loi).foregroundStyle(.red) } }
                if daSua {
                    Section {
                        Button("Trả lại lời gốc") { cau1 = thoai.tinhHuong; cau2 = thoai.caiCo }
                    }
                }
            }
            .navigationTitle(mon.ten)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() }.disabled(dangTao) } }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task { await tao() }
                } label: {
                    HStack(spacing: 8) {
                        if dangTao { ProgressView().tint(.white) }
                        Text(dangTao ? "Đang tạo giọng & dựng video…" : "Tạo video").font(.headline)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(dangTao || cau1.trimmingCharacters(in: .whitespaces).isEmpty || cau2.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.horizontal).padding(.vertical, 8)
                .background(Color(.systemGroupedBackground))
            }
            .interactiveDismissDisabled(dangTao)
            .onAppear { cau1 = thoai.tinhHuong; cau2 = thoai.caiCo }
        }
    }

    private func tao() async {
        dangTao = true
        loi = nil
        let a = cau1.trimmingCharacters(in: .whitespacesAndNewlines), b = cau2.trimmingCharacters(in: .whitespacesAndNewlines)
        let r = await APIClient.shared.taoVideoThoai(sanPhamId: mon.sanPhamId, lyDoMuaId: thoai.lyDoMuaId,
                                                    tinhHuong: daSua ? a : nil, caiCo: daSua ? b : nil)
        dangTao = false
        if let v = r.data { xong(v) } else { loi = r.loi }
    }
}

/// Xem video vừa tạo / đã tạo — tải về máy (cần token) rồi phát, lưu vào Ảnh, chia sẻ.
struct VideoThoaiXemView: View {
    let video: VideoThoaiDaTaoDto
    let tenMon: String
    @Environment(\.dismiss) private var dismiss
    @State private var file: URL?
    @State private var player: AVPlayer?
    @State private var loi: String?
    @State private var thongBao: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let player {
                    VideoPlayer(player: player)
                        .aspectRatio(9.0 / 16.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .onAppear { player.play() }
                } else if let loi {
                    Spacer(); Text(loi).foregroundStyle(.red); Spacer()
                } else {
                    Spacer(); ProgressView("Đang tải video…"); Spacer()
                }

                Text(video.tinhHuong + " " + video.caiCo)
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)

                if let file {
                    // Chủ quán 04/12 chọn "bán tự động": 1 nút lưu video vào Ảnh + chép mô tả + mở TikTok; nhạc gợi ý,
                    // vị trí, Đăng chủ quán tự bấm (không bot/API đăng hộ — không muốn rủi ro khoá kênh).
                    Button {
                        Task { await dangTikTok(file) }
                    } label: {
                        Label("Đăng TikTok", systemImage: "music.note").font(.headline)
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.black)
                    HStack(spacing: 12) {
                        Button {
                            Task { await luuVaoAnh(file) }
                        } label: {
                            Label("Lưu vào Ảnh", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                        ShareLink(item: file) {
                            Label("Chia sẻ", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                if let thongBao { Text(thongBao).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
            }
            .padding()
            .navigationTitle(tenMon)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
            .task {
                if let u = await APIClient.shared.taiVideoThoai(tenFile: video.tenFile) {
                    file = u
                    batTiengKhiImLang()
                    player = AVPlayer(url: u)
                } else {
                    loi = "Không tải được video."
                }
            }
            .onDisappear {
                player?.pause()
                traLaiAmThanh()
            }
        }
    }

    // Chủ quán 03/12: "xem trước không có tiếng, tải về mới có" — session mặc định (.soloAmbient) bị nút im lặng tắt tiếng.
    // Màn xem video dùng .playback như app Ảnh, đóng màn thì trả lại cấu hình cũ (bộ đàm/âm báo đơn tự đặt session riêng).
    @State private var amCu: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?

    private func batTiengKhiImLang() {
        let s = AVAudioSession.sharedInstance()
        if amCu == nil { amCu = (s.category, s.mode, s.categoryOptions) }
        try? s.setCategory(.playback, mode: .moviePlayback)
        try? s.setActive(true)
    }

    private func traLaiAmThanh() {
        guard let (c, m, o) = amCu else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(c, mode: m, options: o)
        try? s.setActive(false, options: .notifyOthersOnDeactivation)
        amCu = nil
    }

    @State private var daLuu = false

    @discardableResult
    private func luuVaoAnh(_ url: URL) async -> Bool {
        if daLuu { thongBao = "Video đã có trong Ảnh."; return true }
        let quyen = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard quyen == .authorized || quyen == .limited else {
            thongBao = "Chưa cho phép lưu vào Ảnh (Cài đặt › app này › Ảnh)."
            return false
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
            daLuu = true
            thongBao = "Đã lưu vào Ảnh."
            return true
        } catch {
            thongBao = "Lưu không được: \(error.localizedDescription)"
            return false
        }
    }

    /// Lưu video vào Ảnh (1 lần) → chép mô tả + hashtag → mở app TikTok. Phần còn lại chủ quán tự bấm trong TikTok.
    private func dangTikTok(_ url: URL) async {
        guard await luuVaoAnh(url) else { return }
        let moTa = video.moTa ?? (video.tinhHuong + " " + video.caiCo + "\n\n#denncoffee #krongpac #phuocankrongpac")
        UIPasteboard.general.string = moTa
        player?.pause()
        thongBao = "Đã lưu video + chép mô tả. Trong TikTok: ＋ → chọn video mới nhất → nhạc gợi ý đầu (20%) → dán mô tả → vị trí Đenn Coffee → Đăng."
        try? await Task.sleep(nanoseconds: 600_000_000)
        let tiktok = URL(string: "snssdk1233://")!
        if await UIApplication.shared.open(tiktok) { return }
        if let web = URL(string: "https://www.tiktok.com/") { await UIApplication.shared.open(web) }
    }
}
