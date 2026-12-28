import SwiftUI

/// Hộp hỏi "Hôm nay có ai nghỉ nguyên ngày không?" (chủ quán 28/12/2026) — sau 21h, mở app là hỏi, hỏi tới khi trả lời;
/// tối đó không mở app thì lần mở sau hỏi bù. Ngày nào cần hỏi, câu chữ, danh sách người đều do máy chủ gửi
/// (NgayNghiService); câu trả lời lưu trên máy chủ để Tính lương cộng thưởng đủ tháng. Chỉ tài khoản admin.
/// Vẽ bằng overlay chứ không dùng .sheet/.alert: MainTabView đã có nhiều sheet, trùng lúc là SwiftUI bỏ mất một cái.
struct HoiNgayNghiModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var cauHoi: CauHoiNgayNghiDto?
    @State private var daChon: Set<String> = []
    @State private var dangGui = false
    @State private var loi: String?

    func body(content: Content) -> some View {
        content
            .overlay {
                if let cauHoi { hop(cauHoi) }
            }
            // Lặp 5 phút khi app đang mở: để app mở sẵn từ trước 21h vẫn được hỏi.
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                while !Task.isCancelled {
                    await tai()
                    try? await Task.sleep(nanoseconds: 300_000_000_000)
                }
            }
    }

    private func hop(_ cauHoi: CauHoiNgayNghiDto) -> some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(cauHoi.cauHoi)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 4)
                ForEach(cauHoi.nhanViens, id: \.id) { nv in
                    let chon = daChon.contains(nv.id)
                    Button {
                        if chon { daChon.remove(nv.id) } else { daChon.insert(nv.id) }
                    } label: {
                        HStack {
                            ShipperAvatarView(name: nv.ten, size: 34)
                            Text(nv.ten).font(.body.weight(.medium)).foregroundColor(.primary)
                            Spacer()
                            Image(systemName: chon ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundColor(chon ? .brandPrimary : .textMuted)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 48)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chon ? .isSelected : [])
                }
                if let loi {
                    Text(loi).font(.caption).foregroundColor(.dangerColor).multilineTextAlignment(.center)
                }
                Button { Task { await gui(cauHoi) } } label: {
                    Group {
                        if dangGui { ProgressView().tint(.white) } else { Text(chuNut(cauHoi)).font(.body.weight(.semibold)) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(.brandPrimary)
                // Chỉ có khi lưu lỗi (mất mạng) để app không bị khoá; vài phút sau hỏi lại.
                if loi != nil {
                    Button("Để sau") { self.cauHoi = nil }.foregroundColor(.textMuted)
                }
            }
            .disabled(dangGui)
            .padding(20)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .frame(maxWidth: 360)
            .padding(.horizontal, 28)
        }
    }

    private func chuNut(_ cauHoi: CauHoiNgayNghiDto) -> String {
        let ten = cauHoi.nhanViens.filter { daChon.contains($0.id) }.map(\.ten)
        return ten.isEmpty ? "Không có ai" : "Lưu: \(ten.joined(separator: ", ")) nghỉ"
    }

    private func tai() async {
        guard cauHoi == nil, Prefs.lastTaiKhoan.lowercased() == "admin" else { return }
        let moi = await APIClient.shared.getCauHoiNgayNghi()
        guard cauHoi == nil else { return }
        daChon = []
        loi = nil
        cauHoi = moi
    }

    private func gui(_ hoi: CauHoiNgayNghiDto) async {
        dangGui = true
        let r = await APIClient.shared.traLoiNgayNghi(ngay: hoi.ngay, nguoiNghiIds: Array(daChon))
        dangGui = false
        guard r.success else {
            loi = r.message ?? "Chưa lưu được, thử lại."
            return
        }
        cauHoi = nil
        await tai()   // còn ngày cũ chưa trả lời thì hỏi tiếp luôn
    }
}
