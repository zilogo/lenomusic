import SwiftUI
import UniformTypeIdentifiers

extension Color {
    static let jade = Color(red: 0.031, green: 0.46, blue: 0.34)
    static let mintWash = Color.jade.opacity(0.10)
}

@main struct LenoMusicApp: App {
    @StateObject private var player = Player()
    var body: some Scene {
        WindowGroup {
            Root().environmentObject(player).tint(.jade)
        }
    }
}

struct Root: View {
    @EnvironmentObject var player: Player
    @State private var expanded = false
    @State private var file: URL?
    var body: some View {
        TabView {
            NavigationStack { LibraryView() }
                .tabItem { Label("歌单", systemImage: "music.note.list") }
            NavigationStack { Tracks(page: .downloads) }
                .tabItem { Label("下载", systemImage: "arrow.down.to.line") }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let track = player.current {
                HStack(spacing: 14) {
                    Button { expanded = true } label: {
                        HStack {
                            Cover(track: track, size: 43)
                            TrackTitle(track: track, subtitle: player.loading ? player.tag : track.artist)
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button(action: player.toggle) {
                        Image(systemName: player.playing || player.loading ? "pause.fill" : "play.fill").frame(width: 38, height: 44)
                    }
                    Button { player.skip(1) } label: { Image(systemName: "forward.end.fill").frame(width: 38, height: 44) }
                }.padding(.horizontal, 18).padding(.vertical, 8).background(.regularMaterial)
            }
        }
        .overlay(alignment: .top) { Notice() }
        .fullScreenCover(isPresented: $expanded) { NowPlaying() }
        .onOpenURL { if $0.isFileURL { file = $0 } }
        .sheet(isPresented: Binding(get: { file != nil }, set: { if !$0 { file = nil } })) { ImportView(initial: file) }
    }
}

struct Notice: View {
    @EnvironmentObject var player: Player
    var body: some View {
        if !player.notice.isEmpty {
            Text(player.notice).font(.subheadline.bold()).padding(12).background(.ultraThickMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.07), radius: 12).padding(8).allowsHitTesting(false)
        }
    }
}

struct Cover: View {
    let track: Track?
    let size: CGFloat
    var body: some View {
        ZStack {
            Color.mintWash
            Image(systemName: "waveform").font(.system(size: size * 0.40)).foregroundStyle(Color.jade)
            if let cover = track?.cover, !cover.isEmpty {
                AsyncImage(url: URL(string: cover)) { phase in
                    if let image = phase.image { image.resizable().aspectRatio(contentMode: .fill) }
                }
            }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: min(22, size * 0.19), style: .continuous))
    }
}

struct TrackTitle: View {
    let track: Track
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(track.title).font(.body.weight(.medium))
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }.lineLimit(1)
    }
}

struct LibraryView: View {
    @EnvironmentObject var player: Player
    @State private var importing = false
    @State private var creating = false
    @State private var selecting = false
    @State private var deleting = false
    @State private var selected = Set<UUID>()
    @State private var name = ""
    private var lists: [Playlist] { player.library.playlists }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 17) {
                NavigationLink { SearchView() } label: {
                    Label("搜索歌曲、歌手", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, alignment: .leading).padding(13)
                        .foregroundStyle(.secondary).background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 17))
                }
                NavigationLink { Tracks(page: .mix) } label: { MixBanner() }.buttonStyle(.plain)
                HStack {
                    if selecting {
                        Button(selected.count == lists.count ? "取消全选" : "全选") {
                            selected = selected.count == lists.count ? [] : Set(lists.map(\.id))
                        }
                        Button("删除 \(selected.count)", role: .destructive) { deleting = true }.disabled(selected.isEmpty)
                    } else {
                        Button { name = ""; creating = true } label: { Label("新建", systemImage: "plus") }
                            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                        Button { importing = true } label: { Label("导入", systemImage: "square.and.arrow.down") }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    }
                    Spacer()
                    if !lists.isEmpty {
                        Button(selecting ? "完成" : "管理") { selecting.toggle(); selected.removeAll() }
                    }
                }.font(.subheadline.weight(.medium))
                ForEach(lists) { list in
                    if selecting {
                        Button {
                            if !selected.insert(list.id).inserted { selected.remove(list.id) }
                        } label: {
                            HStack {
                                Image(systemName: selected.contains(list.id) ? "checkmark.circle.fill" : "circle")
                                playlistRow(list)
                            }
                        }.buttonStyle(.plain)
                    } else {
                        NavigationLink { Tracks(page: .list(list.id)) } label: {
                            playlistRow(list)
                        }.buttonStyle(.plain).contextMenu {
                            Button("多选") { selected = [list.id]; selecting = true }
                        }
                    }
                }
                if lists.isEmpty { Text("新建歌单，或导入你收藏的音乐").font(.subheadline).foregroundStyle(.secondary).padding(.top, 44) }
            }.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .navigationTitle("我的歌单")
        .toolbar {
            NavigationLink { Tracks(page: .history) } label: { Image(systemName: "clock.arrow.circlepath").accessibilityLabel("最近播放") }
        }
        .alert("新建歌单", isPresented: $creating) {
            TextField("歌单名称", text: $name)
            Button("取消", role: .cancel) {}
            Button("新建") { player.create(Playlist(title: name)) }.disabled(name.trim.isEmpty)
        }
        .confirmationDialog("删除所选的 \(selected.count) 个歌单？", isPresented: $deleting, titleVisibility: .visible) {
            Button("删除歌单", role: .destructive) { player.removeLists(selected); selecting = false; selected.removeAll() }
        }
        .sheet(isPresented: $importing) { ImportView(initial: nil) }
    }

    func playlistRow(_ list: Playlist) -> some View {
        HStack(spacing: 14) {
            Cover(track: list.tracks.first, size: 58)
            VStack(alignment: .leading, spacing: 6) {
                Text(list.title).font(.headline).lineLimit(1)
                Text("\(list.tracks.count) 首歌曲").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if !selecting { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary) }
        }.contentShape(Rectangle())
    }
}

