import SwiftUI
import AVFoundation
import MediaPlayer
import PhotosUI
import UniformTypeIdentifiers

@main
struct SportilineApp: App {
    var body: some Scene {
        WindowGroup { ContentView().preferredColorScheme(.dark) }
    }
}

final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var songs: [URL] = []
    @Published var index = 0
    @Published var playing = false
    @Published var time = 0.0
    @Published var duration = 1.0
    @Published var shuffle = false
    @Published var repeatOne = false
    @Published var volume: Float = 1 { didSet { audio?.volume = volume } }
    @Published var balance: Float = 0 { didSet { audio?.pan = balance } }

    private var audio: AVAudioPlayer?
    private var folder: URL?
    private var timer: Timer?

    var title: String {
        songs.indices.contains(index) ? songs[index].deletingPathExtension().lastPathComponent : "Toque em PENDRIVE"
    }

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.time = self?.audio?.currentTime ?? 0
        }
        remote()
        if let data = UserDefaults.standard.data(forKey: "folder") {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, bookmarkDataIsStale: &stale) { open(url) }
        }
    }

    func open(_ url: URL) {
        audio?.stop()
        audio = nil
        playing = false
        folder?.stopAccessingSecurityScopedResource()
        folder = url
        _ = url.startAccessingSecurityScopedResource()
        if let data = try? url.bookmarkData() { UserDefaults.standard.set(data, forKey: "folder") }
        let types = ["mp3", "m4a", "wav", "aac", "flac", "aif", "aiff"]
        let all = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        songs = all.filter { types.contains($0.pathExtension.lowercased()) }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        index = 0
    }

    func play(_ i: Int) {
        guard songs.indices.contains(i) else { return }
        index = i
        try? AVAudioSession.sharedInstance().setActive(true)
        audio = try? AVAudioPlayer(contentsOf: songs[i])
        audio?.delegate = self
        audio?.volume = volume
        audio?.pan = balance
        duration = max(audio?.duration ?? 1, 1)
        playing = audio?.play() ?? false
        info()
    }

    func toggle() {
        guard let a = audio else { play(index); return }
        if a.isPlaying { a.pause() } else { a.play() }
        playing = a.isPlaying
        info()
    }

    func next(_ step: Int = 1) {
        guard !songs.isEmpty else { return }
        play(shuffle ? Int.random(in: 0..<songs.count) : (index + step + songs.count) % songs.count)
    }

    func seek(_ t: Double) {
        audio?.currentTime = t
        time = t
        info()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if repeatOne { play(index) } else { next() }
    }

    private func info() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: audio?.currentTime ?? 0,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
    }

    private func remote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.toggle(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.toggle(); return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in self?.next(); return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in self?.next(-1); return .success }
    }
}

struct ContentView: View {
    @StateObject private var p = Player()
    @State private var picking = false
    @State private var photo: PhotosPickerItem?
    @State private var background: UIImage? = UIImage(contentsOfFile: ContentView.photoURL.path)

    static let photoURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("fundo.jpg")
    let neon = Color(red: 0.1, green: 1, blue: 0.45)

    var body: some View {
        VStack(spacing: 14) {
            Text("SPORTILINE")
                .font(.system(size: 36, weight: .black)).italic()
                .shadow(color: .blue, radius: 10)
            HStack {
                Button { picking = true } label: { Label("PENDRIVE", systemImage: "folder") }
                Spacer()
                PhotosPicker(selection: $photo, matching: .images) { Label("FOTO", systemImage: "photo") }
            }
            .buttonStyle(.bordered)

            List(p.songs.indices, id: \.self) { i in
                Button(p.songs[i].deletingPathExtension().lastPathComponent) { p.play(i) }
                    .foregroundColor(i == p.index ? neon : .white)
                    .listRowBackground(Color.black.opacity(0.5))
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            Text(p.title).font(.headline).lineLimit(1)
            Slider(value: Binding(get: { p.time }, set: { p.seek($0) }), in: 0...p.duration)
            HStack(spacing: 34) {
                Button { p.shuffle.toggle() } label: {
                    Image(systemName: "shuffle").foregroundColor(p.shuffle ? neon : .gray)
                }
                Button { p.next(-1) } label: { Image(systemName: "backward.end.fill") }
                Button { p.toggle() } label: {
                    Image(systemName: p.playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 62))
                }
                Button { p.next() } label: { Image(systemName: "forward.end.fill") }
                Button { p.repeatOne.toggle() } label: {
                    Image(systemName: "repeat.1").foregroundColor(p.repeatOne ? neon : .gray)
                }
            }
            .font(.title2)
            HStack {
                Text("VOL")
                Slider(value: $p.volume, in: 0...1)
            }
            HStack {
                Text("L")
                Slider(value: $p.balance, in: -1...1)
                Text("R")
            }
        }
        .padding()
        .tint(neon)
        .background {
            ZStack {
                Color(red: 0.03, green: 0.04, blue: 0.1)
                if let img = background {
                    Color.clear.overlay(Image(uiImage: img).resizable().scaledToFill()).clipped().opacity(0.4)
                }
            }
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { p.open(url) }
        }
        .onChange(of: photo) { item in
            Task { @MainActor in
                if let data = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    background = img
                    try? img.jpegData(compressionQuality: 0.85)?.write(to: ContentView.photoURL)
                }
            }
        }
    }
}
