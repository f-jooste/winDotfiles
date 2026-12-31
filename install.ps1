# Installs missing apps with winget and links each app's configs from this repo.
# Run in PowerShell as Administrator (or enable Developer Mode) so symlinks work.
$repo = $PSScriptRoot
$docs = [Environment]::GetFolderPath('MyDocuments')

# Abort before touching anything if symlinks can't be created (not admin / no Developer Mode).
$probe = Join-Path $env:TEMP "dotfiles-link-probe"
Remove-Item $probe -Force -ErrorAction SilentlyContinue
try { New-Item -ItemType SymbolicLink -Path $probe -Target $PSCommandPath -ErrorAction Stop | Out-Null; Remove-Item $probe -Force }
catch { Write-Error "Cannot create symlinks. Run as Administrator or enable Developer Mode."; exit 1 }

# Each personal skill dir is linked individually so the app-managed skills\synced dir is left alone.
$claudeLinks = @{ "$env:USERPROFILE\.claude\CLAUDE.md" = "$repo\claude\CLAUDE.md" }
Get-ChildItem "$repo\claude\skills" -Directory -ErrorAction Stop | ForEach-Object {
  $claudeLinks["$env:USERPROFILE\.claude\skills\$($_.Name)"] = $_.FullName
}

# Everything in powertoys\ mirrors the PowerToys settings folder.
$powerToysCopies = @{}
Get-ChildItem "$repo\powertoys" -Recurse -File -ErrorAction Stop | ForEach-Object {
  $powerToysCopies["$env:LOCALAPPDATA\Microsoft\PowerToys$($_.FullName.Substring("$repo\powertoys".Length))"] = $_.FullName
}

# Command Palette ships with PowerToys but keeps its settings in its own app package data.
$commandPaletteData = "$env:LOCALAPPDATA\Packages\Microsoft.CommandPalette_8wekyb3d8bbwe"
$powerToysCopies["$commandPaletteData\LocalState\settings.json"] = "$repo\command-palette\settings.json"

# Each app: winget Id + Links (link path = repo target). Install-only apps have no Links.
# Pre runs after the install but before files are linked/copied; Post runs after.
$apps = @(
  @{ Id = "AmN.yasb"; Links = @{
      "$env:USERPROFILE\.config\yasb\config.yaml" = "$repo\yasb\config.yaml"
      "$env:USERPROFILE\.config\yasb\styles.css"  = "$repo\yasb\styles.css"
  } },
  @{ Id = "glzr-io.glazewm"; Links = @{
      "$env:USERPROFILE\.glzr\glazewm\config.yaml" = "$repo\glazewm\config.yaml"
  }; Post = { Add-GlazeStartup } },
  # WT replaces a symlinked settings.json, so it is copied instead.
  @{ Id = "Microsoft.WindowsTerminal"; Copies = @{
      "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json" = "$repo\windows-terminal\settings.json"
  } },
  # PowerToys and Command Palette rewrite their own settings, so they are copied while both are stopped.
  @{ Id = "Microsoft.PowerToys"; Pre = { Initialize-CommandPalette; Stop-PowerToys }; Copies = $powerToysCopies; Post = { Start-PowerToys } },
  @{ Id = "Microsoft.PowerShell"; Links = @{
      "$docs\PowerShell\Microsoft.PowerShell_profile.ps1"        = "$repo\powershell\Microsoft.PowerShell_profile.ps1"
      "$docs\WindowsPowerShell\Microsoft.PowerShell_profile.ps1" = "$repo\powershell\Microsoft.PowerShell_profile.ps1"
  } },
  @{ Id = "JanDeDobbeleer.OhMyPosh"; Links = @{
      "$env:USERPROFILE\.config\oh-my-posh\marcduiker.omp.json" = "$repo\powershell\marcduiker.omp.json"
  } },
  @{ Id = "Neovim.Neovim"; Links = @{
      "$env:LOCALAPPDATA\nvim" = "$repo\nvim"
  } },
  @{ Id = "Fastfetch-cli.Fastfetch"; Links = @{
      "$env:USERPROFILE\.config\fastfetch\config.jsonc" = "$repo\fastfetch\config.jsonc"
  }; Post = { Set-FastfetchOnLaunch } },
  @{ Id = "DEVCOM.JetBrainsMonoNerdFont" },
  @{ Id = "ImputNet.Helium" },
  @{ Id = "Anthropic.Claude" },
  # Only CLAUDE.md and skills are linked; settings.json holds machine paths so it stays local.
  # AlwaysBackup: Claude Code may exist from a non-winget install, so winget can't tell if real files are there.
  @{ Id = "Anthropic.ClaudeCode"; AlwaysBackup = $true; Links = $claudeLinks },
  # LazyVim dependencies
  @{ Id = "Git.Git" },
  @{ Id = "BurntSushi.ripgrep.MSVC" },
  @{ Id = "sharkdp.fd" },
  # Keep last: its login prompt is the installer's final step.
  @{ Id = "GitHub.cli"; Post = { Connect-GitHub } }
)

