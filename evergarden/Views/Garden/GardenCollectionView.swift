//
//  GardenCollectionView.swift
//  evergarden
//
//  정원 → 도감 (GARDEN-01) — 디자인 캔버스 '정원 도감'
//  - 위: 뒤로 · '정원 도감' · n / 16 해금
//  - 지역 칩: 전체 + 식물이 있는 시/도
//  - 3열 카드. 해금한 건 그림 · 이름 · 단계 점 · '부산 전용 · 다 자람' → 누르면 식물 상세
//    아직인 건 그림자 실루엣 + '?' · '???' · '부산에서 해금' (누를 수 없어요)
//
import SwiftUI

struct GardenCollectionView: View {
    @State private var model = GardenCollectionModel()
    @Environment(\.dismiss) private var dismiss

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(spacing: 0) {
            header
            switch model.phase {
            case .loading:
                EGLoadingView()
                    .frame(maxHeight: .infinity)
            case .failed:
                if let error = model.error {
                    EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
                        .padding(20)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
                        .padding(16)
                        .frame(maxHeight: .infinity)
                }
            case .loaded:
                chips
                ScrollView {
                    LazyVGrid(columns: Self.columns, spacing: 10) {
                        ForEach(model.shown) { entry in
                            card(entry)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
            }
        }
        .egPixelBackground(.garden)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { await model.load() }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.EG.surface))
                    .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                    .background(Circle().fill(Color.EG.outline).offset(y: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")

            Text("정원 도감")
                .font(.egDisplay(26))
                .foregroundStyle(Color.EG.textTitle)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if model.phase == .loaded {
                Text("\(model.unlockedCount) / \(model.entries.count) 해금")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.greenText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(hex: "#E3F0DC")))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    // MARK: - 지역 칩

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("전체", selected: model.filter == nil) { model.filter = nil }
                ForEach(model.regions) { region in
                    chip(RegionCatalog.shortName(region.name), selected: model.filter == region.code) {
                        model.filter = model.filter == region.code ? nil : region.code
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
        .padding(.bottom, 12)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.egBody(13, .bold))
                .foregroundStyle(selected ? Color.EG.textTitle : Color.EG.textBody)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(Color(hex: selected ? "#8CC47E" : "#FFFAF2")))
                .overlay(Capsule().strokeBorder(selected ? Color.EG.outline : Color(hex: "#DCCBB8"), lineWidth: selected ? 2 : 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - 카드

    @ViewBuilder
    private func card(_ entry: GardenCollectionModel.Entry) -> some View {
        if let owned = entry.owned {
            NavigationLink(value: GardenRoute.detail(owned)) {
                unlockedCard(entry.plant, owned: owned)
            }
            .buttonStyle(.plain)
        } else {
            lockedCard(entry.plant)
        }
    }

    private func unlockedCard(_ plant: GardenObject, owned: UserGardenObject) -> some View {
        let region = plant.region.map { "\(RegionCatalog.shortName($0.name)) 전용" } ?? "공통"
        let sub = owned.isFullyGrown ? "\(region) · 다 자람" : region
        return VStack(spacing: 6) {
            Image(GardenArt.imageName(for: plant.name, stage: owned.stage))
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 64, height: 64)
                .frame(maxWidth: .infinity)
                .frame(height: 84)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: "#8CC47E")))
            Text(plant.name)
                .font(.egBody(14, .bold))
                .foregroundStyle(Color.EG.textTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            stageDots(owned.stage, max: plant.maxStage)
            Text(sub)
                .font(.egBody(11, .bold))
                .foregroundStyle(Color.EG.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: "#FFFAF2")))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(plant.name), \(region), \(owned.stage)단계 / \(plant.maxStage)단계")
        .accessibilityHint("식물 상세 보기")
    }

    private func lockedCard(_ plant: GardenObject) -> some View {
        let region = plant.region.map { RegionCatalog.shortName($0.name) }
        return VStack(spacing: 6) {
            ZStack {
                Image(GardenArt.imageName(for: plant.name, stage: GardenArt.drawnStages))
                    .resizable()
                    .renderingMode(.template)
                    .interpolation(.none)
                    .scaledToFit()
                    .foregroundStyle(Color.black.opacity(0.18))
                    .frame(width: 64, height: 64)
                Text("?")
                    .font(.egDisplay(26))
                    .foregroundStyle(Color(hex: "#8C7360"))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 84)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: "#EADCCB")))
            Text("???")
                .font(.egBody(14, .bold))
                .foregroundStyle(Color(hex: "#8C7360"))
            // 해금한 카드와 높이를 맞추려고 자리만 잡아요
            stageDots(0, max: plant.maxStage)
                .hidden()
            Text(region.map { "\($0)에서 해금" } ?? "아직 못 얻었어요")
                .font(.egBody(11, .bold))
                .foregroundStyle(Color(hex: "#8C7360"))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: "#F3EADD")))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(hex: "#DCCBB8"), lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(region.map { "아직 모르는 식물, \($0)에서 해금" } ?? "아직 모르는 식물")
    }

    private func stageDots(_ stage: Int, max: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<max, id: \.self) { index in
                Capsule()
                    .fill(Color(hex: index < stage ? "#5FA640" : "#E2D3C1"))
                    .frame(height: 6)
            }
        }
        .frame(width: CGFloat(max) * 16)
    }
}
