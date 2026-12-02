-- =============================================================================
--  ring_definition.lua — generic MRU "pointer ring" framework
--
--  A reusable engine for ordered history lists ("rings") navigated by an MRU
--  pointer. A ring is an ordered list of ENTRIES where each entry is a table of
--  schema-defined metadata fields, plus an integer POINTER marking which entry
--  the user is "on".
--
--  ONE navigation model only: POINTER (no rotate).  `step(+1)` / `step(-1)` move
--  the pointer over a list that is NEVER reordered by navigation.  This makes
--  back/forward symmetric and lossless (back then forward returns exactly where
--  you were).
--
--  Each ring DEFINES ITS OWN SCHEMA — the set of metadata fields it tracks.
--  The framework stores exactly those fields, compares entries by them (for
--  dedupe), and serializes them.  This makes the framework reusable for *any*
--  ring-like feature (recent files, recent commands, marks, jumps, ...).
--
--  Optional persistence: when `persist = true`, the ring reads/writes a JSON
--  file at `<stdpath("state")>/<name>.json` holding `{ entries, pointer }`.
--
--  USAGE
--    local ring_definition = require("config.ring_definition")
--    local r = ring_definition.new({
--      name       = "jumplist",
--      schema     = { "bufnr", "line", "col", "file", "win", "sid" },
--      max_length = 66,
--      persist    = true,
--    })
--    r:push({ bufnr = 1, line = 10, col = 0, file = "/x", win = 1, sid = "s" })
--    r:step(-1)   -- move pointer back; returns the target entry or nil
-- =============================================================================

local M = {}

local function state_path(name)
  return vim.fn.stdpath("state") .. "/" .. name .. ".json"
end

-- =============================================================================
--  Entry helpers (schema-driven)
-- =============================================================================

--- Build a normalized entry: keep ONLY the schema fields from `data`.
--- Missing fields become nil (dropped). This keeps stored entries lean and
--- ensures two rings with different schemas never leak fields into each other.
local function project(schema, data)
  local entry = {}
  for _, field in ipairs(schema) do
    entry[field] = data[field]
  end
  return entry
end

--- Default equality: two entries are equal when EVERY schema field matches.
local function default_eq(schema)
  return function(a, b)
    for _, field in ipairs(schema) do
      if a[field] ~= b[field] then
        return false
      end
    end
    return true
  end
end

-- =============================================================================
--  Ring object
-- =============================================================================

local Ring = {}
Ring.__index = Ring

--- Create a new ring.
---@param opts table { name:string, schema:string[], max_length:number,
---                     persist:boolean, dedupe?:fun(a,b):boolean }
---@return table ring
function M.new(opts)
  opts = opts or {}
  assert(opts.name, "ring_definition.new: 'name' is required")
  assert(
    type(opts.schema) == "table" and #opts.schema > 0,
    "ring_definition.new: 'schema' (non-empty array) is required"
  )

  local self = setmetatable({}, Ring)
  self.name = opts.name
  self.schema = opts.schema
  self.max_length = opts.max_length or 50
  self.persist = opts.persist == true
  self.eq = opts.dedupe or default_eq(opts.schema)

  -- entries: oldest at index 1, newest at the tail.
  self.entries = {}
  -- pointer: 1-based index of the entry the user is "on", or nil.
  self.pointer = nil

  -- If persistent, load immediately so the ring is usable at startup.
  if self.persist then
    self:load()
  end

  return self
end

--- Append an entry as the newest (MRU). If an equal entry already exists, it is
--- MOVED to newest instead of duplicated. Trims oldest beyond max_length.
---@param data table entry data (only schema fields are kept)
function Ring:push(data)
  if type(data) ~= "table" then
    return
  end
  local entry = project(self.schema, data)

  -- Dedupe: if an equal entry exists, remove it so the fresh push lands at the
  -- newest end (MRU semantics; a position is only ever stored once).
  for i = #self.entries, 1, -1 do
    if self.eq(self.entries[i], entry) then
      table.remove(self.entries, i)
      break
    end
  end

  table.insert(self.entries, entry)
  while #self.entries > self.max_length do
    table.remove(self.entries, 1) -- drop oldest
  end

  -- The just-pushed entry is, by definition, the current one.
  self.pointer = #self.entries

  if self.persist then
    self:save()
  end
end

--- Return the newest entry (MRU head) or nil.
---@return table?
function Ring:current()
  return #self.entries > 0 and self.entries[#self.entries] or nil
end

--- Return a shallow copy of all entries (oldest → newest).
---@return table[]
function Ring:all()
  local copy = {}
  for i, e in ipairs(self.entries) do
    copy[i] = vim.deepcopy(e)
  end
  return copy
end

--- Return the current pointer index (1-based) or nil.
---@return integer?
function Ring:index()
  return self.pointer
end

--- Forget the current pointer position. The next `step(-1)` starts "just past
--- the newest" and therefore lands on the NEWEST entry (Emacs mark-ring pop
--- semantics); `step(+1)` will then report no move.
function Ring:reset_pointer()
  self.pointer = nil
end

--- Move the pointer by `delta` (±n) over the immutable list and return the
--- entry now under the pointer, or nil if the move would run off either end.
---
--- The list is NEVER reordered here — only the pointer moves — so back/forward
--- are symmetric and lossless.
---@param delta integer
---@return table? target entry
function Ring:step(delta)
  if #self.entries == 0 then
    return nil
  end
  -- If untracked, start just past the newest so step(-1) lands on it.
  if self.pointer == nil then
    self.pointer = #self.entries + 1
  end
  local target = self.pointer + delta
  if target < 1 or target > #self.entries then
    return nil
  end
  self.pointer = target
  if self.persist then
    self:save()
  end
  return self.entries[self.pointer]
end

--- Number of entries in the ring.
---@return integer
function Ring:len()
  return #self.entries
end

--- Clear all entries and reset the pointer.
function Ring:clear()
  self.entries = {}
  self.pointer = nil
  if self.persist then
    self:save()
  end
end

-- =============================================================================
--  Persistence (only active when self.persist == true)
-- =============================================================================

--- Save `{ entries, pointer }` to the ring's JSON file.
function Ring:save()
  if not self.persist then
    return
  end
  local ok, encoded = pcall(vim.json.encode, { entries = self.entries, pointer = self.pointer })
  if not ok then
    vim.notify("ring '" .. self.name .. "': encode failed", vim.log.levels.WARN)
    return
  end
  local f = io.open(state_path(self.name), "w")
  if f then
    f:write(encoded)
    f:close()
  end
end

--- Load `{ entries, pointer }` from the ring's JSON file, projecting entries to
--- the current schema (so schema changes across versions are tolerated).
function Ring:load()
  if not self.persist then
    return
  end
  local f = io.open(state_path(self.name), "r")
  if not f then
    return
  end
  local raw = f:read("*a")
  f:close()
  if not raw or raw == "" then
    return
  end
  local ok, decoded = pcall(vim.json.decode, raw)
  if not ok or type(decoded) ~= "table" then
    return
  end
  self.entries = {}
  for _, e in ipairs(decoded.entries or {}) do
    table.insert(self.entries, project(self.schema, e))
  end
  self.pointer = decoded.pointer
end

return M
