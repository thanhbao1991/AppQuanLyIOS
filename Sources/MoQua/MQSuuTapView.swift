import SwiftUI

/// Tab Sưu tập: các con bé đã mở được; chạm để nghe lại tên. Con chưa gặp hiện hộp quà mờ.
struct MQSuuTapView: View {
    let ngu: MQNgu
    let that: Bool
    @EnvironmentObject private var am: MQAm
    @EnvironmentObject private var kho: MQKho
    @State private var dangDoc: String?

    var body: some View {
        VStack(spacing: 6) {
            MQChuTo(chu: "\(MQDongVat.tatCa.filter { kho.daMo.contains($0.id) }.count) / \(MQDongVat.tatCa.count)", co: 28)
                .padding(.top, 6)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(MQDongVat.tatCa) { con in o(con) }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
    }

    @ViewBuilder
    private func o(_ con: MQDongVat) -> some View {
        if kho.daMo.contains(con.id) {
            Button {
                am.doc(con, ngu)
                withAnimation(.interpolatingSpring(stiffness: 260, damping: 8)) { dangDoc = con.id }
                Task {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    withAnimation(.easeOut(duration: 0.2)) { if dangDoc == con.id { dangDoc = nil } }
                }
            } label: {
                VStack(spacing: 4) {
                    MQHinh(con: con, that: that, co: 84)
                        .scaleEffect(dangDoc == con.id ? 1.15 : 1)
                    Text(con.ten(ngu))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(MQ.do_)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.75)))
            }
            .buttonStyle(.plain)
        } else {
            VStack(spacing: 4) {
                Image("MQQuaDong").resizable().scaledToFit().frame(width: 84, height: 84).opacity(0.3)
                Text("?")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.gray)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.35)))
            .accessibilityHidden(true)
        }
    }
}