function Test-Installed($id) {
  winget list --id $id --exact --source winget --accept-source-agreements 2>&1 | Out-Null
  $LASTEXITCODE -eq 0
}

# One timestamped folder per run; repeat runs never overwrite older backups.
$backupRoot = Join-Path $env:USERPROFILE "dotfiles-backup\$(Get-Date -Format 'yyyyMMdd-HHmmss')"

function Backup-Config($path) {
  $rel = ($path -replace '^([A-Za-z]):', '$1') -replace '^[\\/]+', ''
  $dest = Join-Path $backupRoot $rel
  New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
  Copy-Item $path $dest -Recurse -Force
  Write-Host "backed up $path -> $dest"
}

function Link-Config($path, $target, $backup) {
  New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
  # Get-Item (not Test-Path) so a dangling symlink is still found and replaced.
  $item = Get-Item $path -Force -ErrorAction SilentlyContinue
  if ($item) {
    if ($item.LinkType) { $item.Delete() }
    else {
      if ($backup) { Backup-Config $path }
      Remove-Item $path -Recurse -Force
    }
  }
  New-Item -ItemType SymbolicLink -Path $path -Target $target | Out-Null
  Write-Host "linked $path"
}

# Optionally start GlazeWM on login via a Startup folder shortcut.
function Add-GlazeStartup {
  if ((Read-Host "Run GlazeWM on startup? (y/n)") -notmatch '^[yY]') { return }
  $exe = @(
    (Get-Command glazewm.exe -ErrorAction SilentlyContinue).Source,
    "$env:ProgramFiles\glzr.io\GlazeWM\glazewm.exe",
    "${env:ProgramFiles(x86)}\glzr.io\GlazeWM\glazewm.exe",
    "$env:LOCALAPPDATA\Programs\glzr.io\GlazeWM\glazewm.exe"
  ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
  if (-not $exe) { Write-Warning "glazewm.exe not found; skipping startup."; return }
  $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) "GlazeWM.lnk"
  $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
  $sc.TargetPath = $exe
  $sc.WorkingDirectory = Split-Path $exe
  $sc.Save()
  Write-Host "added startup $lnk"
}

# Marker file read by the PowerShell profile; lives outside the repo. "y" creates it, "n" removes it.
function Set-FastfetchOnLaunch {
  $marker = "$env:USERPROFILE\.config\fastfetch\run-on-launch"
  if ((Read-Host "Run fastfetch on each terminal launch? (y/n)") -match '^[yY]') {
    New-Item -ItemType Directory -Force (Split-Path $marker) | Out-Null
    New-Item -ItemType File -Force $marker | Out-Null
    Write-Host "fastfetch will run on launch"
  } else {
    Remove-Item $marker -Force -ErrorAction SilentlyContinue
    Write-Host "fastfetch will not run on launch"
  }
}

