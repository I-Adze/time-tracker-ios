//
//  DonutView.swift
//  Focus
//
//  Compact donut of the category split with the period total in the hole.
//

import SwiftUI
import Charts

struct DonutView: View {
    let categories: [CategoryStat]
    let centerCaption: String
    let centerValue: String

    var body: some View {
        Chart(categories) { category in
            SectorMark(
                angle: .value("Seconds", category.seconds),
                innerRadius: .ratio(0.68),
                angularInset: 1.5
            )
            .cornerRadius(2)
            .foregroundStyle(category.tag.map { colourFor($0.colour) } ?? Color(.systemGray3))
        }
        .chartLegend(.hidden)
        .frame(width: 136, height: 136)
        .overlay {
            VStack(spacing: 2) {
                Text(centerCaption)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.4)
                    .foregroundStyle(.secondary)
                Text(centerValue)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 4)
        }
    }
}
