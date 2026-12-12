local core = require("core")
local H = {}

function H.callable(value)
  if type(value) == "function" then return true end
  local mt = getmetatable(value)
  return type(mt) == "table" and type(mt.__call) == "function"
end

function H.new(config, deps)
  deps = deps or {component = require("component"), computer = require("computer"), event = require("event")}
  local h = {c = config}
  local proxies = {}
  function h.guard()
    if deps.guard then deps.guard() end
  end
  function h.proxy(address)
    assert(type(address) == "string" and #address > 8, "configure full component address")
    if not proxies[address] then
      proxies[address] = assert(deps.component.proxy(address), "component unavailable: " .. address)
      assert(proxies[address].address == address, "full component address required")
    end
    return proxies[address]
  end
  function h.wait(test, message, safety)
    local deadline = deps.computer.uptime() + config.timeout
    repeat
      if not safety then h.guard() end
      local value = test()
      if value then return value end
      assert(deps.computer.uptime() < deadline, "timeout: " .. message)
      deps.event.pull(0.1)
    until false
  end
  function h.machine() return h.proxy(config.controller) end
  function h.allowed()
    local v = h.machine().isWorkAllowed()
    assert(type(v) == "boolean", "isWorkAllowed must return boolean")
    return v
  end
  function h.active()
    local m = h.machine()
    local active, work, progress = m.isMachineActive(), m.hasWork(), m.getWorkMaxProgress()
    assert(type(active) == "boolean" and type(work) == "boolean" and type(progress) == "number",
      "unsupported gt_machine monitoring API")
    return active or work or progress > 0
  end
  function h.disable()
    h.machine().setWorkAllowed(false)
    h.wait(function() return not h.allowed() end, "controller did not confirm disabled", true)
  end
  function h.idle()
    h.disable()
    h.wait(function() return not h.active() end, "machine still active; disable does not cancel recipe")
  end
  function h.enable()
    h.guard()
    h.machine().setWorkAllowed(true)
    h.wait(h.allowed, "controller did not confirm enabled")
  end
  function h.tanks(e)
    core.integer(e.side, 0, 5, "side")
    local t = h.proxy(e.tp).getFluidInTank(e.side)
    assert(type(t) == "table" and #t > 0, "getFluidInTank must return nonempty 1-based table")
    for _, tank in ipairs(t) do
      assert(type(tank.amount) == "number" and type(tank.capacity) == "number"
        and tank.amount >= 0 and tank.amount <= tank.capacity, "invalid tank readback")
    end
    return t
  end
  function h.fluid(e)
    core.integer(e.tank, 0, 255, "zero-based tank")
    local t = h.tanks(e)[e.tank + 1]
    assert(type(t) == "table" and type(t.amount) == "number", "missing configured tank")
    return t
  end
  function h.stack(e)
    core.integer(e.slot, 1, 256, "one-based slot")
    core.integer(e.side, 0, 5, "side")
    return h.proxy(e.tp).getStackInSlot(e.side, e.slot)
  end
  function h.itemInventory(e)
    core.integer(e.side, 0, 5, "inventory side")
    local tp = h.proxy(e.tp)
    local n = tp.getInventorySize(e.side)
    core.integer(n, 1, 4096, "inventory size (unavailable or empty API)")
    local stacks = {}
    for i = 1, n do stacks[i] = tp.getStackInSlot(e.side, i) end
    return stacks, n
  end
  function h.empty(e, kind)
    if kind == "item" then
      local stacks, n = h.itemInventory(e)
      for i = 1, n do if stacks[i] and stacks[i].size > 0 then return false end end
    else
      for _, t in ipairs(h.tanks(e)) do if t.amount > 0 then return false end end
    end
    return true
  end
  function h.moveFluid(src, dst, count)
    h.guard()
    assert(src.tp == dst.tp, "fluid transfer endpoints must share a transposer")
    core.integer(count, 1, 2147483647, "fluid transfer count")
    local ok, moved = h.proxy(src.tp).transferFluid(src.side, dst.side, count, src.tank)
    assert(type(ok) == "boolean" and type(moved) == "number", "expected transferFluid bool,moved API")
    assert(ok and moved == count, "partial/failed fluid transfer: quarantine, never replay")
  end
  function h.moveItem(src, dst, count)
    h.guard()
    assert(src.tp == dst.tp, "item transfer endpoints must share a transposer")
    local moved = h.proxy(src.tp).transferItem(src.side, dst.side, count, src.slot, dst.slot)
    assert(moved == count, "partial/failed item transfer: quarantine, never replay")
  end
  function h.configureItem(e, item)
    core.integer(e.interfaceSlot, 1, 9, "item interface slot")
    local p = h.proxy(e.interface)
    if item then p.setInterfaceConfiguration(e.interfaceSlot, item)
    else p.setInterfaceConfiguration(e.interfaceSlot) end
  end
  function h.configureFluid(e, name)
    core.integer(e.interfaceSlot, 1, 6, "fluid interface slot")
    local p = h.proxy(e.interface)
    if name then p.setFluidInterfaceConfiguration(e.interfaceSlot, {name = name, amount = 1, size = 1})
    else p.setFluidInterfaceConfiguration(e.interfaceSlot) end
  end
  -- Export in <=16k chunks; destination tank is verified independently of sourceTank.
  function h.feedFluid(src, dst, name, amount, before)
    h.configureFluid(src, name)
    local left = amount
    while left > 0 do
      local chunk = math.min(left, 16000)
      h.wait(function()
        local t = h.fluid(src)
        return t.name == name and t.amount >= chunk
      end, "ME fluid export unavailable: " .. name)
      before("transfer fluid " .. chunk)
      h.moveFluid(src, dst, chunk)
      left = left - chunk
      local t = h.fluid(dst)
      assert(t.name == name and t.amount == amount - left, "destination tank mismatch; cannot select destination tank via API")
    end
    h.configureFluid(src)
  end
  function h.feedItem(src, dst, dose, before)
    local left = dose.input
    local chunk = math.min(left, config.itemChunk, 64)
    h.configureItem(src, {name = dose.name, damage = dose.damage, size = chunk})
    while left > 0 do
      local needed = math.min(left, chunk)
      local s = h.wait(function()
        local v = h.stack(src)
        if v and v.name == dose.name and v.damage == dose.damage and v.size >= needed then return v end
      end, "ME dust export unavailable")
      local n = math.min(left, s.size, config.itemChunk)
      before("transfer item " .. n)
      h.moveItem(src, dst, n)
      left = left - n
    end
    h.configureItem(src)
  end
  return h
end

return H
