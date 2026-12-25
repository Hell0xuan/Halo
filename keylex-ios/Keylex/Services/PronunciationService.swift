import AVFoundation
import Foundation

@MainActor
final class PronunciationService: NSObject, ObservableObject {
    @Published private(set) var isSpeaking: Bool = false
    @Published private(set) var activeText: String?
    @Published private(set) var activeAccent: AccentType?
    @Published private(set) var lastUsedFallback: Bool = false

    private let synthesizer = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?
    private var currentTask: Task<Void, Never>?
    private let session: URLSession
    private let cacheDirectory: URL

    override init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 4.0
        config.timeoutIntervalForResource = 5.0
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)

        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.cacheDirectory = caches.appendingPathComponent("KeylexAudio", isDirectory: true)

        super.init()
        synthesizer.delegate = self
        ensureCacheDirectory()
    }

    func speak(text: String, accent: AccentType) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        stop()
        configureAudioSession()

        activeText = cleaned
        activeAccent = accent
        isSpeaking = true
        lastUsedFallback = false

        let cacheURL = cachedFileURL(for: cleaned, accent: accent)
        if let cachedData = try? Data(contentsOf: cacheURL), cachedData.count > 1000 {
            if playAudioData(cachedData) {
                return
            }
        }

        currentTask = Task { [weak self] in
            guard let self = self else { return }
            let fetchedData = await self.fetchYoudaoAudio(for: cleaned, accent: accent)
            guard !Task.isCancelled else { return }

            if let data = fetchedData, data.count > 1000 {
                try? data.write(to: cacheURL, options: .atomic)
                if self.playAudioData(data) {
                    return
                }
            }

            guard !Task.isCancelled else { return }
            self.lastUsedFallback = true
            self.speakWithSystemVoice(cleaned, accent: accent)
        }
    }

    func stop() {
        currentTask?.cancel()
        currentTask = nil

        if let player = audioPlayer {
            player.stop()
            audioPlayer = nil
        }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        isSpeaking = false
        activeText = nil
        activeAccent = nil
    }

    func cacheSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    @discardableResult
    func clearAudioCache() -> Int64 {
        let freed = cacheSizeBytes()
        let fm = FileManager.default
        try? fm.removeItem(at: cacheDirectory)
        ensureCacheDirectory()
        return freed
    }

    static func formattedBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    // MARK: - Private Helpers

    private func ensureCacheDirectory() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: cacheDirectory.path) {
            try? fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        }
    }

    private func cachedFileURL(for text: String, accent: AccentType) -> URL {
        let hash = Self.fnv1a64Hex("\(accent.rawValue)|\(text.lowercased())")
        return cacheDirectory.appendingPathComponent("\(accent.rawValue)_\(hash).mp3")
    }

    private func configureAudioSession() {
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? audioSession.setActive(true)
    }

    private func fetchYoudaoAudio(for text: String, accent: AccentType) async -> Data? {
        var components = URLComponents(string: "https://dict.youdao.com/dictvoice")
        components?.queryItems = [
            URLQueryItem(name: "audio", value: text),
            URLQueryItem(name: "type", value: String(accent.youdaoType))
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 4.0
        request.setValue("Keylex/1.0 iOS", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  data.count > 1000 else {
                return nil
            }
            return data
        } catch {
            return nil
        }
    }

    private func playAudioData(_ data: Data) -> Bool {
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.prepareToPlay()
            if player.play() {
                audioPlayer = player
                return true
            }
            return false
        } catch {
            return false
        }
    }

    private func speakWithSystemVoice(_ text: String, accent: AccentType) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: accent.bcp47)
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.46
        utterance.pitchMultiplier = 1.0
        synthesizer.speak(utterance)
    }

    private static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        let prime: UInt64 = 0x100000001b3
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return String(format: "%016llx", hash)
    }
}

extension PronunciationService: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self = self, self.audioPlayer === player else { return }
            self.audioPlayer = nil
            self.isSpeaking = false
            self.activeText = nil
            self.activeAccent = nil
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor [weak self] in
            guard let self = self, self.audioPlayer === player else { return }
            let text = self.activeText
            let accent = self.activeAccent ?? .us
            self.audioPlayer = nil
            if let text = text {
                self.lastUsedFallback = true
                self.speakWithSystemVoice(text, accent: accent)
            } else {
                self.isSpeaking = false
                self.activeText = nil
                self.activeAccent = nil
            }
        }
    }
}

extension PronunciationService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            if self.audioPlayer == nil {
                self.isSpeaking = false
                self.activeText = nil
                self.activeAccent = nil
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            if self.audioPlayer == nil {
                self.isSpeaking = false
                self.activeText = nil
                self.activeAccent = nil
            }
        }
    }
}
