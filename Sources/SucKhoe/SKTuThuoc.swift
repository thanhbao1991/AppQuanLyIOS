import SwiftUI

/// Tủ thuốc của người đang xem: thuốc đang dùng + cảnh báo trùng hoạt chất / tương tác / dị ứng (máy chủ tính).
struct SKMucTuThuoc: View {
    @EnvironmentObject private var store: SKStore
    @State private var sua: SKThuoc?
    @State private var hienDaNgung = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                if let id = store.chonId { sua = SKThuocForm.moi(thanhVienId: id) }
            } label: {
                Label("Thêm thuốc", systemImage: "plus")
            }
            .buttonStyle(SKNutChinh())
            if let tu = store.tuThuoc {
                danhSach(tu)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
            }
        }
        .sheet(item: $sua) { t in
            SKThuocForm(thuoc: t)
                .environmentObject(store)
        }
    }

    @ViewBuilder
    private func danhSach(_ tu: SKTuThuoc) -> some View {
        let dang = tu.thuocs.filter { $0.dangDung ?? true }
        let ngung = tu.thuocs.filter { !($0.dangDung ?? true) }
        ForEach(tu.canhBao, id: \.self) { c in
            SKDongCanhBao(mucDo: c.mucDo, tieuDe: c.tieuDe, noiDung: c.noiDung)
        }
        if dang.isEmpty {
            SKTrong(icon: "pills", tieuDe: "Chưa có thuốc đang dùng",
                    moTa: "Thêm thuốc để app nhắc giờ uống và cảnh báo trùng hoạt chất (vd 2 loại cùng chứa paracetamol).")
        }
        ForEach(dang) { t in
            SKTheThuoc(t: t)
                .onTapGesture { sua = t }
        }
        if !ngung.isEmpty {
            DisclosureGroup(isExpanded: $hienDaNgung) {
                VStack(spacing: 10) {
                    ForEach(ngung) { t in
                        SKTheThuoc(t: t)
                            .opacity(0.7)
                            .onTapGesture { sua = t }
                    }
                }
                .padding(.top, 8)
            } label: {
                Text("Đã ngừng (\(ngung.count))").font(SK.font(.subheadline, .semibold)).foregroundStyle(SK.chuPhu)
            }
            .tint(SK.chuPhu)
        }
    }
}

private struct SKTheThuoc: View {
    let t: SKThuoc

    private var thoiGian: String {
        var s = "Từ \(SKNgay.chuNgay(t.ngayBatDau))"
        if let kt = t.ngayKetThuc { s += " đến \(SKNgay.chuNgay(kt))" } else { s += " · dùng dài ngày" }
        return s
    }

    var body: some View {
        SKThe(dem: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.tenThuoc + (t.hamLuong.map { " · \($0)" } ?? ""))
                            .font(SK.font(.headline, .bold))
                            .foregroundStyle(SK.chu)
                        if let hc = t.hoatChat?.skNil {
                            Text(hc).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
                        }
                    }
                    Spacer()
                    if t.nhacUong {
                        Image(systemName: "bell.fill").font(.system(size: 13)).foregroundStyle(SK.chinh)
                    }
                }
                if let ld = t.lieuDung?.skNil {
                    Text(ld).font(SK.font(.subheadline)).foregroundStyle(SK.dam)
                }
                if !t.gioUong.isEmpty || !(t.nhomThuoc ?? []).isEmpty {
                    SKDongChay {
                        ForEach(t.gioUong, id: \.self) { SKVien(chu: $0, icon: "clock") }
                        ForEach(t.nhomThuoc ?? [], id: \.self) { SKVien(chu: $0, mau: SK.chuPhu) }
                    }
                }
                Text(thoiGian).font(SK.font(.caption)).foregroundStyle(SK.chuPhu)
            }
        }
    }
}

/// Form thêm/sửa thuốc: tên → máy chủ gợi ý hoạt chất; giờ uống (chọn nhanh hoặc tự đặt); thời gian dùng; nhắc uống.
struct SKThuocForm: View {
    @EnvironmentObject private var store: SKStore
    @Environment(\.dismiss) private var dismiss
    @State private var t: SKThuoc
    @State private var batDau: Date
    @State private var coKetThuc: Bool
    @State private var ketThuc: Date
    @State private var gioTuChon = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var goiY: [SKHoatChatGoiY] = []
    @State private var dangLuu = false
    @State private var loi: String?
    @State private var hoiXoa = false

    private static let gioNhanh = ["07:00", "12:00", "18:00", "21:00"]

    static func moi(thanhVienId: String) -> SKThuoc {
        SKThuoc(id: nil, thanhVienId: thanhVienId, lanKhamId: nil, tenThuoc: "", hoatChat: nil, hamLuong: nil, lieuDung: nil,
                gioUong: [], ngayBatDau: SKNgay.vietNgay(Date()), ngayKetThuc: nil, nhacUong: true, ghiChu: nil,
                dangDung: nil, nhomThuoc: nil)
    }

    init(thuoc: SKThuoc) {
        _t = State(initialValue: thuoc)
        let bd = SKNgay.doc(thuoc.ngayBatDau) ?? Date()
        _batDau = State(initialValue: bd)
        let kt = SKNgay.doc(thuoc.ngayKetThuc)
        _coKetThuc = State(initialValue: kt != nil)
        _ketThuc = State(initialValue: kt ?? (SKNgay.lich.date(byAdding: .day, value: 4, to: bd) ?? bd))
    }

