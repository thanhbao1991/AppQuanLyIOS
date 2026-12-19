import SwiftUI

/// Chỉnh ngưỡng/số tiền các tính năng giữ chân khách trong app khách (AppDatHangIOS) —
/// giới thiệu bạn bè, sinh nhật, vòng quay may mắn, thẻ sưu tập ly — và phí ship (không thuộc
/// gamification nhưng dùng chung API/màn hình config app khách này cho gọn). GET/PUT
/// api/GamificationConfig.
struct GamificationConfigView: View {
    @State private var config: GamificationConfigDto?
    @State private var hasLoaded = false
    @State private var saving = false
    @State private var errorMessage: String?
    @State private var savedMessage: String?

    var body: some View {
        Group {
            if !hasLoaded {
                fullScreenLoading()
            } else if let configBinding = Binding($config) {
                GamificationConfigForm(config: configBinding, errorMessage: errorMessage, savedMessage: savedMessage)
            } else {
                // Tải lỗi (config == nil) — trước đây màn hình trắng trơn, không cách nào thử lại.
                VStack(spacing: 12) {
                    Text("Không tải được cấu hình").font(.headline)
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
        .navigationTitle("Cấu hình App khách")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(saving ? "Đang lưu..." : "Lưu") {
                    Task { await save() }
                }
                .disabled(saving || config == nil)
            }
        }
        .task { await load() }
    }

    private func load() async {
        config = await APIClient.shared.getGamificationConfig()
        hasLoaded = true
    }

    private func save() async {
        guard let cfg = config else { return }
        saving = true
        errorMessage = nil
        savedMessage = nil
        let result = await APIClient.shared.updateGamificationConfig(cfg)
        saving = false
        if result.success {
            savedMessage = result.message ?? "Đã lưu."
        } else {
            errorMessage = result.message ?? "Không lưu được."
        }
    }
}

private struct GamificationConfigForm: View {
    @Binding var config: GamificationConfigDto
    let errorMessage: String?
    let savedMessage: String?

