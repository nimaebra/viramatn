import AppKit
import QuartzCore
import SwiftUI
import ViraMatnCore

/// A value that follows its target like a spring. Changing the target midway keeps the speed it
/// already has, so nothing stops or jumps.
struct SpringTrack {
    var value: Double
    var target: Double
    var velocity: Double = 0
    var spring: Spring

    init(_ value: Double, spring: Spring) {
        self.value = value
        self.target = value
        self.spring = spring
    }

    var isSettled: Bool {
        abs(value - target) < 0.002 && abs(velocity) < 0.02
    }

    mutating func step(_ seconds: Double) {
        spring.update(value: &value, velocity: &velocity, target: target, deltaTime: seconds)
        if isSettled { snap(to: target) }
    }

    mutating func snap(to newValue: Double) {
        value = newValue
        target = newValue
        velocity = 0
    }
}

/// Calls back once per screen refresh while something is moving.
@MainActor
final class FrameTicker: NSObject {
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval?
    private let onFrame: @MainActor (Double) -> Void

    init(onFrame: @escaping @MainActor (Double) -> Void) {
        self.onFrame = onFrame
    }

    func start(on screen: NSScreen?) {
        guard link == nil, let screen = screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        lastTime = nil
        let created = screen.displayLink(target: self, selector: #selector(tick(_:)))
        created.add(to: .main, forMode: .common)
        link = created
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let elapsed = lastTime.map { link.timestamp - $0 } ?? link.duration
        lastTime = link.timestamp
        // After a stall, continue from where the movement was instead of skipping ahead.
        onFrame(min(max(elapsed, 0), 1.0 / 30))
    }
}
