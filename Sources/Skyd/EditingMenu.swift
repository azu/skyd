import AppKit

// The status item menu cannot dispatch key equivalents to the field editor.
@MainActor func editingMenu() -> NSMenu {
    let main = NSMenu()
    main.addItem(withTitle: "Skyd", action: nil, keyEquivalent: "").submenu = NSMenu(title: "Skyd")
    let edit = NSMenu(title: localized("編集"))
    edit.addItem(withTitle: localized("取り消す"), action: Selector(("undo:")), keyEquivalent: "z")
    edit.addItem(withTitle: localized("やり直す"), action: Selector(("redo:")), keyEquivalent: "z")
        .keyEquivalentModifierMask = [.command, .shift]
    edit.addItem(.separator())
    edit.addItem(withTitle: localized("カット"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: localized("コピー"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: localized("ペースト"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: localized("すべてを選択"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    main.addItem(withTitle: edit.title, action: nil, keyEquivalent: "").submenu = edit
    return main
}
