import SwiftUI
import CoreImage

@available(iOS 16.0,*)
struct ProfileQR:View {
    let number:String
    var code:UIImage? {
        guard let filter=CIFilter(name:"CIQRCodeGenerator") else{return nil}
        filter.setValue(Data(("DwelGram "+number).utf8),forKey:"inputMessage")
        guard let output=filter.outputImage?.transformed(by:CGAffineTransform(scaleX:10,y:10)),
              let image=CIContext().createCGImage(output,from:output.extent) else{return nil}
        return UIImage(cgImage:image)
    }
    var body:some View {
        ScrollView {
            VStack(spacing:18) {
            if let code {
                Image(uiImage:code).interpolation(.none).resizable().scaledToFit().frame(width:240,height:240).padding().background(.white,in:RoundedRectangle(cornerRadius:20))
            }
            Text(displayPhone(number)).font(.title2.bold()).textSelection(.enabled)
            ShareLink(item:"DwelGram "+number){
                HStack{DGIcon("NavShare",22);Text("Поделиться номером")}
            }.buttonStyle(DGPrimary())
            }.padding(.horizontal,24).padding(.top,16).padding(.bottom,24)
        }.background(DGLayout.gray)
            .safeAreaInset(edge:.top,spacing:0){DGSheetHeader(title:"QR-код").padding(.top,8)}
            .toolbar(.hidden,for:.navigationBar).presentationDetents([.height(515),.large])
    }
}
