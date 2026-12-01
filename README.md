# Spicetify Account Switcher (Windows + macOS)

A multi-account switcher button for the Spotify desktop app on **Windows and macOS** – a
[Spicetify](https://spicetify.app) extension plus a tiny on-demand helper.

> **Credit:** this repository is a Windows port and English translation of
> [JustNotesa/spicetify-account-switcher](https://github.com/JustNotesa/spicetify-account-switcher)
> (MIT, © Gedanke). The idea, the multi-profile architecture, the API and the macOS implementation
> all come from that project – please star the original. See [Credits](#credits).

![Account switcher menu](docs/preview.png)

- **Switcher button** in Spotify's top bar, next to your avatar.
- **Account list** with avatar, name and a check mark on the active account.
- **“Add account”** at the bottom: a new Spotify window opens with the login screen, and your
  browser opens Spotify's **password login** (email + password, no email code).
- **Fast switch, no re-login:** every account keeps its own Spotify profile and stays logged in.
  Switching starts the other profile (ready in ~2 s) and then closes the old one – the window never
  goes blank, and only one Spotify runs in memory.
- **Remove** an account from the list (its profile folder is moved to the Trash / Recycle Bin,
  never deleted).

> **Note:** This is not a seamless in-place switch. Spotify can only run one account per app process,
> so switching opens the other account in a new Spotify window and then closes the old one.

## How it works

Spotify can run with `--mu=<id>`, which gives each instance its own data folder
(`%APPDATA%\Spotify-<id>` on Windows, `~/Library/Application Support/Spotify-<id>` on macOS)
including its own saved login. The extension cannot start another Spotify by itself, so a small
Python helper (standard library only) does it. On **Windows** the helper stays resident (a few MB,
no polling) and starts at login; on **macOS** it is socket-activated by launchd, so nothing runs in
the background – macOS starts it on the first click and it exits again after 60 s idle. In both cases
it only listens on `127.0.0.1:48655` and only accepts requests from Spotify's UI.

The helper never reads or copies Spotify login data. Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Installation

### Windows

Requirements: Windows 10/11, Spotify desktop app (the classic per-user install in
`%APPDATA%\Spotify`), [Spicetify](https://spicetify.app/docs/getting-started), Python 3.9 or newer
(silent `pythonw.exe`; `py -3` or `python` must be on `PATH`).

```powershell
git clone https://github.com/Anggahrm/spicetify-account-switcher.git
cd spicetify-account-switcher
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Apply
```

`-Apply` runs `spicetify apply` (Spotify restarts once). The installer

- copies the helper to `%APPDATA%\spotify-multiaccount\bin` and starts it,
- registers the scheduled task `SpotifyMultiAccountHelper`: it starts the helper at login and re-checks
  every 5 minutes, so a helper that died is back within 5 minutes without any action (`-NoAutostart`
  skips the task; a starting helper exits at once while another one is running, so the check never
  spawns a second instance),
- copies the extension to Spicetify's `Extensions` folder and adds it to `config-xpui.ini`.

Notes for Windows:

- Only the per-user installer (`%APPDATA%\Spotify`) is supported; the Microsoft Store build cannot be
  started with `--mu`.
- Window position/size are not carried over on Windows, because Spotify does not keep
  `app.window.position.*` in its `prefs` there.
- Removing an account sends its folders to the **Recycle Bin**.
- If the switcher says the helper is not running, the scheduled task brings it back within 5 minutes;
  `powershell -ExecutionPolicy Bypass -File .\install.ps1 -HelperOnly` starts it immediately.

### macOS

Requirements: macOS, Spotify desktop app in `/Applications`, [Spicetify](https://spicetify.app/docs/getting-started).

```bash
git clone https://github.com/Anggahrm/spicetify-account-switcher.git
cd spicetify-account-switcher
./install.sh --apply
```

`--apply` runs `spicetify apply` (Spotify restarts once).

### Install from the Spicetify Marketplace

The extension is listed in the Spicetify Marketplace as **Account Switcher** – the card whose
subtitle starts with “Multi-account switcher for Spotify on Windows and macOS (English UI)” (the
original, macOS-only version by JustNotesa is a separate card). A Marketplace install brings the
extension only, so you still need the helper once.

Windows – open PowerShell and paste this line (or copy the command shown in the switcher menu):

```powershell
powershell -ExecutionPolicy Bypass -Command "irm https://raw.githubusercontent.com/Anggahrm/spicetify-account-switcher/main/install-helper.ps1 | iex"
```

macOS – open Terminal (Applications › Utilities) and paste this line:

```bash
curl -fsSL https://raw.githubusercontent.com/Anggahrm/spicetify-account-switcher/main/install-helper.sh | bash
```

Both only download and register the helper (no Spicetify changes). Remove it again with

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/Anggahrm/spicetify-account-switcher/main/install-helper.ps1))) -Uninstall
```

on Windows, or `... install-helper.sh | bash -s -- --uninstall` on macOS.

### First use

1. Your current Spotify account shows up as the first profile.
2. Click **Add account**, log in with the other account in the new window / browser.
3. From now on switch with one click.

## Uninstall

```powershell
.\uninstall.ps1           # Windows: removes helper, Run entry and extension, keeps your profiles
.\uninstall.ps1 -Purge    # also removes %APPDATA%\spotify-multiaccount
```

```bash
./uninstall.sh            # macOS: removes helper, LaunchAgent and extension, keeps your profiles
./uninstall.sh --purge    # also removes the helper's own data (profile list, logs)
```

Spotify profile folders (`Spotify-<id>`) are never touched by the uninstaller.

## Tests

```bash
cd helper && python3 -m unittest -v test_helper    # helper (fake profiles, nothing is started)
node extension/test/run-tests.js                     # extension, headless Chromium (needs Playwright)
```

The helper tests also run on Windows (`python -m unittest -v test_helper`); the macOS-only cases
(launchd socket activation, `open -n -a`, `ps` parsing) are skipped there.

## Credits

- Original project: **[JustNotesa/spicetify-account-switcher](https://github.com/JustNotesa/spicetify-account-switcher)**
  by [@JustNotesa](https://github.com/JustNotesa) (MIT, © Gedanke) – the extension UI, the multi-profile
  design, the helper API (`docs/ARCHITECTURE.md`) and the macOS implementation are theirs.
- Changes in this repository: Windows support (resident helper instead of launchd socket activation,
  Win32 process handling, PowerShell installers, Recycle Bin), English UI and messages, and tests that
  run on both platforms.

## License

MIT – see [LICENSE](LICENSE). The original copyright notice is kept, as the license requires.
