import SwiftUI
#if !DWEL_IPA
import TelegramPresentationData
import AvatarPlaceholderColors
#endif

// Palette from TelegramPresentationData/Resources/PresentationResourcesSettings.swift.
extension Color {
    init(dgRGB value:Int) {
        self.init(red:Double(value >> 16)/255,green:Double((value >> 8)&255)/255,blue:Double(value & 255)/255)
    }
}

private let graphicCache:NSCache<NSString,UIImage> = {
    let cache=NSCache<NSString,UIImage>()
    cache.countLimit=160
    cache.totalCostLimit=28*1024*1024
    return cache
}()

func bundledArt(_ name:String) -> Image {
    if let image=graphicCache.object(forKey:name as NSString){return Image(uiImage:image)}
    if let url=Bundle.main.url(forResource:name,withExtension:"png"),
       let source=UIImage(contentsOfFile:url.path) {
        let pixels=source.cgImage.map{ bitmap in bitmap.bytesPerRow * bitmap.height } ?? 0
        graphicCache.setObject(source,forKey:name as NSString,cost:pixels)
        return Image(uiImage:source)
    }
    return Image(systemName:"circle")
}

@available(iOS 16.0,*)
struct MenuGlyph:View {
    let name:String
    var tint:Int {
        switch name {
        case "Privacy":return 0x929298
        case "Premium":return 0x9575ff
        case "PowerSaving":return 0xffb52b
        case "Business":return 0xee68ac
        case "Language":return 0xaf52de
        case "Data":return 0x34c759
        case "Folder":return 0x32ade6
        case "Gift":return 0x30b9cc
        case "Profile","Notifications":return 0xff453a
        case "Phone","ChangePhone":return 0x34c759
        case "Channel","Devices","Stars":return 0xff9f0a
        case "Brush","Appearance":return 0x32ade6
        case "Chatbot","Sticker":return 0xaf52de
        case "Link":return 0x5e5ce6
        case "Settings":return 0x8e8e93
        default:return 0x0a84ff
        }
    }
    var body:some View {
        let color=Color(dgRGB:tint)
        ZStack {
            RoundedRectangle(cornerRadius:8,style:.continuous).fill(color.gradient)
            if name=="Link" {
                Image(systemName:"at").font(.system(size:20,weight:.semibold)).foregroundColor(.white)
            } else {
                bundledArt("DG"+name).renderingMode(.template).resizable().scaledToFit().frame(width:22,height:22).foregroundColor(.white)
            }
        }.frame(width:30,height:30)
    }
}

@available(iOS 16.0,*)
struct MenuTitle:View {
    let title:String
    let icon:String
    init(_ title:String,_ icon:String){self.title=title;self.icon=icon}
    var body:some View {
        HStack(spacing:15) {
            MenuGlyph(name:icon)
            Text(title).foregroundColor(.primary)
        }.frame(maxWidth:.infinity,minHeight:36,alignment:.leading).contentShape(Rectangle())
    }
}

struct BubbleContour:Shape {
    let mine:Bool
    let above:Bool
    let below:Bool
    let radius:CGFloat
    func path(in rect:CGRect)->Path {
        let adjacent:MessageBubbleImageNeighbors = above ? (below ? .both : .bottom) : (below ? .top(side:false) : .none)
        let r=min(radius,rect.height/2,rect.width/2)
        let args=messageBubbleArguments(maxCornerRadius:r,minCornerRadius:min(r,7),incoming:false,neighbors:adjacent)
        let w=rect.width,h=rect.height
        var p=Path()
        p.move(to:CGPoint(x:0,y:r))
        p.addArc(tangent1End:.zero,tangent2End:CGPoint(x:w,y:0),radius:args.topLeftRadius)
        p.addArc(tangent1End:CGPoint(x:w,y:0),tangent2End:CGPoint(x:w,y:h),radius:args.topRightRadius)
        if args.drawTail && radius>6 {
            p.addLine(to:CGPoint(x:w,y:h-10))
            p.addQuadCurve(to:CGPoint(x:w+5,y:h),control:CGPoint(x:w,y:h-3))
            p.addQuadCurve(to:CGPoint(x:w-7,y:h-2),control:CGPoint(x:w-1,y:h))
            p.addQuadCurve(to:CGPoint(x:w-r,y:h),control:CGPoint(x:w-10,y:h))
        } else {
            p.addArc(tangent1End:CGPoint(x:w,y:h),tangent2End:CGPoint(x:0,y:h),radius:args.bottomRightRadius)
        }
        p.addArc(tangent1End:CGPoint(x:0,y:h),tangent2End:.zero,radius:args.bottomLeftRadius)
        p.closeSubpath()
        return mine ? p : p.applying(CGAffineTransform(a:-1,b:0,c:0,d:1,tx:w,ty:0))
    }
}

func peerGradient(_ value:String)->LinearGradient {
    let hash=value.utf8.reduce(0){($0 * 31 + Int($1)) % 65521}
    let palette=avatarPlaceholderGradientColors[hash % avatarPlaceholderGradientColors.count]
    return LinearGradient(colors:palette.map{Color(uiColor:$0)},startPoint:.bottom,endPoint:.top)
}

struct BadgeMark:View {
    var body:some View {
        ZStack {
            bundledArt("DGPeerVerifiedIconBackground").renderingMode(.template).resizable().scaledToFit().foregroundColor(DGLayout.blue)
            bundledArt("DGPeerVerifiedIconForeground").renderingMode(.template).resizable().scaledToFit().foregroundColor(.white)
        }.frame(width:17,height:17).accessibilityLabel("Подтверждённый канал")
    }
}

@available(iOS 16.0,*)
struct GlassControl:View {
    var icon:String?=nil
    var text:String?=nil
    var system:String?=nil
    var accent=false
    let label:String
    let action:()->Void
    private var navigationIcon:String? {
        switch system {
        case "plus":return "NavAdd"
        case "checkmark":return "NavDone"
        case "chevron.left":return "NavBack"
        case "xmark":return "NavClose"
        case "line.3.horizontal.decrease":return "NavSort"
        case "info.circle":return "NavInfo"
        case "square.and.arrow.up":return "NavShare"
        default:return nil
        }
    }
    var body:some View {
        Button(action:action) {
            Group {
                if let nav=navigationIcon {
                    DGIcon(nav,30)
                } else if let icon {
                    DGIcon(icon,icon=="QrButtonIcon" ? 22:26)
                } else if let system {
                    Image(systemName:system).font(.system(size:20))
                } else {
                    Text(text ?? label).font(.system(size:17,weight:.medium)).padding(.horizontal,12)
                }
            }
            .frame(minWidth:44,minHeight:44)
            .foregroundColor(accent ? .white : .primary)
            .background {if !accent {Color.clear.floatingCapsule()}}
            .background(accent ? DGLayout.blue : .clear,in:Capsule())
            .contentShape(Capsule())
        }.buttonStyle(DGPressStyle()).accessibilityLabel(label)
    }
}

@available(iOS 16.0,*)
struct DGPressStyle:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.83:1)
            .scaleEffect(configuration.isPressed && motion && !reduce ? 0.95:1)
            .animation(reduce || !motion ? nil:.spring(response:0.23,dampingFraction:0.77),value:configuration.isPressed)
    }
}
