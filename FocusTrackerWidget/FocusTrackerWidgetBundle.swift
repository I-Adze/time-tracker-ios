//
//  FocusTrackerWidgetBundle.swift
//  FocusTrackerWidget
//
//  Created by Adam Ward on 10/09/2026.
//

import WidgetKit
import SwiftUI

@main
struct FocusTrackerWidgetBundle: WidgetBundle {
    var body: some Widget {
        FocusTrackerWidget()
        FocusTrackerWidgetControl()
        FocusTrackerWidgetLiveActivity()
    }
}
