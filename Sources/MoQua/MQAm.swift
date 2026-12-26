import AVFoundation

/// Toàn bộ âm thanh của game: nhạc nền lặp, tiếng động, giọng đọc tên. File nằm trong app — không cần mạng.
@MainActor
final class MQAm: ObservableObject {
    enum Tieng: String { case mo = "mq_mo", dung = "mq_dung", sai = "mq_sai" }

    private static let toNhac: Float = 0.22
    private static let toNhacKhiDoc: Float = 0.06

    private var nhac: AVAudioPlayer?
    private var giong: AVAudioPlayer?
    private var dong: [String: AVAudioPlayer] = [:]
    private var henToLai: Task<Void, Never>?
    private var henDoc: Task<Void, Never>?
    private var amCu: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    private var batNhac = true

    /// Vào game / từ nền trở lại. Dùng .playback để máy gạt nút im lặng vẫn có tiếng.
    func batDau(nhac bat: Bool) {
        let s = AVAudioSession.sharedInstance()
        if amCu == nil { amCu = (s.category, s.mode, s.categoryOptions) }
        try? s.setCategory(.playback, mode: .default)
        try? s.setActive(true)
        if nhac == nil {
            nhac = tao("mq_nhac")
            nhac?.numberOfLoops = -1
            nhac?.volume = Self.toNhac
            for t in [Tieng.mo, .dung, .sai] { dong[t.rawValue] = tao(t.rawValue) }
        }
        datNhac(bat)
    }

    /// Xuống nền: phải tự dừng — AppQuanLy có quyền chạy âm thanh nền (bộ đàm) nên nhạc sẽ kêu tiếp cả khi tắt màn hình.
    func tamDung() {
        henDoc?.cancel()
        nhac?.pause()
        giong?.stop()
    }

    /// Đóng game: trả lại cấu hình âm thanh cũ cho app.
    func ketThuc() {
        tamDung()
        henToLai?.cancel()
        guard let (c, m, o) = amCu else { return }
        let s = AVAudioSession.sharedInstance()
        try? s.setActive(false, options: .notifyOthersOnDeactivation)
        try? s.setCategory(c, mode: m, options: o)
        amCu = nil
    }

    func datNhac(_ bat: Bool) {
        batNhac = bat
        if bat { nhac?.play() } else { nhac?.pause() }
    }

    func keu(_ t: Tieng) {
        let p = dong[t.rawValue]
        p?.currentTime = 0
        p?.volume = 0.5
        p?.play()
    }

    /// Đọc tên con vật, sau `tre` giây (chừa chỗ cho tiếng mở quà). Nhạc nhỏ lại trong lúc đọc.
    func doc(_ con: MQDongVat, _ ngu: MQNgu, tre: Double = 0) {
        henDoc?.cancel()
        henToLai?.cancel()
        giong?.stop()
        guard let p = tao(con.tiengDoc(ngu)) else { return }
        giong = p
        nhac?.setVolume(Self.toNhacKhiDoc, fadeDuration: 0.15)
        henDoc = Task {
            if tre > 0 { try? await Task.sleep(nanoseconds: UInt64(tre * 1_000_000_000)) }
            guard !Task.isCancelled else { return }
            p.play()
        }
        henToLai = Task {
            try? await Task.sleep(nanoseconds: UInt64((tre + p.duration + 0.2) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            nhac?.setVolume(Self.toNhac, fadeDuration: 0.6)
        }
    }

    private func tao(_ ten: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: ten, withExtension: "m4a") else { return nil }
        let p = try? AVAudioPlayer(contentsOf: url)
        p?.prepareToPlay()
        return p
    }
}
