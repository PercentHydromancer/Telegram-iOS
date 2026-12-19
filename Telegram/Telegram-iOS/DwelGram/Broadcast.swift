import SwiftUI
import AVKit

enum Broadcast {
    static let prefix="Прямой эфир\n"
    static func parse(_ body:String)->URL? {
        guard body.hasPrefix(prefix),let url=URL(string:String(body.dropFirst(prefix.count))),
              url.scheme=="https",url.host != nil,url.user==nil,url.password==nil,
              url.pathExtension.lowercased()=="m3u8" else{return nil}
        return url
    }
}

@available(iOS 16.0,*)
struct BroadcastLink:View {
    let url:URL
    @State private var player:AVPlayer?
    var body:some View {
        Button {player=AVPlayer(url:url)} label:{
            VStack(alignment:.leading) {
                Label("Смотреть эфир",systemImage:"dot.radiowaves.left.and.right")
                Text(url.host ?? "").font(.caption).lineLimit(1)
            }
        }
        .sheet(isPresented:Binding(get:{player != nil},set:{if !$0 {player?.pause();player=nil}})) {
            if let player {
                VideoPlayer(player:player).onAppear{player.play()}.onDisappear{player.pause()}
            }
        }
    }
}
