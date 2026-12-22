#!/usr/bin/env bash

set -e

#
# For Mac and Linux
#

repoRoot=$(realpath "$(dirname "$0")")
source "${repoRoot}/lib/libxnix.sh"

# Linux (apt) package lists. macOS uses the declarative Brewfile (see below).
# PHP-from-source build deps were removed; generic build tools kept for asdf/mise.
packagesCommon=(
    # essentials
    zsh tmux
    htop ripgrep
    curl wget file unzip gpg jq
    # VCS
    git git-lfs tig
    # generic build tools (asdf/mise source builds)
    coreutils automake autoconf openssl libtool gettext pkg-config
)

# ubuntu
packagesLinux=(
    fd-find apt-transport-https software-properties-common
    # runtime (ruby/python) source-build deps
    build-essential libssl-dev zlib1g-dev libyaml-dev libsqlite3-dev libreadline-dev
    # ICU runtime for the mise/aqua PowerShell tarball (.NET globalization).
    # Unlike the MS pwsh package, libicu ships in Ubuntu's own repos, so it
    # installs on 26.04 too. (-dev is the version-agnostic name; pulls libicuNN.)
    libicu-dev
)
# Linux CLI tools come from mise (prebuilt binaries) — no rust toolchain needed.
# rust/cargo is installed manually only on hosts where you actually build Rust.
miseTools=(
    eza delta bat zoxide starship atuin gh fzf
    ast-grep sd dust xh hyperfine hexyl duckdb
    tealdeer            # tldr (config: tealdeer/)
    carapace            # completions for 700+ commands (zsh + pwsh)
    lazygit             # git TUI (config: lazygit/)
    difftastic          # difft — syntax-aware diff (`git dft` / `dlog` / `dshow`)
    betterleaks         # secret scanner (successor to gitleaks)
    tree-sitter         # CLI to build nvim-treesitter parsers (main branch needs it)
    neovim              # apt lags behind; nvim-treesitter (main) needs 0.12+
    "aqua:noborus/ov"   # ov — feature-rich pager; not in mise's shorthand registry
    "aqua:boyter/scc"   # scc — line-of-code counter; not in mise's shorthand registry
    # pwsh 7 — self-contained linux tarball from GitHub releases. Replaces the MS
    # apt repo, which has no powershell package for Ubuntu 26.04. Needs libicu
    # (see packagesLinux) for full .NET globalization.
    "aqua:PowerShell/PowerShell"
)

# ----------------------------------
# Check Environment ($machine)
# ----------------------------------

unameOut="$(uname -s)"
case "${unameOut}" in
    Linux*)     machine=Linux;;
    Darwin*)    machine=Mac;;
    CYGWIN*)    machine=Cygwin;;
    MINGW*)     machine=MinGw;;
    *)          machine="UNKNOWN:${unameOut}"
esac


# ----------------------------------
# Mac
# ----------------------------------

if [[ $machine = Mac ]] ; then

    # Homebrew. On a fresh Mac install.sh has already installed it, but
    # /opt/homebrew/bin isn't on PATH until a new shell, so test the path itself.
    if [ ! -x /opt/homebrew/bin/brew ] ; then
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi
    export PATH="/opt/homebrew/bin:$PATH"

    # Homebrew packages (declarative — see Brewfile / Brewfile.local)
    brew bundle --file="${repoRoot}/Brewfile"
    [ -f "${repoRoot}/Brewfile.local" ] && brew bundle --file="${repoRoot}/Brewfile.local"

    # Screenshot behaviour
    defaults write com.apple.screencapture type jpg
    defaults write com.apple.screencapture disable-shadow -bool true
    killall SystemUIServer
fi

# ----------------------------------
# Linux
# ----------------------------------

