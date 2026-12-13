import AppKit
import Foundation

@MainActor
protocol SoundPlaying {
    var availableSystemSounds: [String] { get }
    func play(named name: String)
}

@MainActor
final class SoundService: SoundPlaying {
    private static let supportedExtensions: Set<String> = ["aiff", "aif", "caf", "wav", "m4a", "mp3"]
    private var activeSound: NSSound?
    private let soundURLsByName: [String: URL]

    let availableSystemSounds: [String]

    init(fileManager: FileManager = .default) {
        var discovered: [String: URL] = [:]
        let systemSoundsDir = URL(fileURLWithPath: "/System/Library/Sounds", isDirectory: true)

        if let urls = try? fileManager.contentsOfDirectory(
            at: systemSoundsDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            for url in urls where Self.supportedExtensions.contains(url.pathExtension.lowercased()) {
                let displayName = url.deletingPathExtension().lastPathComponent
                discovered[displayName] = url
            }
        }

        self.soundURLsByName = discovered
        let sorted = discovered.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        self.availableSystemSounds = sorted.isEmpty ? ["Glass"] : sorted
    }

    func play(named name: String) {
        activeSound?.stop()

        let sound: NSSound?
        if let url = soundURLsByName[name] {
            sound = NSSound(contentsOf: url, byReference: true)
        } else {
            sound = NSSound(named: NSSound.Name(name))
        }

        if let sound {
            activeSound = sound
            sound.play()
        } else {
            NSSound.beep()
        }
    }
}
