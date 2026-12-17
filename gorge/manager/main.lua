local component = require("component")
local computer = require("computer")
local event = require("event")
local cfg = assert(loadfile("./config.lua"))()
local mode = ...
assert(mode == nil or mode == "--check", "Usage: lua main.lua [--check]")

local function key(kind, name, damage)
  return kind .. ":" .. name .. (kind == "item" and "@" .. damage or "")
end

local function integer(n, min)
  return type(n) == "number" and n < math.huge and n >= min and n == math.floor(n)
end

assert(integer(cfg.interval, 1) and integer(cfg.settleSeconds, 0), "Invalid scan or settling interval")
assert(integer(cfg.itemBatch, 1) and integer(cfg.fluidBatch, 1), "Invalid craft batch cap")
assert(integer(cfg.redstoneSide, 0) and cfg.redstoneSide <= 5, "Invalid redstone side")
local catalogue = {}
local labelCatalogue = {}
for _, entry in ipairs(cfg.materials) do
  assert(entry.kind == "item" or entry.kind == "fluid", "Invalid material kind")
  assert(type(entry.name) == "string" and entry.name ~= "", "Invalid material name")
  assert(entry.kind ~= "item" or integer(entry.damage, 0), "Invalid item damage")
  assert(integer(entry.target, 0), "Invalid target for " .. entry.name)
  entry.key = key(entry.kind, entry.name, entry.damage)
  assert(not catalogue[entry.key], "Duplicate target: " .. entry.key)
  catalogue[entry.key] = entry
  if entry.kind == "item" and entry.label then
    labelCatalogue[entry.label] = entry
    labelCatalogue["Pile of " .. entry.label] = entry
  end
end

local function bind(address, role, required)
  local full = assert(component.get(address), role .. " not connected: " .. address)
  local methods = assert(component.methods(full))
  for _, name in ipairs(required) do
    assert(methods[name] ~= nil, role .. " (" .. full .. ") is missing " .. name)
  end
  return assert(component.proxy(full))
end

local function scan(stock)
  local counts = {}
  local function collect(kind, rows, reason)
    assert(type(rows) == "table", reason or "Cannot read " .. kind .. " stock")
    for _, row in ipairs(rows) do
      assert(type(row) == "table" and type(row.name) == "string", "Invalid " .. kind .. " stock row")
      assert(kind ~= "item" or integer(row.damage, 0), "Invalid item metadata")
      local amount = kind == "item" and row.size or row.amount
      assert(integer(amount, 0), "Invalid stock amount for " .. row.name)
      local id = key(kind, row.name, row.damage)
      local entry = catalogue[id]
      local countedId = id
      if not entry and kind == "item" and row.label then
        entry = labelCatalogue[row.label]
        countedId = entry and entry.key
        if entry and row.label:sub(1, 8) == "Pile of " then amount = amount * 9 end
      end
      if entry and (kind ~= "item" or not row.hasTag) then
        counts[countedId] = (counts[countedId] or 0) + amount
      end
    end
  end
  collect("item", stock.getItemsInNetwork({}))
  collect("fluid", stock.getFluidsInNetwork())
  return counts
end

local function selectLowest(counts)
  local selected, present
  for _, entry in ipairs(cfg.materials) do
    local amount = counts[entry.key] or 0
    if amount < entry.target and (not selected or amount * selected.target < present * entry.target) then
      selected, present = entry, amount
    end
  end
  return selected, present
end

