-- Hunk count of the file shown in a codediff review tab, kept current as files
-- change. codediff only says "Hunk 2 of 5" when ]h/[h moves the cursor.
local function codediff_session()
  if not package.loaded["codediff"] then
    return nil
  end
  return require("codediff.ui.lifecycle").get_session(vim.api.nvim_get_current_tabpage())
end

local function hunk_under_cursor(session, hunks)
  local current_win = vim.api.nvim_get_current_win()
  local side
  if current_win == session.original_win then
    side = "original"
  elseif current_win == session.modified_win then
    side = "modified"
  else
    return nil
  end
  local cursor_line = vim.api.nvim_win_get_cursor(current_win)[1]
  for hunk_index, hunk in ipairs(hunks) do
    local hunk_lines = hunk[side]
    -- A pure deletion or insertion is empty on one side; it still sits on
    -- its start line there.
    local last_line = math.max(hunk_lines.start_line, hunk_lines.end_line - 1)
    if cursor_line >= hunk_lines.start_line and cursor_line <= last_line then
      return hunk_index
    end
  end
  return nil
end

local function codediff_hunk_status()
  local session = codediff_session()
  local diff_result = session and session.stored_diff_result
  if not diff_result then
    return ""
  end
  local hunks = diff_result.changes
  local hunk_count = #hunks
  if hunk_count == 0 then
    return "no hunks"
  end
  local hunk_index = hunk_under_cursor(session, hunks)
  if hunk_index then
    return ("hunk %d/%d"):format(hunk_index, hunk_count)
  end
  return ("%d %s"):format(hunk_count, hunk_count == 1 and "hunk" or "hunks")
end

return {
  "nvim-lualine/lualine.nvim",
  opts = function(_, opts)
    table.insert(opts.sections.lualine_x, 1, {
      codediff_hunk_status,
      cond = function()
        return codediff_session() ~= nil
      end,
    })
  end,
}
