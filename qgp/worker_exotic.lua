local core = require("core")
local callable = require("hardware").callable
local M = {}

function M.new(c, h, j)
  local function before(action)
    j.state.phase, j.state.action = "exotic", action
    j.save()
  end
  local function qgpTank()
    core.integer(c.qgpPerCycle, 1, 2147483647, "QGP output per cycle")
    assert(c.qgpPerCycle % 1000 == 0, "qgpPerCycle must equal 1000 * Pex set manually in GUI")
    assert(type(c.qgpFluid) == "string" and #c.qgpFluid > 0, "configure exact QGP registry name")
    assert(type(c.qgpOutput) == "table" and type(c.qgpOutput.tp) == "string", "configure dedicated QGP output endpoint")
    core.integer(c.qgpOutput.side, 0, 5, "QGP output side")
    core.integer(c.qgpOutput.tank, 0, 0, "dedicated QGP output tank (zero)")
    local t = h.fluid(c.qgpOutput)
    core.integer(t.capacity, 1, 2147483647, "QGP hatch capacity")
    core.integer(t.amount, 0, t.capacity, "QGP hatch amount")
    assert(t.name == c.qgpFluid or (t.amount == 0 and t.name == nil), "QGP output contains unexpected fluid; verify physical QGP lock")
    assert(t.capacity >= c.qgpPerCycle, "QGP output capacity smaller than one cycle; lower GUI Pex and match qgpPerCycle or enlarge hatch")
    return t
  end
  local function qgpReserve()
    h.wait(function()
      assert(not h.allowed() and not h.active(), "exotic controller changed while reserving QGP output")
      local t = qgpTank()
      return t.capacity - t.amount >= c.qgpPerCycle
    end, "insufficient QGP output reserve; check external evacuation, never redose")
  end
  local function deliveryEmpty()
    for _, e in ipairs(c.delivery) do if not h.empty(e.destination, "fluid") then return false end end
    return true
  end
  local function snapshot()
    local samples = {}
    local stacks, count = h.itemInventory(c.captureItems.source)
    for slot = 1, count do
      local s = stacks[slot]
      if s and s.size > 0 then
        samples[#samples + 1] = {kind = "dust", name = s.name, damage = s.damage,
          size = s.size, oreNames = s.oreNames, slot = slot}
      end
    end
    for i, e in ipairs(c.captureFluids) do
      local ts = h.tanks(e.source)
      for index, t in ipairs(ts) do
        if t.amount > 0 then
          assert(index == e.source.tank + 1, "unexpected capture fluid tank")
          samples[#samples + 1] = {kind = "fluid", name = t.name, amount = t.amount, capture = i}
        end
      end
    end
    assert(#samples <= 7, "more than seven captured identities")
    if #samples < 7 then return nil end
    core.demands(samples, c.catalog)
    return samples
  end
  local function captureEmpty()
    if not h.empty(c.captureItems.source, "item") then return false end
    for _, e in ipairs(c.captureFluids) do if not h.empty(e.source, "fluid") then return false end end
    return true
  end
  local function archive(samples)
    -- Record before evacuation. OC filesystem buffering is NOT crash durability;
    -- every process launch requires explicit operator reconciliation and --arm.
    j.state.samples = samples
    before("samples captured before evacuation")
    for _, s in ipairs(samples) do
      if s.kind == "dust" then
        local dest = c.captureItems.archive
        local free = h.wait(function()
          for slot = dest.firstSlot, dest.lastSlot do
            local e = {tp = dest.tp, side = dest.side, slot = slot}
            if not h.stack(e) then return e end
          end
        end, "sample item archive full; empty archive manually, never resubmit craft")
        before("archive dust slot " .. s.slot .. " to " .. free.slot)
        h.moveItem({tp = c.captureItems.source.tp, side = c.captureItems.source.side, slot = s.slot}, free, s.size)
      else
        local e = c.captureFluids[s.capture]
        local old
        if not e.archive.network then
          local t = h.fluid(e.archive)
          assert(t.amount == 0 or t.name == s.name, "sample fluid archive has another material; evacuate archive")
          assert(t.capacity - t.amount >= s.amount, "sample fluid archive full")
          old = t.amount
        end
        before("archive fluid capture " .. s.capture)
        h.moveFluid(e.source, e.archive, s.amount)
        assert(h.fluid(e.source).amount == 0, "sample fluid capture residual after transfer")
        if not e.archive.network then
          local t = h.fluid(e.archive)
          assert(t.name == s.name and t.amount == old + s.amount, "sample archive destination mismatch")
        end
      end
    end
    assert(captureEmpty(), "sample capture residual after archival")
    local demands = core.demands(samples, c.catalog)
    j.state.pending = demands
    before("await delivery of archived indices")
    return {samples = samples}, "await_delivery"
  end
  local w = {}
  function w.cleanup()
    local errors = {}
    for _, e in ipairs(c.delivery) do
      local ok, err = pcall(h.configureFluid, e.source)
      if not ok then errors[#errors + 1] = tostring(err) end
    end
    assert(#errors == 0, table.concat(errors, "; "))
  end
  function w.check()
    h.idle()
    qgpTank() -- Readback only: transposer cannot certify the physical QGP lock.
    local function separate(e)
      assert(e.tp ~= c.qgpOutput.tp or e.side ~= c.qgpOutput.side,
        "QGP output must be separate from capture/archive/delivery endpoints (tp:side)")
    end
    separate(c.captureItems.source); separate(c.captureItems.archive)
    for _, e in ipairs(c.captureFluids) do separate(e.source); separate(e.archive) end
    for _, e in ipairs(c.delivery) do separate(e.source); separate(e.destination) end
    assert(captureEmpty() and deliveryEmpty(), "exotic capture/delivery must be empty for initial startup")
    assert(#c.delivery == 7 and #c.captureFluids <= 6, "need seven delivery positions and at most six sample hatches")
    local _, slots = h.itemInventory(c.captureItems.archive)
    core.integer(c.captureItems.archive.firstSlot, 1, slots, "archive first slot")
    core.integer(c.captureItems.archive.lastSlot, c.captureItems.archive.firstSlot, slots, "archive last slot")
    for _, e in ipairs(c.captureFluids) do
      assert(e.source.tp == e.archive.tp and e.source.side ~= e.archive.side, "capture/archive endpoints invalid")
      if e.archive.network then
        h.tanks(e.archive)
      else h.fluid(e.archive) end
    end
    local destinations, exports = {}, {}
    for _, e in ipairs(c.delivery) do
      h.fluid(e.source); h.fluid(e.destination)
      assert(e.source.tp == e.destination.tp and e.source.side ~= e.destination.side, "delivery transposer endpoints invalid")
      local key = e.destination.tp .. ":" .. e.destination.side .. ":" .. e.destination.tank
      assert(not destinations[key], "duplicate delivery destination tank")
      destinations[key] = true
      key = e.source.interface .. ":" .. e.source.interfaceSlot
      assert(not exports[key], "duplicate delivery export configuration slot")
      exports[key] = true
      assert(callable(h.proxy(e.source.interface).setFluidInterfaceConfiguration), "fluid interface API missing/not callable")
    end
  end
  function w.execute(op, payload)
    if op == "sample" then
      assert(not j.state.pending, "module already has archived demand; use recorded job, no resampling")
      h.idle()
      assert(captureEmpty() and deliveryEmpty(), "initial sample requires all inputs/capture empty")
      before("generate initial indices")
      h.enable()
      h.wait(snapshot, "seven initial samples not generated; check GUI energy")
      before("stop initial index generation")
      h.idle()
      return archive(assert(snapshot(), "samples changed while stopping"))
    end
    assert(op == "deliver", "unsupported exotic operation")
    assert(type(payload) == "table" and payload.round == j.state.round, "wrong delivery round")
    local demands = assert(j.state.pending, "no archived demand to deliver")
    h.idle()
    assert(deliveryEmpty() and captureEmpty(), "delivery requires empty isolated inputs/capture")
    before("wait QGP reserve before dosing")
    qgpReserve()
    for i, d in ipairs(demands) do
      local e = assert(c.delivery[i], "missing delivery endpoint")
      assert(h.fluid(e.destination).capacity >= d.output, "dose exceeds destination tank capacity")
      before("dose " .. i)
      h.feedFluid(e.source, e.destination, d.plasma, d.output, function(action)
        assert(not h.allowed() and not h.active(), "exotic controller changed during delivery")
        before(action)
      end)
    end
    -- Recheck every tank AFTER all transfers, including shared quadruple hatches.
    for i, d in ipairs(demands) do
      local t = h.fluid(c.delivery[i].destination)
      assert(t.name == d.plasma and t.amount == d.output, "seven-dose verification failed; controller stays disabled")
    end
    j.state.pending = nil
    before("seven verified; ready BEFORE enable")
    qgpReserve()
    h.enable()
    -- New seven samples after cleared capture are the completion witness. No
    -- re-enable occurs here, even if progress was too fast to be observed.
    h.wait(function()
      return deliveryEmpty() and snapshot()
    end, "no next-seven proof after consumption; quarantine, never redose")
    before("stop after next-seven completion proof")
    h.idle()
    assert(deliveryEmpty(), "delivery not consumed at completion")
    local samples = assert(snapshot(), "next samples disappeared")
    j.state.round = j.state.round + 1
    local result, phase = archive(samples)
    result.completed = true
    return result, phase
  end
  return w
end

return M
