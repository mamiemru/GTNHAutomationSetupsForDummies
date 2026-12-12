return function(T)
  T.test("setup templates load disarmed with two delivery stations and passive network archives", function()
    for _, role in ipairs({"plasma", "exotic", "coordinator"}) do
      local c = assert(loadfile("config_" .. role .. ".lua"))()
      T.eq(c.configured, false); T.eq(c.role, role)
      require("core").validateCatalog(c.catalog)
      if role == "exotic" then
        T.eq(#c.delivery, 7); T.eq(#c.captureFluids, 6)
        T.eq(c.qgpPerCycle, 64000); T.eq(c.qgpFluid, "quarkgluonplasma"); T.eq(c.qgpOutput.tank, 0)
        for i, e in ipairs(c.delivery) do
          T.eq(e.destination.tank, i <= 4 and i - 1 or i - 5)
          T.eq(e.source.interfaceSlot, i <= 4 and i or i - 4)
        end
        for _, e in ipairs(c.captureFluids) do T.eq(e.archive.network, true); T.eq(e.archive.tank, nil) end
      elseif role == "plasma" then
        assert(c.itemInput.tp ~= c.fluidInput.tp and c.itemInput.tp ~= c.output.tp
          and c.fluidInput.tp ~= c.output.tp, "three independent stations for flat facade")
      end
    end
  end)
  T.test("item interface stages a complete dust dose instead of single-item polling", function()
    local configured, transfers, source, destination = nil, 0, 0, 0
    local tp = {address = "item-transposer"}
    local me = {address = "item-interface"}
    function me.setInterfaceConfiguration(_, value)
      configured = value
      if value then source = value.size end
    end
    function tp.getStackInSlot(side)
      if side == 0 then return {name = "dust", damage = 0, size = source} end
      return destination > 0 and {name = "dust", damage = 0, size = destination} or nil
    end
    function tp.transferItem(_, _, n)
      assert(source >= n); source, destination = source - n, destination + n
      transfers = transfers + 1
      return n
    end
    local h = require("hardware").new({timeout = 1, itemChunk = 64}, {
      component = {proxy = function(a) return a == tp.address and tp or me end},
      computer = {uptime = function() return 0 end},
      event = {pull = function() error("unexpected wait") end}
    })
    local src = {tp = tp.address, side = 0, slot = 1, interface = me.address, interfaceSlot = 1}
    local dst = {tp = tp.address, side = 1, slot = 1}
    h.feedItem(src, dst, {name = "dust", damage = 0, input = 54}, function() end)
    T.eq(transfers, 1); T.eq(destination, 54); T.eq(configured, nil)
  end)
  T.test("source catalog contains exactly 70 normal dusts and 10 fluids", function()
    local c = require("config_catalog")
    require("core").validateCatalog(c)
    local dust, fluids, plasmas = 0, 0, 0
    for _ in pairs(c.dustOres) do dust = dust + 1 end
    for _ in pairs(c.fluids) do fluids = fluids + 1 end
    for _ in pairs(c.plasmas) do plasmas = plasmas + 1 end
    T.eq(dust, 70); T.eq(fluids, 10); T.eq(plasmas, 80); T.eq(next(c.dustItems), nil)
    T.eq(c.dustOres.dustMeteoricIron, "plasma.meteoriciron")
    T.eq(c.dustOres.dustThorium232, "plasma.thorium232")
    T.eq(c.dustOres.dustUranium235, "plasma.uranium235")
    T.eq(c.dustOres.dustIodine, "plasma.iodine")
    T.eq(c.fluids.mercury, "plasma.mercury")
    T.eq(c.dustOres.dustChrome, nil); T.eq(c.fluids.oxygen, nil)
    T.eq(c.plasmas["plasma.infinity"], nil)
    for ore, p in pairs(c.dustOres) do
      T.eq(require("core").dose({kind = "dust", name = "observed", damage = 0,
        size = 1, oreNames = {ore}}, c).plasma, p)
    end
  end)
  T.test("both worker checks accept OC table __call methods and cleanup only clears", function()
    local function method(fn) return setmetatable({}, {__call = function(_, ...) return fn(...) end}) end
    local tp, me, me2, machine = {address = "transposer-address"}, {address = "interface-address"},
      {address = "interface2-address"}, {address = "controller-address"}
    local clears, qgpAmount = 0, 0
    me.setFluidInterfaceConfiguration = method(function(slot, value)
      assert(value == nil); clears = clears + 1
    end)
    me2.setFluidInterfaceConfiguration = me.setFluidInterfaceConfiguration
    me.setInterfaceConfiguration = method(function(slot, value) assert(value == nil); clears = clears + 1 end)
    tp.getFluidInTank = method(function(side)
      if side == 3 then return {{amount = qgpAmount, capacity = 128000,
        name = qgpAmount > 0 and "quarkgluonplasma" or nil}} end
      local tanks = {}; for i = 1, 7 do tanks[i] = {amount = 0, capacity = 64000} end; return tanks
    end)
    tp.getInventorySize = method(function() return 54 end)
    tp.getStackInSlot = method(function() return nil end)
    machine.setWorkAllowed = method(function(value) T.eq(value, false) end)
    machine.isWorkAllowed = method(function() return false end)
    machine.isMachineActive = method(function() return false end)
    machine.hasWork = method(function() return false end)
    machine.getWorkMaxProgress = method(function() return 0 end)
    local proxies = {[tp.address] = tp, [me.address] = me, [me2.address] = me2, [machine.address] = machine}
    local function endpoint(side, tank) return {tp = tp.address, side = side, tank = tank or 0, slot = 1} end
    local c = {controller = machine.address, timeout = 1, itemInput = endpoint(1),
      fluidInput = endpoint(2), output = endpoint(3), sink = endpoint(4),
      itemSource = endpoint(0), fluidSource = endpoint(0)}
    c.itemSource.interface, c.itemSource.interfaceSlot = me.address, 1
    c.fluidSource.interface, c.fluidSource.interfaceSlot = me.address, 1
    local h = require("hardware").new(c, {component = {proxy = function(a) return proxies[a] end},
      computer = {uptime = function() return 0 end}, event = {pull = function() error("unexpected wait") end}})
    assert(require("hardware").callable(me.setInterfaceConfiguration))
    assert(not require("hardware").callable({}))
    local p = require("worker_plasma").new(c, h, {})
    p.check(); p.cleanup(); T.eq(clears, 2)
    c.captureItems = {source = endpoint(1), archive = endpoint(2)}
    c.qgpPerCycle, c.qgpFluid, c.qgpOutput = 64000, "quarkgluonplasma", endpoint(3)
    qgpAmount = 128000 -- --check accepts prior QGP, even full: no delivery here.
    c.captureItems.archive.firstSlot, c.captureItems.archive.lastSlot = 1, 54
    c.captureFluids, c.delivery = {}, {}
    for i = 1, 7 do
      local src = endpoint(0, i - 1)
      src.interface, src.interfaceSlot = i <= 4 and me.address or me2.address, i <= 4 and i or i - 4
      c.delivery[i] = {source = src, destination = endpoint(5, i - 1)}
    end
    local e = require("worker_exotic").new(c, h, {})
    e.check(); e.cleanup(); T.eq(clears, 9)
    c.captureFluids = {{source = endpoint(4), archive = endpoint(2)}}
    for _, alias in ipairs({c.captureItems.source, c.captureItems.archive,
      c.captureFluids[1].source, c.captureFluids[1].archive, c.delivery[1].source, c.delivery[1].destination}) do
      c.qgpOutput = {tp = alias.tp, side = alias.side, tank = 0}
      T.fails(e.check, "QGP output must be separate")
    end
    c.qgpOutput, c.captureFluids = endpoint(3), {}
    -- One failed clear must not prevent clearing the remaining export slots.
    me.setFluidInterfaceConfiguration = method(function(slot, value)
      assert(value == nil); clears = clears + 1; if slot == 2 then error("failed clear") end
    end)
    T.fails(e.cleanup, "failed clear"); T.eq(clears, 16)
  end)
  T.test("network fluid archive accepts changing materials without local accumulation", function()
    local capture, chest, allowed, generation, exported = {}, {}, false, 0, {}
    local fluid = {tp = "capture", side = 0, tank = 0, amount = 0, capacity = 64000}
    local sink = {tp = "capture", side = 1, network = true}
    local c = {catalog = T.copy(T.catalog), delivery = {},
      qgpPerCycle = 64000, qgpFluid = "quarkgluonplasma",
      qgpOutput = {tp = "qgp", side = 0, tank = 0, amount = 0, capacity = 64000},
      captureItems = {source = {tp = "items", side = 0},
        archive = {tp = "items", side = 1, firstSlot = 1, lastSlot = 54}},
      captureFluids = {{source = fluid, archive = sink}}}
    c.catalog.fluids.fa, c.catalog.fluids.fb = "p", "p"
    for i = 1, 6 do c.catalog.dustItems["dust" .. i .. "@0"] = "p" end
    for i = 1, 7 do c.delivery[i] = {source = {}, destination = {amount = 0, capacity = 64000}} end
    local j, saved = {state = {round = 1}}, nil
    function j.save() saved = T.copy(j.state) end
    local h = {}
    function h.idle() allowed = false end
    function h.allowed() return allowed end
    function h.active() return false end
    function h.itemInventory(e) return e.side == 0 and capture or chest, e.side == 0 and 6 or 54 end
    function h.stack(e) return (e.side == 0 and capture or chest)[e.slot] end
    function h.tanks(e) assert(e == fluid); return {fluid} end
    function h.fluid(e) assert(e ~= sink, "network sink must not be used as accumulation evidence"); return e end
    function h.empty(e)
      if e == c.captureItems.source then return next(capture) == nil end
      return e.amount == 0
    end
    function h.wait(test, message) return assert(test(), message) end
    function h.moveItem(src, dst, n)
      assert(not allowed and saved.samples)
      chest[dst.slot], capture[src.slot] = capture[src.slot], nil
    end
    function h.moveFluid(src, dst, n)
      assert(not allowed and saved.samples and src == fluid and dst == sink)
      T.eq(n, fluid.amount); exported[#exported + 1] = fluid.name; fluid.amount = 0
      -- The actual helper requires bool,moved == true,n; the sink's ME network
      -- has already accepted the fluid, so there is no local increase to read.
    end
    function h.feedFluid(src, dst, name, amount, before)
      assert(not allowed); before("feed"); dst.name, dst.amount = name, amount
    end
    function h.enable()
      generation, allowed = generation + 1, true
      for _, e in ipairs(c.delivery) do e.destination.amount = 0 end
      for i = 1, 6 do capture[i] = {name = "dust" .. i, damage = 0, size = 1} end
      fluid.name, fluid.amount = generation % 2 == 1 and "fa" or "fb", generation + 1
    end
    local w = require("worker_exotic").new(c, h, j)
    w.execute("sample", {})
    w.execute("deliver", {round = 1})
    w.execute("deliver", {round = 2})
    T.eq(table.concat(exported, ","), "fa,fb,fa"); T.eq(fluid.amount, 0); T.eq(allowed, false)
  end)
end
