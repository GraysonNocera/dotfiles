echo "hello from your .zshrc :)"

export VISUAL=nvim
export EDITOR="$VISUAL"

# dotnet macOS dumbness
export DYLD_FRAMEWORK_PATH=/System/Library/Frameworks
# dotnet moved to homebrew; apphosts (global tools like csharp-ls, EasyDotnet)
# need this to find the runtime since /etc/dotnet still points at the old
# /usr/local/share/dotnet install location
# Pinned to the keg-only dotnet@10: SSHMan's global.json wants SDK 10.0.x
# (rollForward latestMinor) and the unversioned `dotnet` formula is now 11.
export DOTNET_ROOT="/opt/homebrew/opt/dotnet@10/libexec"
export PATH="/opt/homebrew/opt/dotnet@10/bin:$PATH"

export PATH=$PATH:/opt/homebrew
export PATH=$PATH:$HOME/Library/Python/3.9/bin
export PATH=$PATH:$HOME/.dotnet/tools

export CPATH=/opt/homebrew/include
export LIBRARY_PATH=/opt/homebrew/lib

export GOPATH=$HOME/go
export PATH=$PATH:$GOPATH/bin

# android
export ANDROID_HOME=$HOME/Library/Android/sdk/
export CMDLINE_TOOLS=$ANDROID_HOME/cmdline-tools/latest/bin/
export PLATFORM_TOOLS=$ANDROID_HOME/platform-tools/
export PATH=$PATH:$CMDLINE_TOOLS
export PATH=$PATH:$PLATFORM_TOOLS

if [[ "$(uname)" == "Darwin" ]]; then
  export SECURITYSESSIONID=$(security login-keychain | tr -d '"')
fi

if [ -z "$SSH_AUTH_SOCK" ] || [ ! -S "$SSH_AUTH_SOCK" ]; then
  # tmux points every pane at ~/.ssh/ssh_auth_sock, which ~/.ssh/rc repoints at a forwarded
  # agent on each SSH login and which dies when that login ends; fall back to launchd's agent.
  if [[ "$(uname)" == "Darwin" ]]; then
    # launchctl getenv SSH_AUTH_SOCK is empty here; the socket path is only in launchd's job info.
    launchd_agent_socket=$(launchctl print "gui/$UID/com.openssh.ssh-agent" 2>/dev/null \
      | awk '$1 == "path" && $3 ~ /Listeners$/ { print $3; exit }')
    if [ -S "$launchd_agent_socket" ]; then
      export SSH_AUTH_SOCK=$launchd_agent_socket
    fi
    unset launchd_agent_socket
  fi
fi

autoload -Uz compinit && compinit

# Completion tweaks: case-insensitive matching, an arrow-key menu, and
# colorized matches.
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' menu select
zstyle ':completion:*' list-colors ''

# Arrow keys search history by the prefix already typed (e.g. type "git "
# then press Up to cycle only past commands starting with "git ").
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search

# Force the terminal back onto the main screen before every prompt. If a
# program (fzf widget, pager, crashed TUI) exits without leaving the alternate
# screen, the shell gets stuck in the alt buffer -- which has NO scrollback, so
# command output can't be scrolled back to. This guarantees we're always on the
# scrollback-backed main screen whenever a prompt is drawn.
autoload -Uz add-zsh-hook
_leave_alt_screen() {
  # Only act when tmux reports THIS pane is actually stuck in the alt buffer.
  # Emitting the escape unconditionally would trigger a cursor/screen restore
  # on every prompt and wipe normal output, so guard on #{alternate_on}.
  [[ -n "$TMUX" ]] || return
  [[ "$(tmux display -p '#{alternate_on}' 2>/dev/null)" == 1 ]] && printf '\033[?1049l'
}
add-zsh-hook precmd _leave_alt_screen

setopt PROMPT_SUBST

# Git segment for the prompt: prints " <glyph> <branch>" inside a repo, nothing
# otherwise. `glyph` holds the Nerd Font branch symbol (U+E0A0). To use a
# different icon, paste another Nerd Font glyph between the quotes (e.g. the
# code-branch U+F126 or git-branch U+E725) -- a literal glyph is more portable
# here than a \u escape, which errors under a non-UTF-8 locale.
git_prompt() {
  local branch
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) || return
  local glyph=''
  echo " ${glyph} ${branch}"
}

HISTSIZE=10000
SAVEHIST=10000
HISTFILE=~/.zsh_history

# History behavior.
setopt INC_APPEND_HISTORY   # write to HISTFILE as you go, but each shell keeps its own history
setopt HIST_IGNORE_ALL_DUPS # drop older duplicates of a repeated command
setopt HIST_IGNORE_SPACE    # don't record commands that start with a space
setopt HIST_REDUCE_BLANKS   # tidy up superfluous whitespace
setopt EXTENDED_HISTORY     # record command start time

# Directory navigation.
setopt AUTO_CD              # `dotfiles` on its own means `cd dotfiles`
setopt AUTO_PUSHD          # every cd pushes onto the directory stack
setopt PUSHD_IGNORE_DUPS   # keep the stack free of duplicates

