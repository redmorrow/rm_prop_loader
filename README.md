# Prop Loader

Puts a map's props into the game. Free, and works with RSG, VORP or no framework.

- Each player only gets the props near them.
- Nearest props first, a few at a time, so there is no stutter.
- Doors and painted flowers of a map go and come with it.

It belongs together with **Prop Deleter** (removes the game's own props) and **Vegetation Remover** (removes grass). Use only the ones you need.

## Install

1. Put `rm_prop_loader` in your resources folder.
2. Add `ensure rm_prop_loader` to `server.cfg`.
3. Add your maps (below) and restart the server.

Don't rename the folder. The server needs **OneSync** on.

## Add a map

1. In your resources, make a folder named `[rm_maps]`. **The brackets are needed**, or the server does not look inside.
2. Put the map's folder in it.
3. Restart the server.

```
resources/
└── [rm_maps]/            all your maps go here
    ├── camp/             one folder for each map
    │   ├── fxmanifest.lua
    │   ├── camp.json     props, removed props, removed grass
    │   └── stream/       doors and painted flowers (only if the map has them)
    └── ranch/
```

Is `[rm_maps]` inside another folder with brackets that you already `ensure`, like `[scripts]`? Then it starts by itself. If not, add `ensure [rm_maps]` to `server.cfg`.

**Where do maps come from?** Map Editor (rm_mapeditor) makes them: **Export → RedMorrow Scripts**. Anyone can use such a map, without the editor.

## Turn a map off or on

Open the map's `.json` and change `"enabled": true` to `false`. Then type in the server console:

```
props_reload
propdel_reload
vegrem_reload
```

(One for each of our scripts you use.) No restart. `true`, and the same again, brings it back.

## More

| To do this | Do this |
|---|---|
| Delete a map | Delete its folder and restart the server |
| Replace a map with a newer one | Replace its folder and restart the server |
| Add a map without a restart | Only if it has **no** `stream` folder: type `refresh`, then `ensure camp` |

A map **with** a `stream` folder (doors, flowers) needs a server restart. Started while players are online, it can crash their game. The console tells you when that happened.

## Use a map made for another prop script

For servers **without Map Editor**. Do you have a `config.lua` with `Config.Zones = { ... }`, made for another prop loader?

1. Copy the folder `mymap` from `rm_prop_loader` into `[rm_maps]`. You may rename it.
2. Put your `config.lua` in it.
3. Restart the server.

```
[rm_maps]/
└── oldtown/              the folder mymap, renamed
    ├── fxmanifest.lua    ready, don't change it
    ├── mymap.json        turns the map on and off
    └── config.lua        your file
```

- Turn it off and on like every map (above), in its `mymap.json`.
- One `config.lua` in a folder. Have two? Copy `mymap` again and give the folder another name.
- Your file is read as text and never run. Something in it that can't be read is skipped, and the console names the line.

**With Map Editor** you don't need this: put the file in the editor's `imports` folder and import it. The map then runs in the editor.

---

# For owners who want to know more

## Commands (server console)

| Command | Does |
|---|---|
| `props_reload` | Reads every map again, no restart |
| `props_list` | Every map and its state |
| `props_check <map>` | Checks one map's file and prints its problems |

In the game (F8 or chat): `/props_stats` shows what is loaded and standing, `/props_debug` puts a marker over each prop.

## Many props in one place

At most 900 props stand near one player, the nearest ones (`Config.MaxProps`). In our tests 900 props of one kind in a full town crashed the game until this line was at the **top** of `server.cfg`:

```
increase_pool_size "CAvoidanceComponent" 1000
```

Add it if you have more than a few hundred props in a town, or set `Config.MaxProps` lower.

## With Map Editor (rm_mapeditor 1.2.0 or newer) on the same server

Nothing to set up. The editor shows the props, together with its own maps and under one limit. If the editor has the same map itself, its folder in `[rm_maps]` is left alone, so nothing shows twice. Switch that map on or off in the editor.

## The map file

You don't have to write this yourself. If you want to:

```json
{
  "format": 1,
  "name": "My map",
  "enabled": true,
  "props": [
    { "model": "p_barrel02x", "pos": [2395.05, -1364.30, 45.22], "rot": [0.0, 0.0, 90.0] }
  ]
}
```

The map's `fxmanifest.lua` names the file. This line is how the scripts find the map:

```lua
fx_version 'cerulean'
game 'rdr3'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'

rm_map 'my_map.json'
```

| Prop field | If left out | Meaning |
|---|---|---|
| `model` | – | Its name, or its hash as a number |
| `pos` | – | `[x, y, z]` |
| `rot` | `[0, 0, 0]` | `[pitch, roll, yaw]` in degrees |
| `collision` | `true` | |
| `visible` | `true` | |
| `alpha` | `255` | See-through. The game shows 0, 51, 102, 153, 204 and 255 |
| `frozen` | `true` | |
| `dynamic` | `false` | |
| `lod` | `500` | Draw distance. Props appear at 250 m (`Config.SpawnDistance`), so more than that changes nothing |

`"ymaps": ["camp", "camp__grass"]` names the `.ymap` files in the map's `stream` folder, without `.ymap`. They are hidden while the map is off.

`"config": "config.lua"` names a zone config file in the same folder; its props are added to the list.

A broken prop is skipped with a message in the console. The rest of the map still loads.

## For other scripts

Is this object one of our props? (client side)

```lua
local ours = GetResourceState('rm_prop_loader') == 'started'
    and exports.rm_prop_loader:ownsEntity(entity)
```

## Not supported (yet)

People, animals and wagons.

## Translate

Copy `locales/en.lua`, translate the text, and load your file in `fxmanifest.lua` instead.
