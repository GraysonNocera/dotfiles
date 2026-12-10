return {
  {
    "folke/snacks.nvim",
    opts = {
      dashboard = { enabled = true },
      indent = { enabled = true },
      input = { enabled = true },
      -- The only notifier: LazyVim's <leader>un (dismiss) and <leader>n
      -- (history) drive this one. nvim-notify used to replace vim.notify on
      -- top of it, so those keys did nothing to the toasts on screen.
      -- "compact" keeps toasts short; width is capped so a long LSP message
      -- can't cover the window.
      notifier = { enabled = true, timeout = 3000, style = "compact", width = { min = 30, max = 0.4 } },
      quickfile = { enabled = true },
      scope = { enabled = true },
      scroll = { enabled = false },
      statuscolumn = { enabled = true },
      explorer = {
        focus = "center",
      },

      -- Explorer is a picker in disguise; its filters live here. `hidden`
      -- (dotfiles) and `ignored` (git-ignored / VC-untracked-ignored) are
      -- separate toggles, both off by default — which is why ignored files
      -- vanish entirely. Turn both on so nothing is hidden. Toggle live in
      -- the explorer with `H` (hidden) and `I` (ignored).
      picker = {
        sources = {
          explorer = {
            hidden = true,
            ignored = true,
          },
        },
      },

      -- disable the tab/buffer UI
      bufferline = { enabled = false },
    },
  },
}
