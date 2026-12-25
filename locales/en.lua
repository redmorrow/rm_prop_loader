-- Every message the Prop Loader prints. To translate: copy this file,
-- change the text on the right, and load your file in fxmanifest.lua
-- instead of this one. Keep the %s and %d markers.

Locale = {
    loaded          = 'rm_prop_loader: %d maps, %d props, %d cells (%d maps skipped, see above)',
    no_maps         = 'rm_prop_loader: no maps found. Put your map folders in a folder named [rm_maps], with the brackets, in your resources, and restart the server.',
    no_dates        = 'rm_prop_loader: the server did not say when the map files were written. If a map is here twice, the older one may be used.',
    needs_onesync   = 'rm_prop_loader: the server cannot see where its players stand, so nothing is sent to them. This script needs OneSync: switch it on (txAdmin: Settings, or "onesync on" at the start).',
    file_unreadable = 'rm_prop_loader: %s could not be read',
    file_bad_json   = 'rm_prop_loader: %s is not valid JSON: %s',
    map_skipped     = 'rm_prop_loader: map %s skipped: %s',
    entry_skipped   = 'rm_prop_loader: map %s, props #%d skipped: %s',
    map_disabled    = 'rm_prop_loader: map %s is off ("enabled": false)',
    map_in_editor   = 'rm_prop_loader: map %s skipped: rm_mapeditor has this map, and shows it or not as it is switched there',
    map_twice       = 'rm_prop_loader: map %s skipped: it is the same map as %s, and only the newer one is used. Delete one of the two.',
    ymaps_bad       = 'rm_prop_loader: map %s: "ymaps" must be a list of file names without .ymap, like ["my_map"]',
    ymaps_live      = 'rm_prop_loader: map %s has doors or painted plants, and it was started or stopped while players are online. Restart the server soon, or their game may crash.',
    engine_editor   = 'rm_prop_loader: rm_mapeditor is on this server, so its engine shows the props.',
    engine_own      = 'rm_prop_loader: rm_mapeditor is not running, so this script shows the props itself.',
    config_missing  = 'rm_prop_loader: map %s: there is no file %s in its folder. Put your file there, with that name.',
    config_empty    = 'rm_prop_loader: map %s: no props found in %s. It must be a zone config file, with model and coords for each prop.',
    config_bad      = 'rm_prop_loader: map %s: "config" must be the name of a file in its folder, like "config.lua" (it is "%s")',
    config_line     = 'rm_prop_loader: map %s, %s line %d skipped: %s',
    reloaded        = 'rm_prop_loader: reloaded. %d cells changed and were sent again',
    console_only    = 'This command works in the server console only.',
    check_usage     = 'Usage: props_check <map>, the name of its folder',
    check_unknown   = 'rm_prop_loader: no map "%s". Is its folder in [rm_maps], and is it started?',
    check_ok        = 'rm_prop_loader: %s is fine: %d props',
    check_some      = 'rm_prop_loader: %s: %d props, and %d problems (above)',
    limit_full      = 'rm_prop_loader: limit %d reached here, %d props waiting. The nearest ones are shown.',
    model_unknown   = 'rm_prop_loader: map %s: the model "%s" did not load for a player. Is the name right, and is the resource that has it started?',
    model_living    = 'rm_prop_loader: map %s: "%s" is a person, an animal or a wagon. Only props can be placed, so it is left out.',
    model_failed    = 'rm_prop_loader: model %s did not load after 3 tries. Trying again in a minute.',
}

function L(key, ...)
    local text = Locale[key] or key
    if select('#', ...) > 0 then
        local ok, out = pcall(string.format, text, ...)
        if ok then return out end
    end
    return text
end
