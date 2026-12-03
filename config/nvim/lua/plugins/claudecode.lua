-- Claude Code runs in a tmux pane beside nvim, not inside it, so the terminal
-- provider is "none": nvim only runs the IDE server that `claude` joins with
-- /ide, which shares the selection and diagnostics and lets it open files.
-- Keys are under <leader>C because harpoon owns <leader>a.
return {
  "coder/claudecode.nvim",
  dependencies = { "folke/snacks.nvim" },
  -- The server has to be up before Claude runs /ide, so don't wait for a key.
  event = "VeryLazy",
  opts = {
    terminal = { provider = "none" },
  },
  keys = {
    { "<leader>C", "", desc = "+claude", mode = { "n", "v" } },
    { "<leader>Cs", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send selection to Claude" },
    { "<leader>Cb", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add buffer to Claude" },
    {
      "<leader>Cf",
      function()
        require("config.review_bridge").focus_claude_pane()
      end,
      desc = "Focus Claude pane",
    },
    { "<leader>Ca", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept Claude diff" },
    { "<leader>Cd", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Deny Claude diff" },
  },
}
