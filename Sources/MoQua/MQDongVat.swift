import Foundation

// Bé mở quà — mini app trong AppQuanLy (chủ quán 27/12/2026: làm cho con gái chơi, sau này tách app riêng miễn phí cho các bé).
// Cả thư mục MoQua tự đứng riêng: ảnh (MQAssets), tiếng (Am), bảng tên (MQTen.json), màu — KHÔNG gọi mạng, không thu thập gì,
// không dùng gì của app quản lý. Tách app thì mang nguyên thư mục đi, lấy MQMiniApp làm màn gốc. Mọi tên bắt đầu bằng MQ.
// Nguồn: hình vẽ Fluent Emoji (MIT, MQGiayPhepFluentEmoji.txt phải đi kèm); hình "giống thật" vẽ bằng Gemini (thay ảnh chụp CC0 kém đều, 27/12); giọng trẻ em
// Vivibe (điều khoản 3.6 cho đóng gói vào app); nhạc tự tổng hợp. Thêm con/tiếng: D:\Code\scripts\be-mo-qua (README).

/// Tiếng đọc + tiếng của giao diện — đúng 5 thứ tiếng Vivibe có giọng.
enum MQNgu: String, CaseIterable, Identifiable {
    case vi, en, ja
    case indo = "id"
    case tl

    var id: String { rawValue }

    var co: String {
        switch self {
        case .vi: return "🇻🇳"
        case .en: return "🇺🇸"
        case .ja: return "🇯🇵"
        case .indo: return "🇮🇩"
        case .tl: return "🇵🇭"
        }
    }

    var tenTieng: String {
        switch self {
        case .vi: return "Tiếng Việt"
        case .en: return "English"
        case .ja: return "日本語"
        case .indo: return "Bahasa Indonesia"
        case .tl: return "Filipino"
        }
    }

    func chu(_ c: MQChu) -> String {
        let ds: [String]
        switch c {
        case .moQua: ds = ["Mở quà", "Open gifts", "あける", "Buka kado", "Buksan"]
        case .doBe: ds = ["Đố bé", "Quiz", "クイズ", "Kuis", "Hulaan"]
        case .suuTap: ds = ["Sưu tập", "My animals", "ずかん", "Koleksi", "Koleksyon"]
        case .cham: ds = ["Chạm vào hộp quà!", "Tap the gift!", "タッチしてね！", "Sentuh kadonya!", "Pindutin ang regalo!"]
        case .hinhVe: ds = ["Hình vẽ", "Cartoon", "え", "Kartun", "Drowing"]
        case .hinhThat: ds = ["Giống thật", "Realistic", "リアル", "Realistis", "Makatotoo"]
        case .giuThoat: ds = ["Giữ để thoát", "Hold to exit", "ながおしで おわる", "Tahan untuk keluar", "Diinan para lumabas"]
        case .dongHop: ds = ["Đóng hộp quà", "Close the gift", "はこを とじる", "Tutup kado", "Isara ang regalo"]
        case .nhac: ds = ["Nhạc", "Music", "おんがく", "Musik", "Musika"]
        }
        return ds[Self.allCases.firstIndex(of: self) ?? 0]
    }

    /// Câu đố hiện trên màn (chỉ đọc thành tiếng tên con vật).
    func hoi(_ ten: String) -> String {
        switch self {
        case .vi: return "\(ten) đâu?"
        case .en: return "Where is the \(ten.lowercased())?"
        case .ja: return "\(ten)は どこ？"
        case .indo: return "Di mana \(ten.lowercased())?"
        case .tl: return "Nasaan ang \(ten.lowercased())?"
        }
    }
}

enum MQChu {
    case moQua, doBe, suuTap, cham, hinhVe, hinhThat, giuThoat, dongHop, nhac
}

struct MQDongVat: Decodable, Equatable, Identifiable {
    /// Mã, cũng là tên ảnh ("MQ_" hình vẽ, "MQT_" hình thật) và tên file tiếng ("mq_<tiếng>_<mã>.m4a").
    let id: String
    private let tenTheoTieng: [String: String]
    /// Có ảnh chụp thật không (khủng long thì không).
    let that: Bool

    private enum CodingKeys: String, CodingKey {
        case id, that
        case tenTheoTieng = "ten"
    }

    func ten(_ ngu: MQNgu) -> String { tenTheoTieng[ngu.rawValue] ?? "" }

    func anh(that dungThat: Bool) -> String { (dungThat && that ? "MQT_" : "MQ_") + id }

    func tiengDoc(_ ngu: MQNgu) -> String { "mq_\(ngu.rawValue)_\(id)" }

    static func == (a: MQDongVat, b: MQDongVat) -> Bool { a.id == b.id }

    static let tatCa: [MQDongVat] = {
        guard let url = Bundle.main.url(forResource: "MQTen", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let ds = try? JSONDecoder().decode([MQDongVat].self, from: data) else { return [] }
        return ds
    }()

    /// Các con dùng được với kiểu hình đang chọn.
    static func dung(that: Bool) -> [MQDongVat] {
        that ? tatCa.filter(\.that) : tatCa
    }
}

/// Túi bốc ngẫu nhiên: ra đủ hết các con rồi mới lặp, và không bao giờ ra 1 con hai lần liền.
struct MQTui {
    private var conLai: [MQDongVat] = []
    private var vuaRa: MQDongVat?

    mutating func boc(that: Bool) -> MQDongVat? {
        if that { conLai.removeAll { !$0.that } }
        if conLai.isEmpty {
            conLai = MQDongVat.dung(that: that).shuffled()
            if conLai.count > 1, conLai.last == vuaRa { conLai.swapAt(0, conLai.count - 1) }
        }
        guard let con = conLai.popLast() else { return nil }
        vuaRa = con
        return con
    }
}

/// Một câu đố: 1 con cần tìm + 3 con khác, xáo thứ tự.
struct MQCauDo: Equatable {
    let dap: MQDongVat
    let chon: [MQDongVat]

    init(dap: MQDongVat, that: Bool) {
        self.dap = dap
        let khac = MQDongVat.dung(that: that).filter { $0 != dap }.shuffled().prefix(3)
        chon = (Array(khac) + [dap]).shuffled()
    }
}
