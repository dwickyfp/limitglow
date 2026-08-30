import AppKit
import LimitGlowCore
import SwiftUI
import Testing
@testable import LimitGlowApp

@Suite("Notch window shell")
struct NotchWindowControllerTests {
    @MainActor
    @Test("screen descriptors map every geometry field")
    func mapsScreenDescriptor() {
        let descriptor = ScreenDescriptor(
            frame: CGRect(x: 100, y: 50, width: 1_440, height: 900),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: CGRect(x: 100, y: 918, width: 620, height: 32),
            auxiliaryTopRightArea: CGRect(x: 920, y: 918, width: 620, height: 32),
            backingScaleFactor: 2,
            isBuiltIn: true
        )

        let input = NotchWindowController.geometryInput(
            for: descriptor,
            state: .expanded,
            collapsedSize: CGSize(width: 180, height: 32),
            expandedSize: CGSize(width: 420, height: 240),
            hardwareNotchHorizontalPadding: 8
        )

        #expect(input.screenFrame == descriptor.frame)
        #expect(input.safeAreaTopInset == 32)
        #expect(input.auxiliaryTopLeftArea == descriptor.auxiliaryTopLeftArea)
        #expect(input.auxiliaryTopRightArea == descriptor.auxiliaryTopRightArea)
        #expect(input.backingScaleFactor == 2)
        #expect(input.presentationState == .expanded)
        #expect(input.collapsedSize == CGSize(width: 180, height: 32))
        #expect(input.expandedSize == CGSize(width: 420, height: 240))
        #expect(input.hardwareNotchHorizontalPadding == 8)
    }

    @MainActor
    @Test("hosting layout preserves exact geometry through state transitions")
    func hostingLayoutPreservesExactGeometry() async {
        let controller = NotchWindowController(store: UsageStore(providers: []))
        let screen = ScreenDescriptor(
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            safeAreaTopInset: 32,
            auxiliaryTopLeftArea: nil,
            auxiliaryTopRightArea: nil,
            backingScaleFactor: 2,
            isBuiltIn: true
        )

        controller.update(screens: [screen])
        controller.panel.orderFrontRegardless()
        await settleHostingLayout(of: controller.panel)
        #expect(controller.panel.frame == expectedFrame(for: screen, state: .collapsed))

        controller.expand()
        await settleHostingLayout(of: controller.panel)
        #expect(controller.panel.frame == expectedFrame(for: screen, state: .expanded))
        #expect(controller.panel.contentView?.frame.size == NotchWindowController.expandedSize)

        controller.collapse()
        await settleHostingLayout(of: controller.panel)
        #expect(controller.panel.frame == expectedFrame(for: screen, state: .collapsed))
    }

    @MainActor
    private func settleHostingLayout(of panel: NSPanel) async {
        for _ in 0..<12 {
            panel.contentView?.layoutSubtreeIfNeeded()
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    @MainActor
    private func expectedFrame(
        for screen: ScreenDescriptor,
        state: NotchPresentationState
    ) -> CGRect {
        NotchGeometry.compute(
            input: NotchWindowController.geometryInput(for: screen, state: state)
        ).panelFrame
    }

    @MainActor
    @Test("panel carries the nonactivating overlay contract")
    func panelConfiguration() {
        let panel = NotchPanel(frame: CGRect(x: 10, y: 20, width: 180, height: 32))

        #expect(panel.styleMask.contains(.borderless))
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.level == .statusBar)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.stationary))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(panel.backgroundColor == .clear)
        #expect(panel.isOpaque == false)
        #expect(panel.ignoresMouseEvents == false)
        #expect(panel.frame == CGRect(x: 10, y: 20, width: 180, height: 32))
    }
}
