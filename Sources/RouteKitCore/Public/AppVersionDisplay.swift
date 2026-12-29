import Foundation

extension AppVersion {
    /// 主界面展示用营销版本。
    /// 优先使用运行中 Bundle 的 `CFBundleShortVersionString`（由 `VERSION` 写入 Info.plist）；
    /// 缺失、空白或仍为模板占位 `0.0.0` 时，回退到与仓库根目录 `VERSION` 同步的 `marketing`。
    public static func displayedMarketing(bundleShortVersion: String?) -> String {
        let trimmed = bundleShortVersion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty || trimmed == "0.0.0" {
            return marketing
        }
        return trimmed
    }

    /// 读取当前进程 Bundle 的营销版本，供主界面左下角展示。
    public static var displayedMarketing: String {
        displayedMarketing(
            bundleShortVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        )
    }
}
