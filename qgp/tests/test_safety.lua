return function(T)
  local journal, protocol = require("journal"), require("protocol")
  T.test("ordered journal writes and nonidle reboot refusal", function()
    local disk, files = T.disk()
    local j = journal.open("j", disk, T.codec, true)
    j.state.phase = "ready"; j.save()
    T.eq(T.codec.unserialize(files.j).phase, "ready")
    T.fails(function() journal.open("j", disk, T.codec, true) end, "nonidle")
    files["j.tmp"] = "crash evidence"
    T.fails(function() j.save() end, "preserve evidence")
    T.eq(files["j.tmp"], "crash evidence")
    T.fails(function() journal.open("j", disk, T.codec, true) end, "temp")
    files["j.tmp"], files.j = nil, "not Lua"
    T.fails(function() journal.open("j", disk, T.codec, true) end, "corrupt")
  end)
  T.test("persist accepted BEFORE action, persist result BEFORE reply, replay no action", function()
    local disk, files = T.disk()
    local j, calls = journal.open("j", disk, T.codec, true), 0
    local receive = protocol.receiver(j, T.codec, function()
      local durable = T.codec.unserialize(files.j)
      T.eq(durable.phase, "accepted"); assert(durable.results["test:1"])
      T.eq(durable.highwater.test, 1)
      calls = calls + 1
      return {produced = 42}, "idle"
    end, 10)
    local raw = T.codec.serialize({v = 1, id = "test:1", op = "produce"})
    local reply = receive(raw)
    T.eq(T.codec.unserialize(files.j).results["test:1"].reply, reply)
    T.eq(receive(raw), reply); T.eq(calls, 1)
    local reopened = journal.open("j", disk, T.codec, true)
    T.eq(protocol.receiver(reopened, T.codec, function() error("must not execute") end, 10)(raw), reply)
    T.fails(function() receive(T.codec.serialize({v = 1, id = "test:1", op = "different"})) end, "reused")
  end)
  T.test("unfinished duplicate is never evicted and blocks new actions", function()
    local disk = T.disk()
    local j = journal.open("j", disk, T.codec, true)
    local calls = 0
    local receive = protocol.receiver(j, T.codec, function() calls = calls + 1; error("power lost") end, 1)
    local raw = T.codec.serialize({v = 1, id = "test:1", op = "produce"})
    T.fails(function() receive(raw) end, "power lost")
    T.fails(function() receive(raw) end, "unfinished")
    T.fails(function() receive(T.codec.serialize({v = 1, id = "test:2", op = "produce"})) end, "unfinished")
    T.eq(j.state.highwater.test, 1); assert(j.state.results["test:1"])
    T.eq(calls, 1)
  end)
  T.test("bounded replay cache accepts more than three lifetimes without reexecution", function()
    for _, limit in ipairs({1, 64}) do
      local disk, files = T.disk()
      local j, calls = journal.open("j", disk, T.codec, true), 0
      local receive = protocol.receiver(j, T.codec, function()
        calls = calls + 1
        return {count = calls}, "idle"
      end, limit)
      local function raw(n) return T.codec.serialize({v = 1, id = "stable:" .. n, op = "produce"}) end
      for i = 1, 3 * limit + 1 do
        local reply = receive(raw(i))
        T.eq(receive(raw(i)), reply); T.eq(calls, i)
        local count = 0
        for _, record in pairs(j.state.results) do count = count + 1; assert(record.reply) end
        T.eq(count, math.min(i, limit))
        T.eq(T.codec.unserialize(files.j).highwater.stable, i)
      end
      T.eq(j.state.results["stable:1"], nil)
      T.fails(function() receive(raw(1)) end, "old/evicted")
      T.eq(calls, 3 * limit + 1)
      -- Restart keeps replay protection, not just the recent duplicate cache.
      local reopened = journal.open("j", disk, T.codec, true)
      local again = protocol.receiver(reopened, T.codec, function() error("must not execute") end, limit)
      T.fails(function() again(raw(1)) end, "old/evicted")
      T.eq(T.codec.unserialize(again(raw(3 * limit + 1))).value.count, calls)
    end
  end)
  T.test("reordered unknown sequences and alternate prefixes cannot bypass highwater", function()
    local disk = T.disk()
    local j, calls = journal.open("j", disk, T.codec, true), 0
    local receive = protocol.receiver(j, T.codec, function() calls = calls + 1; return {}, "idle" end, 2)
    local function raw(id) return T.codec.serialize({v = 1, id = id, op = "produce"}) end
    receive(raw("stable:1")); receive(raw("stable:10"))
    T.fails(function() receive(raw("stable:9")) end, "reordered")
    T.fails(function() receive(raw("newprefix:11")) end, "prefix changed")
    for _, id in ipairs({"stable:01", "stable:0", "stable:-1", "stable:1e2", "stable:9007199254740992"}) do
      T.fails(function() receive(raw(id)) end)
    end
    T.eq(calls, 2); T.eq(j.state.highwater.stable, 10); T.eq(j.state.highwater.newprefix, nil)
    receive(raw("stable:11")); T.eq(calls, 3)
  end)
  T.test("existing unbounded journals recover highwater before first cache eviction", function()
    local disk, files = T.disk()
    local j = journal.open("j", disk, T.codec, true)
    local function raw(n) return T.codec.serialize({v = 1, id = "stable:" .. n, op = "produce"}) end
    for _, n in ipairs({10, 30}) do j.state.results["stable:" .. n] = {raw = raw(n), reply = "old reply " .. n} end
    j.save()
    local receive = protocol.receiver(j, T.codec, function()
      T.eq(T.codec.unserialize(files.j).highwater.stable, 31)
      return {}, "idle"
    end, 1)
    T.eq(receive(raw(10)), "old reply 10")
    T.fails(function() receive(raw(20)) end, "reordered")
    receive(raw(31))
    T.eq(j.state.results["stable:10"], nil); T.eq(j.state.results["stable:30"], nil)
    assert(j.state.results["stable:31"].reply)
    T.eq(T.codec.unserialize(files.j).highwater.stable, 31)
  end)
  T.test("RPC authenticates source, port, local modem and job; no resend on timeout", function()
    local disk = T.disk()
    local j = journal.open("j", disk, T.codec, true)
    local tick, sends, queue = 0, 0, {}
    local modem = {address = "local"}
    function modem.send(address, port, raw)
      sends = sends + 1
      local r = T.codec.unserialize(raw)
      local good = T.codec.serialize({v = 1, id = r.id, ok = true, value = {ok = "yes"}})
      queue = {
        {"modem_message", "local", "attacker", port, 0, good},
        {"modem_message", "local", address, port + 1, 0, good},
        {"modem_message", "other_local", address, port, 0, good},
        {"modem_message", "local", address, port, 0, good}
      }
      return true
    end
    local deps = {modem = modem, codec = T.codec, computer = {uptime = function() return tick end}, event = {}}
    function deps.event.pull() tick = tick + 0.1; return table.unpack(table.remove(queue, 1) or {}) end
    local rpc = protocol.client({id = "c", port = 871, rpcTimeout = 2}, j, deps)
    T.eq(rpc("worker", "sample", {}).ok, "yes"); T.eq(sends, 1)
    function modem.send() sends = sends + 1; return true end
    T.fails(function() rpc("worker", "sample", {}) end, "DO NOT")
    T.eq(sends, 2); assert(j.state.outstanding)
  end)
  T.test("real hardware helper: next-tick controller and zero-based transfer API", function()
    local tick, allowed, pending = 0, true, nil
    local address, controller = "transposer-full-uuid", "controller-full-uuid"
    local partial = false
    local tp = {address = address}
    function tp.getFluidInTank(side) T.eq(side, 0); return {{amount = 500, capacity = 1000, name = "f"}} end
    function tp.transferFluid(src, dst, n, tank)
      T.eq(src, 0); T.eq(dst, 1); T.eq(tank, 0)
      return true, partial and n - 1 or n
    end
    local machine = {address = controller}
    function machine.setWorkAllowed(v) pending = v end
    function machine.isWorkAllowed() return allowed end
    function machine.isMachineActive() return false end
    function machine.hasWork() return false end
    function machine.getWorkMaxProgress() return 0 end
    local proxies = {[address] = tp, [controller] = machine}
    local h = require("hardware").new({controller = controller, timeout = 2}, {
      component = {proxy = function(a) return proxies[a] end},
      computer = {uptime = function() return tick end},
      event = {pull = function() tick = tick + 0.1; if pending ~= nil then allowed, pending = pending, nil end end}
    })
    h.idle(); T.eq(allowed, false); assert(tick > 0)
    T.eq(h.fluid({tp = address, side = 0, tank = 0}).amount, 500)
    h.moveFluid({tp = address, side = 0, tank = 0}, {tp = address, side = 1, tank = 3}, 500)
    partial = true
    T.fails(function() h.moveFluid({tp = address, side = 0, tank = 0}, {tp = address, side = 1}, 500) end, "partial")
  end)
  T.test("fluid table configuration, 16k chunks, independent destination read index", function()
    local address, iface = "transposer-full-uuid", "interface-full-uuid"
    local configured, clears, moves, checkpoints = nil, 0, {}, 0
    local dst = {amount = 0, capacity = 64000}
    local tp, me = {address = address}, {address = iface}
    function me.setFluidInterfaceConfiguration(slot, value)
      T.eq(slot, 3)
      if value then
        T.eq(type(value), "table"); T.eq(value.name, "p"); T.eq(value.amount, 1); T.eq(value.size, 1)
        configured = value.name
      else clears = clears + 1 end
    end
    function tp.getFluidInTank(side)
      if side == 0 then return {{name = configured, amount = 16000, capacity = 16000}} end
      return {{amount = 0, capacity = 64000}, {amount = 0, capacity = 64000}, dst}
    end
    function tp.transferFluid(src, dest, n, tank)
      T.eq(src, 0); T.eq(dest, 1); T.eq(tank, 0)
      T.eq(checkpoints, #moves + 1)
      moves[#moves + 1] = n; dst.name, dst.amount = configured, dst.amount + n
      return true, n
    end
    local h = require("hardware").new({timeout = 1}, {
      component = {proxy = function(a) return a == address and tp or me end},
      computer = {uptime = function() return 0 end}, event = {pull = function() error("unexpected wait") end}
    })
    h.feedFluid({tp = address, side = 0, tank = 0, interface = iface, interfaceSlot = 3},
      {tp = address, side = 1, tank = 2}, "p", 17000, function() checkpoints = checkpoints + 1 end)
    T.eq(#moves, 2); T.eq(moves[1], 16000); T.eq(moves[2], 1000); T.eq(dst.amount, 17000); T.eq(clears, 1)
  end)
  T.test("every journal launch requires operator arm even if idle or missing", function()
    local disk, files = T.disk()
    T.fails(function() journal.open("j", disk, T.codec) end, "%-%-arm")
    T.eq(files.j, nil)
    journal.open("j", disk, T.codec, true)
    local old = files.j
    T.fails(function() journal.open("j", disk, T.codec, false) end, "%-%-arm")
    T.eq(files.j, old)
    journal.open("j", disk, T.codec, true)
  end)
end
