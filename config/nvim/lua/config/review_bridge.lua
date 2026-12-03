-- Sends each review.nvim comment to the Claude Code CLI in this worktree's
-- tmux pane the moment it is written, so Claude can address it while it keeps
-- working. review.nvim itself only exports in batches (C, q), but every
-- comment it creates or edits goes through review.store.add / update, so
-- setup() wraps those two. The batch export still copies everything to the
-- clipboard; it never sends, so nothing reaches Claude twice.
--
-- ~/.claude/CLAUDE.md (dotfiles/claude/CLAUDE.md) tells Claude what a
-- `[review] path:lines` message is and how to answer it.
local M = {}

M.is_live = true

local SNIPPET_MAX_LINES = 40

local has_warned_no_pane = false

local function tmux(args, stdin)
  return vim.system(vim.list_extend({ "tmux" }, args), { stdin = stdin, text = true }):wait()
end

-- tmux shows the native CLI under its versioned binary name (2.1.280).
local function is_claude_command(command)
  return command == "claude" or command:match("^%d+%.%d+%.%d+$") ~= nil
end

local function worktree_root()
  return require("config.worktree_server").worktree_root(vim.fn.getcwd())
end

local function is_inside(path, root)
  return path == root or path:sub(1, #root + 1) == root .. "/"
end

-- The Claude pane working in this worktree, preferring one in nvim's own
-- tmux window.
function M.find_claude_pane()
  local root = worktree_root()
  if not vim.env.TMUX or not root then
    return nil
  end
  local own_window = vim.env.TMUX_PANE
      and vim.trim(tmux({ "display-message", "-p", "-t", vim.env.TMUX_PANE, "#{window_id}" }).stdout or "")
    or ""
  local pane_listing =
    tmux({ "list-panes", "-a", "-F", "#{pane_id}\t#{window_id}\t#{pane_current_command}\t#{pane_current_path}" })
  if pane_listing.code ~= 0 then
    return nil
  end
  local matching_pane
  for pane_line in vim.gsplit(pane_listing.stdout, "\n", { trimempty = true }) do
    local pane_id, window_id, command, pane_path = unpack(vim.split(pane_line, "\t", { plain = true }))
    local real_pane_path = pane_path and vim.uv.fs_realpath(pane_path)
    if command and is_claude_command(command) and real_pane_path and is_inside(real_pane_path, root) then
      if window_id == own_window then
        return pane_id
      end
      matching_pane = matching_pane or pane_id
    end
  end
  return matching_pane
end

function M.focus_claude_pane()
  local pane = M.find_claude_pane()
  if not pane then
    return vim.notify("No Claude Code pane found for this worktree", vim.log.levels.WARN)
  end
  tmux({ "switch-client", "-t", pane })
  tmux({ "select-window", "-t", pane })
  -- -Z: a zoomed window stays zoomed, now on Claude (see tmux.conf).
  tmux({ "select-pane", "-Z", "-t", pane })
end

local paste_count = 0

function M.send(text)
  local pane = M.find_claude_pane()
  if not pane then
    if not has_warned_no_pane then
      has_warned_no_pane = true
      vim.notify("No Claude Code pane in this worktree; comments are kept for the export (C / q)", vim.log.levels.WARN)
    end
    return false
  end
  has_warned_no_pane = false
  paste_count = paste_count + 1
  local buffer_name = ("nvim-review-%d-%d"):format(vim.fn.getpid(), paste_count)
  tmux({ "load-buffer", "-b", buffer_name, "-" }, text)
  -- -p pastes in bracketed-paste mode, so the newlines in a comment don't
  -- submit it early; -d deletes the tmux buffer afterwards.
  tmux({ "paste-buffer", "-p", "-d", "-b", buffer_name, "-t", pane })
  -- Claude needs a moment to finish taking the paste before Enter submits it.
  vim.defer_fn(function()
    tmux({ "send-keys", "-t", pane, "Enter" })
  end, 150)
  return true
end

local function relative_path(file, root)
  if file:sub(1, 1) == "/" then
    local real_file = vim.uv.fs_realpath(file) or file
    if is_inside(real_file, root) then
      return real_file:sub(#root + 2)
    end
  end
  return file
end

local function snippet_lines(absolute_path, first_line, last_line)
  local bufnr = vim.fn.bufnr(absolute_path)
  local lines
  if bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) then
    lines = vim.api.nvim_buf_get_lines(bufnr, first_line - 1, last_line, false)
  elseif vim.uv.fs_stat(absolute_path) then
    lines = vim.list_slice(vim.fn.readfile(absolute_path, "", last_line), first_line, last_line)
  else
    return {}
  end
  if #lines > SNIPPET_MAX_LINES then
    local omitted_count = #lines - SNIPPET_MAX_LINES
    lines = vim.list_slice(lines, 1, SNIPPET_MAX_LINES)
    table.insert(lines, ("… %d more lines"):format(omitted_count))
  end
  return lines
end

-- [review] SSHManWeb/Foo.cs:42-48 (Issue)
-- <comment>
-- ```cs
-- <the commented lines>
-- ```
function M.format(comment, is_edit)
  local root = worktree_root() or vim.fn.getcwd()
  local file = relative_path(comment.file, root)
  local kind = comment.type:sub(1, 1):upper() .. comment.type:sub(2)
  local is_old_side = comment.side == "old"
  local qualifiers = { kind }
  if is_edit then
    table.insert(qualifiers, "edited")
  end

  local location
  if comment.line == 0 then
    location = file
    table.insert(qualifiers, "whole file")
  else
    -- `~` is review.nvim's marker for the old (left) side of the diff.
    local line_range = tostring(comment.line)
    if comment.line_end then
      line_range = line_range .. "-" .. comment.line_end
    end
    location = ("%s:%s%s"):format(file, is_old_side and "~" or "", line_range)
    if is_old_side then
      table.insert(qualifiers, "on removed code, old side of the diff")
    end
  end

  local message = {
    ("[review] %s (%s)"):format(location, table.concat(qualifiers, ", ")),
    comment.text,
  }
  -- Old-side lines are not on disk, so only the new side gets a snippet.
  if comment.line > 0 and not is_old_side then
    local lines = snippet_lines(root .. "/" .. file, comment.line, comment.line_end or comment.line)
    if #lines > 0 then
      table.insert(message, "```" .. (vim.filetype.match({ filename = file }) or ""))
      vim.list_extend(message, lines)
      table.insert(message, "```")
    end
  end
  return table.concat(message, "\n")
end

function M.toggle_live()
  M.is_live = not M.is_live
  vim.notify(("Live review comments to Claude: %s"):format(M.is_live and "on" or "off"))
end

function M.setup()
  local store = require("review.store")
  local add_comment = store.add
  local update_comment = store.update

  store.add = function(...)
    local comment = add_comment(...)
    if M.is_live and comment then
      M.send(M.format(comment, false))
    end
    return comment
  end

  store.update = function(id, text, new_type)
    local previous = store.get(id)
    local previous_text, previous_type = previous and previous.text, previous and previous.type
    local updated = update_comment(id, text, new_type)
    local comment = store.get(id)
    local has_changed = comment and (comment.text ~= previous_text or comment.type ~= previous_type)
    if M.is_live and has_changed then
      M.send(M.format(comment, true))
    end
    return updated
  end
end

return M
