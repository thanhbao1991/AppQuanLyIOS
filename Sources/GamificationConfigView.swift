import SwiftUI

/// Cấu hình app khách (AppDatHang iOS/Android): giờ mở bán, hotline, phí ship, điểm danh, Mời bạn, hộp quà may mắn.
/// GET/PUT api/GamificationConfig. Rà lại theo code 27/12/2026; phí ship chỉnh được từ 28/12/2026 (LuatShip ở backend).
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

    // Giờ mở/đóng tính bằng phút trong ngày, chỉnh từng 15 phút (30/12/2026).
    private var phutMo: Binding<Int> {
        Binding(get: { config.gioMoCua * 60 + (config.phutMoCua ?? 0) },
                set: { config.gioMoCua = $0 / 60; config.phutMoCua = $0 % 60 })
    }
    private var phutDong: Binding<Int> {
        Binding(get: { config.gioDongCua * 60 + (config.phutDongCua ?? 0) },
                set: { config.gioDongCua = $0 / 60; config.phutDongCua = $0 % 60 })
    }
    private func chuGio(_ phut: Int) -> String {
        phut % 60 == 0 ? "\(phut / 60)h" : String(format: "%dh%02d", phut / 60, phut % 60)
    }

    var body: some View {
        Form {
            Section {
                Stepper("Mở cửa: \(chuGio(phutMo.wrappedValue))", value: phutMo, in: 0...(phutDong.wrappedValue - 15), step: 15)
                Stepper("Đóng cửa: \(chuGio(phutDong.wrappedValue))", value: phutDong, in: (phutMo.wrappedValue + 15)...1440, step: 15)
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
                Text("Khách bấm \"☎ Hỗ trợ\" ở đơn đang xử lý là gọi số này.")
            }

            if config.shipPhiMoiDon != nil {
                Section {
                    Toggle("Miễn phí mọi đơn", isOn: mienPhiMoiDon)
                    if config.shipMienPhiMoiDon == true {
                        DatePicker("Đến hết ngày", selection: mienPhiDenNgay, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                    }
                    moneyRow("Phí mỗi đơn", value: Binding(get: { config.shipPhiMoiDon ?? 0 }, set: { config.shipPhiMoiDon = $0 }))
                    Stepper("Miễn phí từ \(config.shipSoLyMienPhi ?? 2) ly",
                            value: Binding(get: { config.shipSoLyMienPhi ?? 2 }, set: { config.shipSoLyMienPhi = $0 }), in: 2...20)
                } header: {
                    Label("Phí ship", systemImage: "bicycle")
                } footer: {
                    Text(config.shipMienPhiMoiDon == true
                         ? "Đang không thu phí ship đơn nào. Hết ngày trên thì tự thu theo hai mức dưới; khách hạng Bạc trở lên vẫn miễn phí."
                         : "Khách hạng Bạc trở lên luôn được miễn phí.")
                }
            }

            Section {
                moneyRow("Thưởng ngày 1-6", value: $config.diemDanhThuongThuong, donVi: "Xu")
                moneyRow("Thưởng ngày 7", value: $config.diemDanhThuongNgay7, donVi: "Xu")
            } header: {
                Label("Điểm danh nhận Xu", systemImage: "calendar")
            } footer: {
                Text("Bỏ 1 ngày là tính lại từ đầu. Ngày 7 được thêm 1 lượt mở hộp quà và voucher điểm danh (nếu đang bật ở mục Voucher).")
            }

            if config.moiBanBat != nil {
                Section {
                    Toggle("Bật chương trình", isOn: Binding(get: { config.moiBanBat ?? true }, set: { config.moiBanBat = $0 }))
                    moneyRow("Voucher người mời", value: Binding(get: { config.moiBanXuNguoiMoi ?? 0 }, set: { config.moiBanXuNguoiMoi = $0 }))
                    moneyRow("Voucher bạn mới", value: Binding(get: { config.moiBanXuNguoiDuocMoi ?? 0 }, set: { config.moiBanXuNguoiDuocMoi = $0 }))
                    moneyRow("Đơn đầu tiên tối thiểu", value: Binding(get: { config.moiBanDonToiThieu ?? 0 }, set: { config.moiBanDonToiThieu = $0 }))
                    Stepper((config.moiBanToiDaMoiThang ?? 0) == 0 ? "Không giới hạn số bạn / tháng" : "Tối đa \(config.moiBanToiDaMoiThang ?? 0) bạn / tháng",
                            value: Binding(get: { config.moiBanToiDaMoiThang ?? 0 }, set: { config.moiBanToiDaMoiThang = $0 }), in: 0...100)
                } header: {
                    Label("Mời bạn", systemImage: "person.2")
                } footer: {
                    Text("Bạn mới nhập SĐT người mời lúc đăng ký app. Hoàn tất đơn app đầu tiên trong 30 ngày thì cả hai nhận voucher, dùng trong 30 ngày. Để 0đ là bên đó không nhận; đơn tối thiểu 0đ là đơn nào cũng tính.")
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
                    config.vongQuayPhanThuong.append(VongQuayPhanThuongDto(label: "+200 Xu vào ví", trongSo: 1, thuong: 200))
                } label: {
                    Label("Thêm phần thưởng", systemImage: "plus")
                }
            } header: {
                Label("Hộp quà may mắn", systemImage: "gift")
            } footer: {
                Text("Mỗi khách 1 lượt/ngày. Trọng số càng cao càng dễ ra. Tỉ lệ này hiện công khai ở trang Thể lệ Xu, có ghi \"mọi lượt đều trúng\" nên đừng để 0 Xu. Khách bị hạn chế luôn nhận 200 Xu.")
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

    /// Bật lại đợt đã hết hạn (hoặc chưa từng có ngày) → lấy hôm nay, khỏi gửi lên ngày đã qua.
    private var mienPhiMoiDon: Binding<Bool> {
        Binding(get: { config.shipMienPhiMoiDon ?? false }, set: { bat in
            config.shipMienPhiMoiDon = bat
            let homNay = DateNavFormat.queryDate.string(from: Date())
            if bat, (config.shipMienPhiDenNgay ?? "") < homNay { config.shipMienPhiDenNgay = homNay }
        })
    }

    private var mienPhiDenNgay: Binding<Date> {
        Binding(get: { config.shipMienPhiDenNgay.flatMap { DateNavFormat.queryDate.date(from: $0) } ?? Date() },
                set: { config.shipMienPhiDenNgay = DateNavFormat.queryDate.string(from: $0) })
    }

    private func moneyRow(_ label: String, value: Binding<Double>, donVi: String = "đ") -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 100)
            Text(donVi).foregroundColor(.textMuted)
        }
    }

    private func phanTram(_ item: VongQuayPhanThuongDto, in list: [VongQuayPhanThuongDto]) -> String {
        let tong = list.reduce(0) { $0 + $1.trongSo }
        guard tong > 0 else { return "0%" }
        let pct = Double(item.trongSo) / Double(tong) * 100
        // 1 số lẻ như trang Thể lệ Xu — tỉ lệ nhỏ (0,8%) không bị làm tròn thành 1%.
        return String(format: "%.1f%%", locale: Locale(identifier: "vi_VN"), pct)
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
                Text("Số Xu nhận")
                    .font(.caption)
                    .foregroundColor(.textMuted)
                Spacer()
                TextField("0", value: $item.thuong, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 100)
                Text("Xu").font(.caption).foregroundColor(.textMuted)
            }
        }
        .padding(.vertical, 4)
    }
}
