# Glide

![Not for you. For Skydive. The Glide and Skydive icons side by side in an evening sky.](site/public/og.png)

**Glide is a companion app for Skydive, the OpenAI agent that uses your Mac for you.** It isn't really meant for people. Skydive presses **⌃⌥G**, types a name, and lands on the right window, tab, chat, email, file, app, or coding session, instead of looking around the screen for it.

Your agent [installs it](#install) and asks what it may search. Then you [tell Skydive it's there](#tell-skydive-about-it). Search runs on your Mac and works without an API key.

Glide is an independent project. OpenAI didn't make it and doesn't endorse it. Skydive, ChatGPT, and the Skydive logo belong to OpenAI. New to Skydive? [Read OpenAI's introduction](https://openai.com/index/meet-skydive/).

<p align="center"><img src="docs/search.png" width="420" alt="Glide search for T3 with a live window, a running session, the app and an older result"></p>

## Install

Paste this into Claude Code, Codex, or any agent that can use your terminal. It installs Glide, asks which apps you use, and sets it up for them.

```text
Install Glide on this Mac and set it up for the apps I use. Glide is a search box that Skydive, the computer-use agent in ChatGPT, uses to jump to a window, tab, chat, email or coding session by name.

1. Read https://github.com/CryogenicPlanet/Glide#configure-it and the configuration reference it links to. They have the config file, the apps Glide supports and how aliases work. Skydive needs macOS 26, so tell me if this Mac has an older version.
2. Run: curl -fsSL https://glide.slop.cryo.wtf/install | bash
   It replaces an older Glide. If Glide is running, ask me to quit it first.
3. Look at which supported apps are installed. Then ask me which ones Glide may search, one question at a time: browser, email, chats, coding agents, and the titles of all open windows and the names of my files. Say that Skydive will see whatever Glide shows. If I use a website that Glide can't search, such as Gmail, leave it out of the config and offer an alias that opens it.
4. Suggest 5 to 10 aliases for places I go often, such as "mail", "calendar", or "pr" with a number for my repository's pull requests. Ask me which to keep. Don't read my messages, email or browsing history to find them.
5. Write ~/.config/glide/config.json. Run "/Applications/Glide.app/Contents/MacOS/Glide" --check-config until it says "ok": true. It reports one problem at a time.
6. Ask me to open the browsers I chose, because macOS asks for permission only for running ones. Then run: open /Applications/Glide.app --args --request-access
   Tell me which permissions to allow and what each one is for. Only I can allow them. If I want Glide after a restart, tell me to add it under System Settings > General > Login Items.
7. Give me a block to paste into Skydive settings in the ChatGPT app, under Custom instructions. It says to press Control-Option-G, type a name, read what Return will do, then press Return, and to check that the right chat or email is open before typing. List my prefixes and aliases in it.
```

Glide needs macOS 14 or later, on Apple silicon or Intel. Skydive needs macOS 26.

The install command downloads the [latest release](https://github.com/CryogenicPlanet/Glide/releases/latest), checks its SHA-256, and puts Glide in Applications. Apple hasn't notarized Glide. The command still works, but macOS blocks the first launch if you download the disk image in a browser instead. Run the command again to update, after you quit Glide.

## Configure it

Save your choices in `~/.config/glide/config.json` and reopen the panel. Without a file, Glide searches Arc, Chrome and all other sources. With a file, apps stay on, windows and files default to on, and everything else is opt-in.

```json
{
  "browsers": ["com.google.Chrome"],
  "email": "superhuman",
  "chats": ["messages", "beeper"],
  "agents": ["codex", "claude", "t3", "rex"],
  "windows": true,
  "files": true,
  "aliases": [
    { "name": "mail", "open": "https://mail.google.com" },
    { "name": "notes", "open": "com.apple.Notes" },
    { "name": "pr", "open": "https://github.com/me/app/pulls", "with": "https://github.com/me/app/pull/{}" }
  ]
}
```

Run `Glide.app/Contents/MacOS/Glide --check-config` to check the file without opening the panel. Type `pr 412` to see the expanded destination before pressing Return. Web aliases open in your default browser. Gmail and other web mail work as aliases, not as `email`. The [configuration reference](docs/reference.md#configuration) lists browser IDs, permissions and validation rules.

## Tell Skydive about it

In the ChatGPT app, open Skydive settings and select **Edit** next to **Custom instructions**. Then paste in what your agent wrote. If you set Glide up yourself, use this and change the prefixes to yours.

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
| Browser tabs | Automation for each running browser. Open the browser before checking. |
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

**Installed with the command:** quit Glide with ⌘Q while the panel is open, then run the command again. Your config stays. macOS may ask for the permissions again after an update.

**Built from source:** Close the panel and run the following in your original checkout. The source build and the release use separate app identities, preferences and permission records. Run one copy at a time so the global shortcut is available.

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

Run `Tools/release-dmg 0.2.0 2 --unnotarized` to create a universal image and SHA-256 checksum in `.build/dist`. This builds a separate release bundle and leaves your development app running. For a notarized release, set `GLIDE_DEVELOPER_ID` to a Developer ID Application signing identity and `GLIDE_NOTARY_PROFILE` to a configured notarytool keychain profile, then omit `--unnotarized`.
