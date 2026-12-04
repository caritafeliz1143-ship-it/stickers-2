import Foundation
import AVFoundation

@MainActor
final class AudioRecorderService: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var elapsedSeconds: Double = 0
    @Published var permissionDenied = false

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var outputURL: URL?
    private let maxRecordSeconds: Double = 30.0

    func toggleRecording(onFinished: @escaping (URL) -> Void) {
        if isRecording {
            stopRecording(onFinished: onFinished)
        } else {
            requestAndStart(onFinished: onFinished)
        }
    }

    private func requestAndStart(onFinished: @escaping (URL) -> Void) {
        let session = AVAudioSession.sharedInstance()
        session.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                if !granted {
                    self.permissionDenied = true
                    return
                }
                self.permissionDenied = false
                self.startRecording(onFinished: onFinished)
            }
        }
    }

    private func startRecording(onFinished: @escaping (URL) -> Void) {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("stiksound_mic_\(UUID().uuidString).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 48000,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]

            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.record()
            self.recorder = rec
            self.outputURL = url
            self.elapsedSeconds = 0
            self.isRecording = true

            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.isRecording else { return }
                    self.elapsedSeconds += 0.1
                    if self.elapsedSeconds >= self.maxRecordSeconds {
                        self.stopRecording(onFinished: onFinished)
                    }
                }
            }
        } catch {
            self.isRecording = false
        }
    }

    func stopRecording(onFinished: @escaping (URL) -> Void) {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        if let url = outputURL {
            onFinished(url)
        }
    }
}
