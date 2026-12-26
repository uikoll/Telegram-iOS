import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import AyuGram

private final class AyuGramSettingsControllerArguments {
    let updateHideReadReceipts: (Bool) -> Void
    let updateHideOnlineStatus: (Bool) -> Void
    let updateHideTyping: (Bool) -> Void
    let updateSaveDeletedMessages: (Bool) -> Void
    let cycleAutoCleanDays: () -> Void
    let openSpy: () -> Void

    init(
        updateHideReadReceipts: @escaping (Bool) -> Void,
        updateHideOnlineStatus: @escaping (Bool) -> Void,
        updateHideTyping: @escaping (Bool) -> Void,
        updateSaveDeletedMessages: @escaping (Bool) -> Void,
        cycleAutoCleanDays: @escaping () -> Void,
        openSpy: @escaping () -> Void
    ) {
        self.updateHideReadReceipts = updateHideReadReceipts
        self.updateHideOnlineStatus = updateHideOnlineStatus
        self.updateHideTyping = updateHideTyping
        self.updateSaveDeletedMessages = updateSaveDeletedMessages
        self.cycleAutoCleanDays = cycleAutoCleanDays
        self.openSpy = openSpy
    }
}

private enum AyuGramSettingsSection: Int32 {
    case ghost
    case spy
}

private enum AyuGramSettingsEntry: ItemListNodeEntry {
    case ghostHeader
    case ghostReadReceipts(Bool)
    case ghostOnlineStatus(Bool)
    case ghostTyping(Bool)
    case ghostFooter

    case spyHeader
    case spySaveDeleted(Bool)
    case spyAutoCleanLabel(String)
    case spyArchive(Int)
    case spyFooter

    var section: ItemListSectionId {
        switch self {
        case .ghostHeader, .ghostReadReceipts, .ghostOnlineStatus, .ghostTyping, .ghostFooter:
            return AyuGramSettingsSection.ghost.rawValue
        case .spyHeader, .spySaveDeleted, .spyAutoCleanLabel, .spyArchive, .spyFooter:
            return AyuGramSettingsSection.spy.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case .ghostHeader:
            return 0
        case .ghostReadReceipts:
            return 1
        case .ghostOnlineStatus:
            return 2
        case .ghostTyping:
            return 3
        case .ghostFooter:
            return 4
        case .spyHeader:
            return 5
        case .spySaveDeleted:
            return 6
        case .spyAutoCleanLabel:
            return 7
        case .spyArchive:
            return 8
        case .spyFooter:
            return 9
        }
    }

    static func <(lhs: AyuGramSettingsEntry, rhs: AyuGramSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuGramSettingsControllerArguments
        switch self {
        case .ghostHeader:
            return ItemListSectionHeaderItem(presentationData: presentationData, text: "Призрак", sectionId: self.section)
        case let .ghostReadReceipts(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Скрывать прочтение", value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateHideReadReceipts(value)
            })
        case let .ghostOnlineStatus(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Скрывать статус «в сети»", value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateHideOnlineStatus(value)
            })
        case let .ghostTyping(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Скрывать набор текста", value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateHideTyping(value)
            })
        case .ghostFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Сообщения читаются локально: отправитель не видит прочтение, ваш статус и набор текста не уходят на сервер."), sectionId: self.section)
        case .spyHeader:
            return ItemListSectionHeaderItem(presentationData: presentationData, text: "Шпион", sectionId: self.section)
        case let .spySaveDeleted(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Сохранять удалённые сообщения", value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateSaveDeletedMessages(value)
            })
        case let .spyAutoCleanLabel(value):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: "Автоочистка удалённых", label: value, sectionId: self.section, style: .blocks, action: {
                arguments.cycleAutoCleanDays()
            })
        case let .spyArchive(count):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: "Сохранённые удалённые", label: count == 0 ? "" : "\(count)", sectionId: self.section, style: .blocks, action: {
                arguments.openSpy()
            })
        case .spyFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Удалённые сообщения сохраняются в архиве AyuGram. Автоочистка удаляет записи старше выбранного срока («Выкл.» — хранить бессрочно)."), sectionId: self.section)
        }
    }
}

private func ayuGramSettingsControllerEntries(presentationData: PresentationData) -> [AyuGramSettingsEntry] {
    let settings = AyuSettings.shared
    let days = settings.autoCleanDays
    let autoCleanLabel: String
    if days <= 0 {
        autoCleanLabel = "Выкл."
    } else {
        autoCleanLabel = "\(days) дн."
    }

    var entries: [AyuGramSettingsEntry] = []
    entries.append(.ghostHeader)
    entries.append(.ghostReadReceipts(settings.hideReadReceipts))
    entries.append(.ghostOnlineStatus(settings.hideOnlineStatus))
    entries.append(.ghostTyping(settings.hideTyping))
    entries.append(.ghostFooter)
    entries.append(.spyHeader)
    entries.append(.spySaveDeleted(settings.saveDeletedMessages))
    entries.append(.spyAutoCleanLabel(autoCleanLabel))
    entries.append(.spyArchive(AyuSpyArchive.shared.snapshot().count))
    entries.append(.spyFooter)
    return entries
}

// Subscribe for the lifetime of the list. Never block the archive writer on
// the main queue: refreshing the list reads a synchronous snapshot.
func ayuGramArchiveUpdates() -> Signal<Void, NoError> {
    return Signal { subscriber in
        let center = NotificationCenter.default
        let observers = [AyuSettings.changedNotification, AyuSpyArchive.changedNotification].map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { _ in
                subscriber.putNext(())
            }
        }
        subscriber.putNext(())
        return ActionDisposable {
            for observer in observers {
                center.removeObserver(observer)
            }
        }
    }
    |> deliverOnMainQueue
}

public func ayuGramSettingsController(context: AccountContext) -> ViewController {
    var pushSpyImpl: (() -> Void)?
    let arguments = AyuGramSettingsControllerArguments(
        updateHideReadReceipts: { value in
            AyuSettings.shared.hideReadReceipts = value
        },
        updateHideOnlineStatus: { value in
            AyuSettings.shared.hideOnlineStatus = value
        },
        updateHideTyping: { value in
            AyuSettings.shared.hideTyping = value
        },
        updateSaveDeletedMessages: { value in
            AyuSettings.shared.saveDeletedMessages = value
        },
        cycleAutoCleanDays: {
            let options = [0, 1, 3, 7, 30]
            let current = AyuSettings.shared.autoCleanDays
            let next = options.first(where: { $0 > current }) ?? options[0]
            AyuSettings.shared.autoCleanDays = next
        },
        openSpy: {
            pushSpyImpl?()
        }
    )

    let signal = combineLatest(queue: .mainQueue(),
        context.sharedContext.presentationData,
        ayuGramArchiveUpdates()
    )
    |> deliverOnMainQueue
    |> map { presentationData, _ -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var presentationData = presentationData
        let updatedTheme = presentationData.theme.withModalBlocksBackground()
        presentationData = presentationData.withUpdated(theme: updatedTheme)

        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text("AyuGram"), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: ayuGramSettingsControllerEntries(presentationData: presentationData), style: .blocks, animateChanges: true)

        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    controller.navigationPresentation = .modal
    pushSpyImpl = { [weak controller] in
        guard let controller = controller else {
            return
        }
        controller.push(ayuGramSpyController(context: context))
    }
    return controller
}
