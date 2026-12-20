import Foundation
import AVFoundation
import SoundAnalysis
import Accelerate
import Combine

struct CapturedBirdRecording {
    let localFilename: String
    let fileURL: URL
    let durationSec: Double
    let dominantFreqHz: Double
    let bandwidthHz: Double
    let tonality: Double
    let soundAnalysisBirdConfidence: Double
    let detectedSoundLabels: [String]
    let offlineCandidates: [Top3Candidate]
}

private final class BirdSoundResultsObserver: NSObject, SNResultsObserving {
    var onDetection: ((String, Double) -> Void)?

    static let birdKeywords = [
        "bird", "chirp", "tweet", "crow", "owl", "duck", "goose", "pigeon", "dove",
        "rooster", "fowl", "squawk", "coo", "caw", "songbird", "woodpecker"
    ]

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let cls = result as? SNClassificationResult else { return }
        for item in cls.classifications.prefix(5) {
            let lower = item.identifier.lowercased()
            if Self.birdKeywords.contains(where: { lower.contains($0) }) && item.confidence >= 0.15 {
                onDetection?(item.identifier, item.confidence)
                return
            }
        }
    }
}

private final class BirdFileSoundResultsObserver: NSObject, SNResultsObserving {
    private(set) var maxBirdConfidence: Double = 0
    private(set) var detectedLabels: Set<String> = []
    private(set) var failureError: Error?

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let cls = result as? SNClassificationResult else { return }
        for item in cls.classifications.prefix(5) {
            let lower = item.identifier.lowercased()
            if BirdSoundResultsObserver.birdKeywords.contains(where: { lower.contains($0) }) && item.confidence >= 0.15 {
                maxBirdConfidence = max(maxBirdConfidence, item.confidence)
                let pretty = item.identifier.replacingOccurrences(of: "_", with: " ").capitalized
                detectedLabels.insert(pretty)
                return
            }
        }
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {
        failureError = error
    }
}

private struct WatchAudioAnalysisOutput: Sendable {
    let durationSec: Double
    let dominantFreqHz: Double
    let bandwidthHz: Double
    let tonality: Double
    let soundAnalysisBirdConfidence: Double
    let detectedSoundLabels: [String]
    let spectrumBars: [Float]
    let offlineCandidates: [Top3Candidate]
    let warningMessage: String?
}

/// On-the-go Bird Song Recorder with real-time FFT spectrogram, Apple SoundAnalysis bird detection,
/// offline North American songbird acoustic matching, and local playback.
@MainActor
final class BirdAudioRecorderService: NSObject, ObservableObject {
    @Published var isRecording = false
    @Published var permissionDenied = false
    @Published var elapsedSeconds: Double = 0
    @Published var spectrumBars: [Float] = Array(repeating: 0.06, count: 32)
    @Published var liveBirdDetected = false
    @Published var liveBirdLabel: String = "Listening for bird songs..."
    @Published var liveBirdConfidence: Double = 0
    @Published var peakFrequencyHz: Double = 0
    @Published var latestRecording: CapturedBirdRecording?
    @Published var errorMessage: String?

    // Playback state
    @Published var playingSightingId: String?
    @Published var playbackProgress: Double = 0

    private var audioEngine: AVAudioEngine?
    private var outputFile: AVAudioFile?
    private var streamAnalyzer: SNAudioStreamAnalyzer?
    private var soundObserver: BirdSoundResultsObserver?
    private let analysisQueue = DispatchQueue(label: "com.avianlens.soundanalysis")

    private var currentFilename: String?
    private var currentFileURL: URL?
    private var recordingStartDate: Date?
    private var timer: Timer?

    private var freqSamples: [Double] = []
    private var bwSamples: [Double] = []
    private var tonalitySamples: [Double] = []
    private var maxBirdConfidence: Double = 0
    private var detectedLabelsSet = Set<String>()

