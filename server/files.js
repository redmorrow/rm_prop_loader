/*
 * SAME FILE IN ALL 3 SCRIPTS (rm_prop_loader, rm_prop_deleter,
 * rm_vegetation_remover). Keep them equal.
 *
 * Lua cannot see when a file was last written, so this does it with Node's
 * fs, the same way rm_mapeditor's modules/transfer/storage.js does. It only
 * READS.
 *
 * Asked with the server event `<this resource>:files:dates`, it answers with
 * `<this resource>:files:dated`. Server events reach every resource, so
 * both names start with this resource's name.
 *
 * `files`: the map files, [{ res, file }]. `times`: when each was last
 * written, in the same order (0: not known). Of two copies of one map, the
 * newer counts (server/maps.lua).
 */

const fs = require('node:fs')
const path = require('node:path')

const RES = GetCurrentResourceName()

on(`${RES}:files:dates`, (requestId, files) => {
  // An empty Lua table can arrive as an object.
  const times = Object.values(files || {}).map((f) => {
    try {
      return Math.floor(fs.statSync(path.join(GetResourcePath(String(f.res)), String(f.file))).mtimeMs / 1000)
    } catch (e) {
      return 0   // no date
    }
  })
  emit(`${RES}:files:dated`, requestId, times)
})
