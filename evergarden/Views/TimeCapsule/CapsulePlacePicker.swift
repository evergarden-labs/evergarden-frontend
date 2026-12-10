//
//  CapsulePlacePicker.swift
//  evergarden
//
//  타임캡슐이 열릴 장소 고르기 (TC-01 · TC-04)
//  - 이름 · 주소로 찾기(GET /places/local-search, 카카오맵과 같은 결과 — 아파트 · 학교 · 가게까지) → 고르면 지도에 핀과 반경
//  - 지도를 눌러 핀을 옮기거나 '지금 위치로'
//  - 이름은 고친 그대로 저장돼요(placeName, 60자). 비워 두면 '정해 둔 장소'로 보여요
//
import CoreLocation
import MapKit
import SwiftUI

struct CapsulePlacePicker: View {
    let radius: Int
    let onPick: (CapsulePlace) -> Void

    @State private var place: CapsulePlace?
    @State private var keyword = ""
    @State private var results: [LocalPlace] = []
    @State private var searching = false
    @State private var searchMessage: String?
    @State private var locating = false
    @State private var camera: MapCameraPosition
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var location = CurrentLocation()

    /// 처음엔 서울시청 근처를 보여 줘요 (고른 장소가 있으면 거기)
    private static let fallback = CLLocationCoordinate2D(latitude: 37.5665, longitude: 126.9780)

