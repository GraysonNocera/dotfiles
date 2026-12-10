-- Reload buffers that changed on disk (e.g. an AI agent editing many files at
-- once) and make the LSP re-diagnose everything afterwards.
--
-- Gotchas this works around:
--   1. A bare `:checktime` only checks buffers shown in a window; hidden
--      buffers are skipped. Only `:checktime {bufnr}` checks a hidden one, so
--      we loop over every loaded buffer.
--   2. Pull diagnostics (Roslyn) are only re-requested for a buffer when that
--      buffer itself changes. If B gains a function that A calls, A keeps the
--      stale "undefined" error until A is touched. So after any reload every
--      LSP-attached buffer is re-diagnosed: the shown ones at once, hidden ones
--      when you next enter them. Re-pulling every hidden buffer on each agent
--      write froze nvim once a review had opened dozens of them.
--   3. Several agents writing at once reload many files per pass, so the
--      whole pass is reported as one toast that updates in place, not a toast
--      per file stacking over the window.
local M = {}

local reloaded_files = {}
local is_report_scheduled = false

local function refresh_buffer_diagnostics(bufnr)
  vim.b[bufnr].diagnostics_stale = nil
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/diagnostic" })) do
    -- Private API, but it's exactly what Neovim calls on didChange.
    pcall(vim.lsp.diagnostic._refresh, bufnr, client.id)
  end
end

local function refresh_diagnostics()
  for _, client in ipairs(vim.lsp.get_clients({ method = "textDocument/diagnostic" })) do
    for bufnr in pairs(client.attached_buffers) do
      local is_shown = #vim.fn.win_findbuf(bufnr) > 0
      if is_shown then
        refresh_buffer_diagnostics(bufnr)
      else
        vim.b[bufnr].diagnostics_stale = true
      end
    end
  end
end

local function report_reloaded_files()
  is_report_scheduled = false
  if #reloaded_files == 0 then
    return
  end
  local shown_names = vim.list_slice(reloaded_files, 1, 5)
  local message = table.concat(shown_names, "\n")
  if #reloaded_files > #shown_names then
    message = message .. ("\n…and %d more"):format(#reloaded_files - #shown_names)
  end
  vim.notify(message, vim.log.levels.INFO, { id = "reload_changed_buffers", title = "Reloaded from disk" })
  reloaded_files = {}
  refresh_diagnostics()
end

vim.api.nvim_create_autocmd("FileChangedShellPost", {
  group = vim.api.nvim_create_augroup("reload_changed_buffers", { clear = true }),
  callback = function(args)
    -- A file that is gone counts as changed on every checktime, from here or
    -- from any plugin's own, so it is reported once per buffer, not each time.
    if not vim.uv.fs_stat(vim.api.nvim_buf_get_name(args.buf)) then
      if not vim.b[args.buf].reported_deleted_on_disk then
        vim.b[args.buf].reported_deleted_on_disk = true
        vim.notify("Deleted on disk: " .. vim.fn.fnamemodify(args.file, ":~:."), vim.log.levels.WARN)
      end
      return
    end
    vim.b[args.buf].reported_deleted_on_disk = nil
    table.insert(reloaded_files, vim.fn.fnamemodify(args.file, ":~:."))
    -- Reloads come from our pass and from other plugins' checktime alike;
    -- report once after whichever pass is running finishes.
    if not is_report_scheduled then
      is_report_scheduled = true
      vim.schedule(report_reloaded_files)
    end
  end,
})

-- A buffer whose file is gone (the branch changed under it, e.g. the review
-- worktree moving to the next PR) counts as changed on every checktime, so it
-- would notify again each time. One nobody is looking at is closed instead;
-- one that is shown or has unsaved edits is left alone.
local function check_buffer(bufnr)
  if vim.uv.fs_stat(vim.api.nvim_buf_get_name(bufnr)) then
    vim.cmd("checktime " .. bufnr)
    return
  end
  local is_hidden = #vim.fn.win_findbuf(bufnr) == 0
  if is_hidden and not vim.bo[bufnr].modified then
    pcall(vim.api.nvim_buf_delete, bufnr, {})
  end
end

function M.reload()
  if vim.fn.mode() == "c" then
    return
  end
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].buftype == "" and vim.api.nvim_buf_get_name(bufnr) ~= "" then
      check_buffer(bufnr)
    end
  end
  local current_bufnr = vim.api.nvim_get_current_buf()
  if vim.b[current_bufnr].diagnostics_stale then
    refresh_buffer_diagnostics(current_bufnr)
  end
end

return M
