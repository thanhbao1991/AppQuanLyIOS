import SwiftUI
import UIKit

enum MQTab: CaseIterable {
    case moQua, doBe, suuTap

    var chu: MQChu {
        switch self {
        case .moQua: return .moQua
        case .doBe: return .doBe
        case .suuTap: return .suuTap
        }
    }

    var icon: String {
        switch self {
        case .moQua: return "gift.fill"
        case .doBe: return "questionmark.circle.fill"
        case .suuTap: return "square.grid.3x3.fill"
        }
    }
}

/// Các con bé đã mở được — lưu trên máy.
@MainActor
final class MQKho: ObservableObject {
    private static let khoa = "mq.daMo"
    @Published private(set) var daMo = Set(UserDefaults.standard.stringArray(forKey: MQKho.khoa) ?? [])

    func them(_ con: MQDongVat) {
        guard daMo.insert(con.id).inserted else { return }
        UserDefaults.standard.set(daMo.sorted(), forKey: Self.khoa)
    }
}

/// "Bé mở quà": mở hộp quà gặp con vật và nghe tên (5 thứ tiếng), đố tìm con vật, xem lại bộ sưu tập.
struct MQMiniApp: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var am = MQAm()
    @StateObject private var kho = MQKho()
    @AppStorage("mq.ngu") private var nguLuu = MQNgu.vi.rawValue
    @AppStorage("mq.hinhThat") private var hinhThat = false
    @AppStorage("mq.nhac") private var nhac = true
    @State private var tab: MQTab
    private let moSan: MQDongVat?

    /// `tab`/`moSan` chỉ dùng khi xem thử, chụp ảnh giới thiệu: vào thẳng một tab, hoặc hộp đã mở sẵn một con.
    init(tab: MQTab = .moQua, moSan: MQDongVat? = nil) {
        _tab = State(initialValue: tab)
        self.moSan = moSan
    }

    private var ngu: MQNgu { MQNgu(rawValue: nguLuu) ?? .vi }

    var body: some View {
        VStack(spacing: 0) {
            thanhTren
            Group {
                switch tab {
                case .moQua: MQMoQuaView(ngu: ngu, that: hinhThat, moSan: moSan)
                case .doBe: MQDoBeView(ngu: ngu, that: hinhThat)
                case .suuTap: MQSuuTapView(ngu: ngu, that: hinhThat)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            hangCo
            thanhTab
        }
        .background(MQ.nen.ignoresSafeArea())
        .environmentObject(am)
        .environmentObject(kho)
        .preferredColorScheme(.light)
        .statusBarHidden()
        // Bé hay quẹt lung tung: mép màn hình phải vuốt 2 lần mới ra ngoài.
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .onAppear { am.batDau(nhac: nhac) }
        .onDisappear { am.ketThuc() }
        .onChange(of: scenePhase) { pha in
            if pha == .active { am.batDau(nhac: nhac) } else { am.tamDung() }
        }
    }

    private var thanhTren: some View {
        HStack(spacing: 8) {
            nutTren(hinhThat ? "camera.fill" : "paintpalette.fill", ngu.chu(hinhThat ? .hinhThat : .hinhVe)) { hinhThat.toggle() }
            nutTren(nhac ? "music.note" : "speaker.slash.fill", ngu.chu(.nhac)) {
                nhac.toggle()
                am.datNhac(nhac)
            }
            Spacer(minLength: 4)
            MQNutThoat(nhacChu: ngu.chu(.giuThoat)) { dismiss() }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private func nutTren(_ icon: String, _ chu: String, _ lam: @escaping () -> Void) -> some View {
        Button(action: lam) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 14, weight: .bold))
                Text(chu).font(.system(size: 14, weight: .bold, design: .rounded)).lineLimit(1)
            }
            .foregroundStyle(MQ.do_)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Capsule().fill(Color.white.opacity(0.85)))
        }
        .buttonStyle(.plain)
    }

    /// Chọn tiếng: đang mở quà mà chạm cờ khác thì nghe luôn tên con đó bằng tiếng ấy.
    private var hangCo: some View {
        HStack(spacing: 10) {
            ForEach(MQNgu.allCases) { n in
                Button {
                    nguLuu = n.rawValue
                } label: {
                    Text(n.co)
                        .font(.system(size: 30))
                        .frame(width: 52, height: 44)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(n == ngu ? 1 : 0.35)))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(n == ngu ? MQ.cam : Color.clear, lineWidth: 3))
                        .scaleEffect(n == ngu ? 1.08 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(n.tenTieng)
                .accessibilityAddTraits(n == ngu ? .isSelected : [])
            }
        }
        .animation(.easeOut(duration: 0.2), value: nguLuu)
        .padding(.vertical, 8)
    }

    private var thanhTab: some View {
        HStack(spacing: 0) {
            ForEach(MQTab.allCases, id: \.self) { t in
                Button {
                    tab = t
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 22, weight: .bold))
                        Text(ngu.chu(t.chu)).font(.system(size: 13, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(tab == t ? MQ.do_ : Color.gray)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .background(Color.white.opacity(0.92).ignoresSafeArea(edges: .bottom))
    }
}

/// Nút ✕ phải GIỮ 1 giây mới thoát — bé bấm nhầm không lọt ra app quản lý. Chạm nhẹ thì hiện lời nhắc.
private struct MQNutThoat: View {
    let nhacChu: String
    let thoat: () -> Void
    @State private var dangGiu = false
    @State private var hienNhac = false

    var body: some View {
        HStack(spacing: 6) {
            if hienNhac {
                Text(nhacChu)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.black.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .transition(.opacity)
            }
            ZStack {
                Circle().fill(Color.black.opacity(0.18))
                Circle()
                    .trim(from: 0, to: dangGiu ? 1 : 0)
                    .stroke(MQ.do_, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white)
            }
            .frame(width: 34, height: 34)
            .padding(6)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 1, maximumDistance: 40, perform: thoat) { nhan in
                withAnimation(nhan ? .linear(duration: 1) : .easeOut(duration: 0.2)) { dangGiu = nhan }
                if nhan { nhac() }
            }
            .accessibilityElement()
            .accessibilityLabel(nhacChu)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { thoat() }
        }
    }

    private func nhac() {
        withAnimation { hienNhac = true }
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            withAnimation { hienNhac = false }
        }
    }
}

/// Dòng mở game trong Menu của AppQuanLy — cùng kiểu với lối vào Sổ sức khoẻ.
struct MQLoiVaoMenu: View {
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(MQ.nenIcon)
                    .frame(width: 38, height: 38)
                Image(systemName: "gift.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Bé mở quà")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text("Mở hộp quà, học tên con vật")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(Color.secondary)
            }
            Spacer()
            Image(systemName: "arrow.up.forward.app")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(MQ.do_)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}