# Vi editing mode indicator. zsh uses the vi keymap because $VISUAL/$EDITOR
# contains "vi" (nvim), so the command line has NORMAL/INSERT modes. Show which.
export KEYTIMEOUT=1   # 10ms: switch to NORMAL mode almost instantly after ESC

vi_mode_prompt() {
  case $KEYMAP in
    vicmd) echo '%K{yellow}%F{black} CMD %f%k';;  # NORMAL (command) mode
    *)     echo '%K{green}%F{black} INS %f%k';;   # INSERT mode
  esac
}
# Redraw the prompt whenever the keymap changes or a new line starts, so the
# indicator stays current.
zle-keymap-select() { zle reset-prompt }
zle-line-init()     { zle reset-prompt }
zle -N zle-keymap-select
zle -N zle-line-init

# Prompt: two lines.
#   line 1: cwd (cyan) + git branch (yellow) + vi-mode tag, keeping line 2 clear
#   line 2: just an arrow, green after success / red after a failed command
# %~            = cwd relative to home
# $(git_prompt) = " <glyph> <branch>" when in a repo (see git_prompt above)
# $(vi_mode_prompt) = INS / CMD pill reflecting the current vi keymap
# %(?.A.B)      = A if last exit status was 0, else B
PROMPT='%F{cyan}%~%f%F{yellow}$(git_prompt)%f $(vi_mode_prompt)
%(?.%F{green}.%F{red})❯%f '

# eza: a modern ls replacement. Falls back to plain ls if eza isn't installed.
if command -v eza >/dev/null 2>&1; then
  alias ls='eza --group-directories-first'
  alias ll='eza -l --git --icons --group-directories-first'
  alias tree='eza --tree'
fi

# zoxide: a smarter cd that learns your most-used directories.
# `cd <partial>` jumps to the best match; `cd` with no args still goes home.
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"
  alias cd='z'
fi


if command -v dotnet >/dev/null 2>&1; then
  alias d='dotnet'
fi

if command -v lazygit >/dev/null 2>&1; then
  alias lg='lazygit'
fi

if command -v hunk >/dev/null 2>&1; then
  # hunk's `e` opens $EDITOR, and passes the line (+LINE) only to a program
  # named nvim/vim/vi. This `nvim` is a symlink to nvo (see install), so `e`
  # lands in the worktree's warm nvim at the right line.
  hunk() { EDITOR="$HOME/.local/share/nvo/nvim" command hunk "$@"; }
  alias h='hunk'
fi

alias c='clear'

# An alias, not a `pr` binary: /usr/bin/pr is the coreutils paginator, which
# scripts (and `diff -l`) still call by name.
alias pr='pr-review'

export PATH="$HOME/.local/bin:$PATH"

# vim for shell-commands
bindkey -v
export KEYTIMEOUT=1          # kill the Esc lag (default is 0.4s)
bindkey '^?' backward-delete-char   # make backspace behave
bindkey -M viins '^r' history-incremental-search-backward  # keep Ctrl-R

# flutter (installed via git clone; see ~/dev/game-app/docs/DEV_SETUP.md)
# flutter-bin/ holds wrappers that force native (arm64) bash for Flutter's
# process tree — Intel Homebrew's x86 bash would otherwise pull it into Rosetta.
export PATH="$HOME/development/flutter-bin:$HOME/development/flutter/bin:$PATH"
export PATH="$PATH:$HOME/.pub-cache/bin"
# CocoaPods needs a UTF-8 locale
export LANG=en_US.UTF-8

# wt: pick a worktree of the repo you're in with fzf and cd to its root.
#   wt          pick from the list (the preview shows its recent commits)
#   wt <text>   start filtered; jumps straight there when only one worktree matches
wt() {
  local worktrees selected
  worktrees=$(git worktree list 2>/dev/null) || {
    echo "wt: not in a git repository" >&2
    return 1
  }
  selected=$(print -r -- "$worktrees" | fzf --height=40% --reverse --select-1 --exit-0 \
    --query="$*" --preview 'git -C {1} log --oneline --color=always -15') || return
  cd "${selected%% *}"
}

# shield-dev runs overmind on this socket, so overmind commands work from any folder.
export OVERMIND_SOCKET=/tmp/shield-dev-overmind.sock

