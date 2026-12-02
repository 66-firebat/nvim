-- =============================================================================
--  tests/lua/ring_definition_spec.lua — the generic MRU pointer-ring framework
-- =============================================================================

local RD = require("config.ring_definition")

return {
  name = "ring_definition (framework)",
  tests = {
    {
      name = "schema projections drops non-schema fields",
      fn = function(t)
        local r = RD.new({ name = "t1", schema = { "a", "b" }, max_length = 5, persist = false })
        r:push({ a = 1, b = 2, c = 99 })
        local e = r:current()
        t:eq(e.a, 1, "a kept")
        t:eq(e.c, nil, "c dropped")
      end,
    },
    {
      name = "dedupe moves an equal entry to newest",
      fn = function(t)
        local r = RD.new({ name = "t2", schema = { "a" }, max_length = 5, persist = false })
        r:push({ a = 1 })
        r:push({ a = 2 })
        r:push({ a = 1 }) -- dup -> moves to newest, no growth
        t:eq(r:len(), 2, "still 2 entries")
        t:eq(r:current().a, 1, "dup is now newest")
      end,
    },
    {
      name = "step(-1) walks backward over an immutable list",
      fn = function(t)
        local r = RD.new({ name = "t3", schema = { "a" }, max_length = 5, persist = false })
        r:push({ a = 1 })
        r:push({ a = 2 })
        r:push({ a = 3 })
        t:eq(r:step(-1).a, 2, "one back from newest (3)")
        t:eq(r:step(-1).a, 1, "two back")
        t:eq(r:step(-1), nil, "past start -> nil")
      end,
    },
    {
      name = "step(+1) is the exact inverse of step(-1)",
      fn = function(t)
        local r = RD.new({ name = "t4", schema = { "a" }, max_length = 5, persist = false })
        for i = 1, 3 do
          r:push({ a = i })
        end
        r:step(-1) -- on 2
        t:eq(r:step(1).a, 3, "forward returns to newest")
      end,
    },
    {
      name = "trim drops oldest beyond max_length",
      fn = function(t)
        local r = RD.new({ name = "t5", schema = { "a" }, max_length = 3, persist = false })
        for i = 1, 5 do
          r:push({ a = i })
        end
        t:eq(r:len(), 3, "trimmed to 3")
        local all = r:all()
        t:eq(all[1].a, 3, "oldest kept is 3")
        t:eq(all[3].a, 5, "newest is 5")
      end,
    },
    {
      name = "reset_pointer makes next step(-1) land on newest",
      fn = function(t)
        local r = RD.new({ name = "t6", schema = { "a" }, max_length = 5, persist = false })
        r:push({ a = 1 })
        r:push({ a = 2 })
        r:reset_pointer()
        t:eq(r:step(-1).a, 2, "lands on newest after reset")
      end,
    },
    {
      name = "persist=true round-trips through JSON",
      fn = function(t)
        local name = "t7_persist"
        os.remove(vim.fn.stdpath("state") .. "/" .. name .. ".json")
        local r = RD.new({ name = name, schema = { "a" }, max_length = 5, persist = true })
        r:push({ a = 1 })
        r:push({ a = 2 })
        -- new instance loads from disk
        local r2 = RD.new({ name = name, schema = { "a" }, max_length = 5, persist = true })
        t:eq(r2:len(), 2, "entries restored")
        t:eq(r2:current().a, 2, "newest restored")
        os.remove(vim.fn.stdpath("state") .. "/" .. name .. ".json")
      end,
    },
  },
}
