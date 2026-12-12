return function(T)
  local c = require("core")
  T.test("all dust and fluid dose bounds, no GUI parallel multiplier", function()
    c.validateCatalog(T.catalog)
    for n = 1, 6 do
      local d = c.dose({kind = "dust", name = "dust", damage = 0, size = n}, T.catalog)
      T.eq(d.input, 9 * n); T.eq(d.output, 1296 * n); T.eq(d.recipes, 9 * n)
    end
    for q = 1, 63 do
      local d = c.dose({kind = "fluid", name = "fluid", amount = q}, T.catalog)
      T.eq(d.input, 1000 * q); T.eq(d.output, 1000 * q); T.eq(d.recipes, 2 * q)
    end
    T.fails(function() c.dose({kind = "fluid", name = "fluid", amount = 64}, T.catalog) end)
    T.fails(function() c.dose({kind = "dust", name = "dust", damage = 0, size = 0}, T.catalog) end)
  end)
  T.test("normal dust ores, explicit overrides, unknown and labels rejected", function()
    T.eq(c.dose({kind = "dust", name = "new", damage = 0, size = 1, oreNames = {"dustIron"}}, T.catalog).plasma, "p")
    T.eq(c.dose({kind = "dust", name = "new", damage = 0, size = 1, oreNames = {dustIron = true}}, T.catalog).plasma, "p")
    T.fails(function() c.dose({kind = "dust", name = "new", damage = 0, size = 1, label = "Iron"}, T.catalog) end, "unknown")
    T.fails(function() c.dose({kind = "dust", name = "new", damage = 0, size = 1, oreNames = {"dustTinyIron"}}, T.catalog) end)
    local catalog = T.copy(T.catalog)
    catalog.dustOres.dustTinyIron = "p"
    T.fails(function() c.validateCatalog(catalog) end, "normal")
    catalog = T.copy(T.catalog); catalog.fluids.fluid = "not_whitelisted"
    T.fails(function() c.validateCatalog(catalog) end, "whitelist")
    catalog = T.copy(T.catalog); catalog.plasmas.other = true; catalog.dustOres.dustCopper = "other"
    T.fails(function() c.dose({kind = "dust", name = "dust", damage = 0, size = 1,
      oreNames = {"dustCopper"}}, catalog) end, "conflicts")
    T.fails(function() c.dose({kind = "dust", name = "dust", damage = 0, size = 1,
      oreNames = {"dustTinyIron"}}, catalog) end, "normal")
    T.fails(function() c.dose({kind = "dust", name = "new", damage = 0, size = 1,
      oreNames = {"dustIron", "dustCopper"}}, catalog) end, "ambiguous")
  end)
  T.test("seven unique identities with zero through six fluids", function()
    local catalog = T.copy(T.catalog)
    for i = 1, 7 do catalog.dustItems["dust" .. i .. "@0"] = "p"; catalog.fluids["fluid" .. i] = "p" end
    for fluids = 0, 6 do
      local samples = {}
      for i = 1, 7 do
        samples[i] = i <= fluids and {kind = "fluid", name = "fluid" .. i, amount = i}
          or {kind = "dust", name = "dust" .. i, damage = 0, size = 1}
      end
      T.eq(#c.demands(samples, catalog), 7)
      samples[7] = samples[1]
      T.fails(function() c.demands(samples, catalog) end, "duplicate")
    end
    local fluids = {}
    for i = 1, 7 do fluids[i] = {kind = "fluid", name = "fluid" .. i, amount = 1} end
    T.fails(function() c.demands(fluids, catalog) end, "dust")
  end)
  T.test("bounded exact-material coalescing and closest heuristic", function()
    local d = c.dose({kind = "dust", name = "dust", damage = 0, size = 1}, T.catalog)
    local f = c.dose({kind = "fluid", name = "fluid", amount = 1}, T.catalog)
    local b, used = c.batch({d, f, d, d}, 1, 3000, 18)
    T.eq(b.output, 2592); T.eq(b.input, 18); T.eq(#used, 2); T.eq(used[2], 3)
    T.fails(function() c.batch({d}, 1, 1295, 9) end, "limits")
    T.eq(c.choose({a = {doses = {d}}, b = {doses = {f}}}), "b")
    T.eq(c.choose({a = {doses = {}}, b = {doses = {f}}}), "a")
  end)
  T.test("older rounds precede easy new draws with deterministic nearest tie-breaks", function()
    local heavy = {doses = {{output = 63000}}, round = 1}
    local easy = {doses = {{output = 1000}}, round = 2}
    T.eq(c.choose({heavy = heavy, easy = easy}), "heavy")
    easy.round = 1
    T.eq(c.choose({heavy = heavy, easy = easy}), "easy")
    T.eq(c.choose({b = {doses = {{output = 1000}}, round = 1},
      a = {doses = {{output = 1000}}, round = 1}}), "a")
    -- Repeated easy draws cannot get more than one completed round ahead of
    -- another eligible module, even with arbitrarily different plasma volumes.
    heavy.round, easy.round = 1, 1
    for _ = 1, 100 do
      local modules = {heavy = heavy, easy = easy}
      local selected = c.choose(modules)
      modules[selected].round = modules[selected].round + 1
      assert(math.abs(heavy.round - easy.round) <= 1)
    end
    T.eq(heavy.round, 51); T.eq(easy.round, 51)
  end)
end
