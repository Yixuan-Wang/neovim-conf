return {
  {
    -- Uses terminal ANSI colors; in Rex, also uses the 232-255 grayscale ramp (requires termguicolors=false).
    "nvim-mini/mini.base16",
    lazy = false,
    priority = 1000,
    config = function()
      local base16 = require("mini.base16")
      local in_rex = vim.env.REX_BLOCK ~= nil and vim.env.REX_BLOCK ~= ""
      local cterm = in_rex and {
        -- Rex 232-255 ramp (background -> foreground)
        base00 = 232, -- background
        base01 = 234, -- cursorline, statusline, floats
        base02 = 236, -- selection
        base03 = 244, -- comments, line numbers
        base04 = 248, -- dim foreground
        base05 = 253, -- foreground
        base06 = 254, -- light foreground
        base07 = 255, -- lightest foreground
      } or {
        -- Pure 16-color ANSI fallback
        base00 = 0,
        base01 = 0,
        base02 = 8,
        base03 = 8,
        base04 = 7,
        base05 = 7,
        base06 = 15,
        base07 = 15,
      }
      -- Accents: the theme's ANSI colors
      cterm.base08 = 1 -- red: variables, errors
      cterm.base09 = 9 -- bright red: numbers, constants
      cterm.base0A = 3 -- yellow: types, search
      cterm.base0B = 2 -- green: strings, added
      cterm.base0C = 6 -- cyan: escapes, regex
      cterm.base0D = 4 -- blue: functions
      cterm.base0E = 5 -- magenta: keywords
      cterm.base0F = 13 -- bright magenta: deprecated, delimiters

      base16.setup({
        -- Fallback when termguicolors is enabled
        palette = base16.mini_palette("#1e1e2e", "#cdd6f4", 75),
        use_cterm = cterm,
      })
      vim.g.colors_name = "terminal"
      -- Inherit terminal default bg/fg
      vim.api.nvim_set_hl(0, "Normal", {})
    end,
  },

  {
    "nvim-mini/mini.icons",
    opts = {},
    init = function()
      package.preload["nvim-web-devicons"] = function()
        require("mini.icons").mock_nvim_web_devicons()
        return package.loaded["nvim-web-devicons"]
      end
    end,
  },

  {
    "MeanderingProgrammer/render-markdown.nvim",
    ft = { "markdown" },
    dependencies = { "nvim-mini/mini.icons", "markdown-directives" },
    keys = {
      { "<leader>m", "<cmd>RenderMarkdown toggle<CR>", ft = "markdown", desc = "Toggle Markdown rendering" },
    },
    opts = function()
      return { custom_handlers = require("markdown_directives").handlers }
    end,
  },

  {
    "nvim-mini/mini.statusline",
    event = "VeryLazy",
    dependencies = { "nvim-mini/mini.icons" },
    config = function(_, opts)
      local statusline = require("mini.statusline")
      statusline.setup(opts)
      -- Uppercase mode names
      local mode = statusline.section_mode
      statusline.section_mode = function(args)
        local name, hl = mode(args)
        return name:upper(), hl
      end

      -- Always use short fileinfo (filetype icon + name only)
      local fileinfo = statusline.section_fileinfo
      statusline.section_fileinfo = function()
        return fileinfo({ trunc_width = math.huge })
      end
    end,
  },

  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      spec = {
        { "<leader>s", group = "Search" },
        { "<leader>h", group = "Git hunk" },
        { "<leader>l", group = "LSP" },
        { "<leader>r", group = "Review" },
      },
    },
  },
}
