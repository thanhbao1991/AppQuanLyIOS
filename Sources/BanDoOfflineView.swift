import CoreLocation
import MapLibre
import SwiftUI

/// Bản đồ khách hàng OFFLINE (12/11/2026, user chọn thay cho lớp tên đè lên Apple Maps): nền tự dựng từ
/// OpenStreetMap (scripts/vps/build-ban-do-nen.py → https://api.denncoffee.com/ban-do/nen.geojson), vẽ bằng
/// MapLibre. OSM ở Krông Pắc đủ HÌNH đường nhưng gần như không có tên → tên đường của quán do backend gắn
/// lên đúng đoạn đường (BanDoOsmService: tự suy từ địa chỉ khách + nhân viên chạm đường để đặt tên).
/// Mọi dữ liệu (nền, tên, khách, đối thủ) lưu lại trên máy → mất mạng vẫn mở được bản đã tải.
/// Màn Apple Maps cũ (BanDoKhachHangView) vẫn giữ, mở bằng nút trên thanh tiêu đề.
struct BanDoOfflineView: View {
    @StateObject private var m = BanDoOfflineModel()
    @State private var hienChonTen = false
    @State private var hienChonTenNhieu = false

    var body: some View {
        hopThoaiDiaDanh(hopThoaiDuong(hopThoaiSoNha(khungBanDo)))
        .sheet(isPresented: $hienChonTenNhieu) {
            ChonTenDuongSheet(ganNhat: m.tenGanNhieuKhuc) { id, ten in
                Task { await m.ganTenNhieuKhuc(tenDuongId: id, ten: ten) }
            }
        }
        .navigationTitle("Bản đồ khách hàng")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink {
                    BanDoKhachHangView()
                } label: {
                    Image(systemName: "apple.logo")
                }
                .accessibilityLabel("Mở bản đồ Apple")
            }
        }
        .task { await m.taiTatCa() }
    }

    /// Tách khỏi body: chuỗi modifier quá dài làm Swift type-check quá giờ trên CI.
    private var khungBanDo: some View {
        VStack(spacing: 0) {
            thanhLoc()
            ZStack(alignment: .top) {
                BanDoMapLibreView(m: m, chuKy: m.chuKy)
                    .ignoresSafeArea(edges: .bottom)
                if let tb = m.thongBao {
                    Text(tb)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(.regularMaterial))
                        .padding(.top, 10)
                        .task(id: tb) {
                            try? await Task.sleep(nanoseconds: 2_500_000_000)
                            if m.thongBao == tb { m.thongBao = nil }
                        }
                } else if m.dangDungBanLuu {
                    Text("Đang dùng dữ liệu đã lưu (không có mạng)")
                        .font(.caption2)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(.regularMaterial))
                        .padding(.top, 8)
                }
                if m.dangTai {
                    ProgressView().padding(.top, 60)
                }
            }
            .overlay(alignment: .bottom) { thanhThaoTac().padding(.bottom, 14) }
        }
    }

    private func hopThoaiSoNha<V: View>(_ v: V) -> some View {
        v
        .onAppear { m.viTri.batDau() }
        .onDisappear { m.viTri.dung() }
        .alert(m.soNhaNhap?.id == nil ? "Gán số nhà" : "Sửa số nhà", isPresented: Binding(
            get: { m.soNhaNhap != nil }, set: { if !$0 { m.soNhaNhap = nil } })) {
            TextField("VD: 13A", text: $m.soNhaGo)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Lưu") { Task { await m.luuSoNha(m.soNhaGo) } }
            Button("Huỷ", role: .cancel) { m.soNhaNhap = nil }
        } message: {
            Text(m.soNhaNhap?.moTa ?? "")
        }
        .confirmationDialog(m.soNhaChon.map { "Số \($0.so)" } ?? "", isPresented: Binding(
            get: { m.soNhaChon != nil }, set: { if !$0 { m.soNhaChon = nil } }),
                            titleVisibility: .visible, presenting: m.soNhaChon) { s in
            Button("Sửa số") {
                m.soNhaGo = s.so
                m.soNhaNhap = SoNhaNhap(id: s.id, toaDo: s.toaDo, moTa: "Giữ nguyên vị trí, chỉ đổi số.")
                m.soNhaChon = nil
            }
            Button("Xoá số này", role: .destructive) { Task { await m.xoaSoNha(s.id) } }
            Button("Đóng", role: .cancel) { m.soNhaChon = nil }
        } message: { _ in
            Text("Số nhà do nhân viên gán tay.")
        }
        .confirmationDialog(m.goiYChon.map { "Gợi ý: \($0.ten)" } ?? "", isPresented: Binding(
            get: { m.goiYChon != nil }, set: { if !$0 { m.goiYChon = nil } }),
                            titleVisibility: .visible, presenting: m.goiYChon) { g in
            Button("Lưu thành đường") { Task { await m.luuGoiY(g) } }
            Button("Sửa nét rồi lưu") { m.vaoVe(tuGoiY: g) }
            Button("Đóng", role: .cancel) { m.goiYChon = nil }
        } message: { g in
            Text("Đoán từ \(g.soNha) số nhà cùng hẻm nằm xa đường có sẵn. Nét đứt cam là vị trí đoán — sai thì chọn \"Sửa nét\".")
        }
    }

    /// Nhấn giữ (chọn số nhà / địa danh), thêm-sửa địa danh, thẻ khách khi chạm chấm.
    private func hopThoaiDiaDanh<V: View>(_ v: V) -> some View {
        v
        .confirmationDialog("Thêm tại điểm này", isPresented: Binding(
            get: { m.nhanGiuTai != nil }, set: { if !$0 { m.nhanGiuTai = nil } }),
                            titleVisibility: .visible, presenting: m.nhanGiuTai) { d in
            Button("Gán số nhà") { m.nhanGiuTai = nil; m.nhapSoNha(tai: d.toaDo) }
            Button("Thêm địa danh (công an, cây xăng, Bách Hoá Xanh…)") {
                m.nhanGiuTai = nil
                m.diaDanhNhap = DiaDanhNhap(id: nil, toaDo: d.toaDo, ten: "", loai: nil)
            }
            Button("Huỷ", role: .cancel) { m.nhanGiuTai = nil }
        }
        .confirmationDialog(m.diaDanhChon?.ten ?? "", isPresented: Binding(
            get: { m.diaDanhChon != nil }, set: { if !$0 { m.diaDanhChon = nil } }),
                            titleVisibility: .visible, presenting: m.diaDanhChon) { d in
            Button("Sửa") {
                m.diaDanhChon = nil
                m.diaDanhNhap = DiaDanhNhap(id: d.id, toaDo: d.toaDo, ten: d.ten, loai: d.loai,
                                            soNha: d.soNha, tenDuong: d.tenDuong)
            }
            Button("Xoá địa danh này", role: .destructive) { Task { await m.xoaDiaDanh(d.id) } }
            Button("Đóng", role: .cancel) { m.diaDanhChon = nil }
        } message: { d in
            Text(d.diaChi.isEmpty ? "Chưa có địa chỉ" : d.diaChi)
        }
        .sheet(item: $m.diaDanhNhap) { n in
            ThemDiaDanhSheet(nhap: n, viTri: m.viTri) { ten, loai, soNha, tenDuong, toaDo in
                Task { await m.luuDiaDanh(id: n.id, ten: ten, loai: loai, soNha: soNha, tenDuong: tenDuong, toaDo: toaDo) }
            }
        }
        .sheet(item: $m.nhomKhachChon) { nhom in
            KhachTrenBanDoSheet(ds: nhom.ds)
        }
    }

    private func hopThoaiDuong<V: View>(_ v: V) -> some View {
        v
        .confirmationDialog(m.chon.map { $0.ten ?? "Đoạn đường chưa có tên" } ?? "",
                            isPresented: Binding(get: { m.chon != nil && !hienChonTen },
                                                 set: { if !$0 && !hienChonTen { m.boChon() } }),
                            titleVisibility: .visible, presenting: m.chon) { c in
            if let ten = c.ten, c.nguon == "tu" || c.nguon == "osm" {
                // Xác nhận tên đoán/tên OSM là đúng → thành tên gán tay (khoá, không bị tự suy đổi nữa).
                Button("✓ Tên đúng — khoá khúc này") {
                    m.noiDaiKhiDatTen = false
                    Task { await m.ganTen(c, tenDuongId: nil, ten: ten, khongTen: false) }
                }
            }
            Button(c.ten == nil ? "Đặt tên khúc này" : "Đổi tên khúc này") { m.noiDaiKhiDatTen = false; hienChonTen = true }
            Button("Đặt tên cả đoạn thẳng nối tiếp") { m.noiDaiKhiDatTen = true; hienChonTen = true }
            if c.nguon == "tay" {
                Button("Xoá tên đã đặt", role: .destructive) { Task { await m.boGanTen(c) } }
            }
            if c.nguon == "tu" {
                Button("Tên này sai — bỏ tên", role: .destructive) { Task { await m.ganTen(c, tenDuongId: nil, ten: nil, khongTen: true) } }
            }
            if c.duongVeId != nil {
                Button("Xoá đường đã vẽ này", role: .destructive) { Task { await m.xoaDuongVe(c) } }
            } else {
                Button("Không phải đường — xoá cả khúc", role: .destructive) { Task { await m.xoaCaKhuc(c) } }
            }
            Button("Đóng", role: .cancel) { m.boChon() }
        } message: { c in
            Text(moTa(c))
        }
        .confirmationDialog("Khúc đường đã xoá", isPresented: Binding(
            get: { m.khucXoaChon != nil }, set: { if !$0 { m.khucXoaChon = nil } }),
                            titleVisibility: .visible, presenting: m.khucXoaChon) { k in
            Button("Khôi phục khúc này") { Task { await m.khoiPhucKhuc(k) } }
            Button("Đóng", role: .cancel) { m.khucXoaChon = nil }
        } message: { _ in
            Text("Khôi phục sẽ hiện lại cả khúc như cũ (bỏ các phần đã tẩy bớt).")
        }
        .sheet(isPresented: $hienChonTen, onDismiss: { m.boChon() }) {
            ChonTenDuongSheet(ganNhat: m.chon?.tenGan ?? []) { id, ten in
                if let c = m.chon {
                    Task { await m.ganTen(c, tenDuongId: id, ten: ten, khongTen: false) }
                }
            }
        }
    }

    private func moTa(_ c: DuongDangChon) -> String {
        switch c.nguon {
        case "tay": return "✓ Đã xác nhận (khoá) — nhân viên đặt/duyệt, không bị tự đoán đổi."
        case "tu": return "Tên tự đoán từ địa chỉ khách — có thể sai. Đặt lại tên nếu cần."
        case "osm": return "Tên có sẵn trong dữ liệu bản đồ."
        default: return "Khúc = giữa 2 ngã giao."
        }
    }

    /// Nút dưới bản đồ: gán số nhà / xác nhận khúc tại chỗ đang đứng (GPS live), chọn nhiều khúc.
    @ViewBuilder
    private func thanhThaoTac() -> some View {
        if m.cheDoVe {
            VStack(alignment: .leading, spacing: 8) {
                if let ten = m.tenVe {
                    Text(ten).font(.subheadline.bold()).foregroundColor(.brandPrimary)
                }
                Text(m.soDiemVe == 0
                     ? "Chạm dọc theo hẻm/đường, hoặc bấm 📍 tại chỗ."
                     : "Đã chấm \(m.soDiemVe) điểm\(m.soDiemVe < 2 ? " — cần ít nhất 2" : "")")
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button { m.boDiemVeCuoi() } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(.bordered)
                        .disabled(m.soDiemVe == 0)
                        .accessibilityLabel("Bỏ điểm cuối")
                    Button { m.themDiemVeTaiCho() } label: { Image(systemName: "location.fill") }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Thêm điểm tại chỗ đang đứng")
                    Spacer(minLength: 4)
                    Button("Huỷ") { m.huyVe() }
                        .buttonStyle(.bordered)
                    Button {
                        Task { await m.luuDuongVe() }
                    } label: {
                        if m.dangLuuVe { ProgressView() } else { Text("Lưu đường") }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.brandPrimary)
                    .disabled(m.soDiemVe < 2 || m.dangLuuVe)
                }
            }
            .tint(.brandPrimary)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(uiColor: .systemBackground)).shadow(radius: 4))
            .padding(.horizontal, 12)
        } else if m.cheDoTay {
            VStack(alignment: .leading, spacing: 8) {
                Text(m.soNetTay == 0
                     ? "Dùng 1 ngón quét lên phần đường sai. Kéo bản đồ bằng 2 ngón."
                     : "Đã tô \(m.soNetTay) nét — phần đỏ sẽ bị xoá.")
                    .font(.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button { m.boNetTayCuoi() } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(.bordered)
                        .disabled(m.soNetTay == 0)
                        .accessibilityLabel("Bỏ nét cuối")
                    Spacer(minLength: 4)
                    Button("Huỷ") { m.huyTay() }
                        .buttonStyle(.bordered)
                    Button {
                        Task { await m.luuTay() }
                    } label: {
                        if m.dangLuuTay { ProgressView() } else { Text("Xoá phần đã tô") }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(m.soNetTay == 0 || m.dangLuuTay)
                }
            }
            .tint(.brandPrimary)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(uiColor: .systemBackground)).shadow(radius: 4))
            .padding(.horizontal, 12)
        } else if m.cheDoNhieuKhuc {
            HStack(spacing: 10) {
                Text(m.soKhucChon == 0 ? "Chạm các khúc cùng 1 đường" : "Đã chọn \(m.soKhucChon) khúc")
                    .font(.footnote.weight(.semibold))
                Spacer(minLength: 4)
                Button("Huỷ") { m.thoatNhieuKhuc() }
                    .buttonStyle(.bordered)
                Button("Đặt tên") { hienChonTenNhieu = true }
                    .buttonStyle(.borderedProminent)
                    .tint(.brandPrimary)
                    .disabled(m.soKhucChon == 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(uiColor: .systemBackground)).shadow(radius: 4))
            .padding(.horizontal, 12)
        } else {
            HStack(spacing: 8) {
                nutThaoTac("Số nhà tại đây", icon: "mappin.and.ellipse") { batDauSoNhaTaiCho() }
                nutThaoTac("Khúc đang đứng", icon: "road.lanes") { m.timKhucTaiCho() }
                nutThaoTac("Nhiều khúc", icon: "checklist") { m.vaoNhieuKhuc() }
                nutThaoTac("Vẽ đường", icon: "scribble.variable") { m.vaoVe() }
                nutThaoTac("Tẩy", icon: "eraser") { m.vaoTay() }
            }
            .padding(.horizontal, 12)
        }
    }

    /// 5 nút 1 hàng: icon trên, chữ dưới (bản 3 nút chữ ngang bị cắt "Khúc đang đứ…").
    private func nutThaoTac(_ ten: String, icon: String, _ hanhDong: @escaping () -> Void) -> some View {
        Button(action: hanhDong) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold))
                Text(ten)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 6).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(uiColor: .systemBackground)).shadow(radius: 3))
        }
        .buttonStyle(.plain)
        .foregroundColor(.brandPrimary)
    }

    private func batDauSoNhaTaiCho() {
        guard let vt = m.viTri.hienTai else {
            m.thongBao = m.viTri.biTuChoi ? "Chưa cho phép vị trí — bật trong Cài đặt." : "Đang lấy vị trí, thử lại sau vài giây."
            m.viTri.batDau()
            return
        }
        m.soNhaGo = ""
        m.soNhaNhap = SoNhaNhap(id: nil, toaDo: vt.coordinate,
                                moTa: "Lấy vị trí đang đứng (sai số ~\(Int(vt.horizontalAccuracy.rounded()))m).")
    }

    private func thanhLoc() -> some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("Dân địa phương", mau: Color(uiColor: mauDanDiaPhuong), bat: $m.hienDiaPhuong)
                    chip("Kho / đại lý (mùa vụ)", mau: Color(uiColor: mauMuaVu), bat: $m.hienMuaVu)
                    chip("Đối thủ", mau: Color(uiColor: mauDoiThu), bat: $m.hienDoiThu)
                    chip("Tên đường", mau: Color(uiColor: mauTenTay), bat: $m.hienTenDuong)
                    chip("Địa danh", mau: Color(uiColor: mauDiaDanh), bat: $m.hienDiaDanh)
                }
                .padding(.horizontal, 12)
            }
            Toggle(isOn: $m.anBanKinh) {
                Text("Ẩn trong bán kính \(String(format: "%.1f", m.banKinhKm))km quanh quán").font(.caption)
            }
            .toggleStyle(.switch)
            .tint(.brandPrimary)
            .padding(.horizontal, 12)
            if m.anBanKinh {
                HStack(spacing: 8) {
                    Text("0").font(.caption2).foregroundColor(.textMuted)
                    Slider(value: $m.banKinhKm, in: 0...10, step: 0.1).tint(.brandPrimary)
                    Text("10").font(.caption2).foregroundColor(.textMuted)
                }
                .padding(.horizontal, 12)
            }
        }
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func chip(_ title: String, mau: Color, bat: Binding<Bool>) -> some View {
        Button {
            bat.wrappedValue.toggle()
        } label: {
            HStack(spacing: 5) {
                Circle().fill(bat.wrappedValue ? mau : Color.textMuted.opacity(0.3)).frame(width: 9, height: 9)
                Text(title).font(.caption.weight(.medium))
                    .foregroundColor(bat.wrappedValue ? .primary : .textMuted)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(bat.wrappedValue ? mau.opacity(0.12) : Color.textMuted.opacity(0.08)))
            .overlay(Capsule().strokeBorder(bat.wrappedValue ? mau.opacity(0.5) : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private let mauDanDiaPhuong = UIColor(red: 0x1E / 255, green: 0x4E / 255, blue: 0x8C / 255, alpha: 1)
private let mauMuaVu = UIColor(red: 0xF0 / 255, green: 0x8A / 255, blue: 0x00 / 255, alpha: 1)
private let mauDoiThu = UIColor(red: 0xB0 / 255, green: 0x30 / 255, blue: 0x30 / 255, alpha: 1)
private let mauTenTay = UIColor(red: 0x1B / 255, green: 0x6B / 255, blue: 0x5F / 255, alpha: 1)
private let mauDiaDanh = UIColor(red: 0x4B / 255, green: 0x55 / 255, blue: 0x63 / 255, alpha: 1)

/// Vị trí vừa nhấn giữ — chọn gán số nhà hay thêm địa danh.
struct NhanGiuTai: Identifiable {
    let id = UUID()
    let toaDo: CLLocationCoordinate2D
}

/// Đang thêm (id nil) / sửa địa danh.
struct DiaDanhNhap: Identifiable {
    let id: String?
    let toaDo: CLLocationCoordinate2D
    let ten: String
    let loai: String?
    var soNha = ""
    var tenDuong = ""
}

/// Địa danh gán tay vừa chạm.
struct DiaDanhDaChon {
    let id: String
    let ten: String
    let loai: String
    let toaDo: CLLocationCoordinate2D
    var soNha = ""
    var tenDuong = ""
    var diaChi: String { [soNha, tenDuong].filter { !$0.isEmpty }.joined(separator: " ") }
}

/// Các khách cùng 1 toạ độ (gom ~1m) vừa chạm.
struct NhomKhachChon: Identifiable {
    let id: String
    let ds: [MapCustomerDto]
}

/// Đang nhập số nhà (id nil = thêm mới).
struct SoNhaNhap {
    let id: String?
    let toaDo: CLLocationCoordinate2D
    let moTa: String
}

/// Số nhà gán tay vừa chạm.
struct SoNhaDaChon {
    let id: String
    let so: String
    let toaDo: CLLocationCoordinate2D
}

/// Vị trí GPS live khi đang mở bản đồ (đứng tại nhà khách để gán số / xác nhận khúc đường).
final class ViTriHienTai: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let ql = CLLocationManager()
    @Published private(set) var hienTai: CLLocation?
    @Published private(set) var biTuChoi = false

    override init() {
        super.init()
        ql.delegate = self
        ql.desiredAccuracy = kCLLocationAccuracyBest
        ql.distanceFilter = 2
    }

    func batDau() {
        switch ql.authorizationStatus {
        case .notDetermined: ql.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: ql.startUpdatingLocation()
        default: biTuChoi = true
        }
    }

    func dung() { ql.stopUpdatingLocation() }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: biTuChoi = false; manager.startUpdatingLocation()
        case .denied, .restricted: biTuChoi = true
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last, l.horizontalAccuracy >= 0 else { return }
        hienTai = l
    }
}

/// Gợi ý hẻm còn thiếu (backend suy từ số nhà "N/x" 2 bên — feature g = "gy") vừa chạm.
struct GoiYHemChon {
    let ten: String
    let soNha: Int
    let diem: [CLLocationCoordinate2D]
}

/// Khúc đã xoá (nét đứt đỏ) vừa chạm.
struct KhucXoaChon {
    let id: String
}

/// Đoạn đường vừa chạm.
struct DuongDangChon: Equatable {
    let wayId: Int64
    let ten: String?
    /// "tay" | "tu" | "osm" | nil (chưa có tên)
    let nguon: String?
    /// Khác nil = đường nhân viên tự vẽ (OSM thiếu) → xoá được.
    var duongVeId: String? = nil
    /// Tên đường gần chỗ chạm nhất — màn chọn tên đưa lên đầu.
    var tenGan: [TenDuongGan] = []
}

/// 1 tên đường gần khúc đang đặt tên + khoảng cách (m).
struct TenDuongGan: Equatable, Hashable {
    let ten: String
    let kc: Double
}

// MARK: - Model

/// Không đánh dấu @MainActor cả lớp — Coordinator (UIKit) đọc thuộc tính đồng bộ trên main thread; các hàm
/// async gọi mạng đánh dấu @MainActor riêng (cùng cách BanDoTenDuongModel).
final class BanDoOfflineModel: ObservableObject {
    /// Chế độ chỉ xem 1 chỗ ghim (chi tiết đơn → bấm địa chỉ đã ghim, 20/12/2026): tắt mọi cử chỉ sửa bản đồ.
    var chiXem = false
    var diemGhim: CLLocationCoordinate2D?
    /// Tăng để đưa bản đồ về lại chỗ ghim (nút ⌖).
    @Published var phienVeGhim = 0
    @Published var hienDiaPhuong = true
    @Published var hienMuaVu = true
    @Published var hienDoiThu = true
    @Published var hienTenDuong = true
    @Published var hienDiaDanh = true
    @Published var anBanKinh = true
    /// 0km (13/11/2026 user yêu cầu; trước 0.5km, trước nữa 2.2km): mặc định hiện cả khách sát quán.
    @Published var banKinhKm: Double = 0

    @Published var nen: Data?
    @Published var tenDuong: Data?
    @Published var khach: [MapCustomerDto] = []
    @Published var doiThu: [CompetitorLocation] = []
    /// Bản đã nạp — tăng mỗi lần dữ liệu đổi để bản đồ biết nạp lại source.
    @Published var phienBanDuLieu = 0

    @Published var chon: DuongDangChon?
    /// Nút "Đặt tên khúc này" (false) hay "cả đoạn thẳng nối tiếp" (true).
    var noiDaiKhiDatTen = false

    let viTri = ViTriHienTai()
    @Published var soNhaNhap: SoNhaNhap? {
        didSet { if soNhaNhap?.id == nil, oldValue == nil { soNhaGo = "" } }
    }
    @Published var soNhaGo = ""
    @Published var soNhaChon: SoNhaDaChon?

    /// Chọn nhiều khúc rồi đặt 1 tên cho tất cả (gán đúng từng khúc, không nối dài).
    @Published var cheDoNhieuKhuc = false
    @Published private(set) var soKhucChon = 0
    private(set) var khucChon: [Int64: MLNShape] = [:]
    /// Coordinator đọc rồi xoá: cần tìm khúc gần vị trí này nhất.
    var yeuCauTimKhuc: CLLocationCoordinate2D?
    @Published var phienYeuCau = 0

    /// Vẽ đường/hẻm OSM còn thiếu: chạm từng điểm dọc hẻm (hoặc bấm 📍 thêm điểm tại chỗ đang đứng).
    @Published var cheDoVe = false
    @Published private(set) var soDiemVe = 0
    private(set) var diemVe: [CLLocationCoordinate2D] = []
    @Published var dangLuuVe = false
    /// Tên gửi kèm khi lưu (vẽ tiếp từ gợi ý hẻm).
    @Published private(set) var tenVe: String?
    @Published var goiYChon: GoiYHemChon?

    /// Tẩy đường sai (02/12/2026 — OSM vẽ cả lô đất trống thành đường): 1 ngón quét lên phần sai (2 ngón để kéo
    /// bản đồ), phần đường trong BanKinhTayM quanh nét bị xoá khi bấm Lưu.
    /// Đổi số này thì đổi cả độ rộng lớp "tay-net" trong style (= 2×bán kính tính theo mét/điểm ảnh ở vĩ độ quán).
    static let banKinhTayM = 10.0
    @Published var cheDoTay = false
    @Published private(set) var soNetTay = 0
    @Published var dangLuuTay = false
    var netTay: [[CLLocationCoordinate2D]] = []
    /// Khúc đã xoá (nét đứt đỏ) vừa chạm → khôi phục.
    @Published var khucXoaChon: KhucXoaChon?
    /// Mã khúc đã xoá — bỏ khỏi nền trước khi nạp vào bản đồ.
    private(set) var wayXoa: Set<Int64> = []
    /// Nền đã bỏ các khúc đã xoá (nil = chưa lọc, dùng `nen`).
    private(set) var nenHienThi: Data?

    /// Khách gom theo toạ độ (khoá "lat,lng" 5 số lẻ ≈ 1m) — Coordinator dựng lại mỗi lần lọc đổi.
    var nhomKhach: [String: [MapCustomerDto]] = [:]
    @Published var nhomKhachChon: NhomKhachChon?
    @Published var nhanGiuTai: NhanGiuTai?
    @Published var diaDanhNhap: DiaDanhNhap?
    @Published var diaDanhChon: DiaDanhDaChon?

    @Published var dangTai = false
    @Published var dangDungBanLuu = false
    @Published var thongBao: String?

    /// way id → (tên, nguồn) của lớp tên quán; "an" = way đã gán tay (ẩn tên OSM gốc).
    private(set) var tenTheoWay: [Int64: (ten: String, nguon: String)] = [:]
    private(set) var wayAnTenOsm: [Int64] = []
    /// way id (âm) của đường tự vẽ → id bản ghi (để xoá).
    private(set) var duongVeTheoWay: [Int64: String] = [:]
    /// Tên → hình các khúc mang tên đó (tay + tự đoán) — tìm tên gần chỗ chạm.
    private var hinhTheoTen: [String: [[CLLocationCoordinate2D]]] = [:]
    /// Chỗ chạm gần nhất ở chế độ "Nhiều khúc" — gợi ý tên gần khi đặt tên.
    private(set) var diemNhieuKhuc: CLLocationCoordinate2D?

    var chuKy: String {
        "\(hienDiaPhuong)|\(hienMuaVu)|\(hienDoiThu)|\(hienTenDuong)|\(hienDiaDanh)|\(anBanKinh)|\(banKinhKm)|\(phienBanDuLieu)|\(chon?.wayId ?? 0)|\(cheDoNhieuKhuc)|\(soKhucChon)|\(phienYeuCau)|\(cheDoVe)|\(soDiemVe)|\(cheDoTay)|\(soNetTay)|\(phienVeGhim)"
    }

    private static let nenURL = URL(string: "https://api.denncoffee.com/ban-do/nen.geojson")!
    private static var thuMuc: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ban-do", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    private static func file(_ ten: String) -> URL { thuMuc.appendingPathComponent(ten) }
    private static func doc(_ ten: String) -> Data? { try? Data(contentsOf: file(ten)) }
    private static func ghi(_ data: Data, _ ten: String) { try? data.write(to: file(ten), options: .atomic) }

    @MainActor
    func taiTatCa() async {
        // Hiện ngay bản đã lưu (offline/mở nhanh), rồi làm mới từ mạng.
        nen = Self.doc("nen.geojson")
        if let t = Self.doc("ten-duong.geojson") { datTenDuong(t) }
        await locNen()
        if let d = Self.doc("khach.json"), let k = try? JSONDecoder().decode([MapCustomerDto].self, from: d) { khach = k }
        if let d = Self.doc("doi-thu.json"), let r = try? JSONDecoder().decode(MapDataResponse.self, from: d) { doiThu = r.competitors ?? [] }
        phienBanDuLieu += 1
        dangTai = nen == nil

        async let nenMoi = taiNen()
        async let tenMoi = APIClient.shared.getBanDoTenDuongGeoJson()
        async let khachMoi = APIClient.shared.getMapCustomers()
        async let doiThuMoi = taiDoiThu()
        let (n, t, k, d) = await (nenMoi, tenMoi, khachMoi, doiThuMoi)

        var loi = false
        if let n { nen = n; Self.ghi(n, "nen.geojson") } else if nen != nil { loi = true }
        if let t { datTenDuong(t); Self.ghi(t, "ten-duong.geojson") } else { loi = true }
        if !k.isEmpty {
            khach = k
            if let d = try? JSONEncoder().encode(k) { Self.ghi(d, "khach.json") }
        } else { loi = true }
        if let d {
            doiThu = d.competitors ?? []
            if let e = try? JSONEncoder().encode(d) { Self.ghi(e, "doi-thu.json") }
        }
        await locNen()
        dangDungBanLuu = loi && nen != nil
        dangTai = false
        if nen == nil { thongBao = "Chưa tải được bản đồ — cần mạng cho lần mở đầu tiên." }
        phienBanDuLieu += 1
    }

    /// Nền ~3,5MB — chỉ tải lại khi máy chủ đổi (If-None-Match/ETag).
    private func taiNen() async -> Data? {
        var req = URLRequest(url: Self.nenURL)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let co = Self.doc("nen.geojson") != nil
        if co, let etag = UserDefaults.standard.string(forKey: "banDo.nen.etag") {
            req.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        guard let ketQua = try? await URLSession.shared.data(for: req), let http = ketQua.1 as? HTTPURLResponse else { return nil }
        let data = ketQua.0
        if http.statusCode == 304 { return Self.doc("nen.geojson") }
        guard http.statusCode == 200, !data.isEmpty else { return nil }
        if let etag = http.value(forHTTPHeaderField: "ETag") {
            UserDefaults.standard.set(etag, forKey: "banDo.nen.etag")
        }
        return data
    }

    /// Rỗng = lỗi/mất mạng → nil để giữ bản đã lưu máy.
    private func taiDoiThu() async -> MapDataResponse? {
        let ds = await APIClient.shared.getMapDoiThu()
        return ds.isEmpty ? nil : MapDataResponse(competitors: ds)
    }

    private func datTenDuong(_ data: Data) {
        tenDuong = data
        var map: [Int64: (ten: String, nguon: String)] = [:]
        var an: [Int64] = []
        var ve: [Int64: String] = [:]
        var hinh: [String: [[CLLocationCoordinate2D]]] = [:]
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for f in (obj["features"] as? [[String: Any]]) ?? [] {
                guard let p = f["properties"] as? [String: Any],
                      let w = (p["w"] as? NSNumber)?.int64Value else { continue }
                if p["g"] as? String == "ve" {
                    if let id = p["id"] as? String { ve[w] = id }
                    continue
                }
                if p["g"] as? String == "xoa" { continue }
                guard let n = p["n"] as? String else { continue }
                map[w] = (n, (p["g"] as? String) ?? "tu")
                if let g = f["geometry"] as? [String: Any], let cs = g["coordinates"] as? [[Double]] {
                    let line = cs.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) : nil }
                    if !line.isEmpty { hinh[n, default: []].append(line) }
                }
            }
            an = ((obj["an"] as? [NSNumber]) ?? []).map { $0.int64Value }
            wayXoa = Set(((obj["xoa"] as? [NSNumber]) ?? []).map { $0.int64Value })
        }
        tenTheoWay = map
        wayAnTenOsm = an
        duongVeTheoWay = ve
        hinhTheoTen = hinh
    }

    /// Các tên đường có khúc trong 2km quanh điểm, gần trước (tối đa 8).
    func tenGanNhat(_ c: CLLocationCoordinate2D) -> [TenDuongGan] {
        let kx = cos(c.latitude * .pi / 180) * 111_320, ky = 110_574.0
        func xy(_ q: CLLocationCoordinate2D) -> (Double, Double) { ((q.longitude - c.longitude) * kx, (q.latitude - c.latitude) * ky) }
        var ds: [TenDuongGan] = []
        for (ten, lines) in hinhTheoTen {
            var best = Double.infinity
            for line in lines {
                if line.count == 1 { let a = xy(line[0]); best = min(best, hypot(a.0, a.1)); continue }
                for i in 0..<(line.count - 1) {
                    let a = xy(line[i]), b = xy(line[i + 1])
                    let dx = b.0 - a.0, dy = b.1 - a.1
                    let len2 = dx * dx + dy * dy
                    let t = len2 == 0 ? 0 : max(0, min(1, -(a.0 * dx + a.1 * dy) / len2))
                    best = min(best, hypot(a.0 + t * dx, a.1 + t * dy))
                }
            }
            if best <= 2000 { ds.append(TenDuongGan(ten: ten, kc: best)) }
        }
        return Array(ds.sorted { $0.kc < $1.kc }.prefix(8))
    }

    func chonDuong(wayId: Int64, tenOsm: String?, tai diem: CLLocationCoordinate2D? = nil) {
        chonDuongKhongGoiY(wayId: wayId, tenOsm: tenOsm)
        if let diem { chon?.tenGan = tenGanNhat(diem) }
    }

    private func chonDuongKhongGoiY(wayId: Int64, tenOsm: String?) {
        if let t = tenTheoWay[wayId] {
            chon = DuongDangChon(wayId: wayId, ten: t.ten, nguon: t.nguon)
        } else if wayAnTenOsm.contains(wayId) {
            chon = DuongDangChon(wayId: wayId, ten: nil, nguon: nil)
        } else if let tenOsm, !tenOsm.isEmpty {
            chon = DuongDangChon(wayId: wayId, ten: tenOsm, nguon: "osm")
        } else {
            chon = DuongDangChon(wayId: wayId, ten: nil, nguon: nil)
        }
        chon?.duongVeId = duongVeTheoWay[wayId]
    }

    // MARK: Vẽ đường còn thiếu

    /// tuGoiY: vẽ tiếp từ gợi ý hẻm (điểm + tên có sẵn, sửa bằng ↶ / chạm thêm rồi lưu).
    func vaoVe(tuGoiY g: GoiYHemChon? = nil) {
        chon = nil
        goiYChon = nil
        thoatNhieuKhuc()
        huyTay()
        diemVe = g?.diem ?? []
        soDiemVe = diemVe.count
        tenVe = g?.ten
        cheDoVe = true
    }

    func huyVe() {
        diemVe = []
        soDiemVe = 0
        tenVe = nil
        cheDoVe = false
    }

    /// Lưu thẳng gợi ý hẻm thành đường vẽ + đặt tên luôn.
    @MainActor
    func luuGoiY(_ g: GoiYHemChon) async {
        goiYChon = nil
        let r = await APIClient.shared.luuDuongVeBanDo(LuuDuongVeBanDoRequest(
            id: nil, diem: g.diem.map { [$0.latitude, $0.longitude] }, ten: g.ten))
        thongBao = r.message ?? (r.success ? "Đã thêm đường." : "Lưu thất bại.")
        if r.success {
            TenDuongCache.shared.lamMoi()
            await taiLaiTen()
        }
    }

    func themDiemVe(_ c: CLLocationCoordinate2D) {
        diemVe.append(c)
        soDiemVe = diemVe.count
    }

    func boDiemVeCuoi() {
        guard !diemVe.isEmpty else { return }
        diemVe.removeLast()
        soDiemVe = diemVe.count
    }

    /// Thêm điểm tại chỗ đang đứng (đi dọc hẻm, mỗi đoạn cong bấm 1 lần).
    func themDiemVeTaiCho() {
        guard let vt = viTri.hienTai else {
            thongBao = viTri.biTuChoi ? "Chưa cho phép vị trí — bật trong Cài đặt." : "Đang lấy vị trí, thử lại sau vài giây."
            viTri.batDau()
            return
        }
        themDiemVe(vt.coordinate)
    }

    @MainActor
    func luuDuongVe() async {
        guard diemVe.count >= 2, !dangLuuVe else { return }
        dangLuuVe = true
        let coTen = tenVe != nil
        let r = await APIClient.shared.luuDuongVeBanDo(LuuDuongVeBanDoRequest(
            id: nil, diem: diemVe.map { [$0.latitude, $0.longitude] }, ten: tenVe))
        dangLuuVe = false
        thongBao = r.message ?? (r.success ? "Đã thêm đường." : "Lưu thất bại.")
        if r.success {
            if coTen { TenDuongCache.shared.lamMoi() }
            huyVe()
            await taiLaiTen()
        }
    }

    @MainActor
    func xoaDuongVe(_ c: DuongDangChon) async {
        guard let id = c.duongVeId else { return }
        let r = await APIClient.shared.xoaDuongVeBanDo(id: id)
        thongBao = r.message ?? (r.success ? "Đã xoá." : "Xoá thất bại.")
        chon = nil
        if r.success { await taiLaiTen() }
    }

    func boChon() { chon = nil }

    @MainActor
    func ganTen(_ c: DuongDangChon, tenDuongId: String?, ten: String?, khongTen: Bool) async {
        let r = await APIClient.shared.ganTenDuongOsm(GanTenDuongOsmRequest(
            wayId: c.wayId, noiDai: khongTen ? false : noiDaiKhiDatTen, tenDuongId: tenDuongId, ten: ten, khongTen: khongTen))
        thongBao = r.message ?? (r.success ? "Đã lưu." : "Lưu thất bại.")
        if r.success {
            if !khongTen { TenDuongCache.shared.lamMoi() }
            await taiLaiTen()
        }
        chon = nil
    }

    @MainActor
    func boGanTen(_ c: DuongDangChon) async {
        let r = await APIClient.shared.boGanTenDuongOsm(wayId: c.wayId)
        thongBao = r.message ?? (r.success ? "Đã xoá." : "Xoá thất bại.")
        if r.success { await taiLaiTen() }
        chon = nil
    }

    // MARK: Chọn nhiều khúc / khúc tại chỗ đứng

    func vaoNhieuKhuc() {
        chon = nil
        huyTay()
        khucChon = [:]
        soKhucChon = 0
        cheDoNhieuKhuc = true
    }

    func thoatNhieuKhuc() {
        khucChon = [:]
        soKhucChon = 0
        cheDoNhieuKhuc = false
    }

    func batTatKhuc(_ wayId: Int64, shape: MLNShape, tai diem: CLLocationCoordinate2D? = nil) {
        if khucChon.removeValue(forKey: wayId) == nil {
            khucChon[wayId] = shape
            if let diem { diemNhieuKhuc = diem }
        }
        soKhucChon = khucChon.count
    }

    /// Tên gần khúc vừa chọn ở chế độ "Nhiều khúc".
    var tenGanNhieuKhuc: [TenDuongGan] { diemNhieuKhuc.map { self.tenGanNhat($0) } ?? [] }

    func timKhucTaiCho() {
        guard let vt = viTri.hienTai else {
            thongBao = viTri.biTuChoi ? "Chưa cho phép vị trí — bật trong Cài đặt." : "Đang lấy vị trí, thử lại sau vài giây."
            viTri.batDau()
            return
        }
        yeuCauTimKhuc = vt.coordinate
        phienYeuCau += 1
    }

    @MainActor
    func ganTenNhieuKhuc(tenDuongId: String?, ten: String?) async {
        let ids = Array(khucChon.keys)
        guard let dau = ids.first else { return }
        let r = await APIClient.shared.ganTenDuongOsm(GanTenDuongOsmRequest(
            wayId: dau, noiDai: false, tenDuongId: tenDuongId, ten: ten, khongTen: false, wayIds: ids))
        thongBao = r.message ?? (r.success ? "Đã lưu." : "Lưu thất bại.")
        if r.success {
            TenDuongCache.shared.lamMoi()
            thoatNhieuKhuc()
            await taiLaiTen()
        }
    }

    // MARK: Địa danh

    @MainActor
    func luuDiaDanh(id: String?, ten: String, loai: String, soNha: String, tenDuong: String,
                    toaDo: CLLocationCoordinate2D) async {
        diaDanhNhap = nil
        let r = await APIClient.shared.luuDiaDanhBanDo(LuuDiaDanhBanDoRequest(
            id: id, ten: ten, loai: loai, lat: toaDo.latitude, long: toaDo.longitude, soNha: soNha, tenDuong: tenDuong))
        thongBao = r.message ?? (r.success ? "Đã lưu." : "Lưu thất bại.")
        if r.success { await taiLaiTen() }
    }

    @MainActor
    func xoaDiaDanh(_ id: String) async {
        diaDanhChon = nil
        let r = await APIClient.shared.xoaDiaDanhBanDo(id: id)
        thongBao = r.message ?? (r.success ? "Đã xoá." : "Xoá thất bại.")
        if r.success { await taiLaiTen() }
    }

    // MARK: Số nhà gán tay

    func nhapSoNha(tai toaDo: CLLocationCoordinate2D) {
        soNhaNhap = SoNhaNhap(id: nil, toaDo: toaDo, moTa: "Gán tại điểm vừa nhấn giữ trên bản đồ.")
    }

    @MainActor
    func luuSoNha(_ so: String) async {
        guard let n = soNhaNhap else { return }
        soNhaNhap = nil
        let s = so.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        let r = await APIClient.shared.luuSoNhaBanDo(LuuSoNhaBanDoRequest(
            id: n.id, so: s, lat: n.toaDo.latitude, long: n.toaDo.longitude))
        thongBao = r.message ?? (r.success ? "Đã lưu." : "Lưu thất bại.")
        if r.success { await taiLaiTen() }
    }

    @MainActor
    func xoaSoNha(_ id: String) async {
        soNhaChon = nil
        let r = await APIClient.shared.xoaSoNhaBanDo(id: id)
        thongBao = r.message ?? (r.success ? "Đã xoá." : "Xoá thất bại.")
        if r.success { await taiLaiTen() }
    }

    @MainActor
    private func taiLaiTen() async {
        if let t = await APIClient.shared.getBanDoTenDuongGeoJson() {
            datTenDuong(t)
            Self.ghi(t, "ten-duong.geojson")
            await locNen()
            phienBanDuLieu += 1
        }
    }

    // MARK: Xoá / tẩy đường sai

    /// Bỏ các khúc đã xoá khỏi nền (~5MB, parse ở luồng nền) — chỉ làm lại khi danh sách khúc xoá hoặc nền đổi.
    private var nenDaLoc: (nen: Data, xoa: Set<Int64>)?
    @MainActor
    private func locNen() async {
        guard let nen else { nenHienThi = nil; return }
        let xoa = wayXoa
        if xoa.isEmpty { nenHienThi = nil; nenDaLoc = nil; return }
        if let d = nenDaLoc, d.xoa == xoa, d.nen == nen { return }
        let loc = await Task.detached(priority: .userInitiated) { Self.boKhucXoa(nen, xoa) }.value
        nenHienThi = loc
        nenDaLoc = (nen, xoa)
    }

    private static func boKhucXoa(_ data: Data, _ xoa: Set<Int64>) -> Data? {
        guard var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let fs = obj["features"] as? [[String: Any]] else { return nil }
        obj["features"] = fs.filter { f in
            guard let w = ((f["properties"] as? [String: Any])?["w"] as? NSNumber)?.int64Value else { return true }
            return !xoa.contains(w)
        }
        return try? JSONSerialization.data(withJSONObject: obj)
    }

    func vaoTay() {
        chon = nil
        goiYChon = nil
        thoatNhieuKhuc()
        huyVe()
        netTay = []
        soNetTay = 0
        cheDoTay = true
    }

    func huyTay() {
        netTay = []
        soNetTay = 0
        cheDoTay = false
    }

    func boNetTayCuoi() {
        guard !netTay.isEmpty else { return }
        netTay.removeLast()
        soNetTay = netTay.count
    }

    /// Coordinator gọi khi nhấc ngón (nét ≥ 2 điểm mới tính).
    func xongNetTay() { soNetTay = netTay.count }

    @MainActor
    func luuTay() async {
        let net = netTay.filter { $0.count >= 2 }
        guard !net.isEmpty, !dangLuuTay else { return }
        dangLuuTay = true
        let r = await APIClient.shared.tayDuongBanDo(TayDuongBanDoRequest(
            net: net.map { $0.map { [$0.latitude, $0.longitude] } }, banKinhM: Self.banKinhTayM))
        dangLuuTay = false
        thongBao = r.message ?? (r.success ? "Đã xoá." : "Xoá thất bại.")
        if r.success {
            huyTay()
            await taiLaiTen()
        }
    }

    /// Cả khúc không phải đường thật (lô đất trống…).
    @MainActor
    func xoaCaKhuc(_ c: DuongDangChon) async {
        chon = nil
        let r = await APIClient.shared.tayDuongBanDo(TayDuongBanDoRequest(wayId: c.wayId))
        thongBao = r.message ?? (r.success ? "Đã xoá khúc." : "Xoá thất bại.")
        if r.success { await taiLaiTen() }
    }

    @MainActor
    func khoiPhucKhuc(_ k: KhucXoaChon) async {
        khucXoaChon = nil
        let r = await APIClient.shared.khoiPhucKhucBanDo(id: k.id)
        thongBao = r.message ?? (r.success ? "Đã khôi phục." : "Khôi phục thất bại.")
        if r.success { await taiLaiTen() }
    }
}

