//
//  TagChartView.swift
//  Focus
//
//  Created by Adam Ward on 12/11/2025.
//

import SwiftUI
import Charts

public struct TagChartView: View {
    var sessionsByTag: [Tag?: [Session]]
    
    var tagCounts: [Tag?: Int] {
        return sessionsByTag.mapValues({l in Int(l.reduce(into: 0) { $0 += $1.duration })})
    }
    
    public var body: some View {
        Chart {
            ForEach(tagCounts.map { t in (tag: t.key, count: t.value) }, id: \.tag?.id) { x in
                SectorMark(angle: .value("Value", x.count)).foregroundStyle(by: .value("Tag", x.tag?.name ?? "No Tag"))
            }
        }
    }
}
