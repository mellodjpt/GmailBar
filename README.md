# GmailBar

<img src="assets/icon.png" width="128" alt="GmailBar icon" align="left" />

A native Gmail client for the macOS menu bar — lightweight, no Dock icon, with native notifications and email previews.

<br clear="left"/>

<p align="center">
  <img src="assets/screenshot-menubar.png" width="420" alt="GmailBar icon in the menu bar" />
  <img src="assets/screenshot-menubar-unread.png" width="420" alt="GmailBar icon in red with unread emails" /><br/>
  <sub>Menu bar icon — normal and with unread emails</sub>
</p>

<p align="center">
  <img src="assets/screenshot-window.png" width="420" alt="GmailBar window open" /><br/>
  <sub>Window opened from the icon (email content hidden in this example)</sub>
</p>

## Why

Built to replace the old "Go for Gmail" app, which piled up several GB of RAM in the background and showed "unsupported browser" warnings (it used an outdated browser engine). GmailBar uses macOS's native WebKit and **only loads the full Gmail interface when you open the window** — in the background it uses just a few MBs.

## Features

- Lives only in the menu bar, no Dock icon
- Lightweight background check for new emails (via Gmail's feed) every 5 seconds
- Native notification with sender, subject and an email preview
- Clicking the notification opens that email directly
- Icon turns red with the unread count
- Resizable window, with a persistent Google login session
- Links inside emails open in the system's default browser, not inside the app
- Launches automatically at login
- Universal binary (Apple Silicon + Intel)

## How it saves memory

Loading the full Gmail interface (the web app, with all its JavaScript and DOM) always costs about 1-1.2GB of RAM in a `WebKit.WebContent` process — the same thing happens with a Gmail tab in Chrome or Safari, except here it's isolated from the app instead of blending into the rest of the browser.

To avoid paying that cost all the time, GmailBar keeps the two things separate:

- **In the background** (window closed): the app has no Gmail page loaded at all. Instead, it makes a lightweight, periodic request (every 5 seconds) to Gmail's own Atom feed (`mail.google.com/mail/feed/atom`), using the already-saved login session, just to get the unread count and the latest email's data (sender, subject, snippet). This weighs a few KBs, not GBs.
- **When you open the window**: only then is the `WKWebView` with the full Gmail interface created (takes a moment to load, like opening a new tab).
- **When you close the window**: that `WKWebView` is destroyed immediately, freeing the ~1.2GB right away. The next time you open it, it reloads from scratch.

The result: the app goes from ~1.2GB always running to about 20-30MB while it's just watching in the background, without losing near real-time notifications.

## Requirements

- macOS 13 Ventura or later
- Xcode Command Line Tools (`xcode-select --install`)

## Install

### Option 1: download the prebuilt app

1. Go to [Releases](https://github.com/mellodjpt/GmailBar/releases/latest) and download `GmailBar.zip`
2. Unzip and drag `GmailBar.app` into `/Applications`
3. Open the app

### Option 2: build from source

```bash
git clone https://github.com/mellodjpt/GmailBar.git
cd GmailBar
./build.sh
cp -R GmailBar.app /Applications/
open /Applications/GmailBar.app
```

Either way: the app is signed locally ("ad-hoc", no paid Apple certificate), so the first time you open it macOS may block it. Control-click the icon → "Open", or run:

```bash
xattr -cr /Applications/GmailBar.app
```

On first launch, the app asks for notification permission and signs you into your Google account through the normal Gmail login screen — the session is saved for next time.

## Usage

- Click the envelope icon in the menu bar to open/close the Gmail window
- Right-click the icon: Refresh, Open in browser, Quit
- When a new email arrives, the icon turns red and a notification appears with the sender, subject and a snippet of the email — clicking the notification opens that email

## Uninstall

Remove `/Applications/GmailBar.app` and, in System Settings → General → Login Items, remove GmailBar from the list.

## License

MIT — see [LICENSE](LICENSE).
