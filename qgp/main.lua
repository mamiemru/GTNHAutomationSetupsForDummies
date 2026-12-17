-- QGP feeder: capture Green -> clear clues -> seven exact doses -> wait.
package.path = "./?.lua;" .. package.path
local component, event = require("component"), require("event")
local filesystem, cfg = require("filesystem"), require("config")
local args = {...}
local materialsOnly = args[1] == "--materials"
local checkOnly = args[1] == "--check" or materialsOnly
if args[1] and not checkOnly then print("Usage: lua main.lua [--check|--materials]"); return end
local STOP = {}
local controlsEnabled = false

local function interrupted(err)
  return err == STOP or (type(err) == "string" and err:find("interrupted", 1, true))
end

local function wait()
  local name, _, _, code = event.pull(cfg.retrySeconds, "key_down")
  if name == "key_down" and code == 16 then error(STOP, 0) end
end

local function retry(label, fn)
  while true do
    local ok, value = pcall(fn)
    if ok and value then return value end
    if not ok and interrupted(value) then error(value, 0) end
    print("[wait] " .. label .. (ok and "" or ": " .. tostring(value)))
    wait()
  end
end

local function hold(message)
  while true do print("[paused] " .. message .. "; Q to stop and reconcile."); wait() end
end

local function proxy(address, role, required)
  local function resolve()
    local full = assert(component.get(address), "not connected: " .. tostring(address))
    return assert(component.proxy(full), "proxy unavailable")
  end
  local value
  if checkOnly then
    local ok, result = pcall(resolve)
    if not ok then print("[api] " .. role .. ": " .. tostring(result)); return nil, false end
    value = result
  else value = retry(role .. " component", resolve) end
  local ok, methods = pcall(component.methods, value.address or address)
  if not ok or type(methods) ~= "table" then
    print("[api] " .. role .. ": method inventory unavailable")
    return value, false
  end
  local missing = {}
  for _, name in ipairs(required) do
    -- OC maps a present, non-direct callback to false, not nil.
    if methods[name] == nil then missing[#missing + 1] = name end
  end
  print("[api] " .. role .. " " .. (value.address or address) .. " (" .. tostring(value.type) .. "): "
    .. (#missing == 0 and "OK" or "MISSING " .. table.concat(missing, ", ")))
  return value, #missing == 0
end

local function integer(n, low, high)
  return type(n) == "number" and n == math.floor(n) and n >= low and n <= high
end

local function transfer(fn, count)
  local ok, moved, reason = pcall(fn)
  if not ok then
    if interrupted(moved) then error(moved, 0) end
    hold("unknown transfer result: " .. tostring(moved))
  end
  if moved == nil and type(reason) == "string" then
    print("[wait] transfer: " .. reason)
    return 0
  end
  if not integer(moved, 0, count) then hold("invalid transfer count") end
  return moved
end

local function dustPlasma(item)
  local plasma = cfg.dustItems[item.name .. "@" .. tostring(item.damage)]
  for key, value in pairs(item.oreNames or {}) do
    local ore = type(key) == "string" and value == true and key or value
    if type(ore) ~= "string" or ore:match("^dustTiny") or ore:match("^dustSmall")
      or ore:match("^dustPure") or ore:match("^dustImpure") then return nil end
    local found = cfg.dustOres[ore]
    if found then
      if plasma and plasma ~= found then return nil end
      plasma = found
    end
  end
  local label = cfg.dustLabels[item.label]
  if label then
    if plasma and plasma ~= label then return nil end
    plasma = label
  end
  return plasma
end

local green, purple, blue, output, clear
local function network(interface, method)
  return retry(method, function()
    local entries, reason = interface[method]()
    assert(type(entries) == "table", reason or "network read unavailable")
    return entries
  end)
end

local function tanks(tp, side)
  return retry("read fluid buffer", function()
    local entries, reason = tp.getFluidInTank(side)
    assert(type(entries) == "table" and #entries > 0, reason or "fluid buffer unavailable")
    return entries
  end)
end

local function items()
  return retry("read Green item buffer", function()
    local entries = {}
    local slots, reason = clear.getInventorySize(cfg.greenSide)
    assert(type(slots) == "number" and slots > 0, reason or "item buffer unavailable")
    for slot = 1, slots do
      local item, why = clear.getStackInSlot(cfg.greenSide, slot)
      assert(not why, why)
      entries[slot] = item or false
    end
    return entries
  end)
end

local function fluidConfig(interface, name)
  retry("configure fluid interface", function()
    if name then return interface.setFluidInterfaceConfiguration(1, {name = name, amount = 1, size = 1}) end
    return interface.setFluidInterfaceConfiguration(1)
  end)
end

local function release()
  for slot = 1, 9 do
    retry("clear Green item filter", function() return green.setInterfaceConfiguration(slot) end)
  end
  for slot = 1, 6 do
    retry("clear fluid filters", function()
      return green.setFluidInterfaceConfiguration(slot) and purple.setFluidInterfaceConfiguration(slot)
    end)
  end
end

local function emptyBlue()
  for _, fluid in ipairs(network(blue, "getFluidsInNetwork")) do
    if (fluid.amount or 0) > 0 then return false end
  end
  return true
end

local function emptyBuffer(tp, side)
  for _, fluid in ipairs(tanks(tp, side)) do if fluid.amount > 0 then return false end end
  return true
end

local function clues()
  local doses, seen = {}, {}
  local function add(kind, sample, amount, plasma)
    if not plasma or seen[plasma] or not integer(amount, 1, kind == "item" and 6 or 63) then return false end
    if kind == "item" and (type(sample.name) ~= "string" or not integer(sample.damage, 0, 2147483647)) then return false end
    seen[plasma] = true
    doses[#doses + 1] = {kind = kind, name = sample.name, damage = sample.damage,
      amount = amount, plasma = plasma, dose = amount * (kind == "item" and 1296 or 1000)}
    return true
  end
  for _, item in ipairs(network(green, "getItemsInNetwork")) do
    if (item.size or 0) > 0 and not add("item", item, item.size, dustPlasma(item)) then
      print("[mapping] unmapped/conflicting dust " .. tostring(item.name) .. "@" .. tostring(item.damage)
        .. " label=" .. string.format("%q", item.label or "") .. "; inspect with --materials")
      return nil
    end
  end
  local dustCount = #doses
  for _, fluid in ipairs(network(green, "getFluidsInNetwork")) do
    if (fluid.amount or 0) > 0 and fluid.name ~= cfg.qgpFluid
      and not add("fluid", fluid, fluid.amount, cfg.fluids[fluid.name]) then return nil end
  end
  if #doses ~= 7 or dustCount < 1 then return nil end
  table.sort(doses, function(a, b) return a.plasma < b.plasma end)
  local signature = {}
  for _, d in ipairs(doses) do signature[#signature + 1] = d.kind .. ":" .. d.name .. ":" .. tostring(d.damage) .. ":" .. d.dose end
  return doses, table.concat(signature, "|")
end

local function remainingClue(d)
  local entries = network(green, d.kind == "item" and "getItemsInNetwork" or "getFluidsInNetwork")
  for _, entry in ipairs(entries) do
    if entry.name == d.name and (d.kind ~= "item" or entry.damage == d.damage)
      and (d.kind == "item" and entry.size or entry.amount or 0) > 0 then return true end
  end
  return false
end

local function clearClue(d)
  local remaining = d.amount
  if d.kind == "item" then
    retry("select dust clue", function()
      return green.setInterfaceConfiguration(1, {name = d.name, damage = d.damage, size = d.amount})
    end)
  else fluidConfig(green, d.name) end
  retry("clear " .. d.name, function()
    local buffered = false
    if d.kind == "item" then
      for slot, item in ipairs(items()) do
        if item then
          if item.name ~= d.name or item.damage ~= d.damage then hold("unexpected item in Green buffer") end
          if remaining == 0 then hold("extra dust clue in Green buffer") end
          local count = math.min(item.size, remaining)
          remaining = remaining - transfer(function()
            return clear.transferItem(cfg.greenSide, cfg.itemTrashSide, count, slot)
          end, count)
          buffered = true
        end
      end
    else
      for index, fluid in ipairs(tanks(clear, cfg.greenSide)) do
        if fluid.amount > 0 then
          if fluid.name ~= d.name then hold("unexpected fluid in Green buffer") end
          if remaining == 0 then hold("extra fluid clue in Green buffer") end
          local count = math.min(fluid.amount, remaining)
          remaining = remaining - transfer(function()
            local result, moved = clear.transferFluid(cfg.greenSide, cfg.fluidTrashSide, count, index - 1)
            if result == nil then return nil, moved end
            return moved
          end, count)
          buffered = true
        end
      end
    end
    return remaining == 0 and not buffered and not remainingClue(d)
  end)
  if d.kind == "item" then
    retry("release dust filter", function() return green.setInterfaceConfiguration(1) end)
  else fluidConfig(green) end
end

local function dose(d)
  retry("return Purple leftovers", function() return emptyBuffer(output, cfg.purpleSide) end)
  fluidConfig(purple, d.plasma)
  local remaining = d.dose
  while remaining > 0 do
    local source = tanks(output, cfg.purpleSide)[1]
    if source.amount > 0 and source.name == d.plasma then
      local count = math.min(remaining, source.amount, 16000)
      -- A thrown transfer may already have moved fluid. Never replay it blindly.
      local moved = transfer(function()
        local result, n = output.transferFluid(cfg.purpleSide, cfg.blueSide, count, 0)
        if result == nil then return nil, n end
        return n
      end, count)
      remaining = remaining - moved
      if moved == 0 then print("[wait] Purple stock/crafting or Blue capacity"); wait() end
    else
      print("[wait] " .. d.plasma .. " stock/crafting")
      wait()
    end
  end
  fluidConfig(purple)
end

local function run()
  if materialsOnly then
    local supported
    green, supported = proxy(cfg.greenInterface, "Green", {"getItemsInNetwork", "getFluidsInNetwork"})
    if not supported then return end
    local entries, reason = green.getItemsInNetwork()
    assert(type(entries) == "table", reason or "item network read unavailable")
    for _, item in ipairs(entries) do
      if (item.size or 0) > 0 then
        print("[material] " .. tostring(item.name) .. "@" .. tostring(item.damage)
          .. " label=" .. string.format("%q", item.label or "") .. " count=" .. tostring(item.size)
          .. " oreNames=" .. (item.oreNames and "present" or "absent")
          .. " -> " .. (dustPlasma(item) or "UNMAPPED / CONFLICT"))
      end
    end
    entries, reason = green.getFluidsInNetwork()
    assert(type(entries) == "table", reason or "fluid network read unavailable")
    for _, fluid in ipairs(entries) do
      if (fluid.amount or 0) > 0 then
        print("[material] " .. tostring(fluid.name) .. " amount=" .. tostring(fluid.amount)
          .. " -> " .. (fluid.name == cfg.qgpFluid and "QGP product (ignored)" or cfg.fluids[fluid.name] or "UNMAPPED"))
      end
    end
    return
  end
  local devices = {
    {"Green", cfg.greenInterface, {"getItemsInNetwork", "getFluidsInNetwork", "setInterfaceConfiguration", "setFluidInterfaceConfiguration"}},
    {"Purple", cfg.purpleInterface, {"setFluidInterfaceConfiguration"}},
    {"Blue", cfg.blueInterface, {"getFluidsInNetwork"}},
    {"output transposer", cfg.outputTransposer, {"getFluidInTank", "transferFluid"}},
    {"cleanup transposer", cfg.clearTransposer, {"getInventorySize", "getStackInSlot", "getFluidInTank", "transferItem", "transferFluid"}}
  }
  local resolved, valid = {}, true
  for index, device in ipairs(devices) do
    local value, supported = proxy(device[2], device[1], device[3])
    resolved[index], valid = value, supported and valid
  end
  green, purple, blue, output, clear = table.unpack(resolved, 1, 5)
  if checkOnly then
    print(valid and "API check passed; no filters or transfers changed."
      or "API check failed; check the listed UUIDs, block types and OC integrations.")
    return
  end
  if not valid then hold("missing component methods; run lua main.lua --check") end
  if filesystem.exists(cfg.pendingFile) then hold("unfinished previous cycle; inspect Green and Blue before removing " .. cfg.pendingFile) end
  controlsEnabled = true
  release()
  retry("Blue must be empty", emptyBlue)
  retry("Purple buffer must be empty", function() return emptyBuffer(output, cfg.purpleSide) end)
  print("QGP feeder started; Q to quit. Resource waits have no timeout.")
  while true do
    local previous
    local doses = retry("seven stable QGP clues (unknown clues are not trashed)", function()
      local found, signature = clues()
      if not found then previous = nil; return nil end
      if signature == previous then return found end
      previous = signature
    end)
    retry("save pending-cycle marker", function()
      local file = assert(io.open(cfg.pendingFile, "w"))
      local saved, why = pcall(function()
        assert(file:write("Unfinished QGP cycle. Reconcile Green and Blue before restarting.\n"))
        assert(file:flush())
      end)
      local closed, closeReason = pcall(file.close, file) -- OpenOS close returns no value.
      assert(saved, why)
      assert(closed, closeReason)
      return filesystem.exists(cfg.pendingFile)
    end)
    for _, d in ipairs(doses) do clearClue(d) end
    release()
    retry("Green buffers must be empty", function()
      for _, item in ipairs(items()) do if item then return false end end
      return emptyBuffer(clear, cfg.greenSide)
    end)
    retry("captured clues must be gone", function()
      for _, d in ipairs(doses) do if remainingClue(d) then return false end end
      return true
    end)
    retry("Blue must still be empty", emptyBlue)
    for _, d in ipairs(doses) do dose(d) end
    retry("stocking hatch to consume all seven doses", emptyBlue)
    retry("clear pending-cycle marker", function() return filesystem.remove(cfg.pendingFile) end)
    print("[done] doses consumed; waiting for the next puzzle")
  end
end

local ok, err = pcall(run)
if not ok and checkOnly then
  print("[api] check failed: " .. tostring(err))
elseif not ok and not interrupted(err) then
  pcall(hold, tostring(err))
end
-- Clearing filters is safe on exit; never discard Blue contents or a pending marker.
if controlsEnabled and purple then for slot = 1, 6 do pcall(purple.setFluidInterfaceConfiguration, slot) end end
if controlsEnabled and green then
  for slot = 1, 9 do pcall(green.setInterfaceConfiguration, slot) end
  for slot = 1, 6 do pcall(green.setFluidInterfaceConfiguration, slot) end
end
if not checkOnly then print("Stopped. Do not remove a pending marker without reconciling the machine.") end
