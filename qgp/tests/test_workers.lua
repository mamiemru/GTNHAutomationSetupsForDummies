return function(T)
  T.test("plasma waits for whole multi-cycle output, never bus emptiness alone", function()
    local input, fluid, output, sink = {}, {}, {}, {}
    local c = {catalog = T.catalog, itemInput = input, fluidInput = fluid,
      output = output, sink = sink, maxRecipes = 126, maxOutput = 64000, maxDustInput = 64}
    local j = {state = {}}
    local durable
    function j.save() durable = T.copy(j.state) end
    local allowed, active, bus, produced, sinkAmount, cycles = false, false, 0, 0, 0, 0
    local enables, ticks = 0, 0
    local h = {}
    function h.idle() assert(not active, "premature disable during internal cycles"); allowed = false end
    function h.allowed() return allowed end
    function h.active() return active end
    function h.empty(e)
      if e == input then return bus == 0 end
      if e == fluid then return true end
      if e == output then return produced == 0 end
      return sinkAmount == 0
    end
    function h.fluid(e)
      return {capacity = e == sink and 16000 or 64000,
        amount = e == sink and sinkAmount or produced, name = "p"}
    end
    function h.stack() return {name = "dust", damage = 0, size = bus} end
    function h.feedItem(_, _, dose, before)
      assert(not allowed); before("feed dust"); bus, cycles = dose.input, dose.recipes
    end
    function h.enable()
      T.eq(durable.action, "ready before enable")
      enables = enables + 1; allowed, active, bus = true, true, 0
    end
    function h.wait(test)
      for _ = 1, 200 do
        local r = test(); if r then return r end
        ticks = ticks + 1
        if active then
          produced, cycles = produced + 144, cycles - 1
          if cycles == 0 then active = false end
        end
        sinkAmount = 0
      end
      error("mock timeout")
    end
    function h.moveFluid(_, _, n)
      assert(not allowed and not active)
      assert(durable.action:match("inject measured"))
      produced, sinkAmount = produced - n, sinkAmount + n
    end
    local dose = require("core").dose({kind = "dust", name = "dust", damage = 0, size = 2}, T.catalog)
    local result = require("worker_plasma").new(c, h, j).execute("produce", dose)
    T.eq(result.produced, 2592); T.eq(enables, 1); assert(ticks >= 18); T.eq(produced, 0)
    assert(not allowed)
  end)

  local function exotic(failDose, noNext)
    local c = {catalog = T.copy(T.catalog), delivery = {}, captureFluids = {},
      qgpPerCycle = 64000, qgpFluid = "quarkgluonplasma",
      qgpOutput = {tp = "qgp-output", side = 0, tank = 0, amount = 0, capacity = 128000},
      captureItems = {source = {tp = "sample", side = 0},
        archive = {tp = "sample", side = 1, firstSlot = 1, lastSlot = 54}}}
    for i = 1, 7 do
      c.catalog.plasmas["p" .. i] = true
      c.catalog.dustItems["dust" .. i .. "@0"] = "p" .. i
      c.delivery[i] = {source = {}, destination = {amount = 0, capacity = 64000}}
    end
    local j = {state = {round = 1}}
    local durable, capture, archive = nil, {}, {}
    function j.save() durable = T.copy(j.state) end
    local allowed, enables, feeds, evacuations, qgpReads = false, 0, 0, 0, 0
    local h = {}
    function h.idle() allowed = false end
    function h.allowed() return allowed end
    function h.active() return false end
    function h.itemInventory(e) return e.side == 0 and capture or archive, e.side == 0 and 7 or 54 end
    function h.stack(e) return (e.side == 0 and capture or archive)[e.slot] end
    function h.empty(e)
      if e == c.captureItems.source then return next(capture) == nil end
      return e.amount == 0
    end
    function h.fluid(e)
      if e == c.qgpOutput then qgpReads = qgpReads + 1 end
      return e
    end
    function h.moveItem(src, dst, n)
      assert(durable.samples and #durable.samples == 7, "indices not persisted before evacuation")
      assert(not allowed)
      archive[dst.slot], capture[src.slot] = capture[src.slot], nil
      T.eq(archive[dst.slot].size, n)
      evacuations = evacuations + 1
    end
    function h.feedFluid(_, dst, name, amount, before)
      assert(not allowed); before("feed")
      feeds = feeds + 1
      if feeds == failDose then error("partial mock dose") end
      dst.name, dst.amount = name, amount
      if feeds == 7 and c.fillQgpAfterDosing then
        c.qgpOutput.name, c.qgpOutput.amount = c.qgpFluid, c.qgpOutput.capacity
      end
    end
    function h.enable()
      enables = enables + 1
      allowed = true
      if enables > 1 then
        T.eq(durable.action, "seven verified; ready BEFORE enable")
        assert(c.qgpOutput.capacity - c.qgpOutput.amount >= c.qgpPerCycle)
        for _, e in ipairs(c.delivery) do T.eq(e.destination.amount, 1296); e.destination.amount = 0 end
      end
      if enables == 1 or not noNext then
        for i = 1, 7 do capture[i] = {name = "dust" .. i, damage = 0, size = 1} end
      end
    end
    function h.wait(test, message)
      local r = test()
      if not r then error("timeout: " .. message) end
      return r
    end
    local w = require("worker_exotic").new(c, h, j)
    return w, j, function() return enables, feeds, evacuations, allowed, qgpReads end, c
  end
  T.test("exotic persists indices before archival and accepts ultrashort next-seven proof", function()
    local w, j, stats = exotic()
    local first, phase = w.execute("sample", {})
    T.eq(#first.samples, 7); T.eq(phase, "await_delivery")
    local e, f, a = stats(); T.eq(e, 1); T.eq(f, 0); T.eq(a, 7)
    local nextRound = w.execute("deliver", {round = 1})
    T.eq(nextRound.completed, true); T.eq(j.state.round, 2)
    local enabled
    e, f, a, enabled = stats(); T.eq(e, 2); T.eq(f, 7); T.eq(a, 14); T.eq(enabled, false)
    T.fails(function() w.execute("deliver", {round = 1}) end, "wrong delivery round")
    T.fails(function() w.execute("sample", {}) end, "already")
  end)
  T.test("partial seventh exotic dose never enables", function()
    local w, _, stats = exotic(7)
    w.execute("sample", {})
    T.fails(function() w.execute("deliver", {round = 1}) end, "partial")
    local e, f, _, allowed = stats()
    T.eq(e, 1); T.eq(f, 7); T.eq(allowed, false)
  end)
  T.test("consumed exotic inputs without next indices never redose or re-enable", function()
    local w, j, stats = exotic(nil, true)
    w.execute("sample", {})
    T.fails(function() w.execute("deliver", {round = 1}) end, "next%-seven")
    local e, f = stats(); T.eq(e, 2); T.eq(f, 7); T.eq(j.state.pending, nil)
    -- Runtime catches this error, disables the controller and quarantines the
    -- unfinished job. The worker itself never attempts a second dose.
  end)
  T.test("full QGP output prevents all seven deliveries and delivery enable", function()
    local w, j, stats, c = exotic()
    w.execute("sample", {})
    c.qgpOutput.name, c.qgpOutput.amount = c.qgpFluid, c.qgpOutput.capacity
    T.fails(function() w.execute("deliver", {round = 1}) end, "insufficient QGP output reserve")
    local e, f, _, allowed = stats()
    T.eq(e, 1); T.eq(f, 0); T.eq(allowed, false); assert(j.state.pending)
  end)
  T.test("previous QGP with exactly one cycle free permits normal delivery and two reserve checks", function()
    local w, _, stats, c = exotic()
    w.execute("sample", {})
    c.qgpOutput.name, c.qgpOutput.amount = c.qgpFluid, c.qgpOutput.capacity - c.qgpPerCycle
    T.eq(w.execute("deliver", {round = 1}).completed, true)
    local e, f, _, allowed, reads = stats()
    T.eq(e, 2); T.eq(f, 7); T.eq(allowed, false); T.eq(reads, 2)
  end)
  T.test("lost QGP reserve after dosing never enables or redoses", function()
    local w, _, stats, c = exotic()
    w.execute("sample", {})
    c.fillQgpAfterDosing = true
    T.fails(function() w.execute("deliver", {round = 1}) end, "insufficient QGP output reserve")
    local e, f, _, allowed, reads = stats()
    T.eq(e, 1); T.eq(f, 7); T.eq(allowed, false); T.eq(reads, 2)
  end)
  T.test("invalid QGP identity or cycle capacity fails before any dosing", function()
    for _, fault in ipairs({"name", "missingName", "capacity", "zero", "fractional", "tank",
      "zeroCapacity", "fractionalCapacity", "fractionalAmount"}) do
      local w, _, stats, c = exotic()
      w.execute("sample", {})
      if fault == "name" then c.qgpOutput.name, c.qgpOutput.amount = "other", 1 end
      if fault == "missingName" then c.qgpOutput.name, c.qgpOutput.amount = nil, 1 end
      if fault == "capacity" then c.qgpPerCycle = 129000 end
      if fault == "zero" then c.qgpPerCycle = 0 end
      if fault == "fractional" then c.qgpPerCycle = 64000.5 end
      if fault == "tank" then c.qgpOutput.tank = 1 end
      if fault == "zeroCapacity" then c.qgpOutput.capacity = 0 end
      if fault == "fractionalCapacity" then c.qgpOutput.capacity = 128000.5 end
      if fault == "fractionalAmount" then c.qgpOutput.amount = 0.5 end
      T.fails(function() w.execute("deliver", {round = 1}) end)
      local e, f, _, allowed = stats()
      T.eq(e, 1); T.eq(f, 0); T.eq(allowed, false)
    end
  end)
end
