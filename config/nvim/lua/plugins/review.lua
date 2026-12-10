-- Review Claude's local changes in a codediff tab and comment on them with
-- review.nvim. Each comment is also sent to the Claude pane as it is written
-- (lua/config/review_bridge.lua). Keys are under <leader>r, minus <leader>rn,
-- which roslyn.nvim maps to rename in C# buffers. The same <leader>r keys
-- drive an Octo PR review when the cursor is in one.
local function review_key(action, argument)
  return function()
    require("config.review_keys")[action](argument)
  end
end

local function review_diff_key(native_key, action)
  return function()
    return require("config.review_keys").review_diff_key(native_key, action)
  end
end

return {
  "georgeguimaraes/review.nvim",
  version = "*",
  dependencies = {
    {
      "esmuellert/codediff.nvim",
      -- review.nvim maps `f` (file panel) on the two diff panes only, so in the
      -- file panel itself `f` was Vim's find-char (flash). codediff maps its
      -- toggle on every buffer of the tab, file panel included, and this also
      -- frees <leader>b, which it took from LazyVim's buffer menu.
      -- line_stats: +added -removed per file in the file panel, and totals on
      -- each group heading. Untracked files count too, since that is where
      -- Claude's new files sit until they are staged.
      opts = {
        keymaps = { view = { toggle_explorer = "f" } },
        explorer = { line_stats = { enabled = true, count_untracked = true } },
      },
    },
    "MunifTanjim/nui.nvim",
  },
  -- Loaded early so notes from earlier sessions show in normal buffers.
  event = "VeryLazy",
  keys = {
    { "<leader>r", "", desc = "+review", mode = { "n", "v" } },
    { "<leader>rr", "<cmd>Review<cr>", desc = "Review working tree" },
    { "<leader>rb", "<cmd>Review branch<cr>", desc = "Review branch" },
    { "<leader>rc", "<cmd>Review commits<cr>", desc = "Review commits" },
    -- From here on each key works in both reviews (lua/config/review_keys.lua).
    -- <leader>rp and <leader>rP, which start a PR review, are in octo.lua.
    { "<leader>ra", review_key("add_comment", false), mode = { "n", "v" }, desc = "Review: comment here" },
    { "<leader>rs", review_key("add_comment", true), mode = { "n", "v" }, desc = "Review: suggestion here" },
    { "<leader>re", review_key("edit_comment"), desc = "Review: edit comment" },
    { "<leader>rd", review_key("delete_comment"), desc = "Review: delete comment" },
    { "<leader>rl", review_key("list_comments"), desc = "Review: list comments" },
    { "<leader>rv", review_key("toggle_reviewed"), desc = "Review: mark file reviewed, go to next" },
    -- Global on purpose. A buffer-local key is missing for a moment after each
    -- file switch, and then `r` fell through to Vim's replace-character and
    -- changed the file. Outside a review this is still Vim's own M.
    { "M", review_key("toggle_reviewed_or_move_to_middle"), desc = "Review: mark file reviewed, go to next" },
    -- i and R keep their buffer-local keys in the diff; these catch the same
    -- gap (review_keys.review_diff_key) and are plain i and R everywhere else.
    { "i", review_diff_key("i", "add_comment"), expr = true, desc = "Insert (review diff: comment here)" },
    { "R", review_diff_key("R", "refresh"), expr = true, desc = "Replace mode (review diff: refresh)" },
    { "<leader>rR", review_key("refresh"), desc = "Review: reload buffers and refresh" },
    { "<leader>rt", review_key("set_thread_resolved", true), desc = "Review: resolve PR thread" },
    { "<leader>rT", review_key("set_thread_resolved", false), desc = "Review: unresolve PR thread" },
    { "<leader>rA", review_key("approve_pr"), desc = "PR: approve from its page" },
    { "<leader>rm", review_key("merge_pr"), desc = "PR: merge (asks how)" },
    { "<leader>rD", review_key("toggle_pr_draft"), desc = "PR: draft <-> ready for review" },
    { "<leader>rx", review_key("finish"), desc = "Review: export comments / submit PR review" },
    { "<leader>rX", review_key("discard"), desc = "Review: clear comments / discard PR review" },
    {
      "<leader>rL",
      function()
        require("config.review_bridge").toggle_live()
      end,
      desc = "Review: toggle live send to Claude",
    },
  },
  -- R refreshes in both reviews (review_keys.lua), so readonly moves off it.
  opts = { keymaps = { toggle_readonly = "gR", readonly_toggle_reviewed = false } },
  config = function(_, opts)
    require("review").setup(opts)
    require("config.review_bridge").setup()
    require("config.review_keys").setup_review_refresh_key()
  end,
}
