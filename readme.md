# Dotfiles

All my dotfiles and configuration and stuff like that.

## Layout

Home-directory dotfiles live at the top level; `config/` mirrors `~/.config`.
The `install` script symlinks each one to its real home:

| Repo path                   | Symlinked to                    |
| --------------------------- | ------------------------------- |
| `zshrc`                     | `~/.zshrc`                      |
| `bashrc`                    | `~/.bashrc`                     |
| `tmux.conf`                 | `~/.tmux.conf`                  |
| `ideavimrc`                 | `~/.ideavimrc`                  |
| `vimrc`                     | `~/.vimrc`                      |
| `gitconfig`                 | `~/.gitconfig`                  |
| `ssh_rc`                    | `~/.ssh/rc`                     |
| `ssh_config`                | `~/.ssh/config`                 |
| `config/nvim/`              | `~/.config/nvim` (whole folder) |
| `config/git/ignore`         | `~/.config/git/ignore`          |
| `config/git/stack.sh`       | `~/.config/git/stack.sh`        |
| `config/lazygit/config.yml` | `~/.config/lazygit/config.yml`  |
| `config/hunk/config.toml`   | `~/.config/hunk/config.toml`    |
| `bin/nvo`                   | `~/.local/bin/nvo`, and `~/.local/share/nvo/nvim` for hunk |
| `bin/pr-review`             | `~/.local/bin/pr-review`        |
| `claude/CLAUDE.md`          | `~/.claude/CLAUDE.md`           |

