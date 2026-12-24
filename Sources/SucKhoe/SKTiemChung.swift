import SwiftUI

/// Sổ tiêm chủng của người đang xem — mũi sắp hẹn lên đầu.
struct SKMucTiemChung: View {
    @EnvironmentObject private var store: SKStore
    @State private var sua: SKMuiTiem?

    private var sapHen: [SKMuiTiem] {
        store.tiemChung
            .filter { m in (SKNgay.conMayNgay(m.ngayHenMuiSau) ?? -1) >= 0 && !daTiemMuiSau(m) }
            .sorted { ($0.ngayHenMuiSau ?? "") < ($1.ngayHenMuiSau ?? "") }
    }

    private var daTiem: [SKMuiTiem] { store.tiemChung.sorted { $0.ngayTiem > $1.ngayTiem } }

    /// Đã có mũi cùng vắc xin tiêm sau mũi này → hẹn của mũi này đã xong.
    private func daTiemMuiSau(_ m: SKMuiTiem) -> Bool {
        store.tiemChung.contains { $0.id != m.id && $0.tenVacXin == m.tenVacXin && $0.ngayTiem > m.ngayTiem }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                if let id = store.chonId { sua = SKMuiTiemForm.moi(thanhVienId: id) }
            } label: {
                Label("Thêm mũi tiêm", systemImage: "syringe")
            }
            .buttonStyle(SKNutChinh())
            if !sapHen.isEmpty {
                SKTieuDeMuc(chu: "Sắp hẹn", icon: "calendar.badge.clock", mau: SK.sanHo)
                ForEach(sapHen) { m in
                    SKTheHenTiem(m: m)
                        .onTapGesture { sua = m }
                }
            }
            if daTiem.isEmpty {
                SKTrong(icon: "syringe", tieuDe: "Chưa có mũi tiêm nào", moTa: "Ghi lại mũi đã tiêm để nhớ lịch mũi tiếp theo.")
            } else {
                SKTieuDeMuc(chu: "Đã tiêm (\(daTiem.count))", icon: "checkmark.shield")
                ForEach(daTiem) { m in
                    SKTheMuiTiem(m: m)
                        .onTapGesture { sua = m }
                }
            }
        }
        .sheet(item: $sua) { m in
            SKMuiTiemForm(m: m)
                .environmentObject(store)
        }
    }
}

private struct SKTheHenTiem: View {
    let m: SKMuiTiem

    var body: some View {
        SKThe(dem: 14) {
            HStack(spacing: 12) {
                Image(systemName: "syringe.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(SK.sanHo)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(SK.sanHo.opacity(0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.tenVacXin + " · mũi \((m.muiThu ?? 1) + 1)").font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chu)
                    Text("Hẹn \(SKNgay.chuGan(m.ngayHenMuiSau).lowercased())" + (m.nhacHen ? " · có nhắc" : ""))
                        .font(SK.font(.footnote))
                        .foregroundStyle(SK.sanHo)
                }
                Spacer()
            }
        }
    }
}

private struct SKTheMuiTiem: View {
    let m: SKMuiTiem

    private var phu: [String] {
        var ds: [String] = []
        if let v = m.noiTiem?.skNil { ds.append(v) }
        if let v = m.hangSanXuat?.skNil { ds.append(v) }
        if let v = m.soLo?.skNil { ds.append("Lô \(v)") }
        return ds
    }

    var body: some View {
        SKThe(dem: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(m.tenVacXin).font(SK.font(.headline, .bold)).foregroundStyle(SK.chu)
                    if let mt = m.muiThu { SKVien(chu: "Mũi \(mt)") }
                    Spacer()
                    Text(SKNgay.chuNgay(m.ngayTiem)).font(SK.font(.footnote, .semibold)).foregroundStyle(SK.chuPhu)
                }
                if let pb = m.phongBenh?.skNil {
                    Text("Phòng: \(pb)").font(SK.font(.footnote)).foregroundStyle(SK.dam)
                }
                if !phu.isEmpty {
                    Text(phu.joined(separator: " · ")).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
                }
            }
        }
    }
}

