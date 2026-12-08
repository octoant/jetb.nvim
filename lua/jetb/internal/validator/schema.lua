---@brief [[
--- **INTERNAL**: not part of the public API of `jetb`; may change or disappear
--- without notice.
---
--- Schema declaration: the `Schema` class (chainable `:optional`, `:default`,
--- `:check`, `:map`, `:pipe`), the builders (`string`, `object`, `array`,
--- `union`, ...) and the error list with its `:format()` method.
---
--- This module only describes data. To check a value, use `validator.validate` /
--- `validator.assert` (module `validator`) or call `schema:validate(value)` directly.
---
--- Example:
--- ```lua
--- local validator = require("jetb.internal.validator")
--- local S         = require("jetb.internal.validator.schema")
---
--- local schema = S.object({
---   enabled = S.boolean:default(true),
---   theme   = S.enum("light", "dark"):default("dark"),
---   servers = S.array(S.object({
---     name    = S.string,
---     command = S.array(S.string),
---   })):defaault({}),
--- })
--- 
--- local opts, errs = validator.validate(schema, user_opts)
--- if errs then
---   vim.notify(errs:format("jetb"), vim.log.levels.ERROR)
---   return
--- end
--- ```
---
--- Extension API: `new`, `ok`, `fail`, `fail_at`, `mismatch` and the `Schema` class
--- are exported too, so you can write your own constructors without touching the library:
--- ```lua
--- --- A non-empty string.
--- ---@return jetb.internal.validator.Schema<string>
--- local function nonempty()
---   return s.new("non-empty string", function(val, path)
---     if type(val) ~= string then
---       return s.mismatch(path, "string", val)
---     end
---     if val == "" then return s.fail_at(path, "must not be empty") end
---     return s.ok(val)
---   end)
--- end
--- ```
---@brief ]]

local util = require("jetb.internal.validator.util")

-- =============================================================================
-- Types
-- =============================================================================

--- A single validation error.
---@class jetb.internal.validator.Error
---@field path string Path to the offending value: `""` for the root, otherwise e.g. `servers.lua_ls.settings`.
---@field msg string Human-readable description of the problem.
---@field kind? "type" Internal marker: set when the value has the wrong type/shape altogether. Used by `union` to tell "wrong branch" from "right branch, invalid inside".

--- Ordered list of validation errors. Index it like an array (`errors[1].path`),
--- or render it with `errors:format()`; `tostring(errors)` does the same.
---@class jetb.internal.validator.ErrorList
---@field [integer] jetb.internal.validator.Error
local ErrorList = {}
ErrorList.__index = ErrorList

--- Render the errors as a multi-line string, one `  path: message` line per
--- error. The root is shown as `<root>`.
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

ErrorList.__tostring = function(self) return self:format() end

--- Per-call validation options. They travel with the value down through every
--- node, so constructors that validate children must pass `ctx` on
--- (`child:validate(v, path, ctx)`).
---@class jetb.internal.validator.Context
---@field unknown? "error"|"strip"|"keep" Default policy for keys not declared in an `object` schema: `"error"` reports them (default), `"strip"` drops them, `"keep"` copies them as-is. An `object` that sets its own `unknown` option keeps it.

--- A schema node. Create instances with the constructors on the `schema` module
--- (`schema.string()`, `schema.object()`, ...) and refine them with the
--- chainable methods below. Schemas are immutable: every method returns a new schema.
---@class jetb.internal.validator.Schema<T>
---@field name string Label used in error messages, e.g. `"boolean | table"`.
---@field package _fn fun(value: any, path: string, ctx: jetb.internal.validator.Context): T, jetb.internal.validator.ErrorList? Internal validation function.
local Schema = {}
Schema.__index = Schema

--- Shared empty context for calls that pass none (never mutated).
---@type jetb.internal.validator.Context
local EMPTY_CTX = {}

---@class jetb.internal.validator.Builders
local S = {}

--- The `Schema` class table. Exposed so advanced users can add their own
--- chainable methods (`function Schema:nullable() ... end`).
S.Schema = Schema

-- =============================================================================
-- Result helpers and constructor (also part of the extension API)
-- =============================================================================

--- Build a successful result.
---@generic T
---@param value T
---@return T
---@return nil errs
function S.ok(value)
  return value, nil
end

