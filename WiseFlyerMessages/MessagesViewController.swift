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
        // Open main app to Attack menu - GameCenter handles matchmaking
        openMainApp()
    }

    private func openMainApp() {
        // Open main app to Attack menu - GameCenter handles the actual matchmaking
        guard let appURL = URL(string: "wiseflyer://attack") else {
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
        // Send an iMessage invite - actual match is created via GameCenter in the main app
        sendChallengeInvite()
    }

    private func sendChallengeInvite() {
        guard let conversation = activeConversation else { return }

        // Create message layout
        let layout = MSMessageTemplateLayout()
        layout.caption = "Wise Flyer Attack!"
        layout.subcaption = "Tap to play"
        layout.trailingCaption = "ATTACK"

        // Create preview image
        if let previewImage = createChallengePreviewImage() {
            layout.image = previewImage
        }

        // Create the message - URL opens Attack menu, GameCenter handles actual matchmaking
        let message = MSMessage(session: conversation.selectedMessage?.session ?? MSSession())
        message.layout = layout
        message.url = URL(string: "wiseflyer://attack")
        message.summaryText = "wants to play Wise Flyer Attack!"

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
            let bgRect = CGRect(origin: .zero, size: size)

            // Draw game background image - create a seamless wide background
            if let backgroundImage = UIImage(named: "back") {
                // Calculate aspect fill rect (cover entire area, crop if needed)
                let imageAspect = backgroundImage.size.width / backgroundImage.size.height
                let targetAspect = size.width / size.height

                var drawRect: CGRect
                if imageAspect > targetAspect {
                    // Image is wider - fit height, center horizontally
                    let drawHeight = size.height
                    let drawWidth = drawHeight * imageAspect
                    let xOffset = (size.width - drawWidth) / 2
                    drawRect = CGRect(x: xOffset, y: 0, width: drawWidth, height: drawHeight)
                } else {
                    // Image is taller - fit width, center vertically
                    let drawWidth = size.width
                    let drawHeight = drawWidth / imageAspect
                    let yOffset = (size.height - drawHeight) / 2
                    drawRect = CGRect(x: 0, y: yOffset, width: drawWidth, height: drawHeight)
                }

                backgroundImage.draw(in: drawRect)

                // Add dark overlay for text readability
                context.cgContext.setFillColor(UIColor.black.withAlphaComponent(0.4).cgColor)
                context.cgContext.fill(bgRect)
            } else {
                // Fallback gradient if no background image
                let colors = [
                    UIColor(red: 0.4, green: 0.6, blue: 0.9, alpha: 1.0).cgColor,
                    UIColor(red: 0.1, green: 0.2, blue: 0.4, alpha: 1.0).cgColor
                ]
                let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                          colors: colors as CFArray,
                                          locations: [0, 1])!

                context.cgContext.drawLinearGradient(gradient,
                                                      start: CGPoint(x: 0, y: 0),
                                                      end: CGPoint(x: 0, y: size.height),
                                                      options: [])
            }

            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = .center

            // Draw "WISE FLYER" subtitle above
            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 18, weight: .bold).rounded(),
                .foregroundColor: UIColor.white.withAlphaComponent(0.9),
                .paragraphStyle: paragraphStyle
            ]

            let titleText = "WISE FLYER"
            let titleRect = CGRect(x: 0, y: 45, width: size.width, height: 25)
            titleText.draw(in: titleRect, withAttributes: titleAttributes)

            // Draw "ATTACK" text with orange glow effect
            let attackFont = UIFont.systemFont(ofSize: 52, weight: .black).rounded()

            // Draw shadow/glow first
            let glowAttributes: [NSAttributedString.Key: Any] = [
                .font: attackFont,
                .foregroundColor: UIColor.orange.withAlphaComponent(0.5),
                .paragraphStyle: paragraphStyle
            ]
            let attackText = "ATTACK"
            let glowRect = CGRect(x: 2, y: 72, width: size.width, height: 60)
            attackText.draw(in: glowRect, withAttributes: glowAttributes)

            // Draw main text
            let attackAttributes: [NSAttributedString.Key: Any] = [
                .font: attackFont,
                .foregroundColor: UIColor.orange,
                .paragraphStyle: paragraphStyle
            ]
            let attackRect = CGRect(x: 0, y: 70, width: size.width, height: 60)
            attackText.draw(in: attackRect, withAttributes: attackAttributes)

            // Draw call to action
            let ctaAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 14, weight: .semibold).rounded(),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraphStyle
            ]

            let ctaText = "Tap to accept the challenge!"
            let ctaRect = CGRect(x: 0, y: 145, width: size.width, height: 25)
            ctaText.draw(in: ctaRect, withAttributes: ctaAttributes)
        }
    }
}

