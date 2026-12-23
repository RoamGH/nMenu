"""Builds nMenu's appearance catalogue (data/appearance.json) for Player Appearance and MP Ped Customization.

    python -I tools/gen_appearance.py [KITS_TXT] [CREATOR_JSON]

KITS_TXT is gta6-trainer-kits.txt and CREATOR_JSON gta6-trainer-creator.json, both written by GTA VI Save Editor from
the player's own game files (defaults: %LOCALAPPDATA%/VODKA/mods, where the trainer keeps them). Roam.asi's packed
looks catalogue (roam-asi/src/looks/catalog.bin) is made from the same creator file.

A look in GTA VI is a list of kit keys (item | state << 32): faces, eyes, hair, makeup, body skin, the 35 face and
body shape controls, and every piece of clothing (roam-docs/spec/CHARACTER.md section 5). The file keeps:

  states    the distinct state words; every piece refers to one by index (keys don't fit JSON numbers whole)
  slots     each look kind's game slot (the catalogue's names), and the hair-extra and hair-colour layers
  female /  the wardrobe pieces by kind, [item, state index, name, slot]: the trainer's Lucia list for female
  male      characters and its Jason list for male ones; the story characters' own pieces ("(own)") are left out,
            since Roam players are never Jason or Lucia. Faces, skin tones and body pieces add [tone, tags]: the
            tone's number (1-6, 0 unknown) and a bit per ethnicity group; body pieces then add [model, normal] (hex),
            which "Match body to face" uses to keep the closest variant (the trainer's match_body)
  tones /   the six tone names and the ethnicity group names (the catalogue's meta)
  groups
  builds    body builds by gender: name, ethnicity tag and the shape-control items it puts on (state 0x44E21C90)
  sliders   the shape controls: name, layer and the option items (state 0x44E21C90)
  sets      items that go on as several keys together
  cosmetic  the makeup items (putting makeup on takes the old makeup off, as the trainer does)
  presets   whole-face starting points by gender (the catalogue's tagged character presets)
  npc       for pieces that NPC models own: a donor model and its named outfit, so a refused piece can be streamed
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', 'data', 'appearance.json')
MODS = os.path.join(os.environ.get('LOCALAPPDATA', os.path.expanduser('~/AppData/Local')), 'VODKA', 'mods')
KITS = sys.argv[1] if len(sys.argv) > 1 else os.path.join(MODS, 'gta6-trainer-kits.txt')
CREATOR = sys.argv[2] if len(sys.argv) > 2 else os.path.join(MODS, 'gta6-trainer-creator.json')

GENDER = {'lucia': 'female', 'jason': 'male'}
KINDS = ['heads', 'skintone', 'bodyuppers', 'bodylowers', 'eyes', 'eyecaps', 'brows', 'lashes', 'teeth', 'hair',
         'barber', 'haircolour', 'beard', 'makeup', 'tops', 'bottoms', 'shoes', 'underwear', 'bags', 'other', 'hats',
         'glasses', 'jewellery']
SHAPE_STATE = 0x44E21C90
HAIR_EXTRA = 0x5438003C
HAIR_COLOUR = 0x83BC550A
MAX_DONORS = 2


def main():
    with open(CREATOR, encoding='utf-8') as f:
        cat = json.load(f)
    garments = {int(k): v for k, v in cat['garments'].items()}
    slots = {int(k): v for k, v in cat['slots'].items()}

    def slot_of(item):
        return garments.get(item) or slots.get(item) or 0

    states = []
    state_index = {}

    def si(state):
        if state not in state_index:
            state_index[state] = len(states)
            states.append(state)
        return state_index[state]

    si(SHAPE_STATE)
    tones = cat['tones']
    groups = cat['groups']
    meta = cat['meta']
    WHO = {'female': 'lucia', 'male': 'jason'}

    def tagged(g, item, state):
        m = meta.get('%s-%016x' % (WHO[g], (state << 32) | item))
        if not m:
            return None
        tone = tones.index(m['tone']) + 1 if m.get('tone') in tones else 0
        mask = 0
        for t in m.get('tags') or []:
            if t in groups:
                mask |= 1 << groups.index(t)
        return tone, mask, m.get('model') or 0, m.get('normal') or 0
    pieces = {'female': {}, 'male': {}}
    seen = set()
    used_items = set()
    with open(KITS, encoding='utf-8') as f:
        for line in f:
            if line.startswith('#'):
                continue
            p = line.rstrip('\n').split(' ', 4)
            if len(p) < 5:
                continue
            kind, who, item, state, name = p
            if who not in GENDER or kind not in KINDS or name.startswith('(own)'):
                continue
            item, state = int(item, 16), int(state, 16)
            g = GENDER[who]
            if (g, item, state) in seen:
                continue
            seen.add((g, item, state))
            entry = [item, si(state), name, slot_of(item)]
            if kind in ('heads', 'skintone', 'bodyuppers', 'bodylowers'):
                t = tagged(g, item, state)
                tone, mask, model, normal = t or (0, 0, 0, 0)
                entry += [tone, mask]
                if kind in ('bodyuppers', 'bodylowers'):
                    entry += ['%016X' % model, '%016X' % normal]
            pieces[g].setdefault(kind, []).append(entry)
            used_items.add(item)
    for g in pieces.values():
        for lst in g.values():
            lst.sort(key=lambda k: k[2].lower())

    sliders = []
    for s in cat['sliders']:
        sliders.append({'name': s['name'], 'layer': s['layer'],
                        'options': [o['item'] for o in s['options']], 'amounts': [o['amount'] for o in s['options']]})
        used_items.update(o['item'] for o in s['options'])

    def split(key):
        return [key & 0xFFFFFFFF, si(key >> 32)]

    sets = {}
    for item, keys in cat['sets'].items():
        if int(item) in used_items:
            sets[item] = [split(k) for k in keys]
            used_items.update(k & 0xFFFFFFFF for k in keys)

    presets = {'female': [], 'male': []}
    for p in cat['presets']:
        g = GENDER.get(p.get('who'))
        # Tagged presets are the catalogue's character faces; untagged ones are whole NPC looks (left out: size).
        if not g or not p.get('tag') or p['name'].startswith('(own)') or p['name'] in ('Lucia', 'Jason'):
            continue
        presets[g].append({'name': p['name'], 'tag': p.get('tag') or '', 'pieces': [split(k) for k in p['pieces']]})
        used_items.update(k & 0xFFFFFFFF for k in p['pieces'])
    for lst in presets.values():
        lst.sort(key=lambda p: (p['tag'], p['name'].lower()))

    # Body builds (the trainer's "pick a build"): shape-control sets, one per catalogue build, duplicates dropped.
    builds = {'female': [], 'male': []}
    seen_builds = set()
    for b in cat['builds']:
        g = GENDER.get(b.get('who'))
        if not g or b['name'].startswith('(own)'):
            continue
        items_ = sorted({k & 0xFFFFFFFF for k in b['pieces'] if (k >> 32) == SHAPE_STATE})
        if not items_ or (g, tuple(items_)) in seen_builds:
            continue
        seen_builds.add((g, tuple(items_)))
        builds[g].append({'name': b['name'], 'tag': b.get('tag') or '', 'items': items_})
    for lst in builds.values():
        lst.sort(key=lambda b: (b['tag'], b['name'].lower()))

    # Donor models for NPC-owned pieces (kit_cache.rs: a named outfit of a model that owns the item).
    models = cat['npcModels']
    sources = cat['npcSources']
    outfits = cat['npcOutfits']
    model_out, model_index, npc = [], {}, {}
    for item in sorted(used_items):
        src = sources.get(str(item))
        if not src:
            continue
        names = outfits.get(str(item)) or []
        donors = []
        for i, n in enumerate(src):
            if n >= len(models) or not models[n]:
                continue
            name = names[i] if i < len(names) else 0
            if n not in model_index:
                model_index[n] = len(model_out)
                model_out.append('0x%016X' % models[n])
            donors.append([model_index[n], name])
            if len(donors) >= MAX_DONORS:
                break
        if donors:
            npc[str(item)] = donors

    out = {
        'version': 1,
        'states': states,
        'slots': {k: v for k, v in cat['names'].items()},
        'hairExtra': HAIR_EXTRA,
        'hairColour': HAIR_COLOUR,
        'cosmetic': sorted(cat['cosmetic']),
        'female': pieces['female'],
        'male': pieces['male'],
        'sliders': sliders,
        'sets': sets,
        'presets': presets,
        'tones': tones,
        'groups': groups,
        'builds': builds,
        'npc': {'models': model_out, 'sources': npc},
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(out, f, ensure_ascii=False, separators=(',', ':'))
        f.write('\n')
    counts = {g: sum(len(v) for v in pieces[g].values()) for g in pieces}
    print('wrote', os.path.relpath(OUT), os.path.getsize(OUT), 'bytes;', counts, len(sliders), 'sliders,',
          {g: len(v) for g, v in presets.items()}, 'presets,', {g: len(v) for g, v in builds.items()}, 'builds,', len(npc), 'NPC pieces from', len(model_out), 'models')


if __name__ == '__main__':
    main()
