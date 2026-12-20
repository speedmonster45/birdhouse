import Foundation

/// Clean compile-time separation between the Production consumer app (`AvianLens` scheme)
/// and the side-by-side Developer app (`AvianLensDev` scheme with `-DDEV_APP`).
public enum AppEnvironment {
    public static var isDevApp: Bool {
        #if DEV_APP
        return true
        #else
        return false
        #endif
    }

    public static var defaultCloudURL: String {
        isDevApp ? "https://avianlens-dev.onrender.com" : "https://avianlens-prod.onrender.com"
    }

    public static var displayName: String {
        isDevApp ? "AvianLens Dev" : "AvianLens S3"
    }

    public static var environmentLabel: String {
        isDevApp ? "Dev" : "Production"
    }
}