if [[ $machine = 'Linux' ]] ; then
    read -p "Install system packages? Enter N to skip if you're on a shared server. (y/N): " -n 1 -r inst
    echo
    if [[ $inst =~ ^[Yy]$ ]] ; then
        sudo apt-get update
        sudo apt-get install -y "${packagesCommon[@]}" "${packagesLinux[@]}"

        # Generate en_US.UTF-8 so LC_ALL='en_US.UTF-8' works without warnings
        if ! locale -a 2>/dev/null | grep -qix 'en_US.utf-\?8' ; then
            sudo apt-get install -y locales
            sudo locale-gen en_US.UTF-8
        fi
    fi
    # PowerShell (pwsh) is no longer installed from the Microsoft apt repo — it
    # has no package for Ubuntu 26.04. It now comes from mise/aqua (see miseTools
    # / the `mise use` calls below), which works on every Ubuntu version.

    # CLI tools via mise (prebuilt binaries; no rust build). Install mise first,
    # or update an existing one: an old mise lacks newer registry shorthands
    # (e.g. `tealdeer`), which makes `mise use` below fail. brew / winget already
    # upgrade mise on macOS / Windows (where self-update refuses to run anyway).
    # `|| true`: a mise installed some other way, or a GitHub rate limit, must
    # not abort setup under `set -e`.
    if ! cex mise ; then
        curl https://mise.run | sh
    else
        "$HOME/.local/bin/mise" self-update --yes || true
    fi
    "$HOME/.local/bin/mise" use -g "${miseTools[@]}"
    "$HOME/.local/bin/mise" install

    # ----------------------------------
    # WSL-specific setup
    # ----------------------------------
    if [[ -n "$WSL_DISTRO_NAME" ]] ; then
        # Don't import the huge Windows PATH -- keeps command lookup / completion
        # fast. zshrc.wsl.zsh re-adds the few Windows tools we call. Needs a
        # one-time `wsl --shutdown` from Windows to take effect.
        if ! grep -q 'appendWindowsPath' /etc/wsl.conf 2>/dev/null ; then
            printf '\n[interop]\nappendWindowsPath = false\n' | sudo tee -a /etc/wsl.conf >/dev/null
            echo ">> /etc/wsl.conf updated: run 'wsl --shutdown' from Windows to apply."
        fi
    fi
fi

# ----------------------------------
# ZSH
# ----------------------------------
# ~/.zshrc is a LOCAL file (a copy, not a symlink) so that tool installers and
# machine-specific tweaks land there instead of dirtying this repo. It just
# sources the tracked core config. Only seed it once; never clobber a local one.
[ -e ~/.zshrc ] || cp "$repoRoot/zshrc.template" ~/.zshrc
ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"
if [[ ! -e $ZINIT_HOME ]] ; then
    mkdir -p "$(dirname "$ZINIT_HOME")"
    git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
fi

sudo chsh -s "$(which zsh)" "$USER" 

# ----------------------------------
# Common and PowerShell
# ----------------------------------
# pwsh isn't on PATH in this bash context on Linux (mise isn't activated here),
# so resolve it via mise; on macOS it's on PATH already. GLOBALIZATION_INVARIANT
# lets the tarball pwsh run even when libicu is missing (e.g. system packages
# were skipped) — safe here since this is a -NoProfile config run doing no
# culture-sensitive work; interactive pwsh gets real ICU from libicu.
# `|| true`: without it a failed lookup makes the assignment fail and `set -e`
# kills the script here without a word (the mise error goes to /dev/null).
pwshBin="$(command -v pwsh || "$HOME/.local/bin/mise" which pwsh 2>/dev/null || true)"
if [ -z "$pwshBin" ] ; then
    echo "pwsh not found: cannot run setup.core.ps1 (config symlinks etc.)." >&2
    exit 1
fi
DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 "$pwshBin" -NoProfile "$repoRoot/setup.core.ps1"

# ----------------------------------
# Common over *NIX Platforms
# ----------------------------------
# (fzf comes from mise on Linux and the Brewfile on macOS; shell keybindings are
# wired up via `fzf --zsh` in zshrc.core.zsh — no git-install needed.)

if [ ! -d ~/.tmux/plugins/tpm ] ; then
    mkdir -p ~/.tmux/plugins
    git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
else
    pushd ~/.tmux/plugins/tpm/
    git fetch --all --prune
    git reset --hard origin/HEAD
    popd
fi

# Install the @plugin list up front and drop anything no longer listed. Without
# this a fresh box shows the raw `#{cpu_percentage}` tokens in the status bar
# until someone remembers to hit `prefix + I`.
~/.tmux/plugins/tpm/bin/install_plugins
~/.tmux/plugins/tpm/bin/clean_plugins

# git: make the local ~/.gitconfig include the managed config (declarative).
# Personal identity / credentials and any `git config --global` writes stay local.
# Append the [include] if missing (creating the file if needed); appended last so
# the managed settings win over any legacy local duplicates.
incPath="$repoRoot/gitconfig"
if ! grep -qF "$incPath" ~/.gitconfig 2>/dev/null ; then
    printf '\n[include]\n\tpath = %s\n' "$incPath" >> ~/.gitconfig
fi

zsh

# vim: et:ts=4:sw=4:ft=bash
