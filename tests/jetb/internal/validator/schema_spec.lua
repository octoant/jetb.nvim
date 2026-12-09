---@module "luassert"

local S = require("jetb.internal.validator.schema")

--- `path: message` lines of an error list, sorted: `object` visits its keys in
--- hash order, so the order of independent errors is not part of the contract.
---@param errs jetb.internal.validator.ErrorList?
---@return string[]
local function lines(errs)
  local result = {}
  for _, err in ipairs(errs or {}) do
    result[#result + 1] = ("%s: %s"):format(err.path, err.msg)
  end
  table.sort(result)
  return result
end

--- Assert that `value` is rejected by `schema` and return the sorted error lines.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@param value any
---@param ctx? jetb.internal.validator.Context
---@return string[]
local function rejects(schema, value, ctx)
  local result, errs = schema:validate(value, ctx)
  assert.is_nil(result)
  assert.not_nil(errs, "expected validation to fail")
  return lines(errs)
end

--- Assert that `value` is accepted by `schema` and return the normalized value.
---@generic T
---@param schema jetb.internal.validator.Schema<T>
---@param value any
---@param ctx? jetb.internal.validator.Context
---@return any
local function accepts(schema, value, ctx)
  local result, errs = schema:validate(value, ctx)
  assert.is_nil(errs, errs and tostring(errs))
  return result
end

describe("validator.schema", function()
  describe("result helpers", function()
    it("ok() returns the value and no errors", function()
      local val, errs = S.ok(42)
      assert.are.equal(42, val)
      assert.is_nil(errs)
    end)

    it("fail() returns nil and an error list", function()
      local val, errs = S.fail({ { path = "a", msg = "x" } })
      assert.is_nil(val)
      assert.are.equal(1, #errs)
      assert.are.equal("  a: x", errs:format())
    end)

    it("fail_at() builds a single error", function()
      local _, errs = S.fail_at("a.b", "boom")
      assert.same({ { path = "a.b", msg = "boom" } }, { unpack(errs) })
      assert.is_nil(errs[1].kind)
    end)

    it("fail_at() can mark the error as a type error", function()
      local _, errs = S.fail_at("a", "boom", "type")
      assert.are.equal("type", errs[1].kind)
    end)

    it("mismatch() describes what was expected and what was given", function()
      local _, errs = S.mismatch("a", "string", 1)
      assert.are.equal("expected string, got number 1", errs[1].msg)
      assert.are.equal("a", errs[1].path)
      assert.are.equal("type", errs[1].kind)
    end)

    it("new() creates a schema with a name", function()
      local schema = S.new("thing", function(value) return S.ok(value) end)
      assert.are.equal("thing", schema.name)
      assert.are.equal(1, accepts(schema, 1))
    end)

    it("supports custom constructors (extension API)", function()
      local function nonempty()
        return S.new("non-empty string", function(val, path)
          if type(val) ~= "string" then
            return S.mismatch(path, "string", val)
          end
          if val == "" then
            return S.fail_at(path, "must not be empty")
          end
          return S.ok(val)
        end)
      end

      local schema = S.object({ name = nonempty() })
      assert.same({ name = "x" }, accepts(schema, { name = "x" }))
      assert.same({ "name: must not be empty" }, rejects(schema, { name = "" }))
      assert.same({ "name: expected string, got number 1" }, rejects(schema, { name = 1 }))
    end)

    it("exports the Schema class so chainable methods can be added", function()
      -- The method is injected on purpose (that is the point of the test), so
      -- LuaLS can't know about it.
      ---@diagnostic disable: inject-field, undefined-field
      function S.Schema:nonempty()
        return self:check(function(value) return value ~= "" end, "must not be empty")
      end
      local ok, err = pcall(function()
        assert.are.equal("x", accepts(S.string:nonempty(), "x"))
        assert.same({ ": must not be empty" }, rejects(S.string:nonempty(), ""))
      end)
      S.Schema.nonempty = nil
      ---@diagnostic enable: inject-field, undefined-field
      assert.is_true(ok, err)
    end)
  end)

  describe("Schema:validate()", function()
    it("returns the normalized value and no errors", function()
      local val, errs = S.string:validate("x")
      assert.are.equal("x", val)
      assert.is_nil(errs)
    end)

    it("works without a context", function()
      assert.are.equal("x", accepts(S.string, "x", nil))
      assert.are.equal("x", accepts(S.string, "x", {}))
    end)

    it("rejects an unknown policy in the context", function()
      ---@diagnostic disable-next-line: assign-type-mismatch
      local ok, err = pcall(S.string.validate, S.string, "x", { unknown = "bogus" })
      assert.is_false(ok)
      assert.are.equal('validate:\n  ctx.unknown: expected "error"|"strip"|"keep", got string "bogus"', err)
    end)

    it("rejects unknown keys in the context", function()
      local ok, err = pcall(S.string.validate, S.string, "x", { nope = true })
      assert.is_false(ok)
      assert.is_truthy(tostring(err):find("ctx.nope: unknown key", 1, true))
    end)

    it("rejects a context that is not a table", function()
      local ok, err = pcall(S.string.validate, S.string, "x", "strip")
      assert.is_false(ok)
      assert.is_truthy(tostring(err):find('ctx: expected table, got string "strip"', 1, true))
    end)

    it("does not share state between calls", function()
      local schema = S.object({ a = S.string })
      assert.same({ "extra: unknown key (known a)" }, rejects(schema, { a = "x", extra = 1 }))
      assert.same({ a = "x" }, accepts(schema, { a = "x", extra = 1 }, { unknown = "strip" }))
      assert.same({ "extra: unknown key (known a)" }, rejects(schema, { a = "x", extra = 1 }))
    end)
  end)

  describe("Schema:validate()", function()
    it("returns the normalized value and no errors", function()
      local val, errs = S.string:validate("x")
      assert.are.equal("x", val)
      assert.is_nil(errs)
    end)

    it("works without a context", function()
      assert.are.equal("x", accepts(S.string, "x", nil))
      assert.are.equal("x", accepts(S.string, "x", {}))
    end)

    it("rejects an unknown policy in the context", function()
      ---@diagnostic disable-next-line: assign-type-mismatch
      local ok, err = pcall(S.string.validate, S.string, "x", { unknown = "bogus" })
      assert.is_false(ok)
      assert.are.equal('validate:\n  ctx.unknown: expected "error"|"strip"|"keep", got string "bogus"', err)
    end)

    it("rejects unknown keys in the context", function()
      local ok, err = pcall(S.string.validate, S.string, "x", { nope = true })
      assert.is_false(ok)
      assert.is_truthy(tostring(err):find("ctx.nope: unknown key", 1, true))
    end)

    it("rejects a context that is not a table", function()
      local ok, err = pcall(S.string.validate, S.string, "x", "strip")
      assert.is_false(ok)
      assert.is_truthy(tostring(err):find('ctx: expected table, got string "strip"', 1, true))
    end)

    it("does not share state between calls", function()
      local schema = S.object({ a = S.string })
      assert.same({ "extra: unknown key (known a)" }, rejects(schema, { a = "x", extra = 1 }))
      assert.same({ a = "x" }, accepts(schema, { a = "x", extra = 1 }, { unknown = "strip" }))
      assert.same({ "extra: unknown key (known a)" }, rejects(schema, { a = "x", extra = 1 }))
    end)
  end)

  describe("primitives", function()
    it("string", function()
      assert.are.equal("x", accepts(S.string, "x"))
      assert.are.equal("", accepts(S.string, ""))
      assert.same({ ": expected string, got number 1" }, rejects(S.string, 1))
    end)

    it("number accepts integers and floats", function()
      assert.are.equal(1, accepts(S.number, 1))
      assert.are.equal(1.5, accepts(S.number, 1.5))
      assert.same({ ': expected number, got string "1"' }, rejects(S.number, "1"))
    end)

    it("integer rejects fractions and non-numbers", function()
      assert.are.equal(3, accepts(S.integer, 3))
      assert.are.equal(-3, accepts(S.integer, -3))
      assert.are.equal(2.0, accepts(S.integer, 2.0))
      assert.same({ ': expected integer, got number 1.5' }, rejects(S.integer, 1.5))
      assert.same({ ': expected integer, got string "1"' }, rejects(S.integer, "1"))
      assert.same({ ': expected integer, got nil' }, rejects(S.integer, nil))
    end)

    it("boolean keeps false", function()
      assert.is_true(accepts(S.boolean, true))
      assert.is_false(accepts(S.boolean, false))
      assert.same({ ": expected boolean, got number 0" }, rejects(S.boolean, 0))
    end)

    it("table", function()
      local tbl = { 1, a = 2 }
      assert.are.equal(tbl, accepts(S.table, tbl))
      assert.same({ ': expected table, got string "x"' }, rejects(S.table, "x"))
    end)

    it("func", function()
      local fun = function() end
      assert.are.equal(fun, accepts(S.func, fun))
      assert.same({ ": expected function, got table" }, rejects(S.func, {}))
    end)

    it("any accepts everything, including nil", function()
      assert.is_nil(accepts(S.any, nil))
      assert.are.equal(1, accepts(S.any, 1))
      assert.same({ 1 }, accepts(S.any, { 1 }))
    end)

    it("nil is rejected by every non-any primitive", function()
      assert.same({ ": expected string, got nil" }, rejects(S.string, nil))
      assert.same({ ": expected number, got nil" }, rejects(S.number, nil))
      assert.same({ ": expected boolean, got nil" }, rejects(S.boolean, nil))
      assert.same({ ": expected table, got nil" }, rejects(S.table, nil))
      assert.same({ ": expected function, got nil" }, rejects(S.func, nil))
    end)

    it("have readable names", function()
      assert.are.equal("string", S.string.name)
      assert.are.equal("number", S.number.name)
      assert.are.equal("integer", S.integer.name)
      assert.are.equal("boolean", S.boolean.name)
      assert.are.equal("table", S.table.name)
      assert.are.equal("function", S.func.name)
      assert.are.equal("any", S.any.name)
    end)
  end)

  describe("enum()", function()
    it("accepts only the listed values", function()
      local schema = S.enum("light", "dark")
      assert.are.equal("light", accepts(schema, "light"))
      assert.are.equal("dark", accepts(schema, "dark"))
      assert.same({ ': expected "light"|"dark", got string "auto"' }, rejects(schema, "auto"))
    end)

    it("supports numbers and booleans", function()
      local schema = S.enum(1, 2, true)
      assert.are.equal(2, accepts(schema, 2))
      assert.is_true(accepts(schema, true))
      assert.are.equal("1|2|true", schema.name)
      assert.same({ ": expected 1|2|true, got boolean false" }, rejects(schema, false))
    end)

    it("compares values strictly", function()
      assert.same({ ': expected 1, got string "1"' }, rejects(S.enum(1), "1"))
    end)

    it("is names after its values", function()
      assert.are.equal('"a"|"b"', S.enum("a", "b").name)
    end)

    it("literal() is an alias", function()
      assert.are.equal(S.enum, S.literal)
      assert.are.equal("a", accepts(S.literal("a"), "a"))
      assert.same({ ': expected "a", got string "b"' }, rejects(S.literal("a"), "b"))
    end)
  end)

  describe("optional()", function()
    it("lets nil through", function()
      assert.is_nil(accepts(S.string:optional(), nil))
    end)

    it("still validates present values", function()
      assert.are.equal("x", accepts(S.string:optional(), "x"))
      assert.same({ ": expected string, got number 1" }, rejects(S.string:optional(), 1))
    end)

    it("keeps false for booleans", function()
      assert.is_false(accepts(S.boolean:optional(), false))
    end)

    it("marks the name with a question mark", function()
      assert.are.equal("string?", S.string:optional().name)
    end)

    it("does not change the original schema", function()
      local base = S.string
      local _ = base:optional()
      assert.same({ ": expected string, got nil" }, rejects(base, nil))
    end)

    it("has a function form", function()
      local schema = S.optional(S.number)
      assert.is_nil(accepts(schema, nil))
      assert.are.equal(1, accepts(schema, 1))
      assert.are.equal("number?", schema.name)
    end)
  end)

  describe("default()", function()
    it("replaces nil", function()
      assert.are.equal("dark", accepts(S.string:default("dark"), nil))
    end)

    it("leaves present values alone", function()
      assert.are.equal("light", accepts(S.string:default("dark"), "light"))
    end)

    it("does not replace false", function()
      assert.is_false(accepts(S.boolean:default(true), false))
    end)

    it("is validated like a user-supplied value", function()
      assert.same({ ": expected string, got number 1" }, rejects(S.string:default(1), nil))
    end)

    it("copies the default for every call", function()
      local schema = S.table:default({ list = {} })
      local first = accepts(schema, nil)
      first.list[1] = "mutated"
      first.extra = true
      assert.same({ list = {} }, accepts(schema, nil))
    end)

    it("applies nested defaults through an object", function()
      local schema = S.object({
        enabled = S.boolean:default(true),
        theme   = S.enum("light", "dark"):default("dark"),
      }):default({})
      assert.same({ enabled = true, theme = "dark" }, accepts(schema, nil))
      assert.same({ enabled = false, theme = "dark" }, accepts(schema, { enabled = false }))
    end)

    it("keeps the name", function()
      assert.are.equal("string", S.string:default("x").name)
    end)
  end)

  describe("check()", function()
    local positive = S.number:check(function(n) return n > 0 end, "must be positive")

    it("accepts values that satisfy the predicate", function()
      assert.are.equal(1, accepts(positive, 1))
    end)

    it("rejects with the given message", function()
      assert.same({ ": must be positive" }, rejects(positive, -1))
    end)

    it("prefers the message returned by the predicate", function()
      local schema = S.number:check(function(n) return n > 0, "predicate says no" end, "fallback")
      assert.same({ ": predicate says no" }, rejects(schema, -1))
    end)

    it("falls back to `validation failed`", function()
      local schema = S.number:check(function() return false end)
      assert.same({ ": validation failed" }, rejects(schema, 1))
    end)

    it("reports the path of the checked value", function()
      local schema = S.object({ port = positive })
      assert.same({ "port: must be positive" }, rejects(schema, { port = 0 }))
    end)

    it("does not run when the inner schema failed", function()
      local called = false
      local schema = S.number:check(function() called = true return true end)
      assert.same({ ': expected number, got string "x"' }, rejects(schema, "x"))
      assert.is_false(called)
    end)

    it("is skipped for nil after optional()", function()
      local called = false
      local schema = S.number:optional():check(function() called = true return false end)
      assert.is_nil(accepts(schema, nil))
      assert.is_false(called)
    end)

    it("sees the normalized value", function()
      local seen
      local schema = S.string:default("dflt"):check(function(value) seen = value return true end)
      accepts(schema, nil)
      assert.are.equal("dflt", seen)
    end)

    it("keeps the name and can be chained", function()
      local schema = S.number:check(function(n) return n < 10 end, "too big"):check(function(n) return n > 0 end, "too small")
      assert.are.equal("number", schema.name)
      assert.same({ ": too big" }, rejects(schema, 11))
      assert.same({ ": too small" }, rejects(schema, 0))
    end)
  end)

  describe("map()", function()
    it("transforms the validated value", function()
      assert.are.equal("ABC", accepts(S.string:map(string.upper), "abc"))
    end)

    it("fails with the message returned as the second value", function()
      local schema = S.string:map(function(value)
        if value == "" then return nil, "must not be empty" end
        return value
      end)
      assert.same({ ": must not be empty" }, rejects(schema, ""))
      assert.are.equal("x", accepts(schema, "x"))
    end)

    it("does not run when the inner schema failed", function()
      local called = false
      local schema = S.string:map(function(value) called = true return value end)
      rejects(schema, 1)
      assert.is_false(called)
    end)

    it("is skipped for nil after optional()", function()
      local called = false
      local schema = S.string:optional():map(function(value) called = true return value end)
      assert.is_nil(accepts(schema, nil))
      assert.is_false(called)
    end)

    it("can turn a boolean into a table", function()
      local schema = S.boolean:map(function(value) return { enable = value } end)
      assert.same({ enable = false }, accepts(schema, false))
    end)

    it("keeps the name", function()
      assert.are.equal("string", S.string:map(string.upper).name)
    end)
  end)

  describe("pipe()", function()
    local shape = S.object({
      enabled = S.boolean:default(true),
      level   = S.integer:default(1),
    })
    local schema = S.boolean:map(function(value) return { enabled = value } end):pipe(shape)

    it("feeds the result into the next schema", function()
      assert.same({ enabled = false, level = 1 }, accepts(schema, false))
    end)

    it("is named after the first schema", function()
      assert.are.equal("boolean", schema.name)
    end)

    it("stops at the first failure", function()
      local called = false
      local piped = S.string:pipe(S.new("next", function(value) called = true return S.ok(value) end))
      assert.same({ ": expected string, got number 1" }, rejects(piped, 1))
      assert.is_false(called)
    end)

    it("reports errors of the next schema", function()
      local piped = S.string:map(function(value) return { level = value } end):pipe(shape)
      assert.same({ 'level: expected integer, got string "x"' }, rejects(piped, "x"))
    end)

    it("passes the context along", function()
      local piped = S.table:pipe(S.object({ a = S.string }))
      assert.same({ a = "x" }, accepts(piped, { a = "x", b = 1 }, { unknown = "strip" }))
      assert.same({ "b: unknown key (known a)" }, rejects(piped, { a = "x", b = 1 }))
    end)
  end)

  describe("object()", function()
    local server = S.object({
      name = S.string,
      port = S.integer:default(80),
      tags = S.array(S.string):optional(),
    })

    it("validates every field and returns a new table", function()
      local input = { name = "a", port = 1 }
      local val = accepts(server, input)
      assert.same({ name = "a", port = 1 }, val)
      assert.not_equal(input, val)
    end)

    it("fills defaults and leaves optional fields absent", function()
      local val = accepts(server, { name = "a" })
      assert.are.equal(80, val.port)
      assert.is_nil(val.tags)
    end)

    it("treats missing required fields as nil", function()
      assert.same({ "name: expected string, got nil" }, rejects(server, {}))
    end)

    it("reports every failing field", function()
      assert.same({
        'name: expected string, got number 1',
        'port: expected integer, got string "x"',
      }, rejects(server, { name = 1, port = "x" }))
    end)

    it("builds nested paths", function()
      local schema = S.object({ a = S.object({ b = S.object({ c = S.string }) }) })
      assert.same({ 'a.b.c: expected string, got number 1' }, rejects(schema, { a = { b = { c = 1 } } }))
      assert.same({ 'a.b: expected table, got string "x"' }, rejects(schema, { a = { b = "x" } }))
    end)

    it("rejects non-tables", function()
      assert.same({ ': expected table, got string "x"' }, rejects(server, "x"))
      assert.same({ ": expected table, got nil" }, rejects(server, nil))
    end)

    it("is named `table`", function()
      assert.are.equal("table", server.name)
    end)

    describe("unknown keys", function()
      local schema = S.object({ a = S.string })

      it("are errors by default", function()
        assert.same({ "extra: unknown key (known a)" }, rejects(schema, { a = "x", extra = 1 }))
      end)

      it("list the known keys in the message", function()
        local result = rejects(S.object({ only = S.string }), { only = "x", typo = 1 })
        assert.same({ "typo: unknown key (known only)" }, result)
      end)

      it("show {} when the object has no fields", function()
        assert.same({ "x: unknown key (known {})" }, rejects(S.object({}), { x = 1 }))
      end)

      it("report every one of them", function()
        assert.same({
          "b: unknown key (known a)",
          "c: unknown key (known a)",
        }, rejects(schema, { a = "x", b = 1, c = 2 }))
      end)

      it("report list-like keys with an index", function()
        assert.same({ "[1]: unknown key (known {})" }, rejects(S.object({}), { "x" }))
      end)

      it("can be stripped by the call context", function()
        assert.same({ a = "x" }, accepts(schema, { a = "x", extra = 1 }, { unknown = "strip" }))
      end)

      it("can be kept by the call context", function()
        assert.same({ a = "x", extra = 1 }, accepts(schema, { a = "x", extra = 1 }, { unknown = "keep" }))
      end)

      it("follow the explicit `error` context", function()
        assert.same({ "extra: unknown key (known a)" }, rejects(schema, { a = "x", extra = 1 }, { unknown = "error" }))
      end)

      it("can be stripped by the schema itself", function()
        local strip = S.object({ a = S.string }, { unknown = "strip" })
        assert.same({ a = "x" }, accepts(strip, { a = "x", extra = 1 }))
      end)

      it("can be kept by the schema itself", function()
        local keep = S.object({ a = S.string }, { unknown = "keep" })
        assert.same({ a = "x", extra = 1 }, accepts(keep, { a = "x", extra = 1 }))
      end)

      it("keep their values untouched", function()
        local keep = S.object({}, { unknown = "keep" })
        local extra = { 1, 2 }
        assert.are.equal(extra, accepts(keep, { extra = extra }).extra)
      end)

      it("use the policy pinned by the schema over the call context", function()
        local pinned = S.object({ a = S.string }, { unknown = "error" })
        assert.same({ "extra: unknown key (known a)" }, rejects(pinned, { a = "x", extra = 1 }, { unknown = "keep" }))
      end)

      it("pass the call context down to nested objects", function()
        local nested = S.object({ inner = S.object({ a = S.string }) })
        local val = accepts(nested, { inner = { a = "x", extra = 1 } }, { unknown = "strip" })
        assert.same({ inner = { a = "x" } }, val)
      end)

      it("let a nested object pin its own policy", function()
        local nested = S.object({
          loose  = S.object({}, { unknown = "keep" }),
          strict = S.object({}, { unknown = "error" }),
        })
        local input = { loose  = { x = 1 }, strict = { y = 2 } }
        assert.same({ "strict.y: unknown key (known {})" }, rejects(nested, input, { unknown = "strip" }))
        assert.same({ loose = { x = 1 }, strict = {} }, accepts(nested, { loose = { x = 1 }, strict = {} }, { unknown = "strip" }))
      end)

      it("do not hide errors of declared fields", function()
        assert.same({
          "a: expected string, got number 1",
        }, rejects(schema, { a = 1, extra = 1 }, { unknown = "strip" }))
      end)
    end)

    it("rejects an invalid `unknown` option at construction time", function()
      ---@diagnostic disable-next-line: assign-type-mismatch
      local ok, err = pcall(S.object, {}, { unknown = "bogus" })
      assert.is_false(ok)
      assert.are.equal('object:\n  opts.unknown: expected "error"|"strip"|"keep", got string "bogus"', err)
    end)
  end)

  describe("array()", function()
    local strings = S.array(S.string)

    it("accepts lists", function()
      assert.same({ "a", "b" }, accepts(strings, { "a", "b" }))
    end)

    it("accepts the empty list", function()
      assert.same({}, accepts(strings, {}))
    end)

    it("returns a new table", function()
      local input = { "a" }
      assert.not_equal(input, accepts(strings, input))
    end)

    it("rejects dictionaries", function()
      assert.same({ ": expected list, got table" }, rejects(strings, { a = "x" }))
    end)

    it("rejects non-tables", function()
      assert.same({ ': expected list, got string "x"' }, rejects(strings, "x"))
      assert.same({ ": expected list, got nil" }, rejects(strings, nil))
    end)

    it("reports every failing item with its index", function()
      assert.same({
        "[2]: expected string, got number 1",
        "[3]: expected string, got boolean true",
      }, rejects(strings, { "a", 1, true }))
    end)

    it("builds paths through objects", function()
      local schema = S.object({
        servers = S.array(S.object({
          name    = S.string,
          command = S.array(S.string)
        })),
      })
      assert.same({
        'servers[2].command: expected list, got string "x"',
      }, rejects(schema, { servers = { { name = "a", command = {} }, { name = "b", command = "x" } } }))
    end)

    it("builds paths through nested arrays", function()
      assert.same({ "[2][1]: expected string, got number 1" }, rejects(S.array(strings), { { "a" }, { 1 } }))
    end)

    it("normalizes every item", function()
      local schema = S.array(S.string:map(string.upper))
      assert.same({ "A", "B" }, accepts(schema, { "a", "b" }))
    end)

    it("applies item defaults to nested objects", function()
      local schema = S.array(S.object({ n = S.integer:default(0) }))
      assert.same({ { n = 0 }, { n = 5 } }, accepts(schema, { {}, { n = 5 } }))
    end)

    it("is named after its item", function()
      assert.are.equal("string[]", strings.name)
      assert.are.equal("string?[]", S.array(S.string:optional()).name)
    end)

    it("passes the call context to items", function()
      local schema = S.array(S.object({ a = S.string }))
      assert.same({ { a = "x" } }, accepts(schema, { { a = "x", b = 1 } }, { unknown = "strip" }))
    end)
  end)

  describe("map() builder", function()
    local ports = S.map(S.string, S.integer)

    it("accepts dictionaries", function()
      assert.same({ a = 1, b = 2 }, accepts(ports, { a = 1, b = 2 }))
    end)

    it("accepts the empty table", function()
      assert.same({}, accepts(ports, {}))
    end)

    it("rejects non-tables", function()
      assert.same({ ': expected table, got string "x"' }, rejects(ports, "x"))
    end)

    it("reports invalid values at the key's path", function()
      assert.same({ 'b: expected integer, got string "x"' }, rejects(ports, { a = 1, b = "x" }))
    end)

    it("reports invalid keys", function()
      local schema = S.map(S.string, S.any)
      assert.same({ "[1]: expected string, got number 1" }, rejects(schema, { "x" }))
    end)

    it("normalizes keys and values", function()
      local schema = S.map(S.string:map(string.upper), S.integer:default(0):map(function(n) return n + 1 end))
      assert.same({ A = 2 }, accepts(schema, { a = 1 }))
    end)

    it("builds paths through nested objects", function()
      local schema = S.map(S.string, S.object({ cmd = S.array(S.string) }))
      assert.same({ "lua_ls.cmd: expected list, got nil" }, rejects(schema, { lua_ls = {} }))
    end)

    it("reports problems of several entries", function()
      assert.same({
        'a: expected integer, got string "x"',
        'b: expected integer, got string "y"',
      }, rejects(ports, { a = "x", b = "y" }))
    end)

    it("is named `table`", function()
      assert.are.equal("table", ports.name)
    end)

    it("passes the call context to values", function()
      local schema = S.map(S.string, S.object({ a = S.string }))
      assert.same({ k = { a = "x" } }, accepts(schema, { k = { a = "x", b = 1 } }, { unknown = "strip" }))
    end)
  end)

  describe("union()", function()
    local str_or_num = S.union(S.string, S.number)

    it("accepts a value matching any variant", function()
      assert.are.equal("x", accepts(str_or_num, "x"))
      assert.are.equal(1, accepts(str_or_num, 1))
    end)

    it("is named after its variants", function()
      assert.are.equal("string|number", str_or_num.name)
    end)

    it("reports a generic mismatch when nothing fits", function()
      assert.same({ ": expected string|number, got boolean true" }, rejects(str_or_num, true))
    end)

    it("returns the normalized value of the winner", function()
      local schema = S.union(S.boolean:map(function(b) return { enable = b } end), S.table)
      assert.same({ enable = true }, accepts(schema, true))
      assert.same({ x = 1 }, accepts(schema, { x = 1 }))
    end)

    it("takes the first variant that accepts", function()
      local schema = S.union(S.any:map(function() return "first" end), S.any:map(function() return "second" end))
      assert.are.equal("first", accepts(schema, 1))
    end)

    it("prefers a failure inside the right type over the generic mismatch", function()
      local schema = S.union(S.string, S.object({ name = S.string }))
      assert.same({ "name: expected string, got nil" }, rejects(schema, {}))
    end)

    it("prefers a failed check over the generic mismatch", function()
      local schema = S.union(S.string:check(function(s) return s ~= "" end, "must not be empty"), S.number)
      assert.same({ ": must not be empty" }, rejects(schema, ""))
    end)

    it("reports the variant with the fewest errors", function()
      local schema = S.union(
        S.object({ a = S.string, b = S.string }),
        S.object({ c = S.string })
      )
      assert.same({ "c: expected string, got nil" }, rejects(schema, {}))
    end)

    it("reports the first of equally bad variants", function()
      local schema = S.union(S.object({ a = S.string }), S.object({ b = S.string }))
      assert.same({ "a: expected string, got nil" }, rejects(schema, {}))
    end)

    it("works inside containers", function()
      local schema = S.map(S.string, S.union(S.boolean, S.object({ enable = S.boolean })))
      assert.same({ a = true, b = { enable = false } }, accepts(schema, { a = true, b = { enable = false } }))
      assert.same({ "c: expected boolean|table, got number 1" }, rejects(schema, { c = 1 }))
    end)

    it("passes the call context to variants", function()
      local schema = S.union(S.string, S.object({ a = S.string }))
      assert.same({ a = "x" }, accepts(schema, { a = "x", b = 1 }, { unknown = "strip" }))
    end)
  end)

  describe("lazy()", function()
    ---@type table
    local menu
    menu = S.lazy(function()
      return S.object({
        label = S.string,
        items = S.array(menu):default({}),
      })
    end, "menu")

    it("supports recursive schemas", function()
      local tree = {
        label = "root",
        items = {
          { label = "a" },
          { label = "b", items = { { label = "c" } } },
        },
      }
      assert.same({
        label = "root",
        items = {
          { label = "a", items = {} },
          { label = "b", items = { { label = "c", items = {} } } },
        },
      }, accepts(menu, tree))
    end)

    it("reports errors deep inside the recursion", function()
      local tree = { label = "root", items = { { label = "a", items = { { label = 1 } } } } }
      assert.same({ "items[1].items[1].label: expected string, got number 1" }, rejects(menu, tree))
    end)

    it("builds the schema once, on first use", function()
      local calls = 0
      local schema = S.lazy(function()
        calls = calls + 1
        return S.string
      end)
      assert.are.equal(0, calls)
      accepts(schema, "a")
      accepts(schema, "b")
      assert.are.equal(1, calls)
    end)

    it("uses the given name, or `lazy`", function()
      assert.are.equal("menu", menu.name)
      assert.are.equal("lazy", S.lazy(function() return S.string end).name)
    end)

    it("passes the call context to the deferred schema", function()
      local schema = S.lazy(function() return S.object({ a = S.string }) end)
      assert.same({ a = "x" }, accepts(schema, { a = "x", b = 1 }, { unknown = "strip" }))
    end)
  end)
end)
