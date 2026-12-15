<p align="center"><img src="docs/icon.png" width="80" alt="Glide"></p>

# Glide

Press **⌃⌥G** to find a browser tab, window, conversation, coding session, app or file on your Mac. Type a few letters, check the highlighted destination, and press **Return**.

Glide lives in the menu bar. Search runs locally and works without an API key.

<p align="center"><img src="docs/search.png" width="420" alt="Glide search for T3 with a live window, a running session, the app and an older result"></p>

## Install from source

You’ll need **macOS 14 or later**, **Xcode with Swift 6.2 or later**, and an **Apple Development** signing identity. There are no third-party Swift packages. The installer builds and signs Glide on your Mac. This repository doesn’t provide a notarized download.

1. Open Xcode once to finish setup. Run `swift --version` in Terminal to check the active toolchain.
2. Run `security find-identity -v -p codesigning`. If you don’t see an Apple Development identity, open **Xcode → Settings → Accounts**, sign in, select your team, then choose **Manage Certificates → + → Apple Development**. See [Apple’s signing guide](https://developer.apple.com/documentation/xcode/sharing-your-teams-signing-certificates).
3. Clone into a directory you plan to keep. Run the following in Terminal.

```sh
git clone https://github.com/CryogenicPlanet/Glide.git
cd Glide
./dev
```

If you have multiple Apple Development identities, select one by copying its 40-character fingerprint from the command in step 2. Run `export GLIDE_SIGN_IDENTITY="YOUR_CERTIFICATE_SHA1"` before `./dev`. Use the same identity for updates.

Glide starts in the background from **Glide.app inside the checkout**. Look for the menu bar icon, then press **Control–Option–G**, type `Finder`, and press Return. To launch it again after quitting or restarting your Mac, run `open -g ./Glide.app --args --background` from this directory.

## Try a search

| Type | What to expect |
| --- | --- |
| `design` | One ranked list across available sources |
| `arc: docs` or `chrome: docs` | Tabs matching a title or URL |
| `windows: notes` | Open windows with matching titles |
| `chats: alex` | Direct conversations in Messages and Beeper |
| `t3:`, `codex:`, `claude:`, `rex:` | Sessions and windows for one tool |
| `neon:` | Antigravity sessions in T3 Code |
| `files: proposal` | Spotlight filename matches to reveal in Finder |
| `new` | Shortcuts to create a text file, start a chat or open a coding session |

Click a chip to change scope without retyping. Choose **All** to clear the filter. A result’s label tells you whether Return will raise a window, jump to a session, switch tabs or open an app. Check the destination after jumping, especially before composing a message.

| Shortcut | Action |
| --- | --- |
| ⌃⌥G | Open keyboard search |
| ↑ / ↓ · Return | Select and open a result |
| ⌘L | Set or clear an alias for an app, chat or session |
| ⌘, | Open settings, then ⌘1 for Sources or ⌘2 for Ranking |
| ⌘R | Refresh sources |
| Esc | Go back or dismiss search |
| ⌃⌥⇧G | Open the pointer-only keypad, also available from the menu bar icon |
| ⌘Q | Quit while keyboard search is open |

Keyboard mode takes keyboard focus. Pointer mode lets you click letters while another app keeps keyboard focus. Opening a destination intentionally switches to it.

## Enable the sources you want

Start with app search. Open **Settings → Sources** to see which integrations are available. Choose **Grant…** only for sources you want, then **Recheck sources**. macOS may ask you to quit and reopen Glide. When you need to select the app in System Settings, choose the `Glide.app` inside this checkout.

| Source | What it uses |
| --- | --- |
| Windows | Accessibility to list and raise windows. Some apps may skip or time out. |
| Arc and Chrome | Automation for each running browser. Open the browser before checking. |
| Messages | Full Disk Access to read local conversation metadata. This is a broad macOS permission. Contacts is optional for resolving names. |
| Beeper | The local desktop index, or an optional session-only token for Beeper’s local API |
| Coding sessions | Local indexes and installed tools. Some integrations expect specific app names and database versions, including T3 Code Nightly. |
| Files | Spotlight in your home folder, starting at two characters |

## Tune the order

Open **Ranking** during a search to see the selected result’s position and score. Adjust source boosts, recency, usage and activity. Changes apply immediately and persist locally. Reset one control or choose **Reset all**. Once you move with the arrows, Glide keeps your selection as slower results arrive.

<p align="center"><img src="docs/ranking.png" width="440" alt="Ranking editor with a focused T3 window score and source weight controls"></p>

## Privacy and limitations

Search results can show names, addresses, file paths, window titles and tab URLs. Take care when sharing your screen. Glide stores aliases, preferences and a short history of hashed destination IDs and timestamps locally. The optional model preview is offline. The Beeper API uses a loopback connection. Opening a web link or another app can contact that service.

Integrations can break when third-party apps change their local data formats or deep links. A successful launch doesn’t guarantee the intended conversation opened. Glide doesn’t send messages. Screenshots above use synthetic results.

## Update or remove

Close the search panel and run these commands in the original checkout.

```sh
git pull --ff-only
./dev
```

The updater checks that the old and new signing requirements are compatible before replacing the bundle contents. A restart clears any temporary Beeper token. If the signing check fails, confirm you’re using the original identity. [Apple explains how macOS recognizes an updated app](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

To uninstall, quit Glide, remove it from Login Items if you added it, and move the checkout’s `Glide.app` to the Trash. Drafts created by `new text file` stay in `~/Library/Application Support/Glide/Drafts`.

## Development

```sh
swift test --disable-sandbox
node Tests/tabs.cjs
./dev --build
```

Node.js is only needed for the browser fixtures. `./dev --build` checks a temporary signed bundle without installing or launching it. The Swift tests and browser fixtures use synthetic records.

See the [reference](docs/reference.md) for ranking rules, integration details, the local access audit and the offline request preview.
