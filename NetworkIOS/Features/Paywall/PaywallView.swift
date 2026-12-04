import SwiftUI
import StoreKit
import TODDEntitlementKit

/// Shown after sign-in + biometric unlock when the signed-in tenant has no
/// active App Store entitlement for Network. Not reachable until Network's
/// billing toggle flips server-side - see the doc comment on
/// EntitlementService.
struct PaywallView: View {
    @ObservedObject var entitlementService: EntitlementService
    let onSignOut: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image("NetworkLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text("Subscribe to 16Ahead Network")
                .font(.title2.bold())
            Text("An active subscription is required to browse your contacts.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            if let preview = PaywallScreenshot.current {
                Button {} label: {
                    HStack {
                        Text(preview.name)
                        Spacer()
                        Text("\(preview.price) / month")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.top, 16)
                Text("Renews monthly until canceled.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if entitlementService.products.isEmpty {
                ProgressView()
                    .padding(.top, 24)
            } else {
                VStack(spacing: 12) {
                    ForEach(entitlementService.products) { product in
                        Button {
                            Task { await entitlementService.purchase(product) }
                        } label: {
                            HStack {
                                Text(product.displayName)
                                Spacer()
                                Text(product.displayPriceWithPeriod)
                                    .foregroundStyle(.secondary)
                                if let renewal = product.renewalText {
                                    Text("\(renewal) until canceled.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(entitlementService.isPurchasing)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 16)
            }

            Button("Restore Purchases") {
                Task { await entitlementService.restorePurchases() }
            }
            .font(.footnote)
            .disabled(entitlementService.isPurchasing)
            .padding(.top, 4)

            if let errorMessage = entitlementService.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            NetworkLegalFooter()
                .padding(.top, 8)

            Spacer()

            Button("Sign out", role: .destructive, action: onSignOut)
                .font(.footnote)
                .padding(.bottom, 8)
        }
        .padding()
        .task {
            await entitlementService.loadProducts()
        }
    }
}

/// Auto-renew terms plus 16Ahead's Terms of Use and Privacy Policy - the same
/// links the App Store listing carries (App Review 3.1.2). Network's own copy of
/// TODDEntitlementKit's SubscriptionLegalFooter, which links taliferro.com.
private struct NetworkLegalFooter: View {
    private let termsURL = URL(string: "https://16ahead.com/terms")!
    private let privacyURL = URL(string: "https://16ahead.com/privacy")!

    var body: some View {
        VStack(spacing: 6) {
            Text("Subscriptions auto-renew unless canceled at least 24 hours before the end of the current period. Manage or cancel anytime in your Apple ID account settings.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            HStack(spacing: 16) {
                Link("Terms of Use", destination: termsURL)
                Link("Privacy Policy", destination: privacyURL)
            }
            .font(.caption2)
        }
    }
}
