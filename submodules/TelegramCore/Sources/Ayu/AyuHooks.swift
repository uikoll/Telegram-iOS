import Foundation
import Postbox
import AyuGram

func ayuPeerDisplayName(_ peer: Peer?) -> String {
    guard let peer = peer else {
        return ""
    }
    if let user = peer as? TelegramUser {
        let parts = [user.firstName ?? "", user.lastName ?? ""].filter { !$0.isEmpty }
        if !parts.isEmpty {
            return parts.joined(separator: " ")
        }
        if let username = user.username {
            return "@\(username)"
        }
        return ""
    }
    if let channel = peer as? TelegramChannel {
        return channel.title
    }
    if let group = peer as? TelegramGroup {
        return group.title
    }
    if peer is TelegramSecretChat {
        return "Secret Chat"
    }
    return ""
}

/// Spy hook: copies messages into the local archive right before the store removes them.
/// Must be called from inside the Postbox transaction, while `transaction.getMessage` still
/// returns the messages that are about to be deleted.
func ayuArchiveDeletedMessages(transaction: Transaction, ids: [MessageId]) {
    guard AyuSettings.shared.saveDeletedMessages, !ids.isEmpty else {
        return
    }
    let now = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
    var archived: [AyuArchivedMessage] = []
    var seen = Set<MessageId>()
    for id in ids {
        if !seen.insert(id).inserted {
            continue
        }
        guard let message = transaction.getMessage(id) else {
            continue
        }
        let text = message.text
        if text.isEmpty && message.media.isEmpty {
            continue
        }
        let peerName = ayuPeerDisplayName(transaction.getPeer(id.peerId))
        let authorName = ayuPeerDisplayName(message.author)
        archived.append(AyuArchivedMessage(
            peerId: id.peerId.toInt64(),
            peerName: peerName,
            messageId: id.id,
            authorName: authorName,
            text: text,
            timestamp: message.timestamp,
            archivedAt: now
        ))
    }
    AyuSpyArchive.shared.append(archived)
}
