//
//  AttackScoreboardView.swift
//  Shared
//
//  Shared scoreboard view for Attack mode.
//  Displays both players' ATTACK letters.
//

import SwiftUI

/// Scoreboard showing both players' ATTACK letter progress
struct AttackScoreboardView: View {
    let player1Letters: [String]
    let player2Letters: [String]
    let player1Name: String
    let player2Name: String
    let isPlayer1: Bool
    var scaleOverride: CGFloat? = nil

    private let attackLetters = ["A", "T", "T", "A", "C", "K"]
    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { scaleOverride ?? (hSizeClass == .regular ? DeviceScale.factor : 1.0) }

    // Always show YOU on left, THEM on right
    private var myLetters: [String] { isPlayer1 ? player1Letters : player2Letters }
    private var theirLetters: [String] { isPlayer1 ? player2Letters : player1Letters }

    var body: some View {
        VStack(spacing: 4 * scale) {
            HStack {
                Text("YOU")
                    .font(.system(size: 10 * scale, weight: .bold, design: .rounded))
                    .foregroundColor(.green)
                Spacer()
                Text("THEM")
                    .font(.system(size: 10 * scale, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
            }
            .padding(.horizontal, 16 * scale)

            HStack(spacing: 0) {
                // Your letters (left side)
                HStack(spacing: 2 * scale) {
                    ForEach(0..<6, id: \.self) { index in
                        LetterBox(
                            letter: attackLetters[index],
                            isEarned: index < myLetters.count,
                            isYou: true,
                            scale: scale
                        )
                    }
                }

                Spacer()

                // Opponent's letters (right side)
                HStack(spacing: 2 * scale) {
                    ForEach(0..<6, id: \.self) { index in
                        LetterBox(
                            letter: attackLetters[index],
                            isEarned: index < theirLetters.count,
                            isYou: false,
                            scale: scale
                        )
                    }
                }
            }
            .padding(.horizontal, 12 * scale)
        }
        .padding(.vertical, 6 * scale)
        .background(Color.black.opacity(0.4))
        .cornerRadius(8 * scale)
        .padding(.horizontal, 8 * scale)
    }
}

/// Individual letter box for scoreboard
struct LetterBox: View {
    let letter: String
    let isEarned: Bool
    let isYou: Bool
    let scale: CGFloat

    var body: some View {
        Text(letter)
            .font(.system(size: 14 * scale, weight: .black, design: .rounded))
            .foregroundColor(isEarned ? (isYou ? .red : .orange) : .white.opacity(0.25))
            .frame(width: 18 * scale, height: 20 * scale)
            .background(
                RoundedRectangle(cornerRadius: 3 * scale)
                    .fill(isEarned ? Color.white.opacity(0.15) : Color.clear)
            )
    }
}

/// Bottom HUD for Attack mode with scores and letters
struct AttackHUDView: View {
    let myLetters: Int
    let opponentLetters: Int
    let opponentName: String
    let scoreToBeat: Int?

    // Compact-width windows (small iPadOS windows, iPhone) use 1x.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var scale: CGFloat { hSizeClass == .regular ? DeviceScale.factor : 1.0 }

    var body: some View {
        HStack {
            // My letters
            AttackLettersView(letterCount: myLetters, label: "YOU", isLocalPlayer: true)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("attackHUD.myLetters")
                .accessibilityValue(String(myLetters))

            Spacer()

            // Score to beat (if applicable)
            if let score = scoreToBeat {
                VStack(spacing: 2 * scale) {
                    Text("BEAT")
                        .font(.system(size: 10 * scale, weight: .bold))
                        .foregroundColor(.yellow.opacity(0.8))
                    Text("\(score)")
                        .font(.system(size: 28 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.yellow)
                        .accessibilityIdentifier("attackHUD.scoreToBeat")
                }
            } else {
                VStack(spacing: 2 * scale) {
                    Text("SET THE")
                        .font(.system(size: 10 * scale, weight: .bold))
                        .foregroundColor(.green.opacity(0.8))
                    Text("SCORE")
                        .font(.system(size: 20 * scale, weight: .black, design: .rounded))
                        .foregroundColor(.green)
                        .accessibilityIdentifier("attackHUD.setScore")
                }
            }

            Spacer()

            // Opponent letters
            AttackLettersView(letterCount: opponentLetters, label: opponentName.prefix(8).uppercased().description)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("attackHUD.opponentLetters")
                .accessibilityValue(String(opponentLetters))
        }
        .padding(.horizontal, 16 * scale)
        .padding(.vertical, 12 * scale)
        .background(Color.black.opacity(0.6))
    }
}

#Preview {
    ZStack {
        Color.gray
        VStack(spacing: 20) {
            AttackScoreboardView(
                player1Letters: ["A", "T"],
                player2Letters: ["A"],
                player1Name: "Player1",
                player2Name: "Player2",
                isPlayer1: true
            )

            AttackHUDView(
                myLetters: 2,
                opponentLetters: 1,
                opponentName: "Opponent",
                scoreToBeat: 15
            )
        }
    }
}
