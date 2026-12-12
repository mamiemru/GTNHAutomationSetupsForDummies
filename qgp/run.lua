-- Install this directory as /home/qgp, or change only this local search path.
package.path = "/home/qgp/?.lua;" .. package.path
local args = {...}
assert(args[1] == "plasma" or args[1] == "exotic" or args[1] == "coordinator",
  "usage: run.lua plasma|exotic|coordinator /absolute/config.lua --check|--status|--arm")
assert(type(args[2]) == "string" and args[2]:sub(1, 1) == "/", "absolute local config path required")
assert(args[3] == nil or args[3] == "--check" or args[3] == "--status" or args[3] == "--arm", "only --check/--status/--arm supported; no destructive reset")
local c = assert(loadfile(args[2]))()
assert(type(c) == "table" and c.configured == true, "configure local addresses/catalog/endpoints, then configured=true")
local core, component = require("core"), require("component")
local event, computer, codec = require("event"), require("computer"), require("serialization")
local journal, protocol = require("journal"), require("protocol")
local hardware, worker, modem, j
local paused, pauseListener = false, nil

local function isPause(ev)
  if ev[1] ~= "modem_message" or ev[2] ~= c.modem or ev[3] ~= c.coordinator or ev[4] ~= c.port then return false end
  if type(ev[6]) ~= "string" or #ev[6] > 24000 then return false end
  local ok, r = pcall(codec.unserialize, ev[6])
  return ok and type(r) == "table" and r.v == 1 and r.op == "pause" and type(r.id) == "string"
end

local function guard()
  -- Local listener never throws (OC event callbacks can swallow exceptions).
  -- Polling yields before transfers/enable, then the main flow fails closed.
  event.pull(0)
  assert(not paused, "authenticated coordinator pause; reconcile in-flight job")
end

local function stop(cleanup)
  if c.role == "coordinator" and modem and args[3] == "--arm" then
    local raw = codec.serialize({v = 1, id = "safety-pause", op = "pause"})
    pcall(modem.send, c.plasma, c.port, raw)
    for _, e in ipairs(c.exotics or {}) do pcall(modem.send, e.address, c.port, raw) end
  end
  if hardware then
    local ok, err = pcall(hardware.disable)
    if not ok then io.stderr:write("CANNOT CONFIRM CONTROLLER DISABLED: " .. tostring(err) .. "\n") end
  end
  if cleanup and worker then
    local ok, err = pcall(worker.cleanup)
    if not ok then io.stderr:write("CANNOT CLEAR ALL ME EXPORT CONFIGS: " .. tostring(err) .. "\n") end
  end
  if pauseListener then event.ignore("modem_message", pauseListener) end
