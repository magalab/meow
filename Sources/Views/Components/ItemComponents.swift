import AppKit
import SwiftUI
import MeowLauncher

@MainActor
enum SearchItemImageCache {
    static let appIcons: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 120
        cache.totalCostLimit = 4 * 1024 * 1024
        return cache
    }()

    static let clipboardImages: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 48
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    static func purge() {
        appIcons.removeAllObjects()
        clipboardImages.removeAllObjects()
    }

    static func downscaledAppIcon(forFile path: String, pointSize: CGFloat = 32) -> NSImage {
        let rawIcon = NSWorkspace.shared.icon(forFile: path)
        let pixelSize = Int(pointSize * 2)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSize,
            pixelsHigh: pixelSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return rawIcon
        }
        rep.size = NSSize(width: pointSize, height: pointSize)
        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = context
            context.imageInterpolation = .high
            rawIcon.draw(
                in: NSRect(x: 0, y: 0, width: pointSize, height: pointSize),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        let rasterized = NSImage(size: NSSize(width: pointSize, height: pointSize))
        rasterized.addRepresentation(rep)
        return rasterized
    }
}

struct SearchItemIcon: View {
    let item: SearchItem
    let theme: AppTheme
    let showClipboardImagePreviews: Bool
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        Group {
            switch item {
            case let .app(app):
                LazyAppIconView(path: app.url.path)
            case let .file(file):
                LazyAppIconView(path: file.path)
            case .command:
                Image(systemName: item.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.launcherAccent)
            case .calculation, .devUtility:
                Image(systemName: item.symbolName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.launcherAccent)
            case let .clipboard(entry):
                if showClipboardImagePreviews,
                   case let .image(imageContent) = entry.content {
                    LazyClipboardImageView(path: imageContent.thumbnailPath)
                } else {
                    Image(systemName: item.symbolName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.launcherAccent)
                }
            }
        }
        .frame(width: 28, height: 28)
        .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct LazyAppIconView: View {
    let path: String
    @State private var nsImage: NSImage?

    var body: some View {
        Group {
            if let nsImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .padding(2)
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(2)
            }
        }
        .onAppear {
            guard nsImage == nil else { return }
            let cacheKey = path as NSString
            if let cachedImage = SearchItemImageCache.appIcons.object(forKey: cacheKey) {
                nsImage = cachedImage
                return
            }

            let image = SearchItemImageCache.downscaledAppIcon(forFile: path)
            SearchItemImageCache.appIcons.setObject(image, forKey: cacheKey, cost: 32 * 32 * 4 * 4)
            nsImage = image
        }
        .onDisappear {
            nsImage = nil
        }
    }
}

private struct LazyClipboardImageView: View {
    let path: String
    @State private var nsImage: NSImage?

    var body: some View {
        Group {
            if let nsImage {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFit()
                    .padding(2)
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(2)
            }
        }
        .onAppear {
            guard nsImage == nil else { return }
            let cacheKey = path as NSString
            if let cachedImage = SearchItemImageCache.clipboardImages.object(forKey: cacheKey) {
                nsImage = cachedImage
                return
            }

            guard let image = NSImage(contentsOfFile: path) else { return }
            let estimatedCost = max(1024, Int(image.size.width * image.size.height * 4))
            SearchItemImageCache.clipboardImages.setObject(image, forKey: cacheKey, cost: estimatedCost)
            nsImage = image
        }
        .onDisappear {
            nsImage = nil
        }
    }
}

struct ClipboardContextMenu: ViewModifier {
    let item: SearchItem
    let onTogglePinned: () -> Void
    let onDelete: () -> Void

    func body(content: Content) -> some View {
        if case .clipboard = item {
            content.contextMenu {
                Button {
                    onTogglePinned()
                } label: {
                    if case let .clipboard(entry) = item {
                        Label(
                            entry.isPinned ? L10n.clipboardUnpin : L10n.clipboardPin,
                            systemImage: entry.isPinned ? "pin.slash" : "pin"
                        )
                    }
                }
                Button(L10n.clipboardDelete) {
                    onDelete()
                }
            }
        } else {
            content
        }
    }
}
