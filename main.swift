import AppKit
import ServiceManagement

// MouseFlip: reverses wheel-mouse scrolling (trackpad stays natural) and turns the
// side buttons into back/forward swipes in apps that ignore them. Needs only Accessibility.

let defaults = UserDefaults.standard
defaults.register(defaults: ["enabled": true, "reverseScroll": true, "backForward": true])

// Apps without native side-button support get a navigation swipe instead (list from LinearMouse).
let swipeApps = ["com.apple.", "com.binarynights.ForkLift", "org.mozilla.firefox", "com.operasoftware.Opera"]
var tap: CFMachPort?
var retry: Timer?
var swallowedUps = Set<Int64>()
let trustedAtLaunch = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary) // ask once

// Private gesture event fields as used by LinearMouse's GestureKit / WebKit's CoreGraphicsTestSPI.h.
func swipe(_ direction: Int64) { // IOHIDSwipeMask: 4 = left (back), 8 = right (forward)
    for phase: Int64 in [1, 4] { // began, ended
        guard let event = CGEvent(source: nil) else { return }
        event.type = CGEventType(rawValue: 29)! // NSEvent.EventType.gesture
        event.setIntegerValueField(CGEventField(rawValue: 110)!, value: 16) // HID type: navigation swipe
        event.setIntegerValueField(CGEventField(rawValue: 132)!, value: phase)
        event.setIntegerValueField(CGEventField(rawValue: 115)!, value: phase == 1 ? direction : 0)
        event.post(tap: .cgSessionEventTap)
    }
}

let callback: CGEventTapCallBack = { _, type, event, _ in
    switch type {
    case .scrollWheel where event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0: // wheel, not trackpad
        let fixed = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1), point = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -event.getIntegerValueField(.scrollWheelEventDeltaAxis1)) // resets the other two, so first
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -fixed)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: -point)
    case .otherMouseDown:
        let button = event.getIntegerValueField(.mouseEventButtonNumber)
        let pid = pid_t(event.getIntegerValueField(.eventTargetUnixProcessID))
        guard button == 3 || button == 4,
              let id = (pid > 0 ? NSRunningApplication(processIdentifier: pid) : NSWorkspace.shared.frontmostApplication)?.bundleIdentifier,
              swipeApps.contains(where: id.hasPrefix) else { swallowedUps.remove(button); break }
        swallowedUps.insert(button)
        swipe(button == 3 ? 4 : 8)
        return nil
    case .otherMouseUp where swallowedUps.remove(event.getIntegerValueField(.mouseEventButtonNumber)) != nil:
        return nil
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}

let app = NSApplication.shared
let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
statusItem.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "MouseFlip")

// The tap only listens to the event types that are switched on; with everything off there is no tap at all.
func update() {
    retry?.invalidate()
    if let old = tap { CGEvent.tapEnable(tap: old, enable: false); CFMachPortInvalidate(old) }
    tap = nil
    let on = { defaults.bool(forKey: "enabled") && defaults.bool(forKey: $0) }
    var mask: CGEventMask = 0
    if on("reverseScroll") { mask |= 1 << CGEventType.scrollWheel.rawValue }
    if on("backForward") { mask |= 1 << CGEventType.otherMouseDown.rawValue | 1 << CGEventType.otherMouseUp.rawValue }
    if mask != 0 {
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: mask, callback: callback, userInfo: nil) // nil without Accessibility
        if let tap { CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes) }
        else { retry = .scheduledTimer(withTimeInterval: 2, repeats: false) { _ in // until Accessibility is granted
            guard !trustedAtLaunch, AXIsProcessTrusted() else { return update() }
            // A grant given to a running process does not reach its event taps (macOS 27): start a fresh instance, once.
            if (try? Process.run(URL(fileURLWithPath: "/usr/bin/open"), arguments: ["-n", Bundle.main.bundlePath])) != nil { exit(0) }
        } }
    }
    statusItem.button?.appearsDisabled = tap == nil // white when active, grey when off or not yet permitted
}

extension NSApplication { // menu items have no target, so their action lands here
    @objc func toggle(_ item: NSMenuItem) {
        guard let key = item.representedObject as? String else {
            let login = SMAppService.mainApp
            try? login.status == .enabled ? login.unregister() : login.register()
            item.state = login.status == .enabled ? .on : .off
            return
        }
        defaults.set(item.state == .off, forKey: key)
        item.state = defaults.bool(forKey: key) ? .on : .off
        update()
    }
}

let menu = NSMenu()
func addToggle(_ title: String, _ key: String?) {
    let item = menu.addItem(withTitle: title, action: #selector(NSApplication.toggle), keyEquivalent: "")
    item.representedObject = key
    item.state = key.map(defaults.bool) ?? (SMAppService.mainApp.status == .enabled) ? .on : .off
}

if defaults.object(forKey: "loginItemRegistered") == nil { // launch at login by default, once
    try? SMAppService.mainApp.register()
    defaults.set(true, forKey: "loginItemRegistered")
}
addToggle("Enabled", "enabled")
menu.addItem(.separator())
addToggle("Reverse mouse scrolling", "reverseScroll")
addToggle("Universal back/forward", "backForward")
menu.addItem(.separator())
addToggle("Launch at login", nil)
menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "q")
statusItem.menu = menu

update()
app.run()
