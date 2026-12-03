-- One warm nvim per git worktree. The first nvim with a UI in a worktree
-- listens on a socket whose path is derived from the worktree root, so `nvo`
-- (dotfiles/bin/nvo) can open files from hunk, lazygit or the shell in the
-- instance that already has Roslyn and the solution loaded, instead of
-- cold-starting another one for 15-20s.
--
-- socket_for() must stay in sync with socket_for() in bin/nvo: same directory
-- fallbacks, same realpath, same sha256 prefix of the root with no newline.
local M = {}

local function nonempty(value)
  return value ~= nil and value ~= "" and value or nil
end

function M.socket_for(root)
  local dir = (nonempty(vim.env.XDG_RUNTIME_DIR) or nonempty(vim.env.TMPDIR) or "/tmp"):gsub("/+$", "")
  return ("%s/nvim-wt-%s.sock"):format(dir, vim.fn.sha256(root):sub(1, 12))
end

function M.worktree_root(path)
  -- `.git` is a file in a linked worktree; vim.fs.root matches it either way.
  local root = vim.fs.root(path, ".git")
  -- git rev-parse --show-toplevel (what nvo hashes) resolves symlinks.
  return root and vim.uv.fs_realpath(root) or nil
end

function M.start()
  local root = M.worktree_root(vim.fn.getcwd())
  if not root then
    return
  end
  local socket = M.socket_for(root)
  if vim.uv.fs_stat(socket) then
    local is_owned = pcall(function()
      vim.fn.chanclose(vim.fn.sockconnect("pipe", socket, { rpc = true }))
    end)
    if is_owned then
      return
    end
    -- Left behind by an nvim that crashed.
    os.remove(socket)
  end
  if pcall(vim.fn.serverstart, socket) then
    vim.g.worktree_socket = socket
  end
end

local function is_file_window(win)
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.api.nvim_win_get_config(win).relative == "" and vim.bo[buf].buftype == "" and not vim.wo[win].diff
end

-- Called by nvo over the socket. Returns the tmux pane this nvim runs in, so
-- nvo can bring it to the front.
function M.open(path, line)
  vim.schedule(function()
    -- A focused float (Snacks lazygit, a picker) would otherwise get the file.
    -- Closing Snacks' lazygit float only hides it; lazygit keeps running.
    local current_win = vim.api.nvim_get_current_win()
    if vim.api.nvim_win_get_config(current_win).relative ~= "" then
      pcall(vim.api.nvim_win_close, current_win, false)
    end
    -- Don't replace a terminal, a picker or a review diff pane with the file.
    if not is_file_window(vim.api.nvim_get_current_win()) then
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if is_file_window(win) then
          vim.api.nvim_set_current_win(win)
          break
        end
      end
    end
    vim.cmd.stopinsert()
    vim.cmd("drop " .. vim.fn.fnameescape(path))
    if line and line > 0 then
      vim.api.nvim_win_set_cursor(0, { math.min(line, vim.api.nvim_buf_line_count(0)), 0 })
      vim.cmd("normal! zz")
    end
  end)
  return vim.env.TMUX_PANE or ""
end

return M
