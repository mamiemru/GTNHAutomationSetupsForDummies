local M = {}

-- Write/flush/rename ordering only: OC's server filesystem may still be buffered.
-- This is NOT a durable transaction or an atomicity guarantee across crashes.
function M.open(path, ioapi, codec, armed)
  assert(armed == true, "operator --arm required at EVERY launch, even with an idle/missing journal; reconcile server crash first")
  assert(not ioapi.exists(path .. ".tmp"), "journal temp exists: quarantine; inspect both files offline")
  local state
  if ioapi.exists(path) then
    local ok, value = pcall(codec.unserialize, ioapi.read(path))
    assert(ok and type(value) == "table" and value.version == 1, "corrupt journal: quarantine")
    state = value
    assert(state.phase == "idle", "nonidle journal: quarantine; reconcile hardware and archive offline")
  else
    state = {version = 1, phase = "idle", results = {}}
  end
  assert(type(state.results) == "table", "invalid journal results")
  local j = {state = state}
  function j.save()
    assert(not ioapi.exists(path .. ".tmp"), "unresolved journal temp; preserve evidence, quarantine")
    ioapi.write(path .. ".tmp", codec.serialize(j.state))
    assert(ioapi.rename(path .. ".tmp", path), "journal rename failed; quarantine")
  end
  j.save()
  return j
end

function M.disk()
  local fs = require("filesystem")
  return {
    exists = fs.exists,
    read = function(path)
      local f = assert(io.open(path, "r")); local s = f:read("*a"); f:close(); return s
    end,
    write = function(path, text)
      local f = assert(io.open(path, "w"))
      assert(f:write(text)); assert(f:flush()); assert(f:close())
    end,
    rename = fs.rename
  }
end

return M
