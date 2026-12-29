//
//  ScreenshotState.swift
//  Papia
//
//  Seeds a named app state for Scripts/screenshots/make_screenshots.sh.
//  Nothing in this file exists in a Release build, and nothing changes in a
//  Debug build unless PAPIA_SCREENSHOT_STATE is set.
//

#if DEBUG
import Foundation

enum ScreenshotState: String, CaseIterable {
    case empty
    case results
    case filter
    case detail

    static let current: ScreenshotState? = {
        guard let name = ProcessInfo.processInfo.environment["PAPIA_SCREENSHOT_STATE"], !name.isEmpty else { return nil }
        guard let state = ScreenshotState(rawValue: name) else {
            fatalError("Unknown PAPIA_SCREENSHOT_STATE '\(name)'")
        }
        return state
    }()

    static let searchHistory = ["?ai*", "qu?z", "//listen", "s*ing", "b??k", "*light"]

    var searchText: String { self == .empty ? "" : "?ai*" }

    var filters: Set<WordFilter> { self == .filter ? [.wordle] : [] }

    /// The word whose detail screen is open.
    var detailWord: String? { self == .detail ? "tail" : nil }

    // MARK: - Offline answers

    /// Takes the place of the Datamuse API, so a run is repeatable and offline.
    static func words(scope: DataMuseViewModel.SearchScope, search: String) async -> [DataMuseWord] {
        // The badges come from the word list database, which is still being built on a first launch.
        while await WordListDatabase.shared.lookupWords(["tail"]).isEmpty {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let words = answers["\(scope.queryParam)=\(search)"] ?? []
        return words.enumerated().map { DataMuseWord(word: $1, score: 1000 - $0) }
    }

    static func definitions(search: String) -> [DataMuseDefinition] {
        guard search == "tail" else { return [] }
        return [DataMuseDefinition(word: "tail", score: 1000, tags: ["query", "n", "v"], defs: [
            "n\tThe part of an animal that sticks out behind its body.",
            "n\tThe back or last part of something, such as a plane or a kite.",
            "n\tThe bright trail of gas and dust behind a comet.",
            "n\tThe side of a coin that does not show a head.",
            "v\tTo follow someone closely without being seen."
        ])]
    }

    static let answers: [String: [String]] = [
        "sp=?ai*": [
            "said", "rain", "main", "fair", "wait", "daily", "raise", "paint", "hair", "waiter",
            "saint", "tail", "faith", "sailor", "gain", "mail", "dairy", "fail", "waist", "paid",
            "fairy", "nail", "failure", "maintain", "faint", "daisy", "tailor", "haiku", "raisin",
            "naive", "maiden", "bait", "raincoat", "waive", "daintily", "mailbox"
        ],
        "rel_syn=tail": ["follow", "chase", "trail", "shadow", "rump", "rear", "end"],
        "rel_jja=tail": ["wind", "end", "lights", "feathers", "fin", "section"],
        "rel_jjb=tail": ["long", "short", "bushy", "forked", "white", "curly"],
        "rel_ant=tail": ["head"],
        "rel_hom=tail": ["tale"]
    ]
}

#if os(macOS)
import AppKit

/// Shows one window in a known size on a plain backdrop and tells the script when to capture it.
@MainActor
enum ScreenshotWindow {
    private static var backdrop: NSWindow?

    static func present(size: CGSize, prepare: (NSWindow) -> Void = { _ in }) async {
        var window: NSWindow?
        while window == nil {
            try? await Task.sleep(for: .milliseconds(100))
            window = NSApp.windows.first { $0.isVisible && $0.canBecomeMain }
        }
        guard let window, let screen = NSScreen.screens.max(by: { $0.backingScaleFactor < $1.backingScaleFactor }) else { return }

        let area = screen.visibleFrame
        window.setFrame(CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height), display: true)

        prepare(window)

        // Translucent parts of a window show what is behind it. Make that a plain
        // colour, never the desktop or another app.
        let dark = window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let backdrop = NSWindow(contentRect: window.frame.insetBy(dx: -120, dy: -120), styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.backgroundColor = dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)
        self.backdrop = backdrop

        window.orderFrontRegardless()
        backdrop.order(.below, relativeTo: window.windowNumber)
        drawAsActive(window)

        try? await Task.sleep(for: .seconds(1.5))
        print("SCREENSHOT_WINDOW \(window.windowNumber) \(ProcessInfo.processInfo.processIdentifier)")
        fflush(stdout)
    }

    /// Draws the window as if it were in front, with coloured buttons and full contrast.
    /// Really activating the app would take the keyboard away from whoever is using the Mac.
    private static func drawAsActive(_ window: NSWindow) {
        let yes: @convention(block) (AnyObject) -> Bool = { _ in true }
        for name in ["isKeyWindow", "isMainWindow", "_hasActiveAppearance", "_hasActiveControls", "_hasKeyAppearance", "hasKeyAppearance", "hasMainAppearance"] {
            guard let method = class_getInstanceMethod(type(of: window), Selector((name))) else { continue }
            class_replaceMethod(type(of: window), Selector((name)), imp_implementationWithBlock(yes), method_getTypeEncoding(method))
        }
        if let method = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.isActive)) {
            method_setImplementation(method, imp_implementationWithBlock(yes))
        }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        NotificationCenter.default.post(name: NSWindow.didBecomeMainNotification, object: window)
        window.contentView?.superview?.needsDisplay = true
    }
}

extension NSView {
    func firstDescendant<View: NSView>(_ type: View.Type) -> View? {
        for subview in subviews {
            if let match = subview as? View ?? subview.firstDescendant(type) { return match }
        }
        return nil
    }
}
#endif
#endif
