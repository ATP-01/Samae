// SPDX-License-Identifier: GPL-3.0-only
//
//  LiquidGlass.swift
//  Native iOS 26 Liquid Glass helpers (interactive deformation, metaball
//  container fusion, matched-geometry morphing). iOS 26+ only.
//

import SwiftUI

struct SamaeGlassContainer<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        GlassEffectContainer(spacing: spacing) { content() }
    }
}

extension View {
    func samaeGlassMorphID<ID: Hashable & Sendable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        self.glassEffectID(id, in: namespace).glassEffectTransition(.matchedGeometry)
    }

    func samaeGlassUnionID<ID: Hashable & Sendable>(_ id: ID?, in namespace: Namespace.ID) -> some View {
        self.glassEffectUnion(id: id, namespace: namespace)
    }

    func samaeGlassSurface(cornerRadius: CGFloat = 18, interactive: Bool = false,
                           clear: Bool = false, tint: Color? = nil) -> some View {
        let base: Glass = clear ? .clear : .regular
        let tinted = tint.map { base.tint($0) } ?? base
        return self.glassEffect(interactive ? tinted.interactive() : tinted,
                                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    func samaeGlassCapsule(interactive: Bool = true, clear: Bool = false, tint: Color? = nil) -> some View {
        let base: Glass = clear ? .clear : .regular
        let tinted = tint.map { base.tint($0) } ?? base
        return self.glassEffect(interactive ? tinted.interactive() : tinted, in: Capsule())
    }

    func samaeGlassCircle(interactive: Bool = true, clear: Bool = false, tint: Color? = nil) -> some View {
        let base: Glass = clear ? .clear : .regular
        let tinted = tint.map { base.tint($0) } ?? base
        return self.glassEffect(interactive ? tinted.interactive() : tinted, in: Circle())
    }

    @ViewBuilder
    func samaeGlassButton(prominent: Bool = false) -> some View {
        if prominent { self.buttonStyle(.glassProminent) }
        else { self.buttonStyle(.glass) }
    }
}

/// Shared appearance preference: glass vs. colored tool icons.
enum IconStyleSetting {
    static let key = "Samae.useGlassIcons"
}
