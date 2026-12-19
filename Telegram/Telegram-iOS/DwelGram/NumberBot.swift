import SwiftUI

struct ChatWallpaper: View {
    @Environment(\.colorScheme) private var scheme
    @AppStorage("dwelWallpaper") private var wallpaper = 0
    @AppStorage("dwelIntensity") private var intensity = 0.16

    private static let patterns: [UIImage?] = ["Day","Classic"].map { name in
        guard let path = Bundle.main.path(forResource:name,ofType:"png") else { return nil }
        return UIImage(contentsOfFile:path)
    }

    var body: some View {
        let dark = scheme == .dark
        let colors = dark ? [0x142433,0x1c3443,0x1c2438] : [0xdbddbb,0x6ba587,0xd5d88d,0x88b884]
        LinearGradient(colors: colors.map { rgb in
            Color(red: Double(rgb >> 16)/255, green: Double((rgb >> 8) & 255)/255, blue: Double(rgb & 255)/255)
        }, startPoint: .topLeading, endPoint: .bottomTrailing)
        .overlay {
            if Self.patterns.indices.contains(wallpaper), let pattern = Self.patterns[wallpaper] {
                GeometryReader { geo in
                    (dark ? Color.white : Color.black)
                        .mask(Image(uiImage:pattern).resizable().scaledToFill()
                            .frame(width:geo.size.width,height:geo.size.height))
                        .opacity(intensity)
                }.clipped()
            }
        }
    }
}
