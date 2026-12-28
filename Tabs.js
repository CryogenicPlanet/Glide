// JavaScript for Automation. Only fixed failure codes cross the process boundary.
function run(argv) {
  try {
    ObjC.import('Foundation')
    const payload = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile
    const text = ObjC.unwrap($.NSString.alloc.initWithDataEncoding(payload, $.NSUTF8StringEncoding))
    let target
    try { target = JSON.parse(text) } catch (_) { return 'decode' }
    const browser = Application(argv[0])
    if (!browser.running()) return 'closed'
    const arc = argv[0] === 'company.thebrowser.Browser' || argv[0] === 'company.thebrowser.Browser.mod'
    return lookup(browser, arc, target)
  } catch (error) {
    switch (error.errorNumber) {
      case -1743: case -1744: return 'denied'
      case -1712: return 'timeout'
      case -1728: case -1719: return 'changed'
      case -600: return 'closed'
      default: return 'script'
    }
  }
}

function lookup(browser, arc, target) {
  const rows = []
  const shared = new Set()
  // Arc's windows() returns references that fail with -1700. Use indexed
  // specifiers and recheck identity because their order can change mid-read.
  const count = browser.windows.length
  for (let i = 0; i < count; i++) {
    const w = browser.windows[i]
    const win = String(w.id())
    if (target && target.win !== win) continue
    if (w.mode() !== 'normal') continue
    const ids = w.tabs.id().map(String)
    if (target) {
      const index = ids.indexOf(target.id)
      if (index < 0) return 'changed'
      const tab = w.tabs[index]
      if (tab.url() !== target.url || (tab.title() || '') !== target.title ||
          String(tab.id()) !== target.id || String(w.id()) !== win) return 'changed'
      // Some Arc versions expose a writable index but reject every set.
      // Raise before selecting so a failed raise never changes a hidden tab.
      if (arc && i !== 0) {
        try { w.index = 1 } catch (error) {
          if (error.errorNumber === -10000) return 'background'
          throw error
        }
        const raised = browser.windows[0]
        if (String(raised.id()) !== win || raised.mode() !== 'normal') return 'changed'
        const current = raised.tabs[index]
        if (String(current.id()) !== target.id || current.url() !== target.url ||
            (current.title() || '') !== target.title) return 'changed'
        current.select()
      } else if (arc) tab.select()
      else w.activeTabIndex = index + 1
      if (!arc && String(w.id()) === win && i !== 0) w.index = 1
      const front = browser.windows[0]
      if (String(front.id()) !== win || String(front.activeTab.id()) !== target.id) return 'changed'
      browser.activate()
      return 'ok'
    }
    const titles = w.tabs.title()
    const urls = w.tabs.url()
    if (titles.length !== ids.length || urls.length !== ids.length ||
        JSON.stringify(ids) !== JSON.stringify(w.tabs.id().map(String)) ||
        String(w.id()) !== win) return 'changed'
    ids.forEach((id, j) => {
      // Arc mirrors a space in multiple windows with identical tab IDs.
      // Keep its frontmost copy, preserving distinct tabs with the same title.
      if (!urls[j] || (arc && shared.has(id))) return
      if (arc) shared.add(id)
      rows.push({win, id, title: titles[j] || '', url: urls[j], number: i+1, position: j+1})
    })
  }
  if (target || browser.windows.length !== count) return 'changed'
  return JSON.stringify(rows)
}
