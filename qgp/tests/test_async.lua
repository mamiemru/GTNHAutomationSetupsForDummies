return function(T)
  local protocol, journal = require("protocol"), require("journal")
  T.test("async wait retains out-of-order replies and forbids a second command to busy worker", function()
    local disk = T.disk()
    local j = journal.open("j", disk, T.codec, true)
    local now, sent, queue = 0, {}, {}
    local modem = {address = "local"}
    function modem.send(address, port, raw)
      sent[#sent + 1] = {address = address, request = T.codec.unserialize(raw)}
      return true
    end
    local send = modem.send
    modem.send = setmetatable({}, {__call = function(_, ...) return send(...) end})
    local api = protocol.async({id = "c", port = 871, rpcTimeout = 2}, j, {
      modem = modem, codec = T.codec, computer = {uptime = function() return now end},
      event = {pull = function() now = now + 0.1; return table.unpack(table.remove(queue, 1) or {}) end}
    })
    local a, b = api.begin("a", "sample", {}), api.begin("b", "sample", {})
    T.eq(a.id, "c:1"); T.eq(b.id, "c:2")
    T.fails(function() api.begin("a", "sample", {}) end, "busy")
    T.eq(#sent, 2)
    local function reply(address, id, value)
      return {"modem_message", "local", address, 871, 0,
        T.codec.serialize({v = 1, id = id, ok = true, value = value})}
    end
    queue = {reply("attacker", a.id, "spoof"), reply("b", b.id, "B"), reply("a", a.id, "A")}
    T.eq(api.wait(a), "A"); T.eq(b.done, true); T.eq(api.wait(b), "B")
    T.eq(next(j.state.outstanding), nil)
    queue = {reply("b", b.id, "old duplicate")}
    api.poll(0)
    local c = api.begin("a", "sample", {})
    T.fails(function() api.wait(c) end, "DO NOT")
    T.eq(#sent, 3); assert(j.state.outstanding[c.id])
  end)

  T.test("coordinator integration overlaps plasma with two exotic deliveries without duplicate demands", function()
    local c = {id = "integration", port = 871, rpcTimeout = 100,
      plasma = "plasma", exotics = {{id = "a", address = "exotic-a"}, {id = "b", address = "exotic-b"}},
      maxOutput = 64000, maxRecipes = 126, maxDustInput = 64,
      catalog = {plasmas = {}, dustItems = {}, dustOres = {}, fluids = {}}}
    local samples = {}
    for _, id in ipairs({"a", "b"}) do
      samples[id] = {}
      for i = 1, 7 do
        local name, p = id .. i, "plasma." .. id .. i
        c.catalog.plasmas[p], c.catalog.dustItems[name .. "@0"] = true, p
        samples[id][i] = {kind = "dust", name = name, damage = 0, size = id == "a" and 1 or 2}
      end
    end
    local now, queue, stock, workers, starts = 0, {}, {}, {}, {}
    local overlap, deliveriesOverlap, seenACompletion, seenBCompletion = false, false, false, false
    local disk = T.disk()
    local j = journal.open("coordinator", disk, T.codec, true)
    local function worker(address, id)
      local wd = T.disk()
      local wj = journal.open("worker", wd, T.codec, true)
      local w = {round = 1, busy = false}
      w.receive = protocol.receiver(wj, T.codec, function(op, payload)
        if address == "plasma" then
          T.eq(op, "produce")
          for _, ref in ipairs(j.state.batch.refs) do
            local m = j.state.modules[ref.id]
            assert(not m.pending and m.reserved[ref.index] and not m.supplied[ref.index])
          end
          if workers["exotic-a"].busy or workers["exotic-b"].busy then
            -- Only delivery overlap counts, not initial sampling.
            if workers["exotic-a"].operation == "deliver" or workers["exotic-b"].operation == "deliver" then overlap = true end
          end
          w.delay = 0.05
          w.finish = function() stock[payload.plasma] = (stock[payload.plasma] or 0) + payload.output end
          return {produced = payload.output, plasma = payload.plasma}, "idle"
        end
        if op == "sample" then
          T.eq(w.round, 1); w.delay = id == "a" and 1 or 0.5
          return {samples = samples[id]}, "await_delivery"
        end
        T.eq(op, "deliver"); T.eq(payload.round, w.round)
        for i, d in ipairs(require("core").demands(samples[id], c.catalog)) do
          assert(j.state.modules[id].supplied[i] and not j.state.modules[id].reserved[i])
          T.eq(stock[d.plasma], d.output)
          stock[d.plasma] = stock[d.plasma] - d.output
        end
        local other = workers[id == "a" and "exotic-b" or "exotic-a"]
        if other.busy and other.operation == "deliver" then deliveriesOverlap = true end
        w.round = w.round + 1
        w.delay = id == "a" and 20 or 10
        w.finish = function()
          if id == "a" then seenACompletion = true else seenBCompletion = true end
        end
        return {samples = samples[id], completed = true}, "await_delivery"
      end, 100)
      workers[address] = w
    end
    worker("plasma"); worker("exotic-a", "a"); worker("exotic-b", "b")
    local modem = {address = "coordinator"}
    function modem.send(address, port, raw)
      local w, request = workers[address], T.codec.unserialize(raw)
      assert(not w.busy, "second operation sent to busy worker")
      w.busy, w.operation, w.finish = true, request.op, nil
      starts[#starts + 1] = {address = address, op = request.op, time = now}
      local response = w.receive(raw)
      queue[#queue + 1] = {time = now + w.delay, address = address, raw = response, finish = w.finish}
      return true
    end
    local deps = {modem = modem, codec = T.codec, computer = {uptime = function() return now end}, event = {}}
    function deps.event.pull(delay)
      if j.state.modules.a.round >= 2 and j.state.modules.b.round >= 2 then error("integration finished") end
      table.sort(queue, function(a, b) return a.time < b.time end)
      if queue[1] and queue[1].time <= now + delay then
        local e = table.remove(queue, 1)
        now = e.time; workers[e.address].busy = false
        if e.finish then e.finish() end
        return "modem_message", "coordinator", e.address, 871, 0, e.raw
      end
      now = now + delay
    end
    local api = protocol.async(c, j, deps)
    T.fails(function() require("coordinator").run(c, j, api) end, "integration finished")
    assert(overlap, "plasma never started while an exotic delivery/craft was pending")
    assert(deliveriesOverlap, "independent exotic deliveries did not overlap")
    assert(seenACompletion and seenBCompletion, "a worker reply was discarded")
    assert(j.state.completed >= 2)
    -- Both initial sample jobs were sent before any event was polled.
    T.eq(starts[1].op, "sample"); T.eq(starts[2].op, "sample")
    T.eq(starts[1].time, 0); T.eq(starts[2].time, 0)
  end)
  T.test("coordinator keeps heavy older round ahead of a newly completed easy round", function()
    local c = {plasma = "plasma", exotics = {{id = "heavy", address = "heavy"}, {id = "easy", address = "easy"}},
      maxOutput = 64000, maxRecipes = 126, maxDustInput = 64, catalog = T.copy(T.catalog)}
    local samples = {}
    for _, id in ipairs({"heavy", "easy"}) do
      samples[id] = {}
      for i = 1, 7 do
        local name = id .. i
        c.catalog.dustItems[name .. "@0"] = "p"
        samples[id][i] = {kind = "dust", name = name, damage = 0, size = id == "heavy" and 6 or 1}
      end
    end
    local j, active, heavyStarts, starts = {state = {}, save = function() end}, nil, 0, 0
    local rpc = {}
    function rpc.begin(address, op, payload)
      if op == "sample" then return {done = true, value = {samples = samples[address]}} end
      if op == "deliver" then
        T.eq(address, "easy"); T.eq(payload.round, 1)
        return {done = true, value = {samples = samples.easy, completed = true}}
      end
      T.eq(address, "plasma"); T.eq(op, "produce")
      starts = starts + 1; assert(starts <= 9, "planner failed to service older heavy round")
      if payload.name:match("^heavy") then heavyStarts = heavyStarts + 1 end
      if j.state.modules.easy.round == 2 then
        T.eq(j.state.modules.heavy.round, 1)
        assert(payload.name:match("^heavy"), "fresh easy draw bypassed older heavy round")
        T.eq(heavyStarts, 2)
        error("fairness proven")
      end
      active = {done = false, value = {plasma = payload.plasma, produced = payload.output}}
      return active
    end
    function rpc.take(ticket) assert(ticket.done); return ticket.value end
    function rpc.poll() if active then active.done = true; active = nil end end
    T.fails(function() require("coordinator").run(c, j, rpc) end, "fairness proven")
    T.eq(heavyStarts, 2); T.eq(starts, 9)
  end)
end
