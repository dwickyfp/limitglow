import AppKit
import CoreGraphics
import LimitGlowCore
import SwiftUI

struct ScreenDescriptor: Equatable {
    let frame: CGRect
    let safeAreaTopInset: CGFloat
    let auxiliaryTopLeftArea: CGRect?
    let auxiliaryTopRightArea: CGRect?
    let backingScaleFactor: CGFloat
    let isBuiltIn: Bool

    init(screen: NSScreen) {
        frame = screen.frame
        safeAreaTopInset = screen.safeAreaInsets.top
        auxiliaryTopLeftArea = screen.auxiliaryTopLeftArea
        auxiliaryTopRightArea = screen.auxiliaryTopRightArea
        backingScaleFactor = screen.backingScaleFactor
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        isBuiltIn = number.map { CGDisplayIsBuiltin(CGDirectDisplayID($0.uint32Value)) != 0 } ?? false
    }

    init(
        frame: CGRect,
        safeAreaTopInset: CGFloat,
        auxiliaryTopLeftArea: CGRect?,
        auxiliaryTopRightArea: CGRect?,
        backingScaleFactor: CGFloat,
        isBuiltIn: Bool
    ) {
        self.frame = frame
        self.safeAreaTopInset = safeAreaTopInset
        self.auxiliaryTopLeftArea = auxiliaryTopLeftArea
        self.auxiliaryTopRightArea = auxiliaryTopRightArea
        self.backingScaleFactor = backingScaleFactor
        self.isBuiltIn = isBuiltIn
    }
}

@MainActor
final class NotchWindowController {
    static let collapsedSize = CGSize(width: 180, height: 32)
    static let expandedSize = CGSize(width: 420, height: 260)
    static let hardwareNotchHorizontalPadding: CGFloat = 8

    let panel: NotchPanel
    private let store: UsageStore
    private var state: NotchPresentationState = .collapsed
    private var selectedScreen: ScreenDescriptor?
    nonisolated(unsafe) private var notificationObserver: NSObjectProtocol?
    nonisolated(unsafe) private var localMonitor: Any?
    nonisolated(unsafe) private var globalMonitor: Any?

    init(store: UsageStore, notificationCenter: NotificationCenter = .default) {
        self.store = store
        panel = NotchPanel(frame: .zero)
        notificationObserver = notificationCenter.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update(screens: NSScreen.screens.map(ScreenDescriptor.init)) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown, event.keyCode == 53 {
                self.collapse()
                return nil
            }
            if event.type == .leftMouseDown, self.state == .expanded, event.window !== self.panel {
                self.collapse()
            }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.collapse() }
        }
    }

    deinit {
        if let notificationObserver { NotificationCenter.default.removeObserver(notificationObserver) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
    }

    func show(on screens: [NSScreen] = NSScreen.screens) {
        update(screens: screens.map(ScreenDescriptor.init))
        panel.orderFrontRegardless()
    }

    func update(screens: [ScreenDescriptor]) {
        guard let screen = screens.first(where: \.isBuiltIn) else {
            panel.orderOut(nil)
            selectedScreen = nil
            return
        }
        selectedScreen = screen
        applyGeometry(for: screen)
    }

    func expand() {
        guard state != .expanded, let selectedScreen else { return }
        state = .expanded
        applyGeometry(for: selectedScreen, animated: true)
        panel.makeKeyAndOrderFront(nil)
        Task { await store.refreshAll() }
    }

    func collapse() {
        guard state != .collapsed, let selectedScreen else { return }
        state = .collapsed
        applyGeometry(for: selectedScreen, animated: true)
        panel.resignKey()
    }

    static func geometryInput(
        for screen: ScreenDescriptor,
        state: NotchPresentationState,
        collapsedSize: CGSize = collapsedSize,
        expandedSize: CGSize = expandedSize,
        hardwareNotchHorizontalPadding: CGFloat = hardwareNotchHorizontalPadding
    ) -> NotchGeometryInput {
        NotchGeometryInput(
            screenFrame: screen.frame,
            safeAreaTopInset: screen.safeAreaTopInset,
            auxiliaryTopLeftArea: screen.auxiliaryTopLeftArea,
            auxiliaryTopRightArea: screen.auxiliaryTopRightArea,
            backingScaleFactor: screen.backingScaleFactor,
            presentationState: state,
            collapsedSize: collapsedSize,
            expandedSize: expandedSize,
            hardwareNotchHorizontalPadding: hardwareNotchHorizontalPadding
        )
    }

    private func applyGeometry(for screen: ScreenDescriptor, animated: Bool = false) {
        let output = NotchGeometry.compute(input: Self.geometryInput(for: screen, state: state))
        let content = state == .collapsed
            ? AnyView(CompactView { [weak self] in self?.expand() })
            : AnyView(ExpandedView(store: store) { [weak self] in self?.collapse() })
        let sizedContent = AnyView(
            content.frame(
                width: output.panelFrame.width,
                height: output.panelFrame.height,
                alignment: .top
            )
        )
        let hostingController = NSHostingController(rootView: sizedContent)
        hostingController.sizingOptions = []
        panel.contentViewController = hostingController
        panel.setFrame(output.panelFrame, display: true, animate: animated)
    }
}
