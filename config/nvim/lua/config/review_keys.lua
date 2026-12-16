-- One set of review keys for both review tools: review.nvim (Claude's local
-- changes, in a codediff tab) and Octo (a teammate's PR). The <leader>r keys
-- in lua/plugins/review.lua call these, and each picks the tool from where
-- the cursor is: an Octo review tab or octo buffer means Octo, anything else
-- means review.nvim. lua/plugins/octo.lua puts the same single keys on Octo's
-- review diff that review.nvim has on its own (i, r, <Tab>, R, C, q ...).
local M = {}

-- Octo's approve action, kept by setup_octo_actions before it is replaced.
local octo_approve_pr

-- Progress messages take the place of the one before instead of stacking up
-- when files are marked quickly. Warnings stay separate until they time out.
-- Snacks' notifier (what vim.notify is here) replaces by `id`. The `replace`
-- and on_close tracking below is for nvim-notify, which is no longer
-- installed; it is harmless under Snacks.
local PROGRESS_NOTIFICATION_ID = "review_keys_progress"
local open_progress_notification

local function notify_progress(send_notification, message, options)
  local progress_options = vim.tbl_extend("keep", options or {}, { id = PROGRESS_NOTIFICATION_ID })
  progress_options.replace = open_progress_notification
  local this_notification
  progress_options.on_close = function()
    if open_progress_notification == this_notification then
      open_progress_notification = nil
    end
  end
  this_notification = send_notification(message, vim.log.levels.INFO, progress_options)
  open_progress_notification = type(this_notification) == "table" and this_notification or nil
end

local function notify(message, level)
  if level == nil or level == vim.log.levels.INFO then
    return notify_progress(vim.notify, message, { title = "review" })
  end
  vim.notify(message, level, { title = "review" })
end

-- The Octo review in this tab, without loading Octo when it isn't in use.
local function octo_review()
  if not package.loaded["octo.reviews"] then
    return nil
  end
  return require("octo.reviews").get_current_review()
end

local function is_octo_buffer()
  return vim.bo.filetype == "octo"
end

local function leave_visual_mode()
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
end

-- The selected lines while still in Visual mode, nil in Normal mode.
local function visual_line_range()
  local mode = vim.fn.mode()
  if mode ~= "v" and mode ~= "V" and mode ~= "\22" then
    return nil
  end
  local first_line, last_line = vim.fn.line("v"), vim.fn.line(".")
  if first_line > last_line then
    first_line, last_line = last_line, first_line
  end
  return first_line, last_line
end

-- The id of your own unsubmitted review on the buffer's PR, nil without one.
local function draft_review_id(buffer)
  if not vim.g.octo_viewer then
    return nil
  end
  local draft_review_lookup = vim
    .system({
      "gh",
      "api",
      "--paginate",
      ("repos/%s/pulls/%d/reviews"):format(buffer.repo, buffer.number),
      "--jq",
      ('.[] | select(.state == "PENDING" and .user.login == "%s") | .id'):format(vim.g.octo_viewer),
    }, { text = true })
    :wait(5000)
  if draft_review_lookup.code ~= 0 then
    return nil
  end
  return vim.trim(draft_review_lookup.stdout or ""):match("^%d+")
end

-- A reply to a review thread from the PR buffer posts straight away, and
-- GitHub answers that with "Validation Failed (HTTP 422)" while you have a
-- draft review on the PR, even an empty one left behind by closing a review
-- tab. Octo only finds out on :w, after the reply is written.
local function is_reply_blocked_by_draft_review()
  local octo_utils = require("octo.utils")
  local buffer = octo_utils.get_current_buffer()
  local is_thread_in_pr_buffer = buffer
    and buffer:isPullRequest()
    and not buffer:isReviewThread()
    and not octo_utils.is_blank(buffer:get_thread_at_cursor())
  if not is_thread_in_pr_buffer then
    return false
  end
  return draft_review_id(buffer) ~= nil
end

function M.add_comment(is_suggestion)
  if octo_review() and require("octo.utils").in_diff_window() then
    -- Octo reads the selection itself, so Visual mode has to still be on.
    return require("octo.reviews").add_review_comment(is_suggestion)
  end
  if is_octo_buffer() then
    if is_suggestion then
      return notify("A suggestion goes on a line of the review diff", vim.log.levels.WARN)
    end
    if is_reply_blocked_by_draft_review() then
      return notify(
        "You have a draft review on this PR, so GitHub refuses a direct reply (HTTP 422). "
          .. "Open the review (<leader>rp) and reply in the thread there, or discard it there (<leader>rX).",
        vim.log.levels.WARN
      )
    end
    -- In a thread this adds to the thread, which is GitHub's reply.
    return require("octo.commands").add_pr_issue_or_review_thread_comment()
  end
  if octo_review() then
    return notify("Put the cursor on a line of the review diff", vim.log.levels.WARN)
  end

  local comments = require("review.comments")
  local comment_type = is_suggestion and "suggestion" or nil
  local first_line, last_line = visual_line_range()
  if first_line then
    leave_visual_mode()
    comments.add_for_range(comment_type, first_line, last_line)
  else
    comments.add_at_cursor(comment_type)
  end
end

function M.edit_comment()
  if octo_review() or is_octo_buffer() then
    return notify("Octo comments are edited in their thread buffer, then :w")
  end
  require("review.comments").edit_at_cursor()
end

function M.delete_comment()
  if is_octo_buffer() then
    return require("octo.commands").delete_comment()
  end
  if octo_review() then
    return notify("Put the cursor on the comment in its thread buffer", vim.log.levels.WARN)
  end
  require("review.comments").delete_at_cursor()
end

function M.list_comments()
  if octo_review() then
    return vim.cmd("Octo review comments")
  end
  require("review.comments").list()
end

function M.set_thread_resolved(is_resolved)
  if not (octo_review() or is_octo_buffer()) then
    return notify("Only PR review threads can be resolved", vim.log.levels.WARN)
  end
  vim.cmd(is_resolved and "Octo thread resolve" or "Octo thread unresolve")
end

-- Hand the comments over: submit the PR review, or export Claude's.
function M.finish()
  if octo_review() then
    return vim.cmd("Octo review submit")
  end
  require("review").export()
end

function M.discard()
  if octo_review() then
    -- Octo asks before it deletes the draft.
    return vim.cmd("Octo review discard")
  end
  local choice = vim.fn.confirm("Clear every review comment and reviewed mark?", "&Yes\n&No", 2)
  if choice == 1 then
    require("review").clear()
  end
end

-- Octo: marking and moving between unviewed files ---------------------------
-- Octo's own versions do nothing while the file panel is hidden, mark the file
-- under the panel cursor instead of the one in the diff, and never move on.

local function octo_layout()
  return require("octo.reviews").get_current_layout()
end

local function viewed_file_count(layout)
  local viewed_count = 0
  for _, file in ipairs(layout.files) do
    if file.viewed_state == "VIEWED" then
      viewed_count = viewed_count + 1
    end
  end
  return viewed_count
end

function M.octo_select_file(step)
  local layout = octo_layout()
  if not layout or #layout.files == 0 then
    return
  end
  local file_index = (layout.selected_file_idx - 1 + step) % #layout.files + 1
  layout:set_current_file(layout.files[file_index])
end

-- Returns whether it moved.
function M.octo_select_unviewed_file(step)
  local layout = octo_layout()
  if not layout or #layout.files == 0 then
    return false
  end
  local file_count = #layout.files
  for offset = 1, file_count - 1 do
    local file_index = (layout.selected_file_idx - 1 + step * offset) % file_count + 1
    if layout.files[file_index].viewed_state ~= "VIEWED" then
      layout:set_current_file(layout.files[file_index])
      return true
    end
  end
  local current_file = layout:get_current_file()
  if current_file and current_file.viewed_state ~= "VIEWED" then
    notify("No other unviewed files")
  else
    notify(("All files viewed (%d/%d)"):format(file_count, file_count))
  end
  return false
end

-- Marks the file as viewed on GitHub and goes to the next unviewed one, or
-- unmarks it and stays. In the file panel it acts on the row under the cursor
-- and stays in the panel.
function M.octo_toggle_viewed()
  local layout = octo_layout()
  if not layout then
    return
  end
  local is_panel_focused = layout.file_panel:is_focused()
  local file
  if is_panel_focused then
    file = layout.file_panel:get_file_at_cursor()
  else
    file = layout:get_current_file()
  end
  if not file then
    return
  end

  local gh = require("octo.gh")
  local mutations = require("octo.gh.mutations")
  local is_marking = file.viewed_state ~= "VIEWED"
  gh.api.graphql({
    query = is_marking and mutations.mark_file_as_viewed or mutations.unmark_file_as_viewed,
    F = { path = file.path, pullRequestId = file.pull_request.id },
    opts = {
      cb = gh.create_callback({
        failure = require("octo.utils").print_err,
        success = function()
          file.viewed_state = is_marking and "VIEWED" or "UNVIEWED"
          layout.file_panel:render()
          layout.file_panel:redraw()
          notify(
            ("%s %s (%d/%d viewed)"):format(
              is_marking and "Viewed" or "Unmarked",
              file.path,
              viewed_file_count(layout),
              #layout.files
            )
          )
          -- GitHub answers a moment later; only move on if this file is
          -- still the one on screen.
          local is_still_shown = octo_layout() == layout and layout:get_current_file() == file
          if is_marking and not is_panel_focused and is_still_shown then
            M.octo_select_unviewed_file(1)
          end
        end,
      }),
    },
  })
end

function M.toggle_reviewed()
  if octo_review() then
    return M.octo_toggle_viewed()
  end
  local explorer = require("review.hooks").get_explorer(vim.api.nvim_get_current_tabpage())
  if not explorer then
    return notify("No review open in this tab", vim.log.levels.WARN)
  end
  -- review.nvim notifies on its own; its messages replace each other too.
  local original_notify = vim.notify
  vim.notify = function(message, level, options)
    if level == nil or level == vim.log.levels.INFO then
      return notify_progress(original_notify, message, options)
    end
    return original_notify(message, level, options)
  end
  local succeeded, toggle_error = pcall(require("review.reviewed").toggle_current, explorer)
  vim.notify = original_notify
  if not succeeded then
    error(toggle_error, 0)
  end
end

function M.toggle_reviewed_or_move_to_middle()
  local has_review = octo_review() ~= nil
    or require("review.hooks").get_explorer(vim.api.nvim_get_current_tabpage()) ~= nil
  if has_review then
    return M.toggle_reviewed()
  end
  vim.cmd("normal! M")
end

-- Whether the cursor is in one of the two diff panes of a review, as opposed
-- to a thread buffer, a comment popup or any window outside a review, where
-- i and R have to stay Vim's own.
local function is_review_diff_window()
  local current_win = vim.api.nvim_get_current_win()
  if octo_review() then
    local layout = octo_layout()
    return current_win == layout.left_winid or current_win == layout.right_winid
  end
  local has_lifecycle, lifecycle = pcall(require, "codediff.ui.lifecycle")
  if not has_lifecycle or not require("review.config").get().codediff.readonly then
    return false
  end
  local original_win, modified_win = lifecycle.get_windows(vim.api.nvim_get_current_tabpage())
  return current_win == original_win or current_win == modified_win
end

-- For a global `expr` mapping of a single review key. The buffer-local key
-- each plugin sets is missing for a moment after every file switch, and the
-- press then fell through to Vim (i inserted into, R overwrote, the real
-- file). The global mapping catches that press; outside a review's diff
-- panes it returns the key itself, so Vim does what it always did.
function M.review_diff_key(native_key, action)
  if is_review_diff_window() then
    return ("<cmd>lua require('config.review_keys').%s()<cr>"):format(action)
  end
  return native_key
end

-- Refresh ------------------------------------------------------------------

-- Reload every buffer that changed on disk, then redo the review's file list
-- and diff. Both already happen on their own (config.reload on CursorHold,
-- codediff's file watcher); this is for not waiting on them.
function M.refresh()
  require("config.reload").reload()
  local layout = octo_review() and octo_layout()
  if layout then
    layout:update_files()
    return notify("PR review refreshed")
  end
  local tabpage = vim.api.nvim_get_current_tabpage()
  local has_lifecycle, lifecycle = pcall(require, "codediff.ui.lifecycle")
  if has_lifecycle and lifecycle.get_session(tabpage) then
    require("codediff.ui.refresh").request(tabpage, { full = true })
    return notify("Review refreshed")
  end
  notify("Buffers reloaded")
end

local REFRESH_KEY = "R"
local refresh_mapped_buffers = {}

local function clear_refresh_keymaps()
  for bufnr in pairs(refresh_mapped_buffers) do
    pcall(vim.keymap.del, "n", REFRESH_KEY, { buffer = bufnr })
  end
  refresh_mapped_buffers = {}
end

-- review.nvim can only put its own actions on a key, so the refresh key rides
-- along with its keymaps: set on the two diff buffers whenever review.nvim
-- sets its keys there, and removed whenever it removes them, so the real file
-- gets its R (Replace mode) back when the review closes.
function M.setup_review_refresh_key()
  local review_keymaps = require("review.keymaps")
  local setup_keymaps = review_keymaps.setup_keymaps
  local clear_keymaps = review_keymaps.clear_keymaps

  review_keymaps.setup_keymaps = function(tabpage)
    clear_refresh_keymaps()
    setup_keymaps(tabpage)
    local original_bufnr, modified_bufnr = require("codediff.ui.lifecycle").get_buffers(tabpage)
    for _, bufnr in ipairs({ original_bufnr, modified_bufnr }) do
      if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
        vim.keymap.set("n", REFRESH_KEY, M.refresh, { buffer = bufnr, nowait = true, desc = "Refresh review" })
        refresh_mapped_buffers[bufnr] = true
      end
    end
  end

  review_keymaps.clear_keymaps = function()
    clear_refresh_keymaps()
    clear_keymaps()
  end
end

-- PR list ------------------------------------------------------------------
-- Pick a PR, review it, press q on its page and you are back on the list, all
-- in the review worktree's nvim. `pr-review` does the listing (fzf) and the
-- checkout; here it runs in a float and nvim opens the PR it picked.

local is_review_worktree_nvim

local function is_review_worktree()
  if is_review_worktree_nvim == nil then
    local own_root = require("config.worktree_server").worktree_root(vim.fn.getcwd())
    local worktree_lookup = vim.system({ "pr-review", "--worktree" }, { text = true }):wait(3000)
    local review_root = worktree_lookup.code == 0 and vim.uv.fs_realpath(vim.trim(worktree_lookup.stdout or ""))
    is_review_worktree_nvim = own_root ~= nil and review_root == own_root
  end
  return is_review_worktree_nvim
end

local function pick_pr_in_float()
  local picked_number_file = vim.fn.tempname()
  local terminal_bufnr = vim.api.nvim_create_buf(false, true)
  local width, height = math.floor(vim.o.columns * 0.9), math.floor(vim.o.lines * 0.8)
  local terminal_win = vim.api.nvim_open_win(terminal_bufnr, true, {
    relative = "editor",
    width = width,
    height = height,
    col = math.floor((vim.o.columns - width) / 2),
    row = math.floor((vim.o.lines - height) / 2),
    border = "rounded",
    title = " PRs to review ",
    title_pos = "center",
  })
  vim.fn.jobstart({ "pr-review", "--pick-only", picked_number_file }, {
    term = true,
    on_exit = function(_, exit_code)
      vim.schedule(function()
        -- A failed checkout (say, uncommitted changes in the review
        -- worktree) stays on screen so its message can be read.
        if exit_code ~= 0 then
          return
        end
        if vim.api.nvim_win_is_valid(terminal_win) then
          vim.api.nvim_win_close(terminal_win, true)
        end
        pcall(vim.api.nvim_buf_delete, terminal_bufnr, { force = true })
        local has_picked, picked_lines = pcall(vim.fn.readfile, picked_number_file)
        os.remove(picked_number_file)
        local pr_number = has_picked and picked_lines[1] and picked_lines[1]:match("^%d+$")
        if not pr_number then
          return
        end
        -- The checkout just moved the worktree to the PR's branch.
        require("config.reload").reload()
        vim.cmd("Octo pr edit " .. pr_number)
      end)
    end,
  })
  vim.cmd.startinsert()
end

function M.pick_pr()
  if is_review_worktree() then
    return pick_pr_in_float()
  end
  if not vim.env.TMUX then
    return notify("pr-review's picker runs in a tmux popup; run `pr-review` in a shell", vim.log.levels.WARN)
  end
  -- From any other worktree: the same list in a tmux popup, then tmux
  -- switches to the review worktree's nvim with the PR open.
  vim.system({ "tmux", "display-popup", "-E", "-w", "90%", "-h", "80%", "-d", vim.fn.getcwd(), "pr-review" })
end

-- With use_local_fs the right side of a review diff is the file on disk, so
-- Octo asks "Currently not in PR branch, would you like to checkout?" when a
-- review starts on a PR other than the one checked out (after switching
-- between PR pages that were already open). In the review worktree the answer
-- is always yes, so check it out the way pr-review does and skip the question.
-- Anywhere else Octo still asks: a working worktree's branch is not changed
-- without a say.
local function check_out_pull_request_for_review(pull_request)
  if not is_review_worktree() then
    return
  end
  local worktree = vim.fn.getcwd()
  local uncommitted_changes = vim
    .system({ "git", "-C", worktree, "status", "--porcelain", "--untracked-files=no" }, { text = true })
    :wait(10000)
  if uncommitted_changes.code ~= 0 or vim.trim(uncommitted_changes.stdout or "") ~= "" then
    return notify(
      "The review worktree has uncommitted changes, so the PR's branch was not checked out",
      vim.log.levels.WARN
    )
  end
  local review_branch = ("review/%d"):format(pull_request.number)
  local checkout = vim
    .system(
      { "gh", "pr", "checkout", tostring(pull_request.number), "--branch", review_branch, "--force" },
      { text = true, cwd = worktree }
    )
    :wait(120000)
  if checkout.code ~= 0 then
    return notify(
      ("Checking out #%d failed: %s"):format(pull_request.number, vim.trim(checkout.stderr or "")),
      vim.log.levels.WARN
    )
  end
  require("config.reload").reload()
  notify(("Checked out #%d on %s"):format(pull_request.number, review_branch))
end

-- Your own PRs --------------------------------------------------------------

local function current_pull_request_buffer()
  local buffer = package.loaded["octo.utils"] and require("octo.utils").get_current_buffer()
  if not buffer or not buffer:isPullRequest() then
    notify("Open the PR's page first (<leader>rP, then tab for your own)", vim.log.levels.WARN)
    return nil
  end
  return buffer
end

-- Octo's own approve key adds a new review, which GitHub refuses ("user can
-- only have one pending review per pull request") while a draft review is
-- left on the PR. With a draft, approving submits that draft instead, or
-- drops it first.
function M.approve_pr()
  local buffer = current_pull_request_buffer()
  if not buffer then
    return
  end
  local review_id = draft_review_id(buffer)
  if not review_id then
    return octo_approve_pr()
  end

  local review_path = ("repos/%s/pulls/%d/reviews/%s"):format(buffer.repo, buffer.number, review_id)
  local comment_count_lookup = vim
    .system({ "gh", "api", "--paginate", review_path .. "/comments", "--jq", ".[].id" }, { text = true })
    :wait(5000)
  local draft_comment_count = #vim.split(vim.trim(comment_count_lookup.stdout or ""), "\n", { trimempty = true })
  local choice = vim.fn.confirm(
    ("You have a draft review on #%d with %d comment(s)."):format(buffer.number, draft_comment_count),
    "&Approve and post them\n&Discard them and approve\n&Cancel",
    3
  )
  if choice ~= 1 and choice ~= 2 then
    return
  end

  local function report_failure(step, command_result)
    notify(("%s failed: %s"):format(step, vim.trim(command_result.stderr or "")), vim.log.levels.ERROR)
  end
  local function reload_pr_page()
    if vim.api.nvim_buf_is_valid(buffer.bufnr) and not vim.bo[buffer.bufnr].modified then
      require("octo").load_buffer({ bufnr = buffer.bufnr })
    end
  end

  if choice == 1 then
    local submit_command = { "gh", "api", "-X", "POST", review_path .. "/events", "-f", "event=APPROVE" }
    vim.system(submit_command, { text = true }, function(submit_result)
      vim.schedule(function()
        if submit_result.code ~= 0 then
          return report_failure("Approving", submit_result)
        end
        notify(("Approved #%d and posted %d comment(s)"):format(buffer.number, draft_comment_count))
        reload_pr_page()
      end)
    end)
    return
  end

  vim.system({ "gh", "api", "-X", "DELETE", review_path }, { text = true }, function(discard_result)
    vim.schedule(function()
      if discard_result.code ~= 0 then
        return report_failure("Discarding the draft review", discard_result)
      end
      octo_approve_pr()
    end)
  end)
end

function M.merge_pr()
  local buffer = current_pull_request_buffer()
  if not buffer then
    return
  end
  local merge_methods = { "merge", "squash", "rebase" }
  local choice = vim.fn.confirm(
    ("Merge #%d into %s?"):format(buffer.number, buffer:pullRequest().baseRefName),
    "&Merge commit\n&Squash\n&Rebase\n&Cancel",
    4
  )
  local merge_method = merge_methods[choice]
  if not merge_method then
    return
  end
  -- nodelete: gh's branch delete also removes the local branch, which another
  -- worktree may have checked out. GitHub deletes the remote one if the repo
  -- is set to.
  vim.cmd(("Octo pr merge %s nodelete"):format(merge_method))
end

function M.toggle_pr_draft()
  local buffer = current_pull_request_buffer()
  if not buffer then
    return
  end
  local is_draft = buffer:pullRequest().isDraft
  local question = is_draft and "Mark #%d ready for review? Reviewers are notified."
    or "Convert #%d back to a draft?"
  if vim.fn.confirm(question:format(buffer.number), "&Yes\n&No", 2) ~= 1 then
    return
  end
  vim.cmd(is_draft and "Octo pr ready" or "Octo pr draft")
  -- Octo redraws the state badge but keeps the PR it loaded, so a second
  -- press would still think it is (or isn't) a draft. Load it again.
  vim.defer_fn(function()
    if vim.api.nvim_buf_is_valid(buffer.bufnr) and not vim.bo[buffer.bufnr].modified then
      require("octo").load_buffer({ bufnr = buffer.bufnr })
    end
  end, 2500)
end

-- q on a PR's page: close it and show the list again.
function M.back_to_pr_list()
  local bufnr = vim.api.nvim_get_current_buf()
  if vim.bo[bufnr].modified then
    return notify("This PR buffer has unsaved text: :w to post it, or :e! to drop it", vim.log.levels.WARN)
  end
  -- Snacks keeps the window and shows the previous buffer in it.
  Snacks.bufdelete(bufnr)
  M.pick_pr()
end

-- Octo looks its actions up by name each time it maps a buffer, so replacing
-- them here changes what the keys in lua/plugins/octo.lua do.
function M.setup_octo_actions()
  local octo_actions = require("octo.mappings")
  octo_actions.toggle_viewed = M.octo_toggle_viewed
  octo_approve_pr = octo_actions.approve_pr
  octo_actions.approve_pr = M.approve_pr
  octo_actions.back_to_pr_list = M.back_to_pr_list
  octo_actions.refresh_files = M.refresh
  octo_actions.select_next_entry = function()
    M.octo_select_file(1)
  end
  octo_actions.select_prev_entry = function()
    M.octo_select_file(-1)
  end
  octo_actions.select_next_unviewed_entry = function()
    M.octo_select_unviewed_file(1)
  end
  octo_actions.select_prev_unviewed_entry = function()
    M.octo_select_unviewed_file(-1)
  end

  -- Octo closes the review tab after a submit and lands on the PR buffer as
  -- it was loaded before the review, so the approval isn't on it. Reload it
  -- whenever a review tab closes, unless it holds an unsaved comment.
  local Review = require("octo.reviews").Review
  local initiate_review = Review.initiate
  Review.initiate = function(review, ...)
    local octo_utils = require("octo.utils")
    local uses_local_files = require("octo.config").values.use_local_fs
    if uses_local_files and not octo_utils.in_pr_branch(review.pull_request) then
      check_out_pull_request_for_review(review.pull_request)
    end
    return initiate_review(review, ...)
  end

  local Layout = require("octo.reviews.layout").Layout
  local close_layout = Layout.close
  Layout.close = function(layout)
    close_layout(layout)
    vim.schedule(function()
      local buffer = require("octo.utils").get_current_buffer()
      if buffer and buffer:isPullRequest() and not vim.bo[buffer.bufnr].modified then
        require("octo").load_buffer({ bufnr = buffer.bufnr })
      end
    end)
  end
end

return M
