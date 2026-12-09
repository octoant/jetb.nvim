---@module "luassert"

local util = require("jetb.internal.validator.util")

describe("validator.util", function()
  describe("describe()", function()
    it("shows the value of strings, quoted", function()
      assert.are.equal('string "abc"', util.describe("abc"))
      assert.are.equal('string ""', util.describe(""))
    end)

    it("escapes special characters in strings", function()
      assert.are.equal([[string "a\"b"]], util.describe('a"b'))
    end)

    it("shows the value of numbers", function()
      assert.are.equal("number 42", util.describe(42))
      assert.are.equal("number 1.5", util.describe(1.5))
      assert.are.equal("number -1", util.describe(-1))
    end)

    it("shows the value of booleans", function()
      assert.are.equal("boolean true", util.describe(true))
      assert.are.equal("boolean false", util.describe(false))
    end)

    it("shows only the type for everything else", function()
      assert.are.equal("nil", util.describe(nil))
      assert.are.equal("table", util.describe({ 1, 2, 3 }))
      assert.are.equal("function", util.describe(print))
    end)
  end)

  describe("append()", function()
    it("starts a path from the root without a leading dot", function()
      assert.are.equal("servers", util.append("", "servers"))
    end)

    it("joins keys with a dot", function()
      assert.are.equal("a.b", util.append("a", "b"))
      assert.are.equal("a.b.c", util.append(util.append("a", "b"), "c"))
    end)

    it("renders numbers as list indexes", function()
      assert.are.equal("servers[2]", util.append("servers", 2))
      assert.are.equal("[1]", util.append("", 1))
    end)

    it("combines keys and indexes", function()
      local path = util.append(util.append(util.append("", "servers"), 2), "command")
      assert.are.equal("servers[2].command", path)
    end)

    it("stringifies other keys", function()
      ---@diagnostic disable-next-line: param-type-mismatch
      assert.are.equal("a.true", util.append("a", true))
      ---@diagnostic disable-next-line: param-type-mismatch
      assert.are.equal("true", util.append("", true))
    end)
  end)
end)

