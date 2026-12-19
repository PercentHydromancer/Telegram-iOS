import SwiftUI

enum DwelEmoji {
    static let categoryAnimations=["smiles","animals","food","activity","places","objects","symbols","flags"]
    static let tabs=["😀","🐶","🍏","⚽️","🚗","⌚️","🩷","🏳️"]
    static let groups:[[String]] = {
        guard let file=Bundle.main.url(forResource:"DwelEmoji",withExtension:"txt"),
              let raw=try? String(contentsOf:file,encoding:.utf8) else {return []}
        // Same eight blocks as EmojiPagerContentComponentStaticEmoji, retaining skin tones.
        let first=raw.replacingOccurrences(of:"\r\n",with:"\n").components(separatedBy:String(repeating:"=",count:41))[0]
        return first.trimmingCharacters(in:.whitespacesAndNewlines).components(separatedBy:"\n\n\n").prefix(8).map { block in
            block.components(separatedBy:"\"").enumerated().compactMap { index,value in index%2==1 && !value.isEmpty ? value:nil }
        }
    }()
    static let animated=["👋":"HandWaveEmoji","✨":"SparklesEmoji","💤":"ZzzEmoji","🗺️":"MapEmoji","✍️":"WriteEmoji","🔗":"MessageLinkEmoji","⭐":"PremiumStar","🎁":"GiftUnpack","🔥":"anim_flame_1",
        "🎂":"Cake","💎":"Diamond","🎉":"Celebrate","🎲":"Dice_Rolling",
        "⚽️":"Football_Bouncing","🏀":"Basketball_Bouncing","🎳":"Bowling_Aiming",
        "🎯":"Darts_Aiming","🚓":"PoliceCar","📍":"Location","🔍":"Loupe"]
}

@available(iOS 16.0,*)
struct EmojiPanel:View {
    @Binding var draft:String
    @Binding var shown:Bool
    let sendSticker:(String)->Void
    @State private var tab=0
    #if targetEnvironment(simulator)
    @State private var stickers=ProcessInfo.processInfo.arguments.contains("-DwelStickers")
    #else
    @State private var stickers=false
    #endif
    var body:some View {
        VStack(spacing:6) {
            if !stickers { HStack(spacing:0) {
                ForEach(DwelEmoji.tabs.indices,id:\.self) { i in
                    Button {tab=i} label:{DwelMotion(name:"emojicat_"+DwelEmoji.categoryAnimations[i]).frame(width:24,height:24).allowsHitTesting(false).accessibilityLabel(DwelEmoji.tabs[i]).frame(maxWidth:.infinity,minHeight:32).background(tab==i ? Color.blue.opacity(0.16):.clear,in:Circle())}
                }
                Button {tab=8} label:{bundledArt("DGOriginalStarMedium").resizable().scaledToFit().frame(width:24,height:24).accessibilityLabel("Анимированные эмодзи")}
                Button {shown=false} label:{Image(systemName:"xmark.circle.fill").foregroundColor(.secondary)}
            }}
            if stickers {
                ScrollView {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:80))]) {
                        ForEach(DwelSticker.names,id:\.self) { name in
                            Button {sendSticker(name)} label:{
                                DwelSticker(name:name).frame(width:76,height:76).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
            } else {ScrollView {
                if tab==8 {Text("Анимированные эмодзи DwelGram").font(.footnote)}
                let values=tab==8 ? DwelEmoji.animated.keys.sorted() : (DwelEmoji.groups.indices.contains(tab) ? DwelEmoji.groups[tab] : [])
                LazyVGrid(columns:[GridItem(.adaptive(minimum:tab==8 ? 58:36),spacing:3)],spacing:4) {
                    ForEach(values.indices,id:\.self) { i in
                        Button {draft += values[i]} label:{
                            if tab==8,let name=DwelEmoji.animated[values[i]] {
                                DwelMotion(name:name).frame(width:50,height:50).allowsHitTesting(false)
                            } else {Text(values[i]).font(.system(size:27)).frame(height:37)}
                        }.accessibilityLabel(values[i])
                    }
                }
            }.id(tab)}
            Picker("Панель",selection:$stickers) {
                Text("Эмодзи").tag(false)
                Text("Стикеры").tag(true)
            }.pickerStyle(.segmented)
        }.padding(9).frame(height:260).background(.regularMaterial)
    }
}
