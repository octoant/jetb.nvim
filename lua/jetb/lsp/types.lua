---@meta
--- Shared type definitions for `jetb.lsp`.
--- Annotations only: this file is never required at runtime.

--- Per-middleware data of a server.
--- Open class: every middleware declares its own field by repeating the class.
---@class jetb.lsp.Meta

--- Per-server options: the regular `vim.lsp.Config` plus plugin-only fields.
---@class jetb.lsp.Config : vim.lsp.Config
---@field enable? boolean     Configure only (`false`) or configure and enable (`true`, default).
---@field meta? jetb.lsp.Meta Metadata for middlewares, never passed to `vim.lsp.config()`.

---@class jetb.lsp.Opts
---@field servers table<string, jetb.lsp.Config|boolean>

--- A middleware intercepts the server list, takes over the servers it manages
--- (e.g. installs and enables them), and passes the remaining ones `next(rest)`
--- so core can enable those via `vim.lsp.enable()`.
---@class jetb.lsp.Middleware
---@field name string
--- Take over some of `servers`, then call `done(rest)` exactly once with the servers
--- that were NOT taken over. May be asynchronous.
---@field handle fun(servers: table<string, jetb.lsp.Config>, done: fun(rest: table<string, jetb.lsp.Config>))
