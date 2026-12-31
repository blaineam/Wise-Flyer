//
//  GameView.swift
//  WiseFlyer
//
//  SwiftUI implementation replacing storyboards
//

import SwiftUI
import SpriteKit
import GameKit
import MillerKit
import MillerSuite

/// Collects the window-space frames of the HUD buttons so the SpriteKit scene
/// can be told not to treat taps on them as gameplay.
private struct HUDFrameKey: PreferenceKey {
    static var defaultValue: [CGRect] { [] }
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

private extension View {
    func reportsHUDFrame() -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(key: HUDFrameKey.self, value: [proxy.frame(in: .global)])
            }
        )
    }
}

struct GameView: View {
    @StateObject private var viewModel = GameViewModel()
    /// Which modal is up. Replaces the two separate booleans: they fed two
    /// sheet modifiers, and SwiftUI only ever presented the first.
    ///
    /// The Attack case carries the deep link's auto-start flag. It used to be
    /// a separate @State read inside the sheet's content closure, which saw
    /// the value from before the deep link set it, so
    /// wiseflyer://attack?startMatch=true (the iMessage hand-off) opened the
    /// menu but never the matchmaker. Presenting on the value cannot race.
    enum ActiveSheet: Identifiable, Equatable {
        case attack(autoStartMatch: Bool)
        case about
        case race
        case looks(LookKind)
        case paywall
        var id: String {
            switch self {
            case .race: return "race"
            case .attack: return "attack"
            case .about: return "about"
            case .looks: return "looks"
            case .paywall: return "paywall"
            }
        }
    }
    @State private var activeSheet: ActiveSheet?

    /// Kept so existing call sites (screenshot hooks, routes) read naturally.
    private var showAbout: Bool {
        get { activeSheet == .about }
        nonmutating set { activeSheet = newValue ? .about : (activeSheet == .about ? nil : activeSheet) }
    }
    private var showAttackMenu: Bool {
        get { if case .attack = activeSheet { return true } else { return false } }
        nonmutating set { activeSheet = newValue ? .attack(autoStartMatch: false) : (showAttackMenu ? nil : activeSheet) }
    }
    /// Window-space frames of the HUD buttons, handed to the SKScene so it can
    /// decline the touches they own.
    @State private var hudFrames: [CGRect] = []

    /// A pack, a plan, or the game itself from when it cost money.
    private var hasBoughtSomething: Bool {
        let access = Hangar.shared.access
        return access.earlierBuyer || access.member || !access.owned.isEmpty
    }

    private var hudVisible: Bool { viewModel.showGetReady || viewModel.showGameOver }

    private func syncHUDExclusions() {
        // A little slop so the edge of a fingertip still counts as the button.
        viewModel.scene?.hudExclusionRects = hudVisible ? hudFrames.map { $0.insetBy(dx: -8, dy: -8) } : []
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // SpriteKit Scene
                SpriteView(scene: viewModel.scene)
                    .ignoresSafeArea()
                    // One element for the whole play field; its value is the
                    // game phase (ready / playing / gameOver).
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.allowsDirectInteraction)
                    // Behind the level limit card there is nothing to fly, and on iPad
                    // the play field would otherwise be found in front of its buttons.
                    .accessibilityHidden(viewModel.heldLevel != nil)
                    .accessibilityIdentifier("game.canvas")
                    .accessibilityValue(viewModel.phase.rawValue)
                    .onAppear {
                        viewModel.updateSceneSize(geometry.size)
                        viewModel.setup()
                        // Screenshot capture hook — lands on a deterministic demo
                        // scene for App Store screenshots. No-op in production.
                        if let scene = ScreenshotMode.scene {
                            viewModel.seedScreenshotDemo(scene: scene)
                            if scene == "attack" { showAttackMenu = true }
                        }
                        // DEBUG-only UI-test routes (UITestMode); nil in Release.
                        // Next run-loop turn: with animations off, a sheet
                        // presented during the first onAppear is dropped.
                        if let route = UITestMode.route {
                            DispatchQueue.main.async {
                                switch route {
                                case "about": showAbout = true
                                case "race": activeSheet = .race
                                case "looks": activeSheet = .looks(.map)
                                case "paywall": activeSheet = .paywall
                                case "levelLimit": viewModel.stageLevelLimit()
                                case "attack", "attackError", "matchEnd-win", "matchEnd-loss": showAttackMenu = true
                                default: break
                                }
                            }
                        }
                    }
                    .onChange(of: geometry.size) { _, newSize in
                        viewModel.updateSceneSize(newSize)
                        viewModel.setupIfNeeded()
                    }