    var body: some View {
        NavigationStack {
            Form {
                mucThuoc
                mucGio
                mucThoiGian
                Section("Ghi chú") {
                    TextField("Ghi chú (uống sau ăn, kiêng…)", text: $t.ghiChu.skChu, axis: .vertical)
                }
                if t.id != nil {
                    Section {
                        Button("Xoá thuốc này", role: .destructive) { hoiXoa = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SK.nen)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(t.id == nil ? "Thêm thuốc" : "Sửa thuốc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { thanhCongCu }
            .alert("Chưa lưu được", isPresented: Binding(get: { loi != nil }, set: { if !$0 { loi = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loi ?? "")
            }
            .confirmationDialog("Xoá thuốc này?", isPresented: $hoiXoa, titleVisibility: .visible) {
                Button("Xoá", role: .destructive) { Task { await xoa() } }
                Button("Huỷ", role: .cancel) {}
            } message: {
                Text("Muốn giữ lịch sử thì đặt ngày kết thúc thay vì xoá.")
            }
            .task(id: t.tenThuoc) {
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled else { return }
                let ten = t.tenThuoc.trimmingCharacters(in: .whitespaces)
                if ten.count >= 3 {
                    goiY = await store.api.goiYHoatChat(ten)
                } else {
                    goiY = []
                }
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

    private var mucThuoc: some View {
        Section {
            TextField("Tên thuốc (vd Panadol Extra)", text: $t.tenThuoc)
            TextField("Hoạt chất (để trống: app tự nhận)", text: $t.hoatChat.skChu)
            ForEach(goiY, id: \.self) { g in
                Button {
                    t.hoatChat = g.hoatChat
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Hoạt chất: \(g.hoatChat)", systemImage: "sparkles").font(SK.font(.footnote, .semibold))
                        if !g.nhomThuoc.isEmpty {
                            Text(g.nhomThuoc.joined(separator: " · ")).font(SK.font(.caption2)).foregroundStyle(SK.chuPhu)
                        }
                    }
                }
            }
            TextField("Hàm lượng (vd 500 mg)", text: $t.hamLuong.skChu)
            TextField("Liều dùng (vd 1 viên/lần, sau ăn)", text: $t.lieuDung.skChu)
        } header: {
            Text("Thuốc")
        } footer: {
            Text("App dùng hoạt chất để cảnh báo trùng thuốc, tương tác và dị ứng đã ghi trong hồ sơ.")
        }
    }

    private var mucGio: some View {
        Section {
            HStack(spacing: 8) {
                ForEach(Self.gioNhanh, id: \.self) { g in
                    nutGio(g)
                }
            }
            .buttonStyle(.plain)
            ForEach(t.gioUong.filter { !Self.gioNhanh.contains($0) }, id: \.self) { g in
                HStack {
                    Label(g, systemImage: "clock")
                    Spacer()
                    Button(role: .destructive) {
                        t.gioUong.removeAll { $0 == g }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(SK.do_)
                }
            }
            HStack {
                DatePicker("Giờ khác", selection: $gioTuChon, displayedComponents: .hourAndMinute)
                Button("Thêm") { themGio(gioTuChon) }
                    .buttonStyle(.borderless)
            }
            Toggle("Nhắc giờ uống", isOn: $t.nhacUong)
        } header: {
            Text("Giờ uống")
        } footer: {
            Text("Thông báo hiện trên máy này đúng giờ đã chọn.")
        }
    }

    private func nutGio(_ g: String) -> some View {
        let chon = t.gioUong.contains(g)
        return Button {
            if chon { t.gioUong.removeAll { $0 == g } } else { t.gioUong.append(g) }
            t.gioUong.sort()
        } label: {
            Text(g)
                .font(SK.font(.subheadline, .semibold))
                .foregroundStyle(chon ? Color.white : SK.dam)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(chon ? SK.chinh : SK.nhat))
        }
    }

    private var mucThoiGian: some View {
        Section("Thời gian dùng") {
            DatePicker("Bắt đầu", selection: $batDau, displayedComponents: .date)
            Toggle("Có ngày kết thúc", isOn: $coKetThuc)
            if coKetThuc {
                DatePicker("Kết thúc", selection: $ketThuc, in: batDau..., displayedComponents: .date)
            }
        }
    }

    private func themGio(_ d: Date) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        let g = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        if !t.gioUong.contains(g) {
            t.gioUong.append(g)
            t.gioUong.sort()
        }
    }

    private func luu() async {
        var gui = t
        gui.tenThuoc = t.tenThuoc.trimmingCharacters(in: .whitespacesAndNewlines)
        gui.ngayBatDau = SKNgay.vietNgay(batDau)
        gui.ngayKetThuc = coKetThuc ? SKNgay.vietNgay(max(ketThuc, batDau)) : nil
        if gui.gioUong.isEmpty { gui.nhacUong = false }
        gui.dangDung = nil
        gui.nhomThuoc = nil
        dangLuu = true
        switch await store.api.luuThuoc(gui) {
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
        guard let id = t.id else { return }
        switch await store.api.xoaThuoc(id) {
        case .success:
            await store.sauKhiSua()
            dismiss()
        case .failure(let e):
            loi = e.thongBao
        }
    }
}