/// Form thêm/sửa mũi tiêm, có menu vắc xin hay gặp để khỏi gõ.
struct SKMuiTiemForm: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    @State private var m: SKMuiTiem
    @State private var ngayTiem: Date
    @State private var coHen: Bool
    @State private var ngayHen: Date
    @State private var muiThu: Int
    @State private var dangLuu = false
    @State private var loi: String?
    @State private var hoiXoa = false

    private struct GoiY: Hashable {
        let ten: String
        let phong: String

        init(_ ten: String, _ phong: String) {
            self.ten = ten
            self.phong = phong
        }
    }

    private static let hayGap: [GoiY] = [
        GoiY("Vắc xin cúm", "Cúm mùa"),
        GoiY("Vắc xin sốt xuất huyết", "Sốt xuất huyết Dengue"),
        GoiY("Vắc xin viêm gan B", "Viêm gan B"),
        GoiY("Vắc xin HPV", "HPV, ung thư cổ tử cung"),
        GoiY("Vắc xin phế cầu", "Viêm phổi, viêm màng não do phế cầu"),
        GoiY("Vắc xin uốn ván", "Uốn ván"),
        GoiY("Vắc xin sởi - quai bị - rubella", "Sởi, quai bị, rubella"),
        GoiY("Vắc xin thuỷ đậu", "Thuỷ đậu"),
        GoiY("Vắc xin viêm não Nhật Bản", "Viêm não Nhật Bản"),
        GoiY("Vắc xin dại", "Bệnh dại"),
        GoiY("Vắc xin 6 trong 1", "Bạch hầu, ho gà, uốn ván, bại liệt, Hib, viêm gan B"),
        GoiY("Vắc xin Rota", "Tiêu chảy do Rota virus"),
        GoiY("Vắc xin não mô cầu", "Viêm màng não do não mô cầu"),
        GoiY("Vắc xin COVID-19", "COVID-19"),
    ]

    static func moi(thanhVienId: String) -> SKMuiTiem {
        SKMuiTiem(id: nil, thanhVienId: thanhVienId, tenVacXin: "", phongBenh: nil, muiThu: 1, ngayTiem: SKNgay.vietNgay(Date()),
                  soLo: nil, hangSanXuat: nil, noiTiem: nil, ngayHenMuiSau: nil, nhacHen: true, ghiChu: nil)
    }

    init(m: SKMuiTiem) {
        _m = State(initialValue: m)
        let nt = SKNgay.doc(m.ngayTiem) ?? Date()
        _ngayTiem = State(initialValue: nt)
        let hen = SKNgay.doc(m.ngayHenMuiSau)
        _coHen = State(initialValue: hen != nil)
        _ngayHen = State(initialValue: hen ?? (SKNgay.lich.date(byAdding: .month, value: 1, to: nt) ?? nt))
        _muiThu = State(initialValue: m.muiThu ?? 1)
    }

    var body: some View {
        NavigationStack {
            Form {
                mucVacXin
                mucLich
                Section("Chi tiết (không bắt buộc)") {
                    TextField("Nơi tiêm (VNVC, trạm y tế…)", text: $m.noiTiem.skChu)
                    TextField("Hãng sản xuất", text: $m.hangSanXuat.skChu)
                    TextField("Số lô", text: $m.soLo.skChu)
                    TextField("Ghi chú (phản ứng sau tiêm…)", text: $m.ghiChu.skChu, axis: .vertical)
                }
                if m.id != nil {
                    Section {
                        Button("Xoá mũi tiêm này", role: .destructive) { hoiXoa = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SK.nen)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(m.id == nil ? "Thêm mũi tiêm" : "Sửa mũi tiêm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { thanhCongCu }
            .alert("Chưa lưu được", isPresented: Binding(get: { loi != nil }, set: { if !$0 { loi = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loi ?? "")
            }
            .confirmationDialog("Xoá mũi tiêm này?", isPresented: $hoiXoa, titleVisibility: .visible) {
                Button("Xoá", role: .destructive) { Task { await xoa() } }
                Button("Huỷ", role: .cancel) {}
            }
        }
        .tint(SK.chinh)
        .interactiveDismissDisabled(dangLuu)
    }

    @ToolbarContentBuilder
    private var thanhCongCu: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Huỷ") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            if dangLuu {
                ProgressView()
            } else {
                Button("Lưu") { Task { await luu() } }.font(SK.font(.body, .bold))
            }
        }
    }

    private var mucVacXin: some View {
        Section("Vắc xin") {
            HStack {
                TextField("Tên vắc xin", text: $m.tenVacXin)
                Menu {
                    ForEach(Self.hayGap, id: \.self) { v in
                        Button(v.ten) {
                            m.tenVacXin = v.ten
                            m.phongBenh = v.phong
                        }
                    }
                } label: {
                    Image(systemName: "list.bullet.circle.fill").font(.system(size: 22))
                }
            }
            TextField("Phòng bệnh", text: $m.phongBenh.skChu)
            Stepper("Mũi thứ \(muiThu)", value: $muiThu, in: 1...20)
        }
    }

    private var mucLich: some View {
        Section {
            DatePicker("Ngày tiêm", selection: $ngayTiem, displayedComponents: .date)
            Toggle("Có hẹn mũi sau", isOn: $coHen)
            if coHen {
                DatePicker("Hẹn mũi sau", selection: $ngayHen, in: ngayTiem.addingTimeInterval(86_400)..., displayedComponents: .date)
                Toggle("Nhắc trước 1 ngày và sáng hôm hẹn", isOn: $m.nhacHen)
            }
        } header: {
            Text("Lịch tiêm")
        }
    }

    private func luu() async {
        var gui = m
        gui.tenVacXin = m.tenVacXin.trimmingCharacters(in: .whitespacesAndNewlines)
        gui.muiThu = muiThu
        gui.ngayTiem = SKNgay.vietNgay(ngayTiem)
        let henSomNhat = SKNgay.lich.date(byAdding: .day, value: 1, to: ngayTiem) ?? ngayTiem
        gui.ngayHenMuiSau = coHen ? SKNgay.vietNgay(max(ngayHen, henSomNhat)) : nil
        if !coHen { gui.nhacHen = false }
        dangLuu = true
        switch await store.api.luuMuiTiem(gui) {
        case .success:
            await store.sauKhiSua()
            dangLuu = false
            dismiss()
        case .failure(let e):
            dangLuu = false
            loi = e.thongBao
        }
    }

    private func xoa() async {
        guard let id = m.id else { return }
        switch await store.api.xoaMuiTiem(id) {
        case .success:
            await store.sauKhiSua()
            dismiss()
        case .failure(let e):
            loi = e.thongBao
        }
    }
}
