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
        #expect(one.panelFrame == CGRect(x: 409, y: 769, width: 182, height: 31))
        #expect(two.panelFrame == CGRect(x: 409.5, y: 769, width: 181, height: 31))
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
}
