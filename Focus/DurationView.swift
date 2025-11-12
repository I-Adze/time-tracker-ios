//
//  DurationView.swift
//  Focus
//
//  Created by Adam Ward on 12/11/2025.
//

import SwiftUI

struct DurationView: View {
    var elapsedTime: TimeInterval

    var body: some View {
        Text(
            "\(String(format: "%02d:%02d", Int(elapsedTime) / 60, Int(elapsedTime) % 60))"
        )
    }
}
