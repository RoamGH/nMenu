"""Builds nMenu's catalogue files (data/*.json) from GTA VI Save Editor's data and the gta6-trainer's name tables.

    python -I tools/gen_data.py [EDITOR_DATA_DIR] [TRAINER_DATA_DIR]

EDITOR_DATA_DIR defaults to the editor's src/Gta6SaveEditor.Core/Data, TRAINER_DATA_DIR to its mods/trainer/data.
Outputs (all JSON, read at runtime with LoadResourceFile):

  data/vehicles.json      vehicle spawner: classes in menu order, each model's name, label and class
  data/weapons.json       weapon options: 12 groups, each weapon's spec hash, label, group, permission name, family
  data/weapon_mods.json   weapon components: per weapon family, its mods (hash, part, label); slot part names
  data/locations.json     misc settings > teleport locations: the editor's 114 spots, by area
  data/vehicle_mods.json  vehicle mod menu: part names by item hash (the game's own names), slot list
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'data')
EDITOR = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
    '~/.t3/projects/gta6saveeditor/src/Gta6SaveEditor.Core/Data')
TRAINER = sys.argv[2] if len(sys.argv) > 2 else os.path.expanduser('~/.t3/projects/gta6saveeditor/mods/trainer/data')


def load(path):
    with open(path, encoding='utf-8') as f:
        return json.load(f)


def text(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def joaat(s):
    h = 0
    for b in s.lower().encode():
        h = (h + b) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    return (h + (h << 15)) & 0xFFFFFFFF


def write(name, data):
    path = os.path.join(OUT, name)
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'), sort_keys=True)
        f.write('\n')
    print('wrote', os.path.relpath(path), os.path.getsize(path), 'bytes')


def tokens(blob, prefix):
    return sorted(set(re.findall(r'\b' + prefix + r'[a-z0-9_]+', blob)))


def camel(label):
    """A permission-safe name: 'W-10 SMG' -> 'W10SMG'."""
    return re.sub(r'[^A-Za-z0-9]', '', label.title().replace("'", ''))


# Vehicles ------------------------------------------------------------------------------------------------------------
# The trainer's class order (garage.rs CLASSES); trains are left out, as there: they run on track setups.
CLASSES = ['Supercars', 'Sports', 'Coupes', 'Sedans', 'Muscle Cars', 'SUVs', 'Pickups', 'Off-Road Vehicles', 'Vans',
           'Bikes', 'Utility', 'Industrial', 'Trucks', 'Transport Vehicles', 'Emergency', 'Military',
           'Other land vehicles', 'Trailers', 'Aircraft', 'Watercraft', 'Unclassified']


def vehicles():
    cars = load(os.path.join(EDITOR, 'cars.json'))
    out = []
    for m in cars['models']:
        if not m.get('name') or m.get('class') not in CLASSES:
            continue
        out.append({'name': m['name'], 'label': m.get('label') or m['name'], 'class': m['class'],
                    'item': m.get('item', '')})
    out.sort(key=lambda c: (CLASSES.index(c['class']), c['label'], c['name']))
    # Shared names in a class (two ambulances) get their model name, as the trainer does.
    for c in out:
        same = [d for d in out if d['class'] == c['class'] and d['label'] == c['label']]
        if len(same) > 1:
            c['label'] = '%s (%s)' % (c['label'], c['name'])
    classes = [{'name': c, 'perm': camel(c)} for c in CLASSES if any(v['class'] == c for v in out)]
    write('vehicles.json', {'classes': classes, 'models': out})


# Weapons -------------------------------------------------------------------------------------------------------------
GROUPS = [('Pistols', ['pistol']), ('Revolvers', ['revolver']), ('SMGs', ['smg']), ('Shotguns', ['shotgun']),
          ('Assault Rifles', ['assault_rifle']), ('Rifles', ['tactical_rifle', 'small_game_rifle']),
          ('Sniper Rifles', ['sniper_rifle']), ('Machine Guns', ['machine_gun']), ('Launchers', ['launcher']),
          ('Throwables', ['thrown']), ('Melee', ['melee']), ('Special', ['special'])]
# weapons.rs NAMED: names for weapons the editor's labels leave blank or share.
NAMED = {
    'weaponspec_thrown_bomb_default': 'Sticky Bomb', 'weaponspec_thrown_grenade_default': 'Grenade',
    'weaponspec_thrown_flashbang_default': 'Flash Grenade', 'weaponspec_thrown_molotov_default': 'Molotov',
    'weaponspec_launched_rpg_homing': 'H-AT Launcher (homing)', 'weaponspec_melee_bat_metal': 'Baseball Bat (metal)',
    'weaponspec_melee_knife_diver': 'Knife (diver)', 'weaponspec_melee_knife_edc': 'Knife (EDC)',
    'weaponspec_melee_knife_fixed': 'Knife (fixed blade)', 'weaponspec_melee_baton_default': 'Nightstick',
    'weaponspec_melee_crowbar_01a': 'Crowbar', 'weaponspec_melee_knuckle_default': 'Knuckle Duster',
    'weaponspec_melee_machete_default': 'Machete', 'weaponspec_melee_poolcue_default': 'Pool Cue',
    'weaponspec_melee_shovel_01a': 'Shovel', 'weaponspec_melee_shovel_02a': 'Shovel 2',
    'weaponspec_melee_spade_01a': 'Spade', 'weaponspec_melee_spade_02a': 'Spade 2',
    'weaponspec_melee_sledgehammer_01a': 'Sledgehammer',
}


def family(name):
    t = name.split('_')
    return '%s_%s' % (t[1], t[2]) if len(t) >= 4 else None


def pretty(word):
    word = {'hguard': 'handguard', 'pgrip': 'grip', 'mag': 'magazine', 'fgrip': 'foregrip'}.get(word, word)
    return word[:1].upper() + word[1:]


def weapons():
    labels = load(os.path.join(EDITOR, 'labels.json'))
    blob = text(os.path.join(EDITOR, 'names.json')) + text(os.path.join(EDITOR, 'guns.json'))
    specs = {joaat(s): s for s in tokens(blob, 'weaponspec_')}
    named = {joaat(k): v for k, v in NAMED.items()}
    out = []
    for key, l in labels['weapons'].items():
        h = int(key, 16)
        group = next((i for i, (_, kinds) in enumerate(GROUPS) if l['type'] in kinds), None)
        label = named.get(h) or l['long']
        if group is None or not label:
            continue
        spec = specs.get(h, '')
        out.append({'hash': h, 'label': label, 'group': group, 'spec': spec, 'family': family(spec) if spec else None})
    out.sort(key=lambda w: (w['group'], w['label'], w['hash']))
    seen = {}
    for w in out:
        k = (w['group'], w['label'])
        seen[k] = seen.get(k, 0) + 1
        if seen[k] > 1:
            w['label'] = '%s %d' % (w['label'], seen[k])
    perms = set()
    for w in out:
        p = camel(w['label'])
        while p in perms:
            p += 'X'
        perms.add(p)
        w['perm'] = p
    write('weapons.json', {'groups': [g for g, _ in GROUPS], 'weapons': out})

    # Weapon mods (weapon_mods.rs): mods by weapon family, from the names in names.json and guns.json; a mod is kept
    # when its name ends in a number or a label names it. Names: the game's (trainer data/weapon_mods.json), else
    # labels.json's items.
    item_labels = {int(k, 16): v for k, v in labels['items'].items()}
    game = {int(k, 16): v for k, v in load(os.path.join(TRAINER, 'weapon_mods.json')).items()}
    item_labels.update(game)
    fams = {}
    for name in tokens(blob, 'weaponmod_'):
        h = joaat(name)
        numbered = name.rsplit('_', 1)[-1].isdigit()
        fam = family(name)
        if not fam or not (numbered or h in item_labels):
            continue
        t = name.split('_')
        fams.setdefault(fam, []).append({'hash': h, 'part': pretty(t[3]),
                                         'label': item_labels.get(h, ' '.join(t[4:]))})
    for lst in fams.values():
        lst.sort(key=lambda m: (m['part'], m['label'], m['hash']))
    slots = {}
    for s in tokens(blob, 'slotid_weaponmod_'):
        t = s.split('_')
        if len(t) < 5:
            continue
        extra = [w for w in t[5:] if w != 'default']
        slots[str(joaat(s))] = pretty(t[4]) + (' (%s)' % ' '.join(extra) if extra else '')
    write('weapon_mods.json', {'families': fams, 'slots': slots, 'names': {str(k): v for k, v in game.items()}})


# Teleport locations -------------------------------------------------------------------------------------------------
AREAS = ['Vice City', 'Leonida Keys', 'Port Gellhorn', 'Central Leonida', 'West Leonida', 'North Leonida']


def locations():
    world = load(os.path.join(EDITOR, 'world.json'))
    spots = []
    for s in world['spots']:
        if not (abs(s['x']) < 50000 and abs(s['y']) < 50000 and abs(s['z']) < 10000):
            continue
        name = s['name'] or 'Save spot'
        label = name if not s['n'] else '%s %d' % (name, s['n'])
        spots.append({'area': s['area'], 'label': label, 'ground': s['kind'] == 'ground',
                      'x': round(s['x'], 3), 'y': round(s['y'], 3), 'z': round(s['z'], 3), 'sort': (name, s['n'])})
    spots.sort(key=lambda s: s.pop('sort'))
    write('locations.json', {'areas': AREAS, 'spots': spots})


# Vehicle mods --------------------------------------------------------------------------------------------------------
# garage.rs SLOTS / SLOT_LABELS: part slots by name (hash = joaat of the name).
SLOTS = [
    ('manufacturer_paint', 'Paint'), ('manufacturer_paint_type', 'Paint type'),
    ('paynspray_paint', "Pay 'n' Spray paint"), ('livery', 'Livery'), ('respray_ext_bonnet', 'Bonnet colour'),
    ('respray_ext_bumper_f', 'Front bumper colour'), ('respray_ext_bumper_r', 'Rear bumper colour'),
    ('respray_ext_mirrors', 'Mirror colour'), ('respray_ext_roof', 'Roof colour'),
    ('respray_ext_roof_colour', 'Roof colour (2)'), ('respray_ext_spoiler_body', 'Spoiler colour'),
    ('respray_ext_trim1', 'Trim colour'), ('respray_chs_frame', 'Frame colour'),
    ('respray_eng_exh_tips', 'Exhaust tip colour'), ('respray_int_stitching', 'Stitching colour'),
    ('respray_wheel_brake_caliper', 'Brake caliper colour'), ('rims', 'Rims'), ('wheel_rim_size', 'Rim size'),
    ('tyre_presets', 'Tyres'), ('tyres_sidewall_sticker', 'Tyre lettering'), ('brakediscs', 'Brake discs'),
    ('body_kit', 'Body kit'), ('bonnet', 'Bonnet'), ('bonnet_catches', 'Bonnet catches'),
    ('bumper_f', 'Front bumper'), ('bumper_r', 'Rear bumper'), ('splitter', 'Splitter'), ('spoiler', 'Spoiler'),
    ('roof', 'Roof'), ('roof_attachments', 'Roof attachments'), ('aerials', 'Aerials'), ('intakes', 'Intakes'),
    ('exhaust', 'Exhaust'), ('exhaust_vfx', 'Exhaust effects'), ('light_tint_front', 'Headlight tint'),
    ('manufacturer_window_tints', 'Window tint'), ('plate_base', 'Plate'), ('plate_front_rear', 'Plate mounts'),
    ('plaques', 'Plaques'), ('seats', 'Seats'), ('steering', 'Steering wheel'), ('interior_shifter_head', 'Shifter'),
    ('truckbed_accessories', 'Truck bed'), ('restoration_bumper_f', 'Front bumper restoration'),
    ('restoration_bumper_r', 'Rear bumper restoration'), ('restoration_chassis', 'Chassis restoration'),
    ('restoration_trim', 'Trim restoration'), ('engine', 'Engine'), ('transmission', 'Transmission'),
    ('suspension', 'Suspension'), ('boost', 'Boost'), ('kits', 'Kits'),
]


def vehicle_mods():
    labels = load(os.path.join(EDITOR, 'labels.json'))
    names = {k.lower(): v for k, v in labels['items'].items()}
    names.update({k.lower(): v for k, v in load(os.path.join(TRAINER, 'vehicle_mods.json')).items()})
    # Keys as decimal strings: Lua reads the hash a native returns as an integer.
    write('vehicle_mods.json', {'slots': [{'name': n, 'label': l, 'hash': joaat(n)} for n, l in SLOTS],
                                'names': {str(int(k, 16)): v for k, v in names.items()}})


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    vehicles()
    weapons()
    locations()
    vehicle_mods()
