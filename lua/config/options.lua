local opt = vim.opt

-- Clipboard (OSC 52 over SSH)
opt.clipboard = "unnamedplus"
if vim.env.SSH_TTY then
  vim.g.clipboard = "osc52"
end

-- Search
opt.ignorecase = true
opt.smartcase = true
opt.incsearch = true
opt.hlsearch = true

-- Safety & persistence
opt.undofile = true
opt.autoread = true
opt.updatetime = 250
opt.timeoutlen = 400
opt.signcolumn = "yes"
opt.confirm = true

-- Layout & ergonomics
opt.number = true
opt.relativenumber = true
opt.cursorline = true
opt.splitright = true
opt.splitbelow = true
opt.mouse = "a"
opt.scrolloff = 6
opt.wrap = true
opt.linebreak = true
opt.breakindent = true
opt.termguicolors = false -- use terminal palette (see plugins/ui.lua)
opt.showmode = false
opt.laststatus = 3
opt.showtabline = 0
opt.completeopt = { "menu", "menuone", "noselect" }

-- Indentation
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.softtabstop = 2
opt.smartindent = true