--- Build a failed result from a list of errors.
---@param errs jetb.internal.validator.Error[]
---@return nil
---@return jetb.internal.validator.ErrorList errs
function S.fail(errs)
  return nil, setmetatable(errs, ErrorList)
end

--- Build a failed result with a single error.
---@param path string
---@param msg string
---@param kind? "type" Pass `"type"` for "wrong type/shape" errors (see `jetb.internal.validator.Error.kind`).
---@return nil
---@return jetb.internal.validator.ErrorList errs
function S.fail_at(path, msg, kind)
  return S.fail({ { path = path, msg = msg, kind = kind } })
end

--- Build a "wrong type/shape" failure: `expected <expected>, got <value>`.
---@param path string
---@param expected string
---@param value any
---@return nil
---@return jetb.internal.validator.ErrorList errs
function S.mismatch(path, expected, value)
  return S.fail_at(path, ("expected %s, got %s"):format(expected, util.describe(value)), "type")
end

--- Create a schema node.
---@generic T
---@param name string Label for error messages (see `jetb.internal.validator.Schema.name`).
---@param fn fun(value: any, path: string, ctx: jetb.internal.validator.Context): T, jetb.internal.validator.ErrorList? Receives the raw value, its path and the call's context; pass `ctx` on to child schemas.
function S.new(name, fn)
  return setmetatable({ name = name, _fn = fn }, Schema)
end

local ok, fail, fail_at, mismatch, new = S.ok, S.fail, S.fail_at, S.mismatch, S.new

-- =============================================================================
-- Schema methods
-- =============================================================================

--- Validate `value` against this schema.
---@param value any
---@param path? string Path prefix used in error messages (default `""`).
---@param ctx jetb.internal.validator.Context|nil Per-call options (default: none).
---@return T
---@return jetb.internal.validator.ErrorList? errs
function Schema:validate(value, path, ctx)
  local schema = S.object({
    unknown = S.enum("error", "strip", "keep"):optional(),
  }):default(EMPTY_CTX)

  local opts, errs = schema._fn(ctx, "ctx", EMPTY_CTX)
  if errs then
    error(errs:format("validate"), 0)
  end
  return self._fn(value, path or "", opts)
end

--- Allow the value to be absent. `nil` passes and stays `nil`.
---@return jetb.internal.validator.Schema<T|nil>
function Schema:optional()
  local inner = self
  return new(inner.name .. "?", function(val, path, ctx)
    if val == nil then
      return ok(nil)
    end
    return inner._fn(val, path, ctx)
  end)
end

--- Replace a missing (`nil`) value with a copy of `default`.
---
--- The default is run through the schema like any user-supplied value, so
--- nested defaults, transforms and refinements apply to it as well. For example,
--- `S.object({ ... }):default({})` yields a fully populated table. Because of
--- this, `default` is typed as `any`: it is an *input* value, not necessarily an
--- already-normalized one. Put `:default()` last in a chain.
---@param value any
---@return jetb.internal.validator.Schema<T>
function Schema:default(value)
  local inner = self
  return new(inner.name, function(val, path, ctx)
    if val == nil then
      val = vim.deepcopy(value)
    end
    return inner._fn(val, path, ctx)
  end)
end