                // ATTACK + info buttons (top right corner), shown on the welcome
                // and game-over screens.
                //
                // Deliberately always mounted and hidden with opacity rather
                // than removed with an `if`: a removed view has its in-flight
                // press cancelled, and the game flips `showGetReady` on touch-
                // DOWN, which used to tear this HUD out from under the user's
                // finger before the button could fire.
                VStack {
                    HStack {
                        Spacer()
                        Button(action: { showAttackMenu = true }) {
                            Text("ATTACK")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    LinearGradient(
                                        colors: [.orange, .red],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(8)
                                .shadow(color: .orange.opacity(0.5), radius: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("hud.attackButton")
                        .reportsHUDFrame()
                        .padding(.trailing, 16)
                        .padding(.top, 50)
                    }
                    HStack {
                        Spacer()
                        // Cross-play: race friends (iOS or any browser) on the same seeded pipes.
                        Button(action: { activeSheet = .race }) {
                            Label("RACE", systemImage: "link")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    LinearGradient(
                                        colors: [Color(red: 0.20, green: 0.55, blue: 0.85), Color(red: 0.42, green: 0.36, blue: 0.90)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(8)
                                .shadow(color: Color(red: 0.20, green: 0.55, blue: 0.85).opacity(0.5), radius: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Race friends by link"))
                        .accessibilityIdentifier("hud.raceButton")
                        .reportsHUDFrame()
                        .padding(.trailing, 16)
                        .padding(.top, 6)
                    }
                    HStack {
                        Spacer()
                        // Maps, birds, pipes, trails and fireworks.
                        Button(action: { activeSheet = .looks(.map) }) {
                            Label("LOOKS", systemImage: "paintbrush.fill")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    LinearGradient(
                                        colors: [Color(red: 0.93, green: 0.30, blue: 0.62), Color(red: 0.55, green: 0.33, blue: 0.95)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(8)
                                .shadow(color: Color(red: 0.75, green: 0.32, blue: 0.80).opacity(0.5), radius: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Looks: maps, birds, pipes, trails and fireworks"))
                        .accessibilityIdentifier("hud.looksButton")
                        .reportsHUDFrame()
                        .padding(.trailing, 16)
                        .padding(.top, 6)
                    }
                    HStack {
                        Spacer()
                        Button(action: { showAbout = true }) {
                            Image(systemName: "info.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.white)
                                .shadow(color: .black.opacity(0.4), radius: 3)
                                // A 24pt glyph is a 24pt tap target; the rest of
                                // the 44pt minimum has to be asked for.
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("About Wise Flyer"))
                        .accessibilityIdentifier("hud.aboutButton")
                        .reportsHUDFrame()
                        .padding(.trailing, 8)
                        .padding(.top, 4)
                    }
                    Spacer()
                }
                // Packs and plans, in the free corner, in the LOOKS button's colors: a gem until something is paid for.
                .overlay(alignment: .topLeading) {
                    SuitePlansButton(owned: hasBoughtSomething,
                                     colors: [Color(red: 0.93, green: 0.30, blue: 0.62), Color(red: 0.55, green: 0.33, blue: 0.95)],
                                     still: !hudVisible) {
                        activeSheet = .paywall
                    }
                    .reportsHUDFrame()
                    .padding(.leading, 16)
                    .padding(.top, 50)
                }
                .opacity(hudVisible ? 1 : 0)
                .allowsHitTesting(hudVisible)
                .animation(.easeInOut(duration: 0.3), value: viewModel.showGetReady)
                .animation(.easeInOut(duration: 0.3), value: viewModel.showGameOver)
                // Above GameOverView, whose full-screen invisible tap catcher
                // otherwise swallows every tap on these buttons.
                .zIndex(10)

                // Get Ready overlay
                if viewModel.showGetReady {
                    GetReadyView()
                        .transition(.opacity)
                }

                // Game Over overlay
                if viewModel.showGameOver {
                    GameOverView(
                        currentScore: viewModel.currentScore,
                        bestScore: viewModel.bestScore,
                        medal: viewModel.medalImage,
                        onLeaderboardTap: {
                            // GKAccessPoint.trigger is the iOS 26 replacement
                            // for the deprecated GKGameCenterViewController —
                            // the system presents and dismisses the sheet.
                            guard !UITestMode.isActive else { return }
                            GKAccessPoint.shared.trigger(state: .leaderboards) {}
                        },
                        onTap: {
                            viewModel.startGame()
                        }
                    )
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }

                // The free levels are flown; the round waits behind this.
                if let level = viewModel.heldLevel {
                    LevelLimitView(level: level,
                                   onLand: { viewModel.landAtLimit() },
                                   onSeeAll: { activeSheet = .paywall })
                        .transition(.opacity)
                        .zIndex(20)
                }

                if viewModel.showFlyOn {
                    Text("Tap to fly on!")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.6), radius: 6)
                        .padding(.top, geometry.size.height * 0.5)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("limit.flyOn")
                        .transition(.opacity)
                }
            }
            // SpriteKit sees every touch first (the SKView is a real UIView
            // beneath the SwiftUI overlay), so the scene has to be told which
            // rectangles belong to the HUD. Cleared while the HUD is hidden so
            // the top-right corner is never a dead spot mid-flight.
            .onPreferenceChange(HUDFrameKey.self) { frames in
                hudFrames = frames
            }
            .onChange(of: hudFrames) { _, _ in syncHUDExclusions() }
            .onChange(of: hudVisible) { _, _ in syncHUDExclusions() }
            // Endless levels just arrived, by purchase, Restore or another app: the held round goes on.
            .onChange(of: Hangar.shared.access.hasEndless) { _, endless in
                if endless { viewModel.liftLevelLimit() }
            }
        }
        // ONE sheet, not two. SwiftUI honours a single sheet modifier per view
        // level — a second `.sheet(isPresented:)` here is silently ignored, which
        // is why the info button appeared wired but never presented anything.
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .attack(let autoStartMatch): AttackMenuView(autoStartMatch: autoStartMatch)
            case .race: RaceView()
            case .looks(let kind):
                LooksView(kind: kind, onSeeAll: { activeSheet = .paywall }, onClose: { activeSheet = nil })
            case .paywall:
                FlyerPaywallView(onClose: { activeSheet = nil })
            case .about:  AboutView(isPresented: Binding(
                get: { activeSheet == .about },
                set: { if !$0 { activeSheet = nil } }
            ))
            }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "wiseflyer" else { return }

        #if DEBUG
        print("🔗 Deep link received: \(url)")
        #endif

        // Handle wiseflyer://attack or wiseflyer://attack?startMatch=true
        let link = AttackDeepLink.parse(url)
        guard link.openAttack else { return }

        #if DEBUG
        if link.autoStart { print("🎮 Auto-start match enabled from deep link") }
        #endif

        // Open Attack menu - will auto-start matchmaking if autoStartMatch is true
        activeSheet = .attack(autoStartMatch: link.autoStart)
    }
}

/// Pure parse of the `wiseflyer://attack[?startMatch=true]` deep link (the
/// iMessage extension's "play on Game Center" hand-off).
enum AttackDeepLink {
    static func parse(_ url: URL) -> (openAttack: Bool, autoStart: Bool) {
        guard url.scheme == "wiseflyer", url.host == "attack" else { return (false, false) }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        // Check for startMatch flag (from iMessage)
        let autoStart = components?.queryItems?.first(where: { $0.name == "startMatch" })?.value == "true"
        return (true, autoStart)
    }
}

/// About/Support sheet: the game has no settings screen, so the MillerKit
/// support + rating sections get their own small surface off the main menu.
struct AboutView: View {
    @Binding var isPresented: Bool

    var body: some View {
        NavigationView {
            Form {
                FlyerPlansSection()
                SupportSection(app: .wiseFlyer)
                LoveThisAppSection(app: .wiseFlyer)
            }
            .task { await SuiteShop.shared.load() }
            .accessibilityIdentifier("about.form")
            .navigationTitle(Text("About Wise Flyer"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button(action: {
                isPresented = false
            }) {
                Text("Done")
            }
            .accessibilityIdentifier("about.doneButton"))
        }
    }
}

struct GetReadyView: View {
    var body: some View {
        VStack(spacing: 17) {
            if let image = UIImage(named: "get_ready") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 260, height: 45)
            }

            if let image = UIImage(named: "taptap") {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 240, height: 110)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("getReady.overlay")
    }
}

struct GameOverView: View {
    let currentScore: Int
    let bestScore: Int
    let medal: String?
    let onLeaderboardTap: () -> Void
    let onTap: () -> Void

    @State private var flashOpacity: Double = 0.9

    var body: some View {
        ZStack {
            // White flash that fades out
            Color.white
                .opacity(flashOpacity)
                .ignoresSafeArea()
                .onAppear {
                    withAnimation(.easeOut(duration: 0.4)) {
                        flashOpacity = 0
                    }
                }

            // Tap area (invisible)
            Color.clear
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    onTap()
                }

            // Game over content
            VStack(spacing: 17) {
                if let image = UIImage(named: "game_over") {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 260, height: 45)
                }

                VStack(spacing: 0) {
                    ZStack {
                        if let image = UIImage(named: "medal_plate") {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 226, height: 116)
                        }

                        HStack {
                            if let medalName = medal, let image = UIImage(named: medalName) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 44, height: 44)
                                    .accessibilityIdentifier("gameOver.medal")
                                    .accessibilityValue(medalName)
                                    .padding(.leading, 26)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 20) {
                                Text("\(currentScore)")
                                    .font(.custom("Courier New", size: 20).bold())
                                    .foregroundColor(Color(red: 0.343, green: 0.199, blue: 0.187))
                                    .accessibilityIdentifier("gameOver.score")

                                Text("\(bestScore)")
                                    .font(.custom("Courier New", size: 20).bold())
                                    .foregroundColor(Color(red: 0.343, green: 0.199, blue: 0.187))
                                    .accessibilityIdentifier("gameOver.best")
                            }
                            .padding(.trailing, 24)
                            .padding(.top, 18)
                        }
                        .frame(width: 226, height: 116)
                    }

                    Button(action: onLeaderboardTap) {
                        if let image = UIImage(named: "wfrankings") {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 226, height: 53)
                        }
                    }
                    .accessibilityIdentifier("gameOver.rankingsButton")
                    .offset(y: -4)
                }
            }
            .frame(width: 320)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("gameOver.overlay")
        }
    }
}

