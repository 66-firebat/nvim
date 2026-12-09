-- =============================================================================
--  neural_bookmarks/init.lua — public facade
-- =============================================================================
--  Persistent named bookmarks + the neural name-suggestion picker.
--  Ported from emacs/bookmarks/bookmarks.el, then extended.
--
--  WHY THIS MODULE IS SPLIT
--    The feature started as one ~1500-line file.  It is now separated by
--    responsibility so each part can be read and tested on its own:
--
--      store.lua    the on-disk JSON + in-memory records   (only disk access)
--      verify.lua   ok / moved / changed / missing          (pure logic)
--      glyphs.lua   status glyphs + file-existence cache    (rendering data)
--      suggest.lua  neural name ranking (python, best-effort)
--      mutate.lua   add / toggle / rename / delete / jump
--      picker.lua   the Snacks picker over every bookmark
--      init.lua     this facade — the only thing callers require
--
--  Callers keep using `require("config.neural_bookmarks")` and never need to
--  know about the split.  Everything below is a thin re-export; the doc
--  comments live in the module that actually implements each function.
--
--  INTEGRATION POINTS
--    * init.lua        — require(...).setup()
--    * statuscolumn    — line_glyph() draws the gutter marks
--    * snacks.lua      — finder()/format() back the picker source
--    * keymaps.lua     — <M-m>m toggle, <M-m><M-m> picker
--
--  DOCS: README.md, section "Neural Bookmarks".
-- =============================================================================

local M = {}

local Store = require("config.neural_bookmarks.store")
local Verify = require("config.neural_bookmarks.verify")
local Glyphs = require("config.neural_bookmarks.glyphs")
local Suggest = require("config.neural_bookmarks.suggest")
local Mutate = require("config.neural_bookmarks.mutate")
local Picker = require("config.neural_bookmarks.picker")

-- ── Glyphs (re-exported for the statuscolumn and for tests) ─────────────────
M.GLYPH_SINGLE = Store.GLYPH_SINGLE
M.GLYPH_MULTI = Store.GLYPH_MULTI
M.GLYPH_STALE = Glyphs.GLYPH_STALE
M.GLYPH_CHANGED = Glyphs.GLYPH_CHANGED
M.GLYPH_MOVED = Glyphs.GLYPH_MOVED
M.GLYPH_OK = Glyphs.GLYPH_OK

-- ── Status values ───────────────────────────────────────────────────────────
M.STATUS_OK = Verify.STATUS_OK
M.STATUS_MOVED = Verify.STATUS_MOVED
M.STATUS_CHANGED = Verify.STATUS_CHANGED
M.STATUS_MISSING = Verify.STATUS_MISSING

-- ── Store ───────────────────────────────────────────────────────────────────
M.key = Store.key
M.load = Store.load
M.save = Store.save
M.for_buf = Store.for_buf
M.all = Store.all

-- ── Verification ────────────────────────────────────────────────────────────
M.verify = Verify.verify
M.verify_buf = Verify.verify_buf
M.path_line_changed = Verify.path_line_changed
M.invalidate = Verify.invalidate
M.mark_lnum = Verify.mark_lnum
M.is_changed = Verify.is_changed
M.line_map = Verify.line_map
M.line_count = Verify.line_count
M.line_glyph = Verify.line_glyph
M.make_fingerprint = Verify.make_fingerprint

-- ── File existence / staleness ──────────────────────────────────────────────
M.is_stale = Glyphs.is_stale
M.invalidate_status = Glyphs.invalidate_status

-- ── Neural suggestions ──────────────────────────────────────────────────────
M.pick_name = Suggest.pick_name
M.candidate_names = Suggest.candidate_names
M.rank_names = Suggest.rank_names
M.find_python = Suggest.find_python

-- ── Mutations ───────────────────────────────────────────────────────────────
M.add = Mutate.add
M.toggle = Mutate.toggle
M.delete_by_name = Mutate.delete_by_name
M.delete_at_cursor = Mutate.delete_at_cursor
M.rename = Mutate.rename
M.open = Mutate.open
M.jump = Mutate.jump
M.list = Mutate.list
M.refresh = Mutate.refresh

-- ── Picker ──────────────────────────────────────────────────────────────────
M.finder = Picker.finder
M.format = Picker.format
M.picker = Picker.picker
M.delete_record = Picker.delete_record
M.action_delete = Picker.action_delete

--- Install the autocmds that keep extmarks in sync with the buffers.
--- Call once (from init.lua).  Also loads the store and ensures highlights.
function M.setup()
  Store.ensure_highlights()
  Store.load()
  Verify.setup()
  Glyphs.setup()
end

return M
