-- =============================================================================
--  test_glyphs.lua — status glyphs and the file-existence cache
-- =============================================================================
--  Glyph codepoints are written numerically because a corrupted literal is
--  invisible in review.  These assertions pin the actual codepoints so a bad
--  edit cannot silently change what the picker draws.
-- =============================================================================

local H = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/harness.lua")

H.sandbox()
local B = require("config.neural_bookmarks")
B.setup()

local Glyphs = require("config.neural_bookmarks.glyphs")

-- ── codepoints ──────────────────────────────────────────────────────────────
local function cp(s)
  return vim.fn.char2nr(s)
end

H.eq(cp(Glyphs.GLYPH_OK), 0xF012C, "GLYPH_OK is U+F012C")
H.eq(cp(Glyphs.GLYPH_MOVED), 0xF0055, "GLYPH_MOVED is U+F0055")
H.eq(cp(Glyphs.GLYPH_CHANGED), 0xF03EB, "GLYPH_CHANGED is U+F03EB")
H.eq(cp(Glyphs.GLYPH_STALE), 0xF0156, "GLYPH_STALE is U+F0156")

-- The four status glyphs must be visually distinct.
local seen = {}
for _, name in ipairs({ "GLYPH_OK", "GLYPH_MOVED", "GLYPH_CHANGED", "GLYPH_STALE" }) do
  local g = Glyphs[name]
  H.ok(not seen[g], name .. " is distinct")
  seen[g] = true
end

-- ── existence cache ─────────────────────────────────────────────────────────
local path = H.writefile({ "x" })
H.eq(Glyphs.is_stale(path), false, "existing file is not stale")

-- A loaded buffer counts as existing even if the file is gone.
vim.cmd("edit " .. vim.fn.fnameescape(path))
vim.fn.delete(path)
B.invalidate_status()
H.eq(Glyphs.is_stale(path), false, "loaded buffer suppresses staleness")

-- After the buffer is wiped, the missing file is reported.
vim.cmd("enew")
pcall(vim.cmd, "bwipeout! " .. vim.fn.bufnr(path))
B.invalidate_status()
H.eq(Glyphs.is_stale(path), true, "wiped + deleted file is stale")

-- Recreating the file clears it again.
vim.fn.writefile({ "back" }, path)
B.invalidate_status()
H.eq(Glyphs.is_stale(path), false, "recreated file is not stale")

H.report()
