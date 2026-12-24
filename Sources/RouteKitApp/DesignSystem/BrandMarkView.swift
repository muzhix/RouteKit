import SwiftUI

struct BrandMarkView: View {
    var size: CGFloat = 28
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group {
            if let image = BrandAssets.appIconImage(dark: colorScheme == .dark) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else if let mark = BrandAssets.markImage(dark: colorScheme == .dark) {
                Image(nsImage: mark)
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "arrow.triangle.branch")
                    .resizable()
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct MenuBarBrandLabel: View {
    var body: some View {
        if let image = BrandAssets.menuBarImage() {
            Image(nsImage: image)
        } else {
            Image(systemName: "arrow.triangle.branch")
        }
    }
}
