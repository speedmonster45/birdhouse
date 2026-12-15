import Foundation

public enum AppVersion {
    public static var marketingVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.5.0"
    }

    public static var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    /// Alphanumeric display tag (e.g. "1.5.0-b1") shown in Dev/Beta UI while keeping
    /// Apple's plist CFBundleShortVersionString & CFBundleVersion strictly numeric.
    public static var releaseTag: String {
        Bundle.main.object(forInfoDictionaryKey: "AvianLensReleaseTag") as? String ?? "\(marketingVersion)-b\(buildNumber)"
    }

    public static var displayLabel: String {
        "v\(releaseTag)"
    }
}
