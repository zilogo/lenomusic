import SwiftUI

struct NowPlaying: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var player: Player
    @State private var showingLyrics = false
    @State private var adding = false
    var body: some View {
        if let song = player.current {
            GeometryReader { proxy in
                let edge = max(155, min(proxy.size.width - 62, proxy.size.height - 415))
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        HStack {
                            Button { dismiss() } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }
                            Spacer()
                            Button("歌曲") { showingLyrics = false }.foregroundStyle(showingLyrics ? Color.secondary : Color.jade)
                            Button("歌词") { showingLyrics = true }.foregroundStyle(showingLyrics ? Color.jade : Color.secondary)
                            Spacer()
                            Color.clear.frame(width: 44, height: 44)
                        }.font(.headline)
                        if showingLyrics {
                            LyricPanel(clock: player.clock).frame(height: edge)
                        } else {
                            Button { showingLyrics = true } label: {
                                Cover(track: song, size: edge).shadow(color: .black.opacity(0.11), radius: 18, y: 10)
                            }.buttonStyle(.plain)
                        }
                        VStack(spacing: 8) {
                            Text(song.title).font(.title2.bold()).lineLimit(1)
                            Text(song.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            Text(player.tag).font(.caption.bold()).foregroundStyle(Color.jade)
                                .padding(.horizontal, 12).padding(.vertical, 5).background(Color.mintWash, in: Capsule())
                        }.padding(.top, 12)
                        Timeline(clock: player.clock)
                        HStack {
                            Button { adding = true } label: { Image(systemName: "plus.circle").frame(width: 35, height: 44) }
                            Spacer()
                            Button { player.skip(-1) } label: { Image(systemName: "backward.end.fill").frame(width: 36, height: 48) }
                            Spacer()
                            Button(action: player.toggle) {
                                ZStack {
                                    Circle().fill(Color.jade)
                                    if player.loading { ProgressView().tint(.white) }
                                    else { Image(systemName: player.playing ? "pause.fill" : "play.fill").foregroundStyle(.white) }
                                }.frame(width: 68, height: 68)
                            }
                            Spacer()
                            Button { player.skip(1) } label: { Image(systemName: "forward.end.fill").frame(width: 36, height: 48) }
                            Spacer()
                            DownloadButton(song: song)
                        }.font(.title2)
                        ModeButton()
                    }.padding(.horizontal, 26).padding(.bottom, 14)
                        .frame(minHeight: proxy.size.height)
                }
            }
            .sheet(isPresented: $adding) { AddToList(song: song) }
            .overlay(alignment: .top) { Notice() }
        }
    }
}

struct Timeline: View {
    @ObservedObject var clock: PlaybackClock
    @EnvironmentObject var player: Player
    @State private var dragging: Double?
    func stamp(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
    var body: some View {
        let limit = max(1, player.duration)
        VStack(spacing: 0) {
            Slider(value: Binding(get: { min(dragging ?? clock.seconds, limit) }, set: { dragging = $0 }),
                   in: 0...limit, onEditingChanged: { editing in
                if !editing, let value = dragging { player.seek(value); dragging = nil }
            }).disabled(player.loading || player.duration <= 0)
            HStack {
                Text(stamp(dragging ?? clock.seconds))
                Spacer()
                Text(stamp(player.duration))
            }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.onChange(of: player.current?.id) { _ in dragging = nil }
    }
}

struct LyricPanel: View {
    @ObservedObject var clock: PlaybackClock
    @EnvironmentObject var player: Player
    @State private var manualUntil = Date.distantPast
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var body: some View {
        let selected = player.lyrics.last { $0.time >= 0 && $0.time <= clock.seconds }?.id
        if player.fetching { ProgressView("正在加载歌词…") }
        else if player.lyrics.isEmpty { Text("暂无歌词").foregroundStyle(.secondary) }
        else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 20) {
                        ForEach(player.lyrics) { line in
                            Button {
                                if line.time >= 0 { manualUntil = .distantPast; player.seek(line.time) }
                            } label: {
                                Text(line.text).font(.body.weight(line.id == selected ? .bold : .regular))
                                    .foregroundStyle(line.id == selected ? Color.jade : Color.secondary)
                                    .multilineTextAlignment(.center)
                            }.id(line.id)
                        }
                    }.padding(.vertical, 58)
                }
                .simultaneousGesture(DragGesture().onChanged { _ in manualUntil = Date().addingTimeInterval(3) })
                .onAppear { if let selected { proxy.scrollTo(selected, anchor: .center) } }
                .onChange(of: selected) { index in
                    guard let index, Date() > manualUntil else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.23)) { proxy.scrollTo(index, anchor: .center) }
                }
            }
        }
    }
}
