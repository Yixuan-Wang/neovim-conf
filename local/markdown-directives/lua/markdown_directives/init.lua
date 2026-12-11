-- Remark-directive engine for Markdown buffers:
-- rendering handlers for render-markdown.nvim, directive registry, and buffer scanner.
local syntax = require("markdown_directives.syntax")

local M = {}

local HL_LINKS = {
  Border = "NonText",
  Name = "RenderMarkdownCode",
  Label = "@markup.strong",
  Attr = "Comment",
  Link = "RenderMarkdownLink",
}

local function hl_group(name)
  return "RenderMarkdownDirective" .. name
end

local function set_hl()
  for name, link in pairs(HL_LINKS) do
    vim.api.nvim_set_hl(0, hl_group(name), { link = link, default = true })
  end
  -- nocombine strips the underline markdown_inline adds to [label] shortcut links.
  vim.api.nvim_set_hl(0, hl_group("Span"), { nocombine = true })
  vim.api.nvim_set_hl(0, hl_group("SpanBold"), { nocombine = true, bold = true })
end
set_hl()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("markdown_directives_hl", { clear = true }),
  callback = set_hl,
})

local registry = {}

--- Register rendering customization for a directive name.
--- @param name string Directive name (e.g. "comment")
--- @param spec { icon?: string|fun(attrs: string?): string, hl?: string, block_hl?: string, inline_hl?: string, inline_prefix?: string }
function M.register(name, spec)
  registry[name] = spec
end

--- Remove rendering customization for a directive name.
--- @param name string Directive name
function M.unregister(name)
  registry[name] = nil
end

M.register("details", {
  icon = function(attrs)
    return attrs and attrs:find("%f[%w]open%f[^%w]") and "▾" or "▸"
  end,
})
M.register("a", { inline_hl = hl_group("Link") })

