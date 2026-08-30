import Foundation
import Testing
@testable import LimitGlowCore

@Suite("NotchGeometryTests")
struct NotchGeometryTests {
    private func input(
        screen: CGRect = CGRect(x: 0, y: 0, width: 1_512, height: 982),
        safeTop: CGFloat = 32,
        left: CGRect? = CGRect(x: 0, y: 950, width: 638, height: 32),
        right: CGRect? = CGRect(x: 874, y: 950, width: 638, height: 32),
        scale: CGFloat = 2,
        state: NotchPresentationState = .collapsed,
        collapsed: CGSize = CGSize(width: 180, height: 32),
        expanded: CGSize = CGSize(width: 420, height: 180),
        padding: CGFloat = 8
    ) -> NotchGeometryInput {
        NotchGeometryInput(
            screenFrame: screen,
            safeAreaTopInset: safeTop,
            auxiliaryTopLeftArea: left,
            auxiliaryTopRightArea: right,
            backingScaleFactor: scale,
            presentationState: state,
            collapsedSize: collapsed,
            expandedSize: expanded,
            hardwareNotchHorizontalPadding: padding
        )
    }

    @Test("hardware notch span drives padded collapsed panel")
    func hardwareNotch() {
        let result = NotchGeometry.compute(input: input())
        #expect(result.notchKind == .hardware)
        #expect(result.panelFrame == CGRect(x: 630, y: 950, width: 252, height: 32))
        #expect(result.panelFrame.midX == 756)
        #expect(result.panelFrame.maxY == 982)
    }

    @Test("notchless display synthesizes centered virtual notch")
    func virtualNotch() {
        let result = NotchGeometry.compute(input: input(
            screen: CGRect(x: 300, y: -900, width: 1_920, height: 1_080),
            safeTop: 0, left: nil, right: nil, scale: 1
        ))
        #expect(result.notchKind == .virtual)
        #expect(result.panelFrame == CGRect(x: 1_170, y: 148, width: 180, height: 32))
    }

    @Test("negative origins remain global and top anchored")
    func globalCoordinates() {
        let result = NotchGeometry.compute(input: input(
            screen: CGRect(x: -1_920, y: 120, width: 1_920, height: 1_080),
            safeTop: 0, left: nil, right: nil, scale: 1
        ))
        #expect(result.panelFrame == CGRect(x: -1_050, y: 1_168, width: 180, height: 32))
    }

    @Test("edges are rounded deterministically to physical pixels")
    func pixelRounding() {
        let screen = CGRect(x: 0, y: 0, width: 1_000, height: 800)
        let one = NotchGeometry.compute(input: input(screen: screen, safeTop: 0, left: nil, right: nil, scale: 1, collapsed: CGSize(width: 181.2, height: 31.2)))
        let two = NotchGeometry.compute(input: input(screen: screen, safeTop: 0, left: nil, right: nil, scale: 2, collapsed: CGSize(width: 181.2, height: 31.2)))
        #expect(one.panelFrame == CGRect(x: 409.5, y: 769, width: 181, height: 31))
        #expect(two.panelFrame == CGRect(x: 409.5, y: 769, width: 181, height: 31))
        #expect(one.panelFrame.midX == screen.midX)
        #expect(two.panelFrame.midX == screen.midX)
        #expect(one.panelFrame.maxY == screen.maxY)
        #expect(two.panelFrame.maxY == screen.maxY)
    }

    @Test("expanded panel keeps center and top and contains collapsed footprint")
    func expanded() {
        let collapsed = NotchGeometry.compute(input: input())
        let expanded = NotchGeometry.compute(input: input(state: .expanded))
        #expect(expanded.panelFrame.midX == collapsed.panelFrame.midX)
        #expect(expanded.panelFrame.maxY == collapsed.panelFrame.maxY)
        #expect(expanded.panelFrame.contains(collapsed.panelFrame))
        #expect(expanded.panelFrame.size == CGSize(width: 420, height: 180))
    }

    @Test("oversized expanded panel is clamped within screen")
    func expandedClamp() {
        let screen = CGRect(x: -100, y: 50, width: 300, height: 200)
        let result = NotchGeometry.compute(input: input(screen: screen, safeTop: 0, left: nil, right: nil, scale: 1, state: .expanded, expanded: CGSize(width: 500, height: 400)))
        #expect(result.panelFrame == screen)
    }

    @Test("hit zone is exactly the visible panel interaction surface")
    func hitZoneContract() {
        for state in [NotchPresentationState.collapsed, .expanded] {
            let result = NotchGeometry.compute(input: input(state: state))
            #expect(result.hitZoneFrame == result.panelFrame)
            #expect(CGRect(x: 0, y: 0, width: 1_512, height: 982).contains(result.hitZoneFrame))
        }
    }

