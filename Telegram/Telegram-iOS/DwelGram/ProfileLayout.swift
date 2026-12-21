import SwiftUI
#if !DWEL_IPA
import ProfileModel
#endif

// Shared with ProfileScreen. The preview target builds the same upstream sources.
enum DGLayout {
    static let inset=ProfileHeaderMetrics.cardHorizontalInset
    static let groupGap=ProfileHeaderMetrics.contentBottomSpacing
    static let cardGap=ProfileHeaderMetrics.cardSpacing
    static let avatar=ProfileHeaderMetrics.avatarSize
    static let blue=Color(dgRGB:0x0088ff)
    static let largeName=ProfileCollapseMetrics.nameFontSize
    static let keyGap=ProfileCollapseMetrics.barKeySpacing
    static let gray=Color(uiColor:UIColor { traits in
        traits.userInterfaceStyle == .dark ? .black : UIColor(red:239/255,green:239/255,blue:244/255,alpha:1)
    })
    static let surface=Color(uiColor:.secondarySystemGroupedBackground)
    static func profile(_ width:CGFloat,balance:Bool)->ProfileHeaderLayout {
        var input=ProfileHeaderLayoutInput(width:width,rowCenterY:26,sideInsetLeft:0,sideInsetRight:0,nameLineCount:1,
            hasLevel:false,buttonCount:0,cardRowHeights:[64])
        input.reservesButtonsBand=false
        if balance { input.balancePillSize=CGSize(width:155,height:ProfileMusicIslandMetrics.height) }
        return profileHeaderLayout(input)
    }
}

@available(iOS 16.0,*)
struct DGCard<Content:View>:View {
    @ViewBuilder let content:()->Content
    var body:some View {
        VStack(spacing:0){content()}
            .frame(maxWidth:.infinity)
            .background(DGLayout.surface)
            .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
    }
}

@available(iOS 16.0,*)
struct DGLine:View {
    let title,icon:String
    var value=""
    var disclosure=true
    var divider=true
    init(_ title:String,_ icon:String,_ value:String="",disclosure:Bool=true,divider:Bool=true){
        self.title=title;self.icon=icon;self.value=value;self.disclosure=disclosure;self.divider=divider
    }
    var body:some View {
        HStack(spacing:0){
            if icon=="Gram" {Gram.icon(30).padding(.trailing,15)} else {MenuGlyph(name:icon).padding(.trailing,15)}
            Text(title).foregroundColor(.primary).lineLimit(1).minimumScaleFactor(0.82).layoutPriority(1)
            Spacer(minLength:6)
            if !value.isEmpty { Text(value).lineLimit(1).foregroundStyle(.secondary).minimumScaleFactor(0.8) }
            if disclosure {
                Image(systemName:"chevron.right").font(.system(size:14,weight:.semibold)).foregroundStyle(.tertiary).padding(.leading,9)
            }
        }.font(.body).frame(minHeight:52).padding(.horizontal,16).contentShape(Rectangle())
        .overlay(alignment:.bottom){if divider {Divider().padding(.leading,60).padding(.trailing,16)}}
    }
}

@available(iOS 16.0,*)
struct DGChoice:View {
    var titles:[String]
    @Binding var index:Int
    var filled=true
    @AppStorage("dwelMotion") private var motion=true
    @Namespace private var choice
    @Environment(\.accessibilityReduceMotion) var reduce
    var body:some View {
        HStack(spacing:0) {
            ForEach(titles.indices,id:\.self){i in
                Button {
                    if i != index {index=i;UISelectionFeedbackGenerator().selectionChanged()}
                } label:{
                    Text(titles[i]).font(.system(size:15,weight:.medium)).lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal,filled ? 15:12).frame(height:filled ? 36:30)
                        .background {
                            if index==i { Capsule().fill(Color.secondary.opacity(0.16)).matchedGeometryEffect(id:"picked",in:choice) }
                        }.contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(index==i ? .isSelected:[])
            }
        }.padding(filled ? 4:3)
        .animation(reduce || !motion ? nil:.spring(response:0.31,dampingFraction:0.86),value:index)
        .background {
            if filled {Color.clear.floatingCapsule()}
        }
    }
}

@available(iOS 16.0,*)
struct DGPage<Bar:View,Content:View>:View {
    var title:String=""
    @ViewBuilder let bar:()->Bar
    @ViewBuilder let content:()->Content
    @State private var progress:CGFloat=0
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    var body:some View {
        ScrollView {
            VStack(spacing:0) {
                GeometryReader { proxy in
                    Color.clear.preference(key:DGPin.self,value:max(0,13-proxy.frame(in:.named("profilePage")).minY))
                }.frame(height:0)
                content()
            }.padding(.horizontal,DGLayout.inset).padding(.top,13).padding(.bottom,32)
        }.coordinateSpace(name:"profilePage")
        .onPreferenceChange(DGPin.self){next in
            let end=ProfileCollapseMetrics.suctionEnd
            let x=ProfileCurve.smooth(ProfileCurve.ramp(next,end-ProfileCollapseMetrics.titleMorph,end))
            if progress != x {progress=x}
        }
        .background(DGLayout.gray.ignoresSafeArea())
        .overlay(alignment:.top){
            ZStack {
                if progress>0 && !title.isEmpty {
                    Text(title).font(.system(size:ProfileCollapseMetrics.titleNameFontSize,weight:.semibold))
                        .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal,119)
                        .opacity(Double(progress))
                        .offset(y:reduce || !motion ? 0:ProfileCurve.mix(8,0,progress))
                        .allowsHitTesting(false)
                }
                bar()
            }.frame(maxWidth:.infinity,minHeight:52).padding(.horizontal,16)
            .background {if progress>0 {
                Rectangle().fill(.regularMaterial).ignoresSafeArea(edges:.top)
                    .opacity(Double(progress)).allowsHitTesting(false)
            }}
        }
        .toolbar(.hidden,for:.navigationBar)
        .scrollDismissesKeyboard(.interactively)
        .tint(DGLayout.blue)
    }
}

private struct DGPin:PreferenceKey {
    static var defaultValue:CGFloat=0
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=nextValue()}
}
