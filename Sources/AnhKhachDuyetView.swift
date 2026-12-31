import SwiftUI

/// Duyệt ảnh khách tự đặt trong app (31/12/2026, chủ quán: "không muốn có ảnh đồi truỵ") — mở từ việc "Duyệt ảnh khách" trong Trợ lý
/// ảo > Cần xử lý. Ảnh hiện nguyên tấm (3:4) để nhìn rõ; duyệt rồi người khác mới thấy ở Bảng xếp hạng của app khách.
struct AnhKhachDuyetList: View {
    var onXong: () -> Void
    @State private var ds: [AnhKhachChoDuyetDto]?
    @State private var dangLuu: Set<String> = []
    @State private var loi: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let ds {
                if ds.isEmpty { Text("Đã duyệt hết.").font(.caption).foregroundColor(.textMuted) }
                ForEach(ds) { anh in
                    dong(anh)
                    Divider()
                }
            } else if loi == nil {
                ProgressView().padding(.vertical, 6)
            }
            if let loi { Text(loi).font(.caption).foregroundColor(.dangerColor).padding(.vertical, 6) }
        }
        .task { await tai() }
    }

    private func tai() async {
        let moi = await APIClient.shared.getAnhKhachChoDuyetOrNil()
        if let moi { ds = moi }
        loi = moi == nil ? "Chưa tải được, đóng lại rồi mở ra thử lại." : nil
    }

    private func dong(_ anh: AnhKhachChoDuyetDto) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AsyncImage(url: URL(string: anh.anhUrl)) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFit()
                } else if phase.error != nil {
                    Text("Không tải được ảnh").font(.caption2).foregroundColor(.textMuted).multilineTextAlignment(.center)
                } else {
                    ProgressView()
                }
            }
            .frame(width: 120, height: 160)
            .background(Color.gray.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 8) {
                Text(anh.ten).font(.subheadline.weight(.medium))
                Text(anh.soDienThoai).font(.caption).foregroundColor(.textMuted)
                Button("Duyệt") { Task { await quyet(anh, duyet: true) } }
                    .buttonStyle(.borderedProminent)
                Button("Không duyệt") { Task { await quyet(anh, duyet: false) } }
                    .buttonStyle(.bordered)
                    .tint(.dangerColor)
            }
            .controlSize(.small)
            .lineLimit(1)
            .disabled(dangLuu.contains(anh.id))
        }
        .padding(.vertical, 8)
    }

    private func quyet(_ anh: AnhKhachChoDuyetDto, duyet: Bool) async {
        dangLuu.insert(anh.id)
        let kq = await APIClient.shared.duyetAnhKhach(anh, duyet: duyet)
        dangLuu.remove(anh.id)
        loi = kq.success ? nil : kq.message ?? "Chưa lưu được, thử lại."
        guard kq.success else { return }
        ds?.removeAll { $0.id == anh.id }
        onXong()
    }
}
