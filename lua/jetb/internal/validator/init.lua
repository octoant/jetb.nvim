---@brief [[
--- **INTERNAL**: not part of the public API of `jetb`; may change or disappear
--- without notice. 
---
--- Validator runner: checks a value against a schema and returns the normalized
--- value or the collected errors. Schemas themselves (builders, `Schema` class,
--- result and error-list types) live in `validator.schema`.
---
--- Rendering errors is a method of the error list:
--- ```lua
--- local opts, errs = validator.validate(schema, user_opts)
--- if errs then
---   print(errs:format("jetb")) -- "jetb:\n  servers[2].command: expected list, got string"
--- end
--- ```
---@brief ]]

---@class jetb.internal.validator
local M = {}

--- Validate and normalize `value`.
---
--- Pass `{ unknown = "strip" }` (or `"keep"`) to stop unknown keys from failing
--- validation in *every* nested `object` that does not pin its own policy,
--- without rebuilding the schema.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@param value any
---@param opts? jetb.internal.validator.Context Per-call options.
---@return T
---@return jetb.internal.validator.ErrorList?
function M.validate(schema, value, opts)
  return schema:validate(value, "", opts)
end

--- Return the normalized value, or raise an error (level 0, no traceback
--- prefix) containing the formatted list of problems.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@param value any
---@param label? string Heading for the error message (default `"invalid value"`).
---@param opts? jetb.internal.validator.Context Per-call options, see `validate`.
---@return T
---@return jetb.internal.validator.ErrorList?
function M.assert(schema, value, label, opts)
  local result, errs = M.validate(schema, value, opts)
  if errs then
    error(errs:format(label or "invalid value"), 0)
  end
  return result
end

return M
