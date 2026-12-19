-- QGP feeder: capture Green -> clear clues -> seven exact doses -> wait.
package.path = "./?.lua;" .. package.path
local component, computer, event = require("component"), require("computer"), require("event")
local filesystem, cfg = require("filesystem"), require("config")
local args = {...}
local materialsOnly = args[1] == "--materials"
local checkOnly = args[1] == "--check" or materialsOnly
if args[1] and not checkOnly then print("Usage: lua main.lua [--check|--materials]"); return end
local STOP = {}
local TIMEOUT = {}
local controlsEnabled = false
local DEBUG = cfg.debug ~= false

local function debug(message)
  if DEBUG then print("[debug] " .. message) end
end

local function interrupted(err)
  return err == STOP or (type(err) == "string" and err:find("interrupted", 1, true))
end

local function wait(seconds)
  local name, _, _, code = event.pull(seconds or cfg.retrySeconds, "key_down")
  if name == "key_down" and code == 16 then error(STOP, 0) end
end

local function retry(label, fn, deadline)
  while true do
    if deadline and computer.uptime() >= deadline then error(TIMEOUT, 0) end
    local ok, value = pcall(fn)
    if ok and value then return value end
    if not ok and value == TIMEOUT then error(value, 0) end
    if not ok and interrupted(value) then error(value, 0) end
    print("[wait] " .. label .. (ok and "" or ": " .. tostring(value)))
    wait(math.min(cfg.retrySeconds, deadline and math.max(0, deadline - computer.uptime()) or cfg.retrySeconds))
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
  debug("transfer requested=" .. tostring(count))
  local ok, moved, reason = pcall(fn)
  if not ok then
    if interrupted(moved) then error(moved, 0) end
    hold("unknown transfer result: " .. tostring(moved))
  end
  debug("transfer returned " .. tostring(moved) .. ", " .. tostring(reason))
  if integer(reason, 0, count) and moved == (reason > 0) then return reason end
  if moved == nil and reason == "not enough energy" then return 0 end
  hold("unknown transfer result; check the destination before resuming")
end

-- OpenOS io.open resolves against the working directory; filesystem.remove does not.
local resolve = require("shell").resolve
local stateFile = resolve(cfg.pendingFile or "qgp.state")
local stateDirectory = stateFile:match("^(.*)/[^/]+$")
if stateDirectory and stateDirectory ~= "" and not filesystem.exists(stateDirectory) then
  stateFile = resolve("qgp.state")
end
local transferFile = stateFile .. ".transfer"
local function removeChecked(path)
  local _, reason = filesystem.remove(path)
  assert(not filesystem.exists(path), "cannot remove " .. path .. ": " .. tostring(reason or "file still exists"))
end

local function writeChecked(path, data)
  local file = assert(io.open(path, "w"))
  local ok, err = pcall(function()
    assert(file:write(data))
    assert(file:flush())
  end)
  file:close()
  assert(ok, err)
  file = assert(io.open(path, "r"))
  local written = file:read("*a")
  file:close()
  assert(written == data, "could not verify " .. path)
end

local function saveState(state)
  debug("save state stage=" .. state.stage .. " index=" .. tostring(state.index))
  local lines = {"version=2", "stage=" .. state.stage, "index=" .. state.index}
  for i, d in ipairs(state.doses) do
    lines[#lines + 1] = string.format("dose%d=%s|%s|%s|%d|%s|%d|%d", i, d.kind, d.name,
      tostring(d.damage or ""), d.amount, d.plasma, d.dose, d.remaining or d.dose)
  end
  writeChecked(stateFile, table.concat(lines, "\n") .. "\n")
end

