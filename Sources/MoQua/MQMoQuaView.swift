import SwiftUI
import UIKit

/// Tab Mở quà: chạm hộp → nắp bay, con vật nhảy từ trong hộp lên, đọc tên. Chạm con vật → đọc lại; chạm hộp → đóng lại, lắc chờ
/// lượt mới (chủ quán 27/12/2026; trước đó tự đóng sau 5 giây).
/// Kiểu lắc + bật lò xo bê từ Hộp quà may mắn của AppDatHangIOS (UuDaiView.giftBoxView); hộp mở vẽ lại (Gemini) không xu, tách
/// 3 lớp nắp / thân / mặt trước để con vật chui từ TRONG hộp ra.
struct MQMoQuaView: View {
    let ngu: MQNgu
    let that: Bool
    var moSan: MQDongVat?
    @EnvironmentObject private var am: MQAm
    @EnvironmentObject private var kho: MQKho
    @State private var tui = MQTui()
    @State private var con: MQDongVat?
    @State private var daMo = false
    @State private var luot = 0
    @State private var khoaCham = false
    @State private var nhun = false

    var body: some View {
        GeometryReader { geo in
            let rong = min(geo.size.width * 0.80, (geo.size.height - 90) / 1.52)
            ZStack {
                MQTiaSang()
                    .opacity(daMo ? 1 : 0)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ZStack {
                        MQChuTo(chu: con?.ten(ngu) ?? " ")
                            .scaleEffect(daMo ? 1 : 0.4)
                            .opacity(daMo ? 1 : 0)
                        Text(ngu.chu(.cham))
                            .font(.system(size: 24, weight: .heavy, design: .rounded))
                            .foregroundStyle(MQ.do_.opacity(0.75))
                            .opacity(daMo ? 0 : 1)
                    }
                    .frame(height: 74)
                    .padding(.horizontal, 16)
                    hop(rong)
                    Spacer(minLength: 0)
                }
                MQPhaoGiay(luot: luot)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay(vungCham(mieng: (geo.size.height + 74 + rong * 1.52) / 2 - rong * 447 / 823 * 0.74))
        }
        .onChange(of: ngu) { n in
            // Đang mở mà đổi cờ: nghe ngay tên con này bằng tiếng vừa chọn.
            guard daMo, let con else { return }
            am.doc(con, n)
        }
        .onAppear {
            guard let moSan, con == nil else { return }
            con = moSan
            daMo = true
            luot += 1
        }
    }

    private func hop(_ rong: CGFloat) -> some View {
        let caoThan = rong * 447 / 823
        let lechThan = rong * 0.06          // dải nơ bên phải dài hơn → thân hộp lệch trái trong ảnh
        return ZStack(alignment: .bottom) {
            // Nắp: từ miệng hộp bay lên góc phải, vừa bay vừa nghiêng.
            Image("MQNap").resizable().scaledToFit()
                .frame(width: rong)
                .scaleEffect(daMo ? 0.62 : 0.9, anchor: .bottom)
                .rotationEffect(.degrees(daMo ? 14 : 0), anchor: .bottom)
                .offset(x: daMo ? rong * 0.27 : 0, y: daMo ? -rong * 1.13 : -rong * 0.34)
                .opacity(daMo ? 1 : 0)

            Image("MQThan").resizable().scaledToFit()
                .frame(width: rong)
                .offset(x: lechThan)
                .opacity(daMo ? 1 : 0)

            if let con {
                MQHinh(con: con, that: that, co: rong * 0.76)
                    .shadow(color: Color.black.opacity(0.22), radius: 7, x: 0, y: 4)
                    .scaleEffect(daMo ? (nhun ? 1.1 : 1) : 0.25, anchor: .bottom)
                    .offset(y: daMo ? -caoThan * 0.79 : -caoThan * 0.1)
                    .opacity(daMo ? 1 : 0)
            }

            // Mặt trước của hộp che con vật lúc còn chui lên; lên tới nơi thì cả con ở trên miệng hộp, thấy đủ chân.
            Image("MQThanTruoc").resizable().scaledToFit()
                .frame(width: rong)
                .offset(x: lechThan)
                .opacity(daMo ? 1 : 0)

            // Hộp đóng, lắc liên tục tính theo thời gian — không bị animation khác cắt giữa chừng.
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: daMo)) { tl in
                let goc: Double = daMo ? 0 : 5 * sin(tl.date.timeIntervalSinceReferenceDate * 2 * .pi * 2.2)
                Image("MQQuaDong").resizable().scaledToFit()
                    .frame(width: rong * 0.95)
                    .rotationEffect(.degrees(goc), anchor: .bottom)
            }
            .scaleEffect(daMo ? 1.1 : 1, anchor: .bottom)
            .opacity(daMo ? 0 : 1)
        }
        .frame(width: rong, height: rong * 1.52, alignment: .bottom)
        .accessibilityElement()
        .accessibilityLabel(daMo ? (con?.ten(ngu) ?? "") : ngu.chu(.cham))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { chamConVat() }
        .accessibilityAction(named: Text(ngu.chu(daMo ? .dongHop : .cham))) { chamHop() }
    }

    /// Từ miệng hộp trở lên là con vật, trở xuống là hộp — chia cả màn làm hai cho ngón tay bé dễ trúng.
    private func vungCham(mieng: CGFloat) -> some View {
        VStack(spacing: 0) {
            Color.clear.contentShape(Rectangle()).onTapGesture { chamConVat() }.frame(height: max(0, mieng))
            Color.clear.contentShape(Rectangle()).onTapGesture { chamHop() }
        }
        .accessibilityHidden(true)
    }

    private func chamHop() {
        // Bé hay đập liên tục: bỏ qua các lần chạm dồn trong lúc hộp đang bật ra/đóng lại.
        guard !khoaCham else { return }
        if daMo { dong() } else { mo() }
    }

    private func chamConVat() {
        guard daMo else { return chamHop() }
        guard !khoaCham, let con else { return }
        khoa(0.6)
        am.doc(con, ngu)
        withAnimation(.easeOut(duration: 0.12)) { nhun = true }
        Task {
            try? await Task.sleep(nanoseconds: 130_000_000)
            withAnimation(.interpolatingSpring(stiffness: 220, damping: 8)) { nhun = false }
        }
    }

    private func mo() {
        guard let moi = tui.boc(that: that) else { return }
        // Khoá đủ lâu để bé nghe trọn tên rồi mới đóng được hộp.
        khoa(1.7)
        con = moi
        kho.them(moi)
        luot += 1
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        am.keu(.mo)
        am.doc(moi, ngu, tre: 0.55)
        withAnimation(.interpolatingSpring(stiffness: 170, damping: 12)) { daMo = true }
    }

    private func dong() {
        khoa(0.45)
        withAnimation(.easeInOut(duration: 0.35)) { daMo = false }
    }

    private func khoa(_ giay: Double) {
        khoaCham = true
        Task {
            try? await Task.sleep(nanoseconds: UInt64(giay * 1_000_000_000))
            khoaCham = false
        }
    }
}
