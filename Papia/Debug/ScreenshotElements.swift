//
//  ScreenshotElements.swift
//  Papia
//
//  Draws single parts of the app on a transparent background for
//  Scripts/screenshots/make_elements.sh. Every part is the app's own view.
//  Nothing in this file exists in a Release build.
//

#if DEBUG && os(iOS)
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum ScreenshotElements {
    static let isRequested = ProcessInfo.processInfo.environment["PAPIA_ELEMENTS"] == "1"

    static func export() async {
        do {
            let model = DataMuseViewModel()
            words = await model.fetch(scope: model.searchScope, searchText: "?ai*")
            try await ElementExporter.export(elements, to: URL.documentsDirectory.appending(path: "elements"))
        } catch {
            fatalError("Could not export the elements: \(error.localizedDescription)")
        }
    }

    /// The results of the search in the screenshots, with their dictionary badges.
    private static var words: [DataMuseWord] = []

    private static func word(_ text: String) -> DataMuseWord {
        words.first { $0.word == text } ?? DataMuseWord(word: text, score: 0)
    }

    private static var elements: [Element] {
        [
            // Dictionary badges
            Element("badge-wordle", pixels: 1200, vector: true) { badge(.wordle) },
            Element("badge-scrabble", pixels: 1200, vector: true) { badge(.scrabble) },
            Element("badge-crossplay", pixels: 1200, vector: true) { badge(.crossPlay) },
            Element("badge-bongo", pixels: 1200, vector: true) { badge(.bongo) },
            Element("badges", pixels: 2000, vector: true) {
                HStack(spacing: 14) { ForEach(WordFilter.allCases) { badge($0) } }
            },
            Element("badges-tossed", pixels: 2000) { tossedBadges },

            // Search controls
            Element("key-any-letters", pixels: 1200, glassRadius: 18) { WildcardKey(label: "*") },
            Element("key-one-letter", pixels: 1200, glassRadius: 18) { WildcardKey(label: "?") },
            Element("key-vowel", pixels: 1200, glassRadius: 18) { WildcardKey(label: "@") },
            Element("key-anagram", pixels: 1200, glassRadius: 18) { WildcardKey(label: "//") },
            Element("filter-wordle", pixels: 1200, glassRadius: 100) { FilterPill(filter: .wordle, isOn: false) },
            Element("filter-wordle-on", pixels: 1200, glassRadius: 100) { FilterPill(filter: .wordle, isOn: true) },
            Element("filter-scrabble", pixels: 1200, glassRadius: 100) { FilterPill(filter: .scrabble, isOn: false) },

            // Words
            Element("word-row", pixels: 2000) { wordCard("saint") },
            Element("word-list", pixels: 2000) { wordList },
            Element("word-cards-stack", pixels: 2000) { wordStack },
            Element("definition-card", pixels: 2000) { definition },
            Element("tabs", pixels: 2000, vector: true) { tabs },
            Element("synonyms", pixels: 2000, vector: true) { synonyms }
        ]
    }

    // MARK: - Compositions

    private static func badge(_ filter: WordFilter) -> some View {
        Image(filter.imageName).resizable().scaledToFit().frame(width: 64, height: 64)
    }

    private static var tossedBadges: some View {
        let poses: [(angle: Double, y: CGFloat)] = [(-10, 4), (7, -8), (-5, 6), (11, -4)]
        return HStack(spacing: 4) {
            ForEach(Array(WordFilter.allCases.enumerated()), id: \.element) { index, filter in
                badge(filter)
                    .shadow(color: .black.opacity(0.25), radius: 5, y: 4)
                    .rotationEffect(.degrees(poses[index].angle))
                    .offset(y: poses[index].y)
            }
        }
        .padding(12)
    }

    /// The app's result row on the same card as its list.
    private static func wordCard(_ text: String) -> some View {
        WordView(word: word(text))
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(width: 330)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
            .compositingGroup()
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
    }

    private static var wordList: some View {
        let shown = ["daily", "paint", "waiter", "saint", "sailor"]
        return VStack(spacing: 0) {
            ForEach(shown, id: \.self) { text in
                WordView(word: word(text)).padding(.vertical, 12)
                if text != shown.last { Divider() }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
        .frame(width: 330)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
    }

    private static var wordStack: some View {
        VStack(spacing: 6) {
            wordCard("daily").rotationEffect(.degrees(-3)).offset(x: -14)
            wordCard("waiter").rotationEffect(.degrees(2)).offset(x: 12)
            wordCard("saint").rotationEffect(.degrees(-1.5)).offset(x: -6)
            wordCard("fairy").rotationEffect(.degrees(3)).offset(x: 16)
        }
        .padding(24)
    }

    private static var definition: some View {
        ForEach(ScreenshotState.definitions(search: "tail")) { DefinitionView(def: $0).frame(width: 360) }
    }

    private static var tabs: some View {
        HStack {
            NavigationPillTag(label: "Definition", isSelected: true)
            ForEach(DataMuseViewModel().relatedScopes) { NavigationPillTag(scope: $0, isSelected: false) }
        }
    }

    private static var synonyms: some View {
        HStack {
            ForEach(ScreenshotState.answers["rel_syn=tail"]!.prefix(5), id: \.self) { text in
                Button(text.capitalized) {}.buttonStyle(NavigationButtonStyle())
            }
        }
    }

    // MARK: - UIKit controls

    /// One key out of the app's wildcard toolbar.
    private struct WildcardKey: UIViewRepresentable {
        let label: String

        func makeUIView(context: Context) -> UIView {
            let toolbar = WildcardToolbarView()
            guard let key = toolbar.firstButton(titled: label) else { fatalError("No wildcard key \(label)") }
            key.removeFromSuperview()
            return key
        }

        func updateUIView(_ view: UIView, context: Context) {}

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
            CGSize(width: 36, height: 36)
        }
    }

    /// One button out of the app's filter bar.
    private struct FilterPill: UIViewRepresentable {
        let filter: WordFilter
        let isOn: Bool

        func makeUIView(context: Context) -> UIView {
            let bar = FilterBarView(viewModel: DataMuseViewModel())
            guard let button = bar.firstButton(titled: filter.label) else { fatalError("No filter \(filter.label)") }
            button.removeFromSuperview()
            button.isSelected = isOn
            return button
        }

        func updateUIView(_ view: UIView, context: Context) {}

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
            uiView.intrinsicContentSize
        }
    }
}

