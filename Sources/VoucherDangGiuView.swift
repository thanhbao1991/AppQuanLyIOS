import SwiftUI

/// Khách đang giữ voucher tháng + voucher Top còn dùng được (Trợ lý ảo › Chi Phí, dưới Tính lương; chủ quán 02/01/2027: "sắp xếp theo tổng số tiền hai
/// voucher đó cộng lại lên đầu, 2 voucher là hai dòng"). Chỉ xem; lọc, xếp thứ tự và tên voucher do máy chủ làm sẵn.
/// GET api/Voucher/dang-giu.
struct VoucherDangGiuView: View {
    @State private var duLieu: VoucherDangGiuDto?
    @State private var hasLoaded = false
    @State private var loi: String?

    var body: some View {
        Group {
            if hasLoaded {
                VoucherDangGiuDanhSach(duLieu: duLieu, loi: loi) { await load() }
            } else {
                fullScreenLoading()
            }
        }
        .navigationTitle("Khách đang giữ voucher")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.brandGradient, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task { await load() }
    }

    private func load() async {
        switch await APIClient.shared.getVoucherDangGiu() {
        case .success(let moi):
            duLieu = moi
            loi = nil
        case .failure(let l):
            loi = l.cau
        }
        hasLoaded = true
    }
}

/// Phần danh sách tách riêng khỏi chỗ tải dữ liệu.
struct VoucherDangGiuDanhSach: View {
    let duLieu: VoucherDangGiuDto?
    let loi: String?
    let taiLai: () async -> Void

    var body: some View {
        List {
            if let loi {
                ThongKeLoadErrorBanner(text: loi) { Task { await taiLai() } }
                    .listRowSeparator(.hidden)
            }
            if let d = duLieu {
                Section {
                    HStack {
                        Text("\(d.soKhach) khách").font(.headline)
                        Spacer()
                        Text(HoaDonFormatting.money(d.tongTien)).font(.headline).foregroundColor(.brandPrimary)
                    }
                } footer: {
                    if let han = d.hanNgan { Text("Dùng đến hết \(han)") }
                }
                Section {
                    if d.khachs.isEmpty {
                        Text("Không còn khách nào giữ voucher").foregroundColor(.textMuted)
                    }
                    ForEach(d.khachs) { khach in dongKhach(khach) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.appNen)
        .softScrollEdgeTop()
        .refreshable { await taiLai() }
    }

    private func dongKhach(_ k: VoucherDangGiuKhachDto) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(k.ten).font(.subheadline.bold())
                Spacer()
                Text(HoaDonFormatting.money(k.tongTien)).font(.subheadline.bold()).foregroundColor(.brandPrimary)
            }
            if let sdt = k.soDienThoai, !sdt.isEmpty, sdt != k.ten {
                Text(sdt).font(.caption).foregroundColor(.textMuted)
            }
            ForEach(Array(k.vouchers.enumerated()), id: \.offset) { _, v in
                HStack(alignment: .firstTextBaseline) {
                    Text(v.ten)
                    Spacer()
                    Text(HoaDonFormatting.money(v.soTien))
                }
                .font(.footnote)
                .foregroundColor(.textMuted)
            }
        }
        .padding(.vertical, 2)
    }
}
