---@brief [[
--- Declarative validator + normalizer.
---
--- Schemas are built from small composable constructors. Validating a value
--- returns a result object that carries either the normalized value (defaults
--- applied, transforms run) or *all* collected errors, each with a path to the
--- offending value.
---
--- Example:
--- ```lua
--- local validator = require("jetb.internal.validator")
---
--- local schema = validator.object({
---   enable  = validator.boolean():default(true),
---   theme   = validator.enum("light", "dark"):default("dark"),
---   servers = validator.array(validator.object({
---     name    = validator.string(),
---     command = validator.array(validator.string()),
---   })):default({})
--- })
---
--- local result = validator.validate(schema, opts)
--- if not result.ok then
---   vim.notify(validator.format_errors(result.errors, "module"), vim.log.levels.ERROR)
---   return
--- end
--- local config = result.value
--- ```
---@brief ]]
local M = {}

-- =============================================================================
-- Types
-- =============================================================================

--- A single validation error.
---@class jetb.internal.validator.Error
---@field path string Path to the offending value: `""` for the root, otherwise e.g. `servers.lua_ls.settings`.
---@field msg string Human-readable description of the problem.
---@field kind? "type" Internal marker: set when the value has the wrong type/shape altogether. Used by `union` to tell "wrong branch" from "right branch, invalid inside".

--- Result of validating a value against a schema.
---
--- Always check `result.ok`, never `result.value`: `false` and `nil` are valid
--- normalized values. This is a single class rather than an `Ok|Fail` union on
--- purpose: lua-language-server does not narrow tagged unions by `ok`, which
--- would force a cast on every successful path.
---@class jetb.internal.validator.Result<T>
---@field ok boolean `true` when validation succeeded.
---@field value T The normalized value (defaults applied, transforms run). Only meaningful when `ok` is `true`; always `nil` otherwise. May also be `nil` for optional values.
---@field errors jetb.internal.validator.Error[] Every error found, in a deterministic order (keys are sorted). Empty when `ok` is `true`.

--- Options for `jetb.internal.validator.object`.
---@class jetb.internal.validator.ObjectOpts
---@field unknown? "error"|"strip"|"keep" What to do with keys that are not declared in the schema: `"error"` reports them (catches typos, default), `"strip"` silently drops them, `"keep"` copies them as-is.

--- A schema node. Create instances with the constructors on the module
--- (`validator.string()`, `validator.object()`, ...) and refine them with the
--- chainable methods below. Schemas are immutable: every method returns a new schema.
---@class jetb.internal.validator.Schema<T>
---@field name string Label used in error messages, e.g. `"boolean | table"`.
---@field package _fn fun(value: any, path: string): jetb.internal.validator.Result<T> Internal validation function.
local Schema = {}
Schema.__index = Schema

-- =============================================================================
-- Helpers
-- =============================================================================

--- Describe a value for error messages: type name plus the value itself for
--- strings, numbers and booleans.
---@param value any
---@return string
local function describe(value)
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
local function child_path(path, key)
  if type(key) == "number" then
    return ("%s[%d]"):format(path, key)
  end
  return path ~= "" and path .. "." .. tostring(key) or tostring(key)
end

