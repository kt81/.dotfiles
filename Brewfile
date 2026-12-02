# Brewfile — managed base environment for macOS (tracked by dotfiles).
#
#   brew bundle --file=Brewfile
#
# Machine-specific / stack extras live in Brewfile.local (untracked).

# --- shell & editor ---
brew "zsh"
brew "tmux"
brew "neovim"
brew "tree-sitter-cli" # `tree-sitter` CLI to build nvim-treesitter parsers (main branch needs it; the "tree-sitter" formula is only the library)
brew "starship"   # cross-shell prompt (replaces powerlevel10k)
brew "powershell" # pwsh — setup.sh needs it to run setup.core.ps1 (symlinks etc.)

# --- modern CLI ---
brew "ripgrep"    # rg  — grep
brew "fd"         #     — find
brew "eza"        #     — ls
brew "bat"        #     — cat + syntax highlight
brew "ov"         #     — feature-rich pager ($PAGER); less alternative
brew "git-delta"  # delta — git diff pager
brew "fzf"        #     — fuzzy finder
brew "zoxide"     #     — smart cd (successor to zsh-z)
brew "atuin"      #     — SQLite-backed shell history (Ctrl-R), local-only
brew "scc"        #     — count lines of code per language
brew "ast-grep"   #     — structural (syntax-tree) code search / rewrite
brew "sd"         #     — find & replace (sed s///, with plain regexes)
brew "dust"       #     — du, as a tree
brew "xh"         #     — HTTP client (HTTPie-style)
brew "hyperfine"  #     — command-line benchmarking
brew "hexyl"      #     — hex viewer
brew "tealdeer"   # tldr — example-first command help (config: tealdeer/)
brew "carapace"   #     — completions for 700+ commands (zsh + pwsh)
brew "jq"

# --- VCS ---
brew "git"
brew "git-lfs"
brew "gh"         # GitHub CLI
brew "tig"        # git history / log browser
brew "lazygit"    # git TUI (config: lazygit/)
brew "difftastic" # difft — syntax-aware diff (`git dft` / `dlog` / `dshow`)
brew "betterleaks" # secret scanner (successor to gitleaks)

# --- system / monitor ---
brew "htop"
brew "btop"

# --- base utils ---
brew "curl"
brew "wget"
brew "coreutils"
brew "gnupg"
brew "unzip"
brew "bash"

# --- runtime / task ---
brew "mise"       # runtime version manager (node/python/ruby/...) — replaces asdf + nvm
brew "go-task"    # Taskfile runner
brew "pstree"

# --- data ---
brew "redis"
brew "mysql-client"
brew "duckdb"     # in-process SQL over CSV / Parquet / JSON

# --- fonts ---
cask "font-hackgen"
cask "font-hackgen-nerd"
