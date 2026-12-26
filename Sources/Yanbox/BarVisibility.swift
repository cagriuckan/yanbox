import SwiftUI

/// Two zones let the pointer travel from the reveal edge to the controls without closing the bar.
struct BarVisibility: Equatable {
    var nearEdge = false
    var inBarArea = false
    var revealed = false

    var shouldOpen: Bool { nearEdge || (revealed && inBarArea) }

    mutating func update(edge: Bool, area: Bool) {
        nearEdge = edge
        inBarArea = area
        if edge { revealed = true }
    }
}

/// The dashboard is a nonactivating panel. Track local entry and exit even when another app is active.
struct BarTracking: NSViewRepresentable {
    var changed: (Bool, Bool) -> Void

    func makeNSView(context: Context) -> EdgeView {
        let view = EdgeView()
        view.changed = changed
        return view
    }

    func updateNSView(_ view: EdgeView, context: Context) { view.changed = changed }

    final class EdgeView: NSView {
        var changed: ((Bool, Bool) -> Void)?
        private var zones: [NSTrackingArea] = []
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            installZones()
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            installZones()
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            installZones()
        }

        private func installZones() {
            guard window != nil, !bounds.isEmpty else { return }
            if zones.first?.rect == bounds, trackingAreas.count >= 2 { return }
            zones.forEach(removeTrackingArea)
            zones = [bounds, NSRect(x: 0, y: 0, width: bounds.width, height: min(bounds.height, 18))].map {
                NSTrackingArea(rect: $0, options: [.activeAlways, .mouseEnteredAndExited], owner: self, userInfo: nil)
            }
            zones.forEach(addTrackingArea)
        }

        override func mouseEntered(with event: NSEvent) { report(event) }
        override func mouseExited(with event: NSEvent) { report(event) }

        private func report(_ event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            let inside = bounds.contains(point)
            changed?(inside && point.y < 18, inside)
        }
    }
}
