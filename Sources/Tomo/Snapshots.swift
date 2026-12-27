import AppKit
import SwiftUI
import TomoCore

/// Draws the app without running it: the icon for the build, and one sheet showing every state, so
/// the design can be checked on a machine with nobody watching.
@MainActor
enum Snapshots {
    /// Writes an .iconset folder that `iconutil` turns into the app icon.
    static func renderIcon(into directory: String) -> Bool {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        guard makeFolder(folder) else { return false }
        let files: [(name: String, pixels: Int)] = [
            ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
        ]
        for file in files {
            let side = CGFloat(file.pixels)
            let view = AppIconView().frame(width: side, height: side)
            guard write(view, scale: 1, to: folder.appendingPathComponent(file.name)) else { return false }
        }
        return true
    }

    static func renderAll(into directory: String) -> Bool {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        guard makeFolder(folder) else { return false }
        let now = Date()

        func model(
            _ phase: Phase, round: Int = 1, left: TimeInterval, running: Bool, rhythm: Rhythm = .classic
        ) -> AppModel {
            let timer = FocusTimer.preview(
                rhythm: rhythm, phase: phase, round: round, secondsLeft: left, isRunning: running, at: now)
            return AppModel.preview(timer, at: now)
        }

        let items = [
            SnapshotSheet.Item(id: 0, caption: "ready", model: model(.focus, left: 1500, running: false), hovering: false),
            SnapshotSheet.Item(id: 1, caption: "focus", model: model(.focus, round: 2, left: 1122, running: true), hovering: false),
            SnapshotSheet.Item(id: 2, caption: "hover", model: model(.focus, round: 2, left: 1122, running: true), hovering: true),
            SnapshotSheet.Item(id: 3, caption: "paused", model: model(.focus, round: 3, left: 431, running: false), hovering: false),
            SnapshotSheet.Item(id: 4, caption: "rest", model: model(.rest, round: 2, left: 200, running: true), hovering: false),
            SnapshotSheet.Item(id: 5, caption: "long rest", model: model(.longRest, round: 4, left: 1000, running: true), hovering: false),
            SnapshotSheet.Item(
                id: 6, caption: "52 / 17",
                model: model(.focus, round: 3, left: 2890, running: true, rhythm: .longFocus), hovering: false),
        ]
        let banners = [
            BannerContent.welcome,
            BannerContent.rest(.classic, idea: 0),
            BannerContent.longRest(.classic),
            BannerContent.backToFocus(.classic, round: 2),
        ]

        let sheet = SnapshotSheet(items: items, banners: banners)
        let closeUp = WidgetView(model: items[1].model, hover: HoverState())
        let icon = AppIconView().frame(width: 512, height: 512)
        return write(sheet, scale: 2, to: folder.appendingPathComponent("sheet.png"))
            && write(closeUp, scale: 4, to: folder.appendingPathComponent("widget.png"))
            && write(icon, scale: 1, to: folder.appendingPathComponent("icon.png"))
    }

    private static func makeFolder(_ folder: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return true
        } catch {
            return complain("could not make \(folder.path): \(error.localizedDescription)")
        }
    }

    private static func write<Content: View>(_ view: Content, scale: CGFloat, to url: URL) -> Bool {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.cgImage else {
            return complain("could not draw \(url.lastPathComponent)")
        }
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            return complain("could not encode \(url.lastPathComponent)")
        }
        do {
            try data.write(to: url)
            return true
        } catch {
            return complain("could not write \(url.path): \(error.localizedDescription)")
        }
    }

    private static func complain(_ message: String) -> Bool {
        FileHandle.standardError.write(Data(("Tomo: " + message + "\n").utf8))
        return false
    }
}

/// Every state side by side, on a background about as busy as a desktop picture.
struct SnapshotSheet: View {
    struct Item: Identifiable {
        let id: Int
        let caption: String
        let model: AppModel
        let hovering: Bool
    }

    let items: [Item]
    let banners: [BannerContent]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(items) { item in
                    VStack(spacing: 0) {
                        WidgetView(model: item.model, hover: HoverState(isHovering: item.hovering))
                        Text(item.caption)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color.white.opacity(0.9))
                    }
                }
            }
            HStack(spacing: 0) {
                ForEach(0..<2, id: \.self) { index in
                    BannerView(content: banners[index])
                }
            }
            HStack(spacing: 0) {
                ForEach(2..<4, id: \.self) { index in
                    BannerView(content: banners[index])
                }
            }
            HStack(spacing: 18) {
                ForEach([128, 64, 32, 16], id: \.self) { side in
                    AppIconView()
                        .frame(width: CGFloat(side), height: CGFloat(side))
                }
                menuBarStrip
            }
            .padding(.leading, 14)
            .padding(.top, 6)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x3B5B92), Color(hex: 0x8E6BA6), Color(hex: 0xD9A07A)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    /// The menu bar icon at a few points in a focus round, and the two fixed icons.
    private var menuBarStrip: some View {
        HStack(spacing: 12) {
            Image(nsImage: StatusIcons.tomato())
                .renderingMode(.template)
            ForEach([1.0, 0.75, 0.4, 0.1], id: \.self) { fraction in
                HStack(spacing: 4) {
                    Image(nsImage: StatusIcons.pie(remaining: CGFloat(fraction)))
                        .renderingMode(.template)
                    Text(TimeText.clock(Int(1500 * fraction)))
                        .font(.system(size: 13))
                        .monospacedDigit()
                }
            }
            Image(systemName: "cup.and.saucer.fill")
            Image(systemName: "pause.circle")
        }
        .foregroundColor(.black)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.85), in: Capsule())
    }
}
