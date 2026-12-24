import SwiftUI

// Sổ sức khoẻ gia đình — mini app trong AppQuanLy (25/12/2026). Cả thư mục SucKhoe tự đứng riêng: màu, chữ, model, gọi
// mạng (qua giao thức SKCong) đều của riêng nó, chỉ dùng chung APIClient làm cổng mạng — tách thành app riêng sau này
// thì mang nguyên thư mục đi, viết một SKCong khác. Mọi tên bắt đầu bằng SK để không đụng tên trong app quản lý.

/// Bảng màu + kiểu chữ riêng — cố ý KHÁC hẳn app quản lý (xanh ngọc + san hô, chữ bo tròn) để mở lên là thấy đang ở
/// "app trong app".
enum SK {
    static let chinh = Color(red: 0.063, green: 0.627, blue: 0.549)     // #10A08C
    static let dam = Color(red: 0.031, green: 0.400, blue: 0.369)       // #08665E
    static let nhat = Color(red: 0.890, green: 0.969, blue: 0.941)      // #E3F7F0
    static let nen = Color(red: 0.957, green: 0.980, blue: 0.973)       // #F4FAF8
    static let sanHo = Color(red: 1.0, green: 0.478, blue: 0.349)       // #FF7A59
    static let chu = Color(red: 0.102, green: 0.161, blue: 0.200)
    static let chuPhu = Color(red: 0.420, green: 0.478, blue: 0.518)
    static let vien = Color(red: 0.878, green: 0.918, blue: 0.906)
    static let the = Color.white

    static let xanhLa = Color(red: 0.133, green: 0.627, blue: 0.420)    // bình thường
    static let vang = Color(red: 0.851, green: 0.600, blue: 0.031)      // theo dõi
    static let cam = Color(red: 0.949, green: 0.443, blue: 0.110)       // cần lưu ý
    static let do_ = Color(red: 0.878, green: 0.243, blue: 0.243)       // bất thường rõ
    static let xam = Color(red: 0.580, green: 0.620, blue: 0.650)       // chưa đánh giá

    static var nenDau: LinearGradient {
        LinearGradient(colors: [Color(red: 0.035, green: 0.522, blue: 0.494), Color(red: 0.224, green: 0.765, blue: 0.620)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Màu theo mức đánh giá (MucDoSucKhoe phía máy chủ: 0 chưa đánh giá … 4 bất thường rõ rệt).
    static func mau(_ mucDo: Int) -> Color {
        switch mucDo {
        case 1: return xanhLa
        case 2: return vang
        case 3: return cam
        case 4: return do_
        default: return xam
        }
    }

    static func tenMucDo(_ mucDo: Int) -> String {
        switch mucDo {
        case 1: return "Bình thường"
        case 2: return "Theo dõi"
        case 3: return "Cần lưu ý"
        case 4: return "Bất thường rõ"
        default: return "Chưa đánh giá"
        }
    }

    static func iconMucDo(_ mucDo: Int) -> String {
        switch mucDo {
        case 1: return "checkmark.circle.fill"
        case 2: return "eye.circle.fill"
        case 3: return "exclamationmark.circle.fill"
        case 4: return "exclamationmark.triangle.fill"
        default: return "circle.dashed"
        }
    }

    /// Xu hướng: "cai-thien" | "xau-di" | "dao-dong" | "on-dinh" | "thay-doi" | "mot-lan".
    static func mauXuHuong(_ xh: String?) -> Color {
        switch xh {
        case "cai-thien": return xanhLa
        case "xau-di": return do_
        case "dao-dong", "thay-doi": return vang
        default: return chuPhu
        }
    }

    static func iconXuHuong(_ xh: String?) -> String {
        switch xh {
        // "cải thiện/xấu đi" là gần/xa khoảng bình thường hơn, không phải số tăng/giảm — tránh mũi tên lên/xuống gây hiểu lầm.
        case "cai-thien": return "hand.thumbsup.circle.fill"
        case "xau-di": return "hand.thumbsdown.circle.fill"
        case "dao-dong": return "waveform.path.ecg"
        case "thay-doi": return "arrow.left.arrow.right.circle"
        case "on-dinh": return "equal.circle.fill"
        default: return "circle"
        }
    }

    static func tenXuHuong(_ xh: String?) -> String {
        switch xh {
        case "cai-thien": return "Đang cải thiện"
        case "xau-di": return "Đang xấu đi"
        case "dao-dong": return "Dao động"
        case "thay-doi": return "Có thay đổi"
        case "on-dinh": return "Ổn định"
        case "mot-lan": return "Mới có 1 lần"
        default: return ""
        }
    }

    static func font(_ kieu: Font.TextStyle, _ dam: Font.Weight = .regular) -> Font {
        .system(kieu, design: .rounded).weight(dam)
    }

    /// Màu đại diện cho từng thành viên (vòng tròn chữ cái đầu).
    static func mauNguoi(_ i: Int) -> Color {
        let bang: [Color] = [
            Color(red: 0.063, green: 0.627, blue: 0.549), Color(red: 1.0, green: 0.478, blue: 0.349),
            Color(red: 0.384, green: 0.443, blue: 0.890), Color(red: 0.882, green: 0.369, blue: 0.627),
            Color(red: 0.937, green: 0.663, blue: 0.157), Color(red: 0.239, green: 0.588, blue: 0.851),
        ]
        return bang[((i % bang.count) + bang.count) % bang.count]
    }
}

/// Thẻ trắng bo tròn — khối dựng chính của mọi màn.
struct SKThe<NoiDung: View>: View {
    var dem: CGFloat = 16
    @ViewBuilder var noiDung: NoiDung

    var body: some View {
        noiDung
            .padding(dem)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SK.the))
            .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 3)
    }
}

