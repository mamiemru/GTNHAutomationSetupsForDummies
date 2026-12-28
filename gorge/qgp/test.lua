-- Run off-game from this directory: lua test.lua
local run = assert(loadfile("main.lua"))
local cfg = {greenInterface="green", purpleInterface="purple", outputTransposer="output",
  clearRedstone="redstone", purpleSide=4, outputSide=5, clearRedstoneSide=1,
  retrySeconds=1, pendingFile="memory", debug=false, dustItems={}, dustOres={}, dustLabels={}, fluids={}}
local activeClues, writes, moves, level, clock, done, fault, tanks = true, 0, 0, 0, 0, false, false, 6
local filters, sent = {}, {}
local delayFirst, firstSlot, seventhPrepared, blockPrimary, extraTankCount
local poweredSince, blocked, stopAfterClearTimeout
local failRemove, stopAfterRemoveFailure
local disappearBeforeCapture, stoppedAfterDisappearance
local statePath, markerPath = "/home/memory", "/home/memory.transfer"
local files, dusts, messages = {}, {}, {}
for i = 1, 7 do
  dusts[i] = {name="test:dust", damage=i, size=1}
  cfg.dustItems["test:dust@" .. i] = "plasma.test" .. i
end
local devices = {
  green={getItemsInNetwork=function()
    if poweredSince and not blocked and clock - poweredSince >= 3 then activeClues=false end
    return activeClues and dusts or {}
  end, getFluidsInNetwork=function() return {} end},
  purple={setFluidInterfaceConfiguration=function(slot, desc)
    assert(slot >= 1 and slot <= 6)
    filters[slot] = desc and desc.name
    if filters[slot] == "plasma.test7" then seventhPrepared = true end
    return true
  end},
  extra={setFluidInterfaceConfiguration=function(slot, desc)
    assert(slot == 1 and (not desc or desc.name == "plasma.test7"))
    filters[7] = desc and desc.name
    return true
  end},
  redstone={setOutput=function(_, n) level=n; writes=writes+1; poweredSince=n == 15 and clock or nil end,
    getOutput=function() return level end},
  output={getTankCount=function(side) return side == 4 and tanks or side == 5 and 6 or side == 2 and extraTankCount or 0 end,
    getFluidInTank=function(side, slot)
      assert((side == 4 and slot >= 1 and slot <= 6) or (side == 2 and slot == 1))
      local plasma = filters[side == 2 and 7 or slot]
      if side == 4 and blockPrimary then plasma = nil end
      if delayFirst and plasma == "plasma.test1" and not seventhPrepared then plasma = nil end
      return {name=plasma, amount=plasma and 16000 or 0}
    end,
    transferFluid=function(src, dst, count, index)
      assert(dst == 5 and count == 1296 and ((src == 4 and index >= 0 and index <= 5) or (src == 2 and index == 0)))
      assert(files[markerPath])
      if moves == 0 then
        firstSlot = src == 2 and 7 or index + 1
        for slot = 1, 6 do assert(filters[slot] == "plasma.test" .. slot) end
        if cfg.purpleExtraInterface then assert(filters[7] == "plasma.test7") end
      end
      moves=moves+1
      if fault then error("lost result") end
      local plasma = assert(filters[src == 2 and 7 or index + 1])
      sent[plasma] = (sent[plasma] or 0) + count
      return true, count
    end},
}
package.loaded.component={get=function(a) return a end, proxy=function(a) return devices[a] end,
  methods=function(a) return devices[a] end}
package.loaded.config=cfg
package.loaded.shell={resolve=function(p) return p:sub(1,1) == "/" and p or "/home/" .. p end}
package.loaded.computer={uptime=function() return clock end}
package.loaded.filesystem={exists=function(p) return p == "/home" or files[p] ~= nil end,
  remove=function(p)
    assert(p:sub(1,1) == "/")
    if failRemove and p == markerPath then return false, "simulated removal failure" end
    files[p]=nil; return true
  end}
