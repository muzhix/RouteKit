import AppKit
import Foundation
import RouteKitDomain
import SwiftUI

enum BrandAssets {
    static func appIconImage(dark: Bool) -> NSImage? {
        image(named: dark ? "AppIconDark" : "AppIconLight", extensions: ["png", "icns"])
    }

    static func markImage(dark: Bool) -> NSImage? {
        if dark {
            return image(named: "RouteKitMarkWhite", extensions: ["png"])
                ?? image(named: "RouteKitMarkColor", extensions: ["png"])
        }
        return image(named: "RouteKitMarkColor", extensions: ["png"])
            ?? image(named: "RouteKitMarkBlack", extensions: ["png"])
    }

    static func menuBarImage() -> NSImage? {
        let image = NSImage(size: NSSize(width: 18, height: 18))
        if let oneX = loadImage(named: "RouteKitTemplate", extensions: ["png"]) {
            oneX.size = NSSize(width: 18, height: 18)
            for representation in oneX.representations {
                image.addRepresentation(representation)
            }
        }
        if let twoX = loadImage(named: "RouteKitTemplate@2x", extensions: ["png"]) {
            twoX.size = NSSize(width: 18, height: 18)
            for representation in twoX.representations {
                image.addRepresentation(representation)
            }
        }
        guard !image.representations.isEmpty else { return nil }
        image.isTemplate = true
        return image
    }

    private static func image(named name: String, extensions: [String]) -> NSImage? {
        loadImage(named: name, extensions: extensions)
    }

    private static func loadImage(named name: String, extensions: [String]) -> NSImage? {
        for ext in extensions {
            if let url = resourceURL(named: name, extension: ext), let image = NSImage(contentsOf: url) {
                return image
            }
        }
        return nil
    }

    private static func resourceURL(named name: String, extension ext: String) -> URL? {
        for bundle in resourceBundles {
            if let url = bundle.url(forResource: name, withExtension: ext) {
                return url
            }
            if let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Brand") {
                return url
            }
            if let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Resources") {
                return url
            }
        }
        return nil
    }

    /// 打包后的 `.app` 以 `Bundle.main` 为主；`swift run` 时再附带 SwiftPM 资源包。
    /// 自行定位资源包，避免 `Bundle.module` 在包缺失时直接 fatalError。
    private static var resourceBundles: [Bundle] {
        var bundles = [Bundle.main]
        var seen = Set(bundles.map(\.bundleURL))
        for url in moduleBundleCandidates {
            guard let bundle = Bundle(url: url), seen.insert(bundle.bundleURL).inserted else {
                continue
            }
            bundles.append(bundle)
        }
        return bundles
    }

    private static var moduleBundleCandidates: [URL] {
        let name = "RouteKit_RouteKitApp.bundle"
        var urls = [Bundle.main.bundleURL.appendingPathComponent(name)]
        if let resourceURL = Bundle.main.resourceURL {
            urls.append(resourceURL.appendingPathComponent(name))
        }
        if let executableDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            urls.append(executableDir.appendingPathComponent(name))
        }
        return urls
    }
}

@MainActor
enum AppearanceController {
    private static var currentStyle: AppearanceStyle = .system
    private static var observing = false

    static func startObserving() {
        guard !observing else { return }
        observing = true
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                apply(currentStyle)
            }
        }
    }

    static func apply(_ style: AppearanceStyle) {
        currentStyle = style
        switch style {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        for window in NSApp.windows {
            window.appearance = NSApp.appearance
        }
        refreshDockIcon()
    }

    static func isDark(_ style: AppearanceStyle = currentStyle) -> Bool {
        switch style {
        case .light:
            return false
        case .dark:
            return true
        case .system:
            return NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    static func refreshDockIcon() {
        if let image = BrandAssets.appIconImage(dark: isDark()) {
            NSApp.applicationIconImage = image
        }
    }
}

extension AppearanceStyle {
    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