--- Add an extra condition on the validated value.
---
--- `predicate` returns a boolean and, optionally, an error message as a second
--- value. Alternatively pass the message as `msg`. Skipped when the value is
--- `nil` (after `:optional()`), so `fn` never receives `nil`.
---@param predicate fun(value: any): boolean, string? Predicate receiving the validated value (a `T`); return `false[, message]` to reject.
---@param msg? string Error message used when `predicate` does not return one (default `"validation failed"`).
---@return jetb.internal.validator.Schema<T>
function Schema:check(predicate, msg)
  local inner = self
  return new(inner.name, function(val, path, ctx)
    local nval, errs = inner._fn(val, path, ctx)
    if errs or nval == nil then
      return nval, errs
    end
    local valid, reason = predicate(nval)
    if valid then
      return ok(nval)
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
function Schema:map(fn)
  local inner = self
  return new(inner.name, function(val, path, ctx)
    local nval, errs = inner._fn(val, path, ctx)
    if errs or nval == nil then
      return nval, errs
    end
    local nnval, reason = fn(nval)
    if reason then
      return fail_at(path, reason)
    end
    return ok(nnval)
  end)
end

--- Feed the result of this schema into `next`.
---
--- The resulting schema keeps *this* schema's name, i.e. it is described by what
--- it accepts, which matters for `union` messages. Typical use: turn a boolean
--- into a table and let the table schema fill in its defaults:
--- `S.boolean:map(function(b) return { enabled = b } end):pipe(shape)`.
---@generic U
---@param next jetb.internal.validator.Schema<U> Schema that receives this schema's normalized value.
---@return jetb.internal.validator.Schema<U>
function Schema:pipe(next)
  local this = self
  return new(this.name, function(val, path, ctx)
    local nval, errs = this._fn(val, path, ctx)
    if errs then
      return nval, errs
    end
    return next._fn(nval, path, ctx)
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
  return new(tname, function(val, path)
    if type(val) == tname then return ok(val) end
    return mismatch(path, tname, val)
  end)
end

--- A string.
---@type jetb.internal.validator.Schema<string>
S.string = primitive("string")

--- A number (integer or float).
---@type jetb.internal.validator.Schema<number>
S.number = primitive("number")

--- A number without a fractional part.
---@type jetb.internal.validator.Schema<integer>
S.integer = new("integer", function(val, path)
  if type(val) == "number" and val % 1 == 0 then return ok(val) end
  return mismatch(path, "integer", val)
end)

--- A boolean.
---@type jetb.internal.validator.Schema<boolean>
S.boolean = primitive("boolean")

--- Any table (contents are not checked; see `object`, `array` and `map`).
---@type jetb.internal.validator.Schema<table>
S.table = primitive("table")

--- A function.
---@type jetb.internal.validator.Schema<function>
S.func = primitive("function")

--- Any value, including `nil`.
---@type jetb.internal.validator.Schema<any>
S.any = new("any", function(val) return ok(val) end)

--- One of the listed values, compared with `==`.
---@generic T : string|number|boolean
---@param ... T Allowed values.
---@return jetb.internal.validator.Schema<T>
function S.enum(...)
  local allowed = { ... }
  local names = {}
  for i, element in ipairs(allowed) do
    names[i] = type(element) == "string" and ("%q"):format(element) or tostring(element)
  end
  local label = table.concat(names, "|")
  return new(label, function(val, path)
    for _, element in ipairs(allowed) do
      if val == element then return ok(val) end
    end
    return mismatch(path, label, val)
  end)
end

--- Alias of `schema.enum`; reads better with a single value.
S.literal = S.enum

-- =============================================================================
-- Composited
-- =============================================================================

local append = util.append
local extend = util.extend

--- Options for `schema.object`.
---@class jetb.internal.validator.ObjectOpts
---@field unknown? "error"|"strip"|"keep" What to do with keys that are not declared in the schema: `"error"` reports them (catches typos), `"strip"` silently drops them, `"keep"` copies them as-is. When omitted, the policy comes from the `unknown` option passed to `validate()` / `assert()` (default `"error"`). When set, it is pinned and the call-level option does not override it.

--- A table with a fixed set of keys, each validated by its own schema.
--- Missing keys are validated as `nil`, so a field is required unless its schema
--- is `:optional()` or has a `:default()`.
---@param fields table<string, jetb.internal.validator.Schema<any>> Schema for each key.
---@param opts? jetb.internal.validator.ObjectOpts
---@return jetb.internal.validator.Schema<table<string, any>>
function S.object(fields, opts)
  opts = opts or {}
  local pinned, perrs = S.enum("error", "strip", "keep"):optional()._fn(opts.unknown, "opts.unknown", EMPTY_CTX)
  if perrs then
    error(perrs:format("object"), 0)
  end

  local keys = vim.tbl_keys(fields)
  local names = {}
  for i, key in ipairs(keys) do
    names[i] = tostring(key)
  end
  local known = #names > 0 and table.concat(names, ", ") or "{}"

  return new("table", function(val, path, ctx)
    if type(val) ~= "table" then
      return mismatch(path, "table", val)
    end
    local nval, errs = {}, {}
    local unknown = pinned or ctx.unknown or "error"

    for _, key in ipairs(keys) do
      local nnval, nerrs = fields[key]._fn(val[key], append(path, key), ctx)
      if nerrs then
        extend(errs, nerrs)
      else
        nval[key] = nnval
      end
    end

    for _, key in ipairs(vim.tbl_keys(val)) do
      if fields[key] == nil then
        if unknown == "error" then
          errs[#errs + 1] = {
            path = append(path, key),
            msg = ("unknown key (known %s)"):format(known)
          }
        elseif unknown == "keep" then
          nval[key] = val[key]
        elseif unknown == "strip" then
          -- do nothing
        end
      end
    end

    if #errs > 0 then
      return fail(errs)
    end
    return ok(nval)
  end)
end

--- A list (sequence) whose items all match `item`. Dictionaries are rejected.
---@generic T
---@param item jetb.internal.validator.Schema<T> Schema for each element.
---@return jetb.internal.validator.Schema<T[]>
function S.array(item)
  return new(item.name .. "[]", function(val, path, ctx)
    if not vim.islist(val) then
      return mismatch(path, "list", val)
    end
    local nval, errs = {}, {}
    for i = 1, #val do
      local nnval, nerrs = item._fn(val[i], append(path, i), ctx)
      if nerrs then
        extend(errs, nerrs)
      else
        nval[i] = nnval
      end
    end
    if #errs > 0 then
      return fail(errs)
    end
    return ok(nval)
  end)
end

--- A dictionary with arbitrary keys: every key matches `key` and every value
--- matches `value`.
---@generic K, V
---@param key jetb.internal.validator.Schema<K>
---@param value jetb.internal.validator.Schema<V>
---@return jetb.internal.validator.Schema<table<K, V>>
function S.map(key, value)
  return new("table", function(val, path, ctx)
    if type(val) ~= "table" then
      return mismatch(path, "table", val)
    end
    local nval, errs = {}, {}
    for _, k in ipairs(vim.tbl_keys(val)) do
      local cpath = append(path, k)
      local kval, kerrs = key._fn(k, cpath, ctx)
      local vval, verrs = value._fn(val[k], cpath, ctx)
      if kerrs then
        extend(errs, kerrs)
      elseif verrs then
        extend(errs, verrs)
      else
        nval[kval] = vval
      end
    end
    if #errs > 0 then
      return fail(errs)
    end
    return ok(nval)
  end)
end

--- One of several schemas; the first one that accepts the value wins, and its
--- normalized value is returned.
---
--- For error reporting, a variant whose type matched but which failed *inside*
--- (a nested field, `check`, `map`) is preferred over the generic
--- `expected A | B, got X`, so users see the real problem. Among such
--- candidates the one with the fewest errors is reported.
---@param ... jetb.internal.validator.Schema<any> Alternatives, tried in order.
---@return jetb.internal.validator.Schema<any>
function S.union(...)
  local variants = { ... }
  local names = {}
  for i, schema in ipairs(variants) do
    names[i] = schema.name
  end
  local label = table.concat(names, "|")

  return new(label, function(val, path, ctx)
    local best
    for _, variant in ipairs(variants) do
      local nval, errs = variant._fn(val, path, ctx)
      if not errs then
        return ok(nval)
      end

      local tmismatch = false
      for _, err in ipairs(errs) do
        if err.path == path and err.kind == "type" then
          tmismatch = true
          break
        end
      end
      if not tmismatch and (best == nil or #errs < #best) then
        best = errs
      end
    end
    if best then
      return fail(best)
    end
    return mismatch(path, label, val)
  end)
end

--- Defer schema construction until first use. Needed for recursive structures,
--- where a schema refers to itself:
--- ```lua
--- local menu
--- menu = S.lazy(function()
---   return S.object({
---     label = S.string,
---     items = S.array(menu).default({}),
---   })
--- end, "menu")
--- ```
---@generic T
---@param fn fun(): jetb.internal.validator.Schema<T> Called once, on first validation; its result is cached.
---@param name? string Label for error messages (default `"lazy"`).
---@return jetb.internal.validator.Schema<T>
function S.lazy(fn, name)
  local cached
  return new(name or "lazy", function(val, path, ctx)
    cached = cached or fn()
    return cached._fn(val, path, ctx)
  end)
end

--- Function form of `schema:optional()`.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@return jetb.internal.validator.Schema<T|nil>
function S.optional(schema) return schema:optional() end

return S
