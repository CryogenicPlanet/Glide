# Glide reference

## One search

Type directly to search everything available. A prefix is optional. Results can contain sensitive titles and addresses while sharing the screen.

| Filter | Scope |
|---|---|
| `apps:` | Installed apps. Astra and Codex find ChatGPT, Fable finds Claude, iMessage finds Messages. Chirp or Chirp #123 opens the board or message. |
| `windows:` | Titled windows via Accessibility. Unresponsive apps may be skipped. |
| `arc:` or `chrome:` | Normal windows via Automation. Search titles and URLs. Arc can mirror a tab across windows, so Glide prefers its frontmost copy. If Arc refuses to raise a background window, bring it forward and refresh. |
| `agents:` | T3 Nightly, Claude Code desktop, Codex and Rex sessions. Verify the destination after a deep link opens. |
| `rex:` · `codex:` · `claude:` · `t3:` | Filter by the owning tool, including its live windows. Use a bare prefix to browse or add a query, with or without a space. |
| `neon:` | Only T3 Antigravity sessions. “Orbit in Neon” and “Neon Orbit” also work. An explicit source like `files: neon` overrides this shortcut. |
| `chats:` | Messages metadata and Beeper direct chats. Messages needs Full Disk Access and name resolution needs Contacts. Beeper uses its local desktop index when the optional session API token is absent or the API fails. |
| `email:` | Recent Superhuman threads. Add words to search all supported local inboxes. |
| `files:` | Spotlight names under the home folder, starting at two characters. Glide checks up to 500 candidates and shows up to 60. It skips hidden paths, Library, Documents/Skydive, app bundles and common key extensions. Return reveals the item in Finder. |

Use ⌘L to name an app, conversation or session, ⌘R to reload, ⌘, for source availability and chat settings, and ⌘I for the offline model preview.

## Quick actions

Type `new` to list the commands. Only Return or a click runs one. Glide never forwards the search query as shell arguments or message text.

- `new text file` creates an empty file under `~/Library/Application Support/Glide/Drafts` and opens TextEdit.
- `new chat` offers iMessage and Beeper. Glide attempts the new-message menu action through Accessibility. If it only opens the app, press ⌘N. Choose a recipient yourself.
- `new codex` opens the new-thread link in ChatGPT.
- `new claude` offers a Rex terminal running Claude Code in your home directory or a Claude desktop session. The Rex route requires a running Rex client and a working `claude` command.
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

Launch the signed app with `open -n -g -W Glide.app --args --audit`. Check the modification time of `~/Library/Caches/local.glide.dev/availability.json` to confirm a fresh report. It contains aggregate counts and availability only. The audit checks browser authorization without asking and skips closed browsers. It does not open destinations. Use `open Glide.app --args --request-access` when Glide is closed to request Contacts and open Accessibility or Full Disk Access.

## Superhuman email

Root searches of three or more characters include up to three email results. Select the Email chip or type `email:` for recent mail. Add words to search the local full-text index, including senders, subjects and indexed message text. Glide retrieves up to 50 recent matches per account, excluding spam and trash, then ranks them together. Hover to inspect the full account and sender. Return opens the account-specific thread in Superhuman.

Only synchronized local mail is searchable. Results show the subject and first sender, inbox and date. No body snippets are displayed. Glide reads Superhuman Desktop’s cache in place using read-only SQLite access. It skips unsupported or changing caches and requires an unambiguous primary address. New Superhuman versions may change these formats. Use `swift test --filter MailIndexTests` for synthetic multi-account fixtures.

## Chat ranking

Messages and the local Beeper index measure days with outgoing and incoming activity over 90 days. The Beeper local index joins direct-thread metadata to non-self participant names. It skips exited peers, bots, pending peers and ambiguous rooms. Its deep links target the selected room in Beeper. The optional Beeper API supplies no exchange counts. Its list response may contain previews, which Glide does not decode. The token only goes to the local Beeper endpoint on 127.0.0.1 port 23373. Beeper focus sends only the chat ID. Messages opens an sms: address, which can start a new composer. Verify the recipient. No send action is provided.

## Offline OpenAI preview

Open the offline preview with ⌘I. Choose key file remembers a location in local preferences. Forget file path clears it. This build never opens that file, authenticates or submits requests. Do not paste an OpenAI key into the separate Beeper field.

Main Chat shows a synthetic example unless a Chats search selects 2–8 same-name candidates. Names alone cannot establish identity. Review the candidates independently. The proposed request contains only channel category, days since activity capped at 365, pin/archive flags, and available sent/received day counts. No names, IDs, addresses, message text or search terms. The parser abstains below 0.80 or on unknown. This threshold is provisional.

Aliases uses a fixed tool label and instructions. Select a supported agent first. The example defaults to Codex. Suggestions are data only. The unsigned request builder and parsers are tested with synthetic responses. No live transport, automatic alias changes or cloud decisions are enabled.
