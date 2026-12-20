import SwiftUI
import SceneKit

// The star2 scene in PremiumUI and the gradient stops of StarsIntroScreen.
@available(iOS 16.0,*)
struct StarScene:UIViewRepresentable {
    let avatarOnly:Bool
    @Environment(\.accessibilityReduceMotion) var reduce
    @AppStorage("dwelMotion") var motion=true
    func makeUIView(context:Context)->SCNView {
        let view=SCNView(frame:.zero)
        view.isOpaque=false
        view.backgroundColor = .clear
        view.preferredFramesPerSecond=30
        view.antialiasingMode = .multisampling2X
        view.isUserInteractionEnabled=false
        view.accessibilityElementsHidden=true
        guard let file=Bundle.main.url(forResource:"Star",withExtension:"scene",subdirectory:"Animations"),
              let data=try? Data(contentsOf:file),let source=SCNSceneSource(data:data,options:nil),
              let scene=source.scene(options:nil),
              let star=scene.rootNode.childNode(withName:"star",recursively:true) else{
            if !avatarOnly,let url=Bundle.main.url(forResource:"DGOriginalStarMedium",withExtension:"png"){
                let fallback=UIImageView(image:UIImage(contentsOfFile:url.path))
                fallback.frame=CGRect(x:0,y:0,width:116,height:116)
                fallback.contentMode = .scaleAspectFit
                fallback.autoresizingMask=[.flexibleLeftMargin,.flexibleRightMargin,.flexibleTopMargin,.flexibleBottomMargin]
                view.addSubview(fallback)
            }
            return view
        }
        star.isHidden=avatarOnly
        let image=UIGraphicsImageRenderer(size:CGSize(width:256,height:256)).image{ ctx in
            let colors=[0xe57d02,0xf09903,0xf9b004,0xfdd219].map{UIColor(Color(dgRGB:$0)).cgColor}
            if let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,locations:nil){
                ctx.cgContext.drawLinearGradient(gradient,start:CGPoint(x:0,y:256),end:CGPoint(x:256,y:0),options:[])
            }
        }
        star.geometry?.materials.first?.diffuse.contents=image
        // The archived scene contains build-machine paths for the two coin emitters.
        // Resolve both textures locally, including when SceneKit reads the scene from Data.
        let glint=UIImage(named:"particles.png")
        let badge=UIImage(named:"badgestar.png")
        scene.rootNode.enumerateChildNodes { child,_ in
            let coins=child.name?.hasPrefix("coins_") == true
            for effect in child.particleSystems ?? [] {
                guard let sprite=coins ? badge:glint else {
                    effect.birthRate=0
                    continue
                }
                effect.particleImage=sprite
                effect.particleColor=UIColor(Color(dgRGB:0xf9b004))
                effect.particleColorVariation=SCNVector4(0.07,0.0,0.1,0.0)
                effect.particleIntensityVariation=0.05
                effect.warmupDuration=2
            }
        }
        view.scene=scene
        return view
    }
    func updateUIView(_ uiView:SCNView,context:Context){
        let enabled=motion && !reduce
        uiView.isPlaying=enabled
        uiView.scene?.isPaused = !enabled
        guard !avatarOnly,let star=uiView.scene?.rootNode.childNode(withName:"star",recursively:true) else{return}
        if enabled,star.action(forKey:"idle")==nil {
            let rotate=SCNAction.rotateBy(x:0,y:2*CGFloat.pi,z:0,duration:1.05)
            rotate.timingMode = .easeInEaseOut
            star.runAction(.repeatForever(.sequence([.wait(duration:4.5),rotate])),forKey:"idle")
        }
    }
    static func dismantleUIView(_ uiView:SCNView,coordinator:()){uiView.isPlaying=false;uiView.scene=nil}
}
