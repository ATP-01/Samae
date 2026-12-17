// SPDX-License-Identifier: GPL-3.0-only
//
//  RootView.swift
//  Samae root: Tools / Backups / Settings tabs, first-run welcome.
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var updates: UpdateModel
    @AppStorage("Samae.acceptedWelcome.v2") private var acceptedWelcome = false
    @AppStorage("Samae.lastSeenVersion") private var lastSeenVersion = ""
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system.rawValue
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { ToolsView() }
                .tabItem { Label(L("Tools"), systemImage: "square.grid.2x2") }
                .tag(0)
            NavigationStack { BackupsView() }
                .tabItem { Label(L("Backups"), systemImage: "clock.arrow.circlepath") }
                .tag(1)
            NavigationStack { SettingsView() }
                .tabItem { Label(L("Settings"), systemImage: "gearshape") }
                .tag(2)
        }
        .tint(AppThemeStore.theme(for: themeID).accent)
        .preferredColorScheme((AppAppearance(rawValue: appearance) ?? .system).colorScheme)
        .task { await model.bootstrap() }
        .task { await updates.checkIfDue() }
        .sheet(isPresented: Binding(get: { !acceptedWelcome }, set: { _ in })) {
            WelcomeView { acceptedWelcome = true; lastSeenVersion = WhatsNew.currentVersion }
        }
        .sheet(isPresented: Binding(get: { acceptedWelcome && lastSeenVersion != WhatsNew.currentVersion }, set: { _ in })) {
            WhatsNewView(version: WhatsNew.currentVersion) { lastSeenVersion = WhatsNew.currentVersion }
        }
        .fullScreenCover(isPresented: $model.isRespringing) {
            NeoSpringView()
        }
        .onAppear {
            if RespringBridge.consumePending() {
                model.respring()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .samaeTriggerRespring)) { _ in
            _ = RespringBridge.consumePending()
            model.respring()
        }
    }
}

/// App icon rendered as a small rounded logo for headers.
struct BrandMark: View {
    var size: CGFloat = 44
    var body: some View {
        Image("AppMark")
            .resizable()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}