    @Test("defensive inputs normalize to exact finite virtual geometry")
    func defensiveInputs() {
        let zeroOutput = NotchGeometryOutput(
            panelFrame: .zero,
            hitZoneFrame: .zero,
            notchKind: .virtual
        )
        let clampedOutput = NotchGeometryOutput(
            panelFrame: CGRect(x: -20, y: -30, width: 100, height: 60),
            hitZoneFrame: CGRect(x: -20, y: -30, width: 100, height: 60),
            notchKind: .virtual
        )
        let centeredOutput = NotchGeometryOutput(
            panelFrame: CGRect(x: 666, y: 950, width: 180, height: 32),
            hitZoneFrame: CGRect(x: 666, y: 950, width: 180, height: 32),
            notchKind: .virtual
        )
        let cases: [(NotchGeometryInput, NotchGeometryOutput)] = [
            (
                input(
                    screen: CGRect(x: CGFloat.nan, y: CGFloat.infinity, width: -20, height: 0),
                    safeTop: CGFloat.nan,
                    left: CGRect(x: 50, y: 0, width: -10, height: 2),
                    right: CGRect(x: 20, y: 0, width: 5, height: 2),
                    scale: 0,
                    expanded: CGSize(width: CGFloat.infinity, height: -CGFloat.infinity)
                ),
                zeroOutput
            ),
            (
                input(
                    screen: CGRect(x: -20, y: -30, width: 100, height: 60),
                    safeTop: -4,
                    left: CGRect(x: 90, y: 30, width: 20, height: 20),
                    right: CGRect(x: 10, y: 30, width: 20, height: 20),
                    scale: CGFloat.nan,
                    state: .expanded,
                    collapsed: CGSize(width: 200, height: 100),
                    expanded: CGSize(width: 300, height: 200)
                ),
                clampedOutput
            ),
            (
                input(left: CGRect(x: 0, y: 950, width: -1, height: 32)),
                centeredOutput
            ),
            (
                input(left: CGRect(x: CGFloat.nan, y: 950, width: 638, height: 32)),
                centeredOutput
            ),
            (
                input(right: CGRect(x: 874, y: CGFloat.infinity, width: 638, height: 32)),
                centeredOutput
            ),
            (
                input(left: CGRect(x: 0, y: 950, width: CGFloat.nan, height: 32)),
                centeredOutput
            ),
            (
                input(right: CGRect(x: 874, y: 950, width: 638, height: CGFloat.infinity)),
                centeredOutput
            )
        ]

        for (value, expected) in cases {
            let result = NotchGeometry.compute(input: value)
            #expect(result == expected)
            for frame in [result.panelFrame, result.hitZoneFrame] {
                #expect(frame.origin.x.isFinite)
                #expect(frame.origin.y.isFinite)
                #expect(frame.width.isFinite && frame.width >= 0)
                #expect(frame.height.isFinite && frame.height >= 0)
            }
        }
    }

    @Test("hardware classification requires top-strip screen-compatible auxiliary areas")
    func hardwarePlausibility() {
        let below = NotchGeometry.compute(input: input(
            left: CGRect(x: 0, y: 900, width: 638, height: 20),
            right: CGRect(x: 874, y: 900, width: 638, height: 20)
        ))
        let outside = NotchGeometry.compute(input: input(
            left: CGRect(x: -1, y: 950, width: 639, height: 32)
        ))
        let verticallyIncompatible = NotchGeometry.compute(input: input(
            left: CGRect(x: 0, y: 949, width: 638, height: 33)
        ))
        #expect(below.notchKind == .virtual)
        #expect(outside.notchKind == .virtual)
        #expect(verticallyIncompatible.notchKind == .virtual)
    }

    @Test("fractional screen top remains the exact panel anchor")
    func exactFractionalTopAnchor() {
        let screen = CGRect(x: -20.25, y: 10.25, width: 1_000.5, height: 972.25)
        let result = NotchGeometry.compute(input: input(
            screen: screen, safeTop: 0, left: nil, right: nil, scale: 2,
            collapsed: CGSize(width: 181.2, height: 31.2)
        ))
        #expect(result.panelFrame.maxY == 982.5)
        #expect(screen.contains(result.panelFrame))
    }

    @Test("edge-clamped hardware panels remain nested and screen-contained")
    func edgeContainment() {
        let screen = CGRect(x: 10.25, y: 20.25, width: 500, height: 300.25)
        let cases: [(CGRect, CGRect)] = [
            (CGRect(x: 10.25, y: 288.5, width: 5, height: 32), CGRect(x: 40, y: 288.5, width: 470.25, height: 32)),
            (CGRect(x: 10.25, y: 288.5, width: 460, height: 32), CGRect(x: 505.25, y: 288.5, width: 5, height: 32))
        ]
        for (left, right) in cases {
            let collapsed = NotchGeometry.compute(input: input(
                screen: screen, left: left, right: right, scale: 2,
                collapsed: CGSize(width: 100, height: 32), expanded: CGSize(width: 300, height: 180)
            ))
            let expanded = NotchGeometry.compute(input: input(
                screen: screen, left: left, right: right, scale: 2, state: .expanded,
                collapsed: CGSize(width: 100, height: 32), expanded: CGSize(width: 300, height: 180)
            ))
            #expect(collapsed.notchKind == .hardware)
            #expect(screen.contains(collapsed.panelFrame))
            #expect(screen.contains(expanded.panelFrame))
            #expect(expanded.panelFrame.contains(collapsed.panelFrame))
            #expect(collapsed.panelFrame.maxY == screen.maxY)
            #expect(expanded.panelFrame.maxY == screen.maxY)
        }
    }

