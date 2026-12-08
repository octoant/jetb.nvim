---@brief [[
--- Small pure helpers shared by the validator modules.
--- Internal: not part of the public API and may change without notice.
---@brief ]]

---@class jetb.internal.validator.Util
local M = {}

--- Describe a value for error messages: type name plus the value itself for
--- strings, numbers and booleans.
---@param value any
---@return string
function M.describe(value)
  local tname = type(value)
  if tname == "string" then
    return ("string %q"):format(value)
  end
  if tname == "number" or tname == "boolean" then
    return ("%s %s"):format(tname, tostring(value))
  end
  return tname
end

--- Append a key or index to an error path: `a` + `b` -> `a.b`, `a` + `2` -> `a[2]`.
---@param path string
---@param key string|number
---@return string
function M.append(path, key)
  if type(key) == "number" then
    return ("%s[%d]"):format(path, key)
  end
  return path ~= "" and (path .. "." .. tostring(key)) or tostring(key)
end

--- Append all items of `src` to `dest`.
---@generic T
---@param dest T[]
---@param src T[]
function M.extend(dest, src)
  for _, val in ipairs(src) do
    dest[#dest + 1] = val
  end
end

return M
