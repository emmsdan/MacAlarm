import AppKit
import SwiftUI

/// Slow pulse over the alarm background. A Core Animation layer, so the window server animates it
/// and the app itself does no work per frame.
struct PulsingGlow: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    func makeNSView(context: Context) -> GlowView { GlowView() }
    
    func updateNSView(_ view: GlowView, context: Context) {
        view.isPulsing = !reduceMotion
    }
    
    final class GlowView: NSView {
        private let glow = CAGradientLayer()
        
        var isPulsing = false {
            didSet { if isPulsing != oldValue { updateAnimation() } }
        }
        
        init() {
            super.init(frame: .zero)
            wantsLayer = true
            glow.type = .radial
            glow.colors = [
                NSColor(red: 1, green: 0.48, blue: 0.28, alpha: 0.75).cgColor,
                NSColor(red: 1, green: 0.48, blue: 0.28, alpha: 0).cgColor,
            ]
            glow.startPoint = CGPoint(x: 0.5, y: 0.5)
            glow.endPoint = CGPoint(x: 1, y: 1)
            glow.opacity = 0.45
            layer?.addSublayer(glow)
        }
        
        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }
        
        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            glow.frame = bounds
            CATransaction.commit()
        }
        
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateAnimation() // Layers drop their animations when leaving a window.
        }
        
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        
        private func updateAnimation() {
            glow.removeAllAnimations()
            guard isPulsing, window != nil else { return }
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.15
            pulse.toValue = 0.95
            pulse.duration = 1.2
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            glow.add(pulse, forKey: "pulse")
        }
    }
}
