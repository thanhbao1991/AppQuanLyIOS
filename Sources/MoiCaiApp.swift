import SwiftUI
import UIKit

/// Mời khách cài app: copy poster (PosterMoiApp) rồi mở Business Suite/Messenger/Zalo cho người dùng TỰ dán, tự gửi (Zalo/Facebook cấm nhắn tự động).
@MainActor
enum MoiCaiApp {
    enum Kenh {
        /// Khách nhắn Page quán — chủ quán trả lời bằng Meta Business Suite.
        case businessSuite
        case messenger
        /// SĐT của đơn — có thì mở thẳng chat với số đó, nil/không phải số di động thì chỉ mở app Zalo.
        case zalo(sdt: String?)
    }

    /// Báo backend khách của đơn đã được mời — push "đang giao" sau đó ghi "(đã mời dd/MM)".
    static func moi(_ kenh: Kenh, hoaDonId: String) {
        if let poster = PosterMoiApp.anh() { UIPasteboard.general.image = poster }
        switch kenh {
        case .businessSuite:
            // business.facebook.com là universal link của app Business Suite; không mở được app thì mở trang web hộp thư.
            mo("https://business.facebook.com/latest/inbox/all", duPhong: "https://business.facebook.com/latest/inbox/all")
        case .messenger:
            // Không mở thẳng được chat của khách: Messenger không nhận mã nào Facebook cấp cho Page.
            mo("https://www.messenger.com/t/", duPhong: "fb-messenger://")
        case .zalo(let sdt):
            if let so = soZalo(sdt) {
                mo("https://zalo.me/\(so)", duPhong: "zalo://")
            } else if let zalo = URL(string: "zalo://") {
                UIApplication.shared.open(zalo)
            }
        }
        // App xuống nền ngay khi app kia mở — xin thêm vài giây để request đi xong.
        let nen = UIApplication.shared.beginBackgroundTask(withName: "da-moi-app")
        Task {
            _ = await APIClient.shared.daMoiApp(hoaDonId: hoaDonId)
            await PosterMoiApp.taiBanMoi()
            UIApplication.shared.endBackgroundTask(nen)
        }
    }

    /// "0901.234.567" / "+84 901 234 567" → "0901234567"; nil nếu không phải số di động VN 10 số.
    nonisolated static func soZalo(_ sdt: String?) -> String? {
        var so = (sdt ?? "").filter { $0.isASCII && $0.isNumber }
        if so.hasPrefix("84"), so.count == 11 { so = "0" + so.dropFirst(2) }
        return so.count == 10 && so.hasPrefix("0") ? so : nil
    }

    /// Chạm push "đang giao" (chủ quán 25/12/2026 chọn: hiện 3 nút Business Suite / Messenger / Zalo). Trình bày bằng UIKit từ màn trên cùng vì lúc
    /// chạm có thể đang mở sheet khác — .sheet của SwiftUI ở gốc sẽ không hiện được. App vừa bị đánh thức thì chờ active tối đa 3 giây.
    static func hienChonKenh(hoaDonId: String) async {
        for _ in 0..<30 where UIApplication.shared.applicationState != .active || manTrenCung() == nil {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        guard let man = manTrenCung() else { return }
        let host = UIHostingController(rootView: MoiCaiAppChonKenhView(hoaDonId: hoaDonId))
        host.overrideUserInterfaceStyle = .light // khoá Light như AppMobileIOSApp
        host.sheetPresentationController?.detents = [.medium()]
        host.sheetPresentationController?.prefersGrabberVisible = true
        man.present(host, animated: true)
    }

    private static func manTrenCung() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var man = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
        while let tren = man?.presentedViewController, !tren.isBeingDismissed { man = tren }
        return man
    }

    private static func mo(_ link: String, duPhong: String) {
        guard let url = URL(string: link) else { return }
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { moDuoc in
            if !moDuoc, let duPhong = URL(string: duPhong) { UIApplication.shared.open(duPhong) }
        }
    }
}

/// Poster mời cài app (chủ quán 27/12/2026: thay 25 mẫu chữ bằng 1 poster). Ảnh lấy từ máy chủ nên đổi poster không cần ra bản app mới;
/// chưa tải được thì dùng bản đóng gói. Nguồn: D:\Code\scratch\poster-moi-app\build.py → scripts/vps/appdathang/poster-moi-app.jpg.
/// Chữ trên poster phải khớp voucher APPFIRST (giảm 20% đơn app đầu) — đổi voucher thì làm lại poster.
enum PosterMoiApp {
    private static let url = URL(string: "https://appdathang.denncoffee.com/poster-moi-app.jpg")!

    private static var file: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("poster-moi-app.jpg")
    }

    static func anh() -> UIImage? {
        UIImage(contentsOfFile: file.path)
            ?? Bundle.main.path(forResource: "poster-moi-app", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
    }

    /// Hỏi máy chủ có poster mới không (chưa đổi thì chỉ tốn một câu hỏi, không tải lại ảnh).
    static func taiBanMoi() async {
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadRevalidatingCacheData
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              UIImage(data: data) != nil else { return }
        try? data.write(to: file, options: .atomic)
    }
}

private struct MoiCaiAppChonKenhView: View {
    let hoaDonId: String

    @Environment(\.dismiss) private var dismiss
    @State private var don: HoaDonDetailDto?
    @State private var dangTai = true

    var body: some View {
        VStack(spacing: 12) {
            Text("Mời cài app").font(.title3.bold())
            Text(don?.tenKhachHangText ?? " ").font(.headline)
            Text(don?.soDienThoaiText ?? " ").font(.subheadline).foregroundColor(.textMuted)
            nut("Meta Business Suite", icon: "briefcase.fill", mau: Color(red: 0.11, green: 0.17, blue: 0.2), kenh: .businessSuite)
            nut("Messenger", icon: "message.fill", mau: Color(red: 0, green: 0.52, blue: 1), kenh: .messenger)
            nut("Zalo", icon: "phone.bubble.left.fill", mau: Color(red: 0, green: 0.41, blue: 0.85), kenh: .zalo(sdt: don?.soDienThoaiText))
                .disabled(dangTai) // chưa có SĐT thì chưa mở đúng chat được
                .opacity(dangTai ? 0.5 : 1)
            Text("Bấm là copy sẵn poster, qua đó dán rồi gửi.").font(.footnote).foregroundColor(.textMuted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task {
            async let poster: Void = PosterMoiApp.taiBanMoi()
            don = await APIClient.shared.getHoaDonDetail(hoaDonId)
            dangTai = false
            await poster
        }
    }

    private func nut(_ ten: String, icon: String, mau: Color, kenh: MoiCaiApp.Kenh) -> some View {
        Button {
            MoiCaiApp.moi(kenh, hoaDonId: hoaDonId)
            dismiss()
        } label: {
            Label(ten, systemImage: icon)
                .font(.title3.bold())
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(mau)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}
