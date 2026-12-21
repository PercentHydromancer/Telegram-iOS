import SwiftUI
#if !DWEL_IPA
import class GlassBackgroundComponent.GlassBackgroundView
import struct ComponentFlow.ComponentTransition

// The native view owns both glass rendering paths, including the fallback on older iOS.
@available(iOS 16.0,*)
private final class DGPanelHost:UIView {
    let glass=GlassBackgroundView(frame:.zero)
    var dark=false {didSet {if oldValue != dark {setNeedsLayout()}}}
    override init(frame:CGRect) {
        super.init(frame:frame)
        isUserInteractionEnabled=false
        addSubview(glass)
    }
    required init?(coder:NSCoder){return nil}
    override func layoutSubviews(){
        super.layoutSubviews()
        guard bounds.width>0,bounds.height>0 else{return}
        glass.frame=bounds
        glass.update(size:bounds.size,cornerRadius:min(bounds.width,bounds.height)/2,isDark:dark,
                     tintColor:.init(kind:.panel),isInteractive:false,transition:.immediate)
    }
}

@available(iOS 16.0,*)
private struct DGPanel:UIViewRepresentable {
    @Environment(\.colorScheme) var scheme
    func makeUIView(context:Context)->DGPanelHost {DGPanelHost(frame:.zero)}
    func updateUIView(_ host:DGPanelHost,context:Context){host.dark=scheme == .dark}
}
#endif

@available(iOS 16.0,*)
extension View {
    @ViewBuilder func floatingCapsule()->some View {
        self.background {
            #if DWEL_IPA
            #if compiler(>=6.2)
            if #available(iOS 26.0,*) {
                Color.clear.glassEffect(.regular,in:Capsule()).allowsHitTesting(false)
            } else { DGPreviewPanel() }
            #else
            DGPreviewPanel()
            #endif
            #else
            DGPanel().allowsHitTesting(false)
            #endif
        }
    }

    func dgGrouped()->some View {
        self.scrollContentBackground(.hidden).background(DGLayout.gray)
            .environment(\.defaultMinListRowHeight,44).navigationBarTitleDisplayMode(.inline)
            .tint(DGLayout.blue)
    }
}

#if DWEL_IPA
@available(iOS 16.0,*)
private struct DGPreviewPanel:View {
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        Capsule().fill(.regularMaterial)
            .overlay(Capsule().strokeBorder(.white.opacity(scheme == .dark ? 0.18:0.80),lineWidth:0.8))
            .shadow(color:.black.opacity(0.10),radius:17,y:5).allowsHitTesting(false)
    }
}
#endif

@available(iOS 16.0,*)
struct DGIcon:View {
    let key:String
    var side:CGFloat
    init(_ key:String,_ side:CGFloat=30){self.key=key;self.side=side}
    var body:some View {
        bundledArt("DG"+key).renderingMode(.template).resizable().scaledToFit()
            .frame(width:side,height:side).accessibilityHidden(true)
    }
}

@available(iOS 16.0,*)
struct DGPrimary:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:17,weight:.semibold)).multilineTextAlignment(.center)
            .lineLimit(2).minimumScaleFactor(0.8).padding(.horizontal,16)
            .frame(maxWidth:.infinity,minHeight:52)
            .foregroundColor(enabled ? .white:Color(uiColor:.tertiaryLabel))
            .background(enabled ? DGLayout.blue:Color(uiColor:.quaternarySystemFill),in:Capsule())
            .contentShape(Capsule()).opacity(configuration.isPressed ? 0.83:1)
            .scaleEffect(configuration.isPressed && enabled && motion && !reduce ? 0.975:1)
            .animation(reduce || !motion ? nil:.spring(response:0.24,dampingFraction:0.84),value:configuration.isPressed)
    }
}

// Centre the title on the screen even when the controls on the two sides differ in width.
@available(iOS 16.0,*)
struct DGTopBar<Leading:View,Title:View,Trailing:View>:View {
    @ViewBuilder let leading:()->Leading
    @ViewBuilder let title:()->Title
    @ViewBuilder let trailing:()->Trailing
    var body:some View {
        ZStack {
            title().font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.77)
                .padding(.horizontal,70)
            HStack(spacing:12){leading();Spacer(minLength:0);trailing()}
        }.frame(maxWidth:.infinity,minHeight:52).padding(.horizontal,16)
    }
}

@available(iOS 16.0,*)
struct DGSearchField:View {
    @Binding var query:String
    var prompt="Поиск"
    @FocusState private var active:Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    private var expanded:Bool {active || !query.isEmpty}
    var body:some View {
        HStack(spacing:8) {
            ZStack {
                HStack(spacing:5) {
                    if expanded { DGIcon("NavSearch",23).foregroundStyle(.secondary) }
                    TextField(expanded ? prompt:"",text:$query)
                        .focused($active).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .submitLabel(.search).font(.system(size:17)).accessibilityLabel(prompt)
                    if !query.isEmpty {
                        Button {query="";active=true} label:{
                            Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary).frame(width:32,height:44)
                        }.accessibilityLabel("Очистить").buttonStyle(.plain)
                    }
                }.padding(.leading,11).padding(.trailing,6)
                if !expanded {
                    HStack(spacing:4){DGIcon("NavSearch",23);Text(prompt).font(.system(size:17)).lineLimit(1)}
                        .foregroundStyle(.secondary).allowsHitTesting(false).accessibilityHidden(true)
                }
            }.frame(maxWidth:.infinity,minHeight:44)
                .background(Color(uiColor:.tertiarySystemFill),in:Capsule())
                .contentShape(Capsule()).onTapGesture{active=true}
            if expanded {
                GlassControl(system:"xmark",label:"Закрыть поиск"){query="";active=false}
                    .transition(.scale(scale:0.75).combined(with:.opacity))
            }
        }.animation(reduce || !motion ? nil:.spring(response:0.29,dampingFraction:0.90),value:expanded)
    }
}

@available(iOS 16.0,*)
struct DGSheetHeader:View {
    let title:String
    var back=false
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        DGTopBar {
            GlassControl(system:back ? "chevron.left":"xmark",label:back ? "Назад":"Закрыть"){dismiss()}
        } title:{Text(title)} trailing:{EmptyView()}
    }
}
