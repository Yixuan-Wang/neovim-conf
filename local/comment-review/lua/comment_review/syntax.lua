-- Shared remark-directive syntax helpers.
local M = {}

M.skip_query = "[(fenced_code_block) (indented_code_block) (html_block) (minus_metadata) (plus_metadata)] @skip"

--- Find the matching closing delimiter starting at s[i].
---@return integer|nil
function M.balanced(s, i, open, close)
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

--- Parse optional [label] and {attrs} starting at s[p].
---@return integer|nil p position after the directive
---@return string|nil label
---@return string|nil attrs
---@return integer|nil close position of the closing `]`
function M.tail(s, p)
  local label, attrs, close
  if s:sub(p, p) == "[" then
    close = M.balanced(s, p, "[", "]")
    if not close then return end
    label, p = s:sub(p + 1, close - 1), close + 1
  end
  if s:sub(p, p) == "{" then
    local e = M.balanced(s, p, "{", "}")
    if not e then return end
    attrs, p = vim.trim(s:sub(p + 1, e - 1)), e + 1
  end
  return p, label, attrs, close
end

return M