// MARK: - MapLibre

/// Bản đồ quán, chỉ xem 1 chỗ ghim (chấm đỏ) — dùng ở DiaChiGhimSheet. Dữ liệu nền/tên đường/địa danh dùng
/// chung bản đã lưu máy với màn Bản đồ khách hàng.
struct BanDoGhimView: View {
    @StateObject private var m: BanDoOfflineModel
    let veLai: Int

    init(toaDo: CLLocationCoordinate2D, veLai: Int) {
        let mo = BanDoOfflineModel()
        mo.chiXem = true
        mo.diemGhim = toaDo
        _m = StateObject(wrappedValue: mo)
        self.veLai = veLai
    }

    var body: some View {
        BanDoMapLibreView(m: m, chuKy: m.chuKy)
            .overlay { if m.dangTai { ProgressView() } }
            .task { await m.taiTatCa() }
            .onChange(of: veLai) { _ in m.phienVeGhim += 1 }
    }
}

private struct BanDoMapLibreView: UIViewRepresentable {
    @ObservedObject var m: BanDoOfflineModel
    /// Chỉ để SwiftUI gọi updateUIView khi bộ lọc/dữ liệu đổi.
    let chuKy: String

    func makeCoordinator() -> Coordinator { Coordinator(m: m) }

    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView(frame: .zero, styleURL: Self.styleURL())
        map.delegate = context.coordinator
        map.setCenter(m.diemGhim ?? storeCoordinate, zoomLevel: m.diemGhim == nil ? 14 : 17, animated: false)
        map.minimumZoomLevel = 10
        map.maximumZoomLevel = 19
        map.showsUserLocation = true
        if let g = m.diemGhim {
            let a = MLNPointAnnotation()
            a.coordinate = g
            map.addAnnotation(a)
        }
        if m.chiXem { return map }
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.cham(_:)))
        // Chạm đúp để phóng to không bị tính là chạm chọn đường.
        for g in map.gestureRecognizers ?? [] {
            if let t = g as? UITapGestureRecognizer, t.numberOfTapsRequired == 2 { tap.require(toFail: t) }
        }
        map.addGestureRecognizer(tap)
        // Nhấn giữ = gán số nhà tại điểm đó (không cần đứng tại nhà).
        let giu = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.nhanGiu(_:)))
        giu.minimumPressDuration = 0.5
        map.addGestureRecognizer(giu)
        // Tẩy: 1 ngón quét = tô phần cần xoá (chỉ bật ở chế độ Tẩy; lúc đó bản đồ kéo bằng 2 ngón).
        let tay = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.quetTay(_:)))
        tay.maximumNumberOfTouches = 1
        tay.isEnabled = false
        map.addGestureRecognizer(tay)
        context.coordinator.tayPan = tay
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        context.coordinator.m = m
        context.coordinator.capNhat(map)
    }

    /// Style viết sẵn ra file (nguồn để trống, nạp dữ liệu sau khi style load xong).
    static func styleURL() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ban-do-style-v3.json")
        try? styleJSON.data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        var m: BanDoOfflineModel
        private var styleSanSang = false
        private var phienBanDaNap = -1
        private var locDaApDung = ""
        weak var tayPan: UIPanGestureRecognizer?
        private var diemTayCuoi: CGPoint?
        private var phienVeGhimDaXuLy = 0

        init(m: BanDoOfflineModel) { self.m = m }

        /// Bật/tắt chế độ tẩy: cử chỉ quét 1 ngón ↔ kéo bản đồ cần 2 ngón.
        private func datCheDoTay(_ map: MLNMapView) {
            let bat = m.cheDoTay
            tayPan?.isEnabled = bat
            for g in map.gestureRecognizers ?? [] {
                guard let p = g as? UIPanGestureRecognizer, p !== tayPan, !(p is UIScreenEdgePanGestureRecognizer) else { continue }
                p.minimumNumberOfTouches = bat ? 2 : 1
            }
        }

        private func veNetTay(_ style: MLNStyle) {
            let shapes: [MLNShape & MLNFeature] = m.cheDoTay ? m.netTay.compactMap { net -> (MLNShape & MLNFeature)? in
                var ds = net.count == 1 ? [net[0], net[0]] : net
                guard !ds.isEmpty else { return nil }
                return MLNPolylineFeature(coordinates: &ds, count: UInt(ds.count))
            } : []
            (style.source(withIdentifier: "tay") as? MLNShapeSource)?.shape = MLNShapeCollectionFeature(shapes: shapes)
        }

        @objc func quetTay(_ g: UIPanGestureRecognizer) {
            guard m.cheDoTay, let map = g.view as? MLNMapView, let style = map.style else { return }
            let p = g.location(in: map)
            switch g.state {
            case .began:
                m.netTay.append([map.convert(p, toCoordinateFrom: map)])
                diemTayCuoi = p
            case .changed:
                if let c = diemTayCuoi, hypot(c.x - p.x, c.y - p.y) < 4 { return }
                diemTayCuoi = p
                if m.netTay.isEmpty { m.netTay.append([]) }
                m.netTay[m.netTay.count - 1].append(map.convert(p, toCoordinateFrom: map))
            default:
                diemTayCuoi = nil
                m.xongNetTay()
            }
            veNetTay(style)
        }

        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            // Biểu tượng địa danh: vòng màu + SF Symbol trắng, tên ảnh "dd-<loai>" (style dùng ["concat", "dd-", l]).
            for l in LoaiDiaDanh.tatCaMa {
                style.setImage(LoaiDiaDanh.bieuTuong(l), forName: "dd-\(l)")
            }
            styleSanSang = true
            phienBanDaNap = -1
            locDaApDung = ""
            capNhat(mapView)
        }

        func capNhat(_ map: MLNMapView) {
            guard styleSanSang, let style = map.style else { return }

            if phienBanDaNap != m.phienBanDuLieu {
                phienBanDaNap = m.phienBanDuLieu
                datShape(style, "nen", m.nenHienThi ?? m.nen)
                datShape(style, "ten", m.tenDuong)
                // Tên OSM giờ do backend trả (g = "nhan-osm", đã bỏ khúc gán tay) — không lọc "an" ở đây nữa.
                (style.source(withIdentifier: "quan") as? MLNShapeSource)?.shape = {
                    let f = MLNPointFeature()
                    f.coordinate = storeCoordinate
                    f.attributes = ["n": "Quán"]
                    return f
                }()
                locDaApDung = ""
            }

            let loc = m.chuKy
            guard loc != locDaApDung else { return }
            locDaApDung = loc

            let quan = CLLocation(latitude: storeCoordinate.latitude, longitude: storeCoordinate.longitude)
            let r = m.banKinhKm * 1000
            func ngoaiBanKinh(_ lat: Double, _ lng: Double) -> Bool {
                !m.anBanKinh || CLLocation(latitude: lat, longitude: lng).distance(from: quan) >= r
            }

            // Khách cùng toạ độ (≈1m, vd 2 người cùng nhà) gom 1 chấm: to hơn + số người; nhãn "Tên +N".
            var nhom: [String: [MapCustomerDto]] = [:]
            var thuTu: [String] = []
            for k in m.khach where (k.seasonal ? m.hienMuaVu : m.hienDiaPhuong) && ngoaiBanKinh(k.lat, k.long) {
                let khoa = String(format: "%.5f,%.5f", k.lat, k.long)
                if nhom[khoa] == nil { thuTu.append(khoa) }
                nhom[khoa, default: []].append(k)
            }
            for (khoa, ds) in nhom {
                nhom[khoa] = ds.sorted { ($0.muaGanNhat ?? "") > ($1.muaGanNhat ?? "") }
            }
            m.nhomKhach = nhom
            let khach: [MLNShape & MLNFeature] = thuTu.compactMap { khoa -> (MLNShape & MLNFeature)? in
                guard let ds = nhom[khoa], let dau = ds.first else { return nil }
                let f = MLNPointFeature()
                f.coordinate = CLLocationCoordinate2D(latitude: dau.lat, longitude: dau.long)
                var nhan = KhachTrenBanDo.tenNgan(dau)
                if ds.count > 1 { nhan += " +\(ds.count - 1)" }
                f.attributes = ["s": ds.allSatisfy(\.seasonal) ? 1 : 0, "c": ds.count, "k": khoa, "n": nhan]
                return f
            }
            (style.source(withIdentifier: "khach") as? MLNShapeSource)?.shape = MLNShapeCollectionFeature(shapes: khach)

            let doiThu: [MLNShape & MLNFeature] = m.hienDoiThu ? m.doiThu.compactMap { d -> (MLNShape & MLNFeature)? in
                guard ngoaiBanKinh(d.lat, d.lon) else { return nil }
                let f = MLNPointFeature()
                f.coordinate = CLLocationCoordinate2D(latitude: d.lat, longitude: d.lon)
                f.attributes = ["n": d.soNha.map { "\(d.name)\nSố \($0)" } ?? d.name]
                return f
            } : []
            (style.source(withIdentifier: "doithu") as? MLNShapeSource)?.shape = MLNShapeCollectionFeature(shapes: doiThu)

            for id in ["duong-mau", "ten-diem", "ten-diem-tay", "ten-khu", "so-nha", "goi-y", "goi-y-ten"] {
                style.layer(withIdentifier: id)?.isVisible = m.hienTenDuong
            }
            for id in ["dd-osm", "dd-tay"] {
                style.layer(withIdentifier: id)?.isVisible = m.hienDiaDanh
            }
            style.layer(withIdentifier: "khuc-xoa")?.isVisible = m.hienTenDuong || m.cheDoTay
            datCheDoTay(map)
            veNetTay(style)
            if m.cheDoNhieuKhuc {
                (style.source(withIdentifier: "chon") as? MLNShapeSource)?.shape =
                    MLNShapeCollection(shapes: Array(m.khucChon.values))
            } else if m.chon == nil {
                (style.source(withIdentifier: "chon") as? MLNShapeSource)?.shape = MLNShapeCollectionFeature(shapes: [])
            }

            // Nét đang vẽ (chưa lưu): đường nối các điểm + chấm từng điểm.
            var nhap: [MLNShape & MLNFeature] = []
            if m.cheDoVe {
                var ds = m.diemVe
                if ds.count >= 2 { nhap.append(MLNPolylineFeature(coordinates: &ds, count: UInt(ds.count))) }
                for c in m.diemVe {
                    let p = MLNPointFeature()
                    p.coordinate = c
                    nhap.append(p)
                }
            }
            (style.source(withIdentifier: "venhap") as? MLNShapeSource)?.shape = MLNShapeCollectionFeature(shapes: nhap)

            if m.phienVeGhim != phienVeGhimDaXuLy, let g = m.diemGhim {
                phienVeGhimDaXuLy = m.phienVeGhim
                map.setCenter(g, zoomLevel: 17, animated: true)
            }

            if let toaDo = m.yeuCauTimKhuc {
                m.yeuCauTimKhuc = nil
                timKhucGanNhat(map, toaDo)
            }
        }

        /// Khúc đường (1 đoạn OSM, giữa 2 ngã giao) gần vị trí đang đứng nhất: đưa bản đồ về đó rồi chọn khúc.
        private func timKhucGanNhat(_ map: MLNMapView, _ toaDo: CLLocationCoordinate2D) {
            map.setCenter(toaDo, zoomLevel: max(map.zoomLevel, 17), animated: false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, weak map] in
                guard let self, let map else { return }
                let p = map.convert(toaDo, toPointTo: map)
                let vung = CGRect(x: p.x - 90, y: p.y - 90, width: 180, height: 180)
                let ds = map.visibleFeatures(in: vung, styleLayerIdentifiers: Self.lopDuong)
                var tot: (f: MLNFeature, d: Double)?
                for f in ds {
                    guard f.attribute(forKey: "w") != nil, let line = f as? MLNPolyline else { continue }
                    let d = Self.khoangCachToiDuong(toaDo, line)
                    if tot == nil || d < tot!.d { tot = (f, d) }
                }
                guard let tot, tot.d < 60, let w = (tot.f.attribute(forKey: "w") as? NSNumber)?.int64Value else {
                    self.m.thongBao = "Không thấy khúc đường nào trong 60m quanh bạn."
                    return
                }
                if self.m.cheDoNhieuKhuc, let shape = tot.f as? MLNShape {
                    if self.m.khucChon[w] == nil { self.m.batTatKhuc(w, shape: shape, tai: toaDo) }
                    return
                }
                self.m.chonDuong(wayId: w, tenOsm: tot.f.attribute(forKey: "n") as? String, tai: toaDo)
                if let shape = tot.f as? MLNShape, let style = map.style {
                    (style.source(withIdentifier: "chon") as? MLNShapeSource)?.shape = shape
                }
            }
        }

        /// Lớp chạm chọn được khúc: đường OSM + đường nhân viên tự vẽ.
        static let lopDuong: Set<String> = ["duong", "duong-ve"]

        /// Khoảng cách (m) từ 1 điểm tới đường gấp khúc (xấp xỉ phẳng — đủ cho vài chục mét).
        static func khoangCachToiDuong(_ c: CLLocationCoordinate2D, _ line: MLNPolyline) -> Double {
            let n = Int(line.pointCount)
            guard n > 0 else { return .infinity }
            var pts = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: n)
            line.getCoordinates(&pts, range: NSRange(location: 0, length: n))
            let kx = cos(c.latitude * .pi / 180) * 111_320, ky = 110_574.0
            func xy(_ q: CLLocationCoordinate2D) -> (Double, Double) { ((q.longitude - c.longitude) * kx, (q.latitude - c.latitude) * ky) }
            if n == 1 { let a = xy(pts[0]); return hypot(a.0, a.1) }
            var best = Double.infinity
            for i in 0..<(n - 1) {
                let a = xy(pts[i]), b = xy(pts[i + 1])
                let dx = b.0 - a.0, dy = b.1 - a.1
                let len2 = dx * dx + dy * dy
                let t = len2 == 0 ? 0 : max(0, min(1, -(a.0 * dx + a.1 * dy) / len2))
                best = min(best, hypot(a.0 + t * dx, a.1 + t * dy))
            }
            return best
        }

        @objc func nhanGiu(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let map = g.view as? MLNMapView, !m.cheDoNhieuKhuc, !m.cheDoVe, !m.cheDoTay else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            m.nhanGiuTai = NhanGiuTai(toaDo: map.convert(g.location(in: map), toCoordinateFrom: map))
        }

        private func datShape(_ style: MLNStyle, _ id: String, _ data: Data?) {
            guard let src = style.source(withIdentifier: id) as? MLNShapeSource else { return }
            if let data, let shape = try? MLNShape(data: data, encoding: String.Encoding.utf8.rawValue) {
                src.shape = shape
            }
        }

        @objc func cham(_ g: UITapGestureRecognizer) {
            guard g.state == .ended, let map = g.view as? MLNMapView else { return }
            let p = g.location(in: map)
            // Đang vẽ đường: mỗi chạm = 1 điểm.
            if m.cheDoVe {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                m.themDiemVe(map.convert(p, toCoordinateFrom: map))
                return
            }
            let vung = CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)
            // Khúc đã xoá (nét đứt đỏ) dưới chỗ chạm → khôi phục. Hình lưu là CẢ khúc cũ nên nằm trùng phần còn lại
            // sau khi tẩy → chỉ nhận khi chỗ chạm không có đường nào (02/12: chạm phần còn lại để đặt tên lại mở
            // nhầm hộp khôi phục). Đang tẩy thì chỉ nhận chạm này.
            let khucXoaId = m.cheDoNhieuKhuc ? nil
                : map.visibleFeatures(in: vung, styleLayerIdentifiers: ["khuc-xoa"]).first?.attribute(forKey: "id") as? String
            let coDuong = map.visibleFeatures(in: vung, styleLayerIdentifiers: Self.lopDuong)
                .contains { $0.attribute(forKey: "w") != nil }
            if let khucXoaId, m.cheDoTay || !coDuong {
                m.khucXoaChon = KhucXoaChon(id: khucXoaId)
                return
            }
            if m.cheDoTay { return }
            // Chạm địa danh gán tay → sửa/xoá (địa danh OSM thì không sửa được, bỏ qua).
            if !m.cheDoNhieuKhuc,
               let dd = map.visibleFeatures(in: vung, styleLayerIdentifiers: ["dd-tay"]).first,
               let id = dd.attribute(forKey: "id") as? String {
                m.diaDanhChon = DiaDanhDaChon(id: id, ten: (dd.attribute(forKey: "n") as? String) ?? "",
                                              loai: (dd.attribute(forKey: "l") as? String) ?? "khac", toaDo: dd.coordinate,
                                              soNha: (dd.attribute(forKey: "sn") as? String) ?? "",
                                              tenDuong: (dd.attribute(forKey: "td") as? String) ?? "")
                return
            }
            // Chạm chấm khách → thẻ khách (nhiều người cùng chỗ → danh sách). Gần chạm nhất thắng.
            if !m.cheDoNhieuKhuc {
                let ds = map.visibleFeatures(in: vung, styleLayerIdentifiers: ["khach"])
                let gan = ds.min { a, b in
                    let pa = map.convert(a.coordinate, toPointTo: map), pb = map.convert(b.coordinate, toPointTo: map)
                    return hypot(pa.x - p.x, pa.y - p.y) < hypot(pb.x - p.x, pb.y - p.y)
                }
                if let gan, let khoa = gan.attribute(forKey: "k") as? String, let nhom = m.nhomKhach[khoa] {
                    m.nhomKhachChon = NhomKhachChon(id: khoa, ds: nhom)
                    return
                }
            }
            // Chạm số nhà gán tay → sửa/xoá.
            if !m.cheDoNhieuKhuc,
               let sn = map.visibleFeatures(in: vung, styleLayerIdentifiers: ["so-nha"])
                .first(where: { $0.attribute(forKey: "id") != nil }),
               let id = sn.attribute(forKey: "id") as? String {
                m.soNhaChon = SoNhaDaChon(id: id, so: (sn.attribute(forKey: "n") as? String) ?? "", toaDo: sn.coordinate)
                return
            }
            // Chạm gợi ý hẻm (nét đứt cam) → lưu / sửa rồi lưu.
            if !m.cheDoNhieuKhuc,
               let gy = map.visibleFeatures(in: vung, styleLayerIdentifiers: ["goi-y"]).first,
               let line = gy as? MLNPolyline, line.pointCount >= 2 {
                var pts = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: Int(line.pointCount))
                line.getCoordinates(&pts, range: NSRange(location: 0, length: pts.count))
                m.goiYChon = GoiYHemChon(ten: (gy.attribute(forKey: "n") as? String) ?? "Hẻm",
                                         soNha: (gy.attribute(forKey: "sl") as? NSNumber)?.intValue ?? 0,
                                         diem: pts)
                return
            }
            let fs = map.visibleFeatures(in: vung, styleLayerIdentifiers: Self.lopDuong)
            guard let f = fs.first(where: { $0.attribute(forKey: "w") != nil }),
                  let w = (f.attribute(forKey: "w") as? NSNumber)?.int64Value else {
                if !m.cheDoNhieuKhuc { m.boChon() }
                return
            }
            let diemCham = map.convert(p, toCoordinateFrom: map)
            if m.cheDoNhieuKhuc {
                if let shape = f as? MLNShape { m.batTatKhuc(w, shape: shape, tai: diemCham) }
                return
            }
            m.chonDuong(wayId: w, tenOsm: f.attribute(forKey: "n") as? String, tai: diemCham)
            if let shape = f as? MLNShape, let style = map.style {
                (style.source(withIdentifier: "chon") as? MLNShapeSource)?.shape = shape
            }
        }
    }
}

