import SwiftUI
import AppKit
import TilebarCore

/// 3-step glass Onboarding sheet on first launch (§8):
/// (1) Position (Bottom/Top/Floating) with live dock preview,
/// (2) Starter profile (Daily / Developer / Founder),
/// (3) Optional wallpaper. Every step skippable.
public struct TilebarOnboardingView: View {
    @ObservedObject public var coordinator: TilebarCoordinator
    public let onFinish: () -> Void

    @State private var step = 0
    @State private var chosenStarter = "Daily"

    public var body: some View {
        let theme = coordinator.currentTheme()
        VStack(spacing: 20) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { idx in
                    Capsule()
                        .fill(idx == step ? Color.white : Color.white.opacity(0.22))
                        .frame(width: idx == step ? 28 : 10, height: 4)
                }
            }
            .padding(.top, 20)

            Spacer(minLength: 4)

            Group {
                switch step {
                case 0: stepPosition(theme: theme)
                case 1: stepStarterProfile(theme: theme)
                default: stepWallpaper(theme: theme)
                }
            }
            .padding(.horizontal, 28)

            Spacer(minLength: 4)

            HStack {
                Button(step == 0 ? "Skip setup" : "Back") {
                    if step == 0 { finish() } else { withAnimation { step -= 1 } }
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)

                Spacer()

                Button(action: {
                    if step < 2 { withAnimation { step += 1 } }
                    else { finish() }
                }) {
                    Text(step < 2 ? "Continue" : "Start using Tilebar")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .frame(height: 36)
                        .background(Capsule().fill(TilebarTheme.activeBlue))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 22)
        }
        .frame(width: 640, height: 440)
        .background(DockGlassBackdrop(theme: theme, cornerRadius: 24))
    }

    private func stepPosition(theme: TilebarTheme) -> some View {
        VStack(spacing: 16) {
            Text("Choose where Tilebar sits")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
            Text("Tilebar floats cleanly beside your macOS Dock without stealing app focus.")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: 12) {
                ForEach(DockPosition.allCases, id: \.self) { pos in
                    let selected = coordinator.preferences.position == pos
                    Button(action: {
                        coordinator.preferences.position = pos
                        coordinator.panelManager.rebuildPanels()
                    }) {
                        VStack(spacing: 8) {
                            Image(systemName: pos.symbolName)
                                .font(.system(size: 24))
                                .foregroundStyle(selected ? TilebarTheme.activeBlue : .white)
                            Text(pos.displayName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(pos.subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(theme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.white.opacity(selected ? 0.14 : 0.06))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(selected ? TilebarTheme.activeBlue : Color.clear, lineWidth: 2)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func stepStarterProfile(theme: TilebarTheme) -> some View {
        let starters: [(String, String, String)] = [
            ("Daily", "Time, weather, calendar, music, battery, quick toggles", "sun.max.fill"),
            ("Developer", "Flip clock, GitHub PRs, Jira sprint, CPU, RAM, network, Pomodoro", "chevron.left.forwardslash.chevron.right"),
            ("Founder", "Stripe revenue, Plausible analytics, X followers, stocks, meetings", "chart.line.uptrend.xyaxis")
        ]
        return VStack(spacing: 16) {
            Text("Pick a starter profile")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
            Text("Switch between profiles anytime from the capsule above your dock.")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)

            VStack(spacing: 10) {
                ForEach(starters, id: \.0) { name, desc, sym in
                    let selected = chosenStarter == name
                    Button(action: {
                        chosenStarter = name
                        if let found = coordinator.workspace.profiles.first(where: { $0.name == name }) {
                            coordinator.switchProfile(to: found.id)
                        }
                    }) {
                        HStack(spacing: 12) {
                            Image(systemName: sym)
                                .font(.system(size: 18))
                                .foregroundStyle(selected ? TilebarTheme.activeBlue : .white)
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                                Text(desc).font(.system(size: 11.5)).foregroundStyle(theme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected ? TilebarTheme.activeBlue : theme.textSecondary)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(selected ? 0.14 : 0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func stepWallpaper(theme: TilebarTheme) -> some View {
        VStack(spacing: 14) {
            Text("Pair with a wallpaper (optional)")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white)
            Text("Each profile can remember its own desktop wallpaper.")
                .font(.system(size: 13))
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: 10) {
                ForEach(coordinator.wallpapers.wallpapers.prefix(4)) { item in
                    let isSel = coordinator.activeProfile.wallpaperID == item.id
                    Button(action: { coordinator.applyWallpaper(item) }) {
                        VStack(spacing: 4) {
                            if let img = NSImage(contentsOf: item.fileURL) {
                                Image(nsImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 128, height: 80)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .strokeBorder(isSel ? TilebarTheme.activeBlue : Color.white.opacity(0.15), lineWidth: isSel ? 2 : 1)
                                    )
                            }
                            Text(item.name)
                                .font(.system(size: 10.5))
                                .foregroundStyle(theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func finish() {
        coordinator.preferences.hasCompletedOnboarding = true
        onFinish()
    }
}