Only nvim is linked as a whole folder; the rest are linked file by file because
those apps keep state files next to their config (e.g. hunk's `state.json`).

`ssh_config` only holds the GitHub setup. It includes `~/.ssh/config.local`
first, so put servers and anything private or machine-specific there; it is
never committed. On a machine that already had a `~/.ssh/config`, `install`
moves it to `~/.ssh/config.bak`, so copy its hosts into `config.local`.

To add a new dotfile: put it at the repo root, or under `config/<app>/` if it
lives in `~/.config`, and add one line to the `LINKS` array in `install`.

The rule for what goes here: if a tool reads it, it belongs in this repo. Setup
that is specific to a Mac (Homebrew, macOS defaults, app preferences the apps
rewrite themselves, work tooling) lives in the private `startup` repo, which
runs this `install` as one of its steps.

`config/nvim` used to be the separate `nvim-config` repo. It was merged in with
`git subtree`, so its history is here too: `git log 6809021^2`.

## Install

```bash
git clone https://github.com/GraysonNocera/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install
```

The script creates any missing parent directories (e.g. `~/.ssh`), backs up any
existing real file to `$file.bak`, symlinks everything, and installs the tmux
plugin manager (tpm) if it's missing. It's safe to re-run.

After the first tmux launch, press `prefix + I` to install tmux plugins.

## Stacked branches

A stack is a chain of branches, one per PR, each built on the one below. The
`git stack*` aliases in `gitconfig` call `~/.config/git/stack.sh`. A layer is
any local branch between the stack base and `HEAD`, so run them from the top
layer. You name the base each time you restack; `git stack-restack <base>`
saves it as `git config stack.base` (default `master`), and the other aliases
read it from there. It is per repo, so every worktree of the repo shares it.

A **stray** is a ref holding commits the stack lacks: `origin/<layer>` with a
commit you never had locally (a GitHub "Commit suggestion"), or a local branch
that forked off a layer. Restack, fixup and absorb refuse to run while a stray
exists, so adopt strays first (restack adopts the ones GitHub only rebased
itself; see below). Those three and adopt also refuse when any local
branch sits above `HEAD`, when a layer is checked out in another worktree (the
rebase would skip it), or when the stack has merge commits. A branch forked off
the top layer's tip is flagged as a stray but cannot be adopted, because it
sits above `HEAD`; switch to it instead, since it is the new top.

| Alias | What it does |
| ----- | ------------ |
| `git stack` | Lists the layers bottom to top with each one's commit count and `+/-` lines against the layer below ("same commit as" for an empty layer), then flags every stray with the `stack-adopt` command for it. Read-only. Run from a lower layer, it reports the layers above you as strays. |
| `git stack-restack <base>` | Fetches origin, fast-forwards the local `<base>` to `origin/<base>`, saves it as `stack.base`, then moves every layer onto it with one `rebase --update-refs`. Pass the current base to pick up new commits, or a new one to move the stack, e.g. onto `master` once its integration branch merges. `<base>` must be a local branch with a copy on origin, and not the one checked out. It refuses to move off an old base that is not yet merged into `<base>` (checking `origin/<old>` if you deleted it locally), since the rebase would rewrite the old base's commits into the stack and `stack-push` would force-push them. It does not stop you from naming one of your layers, which drops it and the layers below from the stack; restacking back is then refused for the same reason, so undo it with the `git config stack.base <real base>` the error prints. The fetch and fast-forward come first, so a refused restack has usually still fast-forwarded `<base>`. `stack.base` changes once the rebase finishes or stops on a conflict (the error then says how to back out), not when the rebase fails to start. It skips the fast-forward when `<base>` already matches `origin/<base>`, so `<base>` can stay checked out in another worktree; when it is behind there, it prints the `git -C <worktree> merge --ff-only` to run, and when it has commits origin lacks, it asks you to push it first. Before rebasing it adopts every `origin/<layer>` that holds nothing new once `<base>`'s commits count (what GitHub leaves after merging a PR in a GitHub stack), so a merged batch needs only restack and push; a reviewer's commit still stops it for a manual `stack-adopt`. |
| `git stack-push` | Pushes every layer with `-u` in one atomic push with `--force-with-lease --force-if-includes`: all layers or none, and never over a remote commit you haven't seen. Extra options go to `git push`; branch names don't, since they land before `origin`. |
| `git stack-fixup <layer>` | Commits the staged changes as a fixup of that layer's tip, then autosquashes and restacks everything above it. Use it for new files, or when you want to pick the layer yourself. |
| `git stack-absorb` | Runs `git absorb`: each staged hunk becomes a fixup of the commit that last touched those lines, even another author's, then autosquashes. Needs `absorb.fixupTargetAlwaysSHA=true` because the stack repeats subjects. It can pick a lower layer when the fix belongs higher; use `stack-fixup` then. |
| `git stack-adopt <branch\|origin/branch>` | Pulls a stray's commits into the right layer. For `origin/<layer>` it skips every version of the layer you have had, so only the reviewer's commits land on that layer. A forked local branch becomes a new layer at its fork point. Run `git stack` afterwards. |

lazygit binds them in the Local branches panel (`ctrl+a` works in Files too):

| Key | Runs |
| --- | ---- |
| `ctrl+l` | `git stack`, full screen |
| `ctrl+r` | a menu of your local branches (current base first, then most recent, with layers labelled; `/` searches, Enter twice picks), then `git stack-restack` onto the one you pick |
| `B` | the same menu, then `git config stack.base` to the one you pick (no fetch, no rebase) and `git stack`; use it to undo restacking onto one of your layers |
| `ctrl+u` | `git stack-push`, after a confirm |
| `ctrl+f` | `git stack-fixup` on the selected branch, after a confirm |
| `ctrl+a` | `git stack-absorb` |
| `ctrl+b` | a menu of the strays `git stack` reports, then `git stack-adopt` on the one you pick |

`ctrl+r` and `ctrl+u` replace lazygit's recent-repos and scroll-up keys in that
panel only.

## Review workflow

One warm nvim per git worktree, Claude Code in a tmux pane beside it, and
review of both Claude's changes and teammates' PRs without leaving nvim.

**Warm nvim.** The first nvim with a UI in a worktree listens on a socket named
after the worktree root (`lua/config/worktree_server.lua`). `nvo [+LINE] FILE`
opens the file in that nvim and switches tmux to its pane, or starts a fresh
nvim when the worktree has none. hunk's `e` and lazygit's `e` both go through
it, so neither cold-starts Roslyn. hunk only passes the line to an editor named
`nvim`, so zshrc's `hunk` function points `$EDITOR` at the
`~/.local/share/nvo/nvim` symlink. `$EDITOR` itself stays plain `nvim`, so
`git commit` still waits for you.

**Claude Code** runs as the CLI in a tmux pane in the same worktree, in
`acceptEdits` mode (`claude --permission-mode acceptEdits`, or `shift+tab`) so
edits land without a prompt. Run `/ide` once to connect it to the nvim
(claudecode.nvim): Claude then sees your selection and diagnostics.
Buffers reload on their own when Claude edits files (`lua/config/reload.lua`).
Its pane can sit in nvim's window or in a window of its own; comments find it
either way. Sharing a window, `prefix z` zooms one pane full screen and
`prefix ;` flips to the other while staying zoomed (a `Z` after the window name
marks it). `<leader>Cf` and `nvo` keep the zoom too.

**Reviewing Claude's changes.** `<leader>rr` opens the uncommitted changes in a
codediff tab. The right side is the real file, so the LSP works there. Press
`i` on a line or a visual range to comment. Each comment goes straight into the
Claude pane as a `[review] path:lines (Type)` message (`lua/config/review_bridge.lua`),
and `claude/CLAUDE.md` tells Claude to address it and reply `addressed: …`.
`q` closes the review and copies all comments to the clipboard as markdown; it
never sends them again. The diff follows Claude's edits on its own; `R` (or
`<leader>rR`) reloads every changed buffer and redoes the file list and diff
right away.

