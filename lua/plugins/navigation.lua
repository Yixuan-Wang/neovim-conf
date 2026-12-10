local function pick(name, opts)
  return function()
    Snacks.picker[name](opts)
  end
end

return {
  {
    "folke/snacks.nvim",
    lazy = false,
    priority = 900,
    opts = {
      picker = { enabled = true },
    },
    keys = {
      { "<leader><space>", pick("files"), desc = "Find files" },
      { "<leader>,", pick("buffers"), desc = "Buffers" },
      { "<leader>/", pick("grep"), desc = "Grep" },
      { "<leader>sf", pick("files"), desc = "Files" },
      { "<leader>sg", pick("grep"), desc = "Grep" },
      { "<leader>sw", pick("grep_word"), desc = "Word under cursor", mode = { "n", "x" } },
      { "<leader>sb", pick("buffers"), desc = "Buffers" },
      { "<leader>sr", pick("recent"), desc = "Recent files" },
      { "<leader>sh", pick("help"), desc = "Help" },
      { "<leader>sk", pick("keymaps"), desc = "Keymaps" },
      { "<leader>sd", pick("diagnostics"), desc = "Diagnostics" },
      { "<leader>ss", pick("lsp_symbols"), desc = "Document symbols" },
      { "<leader>sS", pick("lsp_workspace_symbols"), desc = "Workspace symbols" },
      { "<leader>s.", pick("resume"), desc = "Resume last picker" },
      { "gd", pick("lsp_definitions"), desc = "Goto definition" },
      { "<leader>lr", pick("lsp_references"), desc = "References" },
      { "<leader>li", pick("lsp_implementations"), desc = "Implementations" },
    },
  },

  {
    "stevearc/oil.nvim",
    lazy = false, -- replace netrw
    dependencies = { "nvim-mini/mini.icons" },
    opts = {
      default_file_explorer = true,
      view_options = { show_hidden = true },
    },
    keys = {
      { "-", "<cmd>Oil<CR>", desc = "Open parent directory" },
    },
  },
}
