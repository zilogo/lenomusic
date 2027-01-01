import SwiftUI

enum Page: Equatable {
    case list(UUID), downloads, history, mix
    var listID: UUID? { if case .list(let id) = self { return id }; return nil }
}

struct ModeButton: View {
    @EnvironmentObject var player: Player
    var body: some View {
        Menu {
            Picker("播放模式", selection: $player.mode) {
                ForEach(Mode.allCases) { mode in Label(mode.rawValue, systemImage: mode.icon).tag(mode) }
            }
        } label: {
            Label(player.mode.rawValue, systemImage: player.mode.icon).font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 10).background(Color.mintWash, in: Capsule())
        }.accessibilityLabel("播放模式，" + player.mode.rawValue)
    }
}

struct Tracks: View {
    let page: Page
    @EnvironmentObject var player: Player
    @State private var selecting = false
    @State private var deleting = false
    @State private var renaming = false
    @State private var selection = Set<String>()
    @State private var name = ""
    var list: Playlist? { player.library.playlists.first { $0.id == page.listID } }
    var canEdit: Bool { page == .downloads || page.listID != nil }
    var title: String {
        switch page {
        case .downloads: return "我的下载"
        case .history: return "最近播放"
        case .mix: return "每日推荐"
        case .list: return list?.title ?? "歌单"
        }
    }
    var songs: [Track] {
        switch page {
        case .downloads: return player.library.downloads
        case .history: return player.library.history
        case .mix: return player.library.mix
        case .list: return list?.tracks ?? []
        }
    }
    var body: some View {
        let rows = songs
        ScrollView {
            LazyVStack(spacing: 16) {
                if !rows.isEmpty {
                    HStack {
                        if selecting {
                            Button(selection.count == rows.count ? "取消全选" : "全选") {
                                selection = selection.count == rows.count ? [] : Set(rows.map(\.id))
                            }
                            Button("删除 \(selection.count)", role: .destructive) { deleting = true }.disabled(selection.isEmpty)
                        } else {
                            Button { player.play(rows) } label: { Label("播放全部", systemImage: "play.fill") }
                                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                            ModeButton()
                        }
                        Spacer()
                        if canEdit { Button(selecting ? "完成" : "多选") { selecting.toggle(); selection.removeAll() } }
                    }.font(.subheadline).padding(.vertical, 5)
                    ForEach(rows) { song in
                        if selecting {
                            Button {
                                if !selection.insert(song.id).inserted { selection.remove(song.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: selection.contains(song.id) ? "checkmark.circle.fill" : "circle")
                                    TrackTitle(track: song, subtitle: song.artist)
                                    Spacer()
                                }.frame(minHeight: 50).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        } else {
                            SongRow(song: song, queue: rows, search: false)
                                .contextMenu {
                                    if canEdit { Button("多选") { selection = [song.id]; selecting = true } }
                                    Button("下载") { player.download(song) }
                                }
                        }
                    }
                } else if page == .mix && player.mixing {
                    ProgressView("正在加载推荐…").padding(.top, 100)
                } else {
                    Text(page == .downloads ? "还没有下载歌曲" : "暂无歌曲").foregroundStyle(.secondary).padding(.top, 100)
                    NavigationLink("搜索歌曲") { SearchView() }
                }
            }.padding(18)
        }
        .navigationTitle(title)
        .toolbar {
            if page == .mix {
                Button("换一批") { Task { await player.mix(refresh: true) } }.disabled(player.mixing)
            } else {
                if page.listID != nil { Button("重命名") { name = title; renaming = true } }
                NavigationLink { SearchView() } label: { Image(systemName: "magnifyingglass").accessibilityLabel("搜索") }
            }
        }
        .task { if page == .mix { await player.mix() } }
        .alert("重命名歌单", isPresented: $renaming) {
            TextField("名称", text: $name)
            Button("取消", role: .cancel) {}
            Button("保存") { if let id = page.listID { player.rename(id, name) } }.disabled(name.trim.isEmpty)
        }
        .confirmationDialog(page == .downloads ? "同时删除所选的本地音频文件？" : "从歌单移除所选歌曲？",
                            isPresented: $deleting, titleVisibility: .visible) {
            Button("确认删除 \(selection.count) 首", role: .destructive) {
                player.remove(selection, from: page.listID)
                selecting = false
                selection.removeAll()
            }
        }
    }
}

struct SongRow: View {
    let song: Track
    let queue: [Track]
    let search: Bool
    @EnvironmentObject var player: Player
    @State private var adding = false
    var body: some View {
        HStack(spacing: 10) {
            Button { player.play(queue, at: song, continuous: !search) } label: {
                HStack(spacing: 12) {
                    Cover(track: song, size: 48)
                    TrackTitle(track: song, subtitle: search ? song.source.rawValue + " · " + song.artist : song.artist)
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(player.current?.id == song.id ? Color.jade : Color.primary)
            DownloadButton(song: song)
            Button { adding = true } label: {
                Image(systemName: "plus.circle").frame(width: 35, height: 44).accessibilityLabel("添加到歌单")
            }
        }.sheet(isPresented: $adding) { AddToList(song: song) }
    }
}

struct DownloadButton: View {
    let song: Track
    @EnvironmentObject var player: Player
    var body: some View {
        if player.downloading.contains(song.id) { ProgressView().frame(width: 35, height: 44) }
        else {
            Button { player.download(song) } label: {
                Image(systemName: player.library.downloads.contains(where: { $0.id == song.id }) ? "checkmark.circle" : "arrow.down.to.line")
                    .frame(width: 35, height: 44).accessibilityLabel("下载")
            }
        }
    }
}

struct AddToList: View {
    let song: Track
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var player: Player
    @State private var name = ""
    var body: some View {
        NavigationStack {
            List {
                HStack {
                    TextField("新歌单名称", text: $name)
                    Button("新建并添加") { player.create(Playlist(title: name, tracks: [song])); dismiss() }.disabled(name.trim.isEmpty)
                }
                ForEach(player.library.playlists) { list in
                    Button(list.title) { player.add(song, to: list.id); dismiss() }
                }
            }.navigationTitle("添加到歌单").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("取消") { dismiss() } }
        }.presentationDetents([.medium, .large])
    }
}

struct SearchView: View {
    @State private var text = ""
    @State private var query = ""
    @State private var filter: Source?
    @State private var results: [Source: [Track]] = [:]
    @State private var failed = Set<Source>()
    @State private var requestID = UUID()
    private var rows: [Track] {
        if let filter { return results[filter] ?? [] }
        return Source.online.flatMap { results[$0] ?? [] }
    }
    var body: some View {
        let songs = rows
        ScrollView {
            LazyVStack(spacing: 15) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        chip(nil)
                        ForEach(Source.online) { source in chip(source) }
                    }
                }
                if !query.isEmpty {
                    if let filter, failed.contains(filter) {
                        Button("该音源暂时连接失败，点此重试") { requestID = UUID() }
                    } else if results.count + failed.count < Source.online.count { ProgressView() }
                    else if songs.isEmpty { Button("没有找到歌曲，重新搜索") { requestID = UUID() } }
                }
                ForEach(songs) { song in SongRow(song: song, queue: songs, search: true) }
            }.padding(.horizontal, 18).padding(.vertical, 10)
        }.navigationTitle("搜索").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "歌曲或歌手")
            .onSubmit(of: .search) { query = text.trim; requestID = UUID() }
            .task(id: requestID) {
                let term = query
                results.removeAll()
                failed.removeAll()
                guard !term.isEmpty else { return }
                await withTaskGroup(of: (Source, [Track]?).self) { group in
                    for source in Source.online { group.addTask { (source, try? await Catalog.search(source, term)) } }
                    for await (source, tracks) in group {
                        guard !Task.isCancelled else { return }
                        if let tracks { results[source] = tracks }
                        else { failed.insert(source) }
                    }
                }
            }
    }
    private func chip(_ source: Source?) -> some View {
        Button(source?.rawValue ?? "全部") { filter = source }
            .font(.subheadline.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(source == filter ? Color.white : Color.jade)
            .background(source == filter ? Color.jade : Color.mintWash, in: Capsule())
    }
}
