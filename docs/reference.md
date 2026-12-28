# Glide reference

## Configuration

Glide checks `~/.config/glide/config.json` when the panel opens. See the [example file](../README.md#configure-it). With no file, Glide uses Arc and Chrome and enables every other source. With a file, `{}` enables apps, windows and files. Set `windows` or `files` to `false` to disable them. Apps are always available.

- `browsers` takes an array of bundle identifiers from the table below. Each browser gets its own chip, prefix and Automation permission. Leave Safari, Firefox and other unsupported browsers out. Their titled windows are searchable with `windows:` when enabled.
- `email` accepts `"superhuman"`. Omit the key to disable it.
- `chats` takes an array containing `"messages"`, `"beeper"` or both.
- `agents` takes an array of `"codex"`, `"claude"`, `"t3"` and `"rex"` in any combination. T3 includes Neon.
- `aliases` takes an array of objects with `name`, `open` and an optional `with`. An exact name wins in search and under `apps:`, regardless of case. Names must be unique and cannot shadow any prefix, even a disabled one.

| Browser | Bundle identifier | Prefix |
|---|---|---|
| Arc | `company.thebrowser.Browser` | `arc:` |
| ArcMod | `company.thebrowser.Browser.mod` | `arcmod:` |
| Chrome | `com.google.Chrome` | `chrome:` |
| Brave | `com.brave.Browser` | `brave:` |
| Edge | `com.microsoft.edgemac` | `edge:` |
| Vivaldi | `com.vivaldi.Vivaldi` | `vivaldi:` |
| Chromium | `org.chromium.Chromium` | `chromium:` |

For `open`, use an HTTPS URL, a bundle identifier or a path to an existing `.app` starting with `/` or `~/`. Glide rejects shell commands and other URL schemes. For `with`, put `{}` after the fixed host in an HTTPS URL. For example, `"with": "https://example.org/pull/{}"` turns `pr 412` into `https://example.org/pull/412` for an alias named `pr`. Glide percent-encodes the argument and shows the destination on the row. Hover to read a long address.

Run `Glide.app/Contents/MacOS/Glide --check-config [path]` to validate the default file or a specified file without prompting or opening the panel. The JSON report includes `ok`, `path`, `problems`, `aliases` (each with `name` and `opens`) and `permissions`. Exit codes are 0 for valid, 1 for invalid and 2 for missing. Fix the first problem and check again. Unknown keys or values and missing alias apps invalidate the whole file. The panel shows the problem and keeps the last valid file from this session. Until one is available, an invalid file enables only apps and windows.

## One search

Type directly to search everything available. A prefix is optional. Results can contain sensitive titles and addresses while sharing the screen.

| Filter | Scope |
|---|---|
| `apps:` | Installed apps. Astra and Codex find ChatGPT, Fable finds Claude, iMessage finds Messages. |
| `windows:` | Titled windows via Accessibility. Unresponsive apps may be skipped. |
| Browser prefixes above | Normal windows via Automation. Search titles and URLs. Arc can mirror a tab across windows, so Glide prefers its frontmost copy. If Arc refuses to raise a background window, bring it forward and refresh. |
| `agents:` | T3 Nightly, Claude Code desktop, Codex and Rex sessions. Verify the destination after a deep link opens. |
| `rex:` · `codex:` · `claude:` · `t3:` | Filter by the owning tool, including its live windows. Use a bare prefix to browse or add a query, with or without a space. |
| `neon:` | Only T3 Antigravity sessions. “Orbit in Neon” and “Neon Orbit” also work. An explicit source like `files: neon` overrides this shortcut. |
| `chats:` | Messages metadata and Beeper direct chats. Messages needs Full Disk Access and name resolution needs Contacts. Beeper uses its local desktop index when the optional session API token is absent or the API fails. |
| `email:` | Recent Superhuman threads. Add words to search all supported local inboxes. |
| `files:` | Spotlight names under the home folder, starting at two characters. Glide checks up to 500 candidates and shows up to 60. It skips hidden paths, Library, Documents/Skydive, app bundles and common key extensions. Return reveals the item in Finder. |

Use ⌘L to name an app, conversation or session, ⌘R to reload, ⌘, for source availability and chat settings, and ⌘I for the offline model preview.

## Quick actions

Type `new` to list commands for enabled sources. Only Return or a click runs one. Glide never forwards the search query as shell arguments or message text.

- `new text file` creates an empty file under `~/Library/Application Support/Glide/Drafts` and opens TextEdit.
- `new chat` offers iMessage and Beeper. Glide attempts the new-message menu action through Accessibility. If it only opens the app, press ⌘N. Choose a recipient yourself.
- `new codex` opens the new-thread link in ChatGPT.
- `new claude` offers a Rex terminal running Claude Code in your home directory or a Claude desktop session. The Rex route requires both Rex and Claude enabled, a running Rex client and a working `claude` command.
- `new t3 code` looks for a new-thread menu item. If it only opens T3, press ⌘⇧O outside terminal focus. `new neon` uses this same action. Select Antigravity in T3 if it is not already selected.

Click a source or tool chip to keep the search text and change scope. Select All to clear the scope. Esc returns from an editor or settings, then dismisses search. In Settings, ⌘1 shows Sources and ⌘2 shows Ranking. A permission marked Granted can still have a separate lookup error in the notes. Recheck sources after changing permissions.

## Ranking rules

Open Ranking beside the search field to inspect the selected result’s score and position. The source controls adjust scores by up to 300 points in either direction. Recency, usage and activity range from 0% to 200%. Changes save locally and apply immediately. Each control can return to its default, or use Reset all. This keeps aliases and selection history intact.

A provider query such as `T3` gives the focused T3 window a default 1,100 points, other T3 windows 820, and T3 sessions 535 plus activity, freshness and usage. A mention in another provider’s history is capped at 410 before source adjustments.


1. Exact local aliases and direct commands come first. A prefix narrows the candidates before scoring.
2. Mix sources by match quality. Prefer whole names and word boundaries over incidental substrings, keywords and fuzzy matches. Four or more characters allow short gaps in a title word. Agent search uses the first 180 characters of a task title to avoid matching instructions deep in a prompt.
3. Favor running sessions, recent activity and repeated use. For agent recency use T3 update time, Codex recency time with an update-time fallback, and Claude session file modification time. Rex supplies no session timestamp through its list command. Its selections still count. T3 background child tasks are excluded.
4. Boost direct conversations on WhatsApp and iMessage, then Instagram, then Twitter. Include recent activity, two-way exchange days, pins and archive status. A complete first name has the same name weight as an exact handle. Always verify identity before navigating.
5. Root search limits weak or provider-wide agent matches to three. Explicit filters such as `t3:` show the full list. Files get a much lower weight, with Desktop, Documents and Downloads favored over other folders.
6. Each successful dispatch to a persistent destination adds a local timestamp and hashed key, up to 100 choices. Influence fades over an hour, a day, a week and a month. Chat usage has a lower cap so old habits cannot easily bury a recent conversation. No query, name, address or message text is saved in selection history. A successful dispatch does not verify the resulting view.
7. Arrow selection stays on the same destination as results arrive. Before an arrow selection, the top score controls the default highlight.

## Checking local access

Launch the signed app with `open -n -g -W Glide.app --args --audit`. Check the modification time of `~/Library/Caches/local.glide.dev/availability.json` to confirm a fresh report. It contains aggregate counts and availability only. The audit checks only enabled sources. It checks browser authorization without asking and skips closed browsers. It does not open destinations. Use `open Glide.app --args --request-access` when Glide is closed. It requests Automation for configured running browsers, Contacts and Full Disk Access for Messages, and Accessibility for windows. If Accessibility settings open first, run it again after granting access to reach Full Disk Access.

## Superhuman email

Root searches of three or more characters include up to three email results. Select the Email chip or type `email:` for recent mail. Add words to search the local full-text index, including senders, subjects and indexed message text. Glide retrieves up to 50 recent matches per account, excluding spam and trash, then ranks them together. Hover to inspect the full account and sender. Return opens the account-specific thread in Superhuman.

Only synchronized local mail is searchable. Results show the subject and first sender, inbox and date. No body snippets are displayed. Glide reads Superhuman Desktop’s cache in place using read-only SQLite access. It skips unsupported or changing caches and requires an unambiguous primary address. New Superhuman versions may change these formats. Use `swift test --filter MailIndexTests` for synthetic multi-account fixtures.

## Chat ranking

Messages and the local Beeper index measure days with outgoing and incoming activity over 90 days. The Beeper local index joins direct-thread metadata to non-self participant names. It skips exited peers, bots, pending peers and ambiguous rooms. Its deep links target the selected room in Beeper. The optional Beeper API supplies no exchange counts. Its list response may contain previews, which Glide does not decode. The token only goes to the local Beeper endpoint on 127.0.0.1 port 23373. Beeper focus sends only the chat ID. Messages opens an sms: address, which can start a new composer. Verify the recipient. No send action is provided.

## Offline OpenAI preview

Open the offline preview with ⌘I. Choose key file remembers a location in local preferences. Forget file path clears it. This build never opens that file, authenticates or submits requests. Do not paste an OpenAI key into the separate Beeper field.

Main Chat shows a synthetic example unless a Chats search selects 2–8 same-name candidates. Names alone cannot establish identity. Review the candidates independently. The proposed request contains only channel category, days since activity capped at 365, pin/archive flags, and available sent/received day counts. No names, IDs, addresses, message text or search terms. The parser abstains below 0.80 or on unknown. This threshold is provisional.

Aliases uses a fixed tool label and instructions. Select a supported agent first. The example defaults to Codex. Suggestions are data only. The unsigned request builder and parsers are tested with synthetic responses. No live transport, automatic alias changes or cloud decisions are enabled.