    init(initial: CapsulePlace?, radius: Int, onPick: @escaping (CapsulePlace) -> Void) {
        self.radius = radius
        self.onPick = onPick
        _place = State(initialValue: initial)
        let center = initial.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) } ?? Self.fallback
        _camera = State(initialValue: .region(MKCoordinateRegion(center: center,
                                                                 latitudinalMeters: Double(radius) * 6,
                                                                 longitudinalMeters: Double(radius) * 6)))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchField
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                if searchFocused || !results.isEmpty || searchMessage != nil {
                    resultList
                } else {
                    mapArea
                }
            }
            .background(Color.EG.background.ignoresSafeArea())
            .navigationTitle("열릴 장소")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
            }
        }
    }

    // MARK: - 찾기

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.EG.textSecondary)
            TextField("장소 이름", text: $keyword,
                      prompt: Text("장소 이름이나 주소로 찾기").foregroundStyle(Color.EG.textPlaceholder))
                .font(.egBody(15))
                .foregroundStyle(Color.EG.textTitle)
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit { Task { await search() } }
            if !keyword.isEmpty || !results.isEmpty || searchMessage != nil {
                Button {
                    keyword = ""
                    results = []
                    searchMessage = nil
                    searchFocused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.EG.textSecondary)
                }
                .accessibilityLabel("찾기 지우기")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surfaceInput))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(searchFocused ? Color.EG.outline : Color.EG.lineMuted, lineWidth: 2))
    }

    private func search() async {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searching = true
        searchMessage = nil
        defer { searching = false }
        do {
            // 이미 고른 곳이 있으면 그 근처를 먼저
            let near = place.map { (lat: $0.lat, lng: $0.lng) }
            let found = try await APIClient.shared.data(.searchLocalPlaces(query: String(text.prefix(50)), near: near))
            results = found
            if found.isEmpty { searchMessage = "'\(text)'(으)로 찾은 장소가 없어요. 지도를 눌러 직접 골라도 돼요." }
        } catch let error as APIError {
            if error.kind != .cancelled { searchMessage = error.userMessage }
        } catch {}
    }

    private var resultList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if searching {
                    ProgressView()
                        .padding(.top, 30)
                } else if let searchMessage {
                    Text(searchMessage)
                        .font(.egBody(14))
                        .foregroundStyle(Color.EG.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(30)
                } else if results.isEmpty {
                    Text("장소 이름이나 주소를 적고 검색을 눌러 주세요")
                        .font(.egBody(14))
                        .foregroundStyle(Color.EG.textSecondary)
                        .padding(.top, 30)
                }
                ForEach(results) { result in
                    Button { pick(result) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(Color(hex: "#C2554B"))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(result.name)
                                        .font(.egBody(15, .bold))
                                        .foregroundStyle(Color.EG.textTitle)
                                        .lineLimit(1)
                                    if let category = result.category {
                                        Text(category)
                                            .font(.egBody(11))
                                            .foregroundStyle(Color.EG.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                Text(result.address)
                                    .font(.egBody(12))
                                    .foregroundStyle(Color.EG.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 54)
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func pick(_ result: LocalPlace) {
        place = CapsulePlace(lat: result.lat, lng: result.lng, name: String(result.name.prefix(TimeCapsuleCreateModel.titleLimit)))
        results = []
        searchMessage = nil
        searchFocused = false
        moveCamera(to: result.lat, result.lng)
    }

    private func moveCamera(to lat: Double, _ lng: Double) {
        withAnimation {
            camera = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lng),
                                                latitudinalMeters: Double(radius) * 6,
                                                longitudinalMeters: Double(radius) * 6))
        }
    }

    // MARK: - 지도

    private var mapArea: some View {
        VStack(spacing: 12) {
            MapReader { proxy in
                Map(position: $camera) {
                    if let place {
                        let center = CLLocationCoordinate2D(latitude: place.lat, longitude: place.lng)
                        MapCircle(center: center, radius: CLLocationDistance(radius))
                            .foregroundStyle(Color(hex: "#F4A9A3").opacity(0.3))
                            .stroke(Color(hex: "#C2554B"), lineWidth: 2)
                        Marker(place.name ?? "열릴 장소", coordinate: center)
                            .tint(Color(hex: "#C2554B"))
                    }
                }
                .onTapGesture { point in
                    guard let coordinate = proxy.convert(point, from: .local) else { return }
                    let name = place?.name
                    place = CapsulePlace(lat: coordinate.latitude, lng: coordinate.longitude, name: name)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
            .overlay(alignment: .bottomTrailing) {
                Button {
                    Task { await useCurrentLocation() }
                } label: {
                    Label(locating ? "찾는 중…" : "지금 위치로", systemImage: "location.fill")
                        .font(.egBody(13, .bold))
                        .foregroundStyle(Color.EG.textTitle)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(Capsule().fill(Color.EG.surface))
                        .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .disabled(locating)
                .padding(10)
            }
            .padding(.horizontal, 16)

            Text(place == nil ? "장소를 찾거나 지도를 눌러 핀을 꽂아 주세요." : "지도를 누르면 핀을 옮길 수 있어요. 반경 \(CapsuleText.meters(Double(radius))) 안에서 열려요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)

            if place != nil {
                EGTextField("이 장소를 뭐라고 부를까요?",
                            text: Binding(get: { place?.name ?? "" }, set: { place?.name = $0 }),
                            placeholder: "예) 해운대해수욕장",
                            maxLength: TimeCapsuleCreateModel.titleLimit)
                    .padding(.horizontal, 16)
            }

            Button {
                if let place { onPick(place) }
                dismiss()
            } label: {
                Text("이 장소로 정하기")
            }
            .buttonStyle(.eg(.primary, fullWidth: true))
            .disabled(place == nil)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    private func useCurrentLocation() async {
        locating = true
        defer { locating = false }
        do {
            let here = try await location.fetch()
            place = CapsulePlace(lat: here.coordinate.latitude, lng: here.coordinate.longitude, name: place?.name)
            moveCamera(to: here.coordinate.latitude, here.coordinate.longitude)
        } catch .denied {
            searchMessage = "위치 권한이 꺼져 있어요. 설정에서 위치 접근을 허용하거나 장소를 찾아 골라 주세요."
        } catch {
            searchMessage = "지금 위치를 못 찾았어요. 장소를 찾거나 지도를 눌러 골라 주세요."
        }
    }
}