package.loaded.event={pull=function(seconds)
  clock=clock+seconds
  if clock > 1000 then error("interrupted: mock exceeded its time budget") end
  if done or stoppedAfterDisappearance or stopAfterClearTimeout or stopAfterRemoveFailure or fault and moves > 0 then
    return "key_down", nil, nil, 16
  end
end}
local originalOpen, originalPrint = io.open, print
io.open=function(path, mode)
  path = package.loaded.shell.resolve(path)
  if mode == "w" then files[path]="" elseif files[path] == nil then return nil end
  return {write=function(_, data) files[path]=files[path]..data; return true end,
    flush=function() return true end, close=function() end, read=function(_, count)
      assert(type(count) == "number" and count <= (path == markerPath and 257 or 4097), "unbounded journal read")
      return files[path]:sub(1, count)
    end}
end
print=function(line)
  messages[#messages+1]=line
  if line:find("[done]", 1, true) then done=true end
  if blocked and line:find("[timeout] clear clues", 1, true) then stopAfterClearTimeout=true end
  if failRemove and line:find("cannot remove", 1, true) then stopAfterRemoveFailure=true end
  if disappearBeforeCapture and line:find("6/7 clues", 1, true) then activeClues=false end
  if disappearBeforeCapture and line:find("Green lost all visible clues", 1, true) then stoppedAfterDisappearance=true end
end
local function logged(fragment)
  for _, line in ipairs(messages) do if line:find(fragment, 1, true) then return true end end
  return false
end

run("--check")
assert(logged("API check passed") and writes == 0 and moves == 0)
messages, tanks = {}, 0
run("--check")
assert(logged("Purple must expose six tanks") and writes == 0 and moves == 0)
tanks=6
local lastDust = table.remove(dusts)
disappearBeforeCapture = true
run()
assert(stoppedAfterDisappearance and logged("0/7 clues") and moves == 0 and not files[statePath])
disappearBeforeCapture, stoppedAfterDisappearance, activeClues = false, false, true
dusts[#dusts + 1] = lastDust
blocked, cfg.stageTimeoutSeconds = true, 6
run()
assert(stopAfterClearTimeout and logged("No progress") and moves == 0 and level == 0 and files[statePath])
blocked, stopAfterClearTimeout, cfg.stageTimeoutSeconds = false, false, nil
delayFirst = true
run()
assert(done and moves == 7 and not files[statePath] and not files[markerPath] and level == 0)
assert(firstSlot == 2 and seventhPrepared)
for i = 1, 7 do assert(sent["plasma.test" .. i] == 1296) end
cfg.purpleExtraInterface, cfg.purpleExtraSide = "extra", 2
messages = {}
local priorWrites = writes
run("--check")
assert(logged("Purple extra: north (2) exposes 0 tanks; need at least one") and writes == priorWrites)
messages = {}
extraTankCount = 1
run("--check")
assert(logged("API check passed") and writes == priorWrites)
delayFirst, blockPrimary, sent = false, true, {}
activeClues, done, moves, failRemove = true, false, 0, true
run()
assert(moves == 1 and firstSlot == 7 and sent["plasma.test7"] == 1296
  and files[statePath] and files[markerPath] and stopAfterRemoveFailure)
failRemove, stopAfterRemoveFailure = false, false
blockPrimary = false
run()
assert(done and moves == 7 and logged("already recorded") and not files[statePath] and not files[markerPath])
for i = 1, 7 do assert(sent["plasma.test" .. i] == 1296) end
activeClues, done, moves, fault = true, false, 0, true
run()
assert(moves == 1 and files[statePath] and files[markerPath] and level == 0)
messages={}
run()
assert(moves == 1 and logged("uncertain transfer") and level == 0)
local savedState = files[statePath]
messages, files[statePath] = {}, string.rep("x", 4097)
run()
assert(moves == 1 and logged("exceeds 4096 bytes") and level == 0 and #files[statePath] == 4097)
messages, files[statePath], files[markerPath] = {}, savedState, string.rep("x", 257)
run()
assert(moves == 1 and logged("exceeds 256 bytes") and level == 0 and #files[markerPath] == 257)
io.open, print=originalOpen, originalPrint
print("QGP tests passed: six- and seven-slot delivery, clear timeout, transfer recovery, bounded journal reads")
