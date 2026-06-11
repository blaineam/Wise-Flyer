//
//  AttackLettersView.swift
//  WiseFlyer
//
//  Displays the ATTACK letters progress for a player.
//

import SwiftUI

/// Displays the ATTACK letters with earned letters highlighted
struct AttackLettersView: View {
    /// Number of letters the player has earned (0-6)
    let letterCount: Int

    /// Optional label above the letters
    let label: String?

    /// Whether this represents the local player (affects styling)
    let isLocalPlayer: Bool

    private let attackLetters = ["A", "T", "T", "A", "C", "K"]
    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    init(letterCount: Int, label: String? = nil, isLocalPlayer: Bool = false) {
        self.letterCount = letterCount
        self.label = label
        self.isLocalPlayer = isLocalPlayer
    }

    var body: some View {
        VStack(spacing: 4 * scale) {
            if let label = label {
                Text(label)
                    .font(.system(size: 10 * scale, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
            }

            HStack(spacing: 3 * scale) {
                ForEach(0..<6, id: \.self) { index in
                    Text(attackLetters[index])
                        .font(.system(size: 16 * scale, weight: .black, design: .rounded))
                        .foregroundColor(letterColor(at: index))
                        .shadow(color: index < letterCount ? .red.opacity(0.5) : .clear, radius: 2 * scale)
                }
            }
        }
    }

    private func letterColor(at index: Int) -> Color {
        if index < letterCount {
            return .red  // Earned letter
        } else {
            return .gray.opacity(0.4)  // Not earned yet
        }
    }
}

/// Compact inline version for smaller spaces
struct AttackLettersInline: View {
    let letterCount: Int

    private let attackLetters = ["A", "T", "T", "A", "C", "K"]
    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    var body: some View {
        HStack(spacing: 1 * scale) {
            ForEach(0..<6, id: \.self) { index in
                Text(attackLetters[index])
                    .font(.system(size: 12 * scale, weight: .bold, design: .monospaced))
                    .foregroundColor(index < letterCount ? .red : .gray.opacity(0.3))
            }
        }
    }
}

#Preview {
    ZStack {
        Color.black
        VStack(spacing: 20) {
            AttackLettersView(letterCount: 0, label: "Player 1")
            AttackLettersView(letterCount: 2, label: "Player 2")
            AttackLettersView(letterCount: 5, label: "Almost Out!")
            AttackLettersView(letterCount: 6, label: "LOST")

            Divider()

            HStack(spacing: 20) {
                AttackLettersInline(letterCount: 1)
                AttackLettersInline(letterCount: 4)
            }
        }
        .padding()
    }
}