local function findCraft(main, entry)
  local filters = {{name = entry.name}}
  if entry.kind == "item" then filters[1].damage = entry.damage end
  if entry.label then filters[#filters + 1] = {label = entry.label} end
  filters[#filters + 1] = {}
  for _, filter in ipairs(filters) do
    local called, recipes = pcall(main.getCraftables, filter)
    if called and type(recipes) == "table" then
      for _, recipe in ipairs(recipes) do
        if type(recipe) == "table" or type(recipe) == "userdata" then
          local ok, stack = pcall(recipe.getStack)
          if ok and type(stack) == "table" then
            local exact = stack.name == entry.name and not stack.hasTag
              and (entry.kind == "item"
                and stack.damage == entry.damage
                or entry.kind == "fluid" and type(stack.amount) == "number" and stack.damage == nil)
            local labelled = entry.label and stack.label == entry.label
            if exact or labelled then return recipe, stack end
          end
        end
      end
    end
  end
end

local function entryName(entry, stack)
  return (stack and stack.label) or entry.label or entry.name
end

local stock, main, redstone
local active, delivery, ambiguous
local function tick()
  if ambiguous then return false, ambiguous end
  if active then
    local job = active.job
    local computing = job.isComputing()
    assert(type(computing) == "boolean", "Unknown craft calculation status")
    if computing then return true, "Calculating " .. active.label end
    local failed, reason = job.hasFailed()
    assert(type(failed) == "boolean", "Unknown craft failure status")
    if not failed then
      failed, reason = job.isCanceled()
      assert(type(failed) == "boolean", "Unknown craft cancellation status")
    end
    if failed then
      local id = active.entry.key
      active = nil
      return false, "Craft failed for " .. active.label .. " (" .. id .. "): " .. tostring(reason or "canceled")
    end
    local done = job.isDone()
    assert(type(done) == "boolean", "Unknown craft completion status")
    if not done then return true, "Crafting " .. active.label end
    delivery = active
    delivery.deadline = computer.uptime() + cfg.settleSeconds
    active = nil
    return true, "Craft finished; waiting for replenisher: " .. delivery.label
  end

  local counts = scan(stock)
  if delivery then
    local id = delivery.entry.key
    if computer.uptime() < delivery.deadline then return true, "Waiting for replenisher: " .. id end
    if (counts[id] or 0) <= delivery.before then
      return false, "Craft finished but stock did not rise: " .. id .. "; check the replenisher and mainnet"
    end
    delivery = nil
  end
  local entry, present = selectLowest(counts)
  if not entry then return true, "All enabled targets met" end
  local craft, stack = findCraft(main, entry)
  if not craft then return false, "Missing mainnet pattern: " .. entryName(entry) .. " [" .. entry.key .. "]" end
  local label = entryName(entry, stack)
  local amount = math.min(entry.target - present, entry.kind == "item" and cfg.itemBatch or cfg.fluidBatch)
  -- A thrown request can still have submitted a job; do not blindly repeat it.
  ambiguous = "Unknown request outcome for " .. label .. "; check the mainnet CPU before restarting"
  local called, job, reason = pcall(craft.request, amount)
  if not called then
    return false, ambiguous .. ": " .. tostring(job)
  end
  if job == nil and type(reason) == "string" then
    ambiguous = nil
    return false, "Request refused for " .. label .. ": " .. reason
  end
  if type(job) ~= "table" and type(job) ~= "userdata" then return false, ambiguous end
  active = {job = job, entry = entry, label = label, before = present}
  ambiguous = nil
  return true, string.format("Requested %d %s of %s (%d/%d in stock)",
    amount, entry.kind == "item" and "items" or "mB", label, present, entry.target)
end

local function log(ok, message)
  print(string.format("[%ds] [%s] %s", math.floor(computer.uptime()), ok and "INFO" or "ALARM", message))
end

local function bindNetworks()
  stock = bind(cfg.stockInterface, "Replenisher interface", {"getItemsInNetwork", "getFluidsInNetwork"})
  main = bind(cfg.mainInterface, "Mainnet interface", {"getCraftables"})
  assert(stock.address ~= main.address, "Stock and mainnet interfaces must be distinct")
end

local function step()
  redstone = bind(cfg.redstone, "Redstone I/O", {"setOutput"})
  bindNetworks()
  return tick()
end

if mode == "--check" then
  bindNetworks()
  bind(cfg.redstone, "Redstone I/O", {"setOutput"})
  local entry, present = selectLowest(scan(stock))
  if entry then
    local craft, stack = findCraft(main, entry)
    log(craft ~= nil, string.format("Lowest: %s (%d/%d); mainnet pattern %s",
      entryName(entry, stack) .. " [" .. entry.key .. "]", present, entry.target, craft and "found" or "missing"))
  else log(true, "All enabled targets met") end
  return
end

local function run()
  while true do
    local called, ok, message = pcall(step)
    if not called then
      if tostring(ok):find("interrupted", 1, true) then error(ok, 0) end
      message, ok = tostring(ok), false
    end
    log(ok, message)
    if redstone then
      local written, reason = pcall(redstone.setOutput, cfg.redstoneSide, ok and 0 or 15)
      if not written then log(false, "Redstone output: " .. tostring(reason)) end
    end
    local deadline = computer.uptime() + cfg.interval
    while computer.uptime() < deadline do
      local _, _, _, code = event.pull(math.max(0, deadline - computer.uptime()), "key_down")
      if code == 16 then return end -- Q
    end
  end
end

local ok, reason = pcall(run)
if redstone then pcall(redstone.setOutput, cfg.redstoneSide, 0) end
if not ok then log(false, tostring(reason)) end
if active or ambiguous then log(false, "A craft may still be running; check the mainnet CPU before restarting") end
