import SwiftUI

@available(iOS 16.0,*)
extension View {
    @ViewBuilder func floatingCapsule()->some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0,*) {
            self.glassEffect(.regular,in:Capsule())
        } else {self.background(.regularMaterial,in:Capsule())}
        #else
        self.background(.regularMaterial,in:Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.55),lineWidth:0.6))
            .shadow(color:.black.opacity(0.08),radius:14,y:4)
        #endif
    }
}

@available(iOS 16.0,*)
struct RichMessage:View {
    let source:String
    @Environment(\.openURL) private var openURL
    @State private var destination:URL?
    static func safe(_ value:String)->URL? {
        guard let url=URL(string:value),url.scheme=="https",let host=url.host,host.contains("."),
              url.user==nil,url.password==nil,!value.contains("\n") else{return nil}
        return url
    }
    private static let links=try? NSDataDetector(types:NSTextCheckingResult.CheckingType.link.rawValue)
    private func render(_ value:String)->Text {
        if value.contains("https://") {
            var line=AttributedString(value)
            for match in Self.links?.matches(in:value,range:NSRange(value.startIndex...,in:value)) ?? [] {
                guard let range=Range(match.range,in:value),let link=Self.safe(String(value[range])),
                    let lower=AttributedString.Index(range.lowerBound,within:line),
                    let upper=AttributedString.Index(range.upperBound,within:line) else {continue}
                line[lower..<upper].link=link
            }
            return Text(line)
        }
        guard var text=try? AttributedString(markdown:value,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace)) else{return Text(verbatim:value)}
        if text.runs.contains(where:{$0.link != nil}) {return Text(verbatim:value)}
        text.link=nil
        return Text(text)
    }
    var body:some View {
        let lines=source.components(separatedBy:"\n")
        return VStack(alignment:.leading,spacing:4){
            ForEach(lines.indices,id:\.self){i in
                let line=lines[i]
                if line.hasPrefix("["),line.hasSuffix(")"),let split=line.range(of:"](https://"),
                   let link=Self.safe(String(line[split.lowerBound...].dropFirst(2).dropLast())) {
                    Button {destination=link} label:{
                        HStack{
                            Text(verbatim:String(line[..<split.lowerBound].dropFirst())).bold()
                            Image(systemName:"arrow.up.right")
                        }.font(.subheadline).padding(.horizontal,16).frame(minHeight:38).background(.primary.opacity(0.08),in:Capsule())
                    }.buttonStyle(.plain)
                } else {render(line)}
            }
        }.environment(\.openURL,OpenURLAction {url in
            guard let safe=Self.safe(url.absoluteString) else{return .discarded}
            destination=safe
            return .handled
        }).confirmationDialog("Открыть сайт?",isPresented:Binding(get:{destination != nil},set:{if !$0 {destination=nil}}),titleVisibility:.visible,presenting:destination){url in
            Button("Открыть"){openURL(url)}
        } message:{url in Text(verbatim:url.absoluteString)}
    }
}

@available(iOS 16.0,*)
struct FormatDraft:View {
    @Binding var draft:String
    @State private var adding=false
    @State private var title=""
    @State private var link=""
    var body:some View {
        Menu {
            Group {
                Button("Жирный"){draft="**"+draft+"**"}
                Button("Курсив"){draft="_"+draft+"_"}
                Button("Зачёркнутый"){draft="~~"+draft+"~~"}
                Button("Моноширинный"){draft="`"+draft+"`"}
            }.disabled(draft.isEmpty)
            Button("Добавить кнопку со ссылкой"){adding=true}
        } label:{Image(systemName:"textformat").frame(width:38,height:40)}
        .accessibilityLabel("Форматировать сообщение")
        .alert("Кнопка в сообщении",isPresented:$adding){
            TextField("Название",text:$title)
            TextField("https://",text:$link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Добавить"){
                draft+=(draft.isEmpty ? "":"\n")+"["+title+"]("+link+")"
                link="";title=""
            }.disabled(title.isEmpty || title.contains("]") || title.contains("\n") || RichMessage.safe(link)==nil)
            Button("Отмена",role:.cancel){}
        }
    }
}

@available(iOS 16.0,*)
struct DayMarker:View {
    let seconds:Int
    var body:some View {
        let date=Date(timeIntervalSince1970:Double(seconds))
        return Text(Calendar.current.isDateInToday(date) ? "Сегодня" : date.formatted(.dateTime.day().month(.wide)))
            .font(.system(size:13,weight:.medium)).foregroundStyle(.white)
            .padding(.horizontal,9).padding(.vertical,4).background(.black.opacity(0.58),in:Capsule()).padding(.vertical,6)
    }
}
