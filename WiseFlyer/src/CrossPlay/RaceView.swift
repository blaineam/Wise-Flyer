import SwiftUI
import SpriteKit
import TetherKit

/// "Race friends by link": host a lobby (link / QR), race the same seeded pipes as friends on
/// iOS or in a browser (e.g. Android), live ghosts + scoreboard. Classic mode, Game Center and
/// the iMessage Attack matches are separate and untouched.
struct RaceView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = RaceModel()

    var body: some View {
        ZStack {
            switch model.phase {
            case .lobby:
                if !model.isOnline && !model.lobby.isConnected { offline } else { lobbyScreen }
            case .racing, .results:
                RaceFieldView(model: model, onExit: close)
            }
        }
        .background(Color(white: 0.05).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task { model.begin() }
        .onChange(of: model.lobby.peers) { _, _ in model.rosterChanged() }
        .onChange(of: model.lobby.state) { _, _ in model.connectionChanged() }
        .interactiveDismissDisabled(model.phase != .lobby)
    }

    private func close() { Task { await model.leave(); dismiss() } }

    private var lobbyScreen: some View {
        ZStack(alignment: .topLeading) {
            LobbyView(lobby: model.lobby, minimumPlayers: 2) { model.hostStart() }
            Button(action: close) {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary).padding(16)
            }
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("race.close")
        }
    }

    /// The rest of the game is offline-capable; only this mode needs a network.
    private var offline: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.slash").font(.system(size: 44, weight: .semibold)).foregroundStyle(.secondary)
            Text("You're offline").font(.title2.weight(.bold))
            Text("Racing friends needs an internet connection. Everything else in Wise Flyer still works offline.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Close", action: close).buttonStyle(.borderedProminent).padding(.top, 8)
                .accessibilityIdentifier("race.offlineClose")
        }
        .padding(32)
        .accessibilityIdentifier("race.offline")
    }
}

/// The race itself: SpriteKit field + live standings + results.
struct RaceFieldView: View {
    @ObservedObject var model: RaceModel
    var onExit: () -> Void
    @State private var scene: RaceScene = {
        let s = RaceScene(size: CGSize(width: 390, height: 844))
        s.lookForNextRace = { Hangar.shared.nextLook() }
        return s
    }()

    var body: some View {
        ZStack {
            SpriteView(scene: scene)
                .ignoresSafeArea()
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.allowsDirectInteraction)
                .accessibilityIdentifier("race.canvas")
                .accessibilityValue(model.phase == .results ? "results" : "racing")
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    Button(action: onExit) {
                        Label("Leave", systemImage: "xmark").font(.caption.weight(.bold))
                    }
                    .buttonStyle(.bordered).tint(.white)
                    .accessibilityIdentifier("race.leave")
                    Spacer()
                    if model.lobby.state != .connected {
                        Label("Reconnecting…", systemImage: "wifi.exclamationmark")
                            .font(.caption.weight(.semibold)).padding(8)
                            .background(.black.opacity(0.55), in: Capsule())
                            .accessibilityIdentifier("race.reconnecting")
                    }
                }
                .padding(.horizontal, 14).padding(.top, 6)
                liveBoard
                Spacer()
                if model.phase == .racing, model.standings.first(where: \.isMe)?.dead == true {
                    Text("Waiting for the others…").font(.callout.weight(.semibold)).padding(10)
                        .background(.black.opacity(0.55), in: Capsule()).padding(.bottom, 40)
                }
            }
            if model.phase == .results { results }
        }
        .onAppear { scene.model = model }
        .animation(.snappy, value: model.phase)
    }

    private var liveBoard: some View {
        HStack(spacing: 8) {
            ForEach(Array(model.standings.prefix(4))) { row in
                HStack(spacing: 5) {
                    Circle().fill(color(row)).frame(width: 9, height: 9)
                    Text(row.name).lineLimit(1)
                    Text("\(row.score)").fontWeight(.bold).monospacedDigit()
                }
                .font(.caption).padding(.horizontal, 9).padding(.vertical, 5)
                .background(.black.opacity(row.dead ? 0.35 : 0.55), in: Capsule())
                .opacity(row.dead ? 0.7 : 1)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("race.liveBoard")
    }

    private func color(_ row: RaceModel.Standing) -> Color {
        let c = RaceModel.palette[model.color(forPeer: row.isMe ? (model.lobby.myId ?? 0) : row.id)]
        return Color(red: c.r, green: c.g, blue: c.b)
    }

    private var results: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(model.iWon ? LocalizedStringKey("You win!") : LocalizedStringKey("Race over"))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .accessibilityIdentifier("race.resultTitle")
                VStack(spacing: 8) {
                    ForEach(Array(model.standings.enumerated()), id: \.element.id) { i, row in
                        HStack {
                            Text("\(i + 1)").font(.headline.monospacedDigit()).frame(width: 24)
                            Circle().fill(color(row)).frame(width: 10, height: 10)
                            if row.isMe { Text("\(row.name) (you)").lineLimit(1) } else { Text(row.name).lineLimit(1) }
                            if row.left { Image(systemName: "wifi.slash").foregroundStyle(.secondary) }
                            if row.verified == nil && !row.isMe && !row.left {
                                Image(systemName: "questionmark.circle").foregroundStyle(.secondary)
                                    .accessibilityLabel(Text("Score not confirmed"))
                                    .accessibilityIdentifier("race.unconfirmed")
                            }
                            if row.verified == false {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                                    .accessibilityLabel(Text("Scores disagree"))
                            }
                            Spacer()
                            Text("\(row.score)").font(.title3.weight(.bold).monospacedDigit())
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(.white.opacity(i == 0 ? 0.16 : 0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .accessibilityIdentifier("race.resultRows")
                if model.lobby.isHost {
                    Button { model.hostStart() } label: {
                        Text("Race again").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent).tint(Color(red: 0.20, green: 0.55, blue: 0.85))
                    .accessibilityIdentifier("race.again")
                } else {
                    Text("Waiting for the host…").font(.callout).foregroundStyle(.secondary)
                }
                Button("Leave", action: onExit).buttonStyle(.bordered).tint(.white)
                    .accessibilityIdentifier("race.leaveResults")
            }
            .padding(22).frame(maxWidth: 440)
        }
        .transition(.opacity)
    }
}
