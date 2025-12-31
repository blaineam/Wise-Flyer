//
//  MessagesViewController.swift
//  WiseFlyerMessages
//
//  Lightweight iMessage extension controller.
//  Heavy gameplay code is lazy-loaded from iMessageGameplayController.
//

import UIKit
import Messages

// MARK: - UIFont Extension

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
        let label = UILabel()
        label.text = "WISE FLYER ATTACK"
        label.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        label.textColor = .white
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)

        let button = UIButton(type: .system)
        button.setTitle("Send Challenge", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .systemOrange
        button.layer.cornerRadius = 12
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(sendChallengeTapped), for: .touchUpInside)
        view.addSubview(button)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -40),

            button.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            button.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 20),
            button.widthAnchor.constraint(equalToConstant: 180),
            button.heightAnchor.constraint(equalToConstant: 50)
        ])

        print("🔵 setupSimpleUI complete")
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
            setupMatch(match, conversation: conversation)
            if presentationStyle == .expanded {
                presentGameplay()
            }
        }
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)
        print("🔵 didTransition to: \(presentationStyle.rawValue)")

        guard activeConversation != nil else { return }

        if presentationStyle == .expanded, matchProvider != nil {
            presentGameplay()
        }
    }

    // MARK: - Match Setup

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
                self?.requestPresentationStyle(.compact)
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
        layout.caption = "Wise Flyer Attack"
        layout.subcaption = "Your turn!"

        let message = MSMessage(session: conversation.selectedMessage?.session ?? MSSession())
        message.layout = layout
        message.url = url

        conversation.insert(message) { [weak self] error in
            if let error = error {
                print("🔴 Error inserting message: \(error)")
            } else {
                print("🔵 sendTurnMessage: Message inserted successfully!")
            }
            self?.requestPresentationStyle(.compact)
        }
    }
}