// MARK: - Style

/// Màu/độ rộng đường theo cấp OSM (c = highway). Tên OSM (ít) + tên quán (lớp "ten": g = tu|tay, điểm g = khu,
/// g = sn là SỐ NHÀ). Tên địa điểm OSM (đa số "QT …" = quầy thuốc) KHÔNG hiện — user chỉ cần số nhà (12/11/2026).
/// Riêng ĐỊA DANH LỚN (18/11): nền k = "dd" (OSM: cây xăng, trường, chợ…) + lớp tên g = "dd" (nhân viên gán tay:
/// công an, UBND, chuỗi Bách Hoá Xanh/TGDĐ/Long Châu…) — biểu tượng "dd-<loại>" vẽ ở LoaiDiaDanh.bieuTuong.
/// Khách: chấm gom theo toạ độ (c = số người), số người hiện từ zoom 15, tên từ zoom 17 (ưu tiên thấp nhất).
private let styleJSON = #"""
{
  "version": 8,
  "name": "denn-ban-do",
  "glyphs": "https://api.denncoffee.com/ban-do/fonts/{fontstack}/{range}.pbf",
  "sources": {
    "nen": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []},
            "attribution": "© OpenStreetMap contributors"},
    "ten": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "chon": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "venhap": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "tay": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "khach": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "doithu": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}},
    "quan": {"type": "geojson", "data": {"type": "FeatureCollection", "features": []}}
  },
  "layers": [
    {"id": "nen-mau", "type": "background", "paint": {"background-color": "#F2EFE9"}},
    {"id": "vung", "type": "fill", "source": "nen", "filter": ["==", ["get", "k"], "landuse"],
     "paint": {"fill-color": ["match", ["get", "c"], ["forest", "wood"], "#DCE9CF", "residential", "#E9E5DC", "#ECEAD8"], "fill-opacity": 0.7}},
    {"id": "nuoc", "type": "fill", "source": "nen", "filter": ["==", ["get", "k"], "water"],
     "paint": {"fill-color": "#AAD3DF"}},
    {"id": "song", "type": "line", "source": "nen", "filter": ["==", ["get", "k"], "waterway"],
     "paint": {"line-color": "#AAD3DF", "line-width": ["interpolate", ["linear"], ["zoom"], 12, 1, 17, 3]}},
    {"id": "khuc-xoa", "type": "line", "source": "ten", "minzoom": 13, "filter": ["==", ["get", "g"], "xoa"],
     "layout": {"line-cap": "butt", "line-join": "round"},
     "paint": {"line-color": "#E53935", "line-opacity": 0.55, "line-dasharray": [2, 2],
               "line-width": ["interpolate", ["linear"], ["zoom"], 13, 1.2, 18, 3.5]}},
    {"id": "duong-vien", "type": "line", "source": "nen",
     "filter": ["all", ["==", ["get", "k"], "road"], ["!", ["in", ["get", "c"], ["literal", ["track", "path", "footway", "steps", "cycleway", "bridleway"]]]]],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#D6CEC0",
               "line-width": ["interpolate", ["exponential", 1.6], ["zoom"],
                 12, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 3.5, ["secondary", "tertiary"], 2.5, 1.2],
                 18, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 26, ["secondary", "tertiary"], 22, 16]]}},
    {"id": "duong-ve-vien", "type": "line", "source": "ten", "filter": ["==", ["get", "g"], "ve"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#D6CEC0", "line-width": ["interpolate", ["exponential", 1.6], ["zoom"], 12, 1.2, 18, 16]}},
    {"id": "duong", "type": "line", "source": "nen", "filter": ["==", ["get", "k"], "road"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": ["match", ["get", "c"],
                 ["motorway", "motorway_link"], "#E892A2",
                 ["trunk", "trunk_link", "primary", "primary_link"], "#FCD6A4",
                 ["secondary", "secondary_link"], "#F7FABF",
                 ["track", "path", "footway", "steps", "cycleway", "bridleway"], "#B9A68C",
                 "#FFFFFF"],
               "line-width": ["interpolate", ["exponential", 1.6], ["zoom"],
                 12, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 2.5, ["secondary", "tertiary"], 1.8, ["track", "path", "footway"], 0.6, 0.8],
                 18, ["match", ["get", "c"], ["motorway", "trunk", "primary"], 22, ["secondary", "tertiary"], 18, ["track", "path", "footway"], 3, 13]]}},
    {"id": "duong-ve", "type": "line", "source": "ten", "filter": ["==", ["get", "g"], "ve"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#FFFFFF", "line-width": ["interpolate", ["exponential", 1.6], ["zoom"], 12, 0.8, 18, 13]}},
    {"id": "duong-mau", "type": "line", "source": "ten",
     "filter": ["all", ["has", "m"], ["in", ["get", "g"], ["literal", ["tay", "tu", "mau-osm"]]]],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": ["get", "m"], "line-opacity": ["match", ["get", "g"], "tu", 0.45, 0.8],
               "line-width": ["interpolate", ["exponential", 1.6], ["zoom"], 12, 1.6, 18, 9]}},
    {"id": "goi-y", "type": "line", "source": "ten", "minzoom": 14, "filter": ["==", ["get", "g"], "gy"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#F08A00", "line-opacity": 0.85, "line-dasharray": [1.5, 1.2],
               "line-width": ["interpolate", ["linear"], ["zoom"], 14, 2, 18, 6]}},
    {"id": "goi-y-ten", "type": "symbol", "source": "ten", "minzoom": 15, "filter": ["==", ["get", "g"], "gy"],
     "layout": {"symbol-placement": "line", "text-field": ["concat", ["get", "n"], " ?"], "text-font": ["Noto Sans Italic"],
                "text-size": 11, "text-max-angle": 30, "symbol-spacing": 300},
     "paint": {"text-color": "#B86A00", "text-halo-color": "#FFFFFF", "text-halo-width": 1.6}},
    {"id": "ve-nhap", "type": "line", "source": "venhap", "filter": ["==", ["geometry-type"], "LineString"],
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#1B6B5F", "line-width": 4, "line-dasharray": [2, 1]}},
    {"id": "ve-nhap-diem", "type": "circle", "source": "venhap", "filter": ["==", ["geometry-type"], "Point"],
     "paint": {"circle-color": "#1B6B5F", "circle-radius": 5, "circle-stroke-color": "#FFFFFF", "circle-stroke-width": 2}},
    {"id": "tay-net", "type": "line", "source": "tay",
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#E53935", "line-opacity": 0.4,
               "line-width": ["interpolate", ["exponential", 2], ["zoom"], 10, 0.268, 20, 274.6]}},
    {"id": "duong-chon", "type": "line", "source": "chon",
     "layout": {"line-cap": "round", "line-join": "round"},
     "paint": {"line-color": "#E53935", "line-opacity": 0.55,
               "line-width": ["interpolate", ["exponential", 1.6], ["zoom"], 12, 4, 18, 22]}},
    {"id": "khach", "type": "circle", "source": "khach",
     "paint": {"circle-color": ["match", ["get", "s"], 1, "#F08A00", "#1E4E8C"], "circle-opacity": 0.6,
               "circle-radius": ["interpolate", ["linear"], ["zoom"],
                 11, ["case", [">", ["get", "c"], 1], 3.5, 2.5],
                 16, ["case", [">", ["get", "c"], 1], 8, 5]]}},
    {"id": "khach-so", "type": "symbol", "source": "khach", "minzoom": 15, "filter": [">", ["get", "c"], 1],
     "layout": {"text-field": ["to-string", ["get", "c"]], "text-font": ["Noto Sans Bold"], "text-size": 10,
                "text-allow-overlap": true, "text-ignore-placement": true},
     "paint": {"text-color": "#FFFFFF"}},
    {"id": "khach-ten", "type": "symbol", "source": "khach", "minzoom": 17,
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Regular"], "text-size": 10.5,
                "text-offset": [0, 0.8], "text-anchor": "top", "text-max-width": 8},
     "paint": {"text-color": ["match", ["get", "s"], 1, "#B86A00", "#1E4E8C"],
               "text-halo-color": "#FFFFFF", "text-halo-width": 1.4}},
    {"id": "ten-khu", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["==", ["get", "g"], "khu"],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Italic"], "text-size": 12},
     "paint": {"text-color": "#6B5B8A", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dia-danh", "type": "symbol", "source": "nen", "filter": ["==", ["get", "k"], "place"],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Italic"],
                "text-size": ["match", ["get", "c"], "town", 15, ["village", "suburb"], 13, 11]},
     "paint": {"text-color": "#6B5B8A", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "so-nha", "type": "symbol", "source": "ten", "minzoom": 15.5, "filter": ["==", ["get", "g"], "sn"],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Regular"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 15.5, 9, 18, 12]},
     "paint": {"text-color": ["case", ["has", "t"], "#1B6B5F", "#8A6A3A"], "text-halo-color": "#FFFFFF", "text-halo-width": 1.4}},
    {"id": "ten-diem", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["in", ["get", "g"], ["literal", ["nhand-tu", "nhand-osm"]]],
     "layout": {"text-field": ["case", ["==", ["get", "g"], "nhand-tu"], ["concat", ["get", "n"], " ?"], ["get", "n"]],
                "text-font": ["Noto Sans Regular"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 6.5, 14, 8, 16, 9.5, 18, 12],
                "text-rotate": ["get", "r"], "text-rotation-alignment": "map", "text-allow-overlap": true},
     "paint": {"text-color": ["coalesce", ["get", "m"], ["match", ["get", "g"], "nhand-osm", "#555555", "#9A9A9A"]],
               "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "ten-diem-tay", "type": "symbol", "source": "ten", "minzoom": 12,
     "filter": ["==", ["get", "g"], "nhand-tay"],
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Bold"],
                "text-size": ["interpolate", ["linear"], ["zoom"], 12, 6.5, 14, 8, 16, 9.5, 18, 12],
                "text-rotate": ["get", "r"], "text-rotation-alignment": "map", "text-allow-overlap": true},
     "paint": {"text-color": ["coalesce", ["get", "m"], "#1B6B5F"], "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dd-osm", "type": "symbol", "source": "nen", "minzoom": 12.5, "filter": ["==", ["get", "k"], "dd"],
     "layout": {"icon-image": ["concat", "dd-", ["get", "l"]], "icon-size": ["interpolate", ["linear"], ["zoom"], 12.5, 0.7, 16, 1],
                "text-field": ["step", ["zoom"], "", 14.5, ["get", "n"]], "text-font": ["Noto Sans Regular"], "text-size": 10.5,
                "text-offset": [0, 1.25], "text-anchor": "top", "text-max-width": 9, "text-optional": true},
     "paint": {"text-color": "#3F3F46", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "dd-tay", "type": "symbol", "source": "ten", "minzoom": 12.5, "filter": ["==", ["get", "g"], "dd"],
     "layout": {"icon-image": ["concat", "dd-", ["get", "l"]], "icon-size": ["interpolate", ["linear"], ["zoom"], 12.5, 0.7, 16, 1],
                "text-field": ["step", ["zoom"], "", 14.5, ["get", "n"], 17, ["format", ["get", "n"], {}, ["case", ["has", "dc"], ["concat", "\n", ["get", "dc"]], ""], {"font-scale": 0.85, "text-font": ["literal", ["Noto Sans Regular"]]}]], "text-font": ["Noto Sans Bold"], "text-size": 10.5,
                "text-offset": [0, 1.25], "text-anchor": "top", "text-max-width": 9, "text-optional": true},
     "paint": {"text-color": "#27272A", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "doithu", "type": "circle", "source": "doithu",
     "paint": {"circle-color": "#B03030", "circle-radius": 6, "circle-stroke-color": "#FFFFFF", "circle-stroke-width": 1.5}},
    {"id": "doithu-ten", "type": "symbol", "source": "doithu", "minzoom": 14,
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Bold"], "text-size": 11,
                "text-offset": [0, 1.1], "text-anchor": "top", "text-optional": true},
     "paint": {"text-color": "#B03030", "text-halo-color": "#FFFFFF", "text-halo-width": 1.5}},
    {"id": "quan", "type": "circle", "source": "quan",
     "paint": {"circle-color": "#1E4E8C", "circle-radius": 9, "circle-stroke-color": "#FFFFFF", "circle-stroke-width": 2.5}},
    {"id": "quan-ten", "type": "symbol", "source": "quan",
     "layout": {"text-field": ["get", "n"], "text-font": ["Noto Sans Bold"], "text-size": 12,
                "text-offset": [0, 1.3], "text-anchor": "top", "text-allow-overlap": true},
     "paint": {"text-color": "#1E4E8C", "text-halo-color": "#FFFFFF", "text-halo-width": 1.8}}
  ]
}
"""#

/// Lấy GPS MỘT lần cho việc lưu chỗ giao của khách: chờ tới khi sai số ≤ 25 m (tối đa 12 giây),
/// hết giờ thì nhận điểm tốt nhất nếu ≤ 60 m, còn kém hơn thì báo lỗi — tránh lưu vị trí lệch nhà bên.
@MainActor
final class ViTriMotLan: NSObject, CLLocationManagerDelegate {
    private let ql = CLLocationManager()
    private var tot: CLLocation?
    private var cho: CheckedContinuation<(viTri: CLLocation?, loi: String?), Never>?

    func lay() async -> (viTri: CLLocation?, loi: String?) {
        await withCheckedContinuation { c in
            cho = c
            ql.delegate = self
            ql.desiredAccuracy = kCLLocationAccuracyBest
            switch ql.authorizationStatus {
            case .denied, .restricted:
                xong(nil, "Chưa cho phép vị trí — bật trong Cài đặt > ĐENN > Vị trí.")
                return
            case .notDetermined: ql.requestWhenInUseAuthorization()
            default: break
            }
            ql.startUpdatingLocation()
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 12_000_000_000)
                guard let self else { return }
                if let t = self.tot, t.horizontalAccuracy <= 60 { self.xong(t, nil) }
                else {
                    let ss = self.tot.map { " (đang ±\(Int($0.horizontalAccuracy)) m)" } ?? ""
                    self.xong(nil, "GPS chưa đủ chính xác\(ss) — ra chỗ thoáng rồi thử lại.")
                }
            }
        }
    }

    private func xong(_ l: CLLocation?, _ loi: String?) {
        ql.stopUpdatingLocation()
        guard let c = cho else { return }
        cho = nil
        c.resume(returning: (l, loi))
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            for l in locations where l.horizontalAccuracy >= 0 && abs(l.timestamp.timeIntervalSinceNow) < 15 {
                if self.tot == nil || l.horizontalAccuracy < self.tot!.horizontalAccuracy { self.tot = l }
            }
            if let t = self.tot, t.horizontalAccuracy <= 25 { self.xong(t, nil) }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .denied, .restricted: self.xong(nil, "Chưa cho phép vị trí — bật trong Cài đặt > ĐENN > Vị trí.")
            case .authorizedWhenInUse, .authorizedAlways: self.ql.startUpdatingLocation()
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
