-- Octo comes from LazyVim's util.octo extra (lazyvim.json); these are the
-- overrides for reviewing teammates' PRs from a checked-out review worktree
-- (see `pr-review` in dotfiles/bin).
return {
  "pwntester/octo.nvim",
  opts = {
    -- The right side of a review diff is the real file, so Roslyn works in it.
    -- Only when the PR is checked out, which `pr-review` does.
    use_local_fs = true,
    picker = "snacks",
    -- The extra turns this on, but the gh token has no read:project scope, so
    -- octo errors at startup. Only `Octo card` needs it.
    default_to_projects_v2 = false,
    -- The single keys review.nvim has in its diff, so both reviews feel the
    -- same. Octo takes them off the buffer again when the review closes, but
    -- only in Normal mode, so `i` is Normal only: a leftover Visual `i` on the
    -- real file would break `viw`. Selections use <leader>ra.
    -- lua/config/review_keys.lua replaces what some of these actions do.
    -- Marking a file viewed is the global M key (lua/plugins/review.lua).
    mappings = {
      review_diff = {
        add_review_comment = { lhs = "i", mode = "n" },
        next_thread = { lhs = "]n" },
        prev_thread = { lhs = "[n" },
        select_next_unviewed_entry = { lhs = "<Tab>" },
        select_prev_unviewed_entry = { lhs = "<S-Tab>" },
        select_next_entry = { lhs = "]f" },
        select_prev_entry = { lhs = "[f" },
        toggle_files = { lhs = "f" },
        refresh_files = { lhs = "R", desc = "reload changed buffers and refresh the review" },
        submit_review = { lhs = "C" },
        close_review_tab = { lhs = "q" },
      },
      file_panel = {
        select_next_unviewed_entry = { lhs = "<Tab>" },
        select_prev_unviewed_entry = { lhs = "<S-Tab>" },
        select_next_entry = { lhs = "]f" },
        select_prev_entry = { lhs = "[f" },
        toggle_files = { lhs = "f" },
        refresh_files = { desc = "reload changed buffers and refresh the review" },
        submit_review = { lhs = "C" },
        close_review_tab = { lhs = "q" },
      },
      -- q on a PR's page goes back to the PR list (review_keys.lua).
      pull_request = {
        back_to_pr_list = { lhs = "q", desc = "close this PR and go back to the PR list" },
      },
      -- Octo maps nothing to back out of the submit window: its <C-c> there
      -- closes the whole review tab.
      submit_win = {
        close_review_win = { lhs = "q", desc = "close without submitting", mode = { "n" } },
      },
      -- A thread buffer is editable text, so it keeps <C-c> to close.
      review_thread = {
        next_comment = { lhs = "]n" },
        prev_comment = { lhs = "[n" },
        select_next_unviewed_entry = { lhs = "<Tab>" },
        select_prev_unviewed_entry = { lhs = "<S-Tab>" },
        select_next_entry = { lhs = "]f" },
        select_prev_entry = { lhs = "[f" },
      },
    },
  },
  keys = {
    -- The extra takes <leader>gS for Octo search; keep it on Snacks' Git Stash.
    { "<leader>gS", false },
    {
      "<leader>rP",
      function()
        require("config.review_keys").pick_pr()
      end,
      desc = "Pick a PR to review (pr-review)",
    },
    -- Octo's own review keys (<localleader>vs ...) are buffer-local and only
    -- exist once the PR has loaded, and a pause while typing one drops it into
    -- Visual mode. <leader> keys are always there. The rest of the <leader>r
    -- keys are shared with review.nvim: see lua/plugins/review.lua.
    { "<leader>rp", "<cmd>Octo review<cr>", desc = "Start or resume PR review (Octo)" },
  },
  config = function(_, opts)
    require("octo").setup(opts)
    require("config.review_keys").setup_octo_actions()
  end,
}
