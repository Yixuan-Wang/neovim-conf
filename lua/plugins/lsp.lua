return {
  {
    -- Supplies lsp/*.lua definitions for vim.lsp.enable()
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile", "VeryLazy" },
    config = function()
      require("config.lsp").enable_servers()
    end,
  },

  {
    "saghen/blink.cmp",
    version = "1.*", -- prebuilt fuzzy matcher
    event = { "InsertEnter", "CmdlineEnter" },
    opts = {
      keymap = { preset = "super-tab" },
      snippets = { preset = "default" },
      sources = { default = { "lsp", "path", "snippets", "buffer" } },
      completion = { documentation = { auto_show = true } },
      fuzzy = { implementation = "prefer_rust" },
    },
  },

  {
    "stevearc/conform.nvim",
    cmd = "ConformInfo",
    keys = {
      {
        "<leader>f",
        function()
          require("conform").format({ async = true, lsp_format = "fallback" })
        end,
        mode = { "n", "x" },
        desc = "Format",
      },
    },
    opts = {
      formatters_by_ft = {
        lua = { "stylua" },
        python = { "ruff_format" },
        go = { "gofmt" },
        rust = { "rustfmt" },
        sh = { "shfmt" },
        toml = { "taplo" },
      },
    },
  },
}
