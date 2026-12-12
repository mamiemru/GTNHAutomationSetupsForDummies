-- Start workers first, then this computer. No broadcast, no automatic resend.
-- Each launch requires --arm after checks and operator reconciliation, even
-- with an idle/missing journal: buffered OC files can roll back on server crash.
-- Uses concurrent initial sampling, one plasma job, one delivery per module.
-- Eligible modules are ordered by oldest round, then remaining plasma volume,
-- then stable id. Busy modules stay excluded; coalescing may fill spare batch
-- capacity for other active modules without displacing the selected dose.
-- Match batch limits to plasma worker. GUI Pex multiplies QGP output only.
-- The ME network must be isolated from unrelated plasma consumers/exporters.
-- Completion proof is indices, NOT product count: external QGP removal and
-- output blockage must be validated on the installation. No energy stock API.
return {
  configured = false,
  role = "coordinator",
  id = "qgp871",
  modem = "REPLACE-COORDINATOR-MODEM-FULL-UUID",
  plasma = "REPLACE-PLASMA-MODEM-FULL-UUID",
  exotics = {
    {id = "exotic1", address = "REPLACE-EXOTIC-1-MODEM-FULL-UUID"}
    -- Add {id="exotic2",address="..."} for each additional independent worker.
  },
  port = 871,
  journal = "/home/qgp/coordinator.journal",
  -- Worker response caches retain only the last maxRecords replies. Their
  -- monotone highwater is retained permanently: evicted IDs are NEVER replayed.
  -- Keep this id stable; no automatic retry, including after cache eviction.
  maxRecords = 64,
  -- Must exceed a whole worker operation, not just one hardware wait. At most
  -- seven deliveries, archives and network stalls can each consume timeout.
  rpcTimeout = 14400,
  maxOutput = 64000,
  maxRecipes = 126,
  maxDustInput = 64,
  catalog = require("config_catalog")
}
