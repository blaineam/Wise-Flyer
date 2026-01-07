//
//  MessagesViewController.swift
//  WiseFlyerMessages
//
//  Lightweight iMessage extension controller.
//  Heavy gameplay code is lazy-loaded from iMessageGameplayController.
//

import UIKit
import Messages

extension UIFont {
    func rounded() -> UIFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}

// MARK: - Messages View Controller

class MessagesViewController: MSMessagesAppViewController {

    private var currentMatch: PortableAttackMatch?
    private var matchProvider: iMessageMatchProvider?
    private var gameplayController: iMessageGameplayController?
    private var isGameplayPresented = false

    /// Debounce rapid transition events to prevent crash from rapid swipes
    private var lastTransitionTime: Date = .distantPast
    private let transitionDebounceInterval: TimeInterval = 0.3
    private var isProcessingTransition = false

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.08, blue: 0.15, alpha: 1.0)
        print("🔵 MessagesViewController viewDidLoad")

        // Show simple UI immediately
        setupSimpleUI()
    }

    private func setupSimpleUI() {
        // Clear existing subviews
        for subview in view.subviews { subview.removeFromSuperview() }

        // Remove any existing tap gestures
        view.gestureRecognizers?.forEach { view.removeGestureRecognizer($0) }

        // Stars background (dark with particle-like effect)
        let starsView = UIView()
        starsView.backgroundColor = UIColor(red: 0.02, green: 0.04, blue: 0.12, alpha: 1.0)
        starsView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(starsView)

        // Add some star dots
        for _ in 0..<30 {
            let star = UIView()
            star.backgroundColor = .white
            star.alpha = CGFloat.random(in: 0.3...0.8)
            let size = CGFloat.random(in: 1...3)
            star.frame = CGRect(
                x: CGFloat.random(in: 0...view.bounds.width),
                y: CGFloat.random(in: 0...view.bounds.height),
                width: size, height: size
            )
            star.layer.cornerRadius = size / 2
            starsView.addSubview(star)
        }

        // ATTACK letters with orange glow
        let attackLabel = UILabel()
        attackLabel.text = "ATTACK"
        attackLabel.font = UIFont.systemFont(ofSize: 36, weight: .black).rounded()
        attackLabel.textColor = .systemOrange
        attackLabel.textAlignment = .center
        attackLabel.translatesAutoresizingMaskIntoConstraints = false
        // Orange glow effect
        attackLabel.layer.shadowColor = UIColor.systemOrange.cgColor
        attackLabel.layer.shadowRadius = 8
        attackLabel.layer.shadowOpacity = 0.8
        attackLabel.layer.shadowOffset = .zero
        view.addSubview(attackLabel)

        // Subtitle
        let subtitle = UILabel()
        subtitle.text = "WISE FLYER"
        subtitle.font = UIFont.systemFont(ofSize: 14, weight: .semibold).rounded()
        subtitle.textColor = .white.withAlphaComponent(0.6)
        subtitle.textAlignment = .center
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(subtitle)

        // Send Challenge button
        let button = UIButton(type: .system)
        button.setTitle("Send Challenge", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .bold).rounded()
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .systemOrange
        button.layer.cornerRadius = 14
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(sendChallengeTapped), for: .touchUpInside)
        view.addSubview(button)

        NSLayoutConstraint.activate([
            starsView.topAnchor.constraint(equalTo: view.topAnchor),
            starsView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            starsView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            starsView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            attackLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            attackLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -50),

            subtitle.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            subtitle.topAnchor.constraint(equalTo: attackLabel.bottomAnchor, constant: 8),

            button.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            button.topAnchor.constraint(equalTo: subtitle.bottomAnchor, constant: 30),
            button.widthAnchor.constraint(equalToConstant: 200),
            button.heightAnchor.constraint(equalToConstant: 54)
        ])

        print("🔵 setupSimpleUI complete")
    }

    private func setupLoadingUI(waitingForOpponent: Bool = false) {
        // Clear existing subviews
        for subview in view.subviews { subview.removeFromSuperview() }

        // Remove any existing tap gestures
        view.gestureRecognizers?.forEach { view.removeGestureRecognizer($0) }

        // Dark space background
        view.backgroundColor = UIColor(red: 0.02, green: 0.04, blue: 0.12, alpha: 1.0)

        // Stars background (same as main menu)
        let starsView = UIView()
        starsView.backgroundColor = .clear
        starsView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(starsView)

        // Add some star dots
        for _ in 0..<40 {
            let star = UIView()
            star.backgroundColor = .white
            star.alpha = CGFloat.random(in: 0.2...0.7)
            let size = CGFloat.random(in: 1...2.5)
            star.frame = CGRect(
                x: CGFloat.random(in: 0...view.bounds.width),
                y: CGFloat.random(in: 0...view.bounds.height),
                width: size, height: size
            )
            star.layer.cornerRadius = size / 2
            starsView.addSubview(star)
        }

        // Container for centered content
        let containerView = UIView()
        containerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(containerView)

        // ATTACK title with orange glow
        let attackLabel = UILabel()
        attackLabel.text = "ATTACK"
        attackLabel.font = UIFont.systemFont(ofSize: 32, weight: .black).rounded()
        attackLabel.textColor = .systemOrange
        attackLabel.textAlignment = .center
        attackLabel.translatesAutoresizingMaskIntoConstraints = false
        attackLabel.layer.shadowColor = UIColor.systemOrange.cgColor
        attackLabel.layer.shadowRadius = 8
        attackLabel.layer.shadowOpacity = 0.8
        attackLabel.layer.shadowOffset = .zero
        containerView.addSubview(attackLabel)

        // Subtitle
        let subtitle = UILabel()
        subtitle.text = "WISE FLYER"
        subtitle.font = UIFont.systemFont(ofSize: 12, weight: .semibold).rounded()
        subtitle.textColor = .white.withAlphaComponent(0.5)
        subtitle.textAlignment = .center
        subtitle.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(subtitle)

        // Status message with styling
        let statusLabel = UILabel()
        if waitingForOpponent {
            statusLabel.text = "WAITING FOR OPPONENT"
            statusLabel.textColor = .systemYellow
        } else {
            statusLabel.text = "TAP TO PLAY"
            statusLabel.textColor = .systemGreen
        }
        statusLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold).rounded()
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.layer.shadowColor = statusLabel.textColor.cgColor
        statusLabel.layer.shadowRadius = 6
        statusLabel.layer.shadowOpacity = 0.6
        statusLabel.layer.shadowOffset = .zero
        containerView.addSubview(statusLabel)

        // Animated dots or spinner
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = waitingForOpponent ? .systemYellow : .systemGreen
        spinner.startAnimating()
        spinner.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(spinner)

        NSLayoutConstraint.activate([
            starsView.topAnchor.constraint(equalTo: view.topAnchor),
            starsView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            starsView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            starsView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            containerView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            containerView.widthAnchor.constraint(equalTo: view.widthAnchor),

            attackLabel.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            attackLabel.topAnchor.constraint(equalTo: containerView.topAnchor),

            subtitle.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            subtitle.topAnchor.constraint(equalTo: attackLabel.bottomAnchor, constant: 4),

            statusLabel.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            statusLabel.topAnchor.constraint(equalTo: subtitle.bottomAnchor, constant: 30),

            spinner.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            spinner.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 16),
            spinner.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])

        // Add tap gesture to expand when showing "TAP TO PLAY"
        if !waitingForOpponent {
            let tapGesture = UITapGestureRecognizer(target: self, action: #selector(loadingViewTapped))
            view.addGestureRecognizer(tapGesture)
        }
    }

    @objc private func loadingViewTapped() {
        print("🔵 Loading view tapped, requesting expanded presentation")
        requestPresentationStyle(.expanded)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        print("🔵 MessagesViewController viewDidAppear - presentationStyle: \(presentationStyle.rawValue)")

        // Fallback: If we're expanded but gameplay isn't presented, try to present it
        // This handles edge cases where didTransition doesn't fire properly
        if presentationStyle == .expanded && !isGameplayPresented {
            if let provider = matchProvider {
                let hasPendingMatchResult = provider.hasPendingMatchResult()
                let hasPendingAttempt = provider.hasPendingAttempt()
                let waiting = isWaitingForOpponent(in: provider.match, localPlayerID: provider.localPlayerID)

                print("🔵 viewDidAppear fallback check - hasPendingMatch: \(hasPendingMatchResult), hasPendingAttempt: \(hasPendingAttempt), waiting: \(waiting)")

                if hasPendingMatchResult || hasPendingAttempt {
                    print("🔵 viewDidAppear: Fallback presenting gameplay for pending results")
                    presentGameplay()
                } else if !waiting {
                    print("🔵 viewDidAppear: Fallback presenting gameplay")
                    presentGameplay()
                }
            }
        }
    }

    // MARK: - Conversation Handling

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        print("🔵 willBecomeActive called - presentationStyle: \(presentationStyle.rawValue)")

        // Check for existing match
        if let message = conversation.selectedMessage,
           let url = message.url,
           let match = extractMatchFromURL(url) {
            print("🔵 Found existing match: \(match.matchID.prefix(8))...")
            // Show loading UI while setting up
            setupLoadingUI(waitingForOpponent: false)
            // Setup match - this may restore saved state or pending match result
            setupMatch(match, conversation: conversation)

            // Now check waiting status using the potentially restored match
            guard let provider = matchProvider else {
                print("🔴 willBecomeActive: matchProvider is nil after setup, falling back to simple UI")
                setupSimpleUI()
                return
            }
            let waiting = isWaitingForOpponent(in: provider.match, localPlayerID: provider.localPlayerID)

            // Check if match is complete with pending results (user needs to send the results)
            let hasPendingMatchResult = provider.hasPendingMatchResult()
            let hasPendingAttempt = provider.hasPendingAttempt()

            print("🔵 willBecomeActive state - waiting: \(waiting), pendingMatchResult: \(hasPendingMatchResult), pendingAttempt: \(hasPendingAttempt)")

            if presentationStyle == .expanded {
                // If there's a pending match result, present gameplay to show the result screen
                if hasPendingMatchResult {
                    print("🔵 Has pending match result, presenting gameplay to show result screen")
                    presentGameplay()
                } else if hasPendingAttempt {
                    // If there's a pending attempt (turn not sent), present gameplay to show result
                    print("🔵 Has pending attempt, presenting gameplay")
                    presentGameplay()
                } else if waiting {
                    print("🔵 Player already played, showing waiting UI")
                    setupLoadingUI(waitingForOpponent: true)
                } else {
                    presentGameplay()
                }
            } else {
                // Update loading UI with correct waiting status
                // For pending match results or pending attempts, show "TAP TO PLAY" to prompt user to expand and send
                if hasPendingMatchResult || hasPendingAttempt {
                    setupLoadingUI(waitingForOpponent: false)
                } else {
                    setupLoadingUI(waitingForOpponent: waiting)
                }
            }
        } else {
            // No existing match - show the challenge screen
            print("🔵 No existing match found, showing simple UI")
            setupSimpleUI()
        }
    }

    /// Stored reference to disabled sheet gestures
    private var disabledSheetGestures: [UIGestureRecognizer] = []

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.willTransition(to: presentationStyle)
        print("🔵 willTransition to: \(presentationStyle.rawValue), gameplayController: \(gameplayController != nil)")

        // Prevent collapsing anytime gameplay is visible (not just when bird is flying)
        // The SpriteKit view can crash from rapid layoutSubviews during sheet transitions
        if presentationStyle == .compact && gameplayController != nil && isGameplayPresented {
            print("🔵 Preventing collapse while gameplay is visible")
            // Request to stay expanded
            DispatchQueue.main.async {
                self.requestPresentationStyle(.expanded)
            }
            return
        }

        // Pause scene before transition to reduce GPU load during animation
        gameplayController?.pauseScene()
    }

    /// Disable sheet gestures to prevent collapse during gameplay
    func disableSheetGestures() {
        guard disabledSheetGestures.isEmpty else { return }

        // Walk up from our view to find and disable pan gestures
        var currentView: UIView? = view
        while let v = currentView {
            for gesture in v.gestureRecognizers ?? [] {
                if gesture is UIPanGestureRecognizer && gesture.isEnabled {
                    gesture.isEnabled = false
                    disabledSheetGestures.append(gesture)
                    print("🔵 Disabled gesture on: \(type(of: v))")
                }
            }
            currentView = v.superview
        }

        // Also check the window
        if let window = view.window {
            for gesture in window.gestureRecognizers ?? [] {
                if gesture is UIPanGestureRecognizer && gesture.isEnabled {
                    gesture.isEnabled = false
                    disabledSheetGestures.append(gesture)
                    print("🔵 Disabled gesture on window")
                }
            }
        }

        print("🔵 Total disabled gestures: \(disabledSheetGestures.count)")
    }

    /// Re-enable sheet gestures
    func enableSheetGestures() {
        for gesture in disabledSheetGestures {
            gesture.isEnabled = true
        }
        print("🔵 Re-enabled \(disabledSheetGestures.count) gestures")
        disabledSheetGestures.removeAll()
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        print("🔵 didTransition to: \(presentationStyle.rawValue)")

        // Debounce rapid transitions to prevent crash from rapid swipes
        let now = Date()
        let timeSinceLastTransition = now.timeIntervalSince(lastTransitionTime)
        guard timeSinceLastTransition >= transitionDebounceInterval else {
            print("🔵 Debouncing rapid transition (interval: \(timeSinceLastTransition)s)")
            return
        }
        lastTransitionTime = now

        // Prevent concurrent transition handling
        guard !isProcessingTransition else {
            print("🔵 Already processing a transition, skipping")
            return
        }
        isProcessingTransition = true
        defer { isProcessingTransition = false }

        guard activeConversation != nil else { return }

        if presentationStyle == .expanded, let provider = matchProvider {
            // Check if match is complete with pending results
            let hasPendingMatchResult = provider.hasPendingMatchResult()

            if hasPendingMatchResult {
                // Show the result screen so user can send the results
                print("🔵 Has pending match result, presenting gameplay to show result screen")
                presentGameplay()
            } else if provider.hasPendingAttempt() {
                // If there's a pending (unsent) attempt, present gameplay to show result with Send Turn
                print("🔵 Has pending unsent attempt, presenting gameplay for Send Turn")
                presentGameplay()
            } else {
                // Check if player has already played - if so, show waiting UI instead of game
                let waiting = isWaitingForOpponent(in: provider.match, localPlayerID: provider.localPlayerID)
                if waiting {
                    print("🔵 Player already played this round, showing waiting UI")
                    setupLoadingUI(waitingForOpponent: true)
                } else {
                    presentGameplay()
                }
            }
        } else if presentationStyle == .compact {
            // Extension collapsed - save any unsent attempt
            gameplayController?.saveStateOnDismiss()
        }

        // Resume scene after transition completes (if still expanded and game is active)
        if presentationStyle == .expanded {
            // Force restart the scene to recover from any broken state after collapse
            gameplayController?.restartSceneIfNeeded()
        }
    }

    override func willResignActive(with conversation: MSConversation) {
        super.willResignActive(with: conversation)
        print("🔵 willResignActive - saving state on dismiss")
        // Extension being dismissed - save any unsent attempt
        gameplayController?.saveStateOnDismiss()
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        print("🔵 didSelect message called")

        // User tapped a message - reload the match data
        guard let url = message.url,
              let match = extractMatchFromURL(url) else {
            print("🔴 didSelect: Failed to extract match from message")
            return
        }

        print("🔵 didSelect: Reloading match data")

        // Show loading UI while reloading
        setupLoadingUI(waitingForOpponent: false)

        // Reset gameplay state to force reload
        isGameplayPresented = false
        gameplayController?.willMove(toParent: nil)
        gameplayController?.view.removeFromSuperview()
        gameplayController?.removeFromParent()
        gameplayController = nil

        // Setup with new match data - this may restore saved state or pending match result
        setupMatch(match, conversation: conversation)

        // Now check waiting status using the potentially restored match
        guard let provider = matchProvider else { return }
        let waiting = isWaitingForOpponent(in: provider.match, localPlayerID: provider.localPlayerID)

        // Check if match is complete with pending results
        let hasPendingMatchResult = provider.hasPendingMatchResult()

        // Present if already expanded
        if presentationStyle == .expanded {
            // If there's a pending match result, present gameplay to show the result screen
            if hasPendingMatchResult {
                print("🔵 didSelect: Has pending match result, presenting gameplay to show result screen")
                presentGameplay()
            } else if provider.hasPendingAttempt() {
                // If there's a pending attempt, present gameplay to show result
                print("🔵 didSelect: Has pending attempt, presenting gameplay")
                presentGameplay()
            } else if waiting {
                print("🔵 didSelect: Player already played, showing waiting UI")
                setupLoadingUI(waitingForOpponent: true)
            } else {
                presentGameplay()
            }
        } else {
            // Update loading UI with correct waiting status
            if hasPendingMatchResult {
                setupLoadingUI(waitingForOpponent: false)
            } else {
                setupLoadingUI(waitingForOpponent: waiting)
            }
        }
    }

    // MARK: - Match Setup

    /// Check if the local player is waiting for opponent to play
    /// This now derives turn state from actual attempts rather than relying on currentTurnPlayerID
    private func isWaitingForOpponent(in match: PortableAttackMatch, localPlayerID: String) -> Bool {
        guard let currentRound = match.currentRound else {
            print("🔵 isWaitingForOpponent: No current round found")
            return false
        }

        let localAttempt = currentRound.attempts.first { $0.playerID == localPlayerID }
        let opponentAttempt = currentRound.attempts.first { $0.playerID != localPlayerID }
        let attemptCount = currentRound.attempts.count

        print("🔵 isWaitingForOpponent: Round \(currentRound.roundNumber), attempts: \(attemptCount)")
        print("🔵   localID: \(localPlayerID.prefix(8))..., player1ID: \(match.player1.playerID.prefix(8))..., player2: \(match.player2?.playerID.prefix(8) ?? "nil")")
        print("🔵   hasLocalAttempt: \(localAttempt != nil), hasOpponentAttempt: \(opponentAttempt != nil)")

        // Round complete (2 attempts) - not waiting, show result
        if attemptCount >= 2 { return false }

        // Local player already played this round - waiting for opponent
        if localAttempt != nil { return true }

        // Local player hasn't played yet
        // If opponent has played (1 attempt), it's definitely our turn to respond
        if opponentAttempt != nil {
            print("🔵 isWaitingForOpponent: Opponent already played, our turn to respond")
            return false
        }

        // No one has played yet (0 attempts)
        // Check if we're player 2 joining OR if we're supposed to go first

        // Player 2 joining - they can always play
        let isPlayer2Joining = match.player2 == nil && localPlayerID != match.player1.playerID
        if isPlayer2Joining {
            print("🔵 isWaitingForOpponent: Player 2 joining - their turn to play!")
            return false
        }

        // Round has 0 attempts - use currentTurnPlayerID to determine who goes first
        // But also check if local player is one of the match players
        let isLocalPlayerInMatch = localPlayerID == match.player1.playerID ||
                                   localPlayerID == match.player2?.playerID

        if !isLocalPlayerInMatch {
            print("🔵 isWaitingForOpponent: Local player not in match yet")
            return false // Allow them to join
        }

        let isMyTurn = match.currentTurnPlayerID == localPlayerID
        print("🔵   isMyTurn: \(isMyTurn), currentTurnID: \(match.currentTurnPlayerID.prefix(8))...")

        if !isMyTurn {
            // Not my turn - waiting for opponent to go first
            return true
        }

        // It's my turn to play
        return false
    }

    private func setupMatch(_ match: PortableAttackMatch, conversation: MSConversation) {
        let playerID = iMessageMatchProvider.generatePlayerID()
        let playerName = iMessageMatchProvider.getLocalPlayerName()

        // Check if there's a pending match result (match completed but not sent)
        // This takes priority over other saved states
        var matchToUse = match
        if let pendingResult = iMessageMatchProvider.restorePendingMatchResult(matchID: match.matchID) {
            // Check if the URL state indicates the message was delivered
            // If the URL match is different (e.g., opponent has responded in a new game),
            // or if this is a completely new conversation, clear the pending result
            let urlMatchID = match.matchID
            let pendingMatchID = pendingResult.matchID

            if urlMatchID != pendingMatchID {
                // Different match - the conversation has moved on, clear old pending result
                print("🔵 setupMatch: URL has different match, clearing old pending result")
                iMessageMatchProvider.clearPendingMatchResult(matchID: pendingMatchID)
                // Use URL state since it's a different match
            } else {
                // Same match - use the pending result so user can send it
                print("🔵 setupMatch: Found pending match result, using that state")
                matchToUse = pendingResult
            }
        } else {
            // Check if there's a saved match state that's more recent than the URL state
            // This handles the case where player took consecutive turns and dismissed mid-game
            let restoredFromSaved = iMessageMatchProvider.restoreSavedMatchStateIfNeeded(into: &matchToUse, localPlayerID: playerID)
            if restoredFromSaved {
                print("🔵 setupMatch: Using restored match state instead of URL state")
            }
        }

        let provider = iMessageMatchProvider(
            conversation: conversation,
            extensionContext: extensionContext,
            existingMatch: matchToUse,
            playerID: playerID,
            playerName: playerName
        )

        if matchToUse.player2 == nil && matchToUse.player1.playerID != playerID {
            provider.joinMatch(playerID: playerID, playerName: playerName)
        }

        // Restore any pending attempt from a previous dismissed session
        provider.restorePendingAttemptIfNeeded()

        self.matchProvider = provider
        self.currentMatch = provider.match
    }

    private func extractMatchFromURL(_ url: URL) -> PortableAttackMatch? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }

        // Support both new "d" parameter and legacy "match" parameter
        let matchData = components.queryItems?.first(where: { $0.name == "d" })?.value
            ?? components.queryItems?.first(where: { $0.name == "match" })?.value

        guard let data = matchData else { return nil }
        return PortableAttackMatch.decode(from: data)
    }

    // MARK: - Actions

    @objc private func sendChallengeTapped() {
        print("🔵 sendChallengeTapped")
        guard let conversation = activeConversation else {
            print("🔴 No active conversation")
            return
        }

        // Clear any pending match results from previous matches
        // User is starting a new challenge, so old pending results should be cleared
        if let oldMatchID = currentMatch?.matchID {
            print("🔵 sendChallengeTapped: Clearing pending data from old match \(oldMatchID.prefix(8))...")
            iMessageMatchProvider.clearPendingMatchResult(matchID: oldMatchID)
        }

        let playerID = iMessageMatchProvider.generatePlayerID()
        let playerName = iMessageMatchProvider.getLocalPlayerName()

        let provider = iMessageMatchProvider(
            conversation: conversation,
            extensionContext: extensionContext,
            existingMatch: nil,
            playerID: playerID,
            playerName: playerName
        )

        self.matchProvider = provider
        self.currentMatch = provider.match

        guard let urlString = provider.match.encodeToURLString() else {
            print("🔴 Failed to encode match")
            return
        }
        print("🔵 sendChallengeTapped: Encoded match, length: \(urlString.count)")

        var components = URLComponents()
        components.scheme = "https"
        components.host = "wiseflyer.app"
        components.path = "/match"
        components.queryItems = [URLQueryItem(name: "d", value: urlString)]
        guard let url = components.url else {
            print("🔴 Failed to create URL")
            return
        }

        let layout = MSMessageTemplateLayout()
        layout.caption = "Wise Flyer Attack!"
        layout.subcaption = "Tap to play"

        let message = MSMessage(session: MSSession())
        message.layout = layout
        message.url = url
        message.summaryText = "challenges you to Wise Flyer Attack!"

        conversation.insert(message) { [weak self] error in
            if let error = error {
                print("🔴 Error inserting challenge: \(error)")
            } else {
                print("🔵 Challenge message inserted successfully")
                // Collapse so user sees the message to send
                DispatchQueue.main.async {
                    self?.requestPresentationStyle(.compact)
                }
            }
        }
    }

    // MARK: - Gameplay (lazy-loaded)

    private func presentGameplay() {
        print("🔵 presentGameplay called, isGameplayPresented: \(isGameplayPresented)")

        // Prevent double presentation
        guard !isGameplayPresented else {
            print("🔵 Gameplay already presented, skipping")
            return
        }

        // Clear existing subviews
        for subview in view.subviews { subview.removeFromSuperview() }
        for child in children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }

        guard let provider = matchProvider else {
            print("🔴 No match provider")
            setupSimpleUI()
            return
        }

        isGameplayPresented = true

        let controller = iMessageGameplayController(
            provider: provider,
            onTurnComplete: { [weak self] match in
                self?.sendTurnMessage(match: match)
            },
            onClose: { [weak self] in
                guard let self = self else { return }
                // Mark as abandoning BEFORE any state saving happens
                // This prevents saving corrupted state when user presses X
                self.gameplayController?.abandonAttempt()
                // Re-enable sheet gestures when closing gameplay
                self.enableSheetGestures()
                // Mark gameplay as not presented BEFORE requesting compact
                // This allows willTransition to permit the collapse
                self.isGameplayPresented = false

                // Check if match is complete
                if self.matchProvider?.match.status == .completed {
                    // Check if there are pending match results (user hasn't sent them yet)
                    let hasPendingResults = self.matchProvider?.hasPendingMatchResult() ?? false
                    if hasPendingResults {
                        // Keep the match state - user needs to send the results
                        // Just collapse and clean up gameplay UI
                        print("🔵 Match completed with pending results, collapsing (not resetting)")
                        self.gameplayController?.willMove(toParent: nil)
                        self.gameplayController?.view.removeFromSuperview()
                        self.gameplayController?.removeFromParent()
                        self.gameplayController = nil
                        self.setupLoadingUI(waitingForOpponent: false)
                        self.requestPresentationStyle(.compact)
                    } else {
                        // No pending results (user was viewing received result) - reset to challenge screen
                        print("🔵 Match completed (viewing received result), resetting to challenge screen")
                        self.matchProvider = nil
                        self.currentMatch = nil
                        self.gameplayController?.willMove(toParent: nil)
                        self.gameplayController?.view.removeFromSuperview()
                        self.gameplayController?.removeFromParent()
                        self.gameplayController = nil
                        self.setupSimpleUI()
                    }
                } else {
                    self.requestPresentationStyle(.compact)
                }
            }
        )

        addChild(controller)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controller.view)

        NSLayoutConstraint.activate([
            controller.view.topAnchor.constraint(equalTo: view.topAnchor),
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        controller.didMove(toParent: self)
        self.gameplayController = controller
        print("🔵 Gameplay controller presented")

        // Disable sheet gestures immediately when gameplay is shown
        // This prevents collapsing before the bird even starts flying
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.disableSheetGestures()
        }
    }

    private func sendTurnMessage(match: PortableAttackMatch) {
        print("🔵 sendTurnMessage called - round: \(match.currentRoundNumber), status: \(match.status)")
        // Re-enable sheet gestures and mark gameplay as not presented before collapsing
        enableSheetGestures()
        isGameplayPresented = false

        let isMatchComplete = match.status == .completed

        guard let conversation = activeConversation else {
            print("🔴 sendTurnMessage: No active conversation")
            return
        }
        print("🔵 sendTurnMessage: Have active conversation")

        guard let urlString = match.encodeToURLString() else {
            print("🔴 sendTurnMessage: Failed to encode match")
            return
        }
        print("🔵 sendTurnMessage: Encoded match, length: \(urlString.count)")

        var components = URLComponents()
        components.scheme = "https"
        components.host = "wiseflyer.app"
        components.path = "/match"
        components.queryItems = [URLQueryItem(name: "d", value: urlString)]
        guard let url = components.url else {
            print("🔴 sendTurnMessage: Failed to create URL from components")
            return
        }

        print("🔵 sendTurnMessage: Created URL, inserting message...")

        let layout = MSMessageTemplateLayout()
        if isMatchComplete {
            layout.caption = "Wise Flyer Attack - Match Over!"
            layout.subcaption = "Tap to see results"
        } else {
            layout.caption = "Wise Flyer Attack"
            layout.subcaption = "Your turn!"
        }

        let message = MSMessage(session: conversation.selectedMessage?.session ?? MSSession())
        message.layout = layout
        message.url = url

        conversation.insert(message) { [weak self] error in
            if let error = error {
                print("🔴 Error inserting message: \(error)")
            } else {
                print("🔵 sendTurnMessage: Message inserted successfully!")
            }
            // UI modifications must be on main thread
            DispatchQueue.main.async {
                if isMatchComplete {
                    print("🔵 sendTurnMessage: Match complete - message queued, waiting for user to send")
                    // DON'T clear state yet - wait for didStartSending to confirm user actually sent
                    // Just clean up gameplay UI and show loading (tap to play will re-queue if needed)
                    self?.isGameplayPresented = false
                    self?.gameplayController?.willMove(toParent: nil)
                    self?.gameplayController?.view.removeFromSuperview()
                    self?.gameplayController?.removeFromParent()
                    self?.gameplayController = nil
                    self?.setupLoadingUI(waitingForOpponent: false)
                }
                self?.requestPresentationStyle(.compact)
            }
        }
    }

    // MARK: - Message Sending

    override func didStartSending(_ message: MSMessage, conversation: MSConversation) {
        super.didStartSending(message, conversation: conversation)
        print("🔵 didStartSending: User sent the message!")

        // Check if this was a completed match - if so, reset to challenge screen
        if matchProvider?.match.status == .completed {
            print("🔵 didStartSending: Match was complete, clearing state and resetting")
            // Clear all pending data since the message is actually sent
            matchProvider?.clearPendingMatchResult()
            matchProvider?.clearPendingAttempt()
            matchProvider?.clearSavedMatchState()
            // Reset to fresh state
            matchProvider = nil
            currentMatch = nil
            // Show the Send Challenge screen
            setupSimpleUI()
        } else {
            // Regular turn sent - clear pending attempt data
            matchProvider?.clearPendingAttempt()
        }
    }

    override func didCancelSending(_ message: MSMessage, conversation: MSConversation) {
        super.didCancelSending(message, conversation: conversation)
        print("🔵 didCancelSending: User cancelled/deleted the message")
        // Keep the pending state so user can re-queue the message
        // The result screen will show again when they tap to expand
    }
}