    var body: some View {
        Form {
            Section {
                Stepper("Mở cửa: \(config.gioMoCua)h", value: $config.gioMoCua, in: 0...23)
                Stepper("Đóng cửa: \(config.gioDongCua)h", value: $config.gioDongCua, in: (config.gioMoCua + 1)...24)
            } header: {
                Label("Giờ mở bán", systemImage: "clock")
            } footer: {
                Text("App khách chỉ đặt được trong khung giờ này.")
            }

            Section {
                HStack {
                    Text("Hotline quán")
                    Spacer()
                    TextField("0901234567", text: $config.hotlineQuan)
                        .keyboardType(.phonePad)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Label("Hotline quán", systemImage: "phone")
            } footer: {
                Text("App khách hiện số này ở nút \"Liên hệ nhân viên để huỷ đơn\" (khách không tự huỷ đơn được nữa) — bấm vào sẽ tự gọi điện.")
            }

            Section {
                kmRow("Km thưởng hạng Thành Viên", value: $config.shipKmThuongThanhVien)
                kmRow("Km thưởng hạng Bạc", value: $config.shipKmThuongBac)
                kmRow("Km thưởng hạng Vàng", value: $config.shipKmThuongVang)
                kmRow("Km thưởng hạng Kim Cương", value: $config.shipKmThuongKimCuong)
                moneyRow("Phí mỗi km vượt", value: $config.shipPhiMoiKm)
            } header: {
                Label("Phí ship", systemImage: "bicycle")
            } footer: {
                Text("Miễn phí = số ly × 0,5km + km thưởng hạng tháng trước. Vượt thì tính theo km, làm tròn lên 1.000đ.")
            }

            Section {
                moneyRow("Thưởng ngày 1-6", value: $config.diemDanhThuongThuong)
                moneyRow("Thưởng ngày 7", value: $config.diemDanhThuongNgay7)
            } header: {
                Label("Điểm danh nhận Xu", systemImage: "calendar")
            } footer: {
                Text("Điểm danh liên tiếp nhận Xu; bỏ 1 ngày tính lại từ đầu.")
            }

            if config.moiBanBat != nil {
                Section {
                    Toggle("Bật chương trình", isOn: Binding(get: { config.moiBanBat ?? true }, set: { config.moiBanBat = $0 }))
                    moneyRow("Xu người mời", value: Binding(get: { config.moiBanXuNguoiMoi ?? 0 }, set: { config.moiBanXuNguoiMoi = $0 }))
                    moneyRow("Xu bạn mới", value: Binding(get: { config.moiBanXuNguoiDuocMoi ?? 0 }, set: { config.moiBanXuNguoiDuocMoi = $0 }))
                    moneyRow("Đơn đầu tiên tối thiểu", value: Binding(get: { config.moiBanDonToiThieu ?? 0 }, set: { config.moiBanDonToiThieu = $0 }))
                    Stepper((config.moiBanToiDaMoiThang ?? 0) == 0 ? "Không giới hạn số bạn / tháng" : "Tối đa \(config.moiBanToiDaMoiThang ?? 0) bạn / tháng",
                            value: Binding(get: { config.moiBanToiDaMoiThang ?? 0 }, set: { config.moiBanToiDaMoiThang = $0 }), in: 0...100)
                } header: {
                    Label("Mời bạn", systemImage: "person.2")
                } footer: {
                    Text("Khách app nhập SĐT người mời khi đăng ký. Đơn đặt qua app đầu tiên trả đủ thì người mời nhận Xu (Xu bạn mới = 0 là chỉ người mời nhận). Tối đa 0 = không giới hạn. Đơn tối thiểu 0 = đơn nào cũng tính.")
                }
            }

            Section {
                ForEach($config.vongQuayPhanThuong) { $item in
                    VongQuayRowEditor(item: $item, phanTramText: phanTram(item, in: config.vongQuayPhanThuong))
                }
                .onDelete { offsets in
                    config.vongQuayPhanThuong.remove(atOffsets: offsets)
                }

                Button {
                    config.vongQuayPhanThuong.append(VongQuayPhanThuongDto(label: "Ô thưởng mới", trongSo: 10, thuong: 0))
                } label: {
                    Label("Thêm ô thưởng", systemImage: "plus")
                }
            } header: {
                Label("Vòng quay may mắn", systemImage: "target")
            } footer: {
                Text("Trọng số càng cao thì % trúng càng lớn. Tiền thưởng = 0 nghĩa là \"không trúng\".")
            }

            if config.liXiTet != nil {
                Section {
                    ForEach(Binding(get: { config.liXiTet ?? [] }, set: { config.liXiTet = $0 })) { $muc in
                        LiXiTetRowEditor(muc: $muc, phanTramText: phanTramLiXi(muc))
                    }
                    .onDelete { offsets in
                        if (config.liXiTet?.count ?? 0) > 2 { config.liXiTet?.remove(atOffsets: offsets) }
                    }
                    if (config.liXiTet?.count ?? 0) < 8 {
                        Button {
                            config.liXiTet?.append(LiXiTetMucDto(xu: 10_000, trongSo: 10))
                        } label: {
                            Label("Thêm phong bì", systemImage: "plus")
                        }
                    }
                } header: {
                    Label("Lì xì Tết", systemImage: "envelope")
                } footer: {
                    Text("Mỗi tài khoản app mở 1 lần trong dịp Tết (ngày voucher Tết Nguyên Đán). Khách tự chọn 1 phong bì; tỉ lệ càng cao càng dễ ra. Mở xong app lật các phong bì còn lại cho khách thấy. Từ 2 đến 8 phong bì, Xu tặng vào ví.")
                }
            }

            if let errorMessage {
                Text(errorMessage).foregroundColor(.dangerColor)
            }
            if let savedMessage {
                Text(savedMessage).foregroundColor(.successColor)
            }
        }
        .tint(.brandPrimary)
    }

    private func moneyRow(_ label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 100)
            Text("đ").foregroundColor(.textMuted)
        }
    }

    private func kmRow(_ label: String, value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
            Text("km").foregroundColor(.textMuted)
        }
    }

    private func phanTramLiXi(_ muc: LiXiTetMucDto) -> String {
        let tong = (config.liXiTet ?? []).reduce(0) { $0 + $1.trongSo }
        guard tong > 0 else { return "0%" }
        return String(format: "%.0f%%", Double(muc.trongSo) / Double(tong) * 100)
    }

    private func phanTram(_ item: VongQuayPhanThuongDto, in list: [VongQuayPhanThuongDto]) -> String {
        let tong = list.reduce(0) { $0 + $1.trongSo }
        guard tong > 0 else { return "0%" }
        let pct = Double(item.trongSo) / Double(tong) * 100
        return String(format: "%.0f%%", pct)
    }
}

private struct VongQuayRowEditor: View {
    @Binding var item: VongQuayPhanThuongDto
    let phanTramText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Nhãn hiển thị", text: $item.label)
                .font(.subheadline).fontWeight(.semibold)
            Stepper("Trọng số: \(item.trongSo) (\(phanTramText))", value: $item.trongSo, in: 1...1000)
                .font(.caption)
            HStack {
                Text("Tiền thưởng")
                    .font(.caption)
                    .foregroundColor(.textMuted)
                Spacer()
                TextField("0", value: $item.thuong, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 100)
                Text("đ").font(.caption).foregroundColor(.textMuted)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct LiXiTetRowEditor: View {
    @Binding var muc: LiXiTetMucDto
    let phanTramText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("🧧 Phong bì")
                    .font(.subheadline).fontWeight(.semibold)
                Spacer()
                TextField("0", value: $muc.xu, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 100)
                Text("Xu").font(.caption).foregroundColor(.textMuted)
            }
            Stepper("Tỉ lệ: \(muc.trongSo) (\(phanTramText))", value: $muc.trongSo, in: 0...1000)
                .font(.caption)
        }
        .padding(.vertical, 4)
    }
}
