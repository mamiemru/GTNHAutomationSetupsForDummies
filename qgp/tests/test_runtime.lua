return function(T)
  T.test("real launcher requires arm after checks and clears exports on staging failure", function()
    local c = {configured = true, role = "plasma", modem = "local-modem-address",
      coordinator = "remote-coordinator-address", controller = "controller-address",
      journal = "/local/journal", timeout = 1, port = 871, maxRecords = 64,
      maxOutput = 64000, maxRecipes = 126, maxDustInput = 64, itemChunk = 64,
      catalog = T.catalog, itemSource = {}, fluidSource = {}, itemInput = {}, fluidInput = {}, output = {}, sink = {}}
    local disk, files = T.disk()
    local checks, clears, feeds, disables, enables, logs = 0, 0, 0, 0, 0, {}
    local h = {}
    function h.disable() disables = disables + 1 end
    function h.idle() checks = checks + 1 end
    function h.empty() return true end
    function h.fluid() return {amount = 0, capacity = 64000} end
    function h.stack() return nil end
    function h.allowed() return false end
    function h.active() return false end
    function h.proxy() return {
      setInterfaceConfiguration = setmetatable({}, {__call = function() end}),
      setFluidInterfaceConfiguration = setmetatable({}, {__call = function() end})
    } end
    function h.configureItem(endpoint, value) T.eq(value, nil); clears = clears + 1 end
    function h.configureFluid(endpoint, value) T.eq(value, nil); clears = clears + 1 end
    function h.feedItem() feeds = feeds + 1; error("staging failure") end
    function h.enable() enables = enables + 1; error("must not enable") end
    local modem = {address = c.modem, type = "modem", open = function() return true end}
    local replies = {}
    function modem.send(address, port, raw) replies[#replies + 1] = T.codec.unserialize(raw); return true end
    local request = T.codec.serialize({v = 1, id = "test:1", op = "produce",
      payload = require("core").dose({kind = "dust", name = "dust", damage = 0, size = 1}, T.catalog)})
    local modules = {
      component = {proxy = function() return modem end}, computer = {}, serialization = T.codec,
      filesystem = {exists = disk.exists}, hardware = {new = function() return h end},
      journal = {open = require("journal").open, disk = function() return disk end},
      event = {listen = function() end, ignore = function() end,
        pull = function() return "modem_message", c.modem, c.coordinator, c.port, 0, request end}
    }
    local env = setmetatable({package = {path = package.path}, print = function() end,
      io = {stderr = {write = function(_, s) logs[#logs + 1] = s end}},
      loadfile = function(path) T.eq(path, "/local/config.lua"); return function() return c end end,
      require = function(name) return modules[name] or require(name) end}, {__index = _G})
    local function launch(flag)
      return assert(loadfile("run.lua", "t", env))("plasma", "/local/config.lua", flag)
    end
    T.fails(function() launch() end, "explicit %-%-arm")
    T.eq(checks, 1); T.eq(feeds, 0); T.eq(files[c.journal], nil)
    launch("--check")
    T.eq(checks, 2); T.eq(feeds, 0); T.eq(files[c.journal], nil)
    T.fails(function() launch("--arm") end, "staging failure")
    T.eq(feeds, 1); T.eq(enables, 0); assert(disables >= 3 and clears >= 4)
    local state = T.codec.unserialize(files[c.journal])
    T.eq(state.phase, "quarantine"); assert(state.results["test:1"] and not state.results["test:1"].reply)
    T.eq(replies[1].ok, false); assert(replies[1].error:match("staging failure"))
    T.fails(function() launch("--arm") end, "nonidle")
    T.eq(feeds, 1)
  end)
end
