import SwiftUI
import LocalAuthentication

enum SKTab: Hashable {
    case tongQuan, hoSo, xuHuong, theoDoi, them
}

private struct SKDongKey: EnvironmentKey {
    static var defaultValue: () -> Void { {} }
}

private struct SKKhoaKey: EnvironmentKey {
    static var defaultValue: () -> Void { {} }
}

extension EnvironmentValues {
    /// Đóng mini app (nút ✕).
    var skDong: () -> Void {
        get { self[SKDongKey.self] }
        set { self[SKDongKey.self] = newValue }
    }

    /// Khoá lại ngay (đòi Face ID/mật mã lần sau).
    var skKhoa: () -> Void {
        get { self[SKKhoaKey.self] }
        set { self[SKKhoaKey.self] = newValue }
    }
}

/// Mini app "Sổ sức khoẻ gia đình" — mở toàn màn hình từ Menu của AppQuanLy (chỉ tài khoản chủ quán), giao diện riêng,
/// nút ✕ góc phải trên như mini app trong Shopee/Zalo. Mở bằng Face ID/mật mã máy, tự khoá khi app xuống nền.
struct SKMiniApp: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = SKStore(cong: APIClient.shared)
    @State private var tab: SKTab = .tongQuan
    @State private var daMoKhoa = false
    @State private var dangMoKhoa = false
    @State private var loiKhoa: String?
    @State private var che = false
    @State private var tuNen = false

    var body: some View {
        ZStack {
            SK.nen.ignoresSafeArea()
            if daMoKhoa {
                noiDung
            } else {
                SKManKhoa(dangMoKhoa: dangMoKhoa, loi: loiKhoa, moKhoa: { Task { await moKhoa() } }, dong: { dismiss() })
            }
            if che {
                SKManChe()
            }
        }
        .preferredColorScheme(.light)
        .environment(\.locale, Locale(identifier: "vi_VN"))
        .tint(SK.chinh)
        .task { await moKhoa() }
        .onChange(of: scenePhase) { pha in
            switch pha {
            case .background:
                daMoKhoa = false
                che = false
                tuNen = true
            case .inactive:
                // Hộp Face ID cũng làm app "inactive" — chỉ che khi đang mở (lúc khoá màn hình không có gì để lộ).
                if daMoKhoa { che = true }
            case .active:
                che = false
                // Chỉ tự hỏi lại khi vừa từ nền lên — bấm "Để sau" thì không hỏi dồn liên tục.
                if tuNen {
                    tuNen = false
                    Task { await moKhoa() }
                }
            @unknown default:
                break
            }
        }
    }

    private var noiDung: some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .tongQuan: SKTongQuanView(chuyenTab: { tab = $0 })
                case .hoSo: SKHoSoView()
                case .xuHuong: SKXuHuongView()
                case .theoDoi: SKTheoDoiView()
                case .them: SKThemView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            SKThanhTab(tab: $tab)
        }
        .environmentObject(store)
        .environment(\.skDong, { dismiss() })
        .environment(\.skKhoa, { daMoKhoa = false })
        .task {
            if !store.daTaiLanDau { await store.taiDau() }
        }
    }

    private func moKhoa() async {
        guard !daMoKhoa, !dangMoKhoa else { return }
        dangMoKhoa = true
        let ctx = LAContext()
        ctx.localizedCancelTitle = "Để sau"
        var loi: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &loi) else {
            // Máy chưa đặt mật mã: không khoá được — vẫn cho vào (đã sau đăng nhập tài khoản chủ quán).
            daMoKhoa = true
            dangMoKhoa = false
            return
        }
        do {
            let ok = try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Mở Sổ sức khoẻ gia đình")
            daMoKhoa = ok
            loiKhoa = ok ? nil : "Chưa mở khoá được."
        } catch {
            loiKhoa = "Chưa mở khoá — chạm nút bên dưới để thử lại."
        }
        dangMoKhoa = false
    }
}

/// Màn khoá / chào khi mới mở.
private struct SKManKhoa: View {
    let dangMoKhoa: Bool
    let loi: String?
    let moKhoa: () -> Void
    let dong: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            SK.nenDau.ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(Color.white.opacity(0.18))
                        .frame(width: 104, height: 104)
                    Image(systemName: "heart.text.square.fill")
                        .font(.system(size: 56, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
                Text("Sổ sức khoẻ")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                Text("Hồ sơ khám, xét nghiệm, thuốc và tiêm chủng của cả nhà")
                    .font(SK.font(.subheadline))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Spacer()
                if dangMoKhoa {
                    ProgressView().tint(Color.white)
                } else {
                    if let loi {
                        Text(loi).font(SK.font(.footnote)).foregroundStyle(Color.white.opacity(0.9))
                    }
                    Button(action: moKhoa) {
                        Label("Mở khoá", systemImage: "faceid")
                    }
                    .buttonStyle(SKNutChinh(mau: SK.dam))
                    .padding(.horizontal, 40)
                }
                Spacer().frame(height: 30)
            }
            SKNutDong(dong: dong, menu: nil)
                .padding(.trailing, 14)
                .padding(.top, 6)
        }
    }
}