    private var audioPlayer: AVAudioPlayer?
    private var playbackTimer: Timer?
    private var watchAnalysisTask: Task<Void, Never>?

    static var recordingsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("BirdRecordings", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func localAudioURL(for filename: String) -> URL {
        recordingsDirectory.appendingPathComponent(filename)
    }

    /// Loads and analyzes an .m4a bird song clip transferred from the companion Apple Watch app
    /// using real on-device AVAudioFile + vDSP FFT acoustic extraction and Apple SoundAnalysis
    /// (`SNAudioFileAnalyzer`), scored against `BirdCatalog`.
    func importWatchRecording(fileURL: URL, durationSec: Double) {
        watchAnalysisTask?.cancel()
        stopPlayback()
        errorMessage = nil
        latestRecording = nil
        liveBirdDetected = false
        liveBirdConfidence = 0
        peakFrequencyHz = 0
        spectrumBars = Array(repeating: 0.06, count: 32)
        liveBirdLabel = "⌚️ Analyzing Apple Watch clip..."

        let fname = fileURL.lastPathComponent
        let fallbackDuration = max(0.0, durationSec)

        watchAnalysisTask = Task { [weak self] in
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try Self.analyzeRecordedAudioFile(fileURL: fileURL, fallbackDurationSec: fallbackDuration)
                }.value
                guard !Task.isCancelled, let self else { return }

                self.spectrumBars = result.spectrumBars
                self.peakFrequencyHz = result.dominantFreqHz
                self.liveBirdDetected = result.soundAnalysisBirdConfidence >= 0.15
                self.liveBirdConfidence = result.soundAnalysisBirdConfidence
                self.errorMessage = result.warningMessage

                self.latestRecording = CapturedBirdRecording(
                    localFilename: fname,
                    fileURL: fileURL,
                    durationSec: max(0.5, result.durationSec),
                    dominantFreqHz: result.dominantFreqHz,
                    bandwidthHz: result.bandwidthHz,
                    tonality: result.tonality,
                    soundAnalysisBirdConfidence: result.soundAnalysisBirdConfidence,
                    detectedSoundLabels: result.detectedSoundLabels,
                    offlineCandidates: result.offlineCandidates
                )

                if result.warningMessage != nil && result.dominantFreqHz <= 0 {
                    self.liveBirdLabel = "⌚️ Quiet Watch clip (\(String(format: "%.1fs", max(0.5, result.durationSec)))) — pick species or retry"
                } else if let firstLabel = result.detectedSoundLabels.first, result.soundAnalysisBirdConfidence >= 0.15 {
                    self.liveBirdLabel = "⌚️ Watch Bird: \(firstLabel) (\(Int(result.soundAnalysisBirdConfidence * 100))%) • \(Int(result.dominantFreqHz)) Hz"
                } else if result.dominantFreqHz > 0 {
                    self.liveBirdLabel = "⌚️ Analyzed \(String(format: "%.1fs", max(0.5, result.durationSec))) Watch clip • \(Int(result.dominantFreqHz)) Hz"
                } else {
                    self.liveBirdLabel = "⌚️ Received \(String(format: "%.1fs", max(0.5, result.durationSec))) clip from Apple Watch"
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.errorMessage = "Could not analyze Apple Watch recording: \(error.localizedDescription)"
                self.liveBirdLabel = "⌚️ Watch audio analysis failed"
            }
        }
    }

