import AppKit

@MainActor func menu() -> NSMenu {
  let bar = NSMenu()
  for (name, items) in [
    ("Glide", [("Quit Glide", "terminate:", "q")]),
    (
      "Edit",
      [
        ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
        ("Select All", "selectAll:", "a"),
      ]
    ),
  ] {
    let menu = NSMenu(title: name)
    for (title, action, key) in items {
      menu.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
    }
    let root = NSMenuItem()
    bar.addItem(root)
    root.submenu = menu
  }
  return bar
}
