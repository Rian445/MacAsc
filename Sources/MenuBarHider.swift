import AppKit
import ApplicationServices

/// Hides the menu bar icons left of a divider.
///
/// Up to macOS 26 the divider simply grows until everything on its left is pushed off the screen. macOS 27
/// draws the menu bar itself and ignores that, so there the system is asked to show only certain apps.
/// OnlySwitch (MIT License) showed that this is possible.
@MainActor
final class MenuBarHider: NSObject {
    enum Failure: LocalizedError {
        case needsAccessibility, wrongOrder, unavailable
        
        var errorDescription: String? {
            switch self {
            case .needsAccessibility: return "Allow Mac ASC under Accessibility in System Settings, so it can see which icons are left of the divider. Then click Hide."
            case .wrongOrder: return "The Mac ASC icon is left of the divider. Hold ⌘ and drag it to the right side first."
            case .unavailable: return "This version of macOS doesn't allow hiding menu bar icons."
            }
        }
    }
    
    /// Called after a click on the divider
    var onDividerClick: (() -> Void)?
    
    private let mainButton: () -> NSStatusBarButton?
    private var divider: NSStatusItem?
    private var assertion: MenuBarVisibility?
    private var hiddenApps: Set<String> = []
    private var launchObserver: NSObjectProtocol?
    private static var usesSystemFeature: Bool { ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 }
    
    var isDividerVisible = true {
        didSet { updateDivider() }
    }
    private(set) var isHiding = false {
        didSet { updateDivider() }
    }
    
    init(mainButton: @escaping () -> NSStatusBarButton?) {
        self.mainButton = mainButton
    }
    
    func addDivider() {
        guard divider == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: Self.normalLength)
        item.autosaveName = "MacASCDivider"
        item.button?.setAccessibilityIdentifier(Self.dividerID)
        item.button?.setAccessibilityLabel("Mac ASC divider")
        item.button?.target = self
        item.button?.action = #selector(dividerClicked)
        divider = item
        updateDivider()
    }
    
    func removeDivider() {
        show()
        if let divider { NSStatusBar.system.removeStatusItem(divider) }
        divider = nil
    }
    
    /// Hides the icons left of the divider. Returns how many apps that affects, or nil if unknown.
    /// Asks for Accessibility permission only if `mayAsk`, so launching the app doesn't bring up a prompt.
    func hide(mayAsk: Bool) async throws -> Int? {
        guard Self.usesSystemFeature else {
            guard let own = Self.position(of: mainButton()), let marker = Self.position(of: divider?.button) else { throw Failure.unavailable }
            guard own > marker else { throw Failure.wrongOrder }
            isHiding = true
            return nil
        }
        guard AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": mayAsk] as CFDictionary) else { throw Failure.needsAccessibility }
        
        let apps = NSWorkspace.shared.runningApplications.compactMap { app in
            app.bundleIdentifier.map { (id: $0, pid: app.processIdentifier) }
        }
        // Asking every app takes a moment, and our own app has to be able to answer meanwhile
        let icons = await Task.detached(priority: .userInitiated) {
            apps.flatMap { app in MenuBarIcon.icons(ofApp: app.id, pid: app.pid) }
        }.value
        let ownID = Bundle.main.bundleIdentifier ?? ""
        guard let marker = icons.first(where: { $0.app == ownID && $0.identifier == Self.dividerID })?.x else { throw Failure.unavailable }
        guard !icons.contains(where: { $0.app == ownID && $0.identifier != Self.dividerID && $0.x < marker }) else { throw Failure.wrongOrder }
        
        hiddenApps = MenuBarIcon.appsToHide(icons, marker: marker, own: ownID)
        guard !hiddenApps.isEmpty else {
            show()
            return 0
        }
        try await applyVisibility()
        isHiding = true
        // Apps opened later would be hidden too, wherever their icon is
        if launchObserver == nil {
            launchObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard self?.isHiding == true else { return }
                    try? await self?.applyVisibility()
                }
            }
        }
        return hiddenApps.count
    }
    
    func show() {
        assertion?.end()
        assertion = nil
        if let launchObserver { NSWorkspace.shared.notificationCenter.removeObserver(launchObserver) }
        launchObserver = nil
        isHiding = false
    }
    
    private func applyVisibility() async throws {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        guard let new = MenuBarVisibility(showing: running.subtracting(hiddenApps).union([Bundle.main.bundleIdentifier ?? ""])) else {
            throw Failure.unavailable
        }
        try await new.begin()
        // The new request is in place before the old one ends, so hidden icons don't flash up
        assertion?.end()
        assertion = new
    }
    
    // MARK: - Divider
    
    private static let dividerID = "MacASCDivider"
    private static let normalLength: CGFloat = 12
    
    private func updateDivider() {
        guard let divider else { return }
        let isWide = isHiding && !Self.usesSystemFeature
        // Wide enough to push everything on its left off any screen
        let screenWidth = NSScreen.screens.map(\.frame.width).max() ?? 2000
        divider.length = isWide ? min(10_000, screenWidth * 2) : (isDividerVisible ? Self.normalLength : 1)
        divider.button?.image = isDividerVisible ? Self.dividerImage(isHiding: isHiding) : nil
        divider.button?.imagePosition = .imageOnly
        divider.button?.alignment = .right
        divider.button?.toolTip = isHiding ? "Show hidden icons" : "Hide the icons on the left. Hold ⌘ to drag icons across."
        divider.button?.isEnabled = isDividerVisible
    }
    
    /// A thin line, with an arrow pointing at the icons it is hiding
    private static func dividerImage(isHiding: Bool) -> NSImage? {
        if isHiding {
            return NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Show hidden icons")?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .bold))
        }
        let image = NSImage(size: NSSize(width: 8, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 3.25, y: 1, width: 1.5, height: 14), xRadius: 0.75, yRadius: 0.75).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
    
    @objc private func dividerClicked() {
        // ⌘-click starts dragging the icon, which isn't meant to show or hide anything
        guard NSApp.currentEvent?.modifierFlags.contains(.command) != true else { return }
        onDividerClick?()
    }
    
    private static func position(of button: NSStatusBarButton?) -> CGFloat? {
        guard let button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil)).maxX
    }
}

