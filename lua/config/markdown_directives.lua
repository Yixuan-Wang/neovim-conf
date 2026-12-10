-- Custom render-markdown.nvim handlers for remark-directive syntax (:inline[], ::leaf[], :::container).
local M = {}

local hl = {
  Border = "NonText",
  Name = "RenderMarkdownCode",
  Label = "@markup.strong",
  Attr = "Comment",
  Link = "RenderMarkdownLink",
}
local function g(k) return "RenderMarkdownDirective" .. k end

local function set_hl()
  for k, link in pairs(hl) do
    vim.api.nvim_set_hl(0, g(k), { link = link, default = true })
  end
  -- nocombine strips the underline markdown_inline adds to [label] shortcut links.
  vim.api.nvim_set_hl(0, g("Span"), { nocombine = true })
  vim.api.nvim_set_hl(0, g("SpanBold"), { nocombine = true, bold = true })
end
set_hl()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("my_markdown_directives", { clear = true }),
  callback = set_hl,
})

-- Find matching closing delimiter starting at s[i].
local function balanced(s, i, open, close)
  local depth, quote, j = 0, nil, i
  while j <= #s do
    local c = s:sub(j, j)
    if c == "\\" then
      j = j + 1
    elseif quote then
      if c == quote then quote = nil end
    elseif close == "}" and (c == '"' or c == "'") then
      quote = c
    elseif c == open then
      depth = depth + 1
    elseif c == close then
      depth = depth - 1
      if depth == 0 then return j end
    end
    j = j + 1
  end
end

-- Parse optional [label] and {attrs} starting at s[p].
local function tail(s, p)
  local label, attrs, close
  if s:sub(p, p) == "[" then
    close = balanced(s, p, "[", "]")
    if not close then return end
    label, p = s:sub(p + 1, close - 1), close + 1
  end
  if s:sub(p, p) == "{" then
    local e = balanced(s, p, "{", "}")
    if not e then return end
    attrs, p = vim.trim(s:sub(p + 1, e - 1)), e + 1
  end
  return p, label, attrs, close
end

local function clean(s)
  s = s:gsub("<[^>]->", ""):gsub("%*%*", ""):gsub("`", ""):gsub("\\(.)", "%1")
  return s
end

local function main_root(buf)
  local ok, parser = pcall(vim.treesitter.get_parser, buf)
  local tree = ok and parser and parser:trees()[1]
  return tree and tree:root()
end

local code = { fenced_code_block = true, indented_code_block = true, html_block = true }
local function in_code(root, row, col)
  local node = root and root:named_descendant_for_range(row, col, row, col)
  while node do
    if code[node:type()] then return true end
    node = node:parent()
  end
  return false
end

local function mark(marks, conceal, row, col, opts)
  marks[#marks + 1] = { conceal = conceal, start_row = row, start_col = col, opts = opts }
end

local skip_src = "[(fenced_code_block) (indented_code_block) (html_block) (minus_metadata) (plus_metadata)] @skip"

-- Block directives (::leaf, :::container)
local function parse_block(ctx)
  local buf, marks = ctx.buf, {}
  local root = main_root(buf)
  if not root or ctx.root:id() ~= root:id() then return marks end -- skip injected markdown
  local skip = {}
  for _, node in vim.treesitter.query.parse("markdown", skip_src):iter_captures(ctx.root, buf) do
    local sr, _, er, ec = node:range()
    for r = sr, ec == 0 and er - 1 or er do skip[r] = true end
  end

  local stack = {} -- colon counts of open containers
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local row, depth, virt = i - 1, #stack, nil
    local pre, colons, name = line:match("^([ \t>]*)(::+)(%a[%w_%-]*)")
    local p, label, attrs = nil, nil, nil
    if name and not skip[row] then
      p, label, attrs = tail(line, #pre + #colons + #name + 1)
    end
    if p and line:find("^%s*$", p) then
      local badge = " " .. (name ~= "details" and "◆" or attrs and attrs:find("%f[%w]open%f[^%w]") and "▾" or "▸")
      virt = { { badge .. " " .. name .. " ", g("Name") } }
      if label and label ~= "" then virt[#virt + 1] = { " " .. clean(label), g("Label") } end
      if attrs and attrs ~= "" then virt[#virt + 1] = { " " .. attrs, g("Attr") } end
      if #colons > 2 then
        table.insert(virt, 1, { "╭", g("Border") })
        stack[#stack + 1] = #colons
      end
    elseif not skip[row] then
      pre, colons = line:match("^([ \t>]*)(:::+)%s*$")
      if colons and depth > 0 and #colons >= stack[depth] then
        stack[depth], depth = nil, depth - 1
        virt = { { "╰─", g("Border") } }
      end
    end
    if depth > 0 then
      mark(marks, false, row, 0, {
        virt_text = { { ("│ "):rep(depth), g("Border") } },
        virt_text_pos = "inline",
        priority = 100,
      })
    end
    if virt then
      mark(marks, true, row, #pre, {
        end_col = #line,
        conceal = "",
        virt_text = virt,
        virt_text_pos = "inline",
        priority = 200,
      })
    end
  end
  return marks
end

-- Notify render-markdown of concealed width for table alignment (internal API).
local function track(buf, row, s, e)
  local ok, hls = pcall(function() return require("render-markdown.request.context").get(buf).highlights end)
  if ok and hls then pcall(hls.add, hls, row, { conceal = { s, e, replacement = "", blocks = 1 } }) end
end


-- Inline directives (:name[label]{attrs})
local function parse_inline(ctx)
  local buf, marks = ctx.buf, {}
  local sr, sc, er, ec = ctx.root:range()
  if in_code(main_root(buf), sr, sc) then return marks end
  local spans = {}
  for _, node in vim.treesitter.query.parse("markdown_inline", "(code_span) @code"):iter_captures(ctx.root, buf) do
    spans[#spans + 1] = { node:range() }
  end
  local function in_span(row, col)
    for _, s in ipairs(spans) do
      local a = row > s[1] or (row == s[1] and col >= s[2])
      local b = row < s[3] or (row == s[3] and col < s[4])
      if a and b then return true end
    end
  end

  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, sr, er + 1, false)) do
    local row = sr + i - 1
    local last = row == er and ec or #line
    local init = (row == sr and sc or 0) + 1
    while true do
      local s, e, name = line:find(":(%a[%w_%-]*)", init)
      if not s or s > last then break end
      init = e + 1
      local p, label, attrs, close
      if not line:sub(s - 1, s - 1):match("[%w:]") and not in_span(row, s - 1) then
        p, label, attrs, close = tail(line, e + 1)
      end
      if p and (label or attrs) and p - 1 <= last then
        init = p
        -- Conceal everything except the visible range [t0, t1)
        local t0, t1 = e + 1, (close or 0) - 1
        if not label then t0, t1 = s, e end
        for _, r in ipairs({ { s - 1, t0 }, { t1, p - 1 } }) do
          mark(marks, true, row, r[1], { end_col = r[2], conceal = "" })
          track(buf, row, r[1], r[2])
        end
        local group = name == "a" and g("Link")
          or (label and label:find("%*%*.+%*%*") and g("SpanBold") or g("Span"))
        mark(marks, true, row, t0, { end_col = t1, hl_group = group, priority = 4096 })
      end
    end
  end
  return marks
end

M.handlers = {
  markdown = { extends = true, parse = parse_block },
  markdown_inline = { extends = true, parse = parse_inline },
}

return M
