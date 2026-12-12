local core = require("core")
local callable = require("hardware").callable
local M = {}

function M.new(c, h, j)
  local function before(action)
    j.state.phase, j.state.action = "plasma", action
    j.save()
  end
  local function inputsEmpty()
    return h.empty(c.itemInput, "item") and h.empty(c.fluidInput, "fluid")
  end
  local function staging()
    h.idle()
    assert(inputsEmpty(), "plasma input not empty; remove/reconcile manually")
    assert(h.empty(c.output, "fluid"), "plasma output not empty; reconcile manually")
  end
  local function validate(d)
    assert(type(d) == "table", "missing plasma dose")
    core.integer(d.recipes, 1, c.maxRecipes, "plasma recipe count")
    core.integer(d.output, 1, c.maxOutput, "plasma batch output")
    core.integer(d.input, 1, 2147483647, "plasma input")
    assert(c.catalog.plasmas[d.plasma], "plasma not whitelisted")
    if d.kind == "dust" then
      assert(d.input == d.recipes and d.output == d.input * 144, "invalid dust recipe ratio")
      assert(d.input <= c.maxDustInput, "dust batch exceeds ordinary bus configured capacity")
      local probe = {kind = "dust", name = d.name, damage = d.damage, size = 1,
        oreNames = d.oreNames}
      assert(core.dose(probe, c.catalog).plasma == d.plasma, "unverified dust identity")
    else
      assert(d.kind == "fluid" and d.input == d.recipes * 500 and d.output == d.input,
        "invalid fluid recipe ratio")
      assert(c.catalog.fluids[d.name] == d.plasma, "unverified fluid identity")
    end
  end
  local w = {}
  function w.cleanup()
    local errors = {}
    for _, clear in ipairs({function() h.configureItem(c.itemSource) end,
      function() h.configureFluid(c.fluidSource) end}) do
      local ok, err = pcall(clear)
      if not ok then errors[#errors + 1] = tostring(err) end
    end
    assert(#errors == 0, table.concat(errors, "; "))
  end
  function w.check()
    staging()
    h.fluid(c.fluidInput); h.fluid(c.output); h.fluid(c.sink)
    h.stack(c.itemSource); h.fluid(c.fluidSource)
    assert(callable(h.proxy(c.itemSource.interface).setInterfaceConfiguration), "item interface API missing/not callable")
    assert(callable(h.proxy(c.fluidSource.interface).setFluidInterfaceConfiguration), "fluid interface API missing/not callable")
  end
  function w.execute(op, dose)
    assert(op == "produce", "unsupported plasma operation")
    validate(dose)
    staging()
    local tank = h.fluid(c.output)
    assert(type(tank.capacity) == "number" and tank.capacity >= dose.output, "entire batch must fit output hatch")
    before("load full single-material job")
    local function load(action)
      assert(not h.allowed() and not h.active(), "plasma controller changed during staging")
      before(action)
    end
    if dose.kind == "dust" then
      h.feedItem(c.itemSource, c.itemInput, dose, load)
      local s = h.stack(c.itemInput)
      assert(s and s.name == dose.name and s.damage == dose.damage and s.size == dose.input,
        "full dust job not present in configured bus slot")
    else
      assert(h.fluid(c.fluidInput).capacity >= dose.input, "full fluid job must fit input hatch")
      h.feedFluid(c.fluidSource, c.fluidInput, dose.name, dose.input, load)
    end
    before("ready before enable")
    h.enable()
    h.wait(function()
      local t = h.fluid(c.output)
      assert(t.amount <= dose.output and (t.amount == 0 or t.name == dose.plasma), "unexpected plasma output")
      return t.amount == dose.output and inputsEmpty() and not h.active()
    end, "entire plasma output not observed; check GUI energy/recipe/output, do not resubmit")
    before("disable after measured full output")
    h.idle()
    tank = h.fluid(c.output)
    assert(tank.name == dose.plasma and tank.amount == dose.output and inputsEmpty(), "post-stop plasma mismatch")
    local left = dose.output
    while left > 0 do
      local room = h.wait(function()
        local t = h.fluid(c.sink)
        assert(t.amount == 0 or t.name == dose.plasma, "ME sink contains a different fluid")
        if t.capacity - t.amount > 0 then return t.capacity - t.amount end
      end, "ME fluid sink full; check network storage")
      local n = math.min(left, room, 16000)
      before("inject measured plasma " .. n)
      h.moveFluid(c.output, c.sink, n)
      left = left - n
    end
    assert(h.empty(c.output, "fluid"), "plasma output residual")
    h.wait(function() return h.empty(c.sink, "fluid") end, "ME sink not drained into network")
    return {produced = dose.output, plasma = dose.plasma}, "idle"
  end
  return w
end

return M
