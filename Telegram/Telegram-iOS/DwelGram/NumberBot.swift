import SwiftUI
#if !DWEL_IPA
import GradientBackground
import Display
#endif

// The four anchor colours from DefaultDayPresentationTheme.defaultBuiltinWallpaperGradientColors.
private func chatPalette(_ dark:Bool)->[UIColor] {
    let colors=dark ? [0x142433,0x1c3443,0x1c2438,0x203045] : [0xdbddbb,0x6ba587,0xd5d88d,0x88b884]
    return colors.map{UIColor(Color(dgRGB:$0))}
}
#if !DWEL_IPA
private final class DGGradientHost:UIView {
    let gradient=GradientBackgroundNode(colors:chatPalette(false),useSharedAnimationPhase:true,adjustSaturation:true)
    var phase:Int?
    override init(frame:CGRect){
        super.init(frame:frame)
        addSubview(gradient.view)
    }
    required init?(coder:NSCoder){return nil}
    override func layoutSubviews(){
        super.layoutSubviews()
        guard bounds.width>0 && bounds.height>0 else{return}
        gradient.frame=bounds
        gradient.updateLayout(size:bounds.size,transition:.immediate,extendAnimation:false,backwards:false,completion:{})
    }
}
private struct ChatGradient:UIViewRepresentable {
    let dark:Bool
    let phase:Int
    func makeUIView(context:Context)->DGGradientHost { DGGradientHost(frame:.zero) }
    func updateUIView(_ host:DGGradientHost,context:Context){
        host.gradient.updateColors(colors:chatPalette(dark))
        if let old=host.phase,old != phase {
            host.gradient.animateEvent(transition:.animated(duration:0.52,curve:.easeInOut),extendAnimation:false,backwards:false,completion:{})
        }
        host.phase=phase
    }
}
#else
// The lightweight simulator target does not link AsyncDisplayKit. Use the same position map,
// swirl and cubic falloff as GradientBackground/Sources/SoftwareGradientBackground.swift.
private struct ChatGradient:View {
    let dark:Bool
    let phase:Int
    static let cache=NSCache<NSString,UIImage>()
    private func render()->UIImage {
        let key="\(dark)-\(phase%8)" as NSString
        if let cached=Self.cache.object(forKey:key){return cached}
        let colors=chatPalette(dark).map{ c -> SIMD3<Float> in
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0
            c.getRed(&r,green:&g,blue:&b,alpha:nil)
            return SIMD3(Float(r),Float(g),Float(b))*255
        }
        let points:[SIMD2<Float>]=[[0.8,0.9],[0.6,0.8],[0.35,0.75],[0.25,0.4],[0.2,0.1],[0.4,0.2],[0.65,0.25],[0.75,0.6]]
        let width=72,height=144
        var rgba=[UInt8](repeating:255,count:width*height*4)
        for y in 0..<height {
            for x in 0..<width {
                let dx=Float(x)/Float(width)-0.5,dy=Float(y)/Float(height)-0.5
                let t:Float=0.784*(dx*dx+dy*dy)
                let u=max(0,min(1,0.5+dx*cos(t)-dy*sin(t)))
                let v=max(0,min(1,0.5+dx*sin(t)+dy*cos(t)))
                var color=SIMD3<Float>.zero
                var weight:Float=0
                for i in 0..<4 {
                    let p=points[(i*2+8-phase%8)%8]
                    let a=max(0,0.92-hypotf(u-p.x,v-p.y))
                    let w=a*a*a
                    color += colors[i]*w
                    weight += w
                }
                for i in 0..<3 {rgba[(y*width+x)*4+i]=UInt8(clamping:Int(color[i]/max(weight,0.00001)))}
            }
        }
        guard let provider=CGDataProvider(data:Data(rgba) as CFData),
              let image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else{return UIImage()}
        let result=UIImage(cgImage:image)
        Self.cache.setObject(result,forKey:key)
        return result
    }
    var body:some View {Image(uiImage:render()).resizable().id(phase).transition(.opacity)}
}
#endif

struct ChatWallpaper: View {
    var phase=0
    @Environment(\.colorScheme) private var scheme
    @AppStorage("dwelWallpaper") private var wallpaper = 0
    @AppStorage("dwelIntensity") private var intensity = 0.16
    private static let patterns: [UIImage?] = ["Day","Classic"].map { name in
        guard let path=Bundle.main.path(forResource:name,ofType:"png") else{return nil}
        return UIImage(contentsOfFile:path)
    }
    var body: some View {
        let dark=scheme == .dark
        ChatGradient(dark:dark,phase:phase)
            .saturation(dark ? 1:1.26)
            .overlay {
                if Self.patterns.indices.contains(wallpaper),let pattern=Self.patterns[wallpaper] {
                    GeometryReader { geo in
                        (dark ? Color.white:Color.black)
                            .mask(Image(uiImage:pattern).resizable().scaledToFill()
                                .frame(width:geo.size.width*1.24,height:geo.size.height*1.24)
                                .position(x:geo.size.width*0.5,y:geo.size.height*0.5))
                            .opacity(intensity)
                    }.clipped()
                }
            }.allowsHitTesting(false)
    }
}
