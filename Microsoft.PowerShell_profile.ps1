#
# PowerShell profile (tracked by dotfiles; symlinked into $PROFILE).
#
# Mirrors the philosophy of zshrc.core.zsh: every external tool is guarded by a
# "does the command exist?" check, so a machine missing a tool degrades quietly
# instead of throwing on every prompt. Machine-specific tweaks live in
# ~/.profile.mine.ps1 (sourced at the end), never here.
#

# ----------------------------------
# helpers
# ----------------------------------
function Test-Cmd { param([string]$Name) [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

# ----------------------------------
# console: force UTF-8 (Japanese Windows still defaults to legacy CP932,
# which mojibakes Nerd Font glyphs and modern CLI output)
# ----------------------------------
$OutputEncoding = [System.Text.UTF8Encoding]::new()
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
[Console]::InputEncoding  = [System.Text.UTF8Encoding]::new()

# ----------------------------------
# PSReadLine — vi mode + zsh-autosuggestions-style predictions
# ----------------------------------
Set-PSReadLineOption -EditMode vi
Set-PSReadLineOption -HistorySearchCursorMovesToEnd
# Predictions need a live (non-redirected) console; skip when output is piped or
# redirected (some IDE terminals, `pwsh -Command ... 2>&1`, etc.).
if (-not [Console]::IsOutputRedirected) {
    Set-PSReadLineOption -PredictionSource HistoryAndPlugin
    Set-PSReadLineOption -PredictionViewStyle ListView
}

# Emacs-style line motion, even in vi insert mode
Set-PSReadLineKeyHandler -Chord Ctrl+a -ScriptBlock { [Microsoft.PowerShell.PSConsoleReadLine]::SetCursorPosition(0) }
Set-PSReadLineKeyHandler -Chord Ctrl+e -ScriptBlock { [Microsoft.PowerShell.PSConsoleReadLine]::SetCursorPosition([Int32]::MaxValue) }
Set-PSReadLineKeyHandler -Chord "Ctrl+[" -ScriptBlock { [Microsoft.PowerShell.PSConsoleReadLine]::SetCursorPosition(0) }

# ----------------------------------
# fzf integration (PSFzf) — Ctrl+t files. Ctrl+r is left to atuin (below).
# ----------------------------------
if ((Test-Cmd fzf) -and (Get-Module -ListAvailable PSFzf)) {
    Import-Module PSFzf
    Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t'
    Set-PsFzfOption -TabExpansion
}

# ----------------------------------
# prompt: starship (config shared with zsh via ~/.dotfiles/starship.toml)
# ----------------------------------
$env:STARSHIP_CONFIG = Join-Path $HOME ".dotfiles" "starship.toml"
if (Test-Cmd starship) { starship init powershell | Out-String | Invoke-Expression }

# ----------------------------------
# mise — runtime version manager (node/python/ruby/...), honors .tool-versions
# ----------------------------------
if (Test-Cmd mise) { mise activate pwsh | Out-String | Invoke-Expression }

# ----------------------------------
# zoxide — smart cd (replaces ZLocation); provides `z` / `zi`
# ----------------------------------
if (Test-Cmd zoxide) { zoxide init powershell | Out-String | Invoke-Expression }

# ----------------------------------
# atuin — SQLite-backed shell history (Ctrl+r). Init LAST so it owns Ctrl+r;
# up-arrow stays on PSReadLine. Config shared with zsh.
# ----------------------------------
$env:ATUIN_CONFIG_DIR = Join-Path $HOME ".dotfiles" "atuin"
if (Test-Cmd atuin) { atuin init powershell --disable-up-arrow | Out-String | Invoke-Expression }

# ----------------------------------
# carapace — completions for 700+ commands (gh, git, winget, mise, ...). They go
# through PowerShell's own completion, so PSFzf's Tab shows them in fzf.
# Generating the init script costs ~230ms, so it is cached and regenerated only
# when the carapace binary changes (an upgrade). The stamp is compared for
# equality, not age: winget keeps the build time on extracted files, so a newer
# carapace can still be older than the cache.
# ----------------------------------
if (Test-Cmd carapace) {
    $carapaceExe = Get-Item (Get-Command carapace -CommandType Application -TotalCount 1).Source
    if ($carapaceExe.LinkTarget) { $carapaceExe = $carapaceExe.ResolveLinkTarget($true) }
    $carapaceStamp = "# carapace-init: $($carapaceExe.FullName) $($carapaceExe.LastWriteTimeUtc.Ticks) $($carapaceExe.Length)"
    $carapaceInit = Join-Path ($env:XDG_CACHE_HOME ?? (Join-Path $HOME '.cache')) 'carapace' 'init.ps1'
    if (-not (Test-Path $carapaceInit) -or (Get-Content $carapaceInit -TotalCount 1) -ne $carapaceStamp) {
        New-Item -ItemType Directory -Force (Split-Path $carapaceInit) | Out-Null
        @($carapaceStamp) + @(carapace _carapace powershell) | Set-Content -LiteralPath $carapaceInit -Encoding utf8
    }
    . $carapaceInit
    Remove-Variable carapaceExe, carapaceStamp, carapaceInit
}

# ----------------------------------
# aliases
# ----------------------------------
# editor -> neovim
if (Test-Cmd nvim) {
    Set-Alias vim nvim
    Set-Alias vi  nvim
    $env:EDITOR = 'nvim'
}

# ls -> eza
if (Test-Cmd eza) {
    # eza >= 0.20: --classify takes an optional WHEN; attach it with `=` so a
    # following path isn't consumed as its value.
    function ls { eza --classify=auto @args }
    function ll { eza -al --classify=auto @args }
    function la { eza -a --classify=auto @args }
}

# lazygit / tealdeer (tldr): point both at their tracked configs
$env:LG_CONFIG_FILE      = Join-Path $HOME ".dotfiles" "lazygit" "config.yml"
$env:TEALDEER_CONFIG_DIR = Join-Path $HOME ".dotfiles" "tealdeer"
if (Test-Cmd lazygit) { Set-Alias lg lazygit }

# ----------------------------------
# pager -> ov (bat and friends page through it; git keeps its own pager, delta)
# ----------------------------------
if (Test-Cmd ov) {
    $env:PAGER = 'ov'
    $env:MANPAGER = 'ov'
}

# ----------------------------------
# local, machine-specific settings (tool installers, secrets, per-host tweaks)
# ----------------------------------
if (Test-Path ~/.profile.mine.ps1) {
    . ~/.profile.mine.ps1
    Write-Verbose "Local profile loaded: ~/.profile.mine.ps1"
}
