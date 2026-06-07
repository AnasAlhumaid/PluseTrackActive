//
//  ActivityWidgetBundle.swift
//  ActivityWidgetExtension
//

import SwiftUI
import WidgetKit

@main
struct ActivityWidgetBundle: WidgetBundle {
    var body: some Widget {
        PulseTrackWidget()
        PulseTrackLockScreenWidget()
    }
}