Both reviews share one set of keys (`lua/config/review_keys.lua`): the single
keys in the diff are the same, and each `<leader>r` key acts on whichever
review the cursor is in.

**Reviewing a teammate's PR.** Run `pr` (zsh alias for `pr-review`) with no
number, or press `<leader>rP` in nvim, which runs it in a tmux popup, to pick
from the open PRs. Yours are left out, the ones that request your review are
starred and listed first, and the preview shows each PR's description. Picking
one (or `pr <number>`) checks it out on a `review/<number>` branch in one
dedicated worktree (`<repo>-worktrees/review`), then opens it in that
worktree's warm nvim with `:Octo pr edit`. Your other worktrees never change
branch. `tab` in the list switches to your own
open PRs and back: each shows its review decision, draft or ready, checks and
whether GitHub would merge it now. One of yours opens without a checkout, and
on its page `<leader>rm` merges it and `<leader>rD` moves it between draft and
ready. Once you are in that nvim you stay there: `q` on a PR's page closes it
and shows the list again in a float (as does `<leader>rP`), picking another
checks it out and opens it in place, and `<Esc>` on the list leaves you where
you were. Octo's `use_local_fs` puts the real checked-out files on the right side
of the review, so Roslyn works there too.

Octo in one pass:

1. The PR buffer is the PR's GitHub page as text: description, commits,
   checks, comments and reviews. It is editable, and `:w` there pushes your
   edits to the description or to your comments on GitHub, so leave it alone
   unless you mean that.
2. `<leader>rp` in the PR buffer starts a review (or resumes your pending
   one). A review is a tab: the changed files in a panel, then a diff with the
   base on the left and the PR's version on the right.
3. Comments you add are pending: GitHub stores them as a draft review that only
   you can see. `i` on a line (`<leader>ra` on a visual range too) opens a
   comment buffer; write it and `:w` to add it to the draft. `<leader>rs` does the
   same with a `suggestion` block holding the selected lines, so you can edit
   them into the code you'd suggest; GitHub then shows an "Apply suggestion"
   button.
4. Keep the cursor on a line with a thread to see it. Its buffer takes replies
   (`<leader>ra`), deletes (`<leader>rd`) and resolves (`<leader>rt`). To edit
   a comment of yours, change its text there and `:w`.
5. `M` marks the file as viewed on GitHub and goes to the next unviewed one;
   `<Tab>` and `<S-Tab>` skip viewed files, `]f` and `[f` do not. A file the
   author changes after you marked it comes back as unviewed.
6. `C` (or `<leader>rx`) submits: type the summary, press `<Esc>`, then `<C-a>`
   approves, `<C-r>` requests changes and `<C-m>` comments. That is the moment
   it all posts. `<leader>rX` throws the draft away instead, after a confirm.
7. `q` closes the review tab and puts you back in the PR buffer. The draft
   stays on GitHub, and `<leader>rp` there picks it up again later.

