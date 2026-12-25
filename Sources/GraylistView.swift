import SwiftUI

/// Graylist (Menu > Graylist, chỉ tài khoản admin, 25/12/2026) — khách săn ưu đãi: mở hộp quà chỉ ra mức cố định, không bốc
/// theo tỉ lệ. Xem ai đang trong danh sách, vuốt trái để bỏ ra, nút + để thêm. Backend: GraylistService, api/graylist.
struct GraylistView: View {
    @State private var khachs: [GraylistKhachDto] = []
    @State private var xuHopQua: Int?
    @State private var hasLoaded = false
    @State private var loadFailed = false
    @State private var showAdd = false
    @State private var boRa: GraylistKhachDto?

    var body: some View {
        noiDung
            .navigationTitle("Graylist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .task { await load() }
            .confirmDelete(
                $boRa, title: "Bỏ khỏi Graylist", confirmLabel: "Bỏ ra",
                name: { $0.ten },
                note: "Khách sẽ mở hộp quà như bình thường.",
                perform: { await APIClient.shared.boGraylist(khachHangId: $0.khachHangId) },
                onDone: load)
            .sheet(isPresented: $showAdd) {
                GraylistThemSheet(daCo: Set(khachs.map(\.khachHangId))) { Task { await load() } }
            }
    }

    @ViewBuilder
    private var noiDung: some View {
        if hasLoaded {
            danhSach
        } else {
            fullScreenLoading()
        }
    }

    private var danhSach: some View {
        List {
            if loadFailed {
                ThongKeLoadErrorBanner(text: "Chưa tải được Graylist") { Task { await load() } }
            }
            Section {
                if khachs.isEmpty && !loadFailed {
                    Text("Chưa có khách nào").foregroundColor(.textMuted)
                }
                ForEach(khachs) { khach in
                    GraylistDongKhach(ten: khach.ten, soDienThoai: khach.soDienThoai, phu: "Từ \(khach.ngayVaoNgan)")
                        .swipeActions(edge: .trailing) {
                            Button { boRa = khach } label: {
                                Label("Bỏ ra", systemImage: "person.badge.minus")
                            }
                            .tint(.dangerColor)
                        }
                }
            } footer: {
                if let xuHopQua {
                    Text("Khách trong danh sách mở hộp quà chỉ ra \(xuHopQua) Xu. Vuốt trái để bỏ ra.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.appNen)
        .softScrollEdgeTop()
        .refreshable { await load() }
    }

    private func load() async {
        let moi = await APIClient.shared.getGraylistOrNil()
        if let moi {
            khachs = moi.khachs
            xuHopQua = moi.xuHopQua
        }
        loadFailed = moi == nil
        hasLoaded = true
    }
}

/// Dòng khách dùng chung cho danh sách và ô tìm — luôn hiện SĐT vì nhiều khách trùng tên.
private struct GraylistDongKhach: View {
    let ten: String
    let soDienThoai: String
    let phu: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(ten)
                .font(.subheadline).fontWeight(.semibold)
                .foregroundColor(.primary)
            HStack {
                Text(soDienThoai)
                Spacer()
                if let phu { Text(phu) }
            }
            .font(.caption)
            .foregroundColor(.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Tìm khách rồi chạm để đưa vào Graylist. Chọn nhầm thì vuốt bỏ ra; khách chưa có tài khoản app bị máy chủ từ chối.
private struct GraylistThemSheet: View {
    let daCo: Set<String>
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var tuKhoa = ""
    @State private var ketQua: [KhachHangDto] = []
    @State private var timTask: Task<Void, Never>?
    @State private var dangLuu = false
    @State private var loi: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SearchBar(text: $tuKhoa, placeholder: "Tìm khách theo tên/SĐT...")
                List(ketQua) { khach in
                    dong(khach)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
            .background(Color.appNen)
            .navigationTitle("Thêm vào Graylist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.brandGradient, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
                }
            }
            .onChange(of: tuKhoa) { q in tim(q) }
            .actionErrorAlert($loi)
        }
    }

    private func dong(_ khach: KhachHangDto) -> some View {
        let coRoi = daCo.contains(khach.id)
        return Button {
            Task { await them(khach) }
        } label: {
            GraylistDongKhach(
                ten: khach.tenHienThiUuTien,
                soDienThoai: khach.phones.map(\.soDienThoai).joined(separator: ", "),
                phu: coRoi ? "Đã có" : nil)
        }
        .buttonStyle(.plain)
        .disabled(coRoi || dangLuu)
    }

    private func tim(_ q: String) {
        timTask?.cancel()
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else {
            ketQua = []
            return
        }
        timTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            let kq = await APIClient.shared.searchKhachHang(q)
            guard !Task.isCancelled else { return }
            ketQua = kq
        }
    }

    private func them(_ khach: KhachHangDto) async {
        dangLuu = true
        let kq = await APIClient.shared.themGraylist(khachHangId: khach.id)
        dangLuu = false
        if kq.success {
            onDone()
            dismiss()
        } else {
            loi = kq.message ?? "Không thêm được."
        }
    }
}
