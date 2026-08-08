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

struct GameView: View {
    @StateObject private var viewModel = GameViewModel()
    @State private var showAttackMenu = false
    @State private var autoStartMatch = false
    @State private var showAbout = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // SpriteKit Scene
                SpriteView(scene: viewModel.scene)
                    .ignoresSafeArea()
                    .onAppear {
                        viewModel.updateSceneSize(geometry.size)
                        viewModel.setup()
                        // Screenshot capture hook — lands on a deterministic demo
                        // scene for App Store screenshots. No-op in production.
                        if let scene = ScreenshotMode.scene {
                            viewModel.seedScreenshotDemo(scene: scene)
                            if scene == "attack" { showAttackMenu = true }
                        }
                    }
                    .onChange(of: geometry.size) { _, newSize in
                        viewModel.updateSceneSize(newSize)
                        viewModel.setupIfNeeded()
                    }

                // Attack Mode Button (top right corner)
                // Only show on welcome screen (showGetReady) or game over screen
                if viewModel.showGetReady || viewModel.showGameOver {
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
                            .padding(.trailing, 16)
                            .padding(.top, 50)
                        }
                        HStack {
                            Spacer()
                            Button(action: { showAbout = true }) {
                                Image(systemName: "info.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundColor(.white)
                                    .shadow(color: .black.opacity(0.4), radius: 3)
                            }
                            .accessibilityLabel(Text("About Wise Flyer"))
                            .padding(.trailing, 16)
                            .padding(.top, 8)
                        }
                        Spacer()
                    }
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.3), value: viewModel.showGetReady)
                    .animation(.easeInOut(duration: 0.3), value: viewModel.showGameOver)
                }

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
                            GKAccessPoint.shared.trigger(state: .leaderboards) {}
                        },
                        onTap: {
                            viewModel.startGame()
                        }
                    )
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
        }
        .sheet(isPresented: $showAttackMenu, onDismiss: {
            // Reset flags when sheet is dismissed
            autoStartMatch = false
        }) {
            AttackMenuView(autoStartMatch: autoStartMatch)
        }
        .sheet(isPresented: $showAbout) {
            AboutView(isPresented: $showAbout)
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
        guard url.host == "attack" else { return }

        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            // Check for startMatch flag (from iMessage)
            if let startMatch = components.queryItems?.first(where: { $0.name == "startMatch" })?.value,
               startMatch == "true" {
                autoStartMatch = true
                #if DEBUG
                print("🎮 Auto-start match enabled from deep link")
                #endif
            }
        }

        // Open Attack menu - will auto-start matchmaking if autoStartMatch is true
        showAttackMenu = true
    }
}

/// About/Support sheet: the game has no settings screen, so the MillerKit
/// support + rating sections get their own small surface off the main menu.
struct AboutView: View {
    @Binding var isPresented: Bool

    var body: some View {
        NavigationView {
            Form {
                SupportSection(app: .wiseFlyer)
                LoveThisAppSection(app: .wiseFlyer)
            }
            .navigationTitle(Text("About Wise Flyer"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button(action: {
                isPresented = false
            }) {
                Text("Done")
            })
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
                                    .padding(.leading, 26)
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 20) {
                                Text("\(currentScore)")
                                    .font(.custom("Courier New", size: 20).bold())
                                    .foregroundColor(Color(red: 0.343, green: 0.199, blue: 0.187))

                                Text("\(bestScore)")
                                    .font(.custom("Courier New", size: 20).bold())
                                    .foregroundColor(Color(red: 0.343, green: 0.199, blue: 0.187))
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
                    .offset(y: -4)
                }
            }
            .frame(width: 320)
        }
    }
}

class GameViewModel: NSObject, ObservableObject, SceneDelegate, @unchecked Sendable {
    @Published var showGetReady = false
    @Published var showGameOver = false
    @Published var currentScore = 0
    @Published var bestScore = 0
    @Published var medalImage: String? = nil

    var scene: Scene!
    private var musicPlayer: MusicPlayer?

    override init() {
        super.init()

        // Create scene with initial size (will be updated when view appears)
        scene = Scene(size: CGSize(width: 100, height: 100))
        scene.scaleMode = .aspectFill
        scene.sceneDelegate = self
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
            scene.startGame()
        }
    }

    private var hasSetupScene = false

    /// Seeds a deterministic demo state for App Store screenshot capture.
    /// Only reached when `ScreenshotMode` is active (a launch argument), so it
    /// is a no-op in production and touches no real player data.
    func seedScreenshotDemo(scene: String) {
        switch scene {
        case "gameover":
            currentScore = 42
            bestScore = 99
            medalImage = "medal_gold"
            showGetReady = false
            showGameOver = true
        case "welcome":
            showGameOver = false
            showGetReady = true
        case "gameplay":
            // Deterministic staged mid-flight (seeded pipes, owl in the first
            // gap, score label only) — see Scene.stageScreenshotGameplay().
            self.scene.stageScreenshotGameplay()
            showGetReady = false
            showGameOver = false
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
        if !ScreenshotMode.isActive {
            GameCenter().authenticateLocalPlayer()
        }

        do {
            musicPlayer = try MusicPlayer(filename: "TechyOwlFlyerMusic", type: "mp3")
            musicPlayer?.play()
        } catch {}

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
        scene.startGame()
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
        withAnimation(.easeOut(duration: 0.2)) {
            showGameOver = false
            showGetReady = true
        }
    }

    func eventPlay() {
        withAnimation(.easeOut(duration: 0.5)) {
            showGetReady = false
        }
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
