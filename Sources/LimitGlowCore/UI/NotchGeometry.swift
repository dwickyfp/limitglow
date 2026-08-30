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

        let collapsedRequestedSize = CGSize(width: footprintWidth, height: footprintHeight)
        let expandedRequestedSize = CGSize(
            width: min(screen.width, max(expandedSize.width, footprintWidth)),
            height: min(screen.height, max(expandedSize.height, footprintHeight))
        )
        let expandedPanel = pixelAligned(
            size: expandedRequestedSize,
            centerX: centerX,
            scale: scale,
            clampedTo: screen,
            top: screen.maxY
        )
        let collapsedPanel = pixelAligned(
            size: collapsedRequestedSize,
            centerX: centerX,
            scale: scale,
            clampedTo: screen.intersection(expandedPanel),
            top: screen.maxY
        )
        let panel = input.presentationState == .collapsed ? collapsedPanel : expandedPanel
        return NotchGeometryOutput(panelFrame: panel, hitZoneFrame: panel, notchKind: notchKind)
    }

    private static func inferredHardwareSpan(input: NotchGeometryInput, screen: CGRect) -> CGRect? {
        guard input.safeAreaTopInset.isFinite, input.safeAreaTopInset > 0,
              let left = validAuxiliary(input.auxiliaryTopLeftArea),
              let right = validAuxiliary(input.auxiliaryTopRightArea),
              left.maxX < right.minX else {
            return nil
        }
        let stripHeight = min(input.safeAreaTopInset, screen.height)
        let topStrip = CGRect(
            x: screen.minX,
            y: screen.maxY - stripHeight,
            width: screen.width,
            height: stripHeight
        )
        guard left.minX >= screen.minX, right.maxX <= screen.maxX,
              left.intersects(topStrip), right.intersects(topStrip),
              left.minY >= topStrip.minY, right.minY >= topStrip.minY else {
            return nil
        }
        return CGRect(
            x: left.maxX,
            y: topStrip.minY,
            width: right.minX - left.maxX,
            height: stripHeight
        )
    }

    private static func validAuxiliary(_ rect: CGRect?) -> CGRect? {
        guard let rect, rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.size.width.isFinite, rect.size.height.isFinite,
              rect.size.width > 0, rect.size.height > 0 else { return nil }
        return rect
    }

    private static func normalizedScreen(_ rect: CGRect) -> CGRect {
        let normalized = CGRect(
            x: rect.origin.x.isFinite ? rect.origin.x : 0,
            y: rect.origin.y.isFinite ? rect.origin.y : 0,
            width: finiteNonnegative(rect.size.width),
            height: finiteNonnegative(rect.size.height)
        )
        guard normalized.minX.isFinite, normalized.minY.isFinite,
              normalized.maxX.isFinite, normalized.maxY.isFinite,
              normalized.midX.isFinite, normalized.midY.isFinite else {
            return .zero
        }
        return normalized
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
        value.isFinite && value > 0 ? min(max(value, 0.5), 8) : 1
    }

    private static func pixelAligned(
        size: CGSize,
        centerX: CGFloat,
        scale: CGFloat,
        clampedTo bounds: CGRect,
        top: CGFloat
    ) -> CGRect {
        func aligned(_ value: CGFloat, fallback: CGFloat) -> CGFloat {
            let scaled = value * scale
            guard scaled.isFinite else { return fallback }
            let result = scaled.rounded() / scale
            return result.isFinite ? result : fallback
        }

        let widthFallback = min(max(size.width, 0), bounds.width)
        let heightFallback = min(max(size.height, 0), bounds.height)
        let width = min(max(aligned(size.width, fallback: widthFallback), 0), bounds.width)
        var height = min(max(aligned(size.height, fallback: heightFallback), 0), bounds.height)
        var minY = top - height
        if minY < bounds.minY {
            minY = bounds.minY
            height = max(0, top - minY)
        }
        let centeredX = centerX - width / 2
        let maxX = bounds.maxX - width
        let x = min(max(centeredX, bounds.minX), maxX)
        return CGRect(x: x, y: minY, width: width, height: height)
    }
}
