import SwiftUI

// Keep the incoming and outgoing thresholds and rubber band from
// ChatMessageBubbleItemNode.swipeToReplyGesture, including the 33pt reply control.
@available(iOS 16.0,*)
struct ReplySwipe:ViewModifier {
    let mine:Bool
    let animated:Bool
    let reply:()->Void
    @GestureState private var pull:CGFloat=0
    @State private var fired=false
    private var limit:CGFloat {mine ? 60:45}
    private var offset:CGFloat {
        guard pull>limit else {return pull}
        return min(180,limit+(1-1/((pull-limit)*0.004+1))*100)
    }
    private func distance(_ v:DragGesture.Value)->CGFloat {
        -v.translation.width>abs(v.translation.height)*1.6 ? -v.translation.width:0
    }
    func body(content:Content)->some View {
        content
            .offset(x:-offset)
            .background(alignment:.trailing) {
                if pull>0 {
                    bundledArt("DGReplyIcon").renderingMode(.template).resizable().scaledToFit()
                        .frame(width:22,height:22).foregroundStyle(.white).frame(width:33,height:33)
                        .background(Color.black.opacity(0.35),in:Circle())
                        .scaleEffect(min(1,pull/limit)).opacity(min(1,Double(pull/limit)))
                        .accessibilityHidden(true)
                }
            }
            .animation(animated && pull==0 ? .spring(response:0.29,dampingFraction:0.8):nil,value:pull)
            .simultaneousGesture(DragGesture(minimumDistance:22,coordinateSpace:.global)
                .updating($pull){v,s,_ in s=distance(v)}
                .onChanged {value in
                    if distance(value)>=limit && !fired {
                        UIImpactFeedbackGenerator(style:.medium).impactOccurred()
                        fired=true
                    }
                }
                .onEnded {value in if distance(value)>=limit {reply()} })
            .onChange(of:pull){if $0==0 {fired=false}}
            .accessibilityAction(named:Text("Ответить")){reply()}
    }
}

@available(iOS 16.0,*)
struct QuotedSnippet:View {
    let title:String
    let bodyText:String
    let accent:Color
    var compact=false
    var body:some View {
        VStack(alignment:.leading,spacing:1) {
            Text(title).font(.system(size:14,weight:.semibold)).foregroundColor(accent).lineLimit(1)
            Text(verbatim:bodyText).font(.system(size:14)).lineLimit(compact ? 1:2)
        }.padding(.vertical,4).padding(.leading,9).padding(.trailing,6)
            .background(accent.opacity(compact ? 0:0.095))
            .overlay(alignment:.leading){Rectangle().fill(accent).frame(width:3)}
            .clipShape(RoundedRectangle(cornerRadius:5))
    }
}

// Build the counters once from a bounded inbox page. The lower bound is marked
// explicitly if older unread items might have fallen outside that page.
struct DialogCounter {
    let count:Int
    let truncated:Bool
    var label:String {String(count)+(truncated ? "+":"")}
    static func snapshot(_ dialogs:[Letter],inbox:[Letter],seen:[String:Int],user:String)->[String:DialogCounter] {
        let first=inbox.first?.id ?? Int.max
        let recent=Dictionary(grouping:inbox.filter{$0.sender != user},by:{$0.address(for:user)})
        var result=[String:DialogCounter]()
        for item in dialogs where item.sender != user {
            let key=item.address(for:user)
            let through=seen[user+"|"+key] ?? -1
            guard item.id>through else {continue}
            let items=(recent[key] ?? []).filter{$0.id>through && $0.id<=item.id}
            let incomplete=(inbox.count==100 && first>through+1) || items.last?.id != item.id
            result[key]=DialogCounter(count:max(1,items.count),truncated:incomplete)
        }
        return result
    }
}

