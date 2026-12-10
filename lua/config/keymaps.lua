local map = vim.keymap.set

map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })

map("n", "<leader>d", vim.diagnostic.open_float, { desc = "Diagnostic float" })
map("n", "<leader>q", vim.diagnostic.setloclist, { desc = "Buffer diagnostics list" })
map("n", "<leader>Q", vim.diagnostic.setqflist, { desc = "Workspace diagnostics list" })

-- Keep <C-l> free for Neovim 0.13+ multicursors; use <C-w>h/j/k/l for windows.

-- Keep selection when indenting
map("v", "<", "<gv", { desc = "Indent left" })
map("v", ">", ">gv", { desc = "Indent right" })

-- Move by display line on wrapped lines when no count is given
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })

map("n", "<leader>uw", "<cmd>set wrap!<CR>", { desc = "Toggle line wrap" })
