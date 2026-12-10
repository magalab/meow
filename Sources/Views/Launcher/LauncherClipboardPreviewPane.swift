import AppKit
import MeowClipboard
import SwiftUI

struct LauncherClipboardPreviewPane: View {
    let entry: ClipboardEntry
    let palette: ThemePalette
    @State private var previewImage: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            contentPreview
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Divider()
                .opacity(0.45)

            metadataFooter
        }
        .padding(12)
        .background(palette.surfaceBackground.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(palette.surfaceStroke, lineWidth: 0.75)
        )
        .onAppear {
            loadPreviewImageIfNeeded()
        }
        .onChange(of: entry.id) { _, _ in
            previewImage = nil
            loadPreviewImageIfNeeded()
        }
        .onDisappear {
            previewImage = nil
        }
    }

    @ViewBuilder
    private var contentPreview: some View {
        switch entry.content {
        case let .text(string):
            VStack(alignment: .leading, spacing: 8) {
                if let swatchColor = Self.parsedHexColor(from: string) {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(swatchColor)
                            .frame(width: 28, height: 28)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.75)
                            )
                        Text(string.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.primary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.iconChipBackground.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                ScrollView {
                    Text(string.prefix(4000))
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

        case let .image(imageContent):
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.black.opacity(0.08))
                    if let previewImage {
                        Image(nsImage: previewImage)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .padding(6)
                    } else {
                        Image(systemName: "photo")
                            .font(.system(size: 24))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack {
                    Text(imageContent.sourceName)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text("\(imageContent.width) × \(imageContent.height)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

        case let .file(file):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.launcherAccent)
                    Text(file.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(2)
                }
                Text(file.url.path)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(4)
                Spacer(minLength: 0)
            }

        case let .url(url):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.launcherAccent)
                    Text(url.host ?? url.absoluteString)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
                ScrollView {
                    Text(url.absoluteString)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

        case let .audio(audio):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "waveform")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(palette.launcherAccent)
                    Text(audio.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(2)
                }
                Text(audio.cachePath)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                Spacer(minLength: 0)
            }
        }
    }

    private var metadataFooter: some View {
        HStack(spacing: 8) {
            if entry.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.launcherAccent)
            }
            Text(Self.relativeTimestamp(for: entry.copiedAt))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
            Spacer()
            if case let .text(string) = entry.content {
                Text("\(string.count) chars")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func loadPreviewImageIfNeeded() {
        guard case let .image(imageContent) = entry.content else { return }
        let path = imageContent.originalPath ?? imageContent.thumbnailPath
        let cacheKeyString = "preview:" + path
        if let cached = SearchItemImageCache.clipboardImages.object(forKey: cacheKeyString as NSString) {
            previewImage = cached
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return }
            let options: CFDictionary = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 480,
            ] as CFDictionary
            guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return }
            let cost = cgImage.width * cgImage.height * 4
            let width = cgImage.width
            let height = cgImage.height
            DispatchQueue.main.async {
                let image = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
                SearchItemImageCache.clipboardImages.setObject(image, forKey: cacheKeyString as NSString, cost: cost)
                self.previewImage = image
            }
        }
    }

    private static func relativeTimestamp(for date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private static func parsedHexColor(from raw: String) -> Color? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("#") else { return nil }
        let hex = String(trimmed.dropFirst())
        guard hex.count == 6, let value = UInt64(hex, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}