/// An app's icon in the menu bar
struct MenuBarIcon {
    let app: String
    let identifier: String?
    let x: CGFloat
    
    /// Apps whose icons are all left of the divider. An app with icons on both sides can only be shown or hidden
    /// as a whole, so it stays. Apple's own icons can't be told apart reliably and stay as well.
    static func appsToHide(_ icons: [MenuBarIcon], marker: CGFloat, own: String) -> Set<String> {
        let left = Set(icons.filter { $0.x < marker }.map(\.app)), right = Set(icons.filter { $0.x >= marker }.map(\.app))
        return left.subtracting(right).filter { $0 != own && !$0.hasPrefix("com.apple.") }
    }
    
    static func icons(ofApp app: String, pid: pid_t) -> [MenuBarIcon] {
        let element = AXUIElementCreateApplication(pid)
        // Don't let one frozen app hold everything up
        AXUIElementSetMessagingTimeout(element, 0.25)
        guard let bar: AXUIElement = attribute(kAXExtrasMenuBarAttribute, of: element),
              let items: [AXUIElement] = attribute(kAXChildrenAttribute, of: bar) else { return [] }
        return items.compactMap { item in
            guard let value: AXValue = attribute(kAXPositionAttribute, of: item) else { return nil }
            var point = CGPoint.zero
            guard AXValueGetValue(value, .cgPoint, &point) else { return nil }
            return MenuBarIcon(app: app, identifier: attribute(kAXIdentifierAttribute, of: item), x: point.x)
        }
    }
    
    private static func attribute<Value>(_ name: String, of element: AXUIElement) -> Value? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? Value
    }
}

/// Asks macOS 27 to show only certain apps in the menu bar, for as long as this object is active.
///
/// Apple has no public way to do this, so the feature is looked up at run time and may disappear in any update.
/// Everything is checked first, so in that case the switch reports that it is unavailable.
@MainActor
private final class MenuBarVisibility {
    private static let initSelector = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")
    private static let beginSelector = NSSelectorFromString("activateWithConfiguration:completionHandler:")
    private static let endSelector = NSSelectorFromString("invalidate")
    
    private let configuration: AnyObject
    private let assertion: NSObject
    
    init?(showing apps: Set<String>) {
        guard dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore", RTLD_LAZY) != nil,
              let configurationClass = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
              let assertionClass = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type,
              let initializer = class_getMethodImplementation(configurationClass, Self.initSelector),
              class_getInstanceMethod(configurationClass, Self.initSelector) != nil,
              class_getInstanceMethod(assertionClass, Self.beginSelector) != nil,
              class_getInstanceMethod(assertionClass, Self.endSelector) != nil,
              let allocated = (configurationClass as AnyObject).perform(NSSelectorFromString("alloc")) else { return nil }
        
        typealias Initializer = @convention(c) (Unmanaged<AnyObject>, Selector, NSArray, NSArray) -> Unmanaged<AnyObject>?
        let systemItems = Array(0...8)   // Clock, Wi-Fi, battery, sound and so on
        guard let configuration = unsafeBitCast(initializer, to: Initializer.self)(
            allocated, Self.initSelector, systemItems as NSArray, Array(apps).sorted() as NSArray
        ) else { return nil }
        self.configuration = configuration.takeRetainedValue()
        assertion = assertionClass.init()
    }
    
    func begin() async throws {
        typealias Begin = @convention(c) (AnyObject, Selector, AnyObject, @escaping @convention(block) (NSError?) -> Void) -> Void
        guard let method = class_getMethodImplementation(type(of: assertion), Self.beginSelector) else { throw MenuBarHider.Failure.unavailable }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            unsafeBitCast(method, to: Begin.self)(assertion, Self.beginSelector, configuration) { error in
                if let error {
                    NSLog("Hiding menu bar icons failed: \(error)")
                    continuation.resume(throwing: MenuBarHider.Failure.unavailable)
                } else {
                    continuation.resume()
                }
            }
        }
    }
    
    func end() {
        _ = assertion.perform(Self.endSelector)
    }
}