end
local function main()
  assert(c.role == args[1], "config role mismatch")
  if args[3] == "--status" then
    local disk = journal.disk()
    if not disk.exists(c.journal) then print("NO JOURNAL (not commissioned)"); return end
    local s = assert(codec.unserialize(disk.read(c.journal)), "corrupt journal")
    print("phase=" .. tostring(s.phase) .. " job=" .. tostring(s.job) .. " round=" .. tostring(s.round))
    print("action=" .. tostring(s.action) .. " error=" .. tostring(s.error))
    print("temp=" .. tostring(disk.exists(c.journal .. ".tmp")) .. " completed=" .. tostring(s.completed))
    for id, m in pairs(s.modules or {}) do
      local supplied = 0
      for _ in pairs(m.supplied or {}) do supplied = supplied + 1 end
      print("module=" .. id .. " round=" .. tostring(m.round) .. " operation=" .. tostring(m.operation)
        .. " supplied=" .. supplied .. "/" .. #(m.doses or {}))
    end
    for id, ticket in pairs(s.outstanding or {}) do
      print("rpc=" .. id .. " address=" .. tostring(ticket.address) .. " reply=" .. tostring(ticket.done == true))
    end
    return
  end
  local function configured(value)
    if type(value) == "string" then assert(not value:find("REPLACE", 1, true), "unfilled local config placeholder") end
    if type(value) == "table" then for key, v in pairs(value) do configured(key); configured(v) end end
  end
  configured(c)
  core.validateCatalog(c.catalog)
  core.integer(c.port, 1, 65535, "modem port")
  assert(type(c.journal) == "string" and c.journal:sub(1, 1) == "/", "absolute local journal required")
  core.integer(c.maxRecords, 1, 100000, "recent response cache limit")
  modem = component.proxy(c.modem)
  assert(modem.address == c.modem and modem.type == "modem", "full modem address required")
  if c.role ~= "exotic" then
    core.integer(c.maxOutput, 1, 2147483647, "batch output limit")
    core.integer(c.maxRecipes, 1, 2147483647, "batch recipe limit")
    core.integer(c.maxDustInput, 1, 64, "single bus slot dust limit")
  end
  if c.role == "plasma" then core.integer(c.itemChunk, 1, 64, "item chunk") end
  if c.role == "coordinator" then
    assert(type(c.id) == "string" and c.id:match("^[%w_%-]+$"), "configure stable coordinator id")
    core.integer(c.rpcTimeout, 1, 86400, "RPC timeout")
    assert(type(c.plasma) == "string" and #c.plasma > 8 and #c.exotics > 0, "configure workers")
    local addresses, ids = {[c.plasma] = true}, {}
    for _, e in ipairs(c.exotics) do
      assert(type(e.address) == "string" and #e.address > 8 and type(e.id) == "string", "invalid exotic worker")
      assert(not addresses[e.address] and not ids[e.id], "duplicate worker address/id")
      addresses[e.address], ids[e.id] = true, true
    end
  end
  if c.role ~= "coordinator" then
    assert(type(c.coordinator) == "string" and #c.coordinator > 8, "configure coordinator modem address")
    core.integer(c.timeout, 1, 86400, "hardware timeout")
    pauseListener = function(...)
      if isPause({...}) then paused = true end
    end
    event.listen("modem_message", pauseListener)
    hardware = require("hardware").new(c, {component = component, computer = computer, event = event, guard = guard})
    -- Disable even before reading a possibly corrupt/nonidle journal.
    hardware.disable()
  end
  if hardware then
    -- Both --check and --arm start empty. A preinstalled generated demand is
    -- deliberately refused: reconcile it offline, do not erase it here.
    worker = require("worker_" .. c.role).new(c, hardware, {state = {}})
    worker.check()
    if c.role == "exotic" then
      print("QGP readback checked only: physical QGP lock/filter, physical separation and GUI Pex are NOT certified. Operator MUST verify them.")
    end
  end
  if args[3] == "--check" then
    local fs = require("filesystem")
    assert(not fs.exists(c.journal .. ".tmp"), "unresolved journal temp; offline reconciliation required")
    if fs.exists(c.journal) then
      local s = codec.unserialize(journal.disk().read(c.journal))
      assert(type(s) == "table" and s.version == 1 and s.phase == "idle", "journal nonidle; cannot start after reboot")
    end
    print("CHECK OK: " .. (hardware and "local controller disabled/idle; " or "local coordinator config only; ") .. "no transfer. Not an end-to-end certification.")
    return
  end
  assert(args[3] == "--arm", "local checks passed; explicit --arm required at EVERY launch after operator crash reconciliation, even if journal idle/missing")
  j = journal.open(c.journal, journal.disk(), codec, true)
  j.state.phase = "session"
  j.save()
  if c.role ~= "coordinator" then
    j.state.round = j.state.round or 1
    worker = require("worker_" .. c.role).new(c, hardware, j)
  end
  assert(modem.open(c.port) or modem.isOpen(c.port), "cannot open modem port")
  print("READY " .. c.role .. " journal=" .. c.journal)
  if c.role == "coordinator" then
    local rpc = protocol.async(c, j, {modem = modem, event = event, computer = computer, codec = codec})
    require("coordinator").run(c, j, rpc)
  else
    local receive = protocol.receiver(j, codec, worker.execute, c.maxRecords)
    while true do
      local ev = {event.pull("modem_message")}
      assert(not paused, "authenticated coordinator pause; reconcile in-flight job")
      if ev[2] == modem.address and ev[3] == c.coordinator and ev[4] == c.port then
        local raw = ev[6]
        if type(raw) == "string" then
          local success, reply = pcall(receive, raw)
          if not success then
            stop(true)
            j.state.phase, j.state.error = "quarantine", tostring(reply)
            pcall(j.save)
            local decoded, request = pcall(codec.unserialize, raw)
            if decoded and type(request) == "table" and type(request.id) == "string" then
              pcall(modem.send, c.coordinator, c.port,
                codec.serialize({v = 1, id = request.id, ok = false, error = tostring(reply)}))
            end
            error(reply, 0)
          end
          assert(modem.send(c.coordinator, c.port, reply), "reply send failed; result persisted, no job replay")
          print("STATUS " .. j.state.phase .. " job=" .. tostring(j.state.job))
        end
      end
    end
  end
end

local ok, err = xpcall(main, function(e) return tostring(e) end)
stop(not ok)
if not ok then
  if j then
    j.state.phase, j.state.error = "quarantine", err
    pcall(j.save)
  end
  io.stderr:write("QUARANTINE: " .. err .. "\nDisabled is not cancellation of an active recipe. Reconcile journals, inputs, outputs, archives and network stock locally; no automatic recovery.\n")
  error(err, 0)
end
