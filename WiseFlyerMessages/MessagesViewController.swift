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

        view.backgroundColor = UIColor(red: 0.02, green: 0.04, blue: 0.12, alpha: 1.0)

        let spinner = UIActivityIndicatorView(style: .large)
        spinner.color = .white
        spinner.startAnimating()
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        let label = UILabel()
        label.text = waitingForOpponent ? "Waiting for opponent" : "Tap to play"
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium).rounded()
        label.textColor = .white.withAlphaComponent(0.7)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)

        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -20),
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 16)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        print("🔵 MessagesViewController viewDidAppear")
    }

    // MARK: - Conversation Handling

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        print("🔵 willBecomeActive called")

        // Check for existing match
        if let message = conversation.selectedMessage,
           let url = message.url,
           let match = extractMatchFromURL(url) {
            print("🔵 Found existing match")
            // Check if player has already played (waiting for opponent)
            let localID = iMessageMatchProvider.generatePlayerID()
            let waiting = isWaitingForOpponent(in: match, localPlayerID: localID)
            // Show loading UI while setting up (not "Send Challenge")
            setupLoadingUI(waitingForOpponent: waiting)
            setupMatch(match, conversation: conversation)
            if presentationStyle == .expanded {
                // If player has already played, don't present game - show waiting
                if waiting {
                    print("🔵 Player already played, showing waiting UI")
                } else {
                    presentGameplay()
                }
            }
        } else {
            // No existing match - show the challenge screen
            setupSimpleUI()
        }
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        print("🔵 didTransition to: \(presentationStyle.rawValue)")

        guard activeConversation != nil else { return }

        if presentationStyle == .expanded, let provider = matchProvider {
            // Check if player has already played - if so, show waiting UI instead of game
            let waiting = isWaitingForOpponent(in: provider.match, localPlayerID: provider.localPlayerID)
            if waiting {
                print("🔵 Player already played this round, showing waiting UI")
                setupLoadingUI(waitingForOpponent: true)
            } else {
                presentGameplay()
            }
        }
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

        // Check if player has already played (waiting for opponent)
        let localID = iMessageMatchProvider.generatePlayerID()
        let waiting = isWaitingForOpponent(in: match, localPlayerID: localID)
        // Show loading UI while reloading
        setupLoadingUI(waitingForOpponent: waiting)

        // Reset gameplay state to force reload
        isGameplayPresented = false
        gameplayController?.willMove(toParent: nil)
        gameplayController?.view.removeFromSuperview()
        gameplayController?.removeFromParent()
        gameplayController = nil

        // Setup with new match data
        setupMatch(match, conversation: conversation)

        // Present if already expanded
        if presentationStyle == .expanded {
            // If player has already played, don't present game - show waiting
            if waiting {
                print("🔵 didSelect: Player already played, showing waiting UI")
            } else {
                presentGameplay()
            }
        }
    }

    // MARK: - Match Setup

    /// Check if the local player is waiting for opponent to play
    private func isWaitingForOpponent(in match: PortableAttackMatch, localPlayerID: String) -> Bool {
        guard let currentRound = match.currentRound else {
            print("🔵 isWaitingForOpponent: No current round found")
            return false
        }

        let localAttempt = currentRound.attempts.first { $0.playerID == localPlayerID }
        let attemptCount = currentRound.attempts.count
        let isMyTurn = match.currentTurnPlayerID == localPlayerID

        print("🔵 isWaitingForOpponent: Round \(currentRound.roundNumber), attempts: \(attemptCount), localID: \(localPlayerID.prefix(8))..., hasLocalAttempt: \(localAttempt != nil), isMyTurn: \(isMyTurn)")

        // Round complete - not waiting
        if attemptCount >= 2 { return false }

        // Local player already played this round - waiting for opponent
        if localAttempt != nil { return true }

        // Round has 0 or 1 attempts, local player hasn't played yet
        // Check if it's actually their turn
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

        let provider = iMessageMatchProvider(
            conversation: conversation,
            extensionContext: extensionContext,
            existingMatch: match,
            playerID: playerID,
            playerName: playerName
        )

        if match.player2 == nil && match.player1.playerID != playerID {
            provider.joinMatch(playerID: playerID, playerName: playerName)
        }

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

        conversation.insert(message) { error in
            if let error = error {
                print("🔴 Error inserting challenge: \(error)")
            } else {
                print("🔵 Challenge message inserted successfully")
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
                // Check if match is complete - if so, reset to challenge screen
                if self.matchProvider?.match.status == .completed {
                    print("🔵 Match completed, resetting to challenge screen")
                    self.matchProvider = nil
                    self.currentMatch = nil
                    self.isGameplayPresented = false
                    self.gameplayController?.willMove(toParent: nil)
                    self.gameplayController?.view.removeFromSuperview()
                    self.gameplayController?.removeFromParent()
                    self.gameplayController = nil
                    self.setupSimpleUI()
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
    }

    private func sendTurnMessage(match: PortableAttackMatch) {
        print("🔵 sendTurnMessage called - round: \(match.currentRoundNumber), status: \(match.status)")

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
            // If match is complete, reset to challenge screen after sending
            if isMatchComplete {
                self?.matchProvider = nil
                self?.currentMatch = nil
                self?.isGameplayPresented = false
                self?.gameplayController?.willMove(toParent: nil)
                self?.gameplayController?.view.removeFromSuperview()
                self?.gameplayController?.removeFromParent()
                self?.gameplayController = nil
                self?.setupSimpleUI()
            } else {
                self?.requestPresentationStyle(.compact)
            }
        }
    }
}
