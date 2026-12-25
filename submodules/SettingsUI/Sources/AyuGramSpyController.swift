import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import AccountContext
import AyuGram

private final class AyuGramSpyControllerArguments {
    let clear: () -> Void

    init(clear: @escaping () -> Void) {
        self.clear = clear
    }
}

private enum AyuGramSpyEntry: ItemListNodeEntry {
    case header(Int)
    case empty
    case message(index: Int, value: AyuArchivedMessage)
    case clear

    var section: ItemListSectionId {
        switch self {
        case .header, .empty:
            return 0
        case .message:
            return 1
        case .clear:
            return 2
        }
    }

    var stableId: Int32 {
        switch self {
        case .header:
            return 0
        case .empty:
            return 1
        case let .message(index, _):
            return Int32(100 + index)
        case .clear:
            return 2_000_000
        }
    }

    static func <(lhs: AyuGramSpyEntry, rhs: AyuGramSpyEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuGramSpyControllerArguments
        switch self {
        case let .header(count):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: "Удалённые сообщения (\(count))", sectionId: self.section)
        case .empty:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Пока пусто: удалённые сообщения будут появляться здесь."), sectionId: self.section)
        case let .message(_, value):
            var lines: [String] = []
            var title = value.peerName.isEmpty ? "Чат" : value.peerName
            if !value.authorName.isEmpty && value.authorName != value.peerName {
                title += " — \(value.authorName)"
            }
            lines.append(title)
            if !value.text.isEmpty {
                lines.append(value.text)
            } else {
                lines.append("[медиа]")
            }
            return ItemListTextItem(presentationData: presentationData, text: .plain(lines.joined(separator: "\n")), sectionId: self.section)
        case .clear:
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: "Очистить архив", kind: .destructive, alignment: .center, sectionId: self.section, style: .blocks, action: {
                arguments.clear()
            })
        }
    }
}

private func ayuGramSpyControllerEntries(items: [AyuArchivedMessage]) -> [AyuGramSpyEntry] {
    var entries: [AyuGramSpyEntry] = []
    entries.append(.header(items.count))
    if items.isEmpty {
        entries.append(.empty)
    } else {
        for (index, item) in items.enumerated() {
            entries.append(.message(index: index, value: item))
        }
        entries.append(.clear)
    }
    return entries
}

public func ayuGramSpyController(context: AccountContext) -> ViewController {
    let statePromise = ValuePromise<[AyuArchivedMessage]>(AyuSpyArchive.shared.snapshot(), ignoreRepeated: false)
    _ = NotificationCenter.default.addObserver(forName: AyuSpyArchive.changedNotification, object: nil, queue: .main) { _ in
        statePromise.set(AyuSpyArchive.shared.snapshot())
    }
    _ = NotificationCenter.default.addObserver(forName: AyuSettings.changedNotification, object: nil, queue: .main) { _ in
        statePromise.set(AyuSpyArchive.shared.snapshot())
    }

    let arguments = AyuGramSpyControllerArguments(clear: {
        AyuSpyArchive.shared.clear()
    })

    let signal = combineLatest(queue: .mainQueue(),
        context.sharedContext.presentationData,
        statePromise.get()
    )
    |> deliverOnMainQueue
    |> map { presentationData, items -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var presentationData = presentationData
        let updatedTheme = presentationData.theme.withModalBlocksBackground()
        presentationData = presentationData.withUpdated(theme: updatedTheme)

        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text("Удалённые"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: ayuGramSpyControllerEntries(items: items), style: .blocks, animateChanges: true)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    controller.navigationPresentation = .modal
    return controller
}