class GameViewModel: NSObject, ObservableObject, SceneDelegate, @unchecked Sendable {
    /// Where the classic round is: waiting for the first tap, in flight, or
    /// crashed. Exposed as the play field's accessibility value.
    enum Phase: String {
        case ready, playing, gameOver
        /// Held in mid-air at the last free level.
        case held
    }
    @Published var phase: Phase = .ready
    @Published var showGetReady = false
    @Published var showGameOver = false
    @Published var currentScore = 0
    @Published var bestScore = 0
    @Published var medalImage: String? = nil
    /// Set while a round waits at the level limit.
    @Published var heldLevel: Int?
    /// Endless levels were just unlocked: the next tap flies on.
    @Published var showFlyOn = false

    var scene: Scene!
    private var musicPlayer: MusicPlayer?

    override init() {
        super.init()

        // Create scene with initial size (will be updated when view appears)
        scene = Scene(size: CGSize(width: 100, height: 100))
        scene.scaleMode = .aspectFill
        scene.sceneDelegate = self
        // Screenshots of the free game keep the classic look.
        if !ScreenshotMode.isActive { scene.lookForNextRound = { Hangar.shared.nextLook() } }
        scene.levelLimit = { Hangar.shared.access.levelLimit }
    }

    func updateSceneSize(_ size: CGSize) {
        // Guard against invalid sizes
        guard size.width > 0, size.height > 0 else { return }

        // Update scene size when geometry changes (e.g., rotation)
        let oldSize = scene.size
        scene.size = size

        // If size changed significantly (rotation), restart the game to rebuild layout
        if abs(oldSize.width - size.width) > 10 || abs(oldSize.height - size.height) > 10 {
            // Determine device scale (2x for iPad and Mac)
            // Scene-size based, matching Scene.init — small iPadOS windows get 1x.
            let deviceScale: CGFloat = ProcessInfo.processInfo.isiOSAppOnMac ? 3.0 : (min(size.width, size.height) >= 700 ? 2.0 : 1.0)

            // Horizontal spacing is calculated dynamically in createObstacles() based on bird physics
            // Gap size is calculated dynamically in place() based on available space

            // Scale scrolling speeds for device
            scene.BACK_SCROLLING_SPEED = 0.5 * deviceScale
            scene.FLOOR_SCROLLING_SPEED = 3.0 * deviceScale
            scene.FIRST_OBSTACLE_PADDING = 100
            scene.deviceScale = deviceScale

            // Restart to rebuild all nodes with new dimensions
            restartScene()
        }
    }