# Optionally log in to GitHub. gh asks its own questions (host, protocol, SSH key, sign-in method).
function Connect-GitHub {
  if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { Write-Warning "gh not found; skipping GitHub login."; return }
  gh auth status --active *> $null
  if ($LASTEXITCODE -eq 0) { Write-Host "already logged in to GitHub"; return }
  if ((Read-Host "Log in to GitHub? (y/n)") -notmatch '^[yY]') { return }
  gh auth login
  if ($LASTEXITCODE -ne 0) { Write-Warning "GitHub login not completed; run 'gh auth login' to try again." }
}

function Copy-Config($path, $source, $backup) {
  New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
  if ($backup -and (Test-Path $path)) { Backup-Config $path }
  Copy-Item $source $path -Force
  Write-Host "copied $path"
}

function Find-PowerToys {
  @("$env:LOCALAPPDATA\PowerToys\PowerToys.exe", "$env:ProgramFiles\PowerToys\PowerToys.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
}

# PowerToys setup registers the Command Palette package; if that failed, PowerToys does it on start.
# Start PowerToys and wait for it, so settings aren't copied into a package folder that Windows has yet to set up.
# Only Windows creates the Settings subfolder, so it shows that registration has happened.
function Initialize-CommandPalette {
  $ready = "$commandPaletteData\Settings"
  if ((Test-Path $ready) -or -not (Find-PowerToys)) { return }
  Write-Host "waiting for PowerToys to set up Command Palette..."
  Start-PowerToys
  for ($i = 0; $i -lt 120 -and -not (Test-Path $ready); $i++) { Start-Sleep -Milliseconds 500 }
  if (-not (Test-Path $ready)) { Write-Warning "Command Palette is not set up yet; if its settings are missing later, re-run this script." }
}

# Force-stops PowerToys and Command Palette so neither writes its settings on exit.
# A fresh install launches PowerToys, which then relaunches itself, so wait for 2s with nothing running.
function Stop-PowerToys {
  $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
  $quiet = 0
  for ($i = 0; $i -lt 60 -and $quiet -lt 4; $i++) {
    $running = Get-Process -Name 'PowerToys', 'PowerToys.*', 'Microsoft.CmdPal.*' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session }
    if ($running) { $quiet = 0; $running | Stop-Process -Force -ErrorAction SilentlyContinue }
    else { $quiet++ }
    Start-Sleep -Milliseconds 500
  }
  if ($quiet -lt 4) { Write-Warning "PowerToys is still running; it may overwrite the copied settings." }
}

# --dont-elevate makes PowerToys relaunch itself through Explorer without admin rights.
# On start it also registers its own login task, because the copied settings have startup on.
function Start-PowerToys {
  $exe = Find-PowerToys
  if (-not $exe) { Write-Warning "PowerToys.exe not found; start PowerToys by hand."; return }
  Start-Process $exe -ArgumentList '--dont-elevate'
  Write-Host "started PowerToys"
}

# Pick up PATH entries added by installers so new commands work in this session (and its parent shell if dot-sourced).
function Update-SessionPath {
  $env:Path = (@('User', 'Machine') | ForEach-Object { [Environment]::GetEnvironmentVariable('Path', $_) }) -join ';'
}

foreach ($app in $apps) {
  $wasInstalled = Test-Installed $app.Id
  if ($wasInstalled) { Write-Host "$($app.Id) already installed" }
  else {
    Write-Host "Installing $($app.Id)..."
    winget install --id $app.Id --exact --source winget --accept-package-agreements --accept-source-agreements
    Update-SessionPath
  }
  if ($app.Pre) { & $app.Pre }
  if ($app.Links) { foreach ($l in $app.Links.GetEnumerator()) { Link-Config $l.Key $l.Value ($wasInstalled -or $app.AlwaysBackup) } }
  if ($app.Copies) { foreach ($c in $app.Copies.GetEnumerator()) { Copy-Config $c.Key $c.Value $wasInstalled } }
  if ($app.Post) { & $app.Post }
}