    @Test("scale is bounded and overflow-safe")
    func scaleSafety() {
        let base = input(safeTop: 0, left: nil, right: nil, collapsed: CGSize(width: 181.2, height: 31.2))
        let low = NotchGeometry.compute(input: input(safeTop: 0, left: nil, right: nil, scale: 0.4, collapsed: base.collapsedSize))
        let half = NotchGeometry.compute(input: input(safeTop: 0, left: nil, right: nil, scale: 0.5, collapsed: base.collapsedSize))
        let high = NotchGeometry.compute(input: input(safeTop: 0, left: nil, right: nil, scale: 9, collapsed: base.collapsedSize))
        let eight = NotchGeometry.compute(input: input(safeTop: 0, left: nil, right: nil, scale: 8, collapsed: base.collapsedSize))
        let huge = NotchGeometry.compute(input: input(safeTop: 0, left: nil, right: nil, scale: 1e300, collapsed: base.collapsedSize))
        #expect(low == half)
        #expect(high == eight)
        #expect(huge.panelFrame.origin.x.isFinite)
        #expect(huge.panelFrame.origin.y.isFinite)
        #expect(huge.panelFrame.width.isFinite)
        #expect(huge.panelFrame.height.isFinite)
    }

    @Test("overflowing horizontal screen extent collapses entire screen to zero")
    func overflowingHorizontalScreenExtent() {
        let originX = CGFloat.greatestFiniteMagnitude * 0.75
        let result = NotchGeometry.compute(input: input(
            screen: CGRect(
                x: originX,
                y: 10,
                width: CGFloat.greatestFiniteMagnitude * 0.5,
                height: 100
            ),
            safeTop: 0,
            left: nil,
            right: nil,
            scale: 1
        ))
        let expected = CGRect.zero

        #expect(result == NotchGeometryOutput(
            panelFrame: expected,
            hitZoneFrame: expected,
            notchKind: .virtual
        ))
        expectFiniteDerivedComponents(result)
    }

    @Test("overflowing vertical screen extent collapses entire screen to zero")
    func overflowingVerticalScreenExtent() {
        let originY = CGFloat.greatestFiniteMagnitude * 0.75
        let result = NotchGeometry.compute(input: input(
            screen: CGRect(
                x: 10,
                y: originY,
                width: 100,
                height: CGFloat.greatestFiniteMagnitude * 0.5
            ),
            safeTop: 0,
            left: nil,
            right: nil,
            scale: 1
        ))
        let expected = CGRect.zero

        #expect(result == NotchGeometryOutput(
            panelFrame: expected,
            hitZoneFrame: expected,
            notchKind: .virtual
        ))
        expectFiniteDerivedComponents(result)
    }

    private func expectFiniteDerivedComponents(_ output: NotchGeometryOutput) {
        for frame in [output.panelFrame, output.hitZoneFrame] {
            #expect(frame.origin.x.isFinite)
            #expect(frame.origin.y.isFinite)
            #expect(frame.width.isFinite)
            #expect(frame.height.isFinite)
            #expect(frame.minX.isFinite)
            #expect(frame.minY.isFinite)
            #expect(frame.maxX.isFinite)
            #expect(frame.maxY.isFinite)
            #expect(frame.midX.isFinite)
            #expect(frame.midY.isFinite)
        }
    }

    @Test("defensive geometry matrix covers degenerate and huge finite screens")
    func defensiveGeometryMatrix() {
        let cases = [
            input(screen: CGRect(x: 17.25, y: -9.5, width: 0, height: 0)),
            input(screen: CGRect(x: 5, y: 7, width: 100, height: 40), safeTop: 400,
                  left: CGRect(x: 5, y: 7, width: 20, height: 40), right: CGRect(x: 75, y: 7, width: 30, height: 40)),
            input(screen: CGRect(x: 1e100, y: -1e100, width: 1e90, height: 1e90), safeTop: 0, left: nil, right: nil, scale: 2)
        ]
        for value in cases {
            let result = NotchGeometry.compute(input: value)
            for frame in [result.panelFrame, result.hitZoneFrame] {
                #expect(frame.origin.x.isFinite)
                #expect(frame.origin.y.isFinite)
                #expect(frame.width.isFinite && frame.width >= 0)
                #expect(frame.height.isFinite && frame.height >= 0)
            }
        }
    }
}
