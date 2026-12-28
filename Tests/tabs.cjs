const { readFileSync } = require('node:fs')
const vm = require('node:vm')
const assert = require('node:assert/strict')
const script = new vm.Script(readFileSync('Tabs.js', 'utf8') + ';run([bundle])')

function fixture(arc, bundle = arc ? 'company.thebrowser.Browser' : 'com.google.Chrome') {
  const windows = []
  let activated = false
  function window(id, ...ids) {
    const tabs = ids.map(key => ({
      id: () => key, title: () => 'Same title', url: () => 'https://example.org/' + key,
      select() { assert(arc); w.activeTab = this }
    }))
    for (const field of ['id', 'title', 'url']) tabs[field] = () => tabs.map(t => t[field]())
    const w = {
      id: () => id, mode: () => 'normal', tabs, activeTab: tabs[0],
      set activeTabIndex(i) { assert(!arc); this.activeTab = tabs[i - 1] },
      set index(i) {
        assert.equal(i, 1)
        windows.splice(windows.indexOf(this), 1)
        windows.unshift(this)
      }
    }
    windows.push(w)
    return w
  }
  const first = window('front', 1)
  windows.push({ id: () => 'private', mode: () => 'incognito', get tabs() { assert.fail('private tabs accessed') } })
  const back = window('back', 2, 3)
  const browser = { windows, running: () => true, activate() { activated = true } }
  function run(target, input = JSON.stringify(target)) {
    const $ = {
      NSFileHandle: { fileHandleWithStandardInput: {} },
      NSString: { alloc: { initWithDataEncoding: () => input } }
    }
    return script.runInNewContext({ bundle, Application: () => browser, $, ObjC: { import() {}, unwrap: x => x } })
  }
  return { run, first, back, windows, activated: () => activated }
}

for (const bundle of ['company.thebrowser.Browser', 'company.thebrowser.Browser.mod', 'com.google.Chrome',
                      'com.brave.Browser', 'com.microsoft.edgemac', 'com.vivaldi.Vivaldi', 'org.chromium.Chromium']) {
  const arc = bundle.startsWith('company.thebrowser.')
  const f = fixture(arc, bundle)
  const rows = JSON.parse(f.run(null))
  assert.deepEqual(rows.map(r => [r.number, r.position]), [[1,1],[3,1],[3,2]])
  const target = rows[2]
  assert.equal(f.run(target), 'ok')
  assert.equal(f.activated(), true)
  assert.equal(f.windows[0], f.back)
  assert.equal(f.back.activeTab.id(), 3)
  for (const field of ['id', 'win', 'url', 'title']) {
    const changed = fixture(arc)
    assert.equal(changed.run({ ...target, [field]: 'different' }), 'changed')
    assert.equal(changed.activated(), false)
  }
  const closed = fixture(arc)
  const moved = closed.back.tabs.pop()
  assert.equal(closed.run(target), 'changed')
  closed.first.tabs.push(moved)
  assert.equal(closed.run(target), 'changed')
  assert.equal(closed.activated(), false)
  const reordered = fixture(arc)
  reordered.back.tabs.reverse()
  assert.equal(reordered.run(target), 'ok')
  assert.equal(reordered.back.activeTab.id(), 3)
  const torn = fixture(arc)
  torn.back.tabs.url = () => []
  assert.equal(torn.run(null), 'changed')
  assert.equal(torn.run(null, '{invalid'), 'decode')
  for (const [number, code] of [[-1743,'denied'],[-1712,'timeout'],[-1700,'script'],[-1728,'changed']]) {
    torn.first.mode = () => { throw Object.assign(Error('sensitive fixture'), { errorNumber: number }) }
    assert.equal(torn.run(null), code)
  }
}

const shared = fixture(true)
shared.back.tabs.push(shared.first.tabs[0])
assert.equal(JSON.parse(shared.run(null)).length, 3)
const blocked = fixture(true)
const second = JSON.parse(blocked.run(null))[2]
Object.defineProperty(blocked.back, 'index', { set() { throw { errorNumber: -10000 } } })
assert.equal(blocked.run(second), 'background')
assert.equal(blocked.back.activeTab.id(), 2)
assert.equal(blocked.activated(), false)
