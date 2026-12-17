-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

local opt = vim.opt
opt.smoothscroll = false
opt.scrolloff = 5
opt.sidescrolloff = 5

-- Enable 24-bit truecolor (needed for correct colors inside tmux).
opt.termguicolors = true

-- Yanks go to the Mac pasteboard (pbcopy) and, inside tmux, also to a tmux
-- buffer with -w, which makes tmux send OSC 52 to the active client. That is
-- what gets a yank onto the laptop's clipboard when this Mac is reached over
-- SSH: pbcopy alone only fills this Mac's pasteboard. (nvim's own OSC 52,
-- forwarded by tmux from the pane, did not reach the laptop; load-buffer -w
-- did.) Pastes still read pbpaste, because OSC 52 reads are unsupported or
-- prompt in most terminals.
local function copy_to_clipboards(lines)
  local text = table.concat(lines, "\n")
  vim.system({ "pbcopy" }, { stdin = text })
  if vim.env.TMUX then
    vim.system({ "tmux", "load-buffer", "-w", "-" }, { stdin = text })
  end
end
local function paste_from_pasteboard()
  local pasted = vim.system({ "pbpaste" }, { text = true }):wait().stdout or ""
  return vim.split(pasted, "\n", { plain = true })
end
-- LazyVim turns clipboard sync off whenever SSH_CONNECTION is set, and tmux
-- copies that into every pane once a client attaches over SSH, so plain `y`
-- never reached any clipboard. The provider above handles SSH itself.
opt.clipboard = "unnamedplus"
vim.g.clipboard = {
  name = "pbcopy+tmux",
  copy = { ["+"] = copy_to_clipboards, ["*"] = copy_to_clipboards },
  paste = { ["+"] = paste_from_pasteboard, ["*"] = paste_from_pasteboard },
}

-- Pin LazyVim's "Root Dir" to the working directory. By default LazyVim
-- re-detects a root per buffer (LSP workspace, then .git / root patterns), so
-- in this multi-root repo (SSHManWeb .sln, .github/workflows, infrastructure/)
-- the scope of <leader>ff / <leader>e keeps snapping to whatever project the
-- current file belongs to. Forcing { "cwd" } keeps those keys anchored at the
-- repo top; use the scoped maps in keymaps.lua to dip into a subtree.
vim.g.root_spec = { "cwd" }

-- Listen on this worktree's socket so `nvo` reuses this instance. UIEnter
-- rather than now, so headless and embedded nvims never claim it.
vim.api.nvim_create_autocmd("UIEnter", {
  once = true,
  callback = function()
    require("config.worktree_server").start()
  end,
})

-- Treat Hugo layouts as Go templates rather than plain HTML. Loaded from here
-- because `config.options` runs before any buffer is read, so the filetype
-- pattern and its FileType autocmd are in place for the first file opened.
require("config.gohtmltmpl")