    private nonisolated static func analyzeRecordedAudioFile(
        fileURL: URL,
        fallbackDurationSec: Double
    ) throws -> WatchAudioAnalysisOutput {
        let audioFile = try AVAudioFile(forReading: fileURL)
        let format = audioFile.processingFormat
        let sampleRate = format.sampleRate
        let totalFrames = audioFile.length
        let actualDuration = sampleRate > 0 ? (Double(totalFrames) / sampleRate) : fallbackDurationSec

        guard sampleRate > 0, totalFrames > 0, actualDuration >= 0.25 else {
            return WatchAudioAnalysisOutput(
                durationSec: max(0.0, actualDuration),
                dominantFreqHz: 0,
                bandwidthHz: 0,
                tonality: 0,
                soundAnalysisBirdConfidence: 0,
                detectedSoundLabels: [],
                spectrumBars: Array(repeating: 0.06, count: 32),
                offlineCandidates: [],
                warningMessage: "Apple Watch recording was too short or empty to analyze. Try recording for at least 2 seconds."
            )
        }

        let chunkSize: AVAudioFrameCount = 2048
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkSize) else {
            throw NSError(
                domain: "BirdAudioRecorderService",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Unable to allocate audio buffer for Watch clip."]
            )
        }

        let maxFramesToRead = min(totalFrames, AVAudioFramePosition(sampleRate * 60.0))
        var framesRead: AVAudioFramePosition = 0
        var freqSamples: [Double] = []
        var bwSamples: [Double] = []
        var tonalitySamples: [Double] = []
        var peakBars = [Float](repeating: 0.06, count: 32)
        var maxBarSum: Float = 0

        while framesRead < maxFramesToRead {
            let remaining = AVAudioFrameCount(min(AVAudioFramePosition(chunkSize), maxFramesToRead - framesRead))
            buffer.frameLength = 0
            try audioFile.read(into: buffer, frameCount: remaining)
            if buffer.frameLength == 0 { break }
            framesRead += AVAudioFramePosition(buffer.frameLength)

            if buffer.frameLength >= 256 {
                let (bars, domHz, bwHz, tone) = analyzeSpectrum(buffer: buffer, sampleRate: sampleRate)
                let barSum = bars.reduce(0, +)
                if barSum > maxBarSum {
                    maxBarSum = barSum
                    peakBars = bars
                }
                if domHz > 300 {
                    freqSamples.append(domHz)
                    bwSamples.append(bwHz)
                    tonalitySamples.append(tone)
                }
            }
        }

