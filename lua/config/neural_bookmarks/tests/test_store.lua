-- =============================================================================
--  test_store.lua — persistence round-trip and mutation helpers
-- =============================================================================
--  The store is the only module that touches the disk, so its contract matters:
--  add -> save -> reload must round-trip, and removing the last record for a
--  path must drop the path entirely (no empty arrays left behind).
-- =============================================================================

local H = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/harness.lua")

H.sandbox()
local B = require("config.neural_bookmarks")
B.setup()

local Store = require("config.neural_bookmarks.store")

-- ── add + read back ─────────────────────────────────────────────────────────
local path = H.writefile({ "one", "two", "three" })
vim.cmd("edit " .. vim.fn.fnameescape(path))
vim.api.nvim_win_set_cursor(0, { 2, 0 })
B.add("second line")

H.eq(#B.for_buf(0), 1, "one record for the buffer")
H.eq(B.all()[1].name, "second line", "record name")

-- The fingerprint fields must be captured, or verification degrades.
local rec = B.for_buf(0)[1]
H.ok(rec.anchor ~= nil, "anchor captured")
H.ok(type(rec.ctx) == "table", "context captured")

-- ── persistence round-trip ──────────────────────────────────────────────────
Store.save()
local before = #B.all()
Store.load()
H.eq(#B.all(), before, "count survives save/load")
H.eq(B.all()[1].name, "second line", "name survives save/load")

-- ── key() rejects non-file buffers ──────────────────────────────────────────
vim.cmd("enew")
H.eq(Store.key(0), nil, "unnamed buffer has no key")

-- ── deleting the last record drops the path ─────────────────────────────────
local key = B.all()[1].path
B.delete_record(key, "second line")
H.eq(#B.all(), 0, "store empty after delete")
H.eq(Store.records(key), nil, "path dropped, not left as {}")

-- ── ensure_list / drop_path ────────────────────────────────────────────────
local list = Store.ensure_list("/tmp/does-not-exist")
H.eq(type(list), "table", "ensure_list returns a table")
H.eq(#list, 0, "ensure_list starts empty")
Store.drop_path("/tmp/does-not-exist")
H.eq(Store.records("/tmp/does-not-exist"), nil, "drop_path removes the key")

H.report()
