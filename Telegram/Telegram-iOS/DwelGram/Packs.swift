import SwiftUI
import PhotosUI

@available(iOS 16.0,*)
struct PackPanel:View {
    let owner:String
    let choose:(String)->Void
    let custom:(Data)->Void
    @State private var pack=0
    @State private var ids:[String]=[]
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
                Picker("Наборы",selection:$pack) {
                    Text("DwelGram").tag(0)
                    Text("Мои").tag(1)
                    Text("Подарки").tag(2)
                }.pickerStyle(.segmented)
                PhotosPicker(selection:$photo,matching:.images) {Image(systemName:"plus.circle").font(.title2).frame(width:44,height:44)}.accessibilityLabel("Создать стикер")
            }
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
                        ForEach(pack==0 ? DwelSticker.names:["GiftUnpack","GiftUpgraded","Cake","Diamond","PremiumStar","Celebrate"],id:\.self) {name in
                            Button {choose(name)} label:{DwelSticker(name:name).frame(height:78).contentShape(Rectangle())}.buttonStyle(.plain)
                        }
                    }
                }
            }.id(pack)
        }.onAppear{reload()}.task(id:photo){await add()}
    }
}
