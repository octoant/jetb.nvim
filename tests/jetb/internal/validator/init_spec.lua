---@module "luassert"

local validator = require("jetb.internal.validator")
local S         = require("jetb.internal.validator.schema")

describe("validator", function()
  local schema = S.object({
    name = S.string,
    port = S.integer:default(8080),
  })

  describe("validate()", function()
    it("returns the normalized value and no errors", function()
      local val, errs = validator.validate(schema, { name = "x" })
      assert.same({ name = "x", port = 8080 }, val)
      assert.is_nil(errs)
    end)

    it("returns nil and the error list on failure", function()
      local val, errs = validator.validate(schema, { port = "80" })
      assert.is_nil(val)
      assert.not_nil(errs)
      assert.are.equal(2, #errs)
    end)

    it("does not raise on invalid values", function()
      assert.not_errors(function()
        validator.validate(schema, 42)
      end)
    end)

    it("passes per-call options to the schema", function()
      local _, strict = validator.validate(schema, { name = "x", extra = true })
      assert.not_nil(strict)

      local val, errs = validator.validate(schema, { name = "x", extra = true }, { unknown = "strip" })
      assert.is_nil(errs)
      assert.same({ name = "x", port = 8080 }, val)
    end)

    it("rejects invalid per-call options", function()
      assert.has_error(function()
        ---@diagnostic disable-next-line: assign-type-mismatch
        validator.validate(schema, {}, { unknown = "bogus" })
      end)
    end)
  end)

  describe("assert()", function()
    it("returns the normalized value", function()
      assert.same({ name = "x", port = 1 }, validator.assert(schema, { name = "x", port = 1 }))
    end)

    it("raises the formatted errors with the default label", function()
      local ok, err = pcall(validator.assert, schema, { name = 1, port = 1 })
      assert.is_false(ok)
      assert.are.equal('invalid value:\n  name: expected string, got number 1', err)
    end)

    it("uses the given label", function()
      local _, err = pcall(validator.assert, schema, "nope", "opts")
      assert.are.equal('opts:\n  <root>: expected table, got string "nope"', err)
    end)

    it("raises a plain message without position prefix", function()
      local _, err = pcall(validator.assert, schema, 1)
      assert.is_string(err)
      assert.is_nil(err:find("%.lua:%d+:"))
    end)

    it("lists every problem, not only the first one", function()
      local _, err = pcall(validator.assert, schema, { name = 1, port = "x", extra = 1 })
      assert.is_truthy(err:find("name: expected string", 1, true))
      assert.is_truthy(err:find("port: expected integer", 1, true))
      assert.is_truthy(err:find("extra: unknown key", 1, true))
    end)

    it("passes per-call options through", function()
      local val = validator.assert(schema, { name = "x", extra = 1 }, "opts", { unknown = "keep" })
      assert.same({ name = "x", port = 8080, extra = 1 }, val)
    end)
  end)
end)

