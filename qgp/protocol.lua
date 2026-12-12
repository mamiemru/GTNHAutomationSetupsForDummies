local M = {}
local core = require("core")

local function identity(id)
  assert(type(id) == "string" and #id <= 100, "invalid job ID")
  local prefix, digits = id:match("^([%w_%-]+):([1-9]%d*)$")
  local sequence = digits and tonumber(digits)
  core.integer(sequence, 1, 9007199254740991, "job sequence")
  return prefix, sequence
end

function M.receiver(j, codec, execute, limit)
  core.integer(limit, 1, 100000, "response cache limit")
  j.state.highwater = j.state.highwater or {}
  assert(type(j.state.highwater) == "table", "invalid replay highwater")
  local senderPrefix
  -- One authenticated coordinator per worker journal. Pin its stable prefix so
  -- changing prefixes cannot bypass replay checks or grow highwater forever.
  for prefix, sequence in pairs(j.state.highwater) do
    assert(type(prefix) == "string" and prefix:match("^[%w_%-]+$") and not senderPrefix, "coordinator prefix changed; reconcile offline")
    core.integer(sequence, 1, 9007199254740991, "stored highwater")
    senderPrefix = prefix
  end
  -- Previously written journals kept every result. Recover their highwater
  -- BEFORE any eviction; never discard their replay protection during upgrade.
  for id in pairs(j.state.results) do
    local prefix, sequence = identity(id)
    assert(not senderPrefix or prefix == senderPrefix, "coordinator prefix changed; reconcile offline")
    senderPrefix = prefix
    j.state.highwater[prefix] = math.max(j.state.highwater[prefix] or 0, sequence)
  end
  return function(raw)
    assert(type(raw) == "string" and #raw <= 24000, "invalid command size")
    local request = codec.unserialize(raw)
    assert(type(request) == "table" and request.v == 1 and type(request.id) == "string"
      and type(request.op) == "string", "invalid request")
    local prefix, sequence = identity(request.id)
    assert(not senderPrefix or prefix == senderPrefix, "coordinator prefix changed; reconcile offline")
    local old = j.state.results[request.id]
    if old then
      assert(old.raw == raw, "job ID reused with different request: quarantine")
      assert(old.reply, "duplicate unfinished job: quarantine; never replay")
      return old.reply
    end
    assert(sequence > (j.state.highwater[prefix] or 0), "old/evicted or reordered job sequence: quarantine; never replay")
    local completed = {}
    for id, record in pairs(j.state.results) do
      assert(record.reply, "unfinished job exists: quarantine; never evict or continue")
      local _, n = identity(id)
      completed[#completed + 1] = {id = id, sequence = n}
    end
    table.sort(completed, function(a, b) return a.sequence < b.sequence end)
    for i = 1, #completed - limit + 1 do j.state.results[completed[i].id] = nil end
    senderPrefix, j.state.highwater[prefix] = prefix, sequence
    j.state.results[request.id] = {raw = raw}
    j.state.phase, j.state.job = "accepted", request.id
    j.save()
    local value, phase = execute(request.op, request.payload)
    local reply = codec.serialize({v = 1, id = request.id, ok = true, value = value})
    assert(#reply <= 24000, "response too large")
    j.state.phase = phase
    j.state.results[request.id].reply = reply
    j.save()
    return reply
  end
end

-- One outstanding command per address. Every response is routed by address AND
-- ID, even when waiting for a different worker. No automatic retransmission.
function M.async(c, j, deps)
  local api, pending, busy = {}, {}, {}
  assert(not j.state.outstanding or not next(j.state.outstanding), "unresolved RPCs: quarantine; never replace the client")
  j.state.outstanding = {}
  function api.begin(address, op, payload)
    assert(not busy[address], "worker busy: " .. address)
    core.integer(j.state.sequence or 0, 0, 9007199254740990, "coordinator sequence (exhausted or invalid)")
    j.state.sequence = (j.state.sequence or 0) + 1
    local id = c.id .. ":" .. string.format("%d", j.state.sequence)
    local raw = deps.codec.serialize({v = 1, id = id, op = op, payload = payload})
    assert(#raw <= 24000, "command too large")
    local ticket = {address = address, id = id, raw = raw, deadline = deps.computer.uptime() + c.rpcTimeout}
    pending[id], busy[address], j.state.outstanding[id] = ticket, ticket, ticket
    j.state.phase = "request"
    j.save()
    assert(deps.modem.send(address, c.port, raw), "modem send failed; request remains ambiguous")
    return ticket
  end
  function api.poll(timeout)
    local now, delay = deps.computer.uptime(), timeout or 0
    for id, ticket in pairs(pending) do
      if not ticket.done then
        assert(now < ticket.deadline, "RPC timeout for " .. id .. ": quarantine; DO NOT submit a new ID")
        delay = math.min(delay, ticket.deadline - now)
      end
    end
    local ev = {deps.event.pull(delay, "modem_message")}
    if ev[1] and ev[2] == deps.modem.address and ev[4] == c.port
      and type(ev[6]) == "string" and #ev[6] <= 24000 then
      local ok, r = pcall(deps.codec.unserialize, ev[6])
      if ok and type(r) == "table" and r.v == 1 then
        local ticket = pending[r.id]
        if ticket and ticket.address == ev[3] and not ticket.done then
          assert(r.ok == true, "worker quarantined: " .. tostring(r.error))
          ticket.done, ticket.value = true, r.value
          j.save()
        end
      end
    end
  end
  function api.take(ticket)
    assert(ticket.done and pending[ticket.id] == ticket, "response not ready/already consumed")
    pending[ticket.id], busy[ticket.address], j.state.outstanding[ticket.id] = nil, nil, nil
    j.state.phase = "planning"
    j.save()
    return ticket.value
  end
  function api.wait(ticket)
    while not ticket.done do api.poll(0.5) end
    return api.take(ticket)
  end
  return api
end

function M.client(c, j, deps)
  local api = M.async(c, j, deps)
  return function(address, op, payload) return api.wait(api.begin(address, op, payload)) end
end

return M
