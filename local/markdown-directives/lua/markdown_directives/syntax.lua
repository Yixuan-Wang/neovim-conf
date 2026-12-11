-- Remark-directive syntax and Treesitter helpers.
local M = {}

local queries = {}

local function get_query(lang, source)
  local key = lang .. ":" .. source
  if queries[key] == nil then
    local ok, query = pcall(vim.treesitter.query.parse, lang, source)
    queries[key] = ok and query or false
  end
  return queries[key] or nil
end

local SKIP_NODES = { fenced_code_block = true, indented_code_block = true, html_block = true }
local SKIP_QUERY = "[(fenced_code_block) (indented_code_block) (html_block) (minus_metadata) (plus_metadata)] @skip"
local CODE_SPAN_QUERY = "(code_span) @code"

local function find_closing(str, start_pos, open_char, close_char)
  local depth, quote, pos = 0, nil, start_pos
  while pos <= #str do
    local char = str:sub(pos, pos)
    if char == "\\" then
      pos = pos + 1
    elseif quote then
      if char == quote then quote = nil end
    elseif close_char == "}" and (char == '"' or char == "'") then
      quote = char
    elseif char == open_char then
      depth = depth + 1
    elseif char == close_char then
      depth = depth - 1
      if depth == 0 then return pos end
    end
    pos = pos + 1
  end
end

-- Parse optional [label] and {attrs} starting at str[pos].
-- Returns next_pos, label, attrs, label_end.
function M.parse_suffix(str, pos)
  local label, attrs, label_end
  if str:sub(pos, pos) == "[" then
    label_end = find_closing(str, pos, "[", "]")
    if not label_end then return end
    label, pos = str:sub(pos + 1, label_end - 1), label_end + 1
  end
  if str:sub(pos, pos) == "{" then
    local attrs_end = find_closing(str, pos, "{", "}")
    if not attrs_end then return end
    attrs, pos = vim.trim(str:sub(pos + 1, attrs_end - 1)), attrs_end + 1
  end
  return pos, label, attrs, label_end
end

-- Parse a block directive opening line (::leaf or :::container).
-- Returns prefix, colons, name, label, attrs if the whole line is a directive opener.
function M.parse_block_open(line)
  local prefix, colons, name = line:match("^([ \t>]*)(::+)(%a[%w_%-]*)")
  if not name then return end
  local next_pos, label, attrs = M.parse_suffix(line, #prefix + #colons + #name + 1)
  if next_pos and line:find("^%s*$", next_pos) then
    return prefix, colons, name, label, attrs
  end
end

-- Parse a container closing fence (:::). Returns prefix, colons if matched.
function M.parse_block_close(line)
  return line:match("^([ \t>]*)(:::+)%s*$")
end

-- Return whether 0-based (row, col) falls inside any { start_row, start_col, end_row, end_col } range.
function M.in_ranges(ranges, row, col)
  for _, range in ipairs(ranges) do
    local after_start = row > range[1] or (row == range[1] and col >= range[2])
    local before_end = row < range[3] or (row == range[3] and col < range[4])
    if after_start and before_end then return true end
  end
  return false
end

-- Iterate inline directives (:name[label]{attrs}) in a line within [start_col, end_col] (1-based).
-- Yields { start_pos, name_end, end_pos, name, label, attrs, label_end } (all positions 1-based; end_pos is exclusive).
function M.iter_inline(line, row, spans, start_col, end_col)
  local init = start_col or 1
  local last = end_col or #line
  return function()
    while true do
      local start_pos, name_end, name = line:find(":(%a[%w_%-]*)", init)
      if not start_pos or start_pos > last then return nil end
      init = name_end + 1
      local preceded = start_pos > 1 and line:sub(start_pos - 1, start_pos - 1):match("[%w:]")
      if not preceded and not M.in_ranges(spans, row, start_pos - 1) then
        local next_pos, label, attrs, label_end = M.parse_suffix(line, name_end + 1)
        if next_pos and (label or attrs) and next_pos - 1 <= last then
          init = next_pos
          return {
            start_pos = start_pos,
            name_end = name_end,
            end_pos = next_pos,
            name = name,
            label = label,
            attrs = attrs,
            label_end = label_end,
          }
        end
      end
    end
  end
end

-- Return the root node of the primary Markdown Treesitter tree.
function M.main_root(buf)
  local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
  local tree = ok and parser and parser:trees()[1]
  return tree and tree:root()
end

-- Return whether 0-based (row, col) is inside a code or HTML block.
function M.in_code_block(root, row, col)
  local node = root and root:named_descendant_for_range(row, col, row, col)
  while node do
    if SKIP_NODES[node:type()] then return true end
    node = node:parent()
  end
  return false
end

-- Return a set of 0-based rows covered by code blocks, HTML blocks, or frontmatter.
function M.skip_rows(buf, root)
  local rows = {}
  local query = get_query("markdown", SKIP_QUERY)
  if not query then return rows end
  if not root then
    local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
    local trees = ok and parser and parser:parse()
    root = trees and trees[1] and trees[1]:root()
  end
  if not root then return rows end
  for _, node in query:iter_captures(root, buf) do
    local start_row, _, end_row, end_col = node:range()
    for row = start_row, end_col == 0 and end_row - 1 or end_row do
      rows[row] = true
    end
  end
  return rows
end

-- Return { start_row, start_col, end_row, end_col } ranges of inline code spans (0-based, end-exclusive).
function M.code_spans(buf, root)
  local spans = {}
  local query = get_query("markdown_inline", CODE_SPAN_QUERY)
  if not query then return spans end
  local roots = root and { root } or {}
  if not root then
    local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
    if ok and parser then
      parser:parse()
      local inline = parser:children()["markdown_inline"]
      for _, tree in ipairs(inline and inline:parse() or {}) do
        roots[#roots + 1] = tree:root()
      end
    end
  end
  for _, tree_root in ipairs(roots) do
    for _, node in query:iter_captures(tree_root, buf) do
      spans[#spans + 1] = { node:range() }
    end
  end
  return spans
end

return M
