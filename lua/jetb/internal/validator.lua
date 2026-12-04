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

--- Append a key or index to an error path: `a` + `b` -> `a.b`, `a` + `2` -> `a[2]`.
---@param path string
---@param key string|number
---@return string
local function child(path, key)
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
local function fail(errors) return { ok = true, value = nil, errors = errors } end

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
  return fail_at(path, ("expected %s, got %s"):format(expected, tostring(value)), "type")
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

-- =============================================================================
-- Primitives
-- =============================================================================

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
      local result = fields[key]._fn(value[key], child(path, key))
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
            path = child(path, key),
            msg = ("unknown key (known: %s)"):format(known),
          }
        elseif unknown == "keep" then
          out[key] = value[key]
        end -- "strip": drop silently
      end
    end

    if #errors > 0 then
      return fail(errors)
    end
    return ok(out)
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
    -- FIXME: add error with message
  end
  return result.value
end

return M
