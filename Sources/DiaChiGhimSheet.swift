import SwiftUI
import MapKit
import CoreLocation

/// Địa chỉ đã ghim toạ độ — mở từ dòng địa chỉ ở chi tiết đơn (20/12/2026).
struct DiaChiGhim: Identifiable {
    let id = UUID()
    let diaChi: String
    let khachHangId: String
    let toaDo: CLLocationCoordinate2D
}

/// Chỗ đã ghim của địa chỉ khách trên BẢN ĐỒ QUÁN 7,5 km giống app khách (BanDoQuanKhach.swift — chủ quán 20/12/2026,
/// thay Apple Map rồi thay bản 15 km); chỉ đường thì mở Apple Maps / Google Maps; hoặc ghim lại.
struct DiaChiGhimSheet: View {
    let ghim: DiaChiGhim
    let onGhimLai: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var veLai = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BanDoQuanMapView(ghim: ghim.toaDo, yeuCauCanGiua: veLai)
                    .task { await BanDoQuanDuLieu.shared.napNeuCan() }

                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "mappin.circle.fill").foregroundColor(.brandPrimary)
                        Text(ghim.diaChi).font(.headline)
                        Spacer()
                        Button {
                            veLai += 1
                        } label: {
                            Image(systemName: "scope")
                        }
                    }
                    HStack(spacing: 10) {
                        Button { moAppleMaps() } label: {
                            Label("Apple Maps", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.brandPrimary)

                        Button { moGoogleMaps() } label: {
                            Label("Google Maps", systemImage: "map")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.brandPrimary)
                    }
                    Button {
                        onGhimLai()
                    } label: {
                        Label("Ghim lại tại vị trí máy", systemImage: "location.fill")
                            .font(.subheadline)
                    }
                    .tint(.textMuted)
                }
                .padding()
                .background(Color.appNen)
            }
            .navigationTitle("Chỗ giao đã ghim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private func moAppleMaps() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: ghim.toaDo))
        item.name = ghim.diaChi
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }

    private func moGoogleMaps() {
        // Link web: máy có app Google Maps thì iOS tự mở app (universal link), không thì mở Safari.
        let ll = "\(ghim.toaDo.latitude),\(ghim.toaDo.longitude)"
        if let web = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(ll)") {
            UIApplication.shared.open(web)
        }
    }
}
