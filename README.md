# dotfiles
Windows configs: YASB, GlazeWM, Neovim (LazyVim), PowerShell 7 + Oh My Posh, Windows Terminal, PowerToys (with Command Palette), fastfetch, Claude Code. Also installs the Claude desktop app, Claude Code CLI, and the Helium browser via winget (desktop app and Helium are install-only), plus the GitHub CLI.

`install.ps1` is the single entry point. Per app: installs via winget if missing, links its configs (Windows Terminal and PowerToys are copied), and asks whether GlazeWM should run on startup and whether fastfetch should run on each terminal launch (stored in `~\.config\fastfetch\run-on-launch`, not in the repo; re-run to change). Aborts if symlinks unavailable.

Run it in PowerShell as Administrator. If scripts are blocked:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

## Layout
- `yasb/`: YASB bar config and styles (symlinked).
- `glazewm/`: GlazeWM config (symlinked).
- `nvim/`: LazyVim config with kanagawa (symlinked).
- `powershell/`: PowerShell 7 profile and Oh My Posh theme `marcduiker` (symlinked).
- `fastfetch/`: fastfetch starter config (symlinked to `~\.config\fastfetch\config.jsonc`).
- `claude/`: Claude Code user `CLAUDE.md` (symlinked to `~\.claude\CLAUDE.md`) and `skills/`, the mattpocock skills copied flat from the plugin; each skill dir is symlinked into `~\.claude\skills\`, leaving `synced` alone. `~\.claude\settings.json` is intentionally unmanaged: not in the repo, never linked or touched (machine paths).
- `windows-terminal/`: Windows Terminal settings with Kanagawa Dragon scheme and JetBrainsMono Nerd Font. Copied, not linked, since Windows Terminal replaces a symlinked `settings.json`.
- `powertoys/`: PowerToys settings (key bindings, modules on/off, run on startup), laid out like `%LOCALAPPDATA%\Microsoft\PowerToys`. Main `settings.json` plus enabled modules only; File Explorer and Image Resizer use defaults, so have no file. Copied, not linked, since PowerToys rewrites its settings. PowerToys and Command Palette are stopped before the copy, then PowerToys is restarted without admin rights.
- `command-palette/`: PowerToys Command Palette settings (shortcut, aliases, behaviour), always in dark mode (`"Theme": "Dark"`). Copied with the PowerToys settings to `%LOCALAPPDATA%\Packages\Microsoft.CommandPalette_8wekyb3d8bbwe\LocalState\settings.json`.

## Notes
- For apps already installed, existing real configs are copied to `~\dotfiles-backup\<timestamp>\` before being replaced. Fresh installs and existing symlinks are not backed up. Claude Code is always backed up, since it may predate winget.
- Windows Terminal edits made in its UI are not synced back. Copy the live `settings.json` into `windows-terminal/` by hand.
- PowerToys changes made in its UI are not synced back. Copy the changed files from `%LOCALAPPDATA%\Microsoft\PowerToys` into `powertoys/` by hand, keeping the subfolder. Only copy settings files of enabled modules; add or remove a module's file when you turn it on or off. Leave out logs, history, `*-last-run-data.json`, `applied-layouts.json`, `UpdateState.json`, and the other root files. Before committing, delete these per-PC fields (PowerToys fills them in again): `is_admin`, `is_elevated`, `system_theme`, `powertoys_version` in the main file, `expirationDateTime` and `version` in `Awake`, `first_run` in `Shortcut Guide`.
- Command Palette changes made in its UI are not synced back either. Copy only the live `settings.json` into `command-palette/` by hand; leave out `state.json` (recent commands, run history) and `commandProviderCache.json`. Before committing, delete `LastWindowPosition`, empty `MonitorConfigs`, check for machine paths (such as `BackgroundImagePath`) and keep `Theme` on `Dark`. Keep the other fields: Command Palette reads some missing ones as off or zero, not as their defaults.
- Disable the `mattpocock-skills` plugin in Claude Code (`/plugin`), or its skills appear twice alongside the linked personal ones.
- The last install step offers a GitHub login through `gh auth login`, skipped if already logged in. Answer `n` to skip it and run that command later. No GitHub config, account or token is stored in this repo.
- Open a new terminal tab after install so the prompt and font load.
