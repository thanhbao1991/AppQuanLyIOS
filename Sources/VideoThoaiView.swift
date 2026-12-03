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
    var id: String { lyDoMuaId }
}

struct VideoThoaiDaTaoDto: Decodable, Identifiable, Hashable {
    let lyDoMuaId: String
    let tinhHuong: String
    let caiCo: String
    let ngayTao: String?
    let tenFile: String
    let giay: Double?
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

    @State private var thoai: [VideoThoaiLoiDto] = []
    @State private var daTao: [VideoThoaiDaTaoDto] = []
    @State private var chon: String?
    @State private var dangTai = true
    @State private var dangTao = false
    @State private var loi: String?
    @State private var xem: VideoThoaiDaTaoDto?

    var body: some View {
        List {
            Section {
                if dangTai && thoai.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if thoai.isEmpty {
                    Text("Món này đã dùng hết thoại có giọng. Nhắn Claude tạo thêm.").foregroundStyle(.secondary)
                }
                ForEach(thoai) { t in
                    Button {
                        chon = (chon == t.lyDoMuaId) ? nil : t.lyDoMuaId
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: chon == t.lyDoMuaId ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(chon == t.lyDoMuaId ? Color.accentColor : .secondary)
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(t.tinhHuong).font(.body.weight(.medium)).foregroundStyle(.primary)
                                Text(t.caiCo).foregroundStyle(.primary)
                                HStack(spacing: 4) {
                                    if t.tinhCam == true {
                                        Image(systemName: "heart.fill").foregroundStyle(.pink)
                                    }
                                    Text(tenNhom(t.nhomCo) + " · " + String(repeating: "★", count: max(0, min(5, t.diem))))
                                        .foregroundStyle(.secondary)
                                }
                                .font(.caption)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .disabled(dangTao)
                }
            } header: {
                Text("Chọn thoại")
            } footer: {
                Text("Giọng đã tạo sẵn nên chưa sửa lời ở đây được — muốn đổi câu thì nhắn Claude tạo giọng mới.")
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
        .navigationTitle(mon.ten)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await tao() }
            } label: {
                HStack(spacing: 8) {
                    if dangTao { ProgressView().tint(.white) }
                    Text(dangTao ? "Đang dựng video…" : "Tạo video").font(.headline)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(chon == nil || dangTao)
            .padding(.horizontal).padding(.vertical, 8)
            .background(Color(.systemGroupedBackground))
        }
        .sheet(item: $xem) { v in VideoThoaiXemView(video: v, tenMon: mon.ten) }
        .refreshable { await tai() }
        .task { await tai() }
    }

    private func tenNhom(_ n: String) -> String {
        ["TuThuong": "Tự thưởng", "TinhTao": "Tỉnh táo", "NghiNgoi": "Nghỉ ngơi", "MoiNguoiKhac": "Mời người khác",
         "BanNenDatShip": "Bận nên đặt ship", "SucKhoe": "Sức khoẻ", "ThoiTiet": "Thời tiết", "GanKet": "Gắn kết",
         "QuaTang": "Quà tặng", "ThoiQuen": "Thói quen"][n] ?? "Khác"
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
        if let t { thoai = t; if let c = chon, !t.contains(where: { $0.lyDoMuaId == c }) { chon = nil } }
        if let d { daTao = d }
        loi = (t == nil || d == nil) ? "Không tải được dữ liệu, kéo xuống để thử lại." : nil
        dangTai = false
    }

    private func tao() async {
        guard let c = chon else { return }
        dangTao = true
        loi = nil
        let r = await APIClient.shared.taoVideoThoai(sanPhamId: mon.sanPhamId, lyDoMuaId: c)
        dangTao = false
        if let v = r.data {
            chon = nil
            await tai()
            daThayDoi()
            xem = v
        } else {
            loi = r.loi
        }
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
                        .buttonStyle(.borderedProminent)
                    }
                }
                if let thongBao { Text(thongBao).font(.footnote).foregroundStyle(.secondary) }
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

    private func luuVaoAnh(_ url: URL) async {
        let quyen = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard quyen == .authorized || quyen == .limited else {
            thongBao = "Chưa cho phép lưu vào Ảnh (Cài đặt › app này › Ảnh)."
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
            thongBao = "Đã lưu vào Ảnh."
        } catch {
            thongBao = "Lưu không được: \(error.localizedDescription)"
        }
    }
}
