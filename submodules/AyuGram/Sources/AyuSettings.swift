import Foundation

/// AyuGram mod settings. Stored in the app's standard UserDefaults so the
/// values survive restarts and are visible to every Telegram-iOS module.
public final class AyuSettings {
    public static let shared = AyuSettings()
    public static let changedNotification = Notification.Name("AyuGram.SettingsChanged")

    private let defaults = UserDefaults.standard
    private let lock = NSLock()

    private enum Keys {
        static let hideReadReceipts = "ayugram.ghost.hideReadReceipts"
        static let hideOnline = "ayugram.ghost.hideOnline"
        static let hideTyping = "ayugram.ghost.hideTyping"
        static let saveDeleted = "ayugram.spy.saveDeleted"
        static let autoCleanDays = "ayugram.spy.autoCleanDays"
    }

    private init() {
    }

    private func boolValue(forKey key: String, defaultValue: Bool) -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let value = self.defaults.object(forKey: key) as? Bool {
            return value
        }
        return defaultValue
    }

    private func setBoolValue(_ value: Bool, forKey key: String) {
        self.lock.lock()
        self.defaults.set(value, forKey: key)
        self.lock.unlock()
        NotificationCenter.default.post(name: AyuSettings.changedNotification, object: nil)
    }

    /// Ghost mode: read chats locally without sending read receipts to the server.
    public var hideReadReceipts: Bool {
        get {
            return self.boolValue(forKey: Keys.hideReadReceipts, defaultValue: false)
        }
        set {
            self.setBoolValue(newValue, forKey: Keys.hideReadReceipts)
        }
    }

    /// Ghost mode: never report ourselves as online.
    public var hideOnlineStatus: Bool {
        get {
            return self.boolValue(forKey: Keys.hideOnline, defaultValue: false)
        }
        set {
            self.setBoolValue(newValue, forKey: Keys.hideOnline)
        }
    }

    /// Ghost mode: never send typing / upload activity to chats.
    public var hideTyping: Bool {
        get {
            return self.boolValue(forKey: Keys.hideTyping, defaultValue: false)
        }
        set {
            self.setBoolValue(newValue, forKey: Keys.hideTyping)
        }
    }

    /// Spy: keep a copy of messages that are deleted from chats.
    public var saveDeletedMessages: Bool {
        get {
            return self.boolValue(forKey: Keys.saveDeleted, defaultValue: true)
        }
        set {
            self.setBoolValue(newValue, forKey: Keys.saveDeleted)
        }
    }

    /// Spy: automatically drop archived messages older than this many days. 0 = never.
    public var autoCleanDays: Int {
        get {
            self.lock.lock()
            defer { self.lock.unlock() }
            let value = self.defaults.integer(forKey: Keys.autoCleanDays)
            return max(0, value)
        }
        set {
            self.lock.lock()
            self.defaults.set(max(0, newValue), forKey: Keys.autoCleanDays)
            self.lock.unlock()
            NotificationCenter.default.post(name: AyuSettings.changedNotification, object: nil)
        }
    }
}
