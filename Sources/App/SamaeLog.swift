// SPDX-License-Identifier: GPL-3.0-only
//
//  SamaeLog.swift
//  App-wide, timestamped session log — same shape as GestaltX's:
//  "[HH:mm:ss] [tag] message" plain lines, monospaced text, share + clear.
//

import SwiftUI
import UIKit

@MainActor
final class SamaeLog: ObservableObject {
    nonisolated static let shared = SamaeLog()

    @Published private(set) var lines: [String] = []
    private let capacity = 6000
    nonisolated(unsafe) private var observer: NSObjectProtocol?

    nonisolated private init() {
        // The hotd0g access layer forwards every step over this notification
        // (connected / bootstrap / carrier / grant / lease …), so the session
        // log captures the full access sequence.
        observer = NotificationCenter.default.addObserver(
            forName: Notification.Name("CardFace.access.log"),
            object: nil,
            queue: nil
        ) { note in
            guard let message = note.userInfo?["message"] as? String else { return }
            SamaeLog.shared.append("[hotd0g] \(message)")
        }
    }

    nonisolated private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    /// Append one line from any thread.
    @MainActor private var lastBody: String = ""
    @MainActor private var repeatCount: Int = 0

    nonisolated func append(_ text: String) {
        let stamp = Self.formatter.string(from: .now)
        Task { @MainActor in
            // Collapse endless repetition (common for MCM retry spam) into a
            // single line with a running count. This keeps the startup info
            // visible in the exported log instead of being pushed out.
            if !self.lines.isEmpty, self.lastBody == text {
                self.repeatCount += 1
                self.lines[self.lines.count - 1] =
                    "[\(stamp)] \(text)   (\u{00D7}\(self.repeatCount + 1))"
                return
            }
            self.repeatCount = 0
            self.lastBody = text
            self.lines.append("[\(stamp)] \(text)")
            if self.lines.count > self.capacity {
                self.lines.removeFirst(self.lines.count - self.capacity)
            }
        }
    }

    func clear() { lines.removeAll() }

    var text: String { lines.joined(separator: "\n") + (lines.isEmpty ? "" : "\n") }
}

struct ShareSheet: UIViewControllerRepresentable {
    let export: TemporaryExport
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [export.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in export.cleanUp() }
        return controller
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct LogView: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @ObservedObject private var log = SamaeLog.shared
    @State private var export: TemporaryExport?

    private func shareLog() {
        guard !log.lines.isEmpty else { return }
        let name = "Samae-session-\(Int(Date.now.timeIntervalSince1970)).log"
        export = try? TemporaryExport(data: Data(log.text.utf8), name: name)
    }

    var body: some View {
        Group {
            if log.lines.isEmpty {
                ContentUnavailableView(L("No activity yet."), systemImage: "text.alignleft")
            } else {
                // Lazy rows: a single Text with the whole log exceeds the max
                // renderable layer size once there are many lines and SwiftUI
                // blanks it to black. A List draws only the visible lines.
                List {
                    ForEach(Array(log.lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 1, leading: 12, bottom: 1, trailing: 12))
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(L("Session Log"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { shareLog() } label: { Image(systemName: "square.and.arrow.up") }
                    .disabled(log.lines.isEmpty)
                    .accessibilityLabel(L("Share Log"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Clear")) { log.clear() }
                    .disabled(log.lines.isEmpty)
            }
        }
        .sheet(item: $export) { ShareSheet(export: $0) }
    }
}
