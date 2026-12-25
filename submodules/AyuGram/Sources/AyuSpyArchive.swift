import Foundation

/// One message saved before it was deleted from the account.
public struct AyuArchivedMessage: Codable, Equatable {
    public let peerId: Int64
    public let peerName: String
    public let messageId: Int32
    public let authorName: String
    public let text: String
    public let timestamp: Int32
    public let archivedAt: Int32

    public init(peerId: Int64, peerName: String, messageId: Int32, authorName: String, text: String, timestamp: Int32, archivedAt: Int32) {
        self.peerId = peerId
        self.peerName = peerName
        self.messageId = messageId
        self.authorName = authorName
        self.text = text
        self.timestamp = timestamp
        self.archivedAt = archivedAt
    }
}

/// Spy archive: persists deleted messages to `Application Support/AyuGram/archive.json`.
public final class AyuSpyArchive {
    public static let shared = AyuSpyArchive()
    public static let changedNotification = Notification.Name("AyuGram.SpyArchiveChanged")

    private let queue = DispatchQueue(label: "ayugram.spy.archive")
    private var items: [AyuArchivedMessage] = []
    private let fileURL: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("AyuGram", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        self.fileURL = directory.appendingPathComponent("archive.json")
        self.load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: self.fileURL) else {
            return
        }
        if let decoded = try? JSONDecoder().decode([AyuArchivedMessage].self, from: data) {
            self.items = decoded
        }
    }

    private func saveLocked() {
        guard let data = try? JSONEncoder().encode(self.items) else {
            return
        }
        try? data.write(to: self.fileURL, options: .atomic)
    }

    private func cleanupLocked() -> Bool {
        let days = AyuSettings.shared.autoCleanDays
        guard days > 0 else {
            return false
        }
        let cutoff = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970) - Int32(clamping: days * 86400)
        let before = self.items.count
        self.items.removeAll { $0.archivedAt < cutoff }
        if self.items.count != before {
            self.saveLocked()
            return true
        }
        return false
    }

    /// Appends archived messages. Safe to call from any thread; disk IO happens on a private queue.
    public func append(_ messages: [AyuArchivedMessage]) {
        guard !messages.isEmpty else {
            return
        }
        self.queue.async {
            let _ = self.cleanupLocked()
            self.items.append(contentsOf: messages)
            self.saveLocked()
            NotificationCenter.default.post(name: AyuSpyArchive.changedNotification, object: nil)
        }
    }

    /// Returns all archived messages (after applying the auto-clean policy).
    public func snapshot() -> [AyuArchivedMessage] {
        return self.queue.sync {
            let _ = self.cleanupLocked()
            return self.items
        }
    }

    public func clear() {
        self.queue.async {
            self.items.removeAll()
            self.saveLocked()
            NotificationCenter.default.post(name: AyuSpyArchive.changedNotification, object: nil)
        }
    }
}
