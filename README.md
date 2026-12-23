# Glide

![Not for you. For Skydive. The Glide and Skydive icons side by side in an evening sky.](site/public/og.png)

**Glide is a companion app for Skydive, the OpenAI agent that uses your Mac for you.** It isn't really meant for people. Skydive presses **⌃⌥G**, types a name, and lands on the right window, tab, chat, email, file, app, or coding session, instead of looking around the screen for it.

Your part is to install it, choose what it can search, and [tell Skydive it's there](#tell-skydive-about-it). Search runs on your Mac and works without an API key.

Glide is an independent project. OpenAI didn't make it and doesn't endorse it. Skydive, ChatGPT, and the Skydive logo belong to OpenAI. New to Skydive? [Read OpenAI's introduction](https://openai.com/index/meet-skydive/).

<p align="center"><img src="docs/search.png" width="420" alt="Glide search for T3 with a live window, a running session, the app and an older result"></p>

## Install on macOS

**[Download Glide.dmg](https://github.com/CryogenicPlanet/Glide/releases/latest/download/Glide.dmg)** · macOS 14 or later · Apple silicon and Intel · [Release notes and checksum](https://github.com/CryogenicPlanet/Glide/releases/latest)

**Glide 0.1.0 is not notarized by Apple.** macOS may block the first launch. Only proceed if you trust this release. You don’t need Xcode, an Apple Developer account or a Glide login to use the download.

1. Open the DMG and drag **Glide** into **Applications**. Eject the disk image.
2. Open **Applications → Glide**. If macOS can’t verify the developer, review [Apple’s guidance](https://support.apple.com/en-us/102445). If you choose to continue, go to **System Settings → Privacy & Security → Open Anyway** and confirm.
3. Press **Control–Option–G**, type `Finder`, and press Return. Glide lives in the menu bar and stays out of the Dock.

The search panel works without granting every permission. Open **⌘, → Sources** to enable optional integrations.

## Tell Skydive about it

In the ChatGPT app, open Skydive settings and select **Edit** next to **Custom instructions**. Then paste this in.

```text
Glide is installed on this Mac. Use it whenever you need to get to a window, tab, chat, email, file, app, or coding session, instead of looking around for it.

1. Press Control-Option-G to open Glide.
2. Type a few letters of the name. To search one place, start with windows:, chrome:, arc:, chats:, email:, files:, codex:, or claude:.
3. Read the highlighted result. The word on its right says what Return will do.
4. Press Return. If a different result is the right one, move to it with the arrow keys first.

Before you type into a chat or an email, check that the right one is open.
```

Skydive watches your screen, so it can see every name, subject line, and file path that Glide shows. Turn on only the sources you want it to reach.

## Install from source

You’ll need **macOS 14 or later**, **Xcode with Swift 6.2 or later**, and an **Apple Development** signing identity. There are no third-party Swift packages. The installer builds and signs Glide on your Mac.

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
| `email: budget` | Superhuman threads across locally cached inboxes. Use `email:` alone for recent mail. |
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
| ⌘Q | Quit while keyboard search is open |

Click the menu bar icon or press ⌃⌥G to type. Glide takes keyboard focus while the panel is open.

## Enable the sources you want

Start with app search. Open **Settings → Sources** to see which integrations are available. Choose **Grant…** only for sources you want, then **Recheck sources**. macOS may ask you to quit and reopen Glide. When you need to select the app in System Settings, choose the copy you run, usually `/Applications/Glide.app`.

| Source | What it uses |
| --- | --- |
| Windows | Accessibility to list and raise windows. Some apps may skip or time out. |
| Arc and Chrome | Automation for each running browser. Open the browser before checking. |
| Messages | Full Disk Access to read local conversation metadata. This is a broad macOS permission. Contacts is optional for resolving names. |
| Beeper | The local desktop index, or an optional session-only token for Beeper’s local API |
| Coding sessions | Local indexes and installed tools. Some integrations expect specific app names and database versions, including T3 Code Nightly. |
| Email | Superhuman Desktop’s local cache. Sign in and let Superhuman sync first. |
| Files | Spotlight in your home folder, starting at two characters |

## Tune the order

Open **Ranking** during a search to see the selected result’s position and score. Adjust source boosts, recency, usage and activity. Changes apply immediately and persist locally. Reset one control or choose **Reset all**. Once you move with the arrows, Glide keeps your selection as slower results arrive.

<p align="center"><img src="docs/ranking.png" width="440" alt="Ranking editor with a focused T3 window score and source weight controls"></p>

## Privacy and limitations

Search results can show names, email subjects, addresses, file paths, window titles and tab URLs. Take care when sharing your screen. Glide stores aliases, preferences and a short history of hashed destination IDs and timestamps locally. The optional model preview is offline. The Beeper API uses a loopback connection. Opening a web link or another app can contact that service.

Integrations can break when third-party apps change their local data formats or deep links. A successful launch doesn’t guarantee the intended conversation opened. Glide doesn’t send messages. Screenshots above use synthetic results.

## Update or remove

**DMG installs** — Quit Glide with ⌘Q while the panel is open. Download the latest DMG and drag Glide into Applications, replacing the previous copy. Ad hoc builds may require fresh permission grants after updates.

**Source installs** — Close the panel and run the following in your original checkout. The source build and DMG use separate app identities, preferences and permission records. Run one copy at a time so the global shortcut is available.

```sh
git pull --ff-only
./dev
```

The updater checks that the old and new signing requirements are compatible before replacing the bundle contents. A restart clears any temporary Beeper token. If the signing check fails, confirm you’re using the original identity. [Apple explains how macOS recognizes an updated app](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

To uninstall, quit Glide, remove it from Login Items if you added it, and move `Glide.app` to the Trash. Drafts created by `new text file` stay in `~/Library/Application Support/Glide/Drafts`.

## Development

```sh
swift test --disable-sandbox
node Tests/tabs.cjs
./dev --build
```

Node.js is only needed for the browser fixtures. `./dev --build` checks a temporary signed bundle without installing or launching it. The Swift tests and browser fixtures use synthetic records.

See the [reference](docs/reference.md) for ranking rules, integration details, the local access audit and the offline request preview.


### Packaging

Run `Tools/release-dmg 0.1.0 1 --unnotarized` to create a universal image and SHA-256 checksum in `.build/dist`. This builds a separate release bundle and leaves your development app running. For a notarized release, set `GLIDE_DEVELOPER_ID` to a Developer ID Application signing identity and `GLIDE_NOTARY_PROFILE` to a configured notarytool keychain profile, then omit `--unnotarized`.
