import DeskLiltCore
import Foundation

public struct SmoothScrollFrame: Equatable, Sendable {
    public let dx: Int64
    public let dy: Int64

    public init(dx: Int64, dy: Int64) {
        self.dx = dx
        self.dy = dy
    }

    public var isZero: Bool {
        dx == 0 && dy == 0
    }
}

/// Pure, deterministic smoothing engine using frame-rate-independent exponential decay
/// with sub-pixel remainder accumulation so no fractional scroll travel is lost.
public struct SmoothScrollEngine: Sendable {
    private(set) public var remainingX: Double = 0
    private(set) public var remainingY: Double = 0
    private var carryX: Double = 0
    private var carryY: Double = 0

    private var lastImpulseTimeX: Double?
    private var lastImpulseTimeY: Double?
    private var lastDirectionX: Int = 0
    private var lastDirectionY: Int = 0
    private var rapidStreakX: Double = 0
    private var rapidStreakY: Double = 0

    public init() {}

    public var isActive: Bool {
        abs(remainingX) > 0.01 || abs(remainingY) > 0.01 || abs(carryX) >= 1.0 || abs(carryY) >= 1.0
    }

    public mutating func reset() {
        remainingX = 0
        remainingY = 0
        carryX = 0
        carryY = 0
        lastImpulseTimeX = nil
        lastImpulseTimeY = nil
        lastDirectionX = 0
        lastDirectionY = 0
        rapidStreakX = 0
        rapidStreakY = 0
    }

    public mutating func enqueue(
        deltaX: Double,
        deltaY: Double,
        timestamp: Double,
        settings: ScrollSettings
    ) {
        if deltaX != 0 {
            let scaledX = applyBoost(
                notchUnits: deltaX,
                timestamp: timestamp,
                stepPixels: settings.stepPixels,
                speedBoost: settings.speedBoost,
                lastTime: &lastImpulseTimeX,
                lastDirection: &lastDirectionX,
                streak: &rapidStreakX
            )
            // Cancel opposite momentum and fractional carry immediately when reversing direction.
            if (remainingX != 0 && (remainingX > 0) != (scaledX > 0))
                || (carryX != 0 && (carryX > 0) != (scaledX > 0))
            {
                remainingX = 0
                carryX = 0
            }
            remainingX += scaledX
        }

        if deltaY != 0 {
            let scaledY = applyBoost(
                notchUnits: deltaY,
                timestamp: timestamp,
                stepPixels: settings.stepPixels,
                speedBoost: settings.speedBoost,
                lastTime: &lastImpulseTimeY,
                lastDirection: &lastDirectionY,
                streak: &rapidStreakY
            )
            if (remainingY != 0 && (remainingY > 0) != (scaledY > 0))
                || (carryY != 0 && (carryY > 0) != (scaledY > 0))
            {
                remainingY = 0
                carryY = 0
            }
            remainingY += scaledY
        }

        // Prevent runaway scroll queues during frantic spinning.
        let maxRemaining = max(settings.stepPixels * 16.0, 900.0)
        remainingX = min(max(remainingX, -maxRemaining), maxRemaining)
        remainingY = min(max(remainingY, -maxRemaining), maxRemaining)
    }

    public mutating func step(
        dt rawDt: Double,
        durationSeconds rawDuration: Double
    ) -> SmoothScrollFrame? {
        guard isActive else {
            return nil
        }

        // Clamp dt so waking from sleep or a main-thread stall never causes a huge jump.
        let dt = min(max(rawDt, 0.001), 0.05)
        let duration = min(max(rawDuration, 0.10), 0.60)
        // Roughly 95% settled within `duration` seconds: exp(-3) ≈ 0.05.
        let responsiveness = 3.0 / duration
        let alpha = 1.0 - exp(-responsiveness * dt)

        let dx = advanceAxis(remaining: &remainingX, carry: &carryX, alpha: alpha)
        let dy = advanceAxis(remaining: &remainingY, carry: &carryY, alpha: alpha)

        if dx == 0 && dy == 0 {
            return nil
        }
        return SmoothScrollFrame(dx: dx, dy: dy)
    }

    private func applyBoost(
        notchUnits: Double,
        timestamp: Double,
        stepPixels: Double,
        speedBoost: Double,
        lastTime: inout Double?,
        lastDirection: inout Int,
        streak: inout Double
    ) -> Double {
        let direction = notchUnits > 0 ? 1 : -1
        let magnitude = abs(notchUnits)
        if let prev = lastTime,
           (timestamp - prev) >= 0,
           (timestamp - prev) < 0.12,
           direction == lastDirection
        {
            // Scale streak growth by clamped notch magnitude so hi-res micro-ticks don't max out instantly.
            streak = min(streak + min(magnitude, 1.0), 6.0)
        } else {
            streak = 0
        }
        lastTime = timestamp
        lastDirection = direction

        let boostProgress = streak / 6.0
        // Dampen extra boost when macOS HID acceleration has already inflated notchUnits (> 2).
        let hidDamping = 1.0 / (1.0 + max(0.0, magnitude - 2.0) * 0.35)
        let multiplier = 1.0 + (speedBoost - 1.0) * boostProgress * hidDamping
        return notchUnits * stepPixels * multiplier
    }

    private func advanceAxis(
        remaining: inout Double,
        carry: inout Double,
        alpha: Double
    ) -> Int64 {
        let slice = remaining * alpha
        remaining -= slice
        carry += slice

        var emit = Int64(carry.rounded(.towardZero))
        carry -= Double(emit)

        // Fold tiny remaining tails into carry so the timer can go idle without losing sub-pixel travel.
        if abs(remaining) < 0.35 {
            carry += remaining
            remaining = 0

            let whole = Int64(carry.rounded(.towardZero))
            if whole != 0 {
                emit += whole
                carry -= Double(whole)
            } else if abs(carry) >= 1.0 - 1e-4 {
                emit += carry > 0 ? 1 : -1
                carry = 0
            }
        }

        return emit
    }
}
