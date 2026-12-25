Config = {}

-- With rm_mapeditor on the same server, its engine stands these props up,
-- together with its own maps. Then its config.lua (Config.Loader) decides the
-- distances and the limit, and SpawnDistance, DespawnBuffer, MaxProps,
-- SpawnPerTick and the model settings below are only for a server without it.

-- Props appear when you are this close (metres).
Config.SpawnDistance = 250.0

-- A prop that is standing stays until you are this much further away.
-- Stops props flickering when you stand right at the edge.
Config.DespawnBuffer = 40.0

-- The most props that may stand near you at once. When it is full, the
-- nearest props win and a warning is printed in F8.
-- In game tests, about 1300 props near one place crashed the game (busy
-- towns sooner), so keep a margin.
Config.MaxProps = 900

-- At most this many props are created per loop pass (spreads the work).
Config.SpawnPerTick = 12

-- How often the loop looks around you (milliseconds), moving and standing still.
Config.Interval = 400
Config.IdleInterval = 1500

-- The loop looks again after you have moved this far (metres).
Config.MoveThreshold = 8.0

-- Models: how many load at the same time, and how long one may take (ms).
-- A model that never loads is skipped for a minute, then tried again.
Config.ModelsAtOnce = 8
Config.ModelTimeout = 5000

-- Draw distance for a prop that has none in its map file (0 to 65535).
Config.DefaultLod = 500

-- How fast the server sends props to a player, in bytes per second.
Config.SendRate = 200000
