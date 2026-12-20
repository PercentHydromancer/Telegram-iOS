import SwiftUI

@available(iOS 16.0,*)
struct TabStrip:View {
    @Binding var selected:Int
    let person:DwelProfile?
    var unread=0
    @Namespace private var transition
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("dwelMotion") private var motion=true
    @State private var active:Int?
    private let names=["Чаты","Настройки","Контакты","Звонки"]
    private let symbols=["TabChats","TabSettings","TabContacts","TabCalls"]

    var body: some View {
        HStack(spacing:0) {
            ForEach([2,3,0,1],id:\.self) { i in
                Button {
                    if selected != i {
                        withAnimation(reduce || !motion ? nil : .spring(response:0.31,dampingFraction:0.8)) {
                            selected=i
                            active=reduce || !motion ? nil : i
                        }
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                } label:{
                    VStack(spacing:2) {
                        Group {
                            if i==1,let person {
                                Portrait(name:person.display,avatar:person.avatar,side:25,identity:person.number)
                            } else if active==i {
                                DwelMotion(name:symbols[i]).id(i)
                            } else {
                                bundledArt(symbols[i]).renderingMode(.template).resizable().scaledToFit()
                            }
                        }.frame(width:26,height:26)
                        .overlay(alignment:.topTrailing){
                            if i==0 && unread>0 {
                                Text(String(unread)).font(.system(size:12,weight:.medium)).foregroundStyle(.white).padding(.horizontal,5).frame(minWidth:19,minHeight:19).background(Color.red,in:Capsule()).offset(x:15,y:-5)
                            }
                        }
                        Text(names[i]).font(.system(size:10.5,weight:.medium)).lineLimit(1).minimumScaleFactor(0.75)
                    }.foregroundColor(selected==i ? DGLayout.blue : .primary)
                        .frame(maxWidth:.infinity).frame(height:54)
                        .background {
                            if selected==i {
                                Capsule().fill(Color.secondary.opacity(0.18)).matchedGeometryEffect(id:"tab",in:transition)
                            }
                        }.contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(selected==i ? .isSelected : [])
            }
        }.padding(4).floatingCapsule()
            .overlay(Capsule().stroke(.white.opacity(0.65),lineWidth:0.7))
            .shadow(color:.black.opacity(0.09),radius:14,y:4)
            .padding(.horizontal,20).padding(.bottom,-6)
            .task(id:active) {
                guard active != nil else{return}
                do {try await Task.sleep(nanoseconds:570000000); active=nil} catch {}
            }
    }
}
