import SwiftUI
import PhotosUI

@available(iOS 16.0,*)
struct PackPanel:View {
    let owner:String
    let choose:(String)->Void
    let custom:(Data)->Void
    @State private var pack=0
    @State private var ids:[String]=[]
    @AppStorage("dwelStickerHistory") private var saved=Data()
    private var history:[String:[String]] {
        (try? JSONDecoder().decode([String:[String]].self,from:saved)) ?? [:]
    }
    private var recent:[String] {
        let known=Set(DwelSticker.names+DwelSticker.gifts+DwelSticker.models)
        return (history[owner] ?? []).filter{known.contains($0)}
    }
    private var packs:[String] {
        switch pack {
        case 2:return DwelSticker.gifts
        case 3:return DwelSticker.models
        case 4:return recent
        default:return DwelSticker.names
        }
    }
    private func update(_ names:[String]){
        var records=history
        records[owner]=names
        if let data=try? JSONEncoder().encode(records) {saved=data}
    }
    private func select(_ name:String) {
        update(Array(([name]+recent.filter{$0 != name}).prefix(32)))
        choose(name)
    }
    private func sticker(_ name:String)->some View {
        Button {select(name)} label:{
            DwelSticker(name:name).frame(height:78).contentShape(Rectangle())
        }.buttonStyle(DGPressStyle())
            .contextMenu {
                Button {select(name)} label:{Label("Отправить",systemImage:"paperplane")}
                if pack==4 {
                    Button(role:.destructive){update(recent.filter{$0 != name})} label:{Label("Убрать из недавних",systemImage:"trash")}
                }
            } preview:{
                DwelSticker(name:name).frame(width:210,height:210).padding(24)
            }
    }
    @State private var photo:PhotosPickerItem?
    @State private var error=""
    private var folder:URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("stickers-"+owner,isDirectory:true)
    }
    private func reload() {
        ids=((try? FileManager.default.contentsOfDirectory(atPath:folder.path)) ?? []).filter{$0.hasSuffix(".jpg")}.sorted()
    }
    private func add() async {
        guard let photo else{return}
        defer {self.photo=nil}
        do {
            guard let raw=try await photo.loadTransferable(type:Data.self),let source=CGImageSourceCreateWithData(raw as CFData,nil),
                  let thumb=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:512] as CFDictionary),
                  let bytes=UIImage(cgImage:thumb).jpegData(compressionQuality:0.91) else {throw CocoaError(.fileReadCorruptFile)}
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            try bytes.write(to:folder.appendingPathComponent(UUID().uuidString+".jpg"),options:[.atomic,.completeFileProtection])
            reload();pack=1;error=""
        } catch {self.error=error.localizedDescription}
    }
    var body:some View {
        VStack(spacing:4) {
            HStack {
                if !recent.isEmpty {
                    Button {pack=4} label:{
                        Image(systemName:"clock").font(.title3).frame(width:34,height:34)
                            .background(pack==4 ? DGLayout.blue.opacity(0.13):.clear,in:Circle())
                    }.accessibilityLabel("Недавние стикеры")
                }
                ScrollView(.horizontal,showsIndicators:false){
                    DGChoice(titles:["Стикеры","Мои","Подарки","Коллекции"],index:$pack,filled:false)
                }
                PhotosPicker(selection:$photo,matching:.images) {Image(systemName:"plus.circle").font(.title2).frame(width:44,height:44)}.accessibilityLabel("Создать стикер")
            }
            if pack==4 && recent.isEmpty {Text("Нет недавних стикеров").font(.subheadline).foregroundStyle(.secondary)}
            if !error.isEmpty {Text(error).font(.caption).foregroundColor(.red)}
            ScrollView {
                if pack==1 && ids.isEmpty {Text("Нажмите +, чтобы создать стикер из фотографии. Набор хранится на этом устройстве.").font(.subheadline).padding()}
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:5),count:4),spacing:6) {
                    if pack==1 {
                        ForEach(ids,id:\.self) {id in
                            let url=folder.appendingPathComponent(id)
                            if let image=UIImage(contentsOfFile:url.path) {
                                Button {if let data=try? Data(contentsOf:url){custom(data)}} label:{
                                    Image(uiImage:image).resizable().scaledToFit().frame(height:78).clipShape(RoundedRectangle(cornerRadius:15))
                                }.contextMenu {
                                    Button("Удалить из набора",role:.destructive){
                                        do {try FileManager.default.removeItem(at:url);reload()} catch {self.error=error.localizedDescription}
                                    }
                                }
                            }
                        }
                    } else {
                        ForEach(packs,id:\.self) {name in sticker(name)}
                    }
                }
            }.id(pack)
        }.onAppear{reload()}.task(id:photo){await add()}
    }
}