local function resolve_buf(buf)
  return (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
end

local function strip_inline_markup(text)
  return (text:gsub("<[^>]->", ""):gsub("%*%*", ""):gsub("`", ""):gsub("\\(.)", "%1"))
end

local function add_mark(marks, conceal, row, col, opts)
  marks[#marks + 1] = { conceal = conceal, start_row = row, start_col = col, opts = opts }
end

-- Notify render-markdown of concealed width for table alignment (internal API).
local function track_conceal(buf, row, start_col, end_col, replacement)
  local ok, highlights = pcall(function() return require("render-markdown.request.context").get(buf).highlights end)
  if ok and highlights then
    pcall(highlights.add, highlights, row, { conceal = { start_col, end_col, replacement = replacement or "", blocks = 1 } })
  end
end

-- Render block directives (::leaf, :::container).
local function parse_block(ctx)
  local buf, marks = ctx.buf, {}
  local root = syntax.main_root(buf)
  if not root or ctx.root:id() ~= root:id() then return marks end -- skip injected markdown
  local skip = syntax.skip_rows(buf, ctx.root)

  local stack = {} -- colon counts of open containers
  for line_num, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local row, depth, virt_text = line_num - 1, #stack, nil
    local prefix, colons, name, label, attrs
    if not skip[row] then prefix, colons, name, label, attrs = syntax.parse_block_open(line) end
    if name then
      local spec = registry[name]
      local icon = spec and spec.icon
      if type(icon) == "function" then icon = icon(attrs) end
      icon = icon or "◆"
      local name_hl = spec and (spec.block_hl or spec.hl) or hl_group("Name")
      virt_text = { { " " .. icon .. " " .. name .. " ", name_hl } }
      if label and label ~= "" then virt_text[#virt_text + 1] = { " " .. strip_inline_markup(label), hl_group("Label") } end
      if attrs and attrs ~= "" then virt_text[#virt_text + 1] = { " " .. attrs, hl_group("Attr") } end
      if #colons > 2 then
        table.insert(virt_text, 1, { "╭", hl_group("Border") })
        stack[#stack + 1] = #colons
      end
    elseif not skip[row] then
      prefix, colons = syntax.parse_block_close(line)
      if colons and depth > 0 and #colons >= stack[depth] then
        stack[depth], depth = nil, depth - 1
        virt_text = { { "╰─", hl_group("Border") } }
      end
    end
    if depth > 0 then
      add_mark(marks, false, row, 0, {
        virt_text = { { ("│ "):rep(depth), hl_group("Border") } },
        virt_text_pos = "inline",
        priority = 100,
      })
    end
    if virt_text then
      add_mark(marks, true, row, #prefix, {
        end_col = #line,
        conceal = "",
        virt_text = virt_text,
        virt_text_pos = "inline",
        priority = 200,
      })
    end
  end
  return marks
end

-- Render inline directives (:name[label]{attrs}).
local function parse_inline(ctx)
  local buf, marks = ctx.buf, {}
  local start_row, start_col, end_row, end_col = ctx.root:range()
  if syntax.in_code_block(syntax.main_root(buf), start_row, start_col) then return marks end
  local spans = syntax.code_spans(buf, ctx.root)

  for offset, line in ipairs(vim.api.nvim_buf_get_lines(buf, start_row, end_row + 1, false)) do
    local row = start_row + offset - 1
    local line_start = (row == start_row and start_col or 0) + 1
    local line_end = row == end_row and end_col or #line
    for directive in syntax.iter_inline(line, row, spans, line_start, line_end) do
      -- Conceal everything except the visible range [text_start, text_end).
      local text_start, text_end = directive.name_end + 1, (directive.label_end or 0) - 1
      if not directive.label then text_start, text_end = directive.start_pos, directive.name_end end
      local spec = registry[directive.name]
      local group = spec and (spec.inline_hl or spec.hl)
        or (directive.label and directive.label:find("%*%*.+%*%*") and hl_group("SpanBold") or hl_group("Span"))
      local inline_prefix = spec and spec.inline_prefix or nil
      local open_opts = { end_col = text_start, conceal = "" }
      if inline_prefix then
        open_opts.virt_text = { { inline_prefix, group } }
        open_opts.virt_text_pos = "inline"
      end
      add_mark(marks, true, row, directive.start_pos - 1, open_opts)
      track_conceal(buf, row, directive.start_pos - 1, text_start, inline_prefix)
      add_mark(marks, true, row, text_end, { end_col = directive.end_pos - 1, conceal = "" })
      track_conceal(buf, row, text_end, directive.end_pos - 1)
      add_mark(marks, true, row, text_start, { end_col = text_end, hl_group = group, priority = 4096 })
    end
  end
  return marks
end

local function push_container(items, container, end_lnum, filter_name)
  if filter_name and container.name ~= filter_name then return end
  local text = table.concat(vim.tbl_filter(function(line) return line ~= "" end, container.body), " ")
  items[#items + 1] = {
    kind = "container",
    name = container.name,
    lnum = container.lnum,
    end_lnum = end_lnum,
    col = container.col,
    label = container.label,
    attrs = container.attrs,
    text = text,
  }
end

local function has_open_container(stack, name)
  for _, container in ipairs(stack) do
    if container.name == name then return true end
  end
  return false
end

--- Scan a Markdown buffer for remark directives (:inline, ::leaf, :::container).
--- @param buf? integer Buffer number (defaults to current buffer)
--- @param opts? { name?: string } Optional filter
function M.scan(buf, opts)
  buf = resolve_buf(buf)
  local filter_name = opts and opts.name
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local skip = syntax.skip_rows(buf)
  local spans = syntax.code_spans(buf)
  local items, stack = {}, {}

  for lnum, line in ipairs(lines) do
    if not skip[lnum - 1] then
      local prefix, colons, name, label, attrs = syntax.parse_block_open(line)
      local close_colons
      if not name then _, close_colons = syntax.parse_block_close(line) end
      local top = stack[#stack]

      if name then
        if #colons > 2 then
          stack[#stack + 1] = {
            colons = #colons,
            name = name,
            lnum = lnum,
            col = #prefix,
            label = label,
            attrs = attrs,
            body = { label and vim.trim(label) or nil },
          }
        elseif not filter_name or name == filter_name then
          items[#items + 1] = {
            kind = "leaf",
            name = name,
            lnum = lnum,
            end_lnum = lnum,
            col = #prefix,
            label = label,
            attrs = attrs,
            text = vim.trim(label or ""),
          }
        end
      elseif close_colons and top and #close_colons >= top.colons then
        stack[#stack] = nil
        push_container(items, top, lnum, filter_name)
      else
        for _, container in ipairs(stack) do
          container.body[#container.body + 1] = vim.trim((line:gsub("^[ \t>]*", "")))
        end
        for directive in syntax.iter_inline(line, lnum - 1, spans) do
          if not has_open_container(stack, directive.name) and (not filter_name or directive.name == filter_name) then
            items[#items + 1] = {
              kind = "inline",
              name = directive.name,
              lnum = lnum,
              end_lnum = lnum,
              col = directive.start_pos - 1,
              label = directive.label,
              attrs = directive.attrs,
              text = vim.trim(directive.label or ""),
            }
          end
        end
      end
    end
  end

  for _, container in ipairs(stack) do push_container(items, container, #lines, filter_name) end
  table.sort(items, function(a, b) return a.lnum < b.lnum or (a.lnum == b.lnum and a.col < b.col) end)
  return items
end

M.handlers = {
  markdown = { extends = true, parse = parse_block },
  markdown_inline = { extends = true, parse = parse_inline },
}

return M