/// Che nội dung khi app vào bộ chuyển ứng dụng (ảnh chụp nhanh không lộ kết quả xét nghiệm).
private struct SKManChe: View {
    var body: some View {
        ZStack {
            SK.nenDau.ignoresSafeArea()
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(Color.white)
        }
    }
}

/// Viên nút góc phải trên kiểu mini app: [⋯ | ✕].
struct SKNutDong: View {
    let dong: () -> Void
    let menu: AnyView?

    var body: some View {
        HStack(spacing: 0) {
            if let menu {
                menu
                    .frame(width: 40, height: 30)
                Rectangle().fill(Color.white.opacity(0.35)).frame(width: 1, height: 16)
            }
            Button(action: dong) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 40, height: 30)
            }
            .accessibilityLabel("Đóng Sổ sức khoẻ")
        }
        .background(Capsule().fill(Color.black.opacity(0.18)))
        .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.5))
    }
}

/// Đầu trang chung của các tab: tiêu đề, viên nút đóng, dãy chọn thành viên.
struct SKDauTrang: View {
    let tieuDe: String
    var hienNguoi = true
    @EnvironmentObject private var store: SKStore
    @Environment(\.skDong) private var dong
    @Environment(\.skKhoa) private var khoa
    @State private var themNguoi = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text(tieuDe)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                SKNutDong(dong: dong, menu: AnyView(menuPhu))
            }
            if hienNguoi {
                dayNguoi
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .background(
            SK.nenDau
                .clipShape(SKBoGoc(banKinh: 26))
                .ignoresSafeArea(edges: .top)
        )
        .sheet(isPresented: $themNguoi) {
            SKThanhVienForm(tv: nil)
                .environmentObject(store)
        }
    }

    private var menuPhu: some View {
        Menu {
            Button {
                Task { await store.taiDau() }
            } label: {
                Label("Làm mới", systemImage: "arrow.clockwise")
            }
            Button {
                themNguoi = true
            } label: {
                Label("Thêm thành viên", systemImage: "person.badge.plus")
            }
            Button {
                khoa()
            } label: {
                Label("Khoá ngay", systemImage: "lock.fill")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 40, height: 30)
        }
    }

    private var dayNguoi: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.thanhViens) { tv in
                    SKChipNguoi(tv: tv, mau: store.mau(tv), dangChon: tv.id == store.chonId) {
                        Task { await store.chon(tv.id) }
                    }
                }
                Button {
                    themNguoi = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                        Text(store.thanhViens.isEmpty ? "Thêm người đầu tiên" : "Thêm").font(SK.font(.subheadline, .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().stroke(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
            }
        }
    }
}

private struct SKChipNguoi: View {
    let tv: SKThanhVien
    let mau: Color
    let dangChon: Bool
    let chon: () -> Void

    var body: some View {
        Button(action: chon) {
            HStack(spacing: 6) {
                SKAvatar(ten: tv.tenHienThi, mau: mau, co: 26)
                Text(tv.tenHienThi)
                    .font(SK.font(.subheadline, .semibold))
                    .foregroundStyle(dangChon ? SK.dam : Color.white)
                    .lineLimit(1)
            }
            .padding(.leading, 4)
            .padding(.trailing, 12)
            .padding(.vertical, 4)
            .background(Capsule().fill(dangChon ? Color.white : Color.white.opacity(0.18)))
        }
    }
}

/// Bo 2 góc dưới của đầu trang.
struct SKBoGoc: Shape {
    var banKinh: CGFloat

    func path(in rect: CGRect) -> Path {
        let p = UIBezierPath(roundedRect: rect, byRoundingCorners: [.bottomLeft, .bottomRight],
                             cornerRadii: CGSize(width: banKinh, height: banKinh))
        return Path(p.cgPath)
    }
}

/// Thanh tab nổi của mini app.
private struct SKThanhTab: View {
    @Binding var tab: SKTab

    var body: some View {
        HStack(spacing: 0) {
            nut(.tongQuan, "house.fill", "Tổng quan")
            nut(.hoSo, "doc.text.fill", "Hồ sơ")
            nut(.xuHuong, "chart.xyaxis.line", "Xu hướng")
            nut(.theoDoi, "heart.text.square.fill", "Theo dõi")
            nut(.them, "square.grid.2x2.fill", "Thêm")
        }
        .padding(.horizontal, 6)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(
            SK.the
                .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: -2)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func nut(_ t: SKTab, _ icon: String, _ ten: String) -> some View {
        Button {
            tab = t
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                Text(ten)
                    .font(SK.font(.caption2, .semibold))
            }
            .foregroundStyle(tab == t ? SK.chinh : SK.chuPhu.opacity(0.8))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Dòng mở mini app trong Menu của AppQuanLy — biểu tượng gradient riêng để nhìn là biết "app trong app".
struct SKLoiVaoMenu: View {
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(SK.nenDau)
                    .frame(width: 38, height: 38)
                Image(systemName: "heart.text.square.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Sổ sức khoẻ")
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text("Khám, xét nghiệm, thuốc của cả nhà")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(Color.secondary)
            }
            Spacer()
            Image(systemName: "arrow.up.forward.app")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SK.chinh)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}
