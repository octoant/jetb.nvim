---@brief [[
--- **INTERNAL**: not part of the public API of `jetb`; may change or disappear
--- without notice.
---
--- Validation errors: a single `Error` entry and the `ErrorList` that collects
--- them. An `ErrorList` is a plain array of entries with a few methods, so it can
--- be indexed (`errors[1].path`), measured (`#errors`) and rendered (`errors:format()`).
---@brief ]]

-- =============================================================================
-- Types
-- =============================================================================

--- A single validation error.
---@class jetb.internal.validator.Error
---@field path string Path to the offending value: `""` for the root, otherwise e.g. `servers[2].command`.
---@field msg string Human-readable description of the problem.
---@field kind? "type" Internal marker: set when the value has the wrong type/shape altogether. Used by `union` to tell "wrong branch" from "right branch, invalid inside".

--- Ordered list of validation errors.
---@class jetb.internal.validator.ErrorList
---@field [number] jetb.internal.validator.Error
local ErrorList = {}
ErrorList.__index = ErrorList

local M = {}

-- =============================================================================
-- Constructors
-- =============================================================================

--- Create a single error entry.
---@param path string
---@param msg string
---@param kind? "type"
---@return jetb.internal.validator.Error
function M.new(path, msg, kind)
  return { path = path, msg = msg, kind = kind }
end

--- Create an error list. When `errs` is given, that table is turned into the
--- list in place (no copy), so only pass tables you own.
---@param errs? jetb.internal.validator.Error[]
---@return jetb.internal.validator.ErrorList
function M.list(errs)
  return setmetatable(errs or {}, ErrorList)
end

-- =============================================================================
-- ErrorList methods
-- =============================================================================

--- Append one error.
---@param path string
---@param msg string
---@param kind? "type"
function ErrorList:add(path, msg, kind)
  self[#self + 1] = M.new(path, msg, kind)
end

--- Append all errors of another list, keeping their order.
---@param errs jetb.internal.validator.ErrorList|jetb.internal.validator.Error[]
function ErrorList:append(errs)
  for _, err in ipairs(errs) do
    self[#self + 1] = err
  end
end

--- Render the errors as a multi-line string, one `  path: message` line per
--- error. The root is shown as `<root>`; an empty list renders as `  no errors`.
---@param label? string Optional heading, printed as `label:` before the list.
---@return string
function ErrorList:format(label)
  local lines = {}
  for _, err in ipairs(self) do
    lines[#lines + 1] = ("  %s: %s"):format(err.path == "" and "<root>" or err.path, err.msg)
  end
  local body = #lines > 0 and table.concat(lines, "\n") or "  no errors"
  return label and (label .. ":\n" .. body) or body
end

--- `tostring(errors)` is the same as `errors:format()`.
ErrorList.__tostring = function(self) return self:format() end

return M