    /// The screenshot-rig scene seeded at launch, if any. Kept so a scene
    /// restart (a late layout pass resizing the play field, or setup deferred
    /// until the view has a real size) re-stages it instead of dropping back
    /// to Get Ready. Always nil outside the rig's launch flag.
    private var stagedScreenshotScene: String?

    /// Rebuilds the scene; under the screenshot rig, re-stages its scene.
    private func restartScene() {
        scene.startGame()
        if let staged = stagedScreenshotScene {
            seedScreenshotDemo(scene: staged)
        }
    }

    private var hasSetupScene = false

    /// Seeds a deterministic demo state for App Store screenshot capture.
    /// Only reached when `ScreenshotMode` is active (a launch argument), so it
    /// is a no-op in production and touches no real player data.
    func seedScreenshotDemo(scene: String) {
        stagedScreenshotScene = scene
        switch scene {
        case "gameover":
            currentScore = 42
            bestScore = 99
            medalImage = "medal_gold"
            showGetReady = false
            showGameOver = true
            phase = .gameOver
        case "welcome":
            showGameOver = false
            showGetReady = true
        case "gameplay":
            // Deterministic staged mid-flight (seeded pipes, owl in the first
            // gap, score label only) — see Scene.stageScreenshotGameplay().
            self.scene.stageScreenshotGameplay()
            showGetReady = false
            showGameOver = false
            phase = .playing
        default:
            break
        }
    }

