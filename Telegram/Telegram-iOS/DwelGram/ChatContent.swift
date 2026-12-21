import SwiftUI

// Reserve the delivery stamp on the final line, leaving the full bubble width for earlier lines.
@available(iOS 16.0,*)
struct DGChatText:View {
    let source:String
    let seconds:Int
    let mine:Bool
    let size:CGFloat
    let green:Bool
    private static let formatter:DateFormatter={
        let f=DateFormatter()
        f.locale=Locale(identifier:"ru_RU")
        f.dateFormat="HH:mm"
        return f
    }()
    static func canRender(_ text:String)->Bool {
        !text.isEmpty && !text.contains("https://") && !text.contains("**") && !text.contains("~~")
            && !text.contains("_") && !text.contains("\u{60}") && !text.contains("](")
    }
    var body:some View {
        let clock=Self.formatter.string(from:Date(timeIntervalSince1970:Double(seconds)))
        let suffix=Text(verbatim:"  "+clock+(mine ? "     ":"")).font(.system(size:11)).foregroundColor(.clear)
        return (Text(verbatim:source).font(.system(size:size)) + suffix)
            .fixedSize(horizontal:false,vertical:true)
            .overlay(alignment:.bottomTrailing) {
                HStack(spacing:1) {
                    Text(clock)
                    if mine {Image(systemName:"checkmark").font(.system(size:11,weight:.medium))}
                }.font(.system(size:11)).foregroundColor(green ? Color(dgRGB:0x008c09).opacity(0.82):.secondary)
                    .fixedSize().offset(y:1).allowsHitTesting(false)
            }.accessibilityLabel(source+", "+clock)
    }
}

@available(iOS 16.0,*)
struct DGConversationInfo:View {
    let address:String
    let name:String
    let subtitle:String
    let verified:Bool
    let warning:String?
    let start:()->Void
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        DGPage(title:name) {
            HStack{GlassControl(system:"xmark",label:"Закрыть"){dismiss()};Spacer()}
        } content:{
            Portrait(name:name,side:100,identity:address)
            HStack {
                Text(name).font(.system(size:DGLayout.largeName,weight:.semibold)).lineLimit(2)
                if let warning {WarningMark(flag:warning)} else if verified {BadgeMark()}
            }.padding(.top,10)
            Text(subtitle).foregroundStyle(.secondary).padding(.bottom,24)
            DGCard {
                VStack(alignment:.leading,spacing:4){
                    Text(address.hasPrefix("@") ? "имя пользователя":"адрес чата").font(.subheadline).foregroundStyle(.secondary)
                    Text(address).foregroundColor(DGLayout.blue).textSelection(.enabled)
                }.frame(maxWidth:.infinity,alignment:.leading).padding(16)
                Divider().padding(.horizontal,16)
                ShareLink(item:address) {
                    HStack{DGIcon("NavShare",21);Text("Поделиться");Spacer()}.padding(.horizontal,16).frame(minHeight:52)
                }
            }
            if address.hasPrefix("@") {
                Button("Перезапустить бота"){dismiss();start()}.buttonStyle(DGPrimary()).padding(.top,24)
            }
        }
    }
}