        // Run Apple on-device SoundAnalysis file classifier
        var maxBirdConfidence: Double = 0
        var detectedLabels: [String] = []
        if let fileAnalyzer = try? SNAudioFileAnalyzer(url: fileURL),
           let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) {
            request.windowDuration = CMTimeMakeWithSeconds(min(1.0, max(0.5, actualDuration)), preferredTimescale: 44100)
            request.overlapFactor = 0.5
            let observer = BirdFileSoundResultsObserver()
            if (try? fileAnalyzer.add(request, withObserver: observer)) != nil {
                fileAnalyzer.analyze()
                maxBirdConfidence = observer.maxBirdConfidence
                detectedLabels = Array(observer.detectedLabels).sorted()
            }
        }

        guard !freqSamples.isEmpty else {
            return WatchAudioAnalysisOutput(
                durationSec: actualDuration,
                dominantFreqHz: 0,
                bandwidthHz: 0,
                tonality: 0,
                soundAnalysisBirdConfidence: maxBirdConfidence,
                detectedSoundLabels: detectedLabels,
                spectrumBars: peakBars,
                offlineCandidates: [],
                warningMessage: "Watch recording was too quiet to detect bird frequencies (300–8500 Hz). Play it back, run Hub AI Check, or pick a species manually."
            )
        }

        let avgFreq = freqSamples.reduce(0, +) / Double(freqSamples.count)
        let avgBw = bwSamples.reduce(0, +) / Double(bwSamples.count)
        let avgTonality = tonalitySamples.reduce(0, +) / Double(tonalitySamples.count)

        let candidates = BirdCatalog.shared.matchOfflineCandidates(
            dominantFreqHz: avgFreq,
            bandwidthHz: avgBw,
            tonality: avgTonality,
            birdScore: maxBirdConfidence
        )

        return WatchAudioAnalysisOutput(
            durationSec: actualDuration,
            dominantFreqHz: avgFreq,
            bandwidthHz: avgBw,
            tonality: avgTonality,
            soundAnalysisBirdConfidence: maxBirdConfidence,
            detectedSoundLabels: detectedLabels,
            spectrumBars: peakBars,
            offlineCandidates: candidates,
            warningMessage: nil
        )
    }

    // MARK: - Recording

    func startRecording() {
        stopPlayback()
        errorMessage = nil

        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                if !granted {
                    self.permissionDenied = true
                    self.errorMessage = "Microphone access is required to catch bird songs. Enable it in iOS Settings → AvianLens S3."
                    return
                }
                self.permissionDenied = false
                self.beginEngineCapture()
            }
        }
    }

    private func beginEngineCapture() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let inputFormat = inputNode.outputFormat(forBus: 0)

            guard inputFormat.sampleRate > 0 && inputFormat.channelCount > 0 else {
                errorMessage = "Microphone audio input is unavailable on this device."
                return
            }

            let filename = "song-\(UUID().uuidString.prefix(10)).m4a"
            let fileURL = Self.localAudioURL(for: filename)
            let aacSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: min(inputFormat.sampleRate, 44100.0),
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            let file = try AVAudioFile(forWriting: fileURL, settings: aacSettings, commonFormat: .pcmFormatFloat32, interleaved: false)

            // Setup Apple on-device SoundAnalysis classifier
            let analyzer = SNAudioStreamAnalyzer(format: inputFormat)
            let observer = BirdSoundResultsObserver()
            observer.onDetection = { [weak self] label, conf in
                Task { @MainActor in
                    guard let self, self.isRecording else { return }
                    self.liveBirdDetected = true
                    self.liveBirdConfidence = max(self.liveBirdConfidence, conf)
                    self.maxBirdConfidence = max(self.maxBirdConfidence, conf)
                    let pretty = label.replacingOccurrences(of: "_", with: " ").capitalized
                    self.detectedLabelsSet.insert(pretty)
                    self.liveBirdLabel = "Bird detected: \(pretty) (\(Int(conf * 100))%)"
                }
            }
            if let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) {
                request.windowDuration = CMTimeMakeWithSeconds(1.0, preferredTimescale: 44100)
                request.overlapFactor = 0.5
                try? analyzer.add(request, withObserver: observer)
            }

            self.audioEngine = engine
            self.outputFile = file
            self.streamAnalyzer = analyzer
            self.soundObserver = observer
            self.currentFilename = filename
            self.currentFileURL = fileURL
            self.freqSamples = []
            self.bwSamples = []
            self.tonalitySamples = []
            self.maxBirdConfidence = 0
            self.detectedLabelsSet = []
            self.liveBirdDetected = false
            self.liveBirdConfidence = 0
            self.liveBirdLabel = "Listening for bird songs..."
            self.latestRecording = nil
            self.elapsedSeconds = 0
            self.recordingStartDate = Date()

            let sampleRate = inputFormat.sampleRate
            inputNode.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [weak self] buffer, when in
                guard let self else { return }
                // Write audio buffer to .m4a file
                try? file.write(from: buffer)

                // Feed Apple SoundAnalysis on background queue
                self.analysisQueue.async {
                    analyzer.analyze(buffer, atAudioFramePosition: when.sampleTime)
                }

                // Compute 32-band FFT spectrum, dominant bird frequency (Hz), and spectral tonality
                let (bars, domHz, bwHz, tone) = Self.analyzeSpectrum(buffer: buffer, sampleRate: sampleRate)
                Task { @MainActor in
                    guard self.isRecording else { return }
                    self.spectrumBars = bars
                    if domHz > 300 {
                        self.peakFrequencyHz = domHz
                        self.freqSamples.append(domHz)
                        self.bwSamples.append(bwHz)
                        self.tonalitySamples.append(tone)
                    }
                }
            }

            engine.prepare()
            try engine.start()
            isRecording = true

            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let start = self.recordingStartDate else { return }
                    self.elapsedSeconds = Date().timeIntervalSince(start)
                    if self.elapsedSeconds >= 30.0 {
                        self.stopRecording()
                    }
                }
            }
        } catch {
            errorMessage = "Could not start recording: \(error.localizedDescription)"
            cleanupEngine()
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        let duration = max(0.5, elapsedSeconds)
        let fname = currentFilename
        let fURL = currentFileURL
        cleanupEngine()

        guard let filename = fname, let fileURL = fURL else { return }

        let avgFreq = freqSamples.isEmpty ? 2850.0 : (freqSamples.reduce(0, +) / Double(freqSamples.count))
        let avgBw = bwSamples.isEmpty ? 1400.0 : (bwSamples.reduce(0, +) / Double(bwSamples.count))
        let avgTonality = tonalitySamples.isEmpty ? 0.78 : (tonalitySamples.reduce(0, +) / Double(tonalitySamples.count))
        let candidates = BirdCatalog.shared.matchOfflineCandidates(
            dominantFreqHz: avgFreq,
            bandwidthHz: avgBw,
            tonality: avgTonality,
            birdScore: maxBirdConfidence
        )

        latestRecording = CapturedBirdRecording(
            localFilename: filename,
            fileURL: fileURL,
            durationSec: duration,
            dominantFreqHz: avgFreq,
            bandwidthHz: avgBw,
            tonality: avgTonality,
            soundAnalysisBirdConfidence: maxBirdConfidence,
            detectedSoundLabels: Array(detectedLabelsSet),
            offlineCandidates: candidates
        )
    }

    func discardLatestRecording() {
        if let rec = latestRecording {
            try? FileManager.default.removeItem(at: rec.fileURL)
        }
        latestRecording = nil
        elapsedSeconds = 0
        peakFrequencyHz = 0
        liveBirdDetected = false
        liveBirdLabel = "Listening for bird songs..."
    }

    private func cleanupEngine() {
        timer?.invalidate()
        timer = nil
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        outputFile = nil
        streamAnalyzer = nil
        soundObserver = nil
        isRecording = false
        spectrumBars = Array(repeating: 0.06, count: 32)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Playback

    func togglePlayback(sightingId: String, localFilename: String?, remoteURL: URL?) {
        if playingSightingId == sightingId {
            stopPlayback()
            return
        }
        stopPlayback()

        if let fname = localFilename {
            let localURL = Self.localAudioURL(for: fname)
            if FileManager.default.fileExists(atPath: localURL.path) {
                playLocalFile(url: localURL, sightingId: sightingId)
                return
            }
        }

        if let remoteURL {
            Task {
                do {
                    let (data, _) = try await URLSession.shared.data(from: remoteURL)
                    let temp = FileManager.default.temporaryDirectory.appendingPathComponent("\(sightingId).m4a")
                    try data.write(to: temp)
                    playLocalFile(url: temp, sightingId: sightingId)
                } catch {
                    self.errorMessage = "Could not stream audio clip: \(error.localizedDescription)"
                }
            }
        }
    }

    func playLocalFile(url: URL, sightingId: String) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()
            player.play()
            self.audioPlayer = player
            self.playingSightingId = sightingId
            self.playbackProgress = 0

            playbackTimer?.invalidate()
            playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self, let p = self.audioPlayer, p.duration > 0 else { return }
                    self.playbackProgress = min(1.0, p.currentTime / p.duration)
                }
            }
        } catch {
            errorMessage = "Playback failed: \(error.localizedDescription)"
        }
    }

    func stopPlayback() {
        playbackTimer?.invalidate()
        playbackTimer = nil
        audioPlayer?.stop()
        audioPlayer = nil
        playingSightingId = nil
        playbackProgress = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Real-time vDSP FFT Spectrogram Analysis

    private nonisolated static func analyzeSpectrum(buffer: AVAudioPCMBuffer, sampleRate: Double) -> ([Float], Double, Double, Double) {
        guard let channelData = buffer.floatChannelData?[0] else {
            return (Array(repeating: 0.06, count: 32), 0, 0, 0.7)
        }
        let n = 1024
        let count = min(Int(buffer.frameLength), n)
        if count < 256 { return (Array(repeating: 0.06, count: 32), 0, 0, 0.7) }

        var windowed = [Float](repeating: 0, count: n)
        var window = [Float](repeating: 0, count: count)
        vDSP_hann_window(&window, vDSP_Length(count), Int32(vDSP_HANN_NORM))
        vDSP_vmul(channelData, 1, window, 1, &windowed, 1, vDSP_Length(count))

        let log2n = vDSP_Length(log2(Float(n)))
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return (Array(repeating: 0.06, count: 32), 0, 0, 0.7)
        }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        let halfN = n / 2
        var real = [Float](repeating: 0, count: halfN)
        var imag = [Float](repeating: 0, count: halfN)
        var magnitudes = [Float](repeating: 0, count: halfN)

        real.withUnsafeMutableBufferPointer { rPtr in
            imag.withUnsafeMutableBufferPointer { iPtr in
                var split = DSPSplitComplex(realp: rPtr.baseAddress!, imagp: iPtr.baseAddress!)
                windowed.withUnsafeBytes { rawBuf in
                    let complexPtr = rawBuf.bindMemory(to: DSPComplex.self).baseAddress!
                    vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(halfN))
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        // Map bins covering 300 Hz – 8500 Hz (primary bird song band) into 32 bars
        let hzPerBin = sampleRate / Double(n)
        let minBin = max(1, Int(300.0 / hzPerBin))
        let maxBin = min(halfN - 1, Int(8500.0 / hzPerBin))
        let span = max(1, maxBin - minBin)
        let barCount = 32
        var bars = [Float](repeating: 0.05, count: barCount)

        var peakMag: Float = 0
        var peakBin = minBin
        var activeLowBin = maxBin
        var activeHighBin = minBin

        // Compute Spectral Flatness (geometric mean / arithmetic mean) across bird band -> tonality = 1 - flatness
        var logSum: Double = 0
        var arithSum: Double = 0
        var binCount: Double = 0
        for idx in minBin..<maxBin {
            let pwr = max(Double(magnitudes[idx]), 1e-10)
            logSum += log(pwr)
            arithSum += pwr
            binCount += 1
        }
        let geomMean = binCount > 0 ? exp(logSum / binCount) : 0
        let arithMean = binCount > 0 ? (arithSum / binCount) : 1
        let flatness = max(0.0, min(1.0, geomMean / max(arithMean, 1e-10)))
        let tonality = max(0.0, min(1.0, 1.0 - pow(flatness, 0.45)))

        for b in 0..<barCount {
            let start = minBin + (b * span) / barCount
            let end = max(start + 1, minBin + ((b + 1) * span) / barCount)
            var maxVal: Float = 0
            for idx in start..<min(end, halfN) {
                let val = sqrt(max(0, magnitudes[idx]))
                if val > maxVal { maxVal = val }
                if val > peakMag {
                    peakMag = val
                    peakBin = idx
                }
            }
            let db = 20 * log10(max(maxVal, 1e-5))
            let norm = max(0.06, min(1.0, (db + 45.0) / 55.0))
            bars[b] = norm
            if norm > 0.32 {
                activeLowBin = min(activeLowBin, start)
                activeHighBin = max(activeHighBin, end)
            }
        }

        let dominantHz = peakMag > 0.12 ? Double(peakBin) * hzPerBin : 0
        let bwHz = activeHighBin > activeLowBin ? Double(activeHighBin - activeLowBin) * hzPerBin : 0
        return (bars, dominantHz, bwHz, tonality)
    }
}

extension BirdAudioRecorderService: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.stopPlayback()
        }
    }
}
