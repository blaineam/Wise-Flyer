//
//  SuiteView.swift
//  WiseFlyer
//
//  The Miller Suite screen, reached from the About sheet. It never appears by
//  itself and cannot be reached during a round.
//

import SwiftUI
import MillerSuite

/// The row in the About sheet.
struct SuiteEntrySection: View {
    private let shop = SuiteShop.shared

    var body: some View {
        if shop.showsEntry {
            Section {
                NavigationLink {
                    SuiteView()
                } label: {
                    Label("Miller Suite", systemImage: "square.grid.2x2")
                }
                .accessibilityIdentifier("about.suiteRow")
            }
        }
    }
}

struct SuiteView: View {
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://wemiller.com/privacy/")!
    private static let tint = Color(red: 0.42, green: 0.36, blue: 0.90)

    private let shop = SuiteShop.shared
    private var paywall: SuitePaywallModel { shop.paywall }
    private var offersPlans: Bool { SuiteGate.offersPlans(to: shop.owned) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Wise Flyer has no paid features. Everything in the game is already included, and these plans change nothing in it.")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("suite.noPaidFeatures")
                    Text("Miller Suite: paid features in the maker's other utility apps.")
                    Text("Ultimate: paid features in every app and game in Miller Suite and Player Won.")
                }
                .font(.footnote)

                ownedStatus

                if offersPlans {
                    ForEach(paywall.plans) { row($0) }
                }
                if let message = paywall.message {
                    // The package reports in English; the catalog carries each sentence.
                    Text(LocalizedStringKey(message))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("suite.message")
                }

                notes
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("suite.screen")
        .navigationTitle(Text("Miller Suite"))
        .navigationBarTitleDisplayMode(.inline)
        .tint(Self.tint)
        .safeAreaInset(edge: .bottom) { purchaseBar }
    }

    @ViewBuilder private var ownedStatus: some View {
        if let tier = shop.owned.tier {
            Label {
                if shop.owned.lifetime {
                    Text("Ultimate Lifetime is yours. Thank you.")
                } else if tier == "ultimate" {
                    Text("You have Ultimate.")
                } else if tier == "playerwon" {
                    Text("You have Player Won.")
                } else {
                    Text("You have Miller Suite.")
                }
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
            .font(.headline)
            .accessibilityIdentifier("suite.owned")
        }
    }

    private func row(_ plan: SuitePaywallModel.Plan) -> some View {
        let selected = paywall.selected == plan.id
        return Button {
            paywall.selected = plan.id
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title(plan)).font(.headline)
                        if let saving = paywall.savings(for: plan) {
                            Text("Save \(saving)%").font(.caption2.weight(.bold)).foregroundStyle(Self.tint)
                        }
                    }
                    subtitle(plan).font(.caption).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(plan.displayPrice).font(.headline)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Self.tint : Color.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Self.tint : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("suite.plan.\(plan.id)")
    }

    private func title(_ plan: SuitePaywallModel.Plan) -> LocalizedStringKey {
        switch (plan.tier == .ultimate, plan.kind) {
        case (false, .monthly): "Suite Monthly"
        case (false, _): "Suite Yearly"
        case (true, .monthly): "Ultimate Monthly"
        case (true, .yearly): "Ultimate Yearly"
        case (true, .lifetime): "Ultimate Lifetime"
        }
    }

    private func subtitle(_ plan: SuitePaywallModel.Plan) -> Text {
        switch plan.kind {
        case .lifetime: Text("One payment. No subscription.")
        case .yearly:
            if let days = plan.trialDays { Text("\(days)-day free trial, then yearly") } else { Text("Billed yearly") }
        case .monthly:
            if let days = plan.trialDays { Text("\(days)-day free trial, then monthly") } else { Text("Billed monthly") }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your membership carries over to the other apps through this device's keychain and your iCloud account.")
            Button("Restore purchases") { Task { await paywall.restore() } }
                .disabled(paywall.busy)
                .accessibilityIdentifier("suite.restore")
            // Apple's own sheet: how a gifted code is used.
            Button { Task { await SuiteOfferCode.present() } } label: { Label("Redeem offer code", systemImage: "gift") }
                .accessibilityIdentifier("suite.redeem")
            Text("Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the free app stays free either way.")
                .accessibilityIdentifier("suite.note")
            HStack(spacing: 18) {
                Link("Terms of Use", destination: Self.termsURL).accessibilityIdentifier("suite.terms")
                Link("Privacy Policy", destination: Self.privacyURL).accessibilityIdentifier("suite.privacy")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder private var purchaseBar: some View {
        if offersPlans, let plan = paywall.selectedPlan {
            VStack(spacing: 6) {
                Button { Task { await paywall.buySelected() } } label: {
                    Group {
                        if paywall.busy {
                            ProgressView()
                        } else if plan.kind == .lifetime {
                            Text("Buy once")
                        } else if let days = plan.trialDays {
                            Text("Try \(days) days free")
                        } else {
                            Text("Subscribe")
                        }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(paywall.busy)
                .accessibilityIdentifier("suite.buy")

                Group {
                    if plan.kind == .lifetime {
                        Text("One payment, no subscription and nothing to cancel. It includes apps and games added later.")
                    } else {
                        // Trial, price and renewal terms, already localized by the package.
                        Text(SuiteCopy.renewalLine(period: plan.kind == .yearly ? .year : .month,
                                                   trialDays: plan.trialDays, price: plan.displayPrice))
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("suite.terms.line")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .background(.bar)
        }
    }
}
