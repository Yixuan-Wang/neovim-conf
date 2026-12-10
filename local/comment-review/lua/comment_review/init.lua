--- Review helpers for `:comment` remark directives in Markdown buffers:
--- signs, insertion, navigation and a picker. Recognises `:comment[...]`,
--- `::comment[...]` and `:::comment ... :::`.
local syntax = require("comment_review.syntax")

local M = {}

local NAME = "comment"
local ns = vim.api.nvim_create_namespace("comment_review")
local group = vim.api.nvim_create_augroup("comment_review", { clear = true })

local function set_hl()
  vim.api.nvim_set_hl(0, "CommentReviewSign", { link = "DiagnosticInfo", default = true })
end

---@class comment_review.Item
---@field lnum integer 1-based start line
---@field end_lnum integer 1-based end line
---@field col integer 0-based byte column
---@field text string

local function skip_rows(buf)
  local rows = {}
  local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
  if not ok or not parser then return rows end
  local root = parser:parse()[1]:root()
  for _, node in vim.treesitter.query.parse("markdown", syntax.skip_query):iter_captures(root, buf) do
    local sr, _, er, ec = node:range()
    for r = sr, ec == 0 and er - 1 or er do rows[r] = true end
  end
  return rows
end

local function in_code_span(line, col)
  local _, ticks = line:sub(1, col - 1):gsub("`", "")
  return ticks % 2 == 1
end