// MARK: - UIFont Extension for Rounded Design

extension UIFont {
    func rounded() -> UIFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else {
            return self
        }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}

// MARK: - AttackComposeView

class AttackComposeView: UIView {

    var onSendChallenge: (() -> Void)?
    var onExpand: (() -> Void)?

    private let backgroundImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.image = UIImage(named: "back")
        return imageView
    }()

    private let overlayView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        return view
    }()

    private let logoLabel: UILabel = {
        let label = UILabel()
        label.text = "ATTACK"
        label.font = UIFont.systemFont(ofSize: 42, weight: .black).rounded()
        label.textColor = .orange
        label.textAlignment = .center
        // Add shadow for glow effect
        label.layer.shadowColor = UIColor.orange.cgColor
        label.layer.shadowOffset = .zero
        label.layer.shadowRadius = 10
        label.layer.shadowOpacity = 0.5
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "WISE FLYER"
        label.font = UIFont.systemFont(ofSize: 16, weight: .bold).rounded()
        label.textColor = UIColor.white.withAlphaComponent(0.9)
        label.textAlignment = .center
        return label
    }()

    private let descriptionLabel: UILabel = {
        let label = UILabel()
        label.text = "Challenge a friend to a SKATE-style battle!"
        label.font = UIFont.systemFont(ofSize: 13, weight: .medium).rounded()
        label.textColor = UIColor.white.withAlphaComponent(0.7)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    private let sendButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Send Challenge", for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .bold).rounded()
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = UIColor.systemBlue
        button.layer.cornerRadius = 14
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
        backgroundColor = UIColor(red: 0.1, green: 0.15, blue: 0.25, alpha: 1.0)

        // Add subviews - background first
        addSubview(backgroundImageView)
        addSubview(overlayView)
        addSubview(subtitleLabel)
        addSubview(logoLabel)
        addSubview(descriptionLabel)
        addSubview(sendButton)

        // Setup constraints
        backgroundImageView.translatesAutoresizingMaskIntoConstraints = false
        overlayView.translatesAutoresizingMaskIntoConstraints = false
        logoLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        sendButton.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            // Background fills entire view
            backgroundImageView.topAnchor.constraint(equalTo: topAnchor),
            backgroundImageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            backgroundImageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            backgroundImageView.bottomAnchor.constraint(equalTo: bottomAnchor),

            // Overlay fills entire view
            overlayView.topAnchor.constraint(equalTo: topAnchor),
            overlayView.leadingAnchor.constraint(equalTo: leadingAnchor),
            overlayView.trailingAnchor.constraint(equalTo: trailingAnchor),
            overlayView.bottomAnchor.constraint(equalTo: bottomAnchor),

            // Subtitle (above logo)
            subtitleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 30),

            // Logo
            logoLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            logoLabel.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 2),

            // Description
            descriptionLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            descriptionLabel.topAnchor.constraint(equalTo: logoLabel.bottomAnchor, constant: 12),
            descriptionLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 40),
            descriptionLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -40),

            // Send button
            sendButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            sendButton.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 20),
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
