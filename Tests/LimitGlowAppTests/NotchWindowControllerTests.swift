import AppKit
import LimitGlowCore
import SwiftUI
import Testing
@testable import LimitGlowApp

@Suite("Notch window shell")
struct NotchWindowControllerTests {
    @MainActor
    @Test("compact surface is backed by a real button")
    func compactSurfaceIsButton() {
        let bodyType = String(reflecting: type(of: CompactView {}.body))
        #expect(bodyType.contains("Button"))
        #expect(bodyType.contains("PlainButtonStyle"))
    }

    @MainActor
    @Test("escape passes through collapsed and resets after display loss")
    func eventAndStateReset() {
        let controller = NotchWindowController(store: UsageStore(providers: []))
        let screen = ScreenDescriptor(frame: CGRect(x: 0, y: 0, width: 1_440, height: 900), safeAreaTopInset: 32, auxiliaryTopLeftArea: nil, auxiliaryTopRightArea: nil, backingScaleFactor: 2, isBuiltIn: true)
        let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
        controller.update(screens: [screen])
        #expect(controller.handleLocalEvent(escape) === escape)
        controller.expand()
        #expect(controller.handleLocalEvent(escape) == nil)
        controller.expand()
        controller.panel.orderFrontRegardless()
        controller.update(screens: [])
        #expect(controller.panel.isVisible == false)
        #expect(controller.presentationState == .collapsed)
        controller.update(screens: [screen])
        #expect(controller.panel.frame == expectedFrame(for: screen, state: .collapsed))
    }

    @MainActor
    @Test("observer cleanup uses the injected notification center")
    func observerCleanup() {
        let center = TrackingNotificationCenter()
        var controller: NotchWindowController? = NotchWindowController(
            store: UsageStore(providers: []), notificationCenter: center
        )
        weak let weakController = controller
        controller = nil
        #expect(weakController == nil)
        #expect(center.removalCount == 1)
    }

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

private final class TrackingNotificationCenter: NotificationCenter, @unchecked Sendable {
    private(set) var removalCount = 0

    override func removeObserver(_ observer: Any) {
        removalCount += 1
        super.removeObserver(observer)
    }
}
