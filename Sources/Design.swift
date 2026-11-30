import AppKit
import CoreText
import SwiftUI

enum Palette {
    static let ink = Color(rgb: 0x171715)
    static let muted = Color(rgb: 0x555149)
    static let surface = Color(rgb: 0xFFFDF4)
    static let track = Color(rgb: 0xE7E1D3)
    static let planned = Color(rgb: 0xA9A69E)
    static let yellow = Color(rgb: 0xFFE02B)
    static let lime = Color(rgb: 0xC9F54A)
    static let violet = Color(rgb: 0xDDD2FF)
    static let orange = Color(rgb: 0xFF794D)
    static let swatches = [yellow, lime, violet, orange]
}

private extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

enum Art: String {
    case coffee, boxing, analytics

    var crop: (width: CGFloat, height: CGFloat, right: CGFloat, top: CGFloat,
               scaleX: CGFloat, scaleY: CGFloat, left: CGFloat, imageTop: CGFloat) {
        switch self {
        case .coffee: (148, 98, 0, 2, 1.2365, 1.8673, -0.1081, -0.2502)
        case .boxing: (139, 149, 5, -23.11, 1.546, 1.5322, -0.2348, 0.001)
        case .analytics: (212, 102, 10, 1.8, 1.0946, 1.5588, 0.0012, -0.1158)
        }
    }

    var view: some View {
        let c = crop
        return ZStack(alignment: .topLeading) {
            asset("opossum-" + rawValue, extension: "png")?
                .resizable()
                .frame(width: c.width * c.scaleX, height: c.height * c.scaleY)
                .offset(x: c.width * c.left, y: c.height * c.imageTop)
        }
        .frame(width: c.width, height: c.height, alignment: .topLeading)
        .clipped()
        .offset(x: -c.right, y: c.top)
        .accessibilityHidden(true)
    }
}

private var resourceBundle: Bundle {
    #if SWIFT_PACKAGE
    return .module
    #else
    return .main
    #endif
}

func asset(_ name: String, extension ext: String) -> Image? {
    guard let url = resourceBundle.url(forResource: name, withExtension: ext, subdirectory: "assets"),
          let image = NSImage(contentsOf: url) else { return nil }
    return Image(nsImage: image)
}

func registerFonts() {
    if let url = resourceBundle.url(forResource: "Anton-Regular", withExtension: "ttf", subdirectory: "assets") {
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
}

func displayFont(_ size: CGFloat) -> Font {
    .custom("Anton-Regular", size: size, relativeTo: .largeTitle)
}

struct Banner: View {
    var title: String
    var date: Date? = nil
    var color: Color
    var art: Art

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Rectangle().fill(color)
            if let grid = asset("imgBackgroundGrid", extension: "svg") {
                grid.resizable().frame(height: 100)
            } else {
                Canvas { context, size in
                    var grid = Path()
                    for x in stride(from: 0.0, to: size.width, by: 24) {
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    for y in stride(from: 0.0, to: size.height, by: 24) {
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(grid, with: .color(Palette.ink.opacity(0.13)), lineWidth: 1)
                }
            }
            art.view
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(displayFont(43)).lineLimit(1).minimumScaleFactor(0.55)
                    .accessibilityAddTraits(.isHeader)
                if let date {
                    Text(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                        .font(.system(size: 14, weight: .semibold))
                }
            }
            .padding(.leading, 17)
            .padding(.trailing, art.crop.width + art.crop.right + 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(height: 100)
        .clipped()
        .overlay(Rectangle().strokeBorder(Palette.ink, lineWidth: 2))
    }
}

struct Panel: ViewModifier {
    var color = Palette.surface
    var radius = 3.0
    var depth = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if radius >= 22 {
            decorated(content, with: Capsule())
        } else {
            decorated(content, with: RoundedRectangle(cornerRadius: radius))
        }
    }

    private func decorated<S: InsettableShape>(_ content: Content, with shape: S) -> some View {
        content
            .background(shape.fill(color))
            .background(alignment: .topLeading) {
                if depth { shape.fill(Palette.ink).offset(x: 4, y: 5) }
            }
            .overlay(shape.strokeBorder(Palette.ink, lineWidth: 2))
    }
}

extension View {
    func panel(_ color: Color = Palette.surface, radius: Double = 3, depth: Bool = false) -> some View {
        modifier(Panel(color: color, radius: radius, depth: depth))
    }

    func inputStyle() -> some View {
        self.padding(9).frame(maxWidth: .infinity, alignment: .leading).panel()
    }
}

struct PopButton: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 10)
            .panel(primary ? Palette.yellow : Palette.surface, depth: primary && !configuration.isPressed)
            .offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
    }
}

struct Track: View {
    let actual: Int
    var target: Int? = nil
    var color = Palette.lime

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                if let target, target > actual {
                    Capsule().fill(Palette.planned).frame(width: proxy.size.width * Double(target) / 100)
                }
                Capsule().fill(color).frame(width: proxy.size.width * Double(actual) / 100)
            }
        }
        .frame(height: 9)
        .accessibilityHidden(true)
    }
}

struct Field<Content: View>: View {
    var title: String
    var error: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 14, weight: .semibold))
            content.accessibilityLabel(title)
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
