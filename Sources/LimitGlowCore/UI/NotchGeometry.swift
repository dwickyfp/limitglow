import CoreGraphics
import Foundation

public enum NotchPresentationState: Sendable, Equatable {
    case collapsed
    case expanded
}

public enum NotchKind: Sendable, Equatable {
    case hardware
    case virtual
}

public struct NotchGeometryInput: Sendable, Equatable {
    public let screenFrame: CGRect
    public let safeAreaTopInset: CGFloat
    public let auxiliaryTopLeftArea: CGRect?
    public let auxiliaryTopRightArea: CGRect?
    public let backingScaleFactor: CGFloat
    public let presentationState: NotchPresentationState
    public let collapsedSize: CGSize
    public let expandedSize: CGSize
    public let hardwareNotchHorizontalPadding: CGFloat

    public init(
        screenFrame: CGRect,
        safeAreaTopInset: CGFloat,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?,
        backingScaleFactor: CGFloat,
        presentationState: NotchPresentationState,
        collapsedSize: CGSize,
        expandedSize: CGSize,
        hardwareNotchHorizontalPadding: CGFloat
    ) {
        self.screenFrame = screenFrame
        self.safeAreaTopInset = safeAreaTopInset
        self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = auxiliaryTopRightArea
        self.backingScaleFactor = backingScaleFactor
        self.presentationState = presentationState
        self.collapsedSize = collapsedSize
        self.expandedSize = expandedSize
        self.hardwareNotchHorizontalPadding = hardwareNotchHorizontalPadding
    }
}

public struct NotchGeometryOutput: Sendable, Equatable {
    public let panelFrame: CGRect
    public let hitZoneFrame: CGRect
    public let notchKind: NotchKind

    public init(panelFrame: CGRect, hitZoneFrame: CGRect, notchKind: NotchKind) {
        self.panelFrame = panelFrame
        self.hitZoneFrame = hitZoneFrame
        self.notchKind = notchKind
    }
}

public enum NotchGeometry {
    public static func compute(input: NotchGeometryInput) -> NotchGeometryOutput {
        let screen = normalizedScreen(input.screenFrame)
        let scale = validScale(input.backingScaleFactor)
        let collapsedSize = normalizedSize(input.collapsedSize, within: screen.size)
        let expandedSize = normalizedSize(input.expandedSize, within: screen.size)
        let hardwareSpan = inferredHardwareSpan(input: input, screen: screen)
        let notchKind: NotchKind = hardwareSpan == nil ? .virtual : .hardware

        let centerX = hardwareSpan?.midX ?? screen.midX
        let padding = finiteNonnegative(input.hardwareNotchHorizontalPadding)
        let safeTop = finiteNonnegative(input.safeAreaTopInset)
        let footprintWidth = min(screen.width, max(collapsedSize.width, (hardwareSpan?.width ?? 0) + 2 * padding))
        let footprintHeight = min(screen.height, max(collapsedSize.height, hardwareSpan == nil ? 0 : safeTop))

        let requestedSize: CGSize
        switch input.presentationState {
        case .collapsed:
            requestedSize = CGSize(width: footprintWidth, height: footprintHeight)
        case .expanded:
            requestedSize = CGSize(
                width: min(screen.width, max(expandedSize.width, footprintWidth)),
                height: min(screen.height, max(expandedSize.height, footprintHeight))
            )
        }

        let unclampedX = centerX - requestedSize.width / 2
        let x = min(max(unclampedX, screen.minX), screen.maxX - requestedSize.width)
        let rawFrame = CGRect(
            x: x,
            y: screen.maxY - requestedSize.height,
            width: requestedSize.width,
            height: requestedSize.height
        )
        let panel = pixelAligned(rawFrame, scale: scale, clampedTo: screen)
        return NotchGeometryOutput(panelFrame: panel, hitZoneFrame: panel, notchKind: notchKind)
    }

    private static func inferredHardwareSpan(input: NotchGeometryInput, screen: CGRect) -> CGRect? {
        guard input.safeAreaTopInset.isFinite, input.safeAreaTopInset > 0,
              let left = validAuxiliary(input.auxiliaryTopLeftArea),
              let right = validAuxiliary(input.auxiliaryTopRightArea),
              left.maxX < right.minX,
              left.maxX >= screen.minX, right.minX <= screen.maxX else {
            return nil
        }
        return CGRect(
            x: left.maxX,
            y: screen.maxY - min(input.safeAreaTopInset, screen.height),
            width: right.minX - left.maxX,
            height: min(input.safeAreaTopInset, screen.height)
        )
    }

    private static func validAuxiliary(_ rect: CGRect?) -> CGRect? {
        guard let rect, rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.size.width.isFinite, rect.size.height.isFinite,
              rect.size.width > 0, rect.size.height > 0 else { return nil }
        return rect
    }

    private static func normalizedScreen(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.origin.x.isFinite ? rect.origin.x : 0,
            y: rect.origin.y.isFinite ? rect.origin.y : 0,
            width: finiteNonnegative(rect.size.width),
            height: finiteNonnegative(rect.size.height)
        )
    }

    private static func normalizedSize(_ size: CGSize, within bounds: CGSize) -> CGSize {
        CGSize(
            width: min(finiteNonnegative(size.width), bounds.width),
            height: min(finiteNonnegative(size.height), bounds.height)
        )
    }

    private static func finiteNonnegative(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(0, value) : 0
    }

    private static func validScale(_ value: CGFloat) -> CGFloat {
        value.isFinite && value > 0 ? value : 1
    }

    private static func pixelAligned(_ rect: CGRect, scale: CGFloat, clampedTo screen: CGRect) -> CGRect {
        func align(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        let minX = min(max(align(rect.minX), screen.minX), screen.maxX)
        let maxX = min(max(align(rect.maxX), minX), screen.maxX)
        let minY = min(max(align(rect.minY), screen.minY), screen.maxY)
        let maxY = min(max(align(rect.maxY), minY), screen.maxY)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
