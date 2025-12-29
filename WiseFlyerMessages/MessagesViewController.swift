//
//  MessagesViewController.swift
//  WiseFlyerMessages
//
//  iMessage extension for sending Wise Flyer Attack challenges.
//

import UIKit
import Messages

class MessagesViewController: MSMessagesAppViewController {

    // MARK: - Properties

    private var composeView: AttackComposeView?

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.1, green: 0.1, blue: 0.15, alpha: 1.0)
    }

    // MARK: - Conversation Handling

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)

        // Check if opening from an existing message
        if let selectedMessage = conversation.selectedMessage,
           let url = selectedMessage.url {
            handleIncomingMessage(url: url)
        } else {
            presentComposeUI()
        }
    }

    override func didResignActive(with conversation: MSConversation) {
        super.didResignActive(with: conversation)
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        // Called when a message arrives from another device
    }

    override func didStartSending(_ message: MSMessage, conversation: MSConversation) {
        // Called when user taps send
    }

    override func didCancelSending(_ message: MSMessage, conversation: MSConversation) {
        // Called when user deletes without sending
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.willTransition(to: presentationStyle)
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.didTransition(to: presentationStyle)

        if presentationStyle == .expanded {
            presentComposeUI()
        }
    }

    // MARK: - UI Presentation

    private func presentComposeUI() {
        // Remove existing compose view
        composeView?.removeFromSuperview()

        // Create compose view
        let compose = AttackComposeView(frame: view.bounds)
        compose.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        compose.onSendChallenge = { [weak self] in
            self?.createAndSendChallenge()
        }
        compose.onExpand = { [weak self] in
            self?.requestPresentationStyle(.expanded)
        }

        view.addSubview(compose)
        self.composeView = compose
    }

    // MARK: - Message Handling

    private func handleIncomingMessage(url: URL) {
        // Parse match ID from URL
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let matchID = components.queryItems?.first(where: { $0.name == "matchID" })?.value else {
            presentComposeUI()
            return
        }

        // Open main app with deep link
        openMainApp(matchID: matchID)
    }

    private func openMainApp(matchID: String) {
        guard let appURL = URL(string: "wiseflyer://attack?matchID=\(matchID)") else {
            return
        }

        extensionContext?.open(appURL) { success in
            if !success {
                print("Failed to open main app")
            }
        }
    }

    // MARK: - Send Challenge

    private func createAndSendChallenge() {
        // Generate a unique match ID (will be replaced by GameCenter match ID in full flow)
        let matchID = UUID().uuidString

        sendChallenge(matchID: matchID)
    }

    private func sendChallenge(matchID: String) {
        guard let conversation = activeConversation else { return }

        // Create message layout
        let layout = MSMessageTemplateLayout()
        layout.caption = "Wise Flyer Attack!"
        layout.subcaption = "Tap to accept the challenge"
        layout.trailingCaption = "ATTACK"

        // Create preview image
        if let previewImage = createChallengePreviewImage() {
            layout.image = previewImage
        }

        // Create the message
        let message = MSMessage(session: conversation.selectedMessage?.session ?? MSSession())
        message.layout = layout
        message.url = URL(string: "wiseflyer-messages://attack?matchID=\(matchID)")
        message.summaryText = "sent you a Wise Flyer Attack challenge!"

        // Insert into conversation
        conversation.insert(message) { error in
            if let error = error {
                print("Error sending message: \(error.localizedDescription)")
            }
        }

        // Dismiss to compact mode
        requestPresentationStyle(.compact)
    }

    private func createChallengePreviewImage() -> UIImage? {
        let size = CGSize(width: 300, height: 200)
        let renderer = UIGraphicsImageRenderer(size: size)

        return renderer.image { context in
            // Background gradient
            let colors = [
                UIColor(red: 0.2, green: 0.2, blue: 0.3, alpha: 1.0).cgColor,
                UIColor(red: 0.1, green: 0.1, blue: 0.15, alpha: 1.0).cgColor
            ]
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: colors as CFArray,
                                      locations: [0, 1])!

            context.cgContext.drawLinearGradient(gradient,
                                                  start: CGPoint(x: 0, y: 0),
                                                  end: CGPoint(x: 0, y: size.height),
                                                  options: [])

            // Draw "ATTACK" text
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = .center

            let attackAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 48, weight: .black),
                .foregroundColor: UIColor.orange,
                .paragraphStyle: paragraphStyle
            ]

            let attackText = "ATTACK"
            let attackRect = CGRect(x: 0, y: 60, width: size.width, height: 60)
            attackText.draw(in: attackRect, withAttributes: attackAttributes)

            // Draw subtitle
            let subtitleAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.8),
                .paragraphStyle: paragraphStyle
            ]

            let subtitleText = "Wise Flyer Challenge"
            let subtitleRect = CGRect(x: 0, y: 130, width: size.width, height: 30)
            subtitleText.draw(in: subtitleRect, withAttributes: subtitleAttributes)
        }
    }
}

// MARK: - AttackComposeView

class AttackComposeView: UIView {

    var onSendChallenge: (() -> Void)?
    var onExpand: (() -> Void)?

    private let logoLabel: UILabel = {
        let label = UILabel()
        label.text = "ATTACK"
        label.font = UIFont.systemFont(ofSize: 36, weight: .black)
        label.textColor = .orange
        label.textAlignment = .center
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Wise Flyer"
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textColor = UIColor.white.withAlphaComponent(0.7)
        label.textAlignment = .center
        return label
    }()

    private let descriptionLabel: UILabel = {
        let label = UILabel()
        label.text = "Challenge a friend to beat your score!"
        label.font = UIFont.systemFont(ofSize: 12)
        label.textColor = UIColor.white.withAlphaComponent(0.5)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    private let sendButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Send Challenge", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = UIColor.systemBlue
        button.layer.cornerRadius = 12
        return button
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    private func setupUI() {
        backgroundColor = UIColor(red: 0.1, green: 0.1, blue: 0.15, alpha: 1.0)

        // Add subviews
        addSubview(logoLabel)
        addSubview(subtitleLabel)
        addSubview(descriptionLabel)
        addSubview(sendButton)

        // Setup constraints
        logoLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        sendButton.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            // Logo
            logoLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            logoLabel.topAnchor.constraint(equalTo: topAnchor, constant: 40),

            // Subtitle
            subtitleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: logoLabel.bottomAnchor, constant: 4),

            // Description
            descriptionLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            descriptionLabel.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 16),
            descriptionLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 40),
            descriptionLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -40),

            // Send button
            sendButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            sendButton.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 24),
            sendButton.widthAnchor.constraint(equalToConstant: 200),
            sendButton.heightAnchor.constraint(equalToConstant: 50)
        ])

        // Add tap gesture for expanding
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tapGesture)

        // Button action
        sendButton.addTarget(self, action: #selector(sendButtonTapped), for: .touchUpInside)
    }

    @objc private func handleTap() {
        onExpand?()
    }

    @objc private func sendButtonTapped() {
        onSendChallenge?()
    }
}
