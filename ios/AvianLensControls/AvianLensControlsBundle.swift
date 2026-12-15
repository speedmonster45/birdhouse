import WidgetKit
import SwiftUI
import AppIntents

@available(iOS 18.0, *)
struct BirdSongScannerControl: ControlWidget {
    static let kind: String = "com.nathangillespie.avianlens.s3.controls.scanner"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBirdSongScannerIntent()) {
                Label("Bird Song", systemImage: "waveform.badge.mic")
            }
            .tint(Color(sharedHex: 0xD14D2F))
        }
        .displayName("Catch Bird Song")
        .description("Launch AvianLens S3 straight into the live Bird Song Scanner from Control Center or Lock Screen.")
    }
}

@main
struct AvianLensControlsBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 18.0, *) {
            BirdSongScannerControl()
        }
    }
}
