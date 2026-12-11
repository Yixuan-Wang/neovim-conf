-- Review workflow for :comment directives in Markdown buffers:
-- gutter signs, insertion, navigation, and picker.
local directives = require("markdown_directives")

local M = {}

local ns = vim.api.nvim_create_namespace("markdown_review")
local buf_group = vim.api.nvim_create_augroup("markdown_review_buf", { clear = true })
local ft_group = vim.api.nvim_create_augroup("markdown_review_ft", { clear = true })
local auto_group = vim.api.nvim_create_augroup("markdown_review_auto", { clear = true })

local enabled = false

local config = {
  directive = "comment",
  icon = "󰅺",
  sign = "▍",
  patterns = { "*.review.md", "*.review.*.md" },
  keymaps = {
    insert_below = "<leader>rc",
    append = "<leader>ra",
    list = "<leader>rl",
    next = "]r",
    prev = "[r",
  },
}

local function set_hl()
  vim.api.nvim_set_hl(0, "MarkdownReviewComment", { link = "DiagnosticInfo", default = true })
  vim.api.nvim_set_hl(0, "MarkdownReviewSign", { link = "MarkdownReviewComment", default = true })
end
set_hl()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("markdown_review_hl", { clear = true }),
  callback = set_hl,
})

local function register_directive()
  directives.register(config.directive, {
    icon = config.icon,
    hl = "MarkdownReviewComment",
    inline_prefix = config.icon .. " ",
  })
end

