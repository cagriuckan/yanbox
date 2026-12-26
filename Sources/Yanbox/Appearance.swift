import SwiftUI
import ImageIO

enum PanelTheme: String, Codable, CaseIterable {
    case aurora, dusk, ocean, graphite
    var label: String {
        switch self {
        case .aurora: L("Aurora", "Kutup ışıkları")
        case .dusk: L("Dusk", "Alacakaranlık")
        case .ocean: L("Ocean", "Okyanus")
        case .graphite: L("Graphite", "Grafit")
        }
    }
    var colors: [Color] {
        switch self {
        case .aurora: [.indigo, .teal, .purple]
        case .dusk: [.purple, .orange, .pink]
        case .ocean: [.blue, .mint, .cyan]
        case .graphite: [.gray, .gray, .gray]
        }
    }
}

enum CardFinish: String, Codable, CaseIterable {
    case glass, gradient, solid, photo
    var label: String {
        switch self {
        case .glass: L("Glass", "Cam")
        case .gradient: L("Gradient", "Geçiş")
        case .solid: L("Solid", "Düz renk")
        case .photo: L("Image", "Görsel")
        }
    }
}

struct CardAppearance: Codable, Equatable {
    var name = ""
    var symbol = ""
    var finish = CardFinish.glass
    var tint: Int?
    var imagePath: String?
    static let palette: [Color] = [.indigo, .purple, .pink, .red, .orange, .yellow, .mint, .teal, .cyan, .blue, .gray]
    var color: Color? {
        guard let tint, Self.palette.indices.contains(tint) else { return nil }
        return Self.palette[tint]
    }

    func title(_ card: CardID) -> String {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? card.title : clean
    }
}

struct Backdrop: View {
    let theme: PanelTheme
    var body: some View {
        let colors = theme.colors
        GeometryReader { geo in
            let scale = max(geo.size.width, geo.size.height)
            ZStack {
                Color(red: 0.032, green: 0.044, blue: 0.08)
                RadialGradient(colors: [colors[0].opacity(0.63), .clear],
                               center: .init(x: 0.05, y: 0.08), startRadius: 0, endRadius: scale * 0.54)
                RadialGradient(colors: [colors[1].opacity(0.45), .clear],
                               center: .init(x: 0.94, y: 0.27), startRadius: 0, endRadius: scale * 0.48)
                RadialGradient(colors: [colors[2].opacity(0.38), .clear],
                               center: .init(x: 0.48, y: 1.12), startRadius: 0, endRadius: scale * 0.42)
                if theme == .graphite { Color.black.opacity(0.63) }
            }
        }.ignoresSafeArea()
    }
}

struct GlassSurface<S: InsettableShape>: View {
    let shape: S
    var appearance = CardAppearance()
    var toolbar = false
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        let color = appearance.color ?? .indigo
        ZStack {
            switch appearance.finish {
            case .glass:
                if opaque {
                    Color(white: 0.115)
                } else {
                    Rectangle().fill(.ultraThinMaterial).opacity(toolbar ? 1 : 0.24)
                    Color.black.opacity(toolbar ? 0.28 : 0.32)
                    LinearGradient(colors: [.white.opacity(0.125), .white.opacity(0.045)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                if let tone = appearance.color { tone.opacity(0.22) }
            case .solid:
                color.overlay(.black.opacity(0.62))
            case .gradient:
                LinearGradient(colors: [color.opacity(0.93), .black.opacity(0.77)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(.black.opacity(0.35))
            case .photo:
                Color(white: 0.09)
                if let path = appearance.imagePath { CardPhoto(path: path) }
                (appearance.color ?? .black).opacity(appearance.color == nil ? 0 : 0.24)
                LinearGradient(colors: [.black.opacity(0.52), .black.opacity(0.70)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.09),
            .white.opacity(0.05), .white.opacity(0.19)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .shadow(color: .black.opacity(0.23), radius: toolbar ? 12 : 6, y: 4)
        .allowsHitTesting(false)
    }
}

private struct CardPhoto: View {
    let path: String
    @State private var image: NSImage?
    var body: some View {
        GeometryReader { geo in
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
            }
        }.task(id: path) {
            image = nil
            let file = URL(fileURLWithPath: path)
            let thumbnail = await Task.detached(priority: .utility) { () -> CGImage? in
                guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 1600, kCGImageSourceCreateThumbnailWithTransform: true]
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            }.value
            if let thumbnail, !Task.isCancelled { image = NSImage(cgImage: thumbnail, size: .zero) }
        }
    }
}