/// Nhãn mức đánh giá (viên thuốc màu).
struct SKHuyHieu: View {
    let mucDo: Int
    var chu: String? = nil

    var body: some View {
        Text(chu ?? SK.tenMucDo(mucDo))
            .font(SK.font(.caption2, .semibold))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(SK.mau(mucDo))
            .background(Capsule().fill(SK.mau(mucDo).opacity(0.14)))
    }
}

/// Viên nhỏ trung tính (đơn vị, ngày bệnh, số lượng…).
struct SKVien: View {
    let chu: String
    var icon: String? = nil
    var mau: Color = SK.dam

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .semibold)) }
            Text(chu).font(SK.font(.caption2, .semibold)).lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(mau)
        .background(Capsule().fill(mau.opacity(0.10)))
    }
}

struct SKTieuDeMuc: View {
    let chu: String
    var icon: String? = nil
    var mau: Color = SK.chu

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(mau)
            }
            Text(chu).font(SK.font(.headline, .bold)).foregroundStyle(mau)
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }
}

/// Màn trống (iOS 16 chưa có ContentUnavailableView).
struct SKTrong: View {
    let icon: String
    let tieuDe: String
    var moTa: String? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(SK.chinh.opacity(0.7))
            Text(tieuDe).font(SK.font(.headline, .semibold)).foregroundStyle(SK.chu)
            if let moTa {
                Text(moTa).font(SK.font(.subheadline)).foregroundStyle(SK.chuPhu).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
    }
}

struct SKLoiView: View {
    let loi: String
    var thuLai: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 34)).foregroundStyle(SK.cam)
            Text(loi).font(SK.font(.subheadline)).foregroundStyle(SK.chu).multilineTextAlignment(.center)
            if let thuLai {
                Button("Thử lại", action: thuLai)
                    .font(SK.font(.subheadline, .semibold))
                    .foregroundStyle(SK.chinh)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 20)
    }
}

struct SKNutChinh: ButtonStyle {
    var mau: Color = SK.chinh

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SK.font(.body, .semibold))
            .foregroundStyle(Color.white)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(mau))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct SKNutPhu: ButtonStyle {
    var mau: Color = SK.chinh

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(SK.font(.subheadline, .semibold))
            .foregroundStyle(mau)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(mau.opacity(0.12)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Vòng tròn chữ cái đầu của thành viên.
struct SKAvatar: View {
    let ten: String
    let mau: Color
    var co: CGFloat = 40

    private var chuDau: String {
        let tu = ten.split(separator: " ")
        guard let cuoi = tu.last?.first else { return "?" }
        return String(cuoi).uppercased()
    }

    var body: some View {
        Text(chuDau)
            .font(.system(size: co * 0.42, weight: .bold, design: .rounded))
            .foregroundStyle(Color.white)
            .frame(width: co, height: co)
            .background(Circle().fill(mau))
    }
}

/// Dòng "nhãn: giá trị" gọn trong thẻ.
struct SKDongThongTin: View {
    let icon: String
    let nhan: String
    let giaTri: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(SK.chinh).frame(width: 18)
            Text(nhan).font(SK.font(.subheadline)).foregroundStyle(SK.chuPhu)
            Spacer(minLength: 8)
            Text(giaTri).font(SK.font(.subheadline, .medium)).foregroundStyle(SK.chu).multilineTextAlignment(.trailing)
        }
    }
}

/// Xếp các viên/chip thành nhiều dòng (tràn thì xuống dòng): SKDongChay { SKVien(...) ... }.
struct SKDongChay<NoiDung: View>: View {
    var cach: CGFloat = 6
    @ViewBuilder var noiDung: NoiDung

    var body: some View {
        SKDongChayLayout(cach: cach).callAsFunction { noiDung }
    }
}

struct SKDongChayLayout: Layout {
    var cach: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rong = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var caoDong: CGFloat = 0
        var rongMax: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > rong {
                x = 0
                y += caoDong + cach
                caoDong = 0
            }
            x += s.width + cach
            caoDong = max(caoDong, s.height)
            rongMax = max(rongMax, x - cach)
        }
        return CGSize(width: min(rongMax, rong), height: y + caoDong)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var caoDong: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX {
                x = bounds.minX
                y += caoDong + cach
                caoDong = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + cach
            caoDong = max(caoDong, s.height)
        }
    }
}

/// Ô nhập số trong Form: nhãn — ô — đơn vị.
struct SKONhapSo: View {
    let nhan: String
    @Binding var chu: String
    var donVi: String = ""
    var banPhim: UIKeyboardType = .decimalPad
    var goiY: String = ""

    var body: some View {
        HStack {
            Text(nhan).foregroundStyle(SK.chu)
            Spacer()
            TextField(goiY, text: $chu)
                .keyboardType(banPhim)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
            if !donVi.isEmpty {
                Text(donVi).font(SK.font(.footnote)).foregroundStyle(SK.chuPhu).frame(minWidth: 34, alignment: .leading)
            }
        }
    }
}

extension Binding where Value == String? {
    /// Ô chữ cho trường tuỳ chọn: rỗng ↔ nil.
    var skChu: Binding<String> {
        Binding<String>(get: { wrappedValue ?? "" }, set: { wrappedValue = $0.isEmpty ? nil : $0 })
    }
}
