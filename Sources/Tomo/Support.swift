import AppKit
import ServiceManagement
import SwiftUI
import TomoCore

/// Names of everything Tomo saves between launches.
enum Keys {
    static let rhythmID = "rhythmID"
    static let customFocus = "customFocusMinutes"
    static let customRest = "customRestMinutes"
    static let customLongRest = "customLongRestMinutes"
    static let customRounds = "customRoundsPerSet"
    static let showsWidget = "showsWidget"
    static let showsMenuBarTime = "showsMenuBarTime"
    static let soundsOn = "soundsOn"
    static let autoStartsFocus = "autoStartsFocus"
    static let widgetX = "widgetX"
    static let widgetY = "widgetY"
    static let stats = "stats"
    static let savedRound = "savedRound"
    static let didWelcome = "didWelcome"
}

/// What the app was asked to do on the command line. Opening it normally sets none of these;
/// they exist for building the icon and for checking the app on a build machine.
struct LaunchOptions {
    /// Draw every state of the app into this folder, then quit.
    var snapshotDirectory: String?
    /// Draw the app icon into this folder (as an .iconset), then quit.
    var iconDirectory: String?
    /// Keep writing what the app is doing into this file.
    var debugStatePath: String?
    /// One "minute" lasts one second.
    var fast = false
    /// Start from factory settings and leave the real saved settings alone.
    var fresh = false
    /// Open a dialog right after launch: "why" or "custom".
    var dialogToShow: String?
    /// Try turning "open at login" on and off again, and print what happened.
    var checksLoginItem = false

    init(arguments: [String]) {
        var index = 1
        while index < arguments.count {
            let value = index + 1 < arguments.count ? arguments[index + 1] : nil
            switch arguments[index] {
            case "--debug-show":
                dialogToShow = value
                index += 1
            case "--debug-login-item":
                checksLoginItem = true
            case "--snapshot":
                snapshotDirectory = value
                index += 1
            case "--render-icon":
                iconDirectory = value
                index += 1
            case "--debug-state":
                debugStatePath = value
                index += 1
            case "--debug-fast":
                fast = true
            case "--debug-fresh":
                fresh = true
            default:
                break
            }
            index += 1
        }
    }
}

/// The colors of one part of the cycle. Tomo is tomato red while you focus and cools to green
/// (or blue, for the long rest) while you rest.
struct Palette: Equatable {
    let light: Color
    let base: Color
    let dark: Color
    let leaf: Color
    let stem: Color

    static let focus = Palette(
        light: Color(hex: 0xFF8D6E), base: Color(hex: 0xF4513B), dark: Color(hex: 0xD2382A),
        leaf: Color(hex: 0x5BC56D), stem: Color(hex: 0x2F8F49))
    static let rest = Palette(
        light: Color(hex: 0x8DE8AD), base: Color(hex: 0x35C97D), dark: Color(hex: 0x1DA463),
        leaf: Color(hex: 0x1C955A), stem: Color(hex: 0x116B3D))
    static let longRest = Palette(
        light: Color(hex: 0xA3C7FF), base: Color(hex: 0x5C91F5), dark: Color(hex: 0x3D6CD6),
        leaf: Color(hex: 0x5BC56D), stem: Color(hex: 0x2F8F49))

    static func of(_ phase: Phase) -> Palette {
        switch phase {
        case .focus: return .focus
        case .rest: return .rest
        case .longRest: return .longRest
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity)
    }
}

enum Chime {
    /// Plays one of the sounds that come with macOS, by name.
    static func play(_ name: String) {
        guard let sound = NSSound(named: name) else { return }
        sound.stop()
        sound.play()
    }
}

enum LoginItem {
    static var isOn: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func set(_ on: Bool) throws {
        if on {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
