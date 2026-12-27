import SwiftUI

/// While the sidebar is hidden, resting the pointer at the window's left edge slides it in over the page.
/// It goes again when the pointer leaves. The page underneath stays as it is. (Same behavior as in Eddy.)
struct SidebarPeek: View {
    let titles: [Title]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var out = false
    static let width: CGFloat = 220, margin: CGFloat = 8

    var body: some View {
        ZStack(alignment: .leading) {
            if out {
                Sidebar(titles: titles, floating: true)
                    .scrollContentBackground(.hidden)
                    .frame(width: Self.width)
                    .clipShape(.rect(cornerRadius: 18, style: .continuous))
                    .modifier(PeekSurface())
                    .shadow(color: .black.opacity(0.18), radius: 24, x: 6)
                    .padding(Self.margin)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
            }
            Edge(out: $out).frame(width: 14).frame(maxHeight: .infinity)
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.28), value: out)
    }

    /// Feels for the pointer. Clicks go through it to the page.
    private struct Edge: NSViewRepresentable {
        @Binding var out: Bool
        func makeNSView(context: Context) -> Feeler { Feeler() }
        func updateNSView(_ view: Feeler, context: Context) {
            view.out = out
            view.change = { out = $0 }
        }
        static func dismantleNSView(_ view: Feeler, coordinator: ()) { view.stop() }
    }

    final class Feeler: NSView {
        var out = false
        var change: (Bool) -> Void = { _ in }
        private var watch: Task<Void, Never>?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        // SwiftUI doesn't reliably ask for these itself, so they follow the size.
        override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); updateTrackingAreas() }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp], owner: self))
        }
        override func mouseEntered(with event: NSEvent) {
            guard watch == nil else { return }
            holdBack(true)
            watch = Task { [weak self] in await self?.follow() }
        }
        func stop() { watch?.cancel(); watch = nil; holdBack(false) }

        /// Asks where the pointer is only from the moment it reaches the edge until the sidebar is gone again.
        private func follow() async {
            defer { watch = nil; holdBack(false) }
            // Just passing through isn't asking for it, nor is dragging something along the edge.
            try? await Task.sleep(for: .milliseconds(110))
            guard !Task.isCancelled, !out, near(14), !busy else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            change(true)
            var away = 0
            while !Task.isCancelled, away < 4 {
                try? await Task.sleep(for: .milliseconds(80))
                holdBack(near(14))
                away = near(SidebarPeek.width + SidebarPeek.margin * 2 + 12) || busy ? 0 : away + 1
            }
            if !Task.isCancelled { change(false) }
        }

        /// macOS 27 has an edge reveal of its own, half a second later, and SwiftUI takes it for opening the sidebar
        /// for good. A sidebar that can't collapse isn't revealed, so it's marked that way while the pointer is on
        /// the edge, and only then: its button needs it to be able to.
        private func holdBack(_ on: Bool) {
            guard let item = sidebarItem, item.canCollapse == on, !on || item.isCollapsed else { return }
            item.canCollapse = !on
            // Full screen has another one, with a switch that Apple doesn't document. Without it, nothing changes.
            let reveal = "revealsOnEdgeHoverInFullscreen"
            if on, item.responds(to: Selector((reveal))), item.responds(to: Selector(("setRevealsOnEdgeHoverInFullscreen:"))) { item.setValue(false, forKey: reveal) }
        }

        /// Looked up again until it's found: while the app is launching there may be no split view yet.
        private weak var foundItem: NSSplitViewItem?
        private var sidebarItem: NSSplitViewItem? {
            func split(in view: NSView?) -> NSSplitView? {
                guard let view else { return nil }
                if let found = view as? NSSplitView { return found }
                return view.subviews.lazy.compactMap { split(in: $0) }.first
            }
            if foundItem == nil {
                foundItem = (split(in: window?.contentView)?.delegate as? NSSplitViewController)?.splitViewItems.first { $0.behavior == .sidebar }
            }
            return foundItem
        }

        /// A held button, an open menu or a dialog (naming a list) keeps the sidebar out until it's done.
        private var busy: Bool {
            guard NSApp.isActive else { return false }
            return NSEvent.pressedMouseButtons != 0 || window?.attachedSheet != nil || RunLoop.main.currentMode == .eventTracking
        }

        /// Whether the pointer is within so many points of the edge. A little past the window's side still counts.
        private func near(_ width: CGFloat) -> Bool {
            guard let window, NSApp.isActive, window.isVisible else { return false }
            let p = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
            return p.x >= -6 && p.x <= width && p.y >= -6 && p.y <= bounds.height + 6
        }
    }
}

/// Glass where macOS has it, the usual frosted material before that.
private struct PeekSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            // Tinted, so the labels stay readable over bright posters.
            content.glassEffect(.regular.tint(Color(nsColor: .windowBackgroundColor).opacity(0.8)), in: .rect(cornerRadius: 18, style: .continuous))
        } else {
            content.background(.thickMaterial, in: .rect(cornerRadius: 18, style: .continuous))
        }
    }
}
