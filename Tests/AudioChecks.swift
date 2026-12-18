import AVFoundation

@main
struct AudioChecks {
    static func main() async throws {
        let encoder = CommandLine.arguments[1]
        let movie = URL(fileURLWithPath: CommandLine.arguments[2])
        let files = AudioFiles(movie: movie)
        let delta = Double(CommandLine.arguments[3])!
        precondition(AudioFiles.offset(systemStart: 401, movieStart: 400.75, launch: 400) == 0.25)
        precondition(AudioFiles.offset(systemStart: 0, movieStart: 400.75, launch: 400) == 0)
        precondition(AudioFiles.offset(systemStart: 400, movieStart: 0, launch: 400.5) == -0.5)
        let original = try Data(contentsOf: movie)
        do {
            try await files.mix(encoder: encoder, offset: 100)
            fatalError("Out of range capture should not replace the mic video")
        } catch AudioError.mixFailed {}
        // A real encoder failure must preserve both sources for recovery.
        let playback = try Data(contentsOf: files.raw)
        do {
            try await files.mix(encoder: "/usr/bin/false", offset: delta)
            fatalError("A failed encoder should not replace the mic video")
        } catch AudioError.mixFailed {}
        let keptPlayback = try Data(contentsOf: files.raw)
        precondition(playback == keptPlayback)
        let kept = try Data(contentsOf: movie)
        precondition(original == kept)
        try await files.mix(encoder: encoder, offset: delta)
        let asset = AVURLAsset(url: movie)
        let video = try await asset.loadTracks(withMediaType: .video)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        precondition(video.count == 1 && audio.count == 1)
        for url in [files.system, files.microphone] {
            let stream = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio)
            precondition(stream.count == 1)
        }
        precondition(!FileManager.default.fileExists(atPath: files.raw.path))
        print("Mixed movie and two isolated audio files OK, alignment", delta)
    }
}
