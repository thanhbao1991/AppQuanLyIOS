import SwiftUI
import UIKit

/// Mời khách cài app: copy một mẫu MoiCaiAppText rồi mở Business Suite/Messenger/Zalo cho người dùng TỰ dán, tự gửi (Zalo/Facebook cấm nhắn tự động).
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
        UIPasteboard.general.string = MoiCaiAppText.layMauKe()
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
            Text("Bấm là copy sẵn câu mời, qua đó dán rồi gửi.").font(.footnote).foregroundColor(.textMuted)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task {
            don = await APIClient.shared.getHoaDonDetail(hoaDonId)
            dangTai = false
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

/// 5 mẫu tin mời cài app, xoay vòng mỗi lần bấm (chủ quán chốt chữ 26/12/2026, giữ nguyên từng chữ). CHỈ AppQuanLy — F8 Desktop dùng
/// câu riêng ở TinMoiCaiApp.cs. Ưu đãi phải khớp voucher APPFIRST (giảm 20% đơn đầu, không mức tối đa) — đổi voucher thì sửa chữ.
enum MoiCaiAppText {
    static let khoaLuot = "moiCaiApp.luot"

    static let mau = [
        """
        🛵 Đơn hàng của bạn đang được giao đến nơi. Cảm ơn bạn đã tin tưởng và lựa chọn Đenn Coffee. 🥰

        📲 Hệ thống gửi bạn thông tin ứng dụng Đenn Coffee để thuận tiện hơn trong những lần đặt món tiếp theo.

        🎁 Tài khoản mới có ưu đãi giảm 20% cho đơn hàng đầu tiên trên app.

        👉 https://appdathang.denncoffee.com
        """,
        """
        🥰 Cảm ơn bạn đã dành sự tin yêu cho Đenn Coffee!

        🛵 Đơn hàng của bạn hiện đang được giao đến nơi.

        📲 Hệ thống xin gửi bạn đường dẫn ứng dụng đặt hàng của quán để tham khảo và sử dụng khi cần.

        🎁 Khách hàng mới được giảm 20% cho đơn đầu tiên trên app.

        👉 https://appdathang.denncoffee.com
        """,
        """
        🛵 Đơn hàng đang được giao đến bạn. Đenn Coffee cảm ơn bạn rất nhiều! 🥰

        📲 Hệ thống xin chia sẻ ứng dụng Đenn Coffee để bạn tiện lưu lại, sử dụng khi muốn đặt món vào những lần tiếp theo.

        🎁 Bạn sẽ được giảm 20% cho đơn hàng đầu tiên khi đặt qua app.

        👉 https://appdathang.denncoffee.com
        """,
        """
        🛵 Đơn hàng đang trên đường đến bạn rồi nhé! ❤️

        Cảm ơn bạn đã tiếp tục ủng hộ Đenn Coffee.

        📲 Hệ thống gửi kèm ứng dụng đặt hàng của quán để bạn tiện sử dụng khi cần, không phải mất thời gian nhắn tin đặt món.

        🎁 Đơn đầu tiên trên app được giảm 20%.

        👉 https://appdathang.denncoffee.com
        """,
        """
        🛵 Đơn hàng của bạn đang được giao đến. Cảm ơn bạn đã lựa chọn Đenn Coffee! 🥰

        📲 Một thông tin nhỏ từ hệ thống: Đenn Coffee đã có ứng dụng đặt hàng riêng, giúp bạn chủ động lựa chọn món và theo dõi đơn hàng.

        🎁 Nếu chưa từng đặt qua app, bạn được giảm 20% cho đơn đầu tiên.

        👉 https://appdathang.denncoffee.com
        """
    ]

    /// Mẫu của lượt này rồi chuyển sang mẫu kế — lượt nhớ riêng từng máy, tắt app không mất.
    static func layMauKe(_ luu: UserDefaults = .standard) -> String {
        let luot = luu.integer(forKey: khoaLuot)
        let viTri = mau.indices.contains(luot) ? luot : 0
        luu.set((viTri + 1) % mau.count, forKey: khoaLuot)
        return mau[viTri]
    }
}