--- Append all items of `source` to `destination`.
---@generic T
---@param destination T[]
---@param source T[]
local function extend(destination, source)
  for _, value in ipairs(source) do
    destination[#destination + 1] = value
  end
end

--- Build a successful result.
---@generic T
---@param value T
---@return jetb.internal.validator.Result<T>
local function ok(value) return { ok = true, value = value, errors = {} } end

--- Build a failed result.
---@param errors jetb.internal.validator.Error[]
---@return jetb.internal.validator.Result<any>
local function fail(errors) return { ok = false, value = nil, errors = errors } end

--- Build a failed result with a single error.
---@param path string
---@param msg string
---@param kind? "type"
---@return jetb.internal.validator.Result<any>
local function fail_at(path, msg, kind)
  return fail({ { path = path, msg = msg, kind = kind } })
end

--- Build a "wrong type/shape" failure: `expected <expected>, got <value>`.
---@param path string
---@param expected string
---@param value any
---@return jetb.internal.validator.Result<any>
local function mismatch(path, expected, value)
  return fail_at(path, ("expected %s, got %s"):format(expected, describe(value)), "type")
end

--- Create a schema node.
---@generic T
---@param name string Label for error messages (see `jetb.internal.validator.Schema.name`).
---@param fn fun(value: any, path: string): jetb.internal.validator.Result<T>
---@return jetb.internal.validator.Schema<T>
local function new(name, fn)
  return setmetatable({ name = name, _fn = fn }, Schema)
end

-- =============================================================================
-- Schema methods
-- =============================================================================

--- Validate `value` against this schema.
---@param value any
---@param path? string Path prefix used in error messages (default `""`).
---@return jetb.internal.validator.Result<T>
function Schema:validate(value, path)
  return self._fn(value, path or "")
end

--- Allow the value to be absent. `nil` passes and stays `nil`.
---@return jetb.internal.validator.Schema<T|nil>
function Schema:optional()
  return new(self.name .. "?", function(value, path)
    if value == nil then return ok(nil) end
    return self._fn(value, path)
  end)
end

--- Replace a missing (`nil`) value with a copy of `default`.
---
--- The default is run through the schema like any user-supplied value, so
--- nested defaults, transforms and refinements apply to it as well. For example,
--- `validator.object({ ... }):default({})` yields a fully populated table. Because of
--- this, `default` is typed as `any`: it is an *input* value, not necessarily an
--- already-normalized one. Put `:default()` last in a chain.
---@param default any
---@return jetb.internal.validator.Schema<T>
function Schema:default(default)
  return new(self.name, function(value, path)
    if value == nil then value = vim.deepcopy(default) end
    return self._fn(value, path)
  end)
end

--- Add an extra condition on the validated value.
---
--- `fn` returns a boolean and, optionally, an error message as a second value.
--- Alternatively pass the message as `msg`. Skipped when the value is `nil`
--- (after `:optional()`), so `fn` never receives `nil`.
---@param fn fun(value: any): boolean, string? Predicate receiving the validated value (a `T`); return `false[, message]` to reject.
---@param msg? string Error message used when `fn` does not return one (default `"validation failed"`).
---@return jetb.internal.validator.Schema<T>
function Schema:refine(fn, msg)
  return new(self.name, function(value, path)
    local result = self._fn(value, path)
    if not result.ok or result.value == nil then
      return result
    end
    local valid, reason = fn(result.value)
    if valid then
      return result
    end
    return fail_at(path, reason or msg or "validation failed")
  end)
end

--- Normalize the value *after* it has been validated.
---
--- `fn` returns the new value and, optionally, an error message as a second
--- value (which turns the result into a failure). Skipped when the value is `nil`
--- (after `:optional()`), so `fn` never receives `nil`.
---@generic U
---@param fn fun(value: any): U, string? Receives the validated value (a `T`); returns `new_value[, error_message]`.
---@return jetb.internal.validator.Schema<U>
function Schema:transform(fn)
  return new(self.name, function(value, path)
    local result = self._fn(value, path)
    if not result.ok or result.value == nil then
      return result
    end
    local new_value, reason = fn(result.value)
    if reason then
      return fail_at(path, reason)
    end
    return ok(new_value)
  end)
end

--- Feed the result of this schema into `nxt`.
---
--- The resulting schema keeps *this* schema's name, i.e. it is described by what
--- it accepts, which matters for `union` messages. Typical use: turn a boolean
--- into a table and let the table schema fill in its defaults:
--- `validator.boolean():transform(function(b) return { enabled = b } end):pipe(shape)`.
---@generic U
---@param next jetb.internal.validator.Schema<U> Schema that receives this schema's normalized value.
---@return jetb.internal.validator.Schema<U>
function Schema:pipe(next)
  return new(self.name, function(value, path)
    local result = self._fn(value, path)
    if not result.ok then
      return result
    end
    return next._fn(result.value, path)
  end)
end

-- =============================================================================
-- Primitives
-- =============================================================================

--- Schema for values of a given Lua `type()`.
---@generic T
---@param tname type
---@return jetb.internal.validator.Schema<T>
local function primitive(tname)
  return new(tname, function(value, path)
    if type(value) == tname then return ok(value) end
    return mismatch(path, tname, value)
  end)
end

--- A string.
---@return jetb.internal.validator.Schema<string>
function M.string() return primitive("string") end

--- A number (integer or float).
---@return jetb.internal.validator.Schema<number>
function M.number() return primitive("number") end

--- A boolean.
---@return jetb.internal.validator.Schema<boolean>
function M.boolean() return primitive("boolean") end

--- Any table (contents are not checked; see `object`, `array` and `map`).
---@return jetb.internal.validator.Schema<table>
function M.table() return primitive("table") end

--- A function.
---@return jetb.internal.validator.Schema<function>
function M.func() return primitive("function") end

--- Any value, including `nil`.
---@return jetb.internal.validator.Schema<any>
function M.any() return new("any", function(value) return ok(value) end) end

--- A number without a fractional part.
---@return jetb.internal.validator.Schema<integer>
function M.integer()
  return new("integer", function(value, path)
    if type(value) == "number" and value % 1 == 0 then return ok(value) end
    return mismatch(path, "integer", value)
  end)
end

--- One of the listed values, compared with `==`.
---@generic T : string|number|boolean
---@param ... T Allowed values.
---@return jetb.internal.validator.Schema<T>
function M.enum(...)
  local allowed = { ... }
  local names = {}
  for i, element in ipairs(allowed) do
    names[i] = type(element) == "string" and ("%q"):format(element) or tostring(element)
  end
  local label = table.concat(names, "|")
  return new(label, function(value, path)
    for _, element in ipairs(allowed) do
      if value == element then return ok(value) end
    end
    return mismatch(path, label, value)
  end)
end

--- Alias of `validator.enum`; reads better with a single value.
M.literal = M.enum

-- =============================================================================
-- Composites
-- =============================================================================

--- A table with a fixed set of keys, each validated by its own schema.
--- Missing keys are validated as `nil`, so a field is required unless its schema
--- is `:optional()` or has a `:default()`.
---@param fields table<string, jetb.internal.validator.Schema<any>> Schema for each key.
---@param opts? jetb.internal.validator.ObjectOpts
---@return jetb.internal.validator.Schema<table<string, any>>
function M.object(fields, opts)
  opts = opts or {}
  local unknown = M.assert(
    M.enum("error", "strip", "keep"):default("error"),
    opts.unknown
  )
  local keys = vim.tbl_keys(fields)
  local names = {}
  for i, key in ipairs(keys) do
    names[i] = tostring(key)
  end
  local known = table.concat(names, ", ")

  return new("table", function(value, path)
    if type(value) ~= "table" then
      return mismatch(path, "table", value)
    end
    local out, errors = {}, {}

    for _, key in ipairs(keys) do
      local result = fields[key]._fn(value[key], child_path(path, key))
      if result.ok then
        out[key] = result.value
      else
        extend(errors, result.errors)
      end
    end

    for _, key in ipairs(vim.tbl_keys(value)) do
      if fields[key] == nil then
        if unknown == "error" then
          errors[#errors + 1] = {
            path = child_path(path, key),
            msg = ("unknown key (known: %s)"):format(#known > 0 and known or "{}"),
          }
        elseif unknown == "keep" then
          out[key] = value[key]
        elseif unknown == "strip" then
          -- drop silently
        end
      end
    end

    if #errors > 0 then
      return fail(errors)
    end
    return ok(out)
  end)
end

--- A list (sequence) whose items all match `item`. Dictionaries are rejected.
---@generic T
---@param item jetb.internal.validator.Schema<T> Schema for each element.
---@return jetb.internal.validator.Schema<T[]>
function M.array(item)
  return new(item.name .. "[]", function(value, path)
    if not vim.islist(value) then
      return mismatch(path, "list", value)
    end
    local out, errors = {}, {}
    for i = 1, #value do
      local result = item._fn(value[i], child_path(path, i))
      if result.ok then
        out[i] = result.value
      else
        extend(errors, result.errors)
      end
    end
    if #errors > 0 then
      return fail(errors)
    end
    return ok(out)
  end)
end

--- A dictionary with arbitrary keys: every key matches `key_schema` and every
--- value matches `val_schema`.
---@generic K, V
---@param key_schema jetb.internal.validator.Schema<K>
---@param value_schema jetb.internal.validator.Schema<V>
---@return jetb.internal.validator.Schema<table<K, V>>
function M.map(key_schema, value_schema)
  return new("table", function(value, path)
    if type(value) ~= "table" then
      return mismatch(path, "table", value)
    end
    local out, errors = {}, {}
    for _, key in ipairs(vim.tbl_keys(value)) do
      local cpath = child_path(path, key)
      local kresult = key_schema._fn(key, cpath)
      local vresult = value_schema._fn(value[key], cpath)
      if not kresult.ok then
        extend(errors, kresult.errors)
      elseif not vresult.ok then
        extend(errors, vresult.errors)
      else
        out[kresult.value] = vresult.value
      end
    end
    if #errors > 0 then
      return fail(errors)
    end
    return ok(out)
  end)
end

--- One of several schemas; the first one that accepts the value wins, and its
--- normalized value is returned.
---
--- For error reporting, a variant whose type matched but which failed *inside*
--- (a nested field, `refine`, `transform`) is preferred over the generic
--- `expected A | B, got X`, so users see the real problem. Among such
--- candidates the one with the fewest errors is reported.
---@param ... jetb.internal.validator.Schema<any> Alternatives, tried in order.
---@return jetb.internal.validator.Schema<any>
function M.union(...)
  local variants = { ... }
  local names = {}
  for i, schema in ipairs(variants) do
    names[i] = schema.name
  end
  local label = table.concat(names, "|")

  return new(label, function(value, path)
    local best
    for _, variant in ipairs(variants) do
      local result = variant._fn(value, path)
      if result.ok then
        return result
      end

      local type_mismatch = false
      for _, error in ipairs(result.errors) do
        if error.path == path and error.kind == "type" then
          type_mismatch = true
          break
        end
      end
      if not type_mismatch and (best == nil or #result.errors < #best) then
        best = result.errors
      end
    end
    if best then
      return fail(best)
    end
    return mismatch(path, label, value)
  end)
end

--- Defer schema construction until first use. Needed for recursive structures,
--- where a schema refers to itself:
--- ```lua
--- local menu
--- menu = validator.lazy(function()
---   return validator.object({
---     label = validator.string(),
---     items = validator.array(menu):default({}),
---   })
--- end, "menu")
--- ```
---@generic T
---@param fn fun(): jetb.internal.validator.Schema<T> Called once, on first validation; its result is cached.
---@param name? string Label for error messages (default `"lazy"`).
---@return jetb.internal.validator.Schema<T>
function M.lazy(fn, name)
  local cached
  return new(name or "lazy", function(value, path)
    cached = cached or fn()
    return cached._fn(value, path)
  end)
end

--- Function form of `schema:optional()`.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@return jetb.internal.validator.Schema<T|nil>
function M.optional(schema) return schema:optional() end

-- =============================================================================
-- Entry points
-- =============================================================================

--- Validate and normalize `value`. Equivalent to `schema:validate(value)`.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@param value any
---@return jetb.internal.validator.Result<T>
function M.validate(schema, value)
  return schema:validate(value, "")
end

--- Render errors as a multi-line string, one `  path: message` line per error.
--- The root is shown as `<root>`.
---@param errors jetb.internal.validator.Error[]
---@param label? string Optional heading, printed as `label:` before the list.
---@return string
function M.format_errors(errors, label)
  local lines = {}
  for _, error in ipairs(errors) do
    lines[#lines + 1] = ("  %s: %s"):format(
      error.path == "" and "<root>" or error.path,
      error.msg
    )
  end
  local body = #lines > 0 and table.concat(lines, "\n") or "  no errors"
  return label and label .. ":\n" .. body or body
end

--- Return the normalized value, or raise an error (level 0, no traceback
--- prefix) containing the formatted list of problems.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@param value any
---@param label? string Heading for the error message (default `"invalid value"`).
---@return T
function M.assert(schema, value, label)
  local result = schema:validate(value, "")
  if not result.ok then
    error(M.format_errors(result.errors, label or "invalid value"), 0)
  end
  return result.value
end

return M