local function resolve_buf(buf)
  return (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
end

local function markdown_buffers()
  local buffers = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "markdown" then
      buffers[#buffers + 1] = buf
    end
  end
  return buffers
end

function M.scan(buf)
  return directives.scan(resolve_buf(buf), { name = config.directive })
end

function M.refresh(buf)
  buf = resolve_buf(buf)
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local marked = {}
  for _, item in ipairs(M.scan(buf)) do
    for lnum = item.lnum, item.end_lnum do
      if not marked[lnum] then
        marked[lnum] = true
        vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, {
          sign_text = config.sign,
          sign_hl_group = "MarkdownReviewSign",
        })
      end
    end
  end
end

local function content_indent(line)
  local prefix, rest = line:match("^([ \t>]*)(.*)")
  local marker = rest:match("^([-*+]%s+)") or rest:match("^(%d+[.)]%s+)")
  return marker and (prefix .. (" "):rep(#marker)) or prefix
end

local function edit_in_brackets(row, text)
  vim.api.nvim_win_set_cursor(0, { row, #text - 1 })
  vim.cmd.startinsert()
end

function M.insert_below()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local text = content_indent(vim.api.nvim_get_current_line()) .. ":" .. config.directive .. "[]"
  vim.api.nvim_buf_set_lines(0, row, row, false, { text })
  edit_in_brackets(row + 1, text)
end

function M.append()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_get_current_line()
  local separator = (line == "" or line:match("%s$")) and "" or " "
  local text = line .. separator .. ":" .. config.directive .. "[]"
  vim.api.nvim_set_current_line(text)
  edit_in_brackets(row, text)
end

local function jump(direction)
  local items = M.scan()
  if #items == 0 then
    vim.notify("No comments", vim.log.levels.INFO)
    return
  end
  local cursor = vim.api.nvim_win_get_cursor(0)
  local start_idx = direction > 0 and 1 or #items
  local stop_idx = direction > 0 and #items or 1
  local step = direction > 0 and 1 or -1
  local target = items[start_idx]
  for index = start_idx, stop_idx, step do
    local item = items[index]
    local delta = item.lnum ~= cursor[1] and (item.lnum - cursor[1]) or (item.col - cursor[2])
    if delta * direction > 0 then
      target = item
      break
    end
  end
  vim.cmd("normal! m'")
  vim.api.nvim_win_set_cursor(0, { target.lnum, target.col })
end

function M.next()
  jump(1)
end

function M.prev()
  jump(-1)
end

function M.list(buf)
  buf = resolve_buf(buf)
  local items = M.scan(buf)
  if #items == 0 then
    vim.notify("No comments", vim.log.levels.INFO)
    return
  end
  local file = vim.api.nvim_buf_get_name(buf)
  local ok, snacks = pcall(require, "snacks")
  if not ok then
    vim.fn.setloclist(0, vim.tbl_map(function(item)
      return { bufnr = buf, lnum = item.lnum, col = item.col + 1, text = item.text }
    end, items))
    vim.cmd.lopen()
    return
  end
  snacks.picker.pick({
    title = "Comments",
    items = vim.tbl_map(function(item)
      return { text = item.text, buf = buf, file = file ~= "" and file or nil, pos = { item.lnum, item.col } }
    end, items),
    sort = { fields = { "score:desc", "idx" } },
    preview = "file",
    format = function(item)
      return { { ("%4d "):format(item.pos[1]), "LineNr" }, { item.text } }
    end,
  })
end

function M.attach(buf)
  buf = resolve_buf(buf)
  local keymaps = config.keymaps or {}
  local function map(lhs, rhs, desc)
    if lhs then vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc }) end
  end
  map(keymaps.insert_below, M.insert_below, "Comment below")
  map(keymaps.append, M.append, "Comment at end of line")
  map(keymaps.list, M.list, "List comments")
  map(keymaps.next, M.next, "Next comment")
  map(keymaps.prev, M.prev, "Previous comment")

  vim.api.nvim_clear_autocmds({ group = buf_group, buffer = buf })
  vim.api.nvim_create_autocmd({ "BufWinEnter", "TextChanged", "InsertLeave" }, {
    group = buf_group,
    buffer = buf,
    callback = function() M.refresh(buf) end,
  })
  M.refresh(buf)
end

function M.detach(buf)
  buf = resolve_buf(buf)
  local keymaps = config.keymaps or {}
  for _, lhs in pairs(keymaps) do
    if lhs then pcall(vim.keymap.del, "n", lhs, { buffer = buf }) end
  end
  vim.api.nvim_clear_autocmds({ group = buf_group, buffer = buf })
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
end

function M.enable()
  enabled = true
  register_directive()
  vim.api.nvim_clear_autocmds({ group = ft_group })
  vim.api.nvim_create_autocmd("FileType", {
    group = ft_group,
    pattern = "markdown",
    callback = function(event) M.attach(event.buf) end,
  })
  for _, buf in ipairs(markdown_buffers()) do
    M.attach(buf)
  end
end

function M.disable()
  enabled = false
  directives.unregister(config.directive)
  vim.api.nvim_clear_autocmds({ group = ft_group })
  for _, buf in ipairs(markdown_buffers()) do
    M.detach(buf)
  end
end

function M.toggle()
  if enabled then
    M.disable()
  else
    M.enable()
  end
end

local actions = {
  enable = M.enable,
  disable = M.disable,
  toggle = M.toggle,
}

local function create_command()
  vim.api.nvim_create_user_command("MarkdownReview", function(command)
    local action_name = command.args ~= "" and command.args or "toggle"
    local action = actions[action_name]
    if not action then
      vim.notify("MarkdownReview: unknown action '" .. action_name .. "'", vim.log.levels.ERROR)
      return
    end
    action()
  end, {
    nargs = "?",
    complete = function() return { "enable", "disable", "toggle" } end,
    desc = "Toggle or control Markdown review mode",
  })
end

local function create_auto_attach()
  vim.api.nvim_clear_autocmds({ group = auto_group })
  if not config.patterns or #config.patterns == 0 then return end
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
    group = auto_group,
    pattern = config.patterns,
    callback = function(event)
      register_directive()
      M.attach(event.buf)
    end,
  })
end

function M.setup(opts)
  if opts then config = vim.tbl_deep_extend("force", config, opts) end
  create_command()
  create_auto_attach()
  if enabled then register_directive() end
end

return M