| Keys | Where | What |
| ---- | ----- | ---- |
| `<leader>rr` / `rb` / `rc` | anywhere | Review working tree / branch vs its base / picked commits (Claude's changes) |
| `<leader>rP` | anywhere | Pick a PR, check it out in the review worktree and open it there |
| `<leader>rp` | PR buffer | Start or resume the PR review |
| `<leader>gp` / `gP` | anywhere | Browse / search PRs in Octo (opens them in this nvim) |
| `i` | either diff | Comment on the line (Claude's diff: on a visual range too) |
| `<Tab>` `<S-Tab>`, `]f` `[f` | either diff | Next/prev unreviewed file, next/prev file |
| `M` | either review | Mark file reviewed (PR: viewed on GitHub) and go to the next; unmark if marked |
| `]n` `[n`, `]c` `[c` | either diff | Next/prev comment, next/prev change |
| `f`, `gf`, `R` | either diff | File panel, open the file in a normal tab, reload buffers and refresh |
| `C`, `q` | either diff | Export comments / submit the PR review, close the review |
| `F`, `e`, `d`, `c`, `t`, `gR` | Claude's diff | Comment on file, edit, delete, list comments, inline/split, readonly off/on |
| `<leader>ra` / `rs` | either review, any file | Comment / suggestion here (visual too); in a PR thread, reply |
| `<leader>re` / `rd` / `rl` | either review, any file | Edit, delete, list comments (PR: delete in the thread buffer, edit by `:w` there) |
| `<leader>rv` / `rR` | either review | Same as `M` / `R` |
| `<leader>rx` / `rX` | either review | Export / clear Claude's comments; submit / discard the PR review |
| `<leader>rt` / `rT` | PR thread | Resolve / unresolve |
| `<leader>rm` / `rD` | PR page | Merge (asks merge commit, squash or rebase) / switch between draft and ready for review |
| `<leader>rL` | anywhere | Turn live sending to Claude off or on |
| `<leader>Cs` / `Cb` | visual / normal | Send selection / buffer to Claude as context |
| `<leader>Cf` | anywhere | Focus the Claude pane |
| `<leader>Ca` / `Cd` | Claude diff | Accept / deny (only when Claude asks before edits) |
| `<C-a>` / `<C-r>` / `<C-m>` | PR submit window | Approve / request changes / comment |
| `<C-b>`, `<C-r>`, `q` | PR buffer | Open in browser, reload, close the PR and go back to the PR list |
| `<leader>?` | any octo buffer | List every key octo set in this buffer, with what it does |

`<localleader>` is `\`. Claude keys are under `<leader>C` because harpoon owns
`<leader>a`, and review keys skip `<leader>rn`, which is rename in C# buffers.
Octo's remaining `<localleader>` keys (labels, assignees, reactions, quoted
reply) are buffer-local, and the PR buffer only gets them once the PR has
loaded. While a review is open its single keys (`i`, `f`, `R`, `C`, `q`)
replace Vim's own on both sides of the diff, the real file included, and go
back when it closes. Octo has no help screen of its own, but it gives every
key a description, so LazyVim's `<leader>?` (which-key's buffer keymaps) lists
them all for whichever octo buffer you are in. Outside the review worktree, answer No when octo offers to
check out the PR branch: it would switch the branch of the worktree you're
working in. In a PR buffer octo also maps `<leader>qa` to approve the PR on the
spot.

## Extra tooling

Handy install commands for a fresh machine.

### macOS

```bash
brew install nvim
brew install zoxide   # smarter cd (zshrc aliases `cd` to it)
brew install eza      # modern ls (zshrc aliases ls/ll/tree to it)
dotnet tool install -g EasyDotnet
brew tap omnisharp/omnisharp-roslyn
brew update
brew install --cask font-jetbrains-mono-nerd-font
```

### Linux

```bash
# neovim
curl -LO https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz
sudo rm -rf /opt/nvim-linux-x86_64
sudo tar -C /opt -xzf nvim-linux-x86_64.tar.gz
export PATH="$PATH:/opt/nvim-linux-x86_64/bin"

# node + npm (via nvm)
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh | bash
nvm install node
nvm use node
npm install tree-sitter-cli

# ripgrep
curl -LO https://github.com/BurntSushi/ripgrep/releases/download/14.1.1/ripgrep_14.1.1-1_amd64.deb
sudo dpkg -i ripgrep_14.1.1-1_amd64.deb

# lazygit
go install github.com/jesseduffield/lazygit@latest

# zoxide (smarter cd; zshrc aliases `cd` to it)
curl -sSfL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh

# eza (modern ls; zshrc aliases ls/ll/tree to it)
cargo install eza   # or: apt install eza  (on recent Debian/Ubuntu)
```