    /// Called on size changes to retry setup if it failed before
    func setupIfNeeded() {
        guard !hasSetupScene else { return }
        setup()
    }

    func setup() {
        // Ensure scene has valid size before full setup
        guard scene.size.width > 200, scene.size.height > 200 else {
            #if DEBUG
            print("⚠️ GameView scene size too small, deferring setup: \(scene.size)")
            #endif
            return
        }

        // Prevent duplicate setup
        guard !hasSetupScene else { return }
        hasSetupScene = true

        // Skip Game Center auth during screenshot capture — keeps the run
        // deterministic and PII-free (no sign-in sheet, no real account).
        // UI-test mode (DEBUG only) skips it too, plays no music, and fixes the
        // pipe layout with a seed.
        if !ScreenshotMode.isActive && !UITestMode.isActive {
            GameCenter().authenticateLocalPlayer()
        }

        if UITestMode.isActive {
            scene.seededRandom = SeededRandom(seed: 1)
        } else {
            do {
                musicPlayer = try MusicPlayer(filename: "TechyOwlFlyerMusic", type: "mp3")
                musicPlayer?.play()
            } catch {}
        }

        // Observe app background/foreground notifications
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )

        // Start the game after setup
        restartScene()
    }

    @objc func appDidEnterBackground() {
        musicPlayer?.stop()
    }

    @objc func appWillEnterForeground() {
        musicPlayer?.play()
    }

    func startGame() {
        withAnimation(.easeIn(duration: 0.2)) {
            showGameOver = false
        }
        scene.startGame()
    }

    // MARK: - SceneDelegate

    func eventStart() {
        phase = .ready
        heldLevel = nil
        showFlyOn = false
        withAnimation(.easeOut(duration: 0.2)) {
            showGameOver = false
            showGetReady = true
        }
    }

    func eventPlay() {
        phase = .playing
        withAnimation(.easeOut(duration: 0.5)) {
            showGetReady = false
            showFlyOn = false
        }
    }

    // MARK: - The level limit

    func eventLevelLimit(score: Int) {
        phase = .held
        // Kept right away, in case the app is closed here. No review request on top of an offer.
        Score.keepBest(score)
        withAnimation(.easeOut(duration: 0.3)) { heldLevel = score }
        // Unlocked in the moment between the last pipe and the stop.
        if Hangar.shared.access.hasEndless { liftLevelLimit() }
    }

    /// The limit is gone while a round waits: carry on from the same spot.
    func liftLevelLimit() {
        guard heldLevel != nil else { return }
        scene.armResume()
        withAnimation(.easeOut(duration: 0.3)) {
            heldLevel = nil
            showFlyOn = true
        }
    }

    /// Ends the held round as a finished flight.
    func landAtLimit() {
        guard heldLevel != nil else { return }
        withAnimation(.easeOut(duration: 0.3)) { heldLevel = nil }
        scene.landAtLimit()
    }

    /// UI tests: a round already waiting at the limit.
    func stageLevelLimit() {
        withAnimation(nil) { showGetReady = false }
        scene.stageAtLimit(FlyerAccess.freeLevels)
        showGetReady = false
    }

    func eventBirdDeath() {
        // Determine medal based on score
        if scene.score >= 50 {
            medalImage = "medal_platinum"
        } else if scene.score >= 30 {
            medalImage = "medal_gold"
        } else if scene.score >= 15 {
            medalImage = "medal_silver"
        } else if scene.score >= 5 {
            medalImage = "medal_bronze"
        } else {
            medalImage = nil
        }

        currentScore = scene.score
        bestScore = Score.bestScoreCache()
        phase = .gameOver

        withAnimation(.easeIn(duration: 0.6)) {
            showGameOver = true
        }
    }

    func eventGameOver(score: Int) {
        // Register score with GameCenter
        Score.registerScore(score, onNewBest: nil)
    }

    func rankingsView() -> UIButton {
        // Not needed in SwiftUI implementation
        return UIButton()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        musicPlayer?.stop()
    }
}

/// Gated screenshot-capture flow. The capture pipeline launches the app with
/// `-WiseFlyerScreenshotScene <name>` (welcome / gameover / attack) to land on a
/// deterministic App Store screen. Reading only a launch argument keeps this
/// side-effect-free: no keychain, network, Game Center, or real score is touched.
enum ScreenshotMode {
    static let launchFlag = "-WiseFlyerScreenshotScene"
    static var isActive: Bool { scene != nil }
    /// The requested ScreenshotScene, if any.
    static var scene: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: launchFlag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
}
