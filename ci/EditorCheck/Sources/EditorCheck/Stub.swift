// The only part that isn't from the app: shortcuts of the menu, which come from another module there.
import AppKit
@_exported import LoomCore
@_exported import LoomUI
@_exported import PlatformMac
@_exported import PlatformServices

extension NSMenuItem {
    func apply(shortcutFor command: String) {}
}