local function loadState()
  if not filesystem.exists(stateFile) then return nil end
  local file = assert(io.open(stateFile, "r"))
  local values = {}; for line in file:lines() do
    local key, value = line:match("^([%w%d]+)=(.*)$"); if key then values[key] = value end
  end; file:close()
  assert(values.version == "2" and (values.stage == "clear" or values.stage == "deliver"),
    "unrecognized or legacy state: inspect the machine before replacing " .. stateFile)
  local state = {stage = values.stage, index = tonumber(values.index), doses = {}}
  assert(integer(state.index, 1, 8), "invalid saved dose index")
  local seen = {}
  for i = 1, 7 do
    local kind, name, damage, amount, plasma, dose, remaining = (values["dose" .. i] or ""):match("^([^|]+)|([^|]+)|([^|]*)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
    amount, dose, remaining = tonumber(amount), tonumber(dose), tonumber(remaining)
    local item = kind == "item"
    assert((item or kind == "fluid") and integer(amount, 1, item and 6 or 63)
      and (not item or integer(tonumber(damage), 0, 2147483647))
      and plasma:match("^plasma%.[%w_]+$") and not seen[plasma]
      and dose == amount * (item and 1296 or 1000) and integer(remaining, 0, dose)
      and (state.stage ~= "deliver" or i >= state.index or remaining == 0), "invalid saved dose " .. i)
    seen[plasma] = true
    state.doses[i] = {kind=kind, name=name, damage=tonumber(damage), amount=amount, plasma=plasma, dose=dose, remaining=remaining}
  end
  debug("loaded state stage=" .. state.stage .. " index=" .. tostring(state.index))
  return state
end

local function recoverTransfer(state)
  if not filesystem.exists(transferFile) then return end
  local file = assert(io.open(transferFile, "r"))
  local data = file:read("*a")
  file:close()
  local plasma, index, before, attempted = (data or ""):match("^(%S+) dose=(%d+) remaining=(%d+) attempted=(%d+)\n$")
  index, before, attempted = tonumber(index), tonumber(before), tonumber(attempted)
  local dose = state and state.stage == "deliver" and index and state.doses[index]
  assert(dose and dose.plasma == plasma and integer(before, 1, dose.dose)
    and integer(attempted, 1, before) and dose.remaining == before - attempted,
    "uncertain transfer: inspect " .. transferFile .. " and reconcile destination before restarting")
  removeChecked(transferFile)
  print("[resume] " .. plasma .. ": " .. attempted .. " mB already recorded; " .. dose.remaining .. " mB remaining")
end

local function stage(name, fn)
  local deadline = computer.uptime() + (cfg.stageTimeoutSeconds or 120)
  print("[step] " .. name)
  local ok, result = pcall(fn, deadline)
  if ok then debug("step completed: " .. name); return result end
  if result == TIMEOUT then print("[timeout] " .. name .. "; state preserved")
  elseif interrupted(result) then error(result, 0)
  else error(result, 0) end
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
  debug("dust mapping " .. tostring(item.name) .. "@" .. tostring(item.damage)
    .. " label=" .. tostring(item.label) .. " -> " .. tostring(plasma))
  return plasma
end

local green, purple, output, redstone
local function network(interface, method, deadline)
  return retry(method, function()
    local entries, reason = interface[method]()
    assert(type(entries) == "table", reason or "network read unavailable")
    debug(method .. " returned " .. tostring(#entries) .. " entries")
    for index, entry in ipairs(entries) do
      debug(method .. "[" .. index .. "] name=" .. tostring(entry.name)
        .. " damage=" .. tostring(entry.damage) .. " size=" .. tostring(entry.size)
        .. " amount=" .. tostring(entry.amount) .. " label=" .. tostring(entry.label))
    end
    return entries
  end, deadline)
end

local PURPLE_SLOTS = 6
local function readPurple(slot)
  local tank, reason = output.getFluidInTank(cfg.purpleSide, slot)
  assert(type(tank) == "table" and integer(tank.amount, 0, 2147483647), reason or "invalid tank response")
  debug("Purple side=" .. cfg.purpleSide .. " tank=" .. slot .. " fluid=" .. tostring(tank.name)
    .. " amount=" .. tank.amount .. " capacity=" .. tostring(tank.capacity))
  return tank
end

local function fluidConfig(slot, name, deadline)
  retry("configure Purple slot " .. slot .. ": " .. (name or "clear"), function()
    if name then return purple.setFluidInterfaceConfiguration(slot, {name = name, amount = 1, size = 1}) end
    return purple.setFluidInterfaceConfiguration(slot)
  end, deadline)
end

local function clues(deadline)
  local doses, seen = {}, {}
  local function add(kind, sample, amount, plasma)
    if not plasma or seen[plasma] or not integer(amount, 1, kind == "item" and 6 or 63) then return false end
    if sample.hasTag or (kind == "item" and (type(sample.name) ~= "string" or not integer(sample.damage, 0, 2147483647))) then return false end
    seen[plasma] = true
    local volume = amount * (kind == "item" and 1296 or 1000)
    doses[#doses + 1] = {kind = kind, name = sample.name, damage = sample.damage,
      amount = amount, plasma = plasma, dose = volume, remaining = volume}
    debug("clue kind=" .. kind .. " name=" .. tostring(sample.name)
      .. " damage=" .. tostring(sample.damage) .. " amount=" .. tostring(amount)
      .. " plasma=" .. plasma .. " dose=" .. tostring(doses[#doses].dose))
    return true
  end
  for _, item in ipairs(network(green, "getItemsInNetwork", deadline)) do
    if (item.size or 0) > 0 and not add("item", item, item.size, dustPlasma(item)) then
      print("[mapping] unmapped/conflicting dust " .. tostring(item.name) .. "@" .. tostring(item.damage)
        .. " label=" .. string.format("%q", item.label or "") .. "; inspect with --materials")
      return nil
    end
  end
  local dustCount = #doses
  for _, fluid in ipairs(network(green, "getFluidsInNetwork", deadline)) do
    if (fluid.amount or 0) > 0 and fluid.name ~= cfg.qgpFluid
      and not add("fluid", fluid, fluid.amount, cfg.fluids[fluid.name]) then return nil end
  end
  if #doses ~= 7 or dustCount < 1 then return nil end
  table.sort(doses, function(a, b) return a.plasma < b.plasma end)
  local signature = {}
  for _, d in ipairs(doses) do signature[#signature + 1] = d.kind .. ":" .. d.name .. ":" .. tostring(d.damage) .. ":" .. d.dose end
  return doses, table.concat(signature, "|")
end

local function signal(level)
  redstone.setOutput(cfg.clearRedstoneSide, level)
  assert(redstone.getOutput(cfg.clearRedstoneSide) == level, "clear redstone output did not reach " .. level)
end

local function clearStage(state, deadline)
  local function remaining()
    local items, fluids, seen = 0, 0, {}
    for _, kind in ipairs({"item", "fluid"}) do
      local method = kind == "item" and "getItemsInNetwork" or "getFluidsInNetwork"
      -- Do not retry a failed network read while the drain is powered.
      local rows, reason = green[method]()
      assert(type(rows) == "table", method .. ": " .. tostring(reason or "network read unavailable"))
      for _, row in ipairs(rows) do
        local amount = kind == "item" and row.size or row.amount
        assert(integer(amount, 0, 2147483647), "invalid Green quantity")
        if amount > 0 and not (kind == "fluid" and row.name == cfg.qgpFluid) then
          local captured
          for _, d in ipairs(state.doses) do
            if d.kind == kind and d.name == row.name and (kind == "fluid" or d.damage == row.damage) then
              captured = d
              break
            end
          end
          local total = (seen[captured] or 0) + amount
          assert(captured and not row.hasTag and total <= captured.amount,
            "unexpected Green content before clear: " .. tostring(row.name) .. " amount=" .. amount)
          seen[captured] = total
          if kind == "item" then items = items + amount else fluids = fluids + amount end
        end
      end
    end
    return items, fluids
  end

  local items, fluids = remaining()
  if items == 0 and fluids == 0 then return end
  local interval = cfg.clearPollSeconds or cfg.clearPulseSeconds or 1
  assert(type(interval) == "number" and interval > 0 and interval < math.huge, "invalid Green clear poll interval")
  if computer.uptime() >= deadline then error(TIMEOUT, 0) end
  local same = 0
  print("[clear] Ender IO output ON: side=" .. cfg.clearRedstoneSide .. " level=15")
  local ok, err = pcall(function()
    signal(15)
    while computer.uptime() < deadline do
      wait(math.min(interval, deadline - computer.uptime()))
      local nextItems, nextFluids = remaining()
      print(string.format("[clear] Green remaining: %d items, %d mB", nextItems, nextFluids))
      if nextItems == 0 and nextFluids == 0 then return end
      if nextItems == items and nextFluids == fluids then same = same + 1 else same = 0 end
      if same == 5 then
        print("[clear] No progress despite level 15; check the OC Redstone I/O face, Ender IO active-on-signal channel, and ME IO Port routing")
      end
      items, fluids = nextItems, nextFluids
    end
    error(TIMEOUT, 0)
  end)
  signal(0)
  print("[clear] Ender IO output OFF: side=" .. cfg.clearRedstoneSide)
  if not ok then error(err, 0) end
end

local function deliver(state, slots, deadline)
  while computer.uptime() < deadline do
    local tanks, assigned, progress = {}, {}, false
    for slot = 1, PURPLE_SLOTS do
      tanks[slot] = retry("read Purple tank " .. slot, function() return readPurple(slot) end, deadline)
      local index = slots[slot]
      if index and state.doses[index].remaining == 0 then
        fluidConfig(slot, nil, deadline)
        slots[slot] = nil
      elseif index then
        assigned[index] = true
      end
    end

    -- Configure every free tank before attempting any transfer.
    local pending = {}
    for index, d in ipairs(state.doses) do
      if d.remaining > 0 and not assigned[index] then pending[#pending + 1] = index end
    end
    for slot = 1, PURPLE_SLOTS do
      if not slots[slot] and tanks[slot].amount == 0 and #pending > 0 then
        local index = table.remove(pending, 1)
        fluidConfig(slot, state.doses[index].plasma, deadline)
        slots[slot] = index
        progress = true
      end
    end

    local waiting = #pending > 0
    for slot = 1, PURPLE_SLOTS do
      local index = slots[slot]
      if index then
        waiting = true
        local d = state.doses[index]
        local source = retry("read Purple tank " .. slot, function() return readPurple(slot) end, deadline)
        if source.amount > 0 and source.name == d.plasma and not source.hasTag then
          local count = math.min(d.remaining, source.amount, 16000)
          writeChecked(transferFile, string.format("%s dose=%d remaining=%d attempted=%d\n",
            d.plasma, index, d.remaining, count))
          local moved = transfer(function()
            local current = readPurple(slot)
            if current.name ~= d.plasma or current.hasTag or current.amount < count then return false, 0 end
            return output.transferFluid(cfg.purpleSide, cfg.outputSide, count, slot - 1)
          end, count)
          if moved > 0 then
            d.remaining = d.remaining - moved
            saveState(state)
            progress = true
            print(string.format("[dose] Purple slot %d %s: %d mB sent, %d mB remaining", slot, d.plasma, moved, d.remaining))
          end
          removeChecked(transferFile)
        end
      elseif tanks[slot].amount > 0 then
        waiting = true -- Leftovers must return to Purple before the slot is reused.
      end
    end
    if not waiting then return true end
    if not progress then
      print("[wait] Purple stock, returning leftovers, or destination capacity")
      wait(math.min(cfg.retrySeconds, math.max(0, deadline - computer.uptime())))
    end
  end
  error(TIMEOUT, 0)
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
    {"Green", cfg.greenInterface, {"getItemsInNetwork", "getFluidsInNetwork"}},
    {"Purple", cfg.purpleInterface, {"setFluidInterfaceConfiguration"}},
    {"output transposer", cfg.outputTransposer, {"getTankCount", "getFluidInTank", "transferFluid"}},
    {"clear Redstone", cfg.clearRedstone, {"setOutput", "getOutput"}}
  }
  local resolved, valid = {}, true
  for index, device in ipairs(devices) do
    debug("binding " .. device[1] .. " address=" .. tostring(device[2]))
    local value, supported = proxy(device[2], device[1], device[3])
    resolved[index], valid = value, supported and valid
  end
  green, purple, output, redstone = table.unpack(resolved, 1, 4)
  if valid then
    assert(integer(cfg.purpleSide, 0, 5) and integer(cfg.outputSide, 0, 5)
      and cfg.purpleSide ~= cfg.outputSide and integer(cfg.clearRedstoneSide, 0, 5), "check configured sides")
    local sideNames = {[0] = "down", "up", "north", "south", "west", "east"}
    local sourceCount, destinationCount
    for side = 0, 5 do
      local ok, count, reason = pcall(output.getTankCount, side)
      print(string.format("[tank] %s (%d)%s: %s%s", sideNames[side], side,
        side == cfg.purpleSide and " Purple" or side == cfg.outputSide and " destination" or "",
        tostring(count), reason and (" / " .. tostring(reason)) or ""))
      if ok and side == cfg.purpleSide then sourceCount = count end
      if ok and side == cfg.outputSide then destinationCount = count end
    end
    assert(sourceCount == PURPLE_SLOTS, "Purple must expose six tanks on purpleSide; check the [tank] lines")
    assert(integer(destinationCount, 1, 2147483647), "no fluid destination on outputSide; check the [tank] lines")
    for slot = 1, PURPLE_SLOTS do readPurple(slot) end
  end
  if checkOnly then
    print(valid and "API check passed; no filters or transfers changed."
      or "API check failed; check the listed UUIDs, block types and OC integrations.")
    return
  end
  if not valid then hold("missing component methods; run lua main.lua --check") end
  controlsEnabled = true
  signal(0)
  local state = loadState()
  recoverTransfer(state)
  -- Rebuild slot assignments from saved quantities, never from old filters.
  for slot = 1, PURPLE_SLOTS do fluidConfig(slot) end
  local slots = {}
  print("QGP feeder started; Q to quit. Timeouts keep the current cycle.")
  while true do
    local previous
    local doses = state and state.doses or stage("detect seven stable QGP clues", function(deadline)
      return retry("seven stable QGP clues (unknown clues are not trashed)", function()
      local found, signature = clues(deadline)
      if not found then previous = nil; return nil end
      if signature == previous then return found end
      previous = signature
      end, deadline)
    end)
    if not doses then wait(cfg.retrySeconds) goto continue end
    state = state or {stage = "clear", index = 1, doses = doses}
    debug("cycle has " .. tostring(#state.doses) .. " doses")
    saveState(state)
    if state.stage == "clear" then
      if not stage("clear clues", function(deadline)
        clearStage(state, deadline)
        return true
      end) then goto continue end
      state.stage = "deliver"; state.index = 1; saveState(state)
    end
    if not stage("deliver doses", function(deadline) return deliver(state, slots, deadline) end) then goto continue end
    removeChecked(stateFile)
    state = nil
    print("[done] seven doses accepted by destination; hatch consumption is not checked")
    ::continue::
  end
end

local ok, err = pcall(run)
if controlsEnabled then
  local off, why = pcall(signal, 0)
  if not off then print("[alarm] turn off clear redstone manually: " .. tostring(why)) end
  for slot = 1, PURPLE_SLOTS do pcall(purple.setFluidInterfaceConfiguration, slot) end
end
if not ok and checkOnly then
  print("[api] check failed: " .. tostring(err))
elseif not ok and not interrupted(err) then
  pcall(hold, tostring(err))
end
if not checkOnly then print("Stopped. Do not remove a pending marker without reconciling the machine.") end
