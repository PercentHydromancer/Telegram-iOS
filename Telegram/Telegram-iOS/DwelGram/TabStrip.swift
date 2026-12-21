import SwiftUI
#if !DWEL_IPA
import TabBarLayout
#endif

@available(iOS 16.0,*)
struct TabStrip:View {
    @Binding var selected:Int
    let person:DwelProfile?
    var unread=0
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @AppStorage("dwelMotion") private var motion=true
    @GestureState private var tracking:CGPoint?
    @State private var active:Int?
    private let order=[2,3,0,1]
    private let names=["Чаты","Настройки","Контакты","Звонки"]
    private let symbols=["TabChats","TabSettings","TabContacts","TabCalls"]

    private func select(_ tab:Int) {
        guard selected != tab else{return}
        UISelectionFeedbackGenerator().selectionChanged()
        selected=tab
    }
    private func item(_ i:Int,highlighted:Bool)->some View {
        Button {select(i)} label:{
            VStack(spacing:0){
                Group {
                    if i==1,let person {
                        Portrait(name:person.display,avatar:person.avatar,side:25,identity:person.number)
                    } else if active==i {
                        DwelMotion(name:symbols[i]).id(i)
                    } else {
                        bundledArt(symbols[i]).renderingMode(.template).resizable().scaledToFit()
                    }
                }.frame(width:32,height:32)
                    .overlay(alignment:.topTrailing) {
                        if i==0 && unread>0 {
                            Text(unread>999 ? "999+":String(unread)).font(.system(size:12,weight:.medium))
                                .foregroundStyle(.white).padding(.horizontal,5).frame(minWidth:18,minHeight:18)
                                .background(Color(dgRGB:0xff3b30),in:Capsule()).fixedSize().offset(x:13,y:-2)
                        }
                    }
                Text(names[i]).font(.system(size:10,weight:.medium)).lineLimit(1).minimumScaleFactor(0.82)
            }.foregroundColor(highlighted ? DGLayout.blue:.primary)
                .frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(names[i])
            .accessibilityValue(i==0 && unread>0 ? "Непрочитанных чатов "+String(unread):"")
            .accessibilityAddTraits(selected==i ? .isSelected:[])
    }
    private func panel(_ layout:TabBarItemsLayout)->some View {
        let frames=layout.itemFrames
        let hit=tracking.flatMap {tabBarItemIndex(at:$0,axis:.horizontal,itemFrames:frames)}
        let position=hit ?? order.firstIndex(of:selected) ?? 2
        let frame=frames[position]
        let drag=tracking.map { (origin:$0.x-frame.width/2-tabBarInnerInset,itemLength:frame.width) }
        let lens=tabBarLensSelectionFrame(axis:.horizontal,barSize:layout.size,selectedItemFrame:frame,drag:drag)
            .insetBy(dx:tabBarInnerInset,dy:tabBarInnerInset)
        return ZStack(alignment:.topLeading) {
            Capsule().fill(scheme == .dark ? Color.white.opacity(0.15):Color.black.opacity(0.07))
                .frame(width:lens.width,height:lens.height)
                .position(x:lens.midX,y:lens.midY)
                .animation(reduce || !motion || tracking != nil ? nil:.spring(response:0.31,dampingFraction:0.84),value:lens)
            ForEach(order.indices,id:\.self){ j in
                let left=j==0 ? 0:(frames[j-1].midX+frames[j].midX)/2
                let right=j==3 ? layout.size.width:(frames[j+1].midX+frames[j].midX)/2
                item(order[j],highlighted:j==position)
                    .frame(width:max(1,right-left),height:tabBarSystemItemThickness)
                    .position(x:(right+left)/2,y:frames[j].midY)
            }
        }.frame(width:layout.size.width,height:layout.size.height)
            .floatingCapsule().contentShape(Capsule())
            .simultaneousGesture(DragGesture(minimumDistance:8)
                .updating($tracking){event,state,_ in state=event.location}
                .onEnded {event in
                    guard abs(event.translation.width)>abs(event.translation.height),
                          let j=tabBarItemIndex(at:event.location,axis:.horizontal,itemFrames:frames) else{return}
                    select(order[j])
                })
    }
    var body: some View {
        GeometryReader {proxy in
            let layout=tabBarSystemItemsLayout(fittedItemWidths:[42,38,32,49],
                availableLength:max(200,proxy.size.width),hasAccessory:false,scale:scale)
            panel(layout)
        }.frame(height:tabBarSystemBarThickness)
            .padding(.horizontal,20).padding(.bottom,-6)
            .onChange(of:selected) {value in active=reduce || !motion ? nil:value}
            .task(id:active) {
                guard active != nil else{return}
                do {try await Task.sleep(nanoseconds:570000000); active=nil} catch {}
            }
    }
}
