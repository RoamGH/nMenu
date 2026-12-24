"""Builds nMenu's permissions.cfg from vMenu's permissions.cfg.

    python -I tools/gen_permissions.py [VMENU_PERMISSIONS_CFG]

Default input: %TEMP%/vmenu-ref/permissions.cfg (vMenu's file, https://github.com/TomGrobbe/vMenu). The output keeps
vMenu's layout, comments and defaults with these changes:

- vMenu.* aces become nMenu.*, vmenu_* convars nmenu_*.
- The weapon and vehicle class permissions are GTA VI's (data/weapons.json, data/vehicles.json), not GTA V's.
- Convars for things Roam or GTA VI doesn't have are commented out with the reason; so are aces for options nMenu
  can't offer (they stay harmless if granted).
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.environ.get('TEMP', '/tmp'), 'vmenu-ref', 'permissions.cfg')

# nMenu's own options (not in vMenu): each ace goes after the vMenu ace named here, with a note.
NMENU_ACES = {
    'VehicleOptions.ChangePlate': [('VehicleOptions.RemoveTracker', 'nMenu only: Remove Tracker (the trainer\'s)')],
}
UNSUPPORTED_ACES = {
    'PlayerOptions.Invisible': 'Roam does not sync visibility, so an invisible player would only be invisible to themselves',
    'PlayerOptions.Superjump': 'GTA VI has no super jump native',
    'PlayerOptions.SetBlood': 'GTA VI\'s blood damage packs are not known yet',
    'PlayerOptions.Scenarios': 'GTA VI\'s scenario names are not known yet',
    'VehicleOptions.Components': 'GTA VI has no vehicle extras natives',
    'VehicleOptions.Invisible': 'Roam does not sync visibility',
    'VehicleOptions.TorqueMultiplier': 'GTA VI has no torque multiplier native',
    'VehicleOptions.NoHelmet': 'GTA VI\'s helmet config flag is not known yet',
    'VehicleOptions.Underglow': 'GTA VI has no neon natives',
    'VehicleOptions.Flares': 'no GTA VI native for vehicle countermeasures is known',
    'VehicleOptions.PlaneBombs': 'no GTA VI native for plane bombs is known',
    'VehicleOptions.BypassExtraDamage': 'vehicle extras are not supported',
    'VehicleSpawner.Addon': 'Roam can\'t add new vehicle models',
    'PersonalVehicle.ToggleStance': 'GTA VI has no stance native',
    'PersonalVehicle.ExclusiveDriver': 'no per-player door lock native is known in GTA VI',
    'PlayerAppearance.SpawnNew': 'Roam has no SetPlayerModel',
    'PlayerAppearance.AddonPeds': 'Roam has no SetPlayerModel and can\'t add ped models',
    'WeatherOptions.Blackout': 'GTA VI has no blackout native',
    'WeatherOptions.VehBlackout': 'GTA VI has no blackout native',
    'WeatherOptions.RemoveClouds': 'GTA VI\'s cloud natives are not understood yet',
    'WeatherOptions.RandomizeClouds': 'GTA VI\'s cloud natives are not understood yet',
    'MiscSettings.ConnectionMenu': 'Roam gives scripts no way to leave or rejoin the session',
    'MiscSettings.EntitySpawner': 'not yet supported (no entity enumeration on Roam clients)',
    'MiscSettings.DevTools': 'not yet supported (no entity enumeration on Roam clients)',
}
PARTIAL_ACES = {
    'PlayerOptions.SetWanted': 'on Roam only clearing the wanted level (GTA VI gives scripts no way to raise it)',
    'PlayerOptions.FastRun': 'GTA VI\'s move rate override (no sprint multiplier native)',
    'PlayerOptions.FastSwim': 'GTA VI\'s move rate override (no swim multiplier native)',
    'VehicleOptions.PowerMultiplier': 'GTA VI\'s top speed modifier (no power multiplier native)',
    'OnlinePlayers.Waypoint': 'a map blip at the player (GTA VI gives scripts no way to set the waypoint)',
    'OnlinePlayers.Spectate': 'only players in range of your game',
    'MiscSettings.ShowLocation': 'direction and nearest known location (GTA VI gives scripts no street names)',
}
DROPPED_CONVARS = {
    'vmenu_disable_player_stats_setup': 'GTA V stats',
    'vmenu_theme': 'Roam\'s NativeUI has one style',
    'vmenu_keymapping_id': 'Roam keeps key mappings per resource and command',
    'vmenu_auto_ban_cheaters': 'nMenu has no cheat detection',
    'vmenu_auto_ban_cheaters_ban_message': 'nMenu has no cheat detection',
    'vmenu_use_els_compatibility_mode': 'nMenu only touches sirens when Disable Siren is on',
    'vmenu_handle_invisibility': 'invisibility is not supported on Roam',
    'vmenu_quit_session_in_rockstar_editor': 'GTA VI has no Rockstar Editor',
    'vmenu_enable_animals_spawn_menu': 'Roam has no SetPlayerModel',
    'vmenu_pvp_mode': 'not yet supported (GTA VI\'s friendly fire natives are untested)',
    'keep_player_head_props': 'a GTA V ped setting',
    'vmenu_disable_entity_outlines_tool': 'developer tools are not supported yet',
    'vmenu_blackout_enabled': 'GTA VI has no blackout native',
    'vmenu_smooth_time_transitions': 'nMenu sets the clock each in-game minute',
    'vmenu_using_chameleon_colours': 'GTA VI paint is mod items',
    'vmenu_prevent_extras_when_damaged': 'vehicle extras are not supported',
    'vmenu_allowed_engine_damage_for_extra_change': 'vehicle extras are not supported',
    'vmenu_allowed_body_damage_for_extra_change': 'vehicle extras are not supported',
    'vmenu_delete_vehicle_distance': 'nMenu has no DV command',
    'vmenu_mp_ped_preview': 'there is no ped preview on Roam',
}
CONVAR_VALUES = {
    'vmenu_current_weather': ('"am_clear"', 'GTA VI weather names: see nMenu.Weathers in shared/config.lua'),
    'vmenu_teleport_to_wp_keybind_key': ('"F7"', 'a key name (FiveM key mapping names), not a GTA V control number'),
    'vmenu_server_info_message': ('"About this server."', None),
    'vmenu_server_info_website_url': ('""', None),
    'vmenu_default_ban_message_information': ('"Please contact the staff team if you want to appeal this ban."', None),
}


def load(name):
    with open(os.path.join(REPO, 'data', name), encoding='utf-8') as f:
        return json.load(f)


def main():
    with open(SRC, encoding='utf-8') as f:
        lines = f.read().splitlines()
    weapons = load('weapons.json')
    vehicles = load('vehicles.json')
    out = [
        '#############################################################################################',
        '# nMenu permissions and configuration (setr convars and add_ace lines).                    #',
        '# Made from vMenu\'s permissions.cfg by tools/gen_permissions.py. vMenu is by Tom Grobbe:   #',
        '# https://github.com/TomGrobbe/vMenu. See README.md for what is and isn\'t supported.       #',
        '# Use it from server.cfg:  exec resources/nMenu/permissions.cfg  (before ensure nMenu)      #',
        '#############################################################################################',
        '',
    ]
    skipping_weapons = False
    pending = []
    for line in lines:
        # The GTA V weapon list (after its explanation block) and vehicle classes are replaced.
        m = re.match(r'^#\s*add_ace builtin\.everyone "vMenu\.WeaponOptions\.([A-Za-z0-9]+)" allow', line)
        if m and m.group(1) not in ('GetAll', 'RemoveAll', 'UnlimitedAmmo', 'NoReload', 'Spawn', 'SpawnByName',
                                     'SetAllAmmo', 'All', 'Menu'):
            if not skipping_weapons:
                skipping_weapons = True
                group = None
                for w in weapons['weapons']:
                    if w['group'] != group:
                        group = w['group']
                        out.append('# %s' % weapons['groups'][group])
                    out.append('# add_ace builtin.everyone "nMenu.WeaponOptions.%s" allow # %s' % (w['perm'], w['label']))
            continue
        skipping_weapons = False
        m = re.match(r'^#add_ace builtin\.everyone "vMenu\.VehicleSpawner\.([A-Za-z]+)" allow', line)
        if m and m.group(1) not in ('BypassRateLimit', 'DisableReplacePrevious', 'SpawnByName', 'Addon'):
            if m.group(1) == 'Compacts':
                for c in vehicles['classes']:
                    out.append('#add_ace builtin.everyone "nMenu.VehicleSpawner.%s" allow # %s' % (c['perm'], c['name']))
            continue
        # Convars.
        m = re.match(r'^(setr|set)\s+(\S+)\s+(.*)$', line)
        if m:
            name, rest = m.group(2), m.group(3)
            if name in DROPPED_CONVARS:
                out.append('# (not used by nMenu: %s) %s' % (DROPPED_CONVARS[name], line.replace('vmenu_', 'nmenu_')))
                continue
            if name in CONVAR_VALUES:
                value, note = CONVAR_VALUES[name]
                line = '%s %s %s%s' % (m.group(1), name, value, (' # ' + note) if note else '')
            line = line.replace('vmenu_', 'nmenu_')
            out.append(line)
            continue
        # Aces.
        m = re.search(r'"vMenu\.([A-Za-z0-9.]+)"', line)
        if m and 'add_ace' in line:
            perm = m.group(1)
            for extra, note in NMENU_ACES.get(perm, []):
                pending.append(re.sub(r'"vMenu\.[A-Za-z0-9.]+"', '"nMenu.%s"' % extra, line).split(' #')[0] + ' # ' + note)
            line = line.replace('vMenu.', 'nMenu.')
            if perm in UNSUPPORTED_ACES:
                if not line.lstrip().startswith('#'):
                    line = '#' + line
                line = '%s # not supported on Roam: %s' % (line.split(' #')[0] if ' # ' in line else line,
                                                          UNSUPPORTED_ACES[perm])
            elif perm in PARTIAL_ACES:
                line = '%s # %s' % (line, PARTIAL_ACES[perm])
            out.append(line)
            out.extend(pending)
            pending.clear()
            continue
        # Comments and the rest: vMenu's wording, renamed; its docs links point at vMenu.
        line = line.replace('https://docs.vespura.com/vmenu/configuration', 'README.md')
        line = line.replace('https://docs.vespura.com/vmenu/permissions-ref', 'README.md')
        line = line.replace('vMenu', 'nMenu').replace('vmenu_', 'nmenu_')
        line = line.replace('GTA V minute', 'in-game minute').replace('"vMenu:DV"', 'DV')
        line = line.replace('license:4510587c13e0b645eb8d24bc104601792277ab98', 'discord:123456789012345678')
        out.append(line)
    text = '\n'.join(out) + '\n'
    # Identifiers: Roam has steam:, discord: and ip: (no license:). Example lines use steam:.
    text = re.sub(r'^# add_principal identifier\.discord:\d+ (group\.\w+)\n', '', text, flags=re.M)
    path = os.path.join(REPO, 'permissions.cfg')
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write(text)
    aces = len(re.findall(r'add_ace', text))
    print('wrote permissions.cfg: %d add_ace lines, %d convars' % (aces, len(re.findall(r'^setr ', text, re.M))))


if __name__ == '__main__':
    main()
