import SwiftUI

/// Chọn loại thông báo MÁY NÀY nhận (26/12/2026) — mỗi máy một cài đặt riêng, máy khác không đổi. Nhóm/chữ do
/// backend trả (GET api/thong-bao-may), bật/tắt là lưu luôn (PUT danh sách khoá đang tắt). Đăng nhập lại trên
/// cùng máy vẫn giữ. Chỉ tắt push — lịch sử thông báo trong app vẫn đủ.
struct ThongBaoMayView: View {
    @State private var data: ThongBaoMayDto?
    @State private var hasLoaded = false
    @State private var saving = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if !hasLoaded {
                fullScreenLoading()
            } else if data != nil {
                form
            } else {
                VStack(spacing: 12) {
                    Text("Không tải được cài đặt").font(.headline)
                    Button("Thử lại") {
                        Task {
                            hasLoaded = false
                            await load()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.brandPrimary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Thông báo trên máy này")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if saving {
                ToolbarItem(placement: .navigationBarTrailing) { ProgressView().tint(.white) }
            }
        }
        .task { await load() }
    }

    private var form: some View {
        Form {
            Section {
                Text("Chỉ áp cho máy \(UIDevice.current.name). Lịch sử thông báo trong app vẫn hiện đủ.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            ForEach(data?.nhom ?? [], id: \.ten) { nhom in
                Section {
                    ForEach(nhom.muc, id: \.khoa) { muc in
                        Toggle(muc.ten, isOn: binding(muc.khoa))
                    }
                } header: {
                    HStack {
                        Text(nhom.ten)
                        Spacer()
                        let batHet = nhom.muc.allSatisfy(\.bat)
                        Button(batHet ? "Tắt hết" : "Bật hết") { datNhom(nhom.ten, bat: !batHet) }
                            .font(.caption.weight(.semibold))
                            .textCase(nil)
                    }
                }
            }

            if let errorMessage {
                Section {
                    Text(errorMessage).foregroundColor(.red)
                }
            }
        }
        .tint(.brandPrimary)
    }

    private func binding(_ khoa: String) -> Binding<Bool> {
        Binding(
            get: { data?.nhom.flatMap(\.muc).first { $0.khoa == khoa }?.bat ?? true },
            set: { bat in
                guard var moi = data else { return }
                for i in moi.nhom.indices {
                    for j in moi.nhom[i].muc.indices where moi.nhom[i].muc[j].khoa == khoa {
                        moi.nhom[i].muc[j].bat = bat
                    }
                }
                apply(moi)
            }
        )
    }

    private func datNhom(_ ten: String, bat: Bool) {
        guard var moi = data, let i = moi.nhom.firstIndex(where: { $0.ten == ten }) else { return }
        for j in moi.nhom[i].muc.indices { moi.nhom[i].muc[j].bat = bat }
        apply(moi)
    }

    /// Đổi ngay trên màn rồi lưu; lưu lỗi thì trả lại trạng thái cũ để màn không nói dối.
    private func apply(_ moi: ThongBaoMayDto) {
        let cu = data
        data = moi
        let tat = moi.nhom.flatMap(\.muc).filter { !$0.bat }.map(\.khoa)
        Task {
            saving = true
            errorMessage = nil
            let result = await APIClient.shared.saveThongBaoMay(tat: tat)
            saving = false
            if !result.success {
                data = cu
                errorMessage = result.message ?? "Không lưu được, thử lại."
            }
        }
    }

    private func load() async {
        data = await APIClient.shared.getThongBaoMay()
        hasLoaded = true
    }
}
