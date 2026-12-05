import Testing
import AppKit
import SwiftUI
@testable import HyperMac

extension ScreenshotAnnotationTests {
    @MainActor private func shortcutStore() -> (ShortcutManager, UserDefaults, String) {
        let name = "HyperMac.ShortcutTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        return (ShortcutManager(defaults: defaults, publishRuntime: false), defaults, name)
    }
    @Test func shortcutExactModifiersAndKeyboardFlags() {
        let config = ShortcutConfiguration()
        #expect(config.match(18, flags: [.maskCommand, .maskShift])?.action == .screenshot)
        #expect(config.match(18, flags: [.maskCommand, .maskShift, .maskAlternate]) == nil)
        #expect(config.match(8, flags: [.maskCommand, .maskShift, .maskAlphaShift, .maskSecondaryFn])?.action == .clipboard)
        #expect(config.match(131, flags: [])?.action == .screenshot)
        #expect(config.match(123, flags: [.maskControl, .maskAlternate, .maskNumericPad])?.action == .leftHalf)
        #expect(config.match(8, flags: .maskCommand) == nil)
    }
    @Test @MainActor func extraClipboardBindingsAreOptInPersistedAndRemapped() throws {
        let (manager, defaults, name) = shortcutStore()
        defer { defaults.removePersistentDomain(forName: name) }
        var remapper = ClipboardKeyRemapper()

        func key(_ code: UInt16, down: Bool = true, _ flags: CGEventFlags = .maskControl) throws -> CGEvent {
            let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down))
            event.flags = flags
            return event
        }

        func remap(_ event: CGEvent, type: CGEventType, using configuration: ShortcutConfiguration) -> Bool {
            remapper.remap(event, type: type, using: configuration)
        }

        let untouched = try key(8)
        #expect(!remap(untouched, type: .keyDown, using: manager.configuration))
        #expect(untouched.flags == .maskControl)
        #expect(manager.set(.init(8, .maskControl), action: .copySelection, index: nil) == nil)
        #expect(manager.set(.init(9, .maskControl), action: .pasteClipboard, index: nil) == nil)
        #expect(manager.set(.init(8, .maskControl), action: .screenshot, index: 0) != nil)
        let reloaded = ShortcutManager(defaults: defaults, publishRuntime: false)
        let copy = try key(8)
        let paste = try key(9)
        #expect(remap(copy, type: .keyDown, using: reloaded.configuration))
        #expect(remap(paste, type: .keyDown, using: reloaded.configuration))
        #expect(copy.flags == .maskCommand && paste.flags == .maskCommand)

        // Releasing Ctrl before the trigger key still delivers a matching Command key-up.
        let released = try key(9, down: false, [])
        #expect(remap(released, type: .keyUp, using: reloaded.configuration))
        #expect(released.flags == .maskCommand)
        #expect(!remap(released, type: .keyUp, using: reloaded.configuration))

        let nativeCopy = try key(8, .maskCommand)
        #expect(!remap(nativeCopy, type: .keyDown, using: reloaded.configuration))
        #expect(nativeCopy.flags == .maskCommand)

        // A shortcut can also use a different letter from the command it produces.
        #expect(reloaded.set(.init(38, .maskControl), action: .copySelection, index: nil) == nil)
        let alternateCopy = try key(38)
        #expect(remap(alternateCopy, type: .keyDown, using: reloaded.configuration))
        #expect(alternateCopy.getIntegerValueField(.keyboardEventKeycode) == 8)
        #expect(NSEvent(cgEvent: alternateCopy)?.charactersIgnoringModifiers == "c")
        let repeatCopy = try key(38, [])
        repeatCopy.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        #expect(remap(repeatCopy, type: .keyDown, using: reloaded.configuration))
        #expect(repeatCopy.getIntegerValueField(.keyboardEventKeycode) == 8)

        _ = reloaded.restore(.copySelection)
        #expect(reloaded.configuration.bindings[.copySelection] == [])
    }

    @Test func switchingReverseAndConflictReservation() {
        var config = ShortcutConfiguration()
        let trigger = ShortcutBinding(40, [.maskControl, .maskAlternate])
        config.bindings[.switchWindows] = [trigger]
        #expect(config.match(40, flags: [.maskControl, .maskAlternate, .maskShift])?.reversed == true)
        #expect(config.match(40, flags: [.maskControl, .maskAlternate])?.binding.holdFlags == [.maskControl, .maskAlternate])
        #expect(config.match(48, flags: .maskCommand) == nil)
        #expect(config.conflict(for: .init(40, [.maskControl, .maskAlternate, .maskShift]), action: .screenshot, replacing: 0) == .switchWindows)
        #expect(ShortcutConfiguration.invalidReason(.init(40, .maskShift), action: .switchWindows) != nil)
        #expect(ShortcutConfiguration.invalidReason(.init(40, [.maskCommand, .maskShift]), action: .switchWindows) != nil)
    }
    @Test @MainActor func shortcutMigrationPersistenceAndDisable() throws {
        let (_, defaults, name) = shortcutStore()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("cmd_shift_v", forKey: "clipboard_hud_shortcut")
        let manager = ShortcutManager(defaults: defaults, publishRuntime: false)
        #expect(manager.configuration.match(9, flags: [.maskCommand, .maskShift])?.action == .clipboard)
        let custom = ShortcutBinding(17, [.maskCommand, .maskControl])
        #expect(manager.set(custom, action: .screenshot, index: 0) == nil)
        #expect(manager.configuration.match(18, flags: [.maskCommand, .maskShift]) == nil)
        // Secondary F4 remains visible/editable until explicitly removed.
        manager.remove(.screenshot, index: 1)
        #expect(manager.configuration.match(118, flags: []) == nil)
        manager.disable(.clipboard)
        let reloaded = ShortcutManager(defaults: defaults, publishRuntime: false)
        #expect(reloaded.configuration.match(17, flags: [.maskCommand, .maskControl])?.action == .screenshot)
        #expect(reloaded.configuration.match(9, flags: [.maskCommand, .maskShift]) == nil)
        #expect(reloaded.configuration.bindings[.clipboard] == [])
        #expect(reloaded.restore(.screenshot) == nil)
        #expect(reloaded.configuration.match(118, flags: [])?.action == .screenshot)
        reloaded.restoreAll()
        #expect(reloaded.configuration.bindings == ShortcutConfiguration().bindings)
    }
    @Test @MainActor func shortcutConflictsDoNotOverwriteBindings() {
        let (manager, defaults, name) = shortcutStore()
        defer { defaults.removePersistentDomain(forName: name) }
        let before = manager.configuration.bindings
        #expect(manager.set(.init(8, [.maskCommand, .maskShift]), action: .screenshot, index: 0) != nil)
        #expect(manager.configuration.bindings == before)
        manager.disable(.clipboard)
        #expect(manager.set(.init(8, [.maskCommand, .maskShift]), action: .screenshot, index: 0) == nil)
        #expect(manager.restore(.clipboard) != nil)
        #expect(manager.configuration.bindings[.clipboard] == [])
        #expect(manager.set(.init(0, []), action: .clipboard, index: nil) != nil)
        #expect(manager.set(.init(8, .maskCommand), action: .clipboard, index: nil) != nil)
        #expect(manager.set(.init(49, [.maskCommand, .maskControl]), action: .clipboard, index: nil) == nil)
        #expect(ShortcutConfiguration.systemWarning(.init(49, .maskCommand)) != nil)
        #expect(ShortcutConfiguration.systemWarning(.init(18, [.maskCommand, .maskShift])) == nil)
    }
    @Test @MainActor func corruptShortcutPreferencesFallBackSafely() {
        let (_, defaults, name) = shortcutStore()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data("invalid json".utf8), forKey: ShortcutManager.preferencesKey)
        let manager = ShortcutManager(defaults: defaults, publishRuntime: false)
        #expect(manager.configuration.bindings == ShortcutConfiguration().bindings)
    }
    @Test @MainActor func shortcutFeatureTogglePassesDisabledKeysThrough() {
        let original = gShortcutConfiguration, enabled = gIsScreenshotEnabled, snap = gIsWindowSnapEnabled
        defer { gShortcutConfiguration = original; gIsScreenshotEnabled = enabled; gIsWindowSnapEnabled = snap }
        gShortcutConfiguration = ShortcutConfiguration()
        gIsScreenshotEnabled = false
        #expect(configuredShortcutMatch(18, flags: [.maskCommand, .maskShift]) == nil)
        gIsScreenshotEnabled = true
        #expect(configuredShortcutMatch(18, flags: [.maskCommand, .maskShift])?.action == .screenshot)
        gIsWindowSnapEnabled = false
        #expect(configuredShortcutMatch(123, flags: [.maskControl, .maskAlternate]) == nil)
        gIsWindowSnapEnabled = true
        #expect(configuredShortcutMatch(123, flags: [.maskControl, .maskAlternate])?.action == .leftHalf)
        #expect(gShortcutConfiguration.usesDefaultArrowChords)
        gShortcutConfiguration.bindings[.topLeft] = []
        #expect(!gShortcutConfiguration.usesDefaultArrowChords)
    }
    @Test @MainActor func shortcutRecorderSaveCancelRepeatAndFocusLoss() throws {
        let (manager, defaults, name) = shortcutStore()
        let recorder = ShortcutRecorder.shared
        defer { recorder.cancel(); defaults.removePersistentDomain(forName: name) }
        recorder.begin(.screenshot, index: 0, manager: manager)
        #expect(gIsRecordingShortcut)
        recorder.receive(8, flags: [.maskCommand, .maskShift])
        #expect(recorder.error != nil)
        #expect(!recorder.canSave)
        recorder.receive(17, flags: [.maskCommand, .maskControl])
        #expect(recorder.canSave)
        recorder.receive(18, flags: [], repeated: true)
        #expect(recorder.candidate == .init(17, [.maskCommand, .maskControl]))
        recorder.save()
        #expect(!gIsRecordingShortcut)
        #expect(manager.configuration.match(17, flags: [.maskCommand, .maskControl])?.action == .screenshot)
        let saved = manager.configuration.bindings
        recorder.begin(.clipboard, index: 0, manager: manager)
        recorder.receive(53, flags: [])
        #expect(!gIsRecordingShortcut)
        #expect(manager.configuration.bindings == saved)
        recorder.begin(.clipboard, index: 0, manager: manager)
        recorder.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification))
        #expect(!gIsRecordingShortcut)
        #expect(manager.configuration.bindings == saved)
    }
    @Test @MainActor func shortcutSettingsAndRecordingPreview() throws {
        guard let directory = ProcessInfo.processInfo.environment["HYPERMAC_SHORTCUT_QA_OUT"] else { return }
        let (manager, defaults, name) = shortcutStore()
        defer { ShortcutRecorder.shared.cancel(); defaults.removePersistentDomain(forName: name) }
        func snapshot<V: View>(_ root: V, size: CGSize, name: String) throws {
            let view = NSHostingView(rootView: root.preferredColorScheme(.dark))
            view.frame = CGRect(origin: .zero, size: size)
            let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = view
            window.layoutIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
            window.contentView = nil
        }
        try snapshot(ShortcutSettingsView(manager: manager), size: CGSize(width: 480, height: 650), name: "hypermac-shortcuts-settings")
        let recorder = ShortcutRecorder.shared
        recorder.begin(.screenshot, index: 0, manager: manager)
        recorder.receive(8, flags: [.maskCommand, .maskShift])
        try snapshot(ShortcutRecorderView(recorder: recorder), size: CGSize(width: 400, height: 270), name: "hypermac-shortcuts-conflict")
        recorder.receive(17, flags: [.maskCommand, .maskControl])
        try snapshot(ShortcutRecorderView(recorder: recorder), size: CGSize(width: 400, height: 270), name: "hypermac-shortcuts-valid")
    }
}
