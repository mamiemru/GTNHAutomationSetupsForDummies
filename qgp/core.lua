local M = {}

function M.integer(v, lo, hi, what)
  assert(type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi,
    (what or "integer") .. " out of range")
  return v
end

function M.itemKey(s)
  assert(type(s.name) == "string" and type(s.damage) == "number", "invalid item identity")
  return s.name .. "@" .. s.damage
end

function M.validateCatalog(c)
  assert(type(c) == "table" and type(c.dustItems) == "table" and type(c.dustOres) == "table"
    and type(c.fluids) == "table", "missing catalog map")
  assert(type(c.plasmas) == "table" and next(c.plasmas), "configure plasma whitelist")
  for name, allowed in pairs(c.plasmas) do
    assert(type(name) == "string" and #name > 0 and allowed == true, "invalid plasma whitelist")
  end
  for _, map in ipairs({c.dustItems, c.dustOres, c.fluids}) do
    assert(type(map) == "table", "missing catalog map")
    for key, plasma in pairs(map) do
      assert(type(key) == "string" and c.plasmas[plasma] == true, "catalog entry outside plasma whitelist")
    end
  end
  for ore in pairs(c.dustOres) do
    assert(ore:match("^dust[A-Z][A-Za-z0-9]*$") and not ore:match("^dustTiny")
      and not ore:match("^dustSmall") and not ore:match("^dustImpure")
      and not ore:match("^dustPure"), "only explicit normal dust ores accepted")
  end
end

function M.dose(sample, catalog)
  local plasma, input, output, recipes
  if sample.kind == "dust" then
    M.integer(sample.size, 1, 6, "dust sample size")
    local explicit = catalog.dustItems[M.itemKey(sample)]
    for key, value in pairs(sample.oreNames or {}) do
      local ore = type(key) == "string" and value == true and key or value
      assert(type(ore) == "string", "invalid oreNames readback")
      assert(not ore:match("^dustTiny") and not ore:match("^dustSmall")
        and not ore:match("^dustPure") and not ore:match("^dustImpure"), "not a normal dust")
      local p = catalog.dustOres[ore]
      if p then
        assert(not plasma or plasma == p, "ambiguous dust ore mapping")
        plasma = p
      end
    end
    assert(not plasma or not explicit or plasma == explicit, "item override conflicts with observed ore mapping")
    plasma = plasma or explicit
    input, output, recipes = 9 * sample.size, 1296 * sample.size, 9 * sample.size
  elseif sample.kind == "fluid" then
    M.integer(sample.amount, 1, 63, "fluid sample amount")
    plasma = catalog.fluids[sample.name]
    input, output, recipes = 1000 * sample.amount, 1000 * sample.amount, 2 * sample.amount
  else
    error("unknown sample kind")
  end
  assert(plasma and catalog.plasmas[plasma], "unknown material; configure explicit catalog mapping")
  return {kind = sample.kind, name = sample.name, damage = sample.damage, oreNames = sample.oreNames,
    plasma = plasma, input = input, output = output, recipes = recipes}
end

function M.demands(samples, catalog)
  assert(#samples == 7, "exactly seven identities required")
  local out, dust, seen = {}, 0, {}
  for i, s in ipairs(samples) do
    local key = s.kind .. ":" .. (s.kind == "dust" and M.itemKey(s) or s.name)
    assert(not seen[key], "duplicate sample identity")
    seen[key] = true
    out[i] = M.dose(s, catalog)
    if s.kind == "dust" then dust = dust + 1 end
  end
  assert(dust >= 1, "at least one dust identity required")
  return out
end

function M.same(a, b)
  return a.kind == b.kind and a.name == b.name and a.damage == b.damage and a.plasma == b.plasma
end

-- Oldest round first, then remaining plasma volume, then stable ID. A module
-- with a fresh easy draw cannot starve an eligible module on an older round.
-- Busy modules are excluded by the coordinator; this is not a global barrier.
function M.choose(modules)
  local best, score, oldest
  for id, m in pairs(modules) do
    if m.doses then
      local total = 0
      for _, d in ipairs(m.doses) do total = total + d.output end
      local round = M.integer(m.round or 1, 1, 9007199254740991, "module round")
      if not oldest or round < oldest or (round == oldest
        and (total < score or (total == score and id < best))) then
        best, score, oldest = id, total, round
      end
    end
  end
  return best
end

-- Copies may be coalesced only with exactly the same recipe material.
function M.batch(doses, first, maxOutput, maxRecipes)
  local base, out, used = assert(doses[first]), nil, {}
  assert(base.output <= maxOutput and base.recipes <= maxRecipes, "single dose exceeds configured plasma batch limits")
  out = {kind = base.kind, name = base.name, damage = base.damage, oreNames = base.oreNames,
    plasma = base.plasma, input = 0, output = 0, recipes = 0}
  for i = first, #doses do
    local d = doses[i]
    if M.same(base, d) and out.output + d.output <= maxOutput
      and out.recipes + d.recipes <= maxRecipes then
      out.input, out.output, out.recipes = out.input + d.input, out.output + d.output, out.recipes + d.recipes
      used[#used + 1] = i
    end
  end
  assert(#used > 0, "single dose exceeds configured plasma batch limits")
  return out, used
end

return M
