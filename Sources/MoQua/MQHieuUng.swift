import SwiftUI

/// Màu riêng của game.
enum MQ {
    static let do_ = Color(red: 0.80, green: 0.12, blue: 0.20)
    static let cam = Color(red: 1.0, green: 0.62, blue: 0.16)
    static let nen = LinearGradient(colors: [Color(red: 0.52, green: 0.82, blue: 1.0), Color(red: 1.0, green: 0.94, blue: 0.84)],
                                    startPoint: .top, endPoint: .bottom)
    static let nenIcon = LinearGradient(colors: [Color(red: 1.0, green: 0.60, blue: 0.70), Color(red: 1.0, green: 0.80, blue: 0.35)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Chùm tia sáng xoay chậm phía sau con vật.
struct MQTiaSang: View {
    @State private var quay = false

    var body: some View {
        Tia()
            .fill(Color.white.opacity(0.26))
            .rotationEffect(.degrees(quay ? 360 : 0))
            .animation(.linear(duration: 40).repeatForever(autoreverses: false), value: quay)
            .onAppear { quay = true }
            .allowsHitTesting(false)
    }

    private struct Tia: Shape {
        func path(in r: CGRect) -> Path {
            var p = Path()
            let c = CGPoint(x: r.midX, y: r.midY)
            let dai = max(r.width, r.height)
            for i in 0..<12 {
                let a = Double(i) * .pi / 6
                p.move(to: c)
                p.addLine(to: CGPoint(x: c.x + dai * CGFloat(cos(a)), y: c.y + dai * CGFloat(sin(a))))
                p.addLine(to: CGPoint(x: c.x + dai * CGFloat(cos(a + .pi / 12)), y: c.y + dai * CGFloat(sin(a + .pi / 12))))
                p.closeSubpath()
            }
            return p
        }
    }
}

/// Pháo giấy bắn từ miệng hộp (thay xu của app khách — chủ quán 27/12: "bỏ xu đi"). Đổi `luot` là bắn lượt mới.
struct MQPhaoGiay: View {
    let luot: Int
    /// Điểm bắn, tỉ lệ theo khung (0…1).
    var goc = CGPoint(x: 0.5, y: 0.6)

    @State private var tu: Date?
    private static let mau: [Color] = [
        Color(red: 1, green: 0.35, blue: 0.38), Color(red: 1, green: 0.75, blue: 0.16), Color(red: 0.27, green: 0.75, blue: 0.43),
        Color(red: 0.31, green: 0.55, blue: 1), Color(red: 0.75, green: 0.43, blue: 0.95),
    ]
    private static let dai = 2.6

    private struct Manh {
        let ngang, len, xoay, co: Double
        let mau: Color
    }

    @State private var manh: [Manh] = []

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: tu == nil)) { tl in
            Canvas { ctx, size in
                guard let tu else { return }
                let t = tl.date.timeIntervalSince(tu)
                guard t >= 0, t < Self.dai else { return }
                for m in manh {
                    // Bắn lên rồi rơi (có cản gió theo chiều ngang).
                    let x = goc.x * size.width + m.ngang * size.width * (1 - exp(-2.2 * t))
                    let y = goc.y * size.height - m.len * size.height * t + 0.55 * size.height * t * t
                    var c = ctx
                    c.opacity = min(1, (Self.dai - t) / 0.7)
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .degrees(m.xoay * t))
                    let day = m.co * abs(cos(t * 5 + m.xoay))
                    c.fill(Path(roundedRect: CGRect(x: -m.co, y: -day / 2, width: m.co * 2, height: max(1.5, day)), cornerRadius: 1.5),
                           with: .color(m.mau))
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: luot) { _ in ban() }
    }

    private func ban() {
        manh = (0..<46).map { i in
            Manh(ngang: .random(in: -0.62...0.62), len: .random(in: 0.45...1.15), xoay: .random(in: -320...320),
                 co: .random(in: 4...7.5), mau: Self.mau[i % Self.mau.count])
        }
        let luc = Date()
        tu = luc
        Task {
            try? await Task.sleep(nanoseconds: UInt64(Self.dai * 1_000_000_000))
            if tu == luc { tu = nil }
        }
    }
}

/// Hình con vật — hình vẽ hay ảnh thật đều đã tách nền, cùng khung vuông.
struct MQHinh: View {
    let con: MQDongVat
    let that: Bool
    let co: CGFloat

    var body: some View {
        Image(con.anh(that: that))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: co, height: co)
    }
}

/// Chữ to viền trắng, đọc rõ trên mọi nền.
struct MQChuTo: View {
    let chu: String
    var co: CGFloat = 46

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                nen.foregroundStyle(Color.white)
                    .offset(x: 3 * CGFloat(cos(Double(i) * .pi / 4)), y: 3 * CGFloat(sin(Double(i) * .pi / 4)))
            }
            nen.foregroundStyle(MQ.do_)
        }
        .accessibilityElement()
        .accessibilityLabel(chu)
    }

    private var nen: some View {
        Text(chu)
            .font(.system(size: co, weight: .black, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.45)
    }
}
