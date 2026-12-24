# nMenu

A [vMenu](https://github.com/TomGrobbe/vMenu) clone for Roam, the FiveM-style multiplayer
platform for GTA VI. Same menus, options and ace permission model as vMenu, on GTA VI's natives and Roam's built-in
NativeUI.

## Credits

- **vMenu** by Tom Grobbe: https://github.com/TomGrobbe/vMenu. nMenu copies vMenu's menu layout, options, wording,
  permissions and `permissions.cfg`. vMenu's license: you may use and edit its code as long as you give proper credit
  and never claim it as your own, you may **not sell** vMenu or code taken from it, and a release of your own version
  must link the original repository (above). nMenu follows the same terms: it is free, and must not be sold.
- **gta6-trainer** (GTA VI Save Editor's single-player trainer): the working GTA VI calls nMenu uses (spawning
  vehicles, giving weapons, fitting mods, weather and time, teleporting, noclip, wardrobe edits) come from its source,
  and the vehicle, weapon, location and wardrobe catalogues from its and the editor's data.

## Install

1. Put the `nMenu` folder in your server's `resources/` folder.
2. In `server.cfg`, before `ensure nMenu`:

   ```
   exec resources/nMenu/permissions.cfg
   ensure nMenu
   ```

   Edit `permissions.cfg` (or your own copy) to give groups what they may use, and add your staff with
   `add_principal identifier.steam:... group.admin` (Roam identifies players by `steam:`, `discord:` and `ip:`; only
   `steam:` is verified, so key staff on it).
3. If another resource owns time or weather (for example `weathersync`), turn nMenu's sync off so they don't fight:

   ```
   setr nmenu_enable_weather_sync false
   setr nmenu_enable_time_sync false
   ```

Players open the menu with **M** and toggle noclip with **F2** (both rebindable in Roam's Settings, Controls; server
defaults via `nmenu_menu_toggle_key` and `nmenu_noclip_toggle_key`). `/nmenu` also opens it.

## Permissions

As in vMenu: the server reads each player's aces and sends the permissions they have; the client only builds the items
they may use, and every action that affects others is checked again on the server.

- Aces are vMenu's renamed: `vMenu.X` is `nMenu.X` (`nMenu.OnlinePlayers.Kick`, `nMenu.VehicleOptions.God`...).
- `nMenu.Everything` grants everything, `nMenu.<Group>.All` a whole group. `nMenu.DontKickMe` and `nMenu.DontBanMe`
  are only given on their own (not by `Everything`).
- Groups: OnlinePlayers, PlayerOptions, VehicleOptions, VehicleSpawner, SavedVehicles, PersonalVehicle,
  PlayerAppearance, TimeOptions, WeatherOptions, WeaponOptions, WeaponLoadouts, MiscSettings (no `.Menu`, on purpose,
  as vMenu), VoiceChat; singles: Staff, NoClip, DontKickMe, DontBanMe.
- Weapon and vehicle class permissions are GTA VI's: `nMenu.WeaponOptions.<Weapon>` for the 97 weapons
  (`nMenu.WeaponOptions.Duke1922Pistol`...) and `nMenu.VehicleSpawner.<Class>` for the 21 classes
  (`Supercars`, `MuscleCars`, `Aircraft`...). `permissions.cfg` lists them all.
- `setr nmenu_use_permissions false`: everyone gets everything except the staff actions (summon, kill, kick, bans,
  identifiers, PM watch, staff voice channel), which still need their aces.
- `setr nmenu_menu_staff_only true`: only `nMenu.Staff` can open the menu.

### Convars

`permissions.cfg` sets them all with vMenu's defaults (`setr`, so clients see them). Used by nMenu:

| Convar | Default | Meaning |
| --- | --- | --- |
| `nmenu_use_permissions` | true | Use aces (see above) |
| `nmenu_menu_staff_only` | false | Only staff can open the menu |
| `nmenu_menu_toggle_key`, `nmenu_noclip_toggle_key` | M, F2 | Default keys (key mapping names) |
| `nmenu_teleport_to_wp_keybind_key` | F7 | Teleport-to-waypoint key (a key name, not vMenu's GTA V control number); players turn it on in Misc Settings |
| `nmenu_keep_spawned_vehicles_persistent` | false | Keep players' spawned vehicles after they leave |
| `nmenu_vehicle_spawn_delay` | 5 | Seconds between spawns (bypass: `VehicleSpawner.BypassRateLimit`) |
| `nmenu_log_ban_actions`, `nmenu_log_kick_actions` | true | Log bans and kicks to the server console |
| `nmenu_default_ban_message_information` | | Added to every ban message |
| `nmenu_server_info_message`, `nmenu_server_info_website_url` | | Shown in About nMenu |
| `nmenu_disable_spawning_as_default_character` | false | Don't put players' default MP character on when they join or respawn |
| `nmenu_player_names_distance` | 500.0 | Overhead names distance (metres) |
| `nmenu_enable_weather_sync` | true | nMenu owns the weather (false: leave it to another resource) |
| `nmenu_enable_dynamic_weather`, `nmenu_dynamic_weather_timer` | true, 15 | Weather changes by itself every N minutes |
| `nmenu_current_weather` | am_clear | Starting weather (GTA VI names: `shared/config.lua`) |
| `nmenu_weather_change_duration` | 30 | Seconds a weather change blends over |
| `nmenu_enable_snow` | false | Snow on the ground at start |
| `nmenu_enable_time_sync` | true | nMenu owns the clock |
| `nmenu_freeze_time`, `nmenu_current_hour`, `nmenu_current_minute` | false, 7, 0 | Starting clock |
| `nmenu_ingame_minute_duration` | 2000 | Real milliseconds per in-game minute |
| `nmenu_sync_to_machine_time` | false | Follow the server machine's clock |
| `nmenu_override_voicechat_default_range` | 0.0 | Talking range at join (only without roam-voice) |

vMenu convars for things Roam or GTA VI doesn't have are in `permissions.cfg` commented out with the reason.

## What's in it

Main menu, as vMenu: Online Players, Banned Players, Player Related Options, Vehicle Related Options, World Related
Options, Voice Chat Settings, Misc Settings, About nMenu.

| Menu | Options | GTA VI code from |
| --- | --- | --- |
| Online Players | private message (staff with `SeePrivateMessages` see copies), teleport to player (into their vehicle when a seat is free), waypoint (a map blip), spectate (players in range), summon, kill, kick, temp ban (1 hour to 30 days), perm ban, identifiers; DontKickMe/DontBanMe honoured | trainer travel.rs (teleport), cam.rs (spectate camera) |
| Banned Players | list, details, unban; bans persist in the server KVP and are refused at connect | |
| Player Options | god mode, unlimited stamina, fast run, fast swim, no ragdoll, never wanted, clear wanted level, everyone ignores player, stay in vehicle, heal, armor, clean/dry/wet clothes, clear blood, suicide, vehicle autopilot (waypoint, wander, stop), freeze | features.rs |
| Vehicle Options | god mode (+ engine/visual/wheels/ramp/auto repair), repair, keep clean, wash, Mod Menu (presets + every part slot), Vehicle Colors (GTA VI paint slots), Liveries (livery parts + number), engine toggle, doors, windows, lights, tires, freeze, power (top speed), bike seatbelt, speed limiter, disable siren, highbeams on honk, engine always on, infinite fuel, plane turbulence, anchor boat, vehicle health display, flip, alarm, cycle seats, destroy engine, delete, license plate text (Roam's SetVehicleNumberPlateText), Remove Tracker (spawned and saved vehicles come without one) | world/vehicle.rs, garage.rs, plate.rs |
| Vehicle Spawner | spawn by name, spawn inside, replace previous, 21 classes; vehicles are made on the server so everyone sees them | garage.rs (catalogue, classes) |
| Saved Vehicles | save (model + every mod item), spawn, rename, replace, delete (KVP) | garage.rs (mods) |
| Personal Vehicle | set, engine, lights, kick passengers, lock doors, doors, horn, alarm, blip | world/vehicle.rs |
| Player Appearance | Ped Customization (clothes and props by type (one per game slot), then the trainer's subtypes and colours; search; take off; Piercings: earrings, earlobe, ear, nose, brow and face, from the save editor's wardrobe catalogue; Worn Items: everything worn, pieces without a list such as NPC earrings too, each can be taken off), Saved Peds (outfits in KVP: wear, edit, clone, rename, replace, delete) | looks.rs, kit_cache.rs |
| MP Ped Customization | Create Character (wardrobe side, start from preset, Worn Items, appearance: face, skin tone, body, eyes, brows, lashes, teeth, facial hair, hair, hairstyle, hair colour, makeup; clothes; props; Body: worn tones, match body to face, body tone, ethnicity filter, upper and lower body sorted by tone, builds, and the 35 body controls (shape, muscle, weight) at the game's own steps), save, Saved Characters (spawn, edit (puts the character on, then Save Changes or Save As New Character), default character, clone, rename, replace, delete). Each change is also stored as the story character's wardrobe appearance (the trainer's sync_appearance), so the game doesn't put the old one back. The character you last saved or spawned becomes your default, and you join and respawn as it (`nmenu_disable_spawning_as_default_character` turns joining as it off) | looks.rs, kit_cache.rs, creator.rs, creator_tools.rs and catalog.rs (match_body, builds, body controls) |
| Weapon Options | get all, remove all, unlimited ammo, no reload, set all ammo, refill all, spawn by name, 12 groups of weapons, each: get/equip, remove, refill, weapon mods by part | weapons.rs, weapon_mods.rs |
| Weapon Loadouts | save, equip, equip on respawn, rename, replace, delete (KVP) | weapons.rs |
| Time Options | freeze, presets, custom hour and minute (server-authoritative) | world.rs |
| Weather Options | dynamic weather, snow, 18 GTA VI weather types (server-authoritative) | world.rs |
| Voice Chat Settings | enable voice, show current speaker, proximity (roam-voice's ranges when it runs), channels 1-4 and staff channel | |
| Misc Settings | teleport to waypoint (+ keybind), to coordinates, locations (114 spots by area + the server's own list), save location (server list), noclip, speedometer km/h / mph, coordinates, location, time, join/quit and death notifications, night and thermal vision, location blips, player names, player blips, restore appearance, restore weapons, drift mode, clear area, save personal settings | travel.rs, world.json (locations) |
| About nMenu | version, credits, server info | |

### How it fits Roam

- **Shared things are real:** vehicles are created on the server (client-created entities are local in Roam); time and
  weather are owned by the server and replicated in `GlobalState.nMenuWorld`; staff actions run through the server.
  Nothing slows or pauses the simulation.
- **The player's look** is changed with GTA VI's outfit collections and the async apply, as the trainer does; Roam.asi
  syncs the worn look to other players. Mod items, plates and lights of driven vehicles are synced by Roam's vehicle
  sync.
- **Settings and saves** live in the player's KVP for that server, as vMenu's; bans and server locations on the
  server.
- **Text input** (names, plates, messages) is a small NUI box, since GTA VI has no on-screen keyboard for scripts.
  Notifications are drawn by nMenu.

## Not yet supported

| vMenu feature | Why |
| --- | --- |
| Invisible (player and vehicle) | Roam doesn't sync visibility; it would only hide you from yourself |
| Super jump | No GTA VI native |
| Set wanted level (raising it) | No GTA VI native; only clearing is offered |
| Set blood level | GTA VI's blood damage packs aren't known yet |
| Player scenarios | GTA VI's scenario names aren't known yet |
| License plate type | No native sets it in GTA VI |
| Vehicle extras (components), BypassExtraDamage | No extras natives in GTA VI |
| Neon underglow | No neon natives |
| Torque multiplier | No native (power is GTA VI's top speed modifier) |
| No bike helmet | GTA VI's helmet config flag isn't known yet |
| Flares, plane bombs | No known natives |
| Addon vehicles, addon peds, spawn as ped model | Roam can't add models and has no SetPlayerModel |
| Toggle stance, exclusive driver | No known natives |
| Blackout, vehicle blackout | No GTA VI native |
| Remove / randomize clouds | GTA VI's cloud natives aren't understood yet |
| Connection options (quit session, rejoin) | Roam gives scripts no way to leave or rejoin |
| Entity spawner, developer tools (entity outlines...) | Roam clients can't enumerate entities yet |
| Face shape sliders, heritage window | GTA VI faces are whole head kits; presets stand in for parents |
| Extended body range and custom height | Going past the game's own body-control steps, and height, write engine memory (the trainer's body_range.rs), which Roam's scripting doesn't offer. The controls at the game's own steps are in Body > Body Controls |
| PVP mode, recording options, themes, cheat auto-ban | GTA V-only or untested on GTA VI |

Partial: spectating works only for players in range of your game (Roam doesn't stream players farther away); "Set
Waypoint" places a map blip (no native sets the waypoint); "Show Location" shows your direction and the nearest known
location (no street names for scripts); personal vehicle engine, lights, doors and horn act on the car in your game,
so they work while you are its simulating owner (near it); lock and alarm go through the server and work on vehicles
you spawned with nMenu; weapon loadouts save weapons (not their mods).

## Data

`data/*.json` is generated, from the user's own game data:

```
python -I tools/gen_data.py        # vehicles, weapons, weapon mods, locations, vehicle part names (save editor + trainer data)
python -I tools/gen_appearance.py  # data/appearance.json: the wardrobe (the trainer's kits and creator catalogues)
python -I tools/gen_permissions.py # permissions.cfg from vMenu's permissions.cfg
```

The wardrobe includes the story characters' shop clothes (the trainer's Lucia list for the female side, Jason's for
the male side) and NPC-owned pieces, which nMenu streams from a donor NPC model when the game needs it. Whether every
shop piece fits the ambient body models Roam players use is still to be checked in game.

## Development checks

No game is needed for these:

```
cd tools/luaparse && cargo build --release && cd ../..
python -I tools/check.py           # every file compiles as Lua 5.4; every native and runtime function called exists
                                   # on its side (roam-client-scripting / roam-scripting); native arities
tools/luaparse/target/release/luaparse --run tools/sim.lua <nMenu dir> <roam-client-scripting>/src/nativeui.lua
                                   # builds every menu with every permission on stubbed natives (Roam's real
                                   # nativeui.lua), opens every submenu, runs every item, and runs the server events
```
