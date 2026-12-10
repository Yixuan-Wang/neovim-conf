local map = vim.keymap.set

map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })

map("n", "<leader>d", vim.diagnostic.open_float, { desc = "Diagnostic float" })
map("n", "<leader>q", vim.diagnostic.setloclist, { desc = "Buffer diagnostics list" })
map("n", "<leader>Q", vim.diagnostic.setqflist, { desc = "Workspace diagnostics list" })

-- Keep <C-l> free for Neovim 0.13+ multicursors; use <C-w>h/j/k/l for windows.

-- Keep selection when indenting
map("v", "<", "<gv", { desc = "Indent left" })
map("v", ">", ">gv", { desc = "Indent right" })
