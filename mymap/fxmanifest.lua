fx_version 'cerulean'
game 'rdr3'

rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'

description 'Map for rm_prop_loader and rm_prop_deleter'
version '1.0.0'

-- The map file. The scripts find this folder by this line, whatever the
-- folder is called. Players never download it: only the server reads it.
rm_map 'mymap.json'
