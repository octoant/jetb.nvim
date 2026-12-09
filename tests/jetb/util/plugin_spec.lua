---@module "luassert"
---@module "lazy"

local helpers = require("helpers.lazy")
local plugin  = require("jetb.util.plugin")

describe("util.plugin", function()
  ---@type fun()
  local restore

  before_each(function()
    restore = helpers.use({
      { "owner/alpha.nvim", opts = { a = 1, nested = { x = 1 } } },
      { "owner/alpha.nvim", opts = { b = 2, nested = { y = 2 } } },
      { "owner/beta.nvim", opts = function(_, opts) return vim.tbl_extend("force", opts, { fn = true }) end },
      { "owner/gamma.nvim" },
      { "owner/disabled.nvim", enabled = false },
      { "owner/skipped.nvim", cond = false },
    })
  end)

  after_each(function()
    restore()
  end)

  describe("get()", function()
    it("returns the plugin from the final spec", function()
      local alpha = plugin.get("alpha.nvim")
      assert.not_nil(alpha)
      ---@cast alpha -?
      assert.are.equal("alpha.nvim", alpha.name)
      assert.are.equal("owner/alpha.nvim", alpha[1])
    end)

    it("returns nil for a plugin that is not in the spec", function()
      assert.is_nil(plugin.get("missing.nvim"))
    end)

    it("does not know plugins disabled with `enabled = false`", function()
      assert.is_nil(plugin.get("disabled.nvim"))
    end)

    it("does not know plugins whose `cond` is false", function()
      assert.is_nil(plugin.get("skipped.nvim"))
    end)
  end)

  describe("has()", function()
    it("is true for plugins in the final spec", function()
      assert.is_true(plugin.has("alpha.nvim"))
      assert.is_true(plugin.has("gamma.nvim"))
    end)

    it("is false for unknown plugins", function()
      assert.is_false(plugin.has("missing.nvim"))
    end)

    it("is false for disabled plugins", function()
      assert.is_false(plugin.has("disabled.nvim"))
      assert.is_false(plugin.has("skipped.nvim"))
    end)

    it("returns a boolean", function()
      assert.are.equal("boolean", type(plugin.has("alpha.nvim")))
      assert.are.equal("boolean", type(plugin.has("missing.nvim")))
    end)
  end)

  describe("opts()", function()
    it("merges the opts of all specs the way lazy.nvim does", function()
      assert.same({ a = 1, b = 2, nested = { x = 1, y = 2 } }, plugin.opts("alpha.nvim"))
    end)

    it("applies `opts = function`", function()
      assert.same({ fn = true }, plugin.opts("beta.nvim"))
    end)

    it("is an empty table for a plugin without opts", function()
      assert.same({}, plugin.opts("gamma.nvim"))
    end)

    it("is an empty table for an unknown plugin", function()
      assert.same({}, plugin.opts("missing.nvim"))
    end)

    it("is an empty table for a disabled plugin", function()
      assert.same({}, plugin.opts("disabled.nvim"))
    end)
  end)
end)
