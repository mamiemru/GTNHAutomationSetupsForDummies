-- Start QGP after updating its executable code. Config is local and is never replaced.
assert(loadfile("bootstrap.lua"))("qgp", "main.lua", ...)