local function scan_inline(line, lnum, items)
  local init = 1
  while true do
    local s = line:find(":" .. NAME .. "%[", init)
    if not s then return end
    init = s + 1
    if not line:sub(s - 1, s - 1):match("[%w:]") and not in_code_span(line, s) then
      local p, label = syntax.tail(line, s + #NAME + 1)
      if p then
        items[#items + 1] = { lnum = lnum, end_lnum = lnum, col = s - 1, text = vim.trim(label or "") }
        init = p
      end
    end
  end
end

--- Collect all comments in a buffer, sorted by position.
---@param buf? integer
---@return comment_review.Item[]
function M.scan(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local items, stack = {}, {}
  local skip = skip_rows(buf)
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if not skip[i - 1] then
      local pre, colons, name = line:match("^([ \t>]*)(::+)(%a[%w_%-]*)")
      local p, label
      if name then p, label = syntax.tail(line, #pre + #colons + #name + 1) end
      local close = line:match("^[ \t>]*(:::+)%s*$")
      local top = stack[#stack]
      if p and line:find("^%s*$", p) then
        if #colons > 2 then
          stack[#stack + 1] = { colons = #colons, name = name, lnum = i, col = #pre, body = { label } }
        elseif name == NAME then
          items[#items + 1] = { lnum = i, end_lnum = i, col = #pre, text = vim.trim(label or "") }
        end
      elseif close and top and #close >= top.colons then
        stack[#stack] = nil
        if top.name == NAME then
          local text = table.concat(vim.tbl_filter(function(s) return s ~= "" end, top.body), " ")
          items[#items + 1] = { lnum = top.lnum, end_lnum = i, col = top.col, text = text }
        end
      else
        local in_comment = false
        for _, c in ipairs(stack) do
          if c.name == NAME then
            c.body[#c.body + 1] = vim.trim(line)
            in_comment = true
          end
        end
        if not in_comment then scan_inline(line, i, items) end
      end
    end
  end
  table.sort(items, function(a, b) return a.lnum < b.lnum or (a.lnum == b.lnum and a.col < b.col) end)
  return items
end

--- Redraw comment signs in a buffer.
---@param buf? integer
function M.refresh(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, item in ipairs(M.scan(buf)) do
    for lnum = item.lnum, item.end_lnum do
      vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, 0, { sign_text = "▍", sign_hl_group = "CommentReviewSign" })
    end
  end
end

local function content_indent(line)
  local lead, marker = line:match("^(%s*)([-*+]%s+)")
  if not marker then lead, marker = line:match("^(%s*)(%d+[.)]%s+)") end
  if marker then return lead .. (" "):rep(#marker) end
  return line:match("^[%s>]*")
end

local function edit_in_brackets(row, text)
  vim.api.nvim_win_set_cursor(0, { row, #text - 1 })
  vim.cmd.startinsert()
end

--- Insert an empty comment on a new line below the cursor, aligned with list item content.
function M.insert_below()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_get_current_line()
  local text = content_indent(line) .. ":" .. NAME .. "[]"
  vim.api.nvim_buf_set_lines(0, row, row, false, { text })
  edit_in_brackets(row + 1, text)
end

--- Append an empty comment to the end of the current line.
function M.append()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local line = vim.api.nvim_get_current_line()
  local sep = (line == "" or line:match("%s$")) and "" or " "
  local text = line .. sep .. ":" .. NAME .. "[]"
  vim.api.nvim_set_current_line(text)
  edit_in_brackets(row, text)
end

--- Jump to the next (dir > 0) or previous comment, wrapping around.
---@param dir integer
function M.jump(dir)
  local items = M.scan()
  if #items == 0 then return vim.notify("No comments", vim.log.levels.INFO) end
  local cur = vim.api.nvim_win_get_cursor(0)
  local function cmp(it) return it.lnum ~= cur[1] and it.lnum - cur[1] or it.col - cur[2] end
  local target
  if dir > 0 then
    for _, it in ipairs(items) do
      if cmp(it) > 0 then target = it break end
    end
    target = target or items[1]
  else
    for i = #items, 1, -1 do
      if cmp(items[i]) < 0 then target = items[i] break end
    end
    target = target or items[#items]
  end
  vim.cmd("normal! m'")
  vim.api.nvim_win_set_cursor(0, { target.lnum, target.col })
end

--- List comments in the current buffer with snacks.picker, or the location list as a fallback.
function M.list()
  local buf = vim.api.nvim_get_current_buf()
  local items = M.scan(buf)
  if #items == 0 then return vim.notify("No comments", vim.log.levels.INFO) end
  local file = vim.api.nvim_buf_get_name(buf)
  local ok, snacks = pcall(require, "snacks")
  if not ok then
    vim.fn.setloclist(0, vim.tbl_map(function(it)
      return { bufnr = buf, lnum = it.lnum, col = it.col + 1, text = it.text }
    end, items))
    return vim.cmd.lopen()
  end
  snacks.picker.pick({
    title = "Comments",
    items = vim.tbl_map(function(it)
      return { text = it.text, buf = buf, file = file ~= "" and file or nil, pos = { it.lnum, it.col } }
    end, items),
    sort = { fields = { "score:desc", "idx" } },
    preview = "file",
    format = function(item)
      return { { ("%4d "):format(item.pos[1]), "LineNr" }, { item.text } }
    end,
  })
end

--- Enable comment review signs and keymaps in a buffer.
---@param buf? integer
function M.attach(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  local function map(lhs, rhs, desc) vim.keymap.set("n", lhs, rhs, { buffer = buf, desc = desc }) end
  map("<leader>rc", M.insert_below, "Comment below")
  map("<leader>ra", M.append, "Comment at end of line")
  map("<leader>rl", M.list, "List comments")
  map("]r", function() M.jump(1) end, "Next comment")
  map("[r", function() M.jump(-1) end, "Previous comment")

  vim.api.nvim_clear_autocmds({ group = group, buffer = buf })
  vim.api.nvim_create_autocmd({ "BufWinEnter", "TextChanged", "InsertLeave" }, {
    group = group,
    buffer = buf,
    callback = function() M.refresh(buf) end,
  })
  M.refresh(buf)
end

--- Attach to Markdown buffers, current and future.
function M.setup()
  set_hl()
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_hl })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "markdown",
    callback = function(args) M.attach(args.buf) end,
  })
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "markdown" then M.attach(buf) end
  end
end

return M
