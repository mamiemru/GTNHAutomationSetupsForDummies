local core = require("core")
local M = {}

function M.run(c, j, rpc)
  local modules, ids, plasma = {}, {}, nil
  j.state.modules = modules
  local function persist() j.state.phase = "planning"; j.save() end
  for _, e in ipairs(c.exotics) do
    local m = {address = e.address, round = 1, operation = "sample"}
    modules[e.id], ids[#ids + 1] = m, e.id
    persist()
    m.pending = rpc.begin(e.address, "sample", {})
  end
  table.sort(ids)
  while true do
    if plasma and plasma.ticket.done then
      local r = rpc.take(plasma.ticket)
      assert(r.plasma == plasma.dose.plasma and r.produced == plasma.dose.output, "wrong plasma acknowledgement")
      for _, ref in ipairs(plasma.refs) do
        local m = modules[ref.id]
        assert(not m.pending and m.reserved[ref.index] and not m.supplied[ref.index], "plasma reservation mismatch")
        m.supplied[ref.index], m.reserved[ref.index] = true, nil
      end
      plasma, j.state.batch = nil, nil
      persist()
    end
    for _, id in ipairs(ids) do
      local m = modules[id]
      if m.pending and m.pending.done then
        local r = rpc.take(m.pending)
        if m.operation == "deliver" then
          assert(r.completed == true, "missing next-seven completion proof")
          m.round = m.round + 1
          j.state.completed = (j.state.completed or 0) + 1
          print("completed " .. id .. " total=" .. j.state.completed .. "; next indices archived")
        end
        m.doses, m.supplied, m.reserved = core.demands(r.samples, c.catalog), {}, {}
        m.pending, m.operation = nil, nil
        persist()
      end
    end
    -- Dispatch each ready module independently, without waiting for its craft.
    local remaining = {}
    for _, id in ipairs(ids) do
      local m = modules[id]
      if m.doses and not m.pending then
        local doses = {}
        for i, d in ipairs(m.doses) do
          if not m.supplied[i] and not m.reserved[i] then doses[#doses + 1] = d end
        end
        if #doses == 0 and not next(m.reserved) then
          m.operation = "deliver"
          persist()
          m.pending = rpc.begin(m.address, "deliver", {round = m.round})
          persist()
        elseif #doses > 0 then remaining[id] = {doses = doses, round = m.round} end
      end
    end
    if not plasma then
      local selected = core.choose(remaining)
      if selected then
        local all, refs = {}, {}
        local function append(id)
          local m = modules[id]
          if not remaining[id] then return end
          for i, d in ipairs(m.doses) do
            if not m.supplied[i] and not m.reserved[i] then
              all[#all + 1], refs[#refs + 1] = d, {id = id, index = i}
            end
          end
        end
        append(selected)
        for _, id in ipairs(ids) do if id ~= selected then append(id) end end
        local limit = all[1].kind == "dust" and math.min(c.maxRecipes, c.maxDustInput) or c.maxRecipes
        local batch, used = core.batch(all, 1, c.maxOutput, limit)
        local reservations = {}
        for _, i in ipairs(used) do
          local ref = refs[i]
          modules[ref.id].reserved[ref.index] = true
          reservations[#reservations + 1] = ref
        end
        plasma = {dose = batch, refs = reservations}
        j.state.batch = plasma
        persist()
        plasma.ticket = rpc.begin(c.plasma, "produce", batch)
        persist()
      end
    end
    -- Routing retains replies from ALL workers, not only the plasma worker.
    rpc.poll(0.1)
  end
end

return M
