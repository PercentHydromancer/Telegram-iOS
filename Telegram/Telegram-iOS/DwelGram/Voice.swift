import SwiftUI
import AVFoundation

@MainActor
final class ClipRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?
    @Published var capturing = false
    @Published var pending = false
    @Published var clip: Data?
    @Published var problem = ""
    private var generation = 0

    func start() {
        guard !capturing && !pending else {return}
        let current = generation
        pending = true
        problem = ""
        let session = AVAudioSession.sharedInstance()
        session.requestRecordPermission { allowed in
            Task { @MainActor in
                guard current == self.generation else {return}
                self.pending = false
                guard allowed else {self.problem = "Разрешите доступ к микрофону в настройках iPhone.";return}
                let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".m4a")
                do {
                    try session.setCategory(.playAndRecord,mode:.default,options:[.defaultToSpeaker])
                    try session.setActive(true)
                    let audio = try AVAudioRecorder(url:path,settings:[
                        AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:24000,
                        AVNumberOfChannelsKey:1,AVEncoderBitRateKey:48000])
                    audio.delegate=self
                    guard audio.record(forDuration:120) else {throw CocoaError(.fileWriteUnknown)}
                    self.recorder=audio
                    self.capturing=true
                } catch {
                    try? FileManager.default.removeItem(at:path)
                    try? session.setActive(false,options:.notifyOthersOnDeactivation)
                    self.problem=error.localizedDescription
                }
            }
        }
    }

    func finish() {recorder?.stop()}

    func discard() {
        generation += 1
        pending=false
        if let recorder {
            recorder.delegate=nil
            recorder.stop()
            recorder.deleteRecording()
            try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
        }
        recorder=nil
        capturing=false
        clip=nil
        problem=""
    }

    nonisolated func audioRecorderDidFinishRecording(_ audio:AVAudioRecorder,successfully flag:Bool) {
        let url=audio.url
        Task { @MainActor in
            guard recorder?.url == url else{return}
            defer {discardRecordingFile(url)}
            if flag,let bytes=try? Data(contentsOf:url),bytes.count<1500000 {
                clip=bytes
            } else {problem="Запись не сохранилась. Попробуйте ещё раз."}
        }
    }

    private func discardRecordingFile(_ url:URL) {
        capturing=false
        recorder=nil
        try? FileManager.default.removeItem(at:url)
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
    }
}

struct VoicePlayer:View {
    let load:() async throws -> Data
    @State private var player:AVAudioPlayer?
    @State private var running=false
    @State private var failed=false
    @State private var elapsed=0
    @State private var duration=0
    private func time(_ seconds:Int)->String {String(format:"%d:%02d",seconds/60,seconds%60)}

    var body:some View {
        Button {
            if running {player?.pause();running=false}
            else {failed=false;running=true}
        } label:{
            HStack(spacing:8) {
                Image(systemName:failed ? "arrow.clockwise.circle.fill":running ? "pause.circle.fill":"play.circle.fill")
                    .font(.system(size:36)).foregroundColor(DGLayout.blue)
                VStack(alignment:.leading,spacing:4){
                    if duration>0 {
                        ProgressView(value:Double(min(elapsed,duration)),total:Double(duration)).tint(DGLayout.blue)
                        Text(time(elapsed)+" / "+time(duration)).monospacedDigit().font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(failed ? "Повторить":running ? "Загрузка…":"Голосовое сообщение")
                            .font(.system(size:14,weight:.medium)).lineLimit(1).minimumScaleFactor(0.78)
                    }
                }.frame(maxWidth:156,alignment:.leading)
            }.frame(minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(running ? "Пауза":"Воспроизвести голосовое сообщение")
        .task(id:running) {
            guard running else{return}
            do {
                if player == nil {
                    let bytes=try await load()
                    try Task.checkCancellation()
                    player=try AVAudioPlayer(data:bytes)
                }
                guard let player else{return}
                duration=max(1,Int(ceil(player.duration)))
                if player.currentTime >= player.duration {player.currentTime=0}
                guard player.play() else {throw CocoaError(.fileReadUnknown)}
                while player.isPlaying {
                    elapsed=Int(player.currentTime)
                    try await Task.sleep(nanoseconds:200000000)
                }
                try Task.checkCancellation()
                player.currentTime=0
                elapsed=0
                running=false
            } catch {
                if !Task.isCancelled {failed=true;running=false}
            }
        }.onDisappear {player?.stop();running=false}
    }
}
