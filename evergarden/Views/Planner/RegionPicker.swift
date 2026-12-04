//
//  RegionPicker.swift
//  evergarden
//
//  여행지 고르기 · PLAN-01 / PLAN-04 — 시안 TripCreate의 '여행지'
//  - 검색칸에 시·도나 시·군·구 이름을 치면 아래에 결과. 누르면 담기/빼기 (✓ 표시)
//  - 고른 곳은 초록 칩(✕로 빼기), 그 아래 '자주 가는 곳' 점선 칩
//
import SwiftUI

struct RegionPicker: View {
    @Binding var selection: [RegionSummary]
    /// 예전 일정에 자주 담은 지역 (고른 것은 빼고 보여줌)
    var suggestions: [RegionSummary] = []
    /// 일정 수정에서는 여행지가 1곳 이상 남아 있어야 해서 마지막 하나는 못 뺌
    var keepsLast = false
    var catalog: RegionCatalog = .shared

    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            EGSearchField(text: $query, placeholder: "시·도나 시·군·구로 찾기")

            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                results
            }

            if !selection.isEmpty {
                EGFlowRow(spacing: 6) {
                    ForEach(selection) { region in
                        if keepsLast && selection.count == 1 {
                            EGChip(catalog.displayName(region))
                        } else {
                            EGChip(catalog.displayName(region), onRemove: {
                                selection.removeAll { $0.code == region.code }
                            })
                        }
                    }
                }
            }

            let picks = suggestions.filter { s in !selection.contains { $0.code == s.code } }
            if !picks.isEmpty {
                EGFlowRow(spacing: 6) {
                    Text("자주 가는 곳")
                        .font(.egCaptionSmall)
                        .foregroundStyle(Color.EG.textSecondary)
                        .frame(minHeight: 34)
                    ForEach(picks) { region in
                        EGChip(catalog.displayName(region), style: .suggestion) {
                            selection.append(region)
                        }
                    }
                }
            }
        }
        .task { await catalog.loadIfNeeded() }
    }

    // MARK: - 검색 결과

    @ViewBuilder
    private var results: some View {
        Group {
            switch catalog.phase {
            case .idle, .loading:
                ProgressView()
                    .tint(Color.EG.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 56)

            case .failed:
                HStack {
                    Text("지역 목록을 불러오지 못했어요.")
                        .font(.egCaption)
                        .foregroundStyle(Color.EG.textSecondary)
                    Spacer()
                    Button("다시 시도") { Task { await catalog.loadIfNeeded() } }
                        .buttonStyle(.eg(.secondary, size: .small))
                }
                .padding(12)

            case .loaded:
                let found = catalog.search(query)
                if found.isEmpty {
                    Text(noMatchMessage)
                        .font(.egCaption)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .foregroundStyle(Color.EG.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(found) { item in
                                resultRow(item)
                                if item.id != found.last?.id {
                                    Divider().overlay(Color.EG.lineSoft)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 220)
                    .fixedSize(horizontal: false, vertical: found.count <= 4)
                }
            }
        }
        .egCard(.standard, padding: 0, radius: 16)
    }

    /// 검색어가 길면 앞부분만
    private var noMatchMessage: String {
        let word = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = word.count > 12 ? String(word.prefix(12)) + "…" : word
        return "'\(shown)'에 맞는 지역이 없어요."
    }

    private func resultRow(_ item: RegionListItem) -> some View {
        let picked = selection.contains { $0.code == item.code }
        return Button {
            if picked {
                guard !(keepsLast && selection.count == 1) else { return }
                selection.removeAll { $0.code == item.code }
            } else {
                // 검색 결과는 그대로 둬서 이어서 더 고를 수 있게 (✕로 검색어 지우면 닫힘)
                selection.append(item.summary)
            }
        } label: {
            HStack(spacing: 8) {
                Text(catalog.displayName(item.summary))
                    .font(.egBody(15, .medium))
                    .foregroundStyle(Color.EG.textTitle)
                EGTag(item.level == .sido ? "시·도" : "시·군·구", tone: .neutral)
                Spacer(minLength: 0)
                if picked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.EG.green)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

// MARK: - 자주 가는 곳

extension RegionPicker {
    /// 예전 일정에 담은 지역을 많이 담은 순으로 (같으면 최근 일정 것 먼저)
    static func frequentRegions(in trips: [TripSummary], limit: Int = 3) -> [RegionSummary] {
        var count: [String: Int] = [:]
        var order: [RegionSummary] = []
        for region in trips.flatMap(\.regions) {
            if count[region.code] == nil { order.append(region) }
            count[region.code, default: 0] += 1
        }
        return order.enumerated()
            .sorted { (count[$0.element.code]!, -$0.offset) > (count[$1.element.code]!, -$1.offset) }
            .prefix(limit)
            .map(\.element)
    }
}

#Preview("여행지 고르기") {
    @Previewable @State var picked = [RegionSummary(code: "50110", name: "제주시", level: .sigungu)]
    let _ = EGFont.registerAll()
    let catalog = RegionCatalog(preview: [
        RegionListItem(code: "26", name: "부산광역시", level: .sido, parentCode: nil, centerLat: 35.18, centerLng: 129.07),
        RegionListItem(code: "26350", name: "해운대구", level: .sigungu, parentCode: "26", centerLat: 35.16, centerLng: 129.16),
        RegionListItem(code: "50", name: "제주특별자치도", level: .sido, parentCode: nil, centerLat: 33.49, centerLng: 126.5),
        RegionListItem(code: "50110", name: "제주시", level: .sigungu, parentCode: "50", centerLat: 33.49, centerLng: 126.53),
        RegionListItem(code: "50130", name: "서귀포시", level: .sigungu, parentCode: "50", centerLat: 33.25, centerLng: 126.56),
    ])
    RegionPicker(selection: $picked,
                 suggestions: [RegionSummary(code: "26350", name: "해운대구", level: .sigungu)],
                 catalog: catalog)
        .padding(20)
        .background(Color.EG.background)
}