struct MixBanner: View {
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 7) {
                Text("每日推荐").font(.title2.bold())
                Text("新歌榜  ·  热歌榜").font(.caption).opacity(0.75)
                Label("听一听", systemImage: "play.fill").font(.caption.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 15).padding(.vertical, 8).background(Color.jade, in: Capsule())
            }.foregroundStyle(Color(red: 0.05, green: 0.22, blue: 0.16))
            Spacer()
            ZStack {
                Circle().fill(AngularGradient(colors: [.black, Color(white: 0.30), .black, Color(white: 0.23), .black], center: .center))
                ForEach(0..<10, id: \.self) { i in Circle().stroke(.white.opacity(0.12), lineWidth: 0.6).padding(CGFloat(5 + i * 3)) }
                Circle().fill(Color(red: 1, green: 0.82, blue: 0.48)).frame(width: 43)
                Circle().fill(Color.jade).frame(width: 10)
                Capsule().fill(.white).frame(width: 5, height: 65).rotationEffect(.degrees(24)).offset(x: 48, y: -22)
            }.frame(width: 116, height: 116).offset(y: 9)
        }.padding(.horizontal, 20).padding(.vertical, 8)
            .background(LinearGradient(colors: [Color(red: 0.87, green: 0.96, blue: 0.86), Color(red: 0.67, green: 0.88, blue: 0.80)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

struct ImportView: View {
    let initial: URL?
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var player: Player
    @State private var text = ""
    @State private var name = ""
    @State private var error = ""
    @State private var preview: Playlist?
    @State private var choose = false
    @State private var reading = false
    var body: some View {
        NavigationStack {
            Form {
                if let preview {
                    Section("歌单名称") { TextField("名称", text: $name) }
                    Section("共 \(preview.tracks.count) 首 · 保留原顺序") {
                        ForEach(preview.tracks.prefix(5)) { song in TrackTitle(track: song, subtitle: song.artist) }
                    }
                    Button("确认导入") { player.create(Playlist(title: name, tracks: preview.tracks)); dismiss() }
                    Button("重新选择") { self.preview = nil }
                } else {
                    Section("粘贴公开歌单链接，或每行填写「歌手 - 歌名」") {
                        TextEditor(text: $text).frame(minHeight: 118)
                        Button("读取歌单") { read(nil) }.disabled(text.trim.isEmpty || reading)
                    }
                    Button("选择 TXT、CSV、M3U 或 JSON 文件") { choose = true }.disabled(reading)
                    if reading { ProgressView("正在读取…") }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("导入歌单").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("取消") { dismiss() } }
            .fileImporter(isPresented: $choose, allowedContentTypes: [.data]) { result in
                if case .success(let url) = result { read(url) }
            }
            .onAppear { if let initial, !reading && preview == nil { read(initial) } }
        }
    }
    func read(_ url: URL?) {
        reading = true
        error = ""
        let input = text
        Task {
            defer { reading = false }
            do {
                let list = try await Self.load(url, input)
                preview = list
                name = list.title
            } catch { self.error = "读取失败，请检查公开链接或改用 8 MB 以内的文本歌单。" }
        }
    }
    nonisolated static func load(_ url: URL?, _ text: String) async throws -> Playlist {
        guard let url else { return try await Catalog.playlist(text) }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let limit = 8 * 1024 * 1024
        guard let bytes = try handle.read(upToCount: limit + 1), bytes.count <= limit,
              let string = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: .utf16),
              !string.contains("\0") else { throw URLError(.cannotDecodeContentData) }
        return try await Catalog.playlist(string, filename: url.deletingPathExtension().lastPathComponent)
    }
}
