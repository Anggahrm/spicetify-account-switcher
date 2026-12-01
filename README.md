# Spicetify Account Switcher

A simple multi-account switcher button for the Spotify desktop app on **macOS and Windows** – built
as a [Spicetify](https://spicetify.app) extension plus a tiny on-demand helper.

![Account switcher menu](docs/preview.png)

- **Switcher button** in Spotify's top bar, next to your avatar.
- **Account list** with avatar, name and a check mark on the active account.
- **„Konto hinzufügen“ (add account)** at the bottom: a new Spotify window opens with the login
  screen, and your browser opens Spotify's **password login** (email + password, no email code).
- **Fast switch, no re-login:** every account keeps its own Spotify profile and stays logged in.
  Switching starts the other profile at the same window position (ready in ~2 s) and then closes
  the old one – the window never goes blank, and only one Spotify runs in memory.
- **Remove** an account from the list (its profile folder is moved to the Trash, never deleted).

The UI is in German.

> **Note:** This is not a seamless in-place switch. Spotify can only run one account per app process,
> so switching opens the other account in a new Spotify window and then closes the old one.

## How it works

Spotify can run with `--mu=<id>`, which gives each instance its own data folder
(`~/Library/Application Support/Spotify-<id>` on macOS, `%APPDATA%\Spotify-<id>` on Windows)
including its own saved login. The extension cannot start another Spotify by itself, so a small
Python helper (standard library only) does it. It is **socket-activated by launchd** on macOS:
nothing runs in the background – macOS starts the helper on the first click and it exits again after
60 s idle. On **Windows** there is no socket activation, so the helper stays resident (a few MB, no
polling) and is started at login. In both cases it only listens on `127.0.0.1:48655` and only
accepts requests from Spotify's UI.

The helper never reads or copies Spotify login data. Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Installation

### macOS

Requirements: macOS, Spotify desktop app in `/Applications`, [Spicetify](https://spicetify.app/docs/getting-started).

```bash
git clone https://github.com/JustNotesa/spicetify-account-switcher.git
cd spicetify-account-switcher
./install.sh --apply
```

`--apply` runs `spicetify apply` (Spotify restarts once).

### Windows

Requirements: Windows 10/11, Spotify desktop app (the classic per-user install in
`%APPDATA%\Spotify`), [Spicetify](https://spicetify.app/docs/getting-started), Python 3.9 or newer
(silent `pythonw.exe`; `py -3` or `python` must be on `PATH`).

```powershell
git clone https://github.com/JustNotesa/spicetify-account-switcher.git
cd spicetify-account-switcher
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Apply
```

`-Apply` runs `spicetify apply` (Spotify restarts once). The installer

- copies the helper to `%APPDATA%\spotify-multiaccount\bin` and starts it,
- registers it in `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` so it is available after a
  reboot (`-NoAutostart` skips that; the menu then shows a command to start it by hand),
- copies the extension to Spicetify's `Extensions` folder and adds it to `config-xpui.ini`.

Notes for Windows:

- Only the per-user installer (`%APPDATA%\Spotify`) is supported; the Microsoft Store build cannot
  be started with `--mu`.
- Window position/size are not carried over on Windows, because Spotify does not keep
  `app.window.position.*` in its `prefs` there.
- Removing an account sends its folders to the **Recycle Bin**.

### Installed the extension from the Spicetify Marketplace?

You still need the helper once. macOS – open Terminal (Applications › Utilities), paste this line
and press Enter:

```bash
curl -fsSL https://raw.githubusercontent.com/JustNotesa/spicetify-account-switcher/main/install-helper.sh | bash
```

Windows – open PowerShell and paste this line (or copy the command shown in the switcher menu):

```powershell
powershell -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/JustNotesa/spicetify-account-switcher/main/install-helper.ps1 | iex"
```

Both only download and register the helper (no Spicetify changes). Remove it again with
`... install-helper.sh | bash -s -- --uninstall` on macOS, or

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/JustNotesa/spicetify-account-switcher/main/install-helper.ps1))) -Uninstall
```

on Windows.

### First use

1. Your current Spotify account shows up as the first profile.
2. Click **Konto hinzufügen**, log in with the other account in the new window / browser.
3. From now on switch with one click.

## Uninstall

```bash
./uninstall.sh            # macOS: removes helper, LaunchAgent and extension, keeps your profiles
./uninstall.sh --purge    # also removes the helper's own data (profile list, logs)
```

```powershell
.\uninstall.ps1           # Windows: removes helper, Run entry and extension, keeps your profiles
.\uninstall.ps1 -Purge    # also removes %APPDATA%\spotify-multiaccount
```

Spotify profile folders (`Spotify-<id>`) are never touched by the uninstaller.

## Tests

```bash
cd helper && python3 -m unittest -v test_helper    # helper (fake profiles, nothing is started)
node extension/test/run-tests.js                     # extension, headless Chromium (needs Playwright)
```

The helper tests also run on Windows (`python -m unittest -v test_helper`); the macOS-only cases
(launchd socket activation, `open -n -a`, `ps` parsing) are skipped there.

## Deutsch (kurz)

Ein Knopf oben in Spotify zum Kontowechsel. Jedes Konto hat ein eigenes Spotify-Profil und bleibt
angemeldet. Ein Klick startet das andere Profil an derselben Stelle und schließt danach das alte.
„Konto hinzufügen“ öffnet ein neues Spotify-Fenster und im Browser die Passwort-Anmeldung.
Hinweis: kein nahtloser Wechsel im selben Fenster – jedes Konto läuft in einem eigenen Spotify-Fenster.
Installation: `./install.sh --apply` (macOS) bzw. `.\install.ps1 -Apply` (Windows).

## License

MIT