private extension UIView {
    func firstButton(titled title: String) -> UIButton? {
        for subview in subviews {
            if let button = subview as? UIButton, button.configuration?.title == title { return button }
            if let button = subview.firstButton(titled: title) { return button }
        }
        return nil
    }
}

// MARK: - Exporter

/// One object to draw by itself on a transparent background.
struct Element {
    let name: String
    /// Longest side of the object in pixels. Shadows come on top of that.
    var pixels: CGFloat = 1600
    /// Also save a PDF, for shapes that are pure vectors.
    var vector = false
    /// For views with a material or glass, which only a window can draw: the corner radius to cut them out with.
    var glassRadius: CGFloat?
    let view: AnyView

    init(_ name: String, pixels: CGFloat = 1600, vector: Bool = false, glassRadius: CGFloat? = nil, @ViewBuilder view: () -> some View) {
        self.name = name
        self.pixels = pixels
        self.vector = vector
        self.glassRadius = glassRadius
        self.view = AnyView(view())
    }
}

@MainActor
enum ElementExporter {
    /// Room for shadows. The script trims what is left over.
    private static let padding: CGFloat = 40

    /// Writes every element in light and dark to `folder`, then a file called `done`.
    static func export(_ elements: [Element], to folder: URL) async throws {
        for scheme in [ColorScheme.light, .dark] {
            let target = folder.appending(path: scheme == .light ? "light" : "dark")
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            for element in elements {
                if let radius = element.glassRadius {
                    try write(await snapshot(element, radius: radius, scheme: scheme), to: target.appending(path: "\(element.name).png"))
                    continue
                }
                let view = element.view.fixedSize().padding(padding)
                    .environment(\.colorScheme, scheme)
                    .tint(Color(.accent))
                    .accentColor(Color(.accent))
                let renderer = ImageRenderer(content: view)
                renderer.isOpaque = false
                // The first pass runs onAppear, the second one draws the result.
                _ = renderer.cgImage
                try await Task.sleep(for: .milliseconds(50))
                guard let size = renderer.cgImage.map({ CGSize(width: $0.width, height: $0.height) }) else {
                    throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "\(element.name) drew nothing"])
                }
                renderer.scale = element.pixels / (max(size.width, size.height) - 2 * padding)
                guard let image = renderer.cgImage.flatMap(sRGB) else {
                    throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "\(element.name) drew nothing"])
                }
                try write(image, to: target.appending(path: "\(element.name).png"))
                if element.vector {
                    writePDF(renderer, to: target.appending(path: "\(element.name).pdf"))
                }
            }
        }
        try Data().write(to: folder.appending(path: "done"))
    }

    /// Draws a view in a real window, on the plain system background, and cuts it out along its rounded corners.
    /// A window draws at the scale of the screen, so a small control is first enlarged to fill the screen.
    private static func snapshot(_ element: Element, radius: CGFloat, scheme: ColorScheme) async throws -> CGImage {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            throw CocoaError(.fileWriteUnknown)
        }
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        window.backgroundColor = .systemBackground
        let host = UIHostingController(rootView: element.view.fixedSize().ignoresSafeArea())
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        let size = host.sizeThatFits(in: CGSize(width: 2000, height: 2000))
        let zoom = max(1, min(400 / size.width, 600 / size.height))

        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        root.addChild(host)
        root.view.addSubview(host.view)
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        host.view.transform = CGAffineTransform(scaleX: zoom, y: zoom)
        try await Task.sleep(for: .milliseconds(300))
        sharpen(host.view, scale: window.screen.scale * zoom)
        try await Task.sleep(for: .milliseconds(700))

        let margin: CGFloat = 4
        let frame = CGRect(x: margin, y: margin, width: size.width * zoom, height: size.height * zoom)
        let canvas = CGSize(width: frame.width + 2 * margin, height: frame.height + 2 * margin)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            if radius >= size.height / 2 {
                context.cgContext.addPath(Capsule(style: .continuous).path(in: frame).cgPath)
                context.cgContext.clip()
            } else {
                UIBezierPath(roundedRect: frame, cornerRadius: radius * zoom).addClip()
            }
            let origin = CGPoint(x: window.bounds.midX - frame.width / 2, y: window.bounds.midY - frame.height / 2)
            window.drawHierarchy(in: window.bounds.offsetBy(dx: margin - origin.x, dy: margin - origin.y), afterScreenUpdates: true)
        }
        window.isHidden = true
        guard let drawn = image.cgImage.flatMap(sRGB) else { throw CocoaError(.fileWriteUnknown) }
        return drawn
    }

    /// Redraws text and icons for the size they have on screen.
    private static func sharpen(_ view: UIView, scale: CGFloat) {
        view.contentScaleFactor = scale
        view.layer.contentsScale = scale
        view.setNeedsDisplay()
        view.subviews.forEach { sharpen($0, scale: scale) }
    }

    /// SwiftUI may draw in another colour space. Every file is plain sRGB, so colours match everywhere.
    private static func sRGB(_ image: CGImage) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage()
    }

    private static func write(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func writePDF(_ renderer: ImageRenderer<some View>, to url: URL) {
        renderer.render { size, draw in
            // Without most of the padding, which is only there for shadows.
            var box = CGRect(x: 0, y: 0, width: size.width - 72, height: size.height - 72)
            guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            context.beginPDFPage(nil)
            context.translateBy(x: -36, y: -36)
            draw(context)
            context.endPDFPage()
            context.closePDF()
        }
    }
}
#endif