# clip: copy stdin or files to the clipboard of the machine I'm sitting at: over ssh, the one I
# ssh'd in from (OSC 52); at this machine, its own (pbcopy, since Terminal.app ignores OSC 52).
#   echo /some/path | clip      clip notes.txt
# Inside tmux it goes through the most recently used tmux client, so it also works from shells
# without a terminal (Claude's); that client decides whether I'm over ssh.
clip() {
  local text
  text=$(cat "$@") || return
  if [[ -n $TMUX ]]; then
    local client_line client_pid client
    client_line=$(tmux list-clients -F '#{client_activity} #{client_pid} #{client_name}' | sort -rn | head -1)
    client_pid=$(cut -d' ' -f2 <<< "$client_line")
    client=$(cut -d' ' -f3 <<< "$client_line")
    if _tmux_client_is_over_ssh "$client_pid"; then
      print -rn -- "$text" | tmux load-buffer -w -t "$client" -
    else
      print -rn -- "$text" | pbcopy
    fi
  elif [[ -n $SSH_CONNECTION ]]; then
    printf '\e]52;c;%s\a' "$(print -rn -- "$text" | base64 | tr -d '\n')" > /dev/tty
  else
    print -rn -- "$text" | pbcopy
  fi
}

# tmux's own SSH_CONNECTION is whatever the last attach left behind, so ask the client's process
# tree instead: a client started from an ssh login has sshd among its ancestors.
_tmux_client_is_over_ssh() {
  local pid=$1
  while [[ -n $pid && $pid -gt 1 ]]; do
    [[ $(ps -o comm= -p "$pid") == *sshd* ]] && return 0
    pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
  done
  return 1
}

# notify: show a desktop notification on the machine I'm sitting at.
#   notify "build done"         long-thing; notify "finished: $?"
# Over ssh it is OSC 9, which Ghostty turns into a notification. Inside tmux it
# is written straight to each ssh client's tty, because tmux drops OSC 9 and allow-passthrough
# stays off (see tmux.conf).
notify() {
  local message=${*:-done}
  local osc=$'\e]9;'"$message"$'\a'
  if [[ -n $TMUX ]]; then
    local client_line client_pid client_tty sent_over_ssh=false
    for client_line in "${(@f)$(tmux list-clients -F '#{client_pid} #{client_tty}')}"; do
      client_pid=${client_line%% *}
      client_tty=${client_line#* }
      if _tmux_client_is_over_ssh "$client_pid"; then
        print -rn -- "$osc" > "$client_tty"
        sent_over_ssh=true
      fi
    done
    $sent_over_ssh && return
  elif [[ -n $SSH_CONNECTION ]]; then
    print -rn -- "$osc" > /dev/tty
    return
  fi
  osascript -e 'on run argv' -e 'display notification (item 1 of argv)' -e 'end run' "$message"
}

# pullshots: on the laptop, copy Claude's screenshots from the Mac I ssh into and open the folder.
#   pullshots            from studio (the ssh host in ~/.ssh/config; pass another as the first argument)
pullshots() {
  local host=${1:-studio}
  rsync -av "$host:Downloads/claude-shots/" ~/Downloads/claude-shots/ && open ~/Downloads/claude-shots
}

# pullclip: on the laptop, copy the latest tmux copy from the Mac I ssh into onto this clipboard.
#   pullclip             from studio (pass another ssh host as the first argument)
# Needed because Terminal.app ignores OSC 52, so clip and tmux copies never reach the laptop by themselves.
pullclip() {
  local host=${1:-studio}
  ssh "$host" /opt/homebrew/bin/tmux save-buffer - | pbcopy
}

# pushshot: on the laptop, send a screenshot to the Mac I ssh into and copy its path there, to paste into Claude.
#   pushshot             take one now (drag a region, or space then click a window; Esc cancels)
#   pushshot a.png b.png send existing images instead
#   pushshot ~/Desktop/shots   send every image directly in that folder (mix folders and files freely)
# Goes to studio's ~/Downloads/to-claude; set PUSHSHOT_HOST for another ssh host.
pushshot() {
  setopt localoptions extendedglob
  local host=${PUSHSHOT_HOST:-studio}
  local -a images folder_images
  local argument
  if (( $# )); then
    for argument in "$@"; do
      if [[ -d $argument ]]; then
        folder_images=("$argument"/(#i)*.(png|jpg|jpeg|gif|heic|webp|tif|tiff|bmp)(N-.))
        (( $#folder_images )) || { echo "pushshot: no images in $argument" >&2; return 1; }
        images+=("${folder_images[@]}")
      else
        images+=("$argument")
      fi
    done
  else
    local capture=${TMPDIR:-/tmp}/shot-$(date +%Y-%m-%d-%H%M%S).png
    screencapture -i "$capture"
    [[ -s $capture ]] || { echo "pushshot: no screenshot taken" >&2; return 1; }
    images=("$capture")
  fi
  local remote_dir
  remote_dir=$(ssh "$host" 'mkdir -p ~/Downloads/to-claude && cd ~/Downloads/to-claude && pwd') || return
  scp -q "${images[@]}" "$host:$remote_dir/" || return
  local -a remote_paths=("$remote_dir"/${^images:t})
  print -rn -- "${(j: :)${(q-)remote_paths[@]}}" | pbcopy
  print -l -- "${remote_paths[@]}"
}
# The following lines have been added by Docker Desktop to enable Docker CLI completions.
fpath=(/Users/grayson/.docker/completions $fpath)
autoload -Uz compinit
(( ${+_comps[docker]} )) || compinit
# End of Docker CLI completions
