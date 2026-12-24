-- Player Appearance and MP Ped Customization (vMenu's PlayerAppearance and MpPedCustomization menus), filled with
-- GTA VI's pieces: the trainer's wardrobe catalogue (data/appearance.json, tools/gen_appearance.py), put on with the
-- trainer's outfit transaction (client/lib/looks.lua).
--
-- GTA VI has no head blend, face sliders or drawable indices: a face is a whole head kit, and everything else is a
-- kit too. So "parents" become the catalogue's character presets, and each appearance or clothing group is a list of
-- pieces. Players can't change ped model in Roam (no SetPlayerModel), so pieces come from the catalogue side that
-- fits the player's body (female or male), which can be switched if the guess is wrong.
--
-- Saved outfits (Player Appearance) and saved characters (MP Ped Customization) live in the player's KVP, as vMenu's.

local UI = nMenu.UI
local L = nMenu.Looks
local S = function(key, default) return nMenu.GetSetting(key, default) end

local OUTFIT_PREFIX = 'outfit_'
local CHAR_PREFIX = 'mpped_'

local gender -- the catalogue side the menus use (worked out on first use)

local function catalogue()
    local cat = L.Catalogue()
    if not cat then nMenu.Notify('~r~data/appearance.json is missing (run tools/gen_appearance.py).') end
    return cat
end

local function currentGender()
    if not gender then gender = S('appearance.gender') or L.Gender() end
    return gender
end

local function report(ok, err, what)
    if ok then
        if what then nMenu.Notify(what) end
    else
        nMenu.Notify('~r~' .. tostring(err))
    end
end

-- Search: a menu's lists show only the entries whose name (or group) has the search text.
local function searchRow(menu, what)
    local q = menu._nmSearch
    UI.Button(menu, 'Search', q
        and ('Showing only %s matching "%s". Press Enter to search again; leave it empty to show everything.'):format(what, q)
        or ('Find %s by name.'):format(what), function()
            local text = nMenu.Input('Search ' .. what, q or '', 40)
            text = text and text:gsub('^%s+', ''):gsub('%s+$', '') or ''
            menu._nmSearch = text ~= '' and text or nil
            UI.Refresh(menu)
        end, q and ('"%s"'):format(q) or nil)
end

local function found(menu, ...)
    local q = menu._nmSearch
    if not q then return true end
    q = q:lower()
    for i = 1, select('#', ...) do
        local s = select(i, ...)
        if s and tostring(s):lower():find(q, 1, true) then return true end
    end
    return false
end

-- A list whose names may not fit the row: the description shows the selected one in full and where it is.
local function pieceList(menu, title, labels, full, at, help, onChange, onSelect)
    local function describe(i) return ('%s (%d of %d). %s'):format(full[i] or labels[i] or '', i, #labels, help) end
    return UI.List(menu, title, labels, at, describe(at), function(i, item)
        item:Description(describe(i))
        if onChange then onChange(i, item) end
    end, onSelect)
end

-- The game leaves some presets unnamed ("ped 2a46f54d26bb9102"); they're numbered instead.
local function displayName(name, unnamed)
    if tostring(name):match('^ped %x+$') then
        unnamed.n = unnamed.n + 1
        return 'Unnamed ' .. unnamed.n
    end
    return name
end

-- One list per group: the pieces of that kind; scrolling puts each on (the newest wins while scrolling fast).
-- Returns whether a list was added.
local function kindList(menu, kind, worn)
    local cat = L.Catalogue()
    local list = {}
    for _, e in ipairs(cat[currentGender()][kind] or {}) do
        if found(menu, e[3], L.KINDS[kind]) then list[#list + 1] = e end
    end
    if #list == 0 then return false end
    local labels, at = {}, 1
    for i, e in ipairs(list) do
        labels[i] = e[3]
        if worn[e[1]] and at == 1 then at = i end
    end
    pieceList(menu, L.KINDS[kind], labels, labels, at, 'Scroll to try them on.', function(index)
        local e = list[index]
        if e then L.Queue(L.EntryEdit(kind, e)) end
    end)
    return true
end

local function wornSet()
    local set = {}
    for _, item in ipairs(L.Worn(PlayerPedId()) or {}) do set[item] = true end
    return set
end

local function kindsMenu(kinds)
    return function(menu)
        if not catalogue() then return end
        local worn = wornSet()
        searchRow(menu, 'pieces')
        local any = false
        for _, kind in ipairs(kinds) do any = kindList(menu, kind, worn) or any end
        if not any then
            UI.Disabled(menu, menu._nmSearch and 'No pieces match the search' or 'No pieces for this character')
        end
    end
end

-- Clothing and props by type: one list per game slot (layer). Pieces in different lists are worn together (a
-- jacket over a T-shirt); pieces in one list replace each other. A slot the catalogue's kinds split is one list
-- (dresses share the slot of trousers, bikini bottoms the slot of leggings). Slots not named here are listed under
-- their kind's name.
local SLOT_TYPES = {
    { 0x025DD593, 'T-Shirts & Tanks', 'clothes' },
    { 0xF3C4B861, 'Shirts & Blouses', 'clothes' },
    { 0x106D71BA, 'Hoodies & Sweatshirts', 'clothes' },
    { 0x022BD537, 'Jackets', 'clothes' },
    { 0xF3D6B88D, 'Vests', 'clothes' },
    { 0x3EDC3C10, 'Bras & Bikini Tops', 'clothes' },
    { 0x2D09B655, 'Swimsuits & Bodysuits', 'clothes' },
    { 0x1023711E, 'Unitards & Suits', 'clothes' },
    { 0x7B3AF719, 'Pants, Shorts & Dresses', 'clothes' },
    { 0x75EB6957, 'Leggings & Bikini Bottoms', 'clothes' },
    { 0x69705384, 'Flared Leggings', 'clothes' },
    { 0x74B680FB, 'Socks', 'clothes' },
    { 0x85FC2386, 'Shoes', 'clothes' },
    { 0x9FD13851, 'Body Armor', 'clothes' },
    { 0xA037E99F, 'Hats & Caps', 'props' },
    { 0x54C8D2BE, 'Helmets', 'props' },
    { 0x31EF8D0C, 'Masks', 'props' },
    { 0x671DF70D, 'Glasses', 'props' },
    { 0x1078A25F, 'Headphones & Earbuds', 'props' },
    { 0xA94CDCC3, 'Necklaces & Chains', 'props' },
    { 0x01ADD2EE, 'Watches & Bangles', 'props' },
    { 0x0C065C44, 'Bracelets', 'props' },
    { 0x259C49AF, 'Rings', 'props' },
    { 0xF5DA1B9E, 'Gloves', 'props' },
    { 0x1B2AE76C, 'Earrings', 'piercings' },
    { 0xCC2298F7, 'Earlobe', 'piercings' },
    { 0x3F69BB8E, 'Left Ear', 'piercings' },
    { 0x93D0787E, 'Right Ear', 'piercings' },
    { 0xDF1E409B, 'Nose', 'piercings' },
    { 0xC003799B, 'Left Brow', 'piercings' },
    { 0x5C2426FA, 'Right Brow', 'piercings' },
    { 0x0F327CC6, 'Face', 'piercings' },
}
local PROP_KINDS = {}
for _, kind in ipairs(L.PROPS) do PROP_KINDS[kind] = true end

-- The types of one catalogue side: { slot, name, group, entries (by name) }, in SLOT_TYPES order, then unnamed slots.
local typesOf = {}
local function clothingTypes(g)
    if typesOf[g] then return typesOf[g] end
    local cat = L.Catalogue()
    local bySlot, order, seen = {}, {}, {}
    for _, kind in ipairs(L.CLOTHES) do order[#order + 1] = kind end
    for _, kind in ipairs(L.PROPS) do order[#order + 1] = kind end
    for _, kind in ipairs(order) do
        for _, e in ipairs(cat[g][kind] or {}) do
            local slot = L.Slot(e[1])
            if not seen[e[1]] then
                seen[e[1]] = true
                local t = bySlot[slot]
                if not t then
                    t = { slot = slot, name = L.KINDS[kind], group = PROP_KINDS[kind] and 'props' or 'clothes', entries = {} }
                    bySlot[slot] = t
                end
                t.entries[#t.entries + 1] = e
            end
        end
    end
    local list, named = {}, {}
    for _, st in ipairs(SLOT_TYPES) do
        local t = bySlot[st[1]]
        if t then
            t.name, t.group = st[2], st[3]
            list[#list + 1] = t
        end
        named[st[1]] = true
    end
    local rest = {}
    for slot, t in pairs(bySlot) do
        if not named[slot] then rest[#rest + 1] = t end
    end
    table.sort(rest, function(a, b) return a.name < b.name end)
    for _, t in ipairs(rest) do list[#list + 1] = t end
    for _, t in ipairs(list) do
        table.sort(t.entries, function(a, b) return a[3]:lower() < b[3]:lower() end)
    end
    typesOf[g] = list
    return list
end

-- A type's pieces by subtype, then by colour (the trainer's wardrobe browser, clothing.rs): subtypes from the kit's
-- wardrobe slot and Style, colours from its colour tag (data/appearance.json "garment"). Both sorted by name.
local function subtypesOf(t)
    if t.subs then return t.subs end
    local g = L.Catalogue().garment or { subtypes = {}, colours = {}, items = {} }
    local subs, byName = {}, {}
    for _, e in ipairs(t.entries) do
        local info = g.items[tostring(e[1])]
        local subName = info and g.subtypes[info[1] + 1] or 'Other styles'
        local colourName = info and g.colours[info[2] + 1] or 'Unspecified'
        local sub = byName[subName]
        if not sub then
            sub = { name = subName, entries = {}, colours = {}, byColour = {} }
            byName[subName] = sub
            subs[#subs + 1] = sub
        end
        sub.entries[#sub.entries + 1] = e
        local c = sub.byColour[colourName]
        if not c then
            c = { name = colourName, entries = {} }
            sub.byColour[colourName] = c
            sub.colours[#sub.colours + 1] = c
        end
        c.entries[#c.entries + 1] = e
    end
    table.sort(subs, function(a, b) return a.name < b.name end)
    for _, sub in ipairs(subs) do table.sort(sub.colours, function(a, b) return a.name < b.name end) end
    t.subs = subs
    return subs
end

-- A list of clothing pieces; scrolling puts each on. Starts at a worn one.
local function clothingList(menu, title, entries, worn, help)
    if #entries == 0 then return false end
    local labels, at = {}, 1
    for i, e in ipairs(entries) do
        labels[i] = e[3]
        if worn[e[1]] and at == 1 then at = i end
    end
    pieceList(menu, title, labels, labels, at, help or 'Scroll to try them on.', function(index)
        local e = entries[index]
        if e then L.Queue({ add = L.EntryKeys(e) }) end
    end)
    return true
end

local function wornIn(entries, worn)
    for _, e in ipairs(entries) do
        if worn[e[1]] then return e end
    end
end

local function countLabel(n, wornEntry)
    return wornEntry and ('%d, worn'):format(n) or tostring(n)
end

-- A subtype: every piece, then one list per colour.
local function subtypeMenu(sub)
    return function(menu)
        local worn = wornSet()
        clothingList(menu, 'All Colours', sub.entries, worn)
        for _, c in ipairs(sub.colours) do
            clothingList(menu, c.name, c.entries, worn, ('%s %s. Scroll to try them on.'):format(c.name, sub.name:lower()))
        end
    end
end

-- A type (one game slot): every piece, then its subtypes; a type with one subtype lists its colours here.
local function typeMenu(t)
    return function(menu)
        local worn = wornSet()
        local subs = subtypesOf(t)
        if #subs == 1 then return subtypeMenu(subs[1])(menu) end
        clothingList(menu, 'All ' .. t.name, t.entries, worn)
        for _, sub in ipairs(subs) do
            local _, item = UI.Sub(menu, sub.name, ('%d pieces, by colour.'):format(#sub.entries), subtypeMenu(sub))
            item:RightLabel(countLabel(#sub.entries, wornIn(sub.entries, worn)))
        end
    end
end

-- Clothes and/or props ('clothes', 'props' or both): a submenu per type (then subtype, then colour), then Take Off.
-- A search lists the matching pieces of each type here instead.
local function typesMenu(groups)
    local want = {}
    for _, gname in ipairs(groups) do want[gname] = true end
    return function(menu)
        if not catalogue() then return end
        local worn = wornSet()
        searchRow(menu, 'pieces')
        local present, any = {}, false
        for _, t in ipairs(clothingTypes(currentGender())) do
            if want[t.group] then
                present[#present + 1] = t
                if menu._nmSearch then
                    local list = {}
                    for _, e in ipairs(t.entries) do
                        local g = L.Catalogue().garment
                        local info = g and g.items[tostring(e[1])]
                        if found(menu, e[3], t.name, info and g.subtypes[info[1] + 1], info and g.colours[info[2] + 1]) then
                            list[#list + 1] = e
                        end
                    end
                    any = clothingList(menu, t.name, list, worn, 'Scroll to try them on.') or any
                else
                    any = true
                    local _, item = UI.Sub(menu, t.name, ('%d pieces by style and colour. Pieces of different types are '
                        .. 'worn together; pieces of one type replace each other.'):format(#t.entries), typeMenu(t))
                    item:RightLabel(countLabel(#t.entries, wornIn(t.entries, worn)))
                end
            end
        end
        if not any then
            UI.Disabled(menu, menu._nmSearch and 'No pieces match the search' or 'No pieces for this character')
        end
        if #present > 0 then
            local labels = {}
            for i, t in ipairs(present) do labels[i] = t.name end
            UI.List(menu, 'Take Off', labels, 1, 'Take off what you wear of this type. Press Enter.', nil, function(i)
                local t = present[i]
                if not t then return end
                local on = false
                for _, item in ipairs(L.Worn(PlayerPedId()) or {}) do
                    if L.Slot(item) == t.slot then on = true break end
                end
                if not on then return nMenu.Notify('~r~You are not wearing any ' .. t.name:lower() .. '.') end
                local ok, err = L.Apply({ removeSlots = { [t.slot] = true } })
                report(ok, err, t.name .. ' taken off.')
            end)
        end
    end
end

-- Worn Items (the trainer's Remove clothing, creator.rs removal_rows): everything the game says the player wears,
-- not only catalogue pieces, so pieces nMenu has no list for (NPC earrings and other piercings) can be seen and taken
-- off. Faces, hair, body, makeup and the shape controls are left out (Appearance and Body change those).
local SLOT_NAMES = {}
for _, st in ipairs(SLOT_TYPES) do SLOT_NAMES[st[1]] = st[3] == 'piercings' and (st[2] .. ' Piercing') or st[2] end
local appearanceSlots
local function isAppearance(item)
    local cat = L.Catalogue()
    if not appearanceSlots then
        appearanceSlots = {}
        for _, g in ipairs({ 'female', 'male' }) do
            for _, kind in ipairs(L.APPEARANCE) do
                for _, e in ipairs(cat[g][kind] or {}) do appearanceSlots[L.Slot(e[1])] = true end
            end
        end
        for _, s in pairs(cat.slots or {}) do appearanceSlots[s] = true end
        for layer in pairs(cat.shapeLayers or {}) do appearanceSlots[layer] = true end
        if cat.hairExtra then appearanceSlots[cat.hairExtra] = true end
        if cat.hairColour then appearanceSlots[cat.hairColour] = true end
        appearanceSlots[0] = nil
    end
    if cat.sliderOf[item] or cat.cosmeticSet[item] then return true end
    for _, g in ipairs({ 'female', 'male' }) do
        local hit = cat.byItem[g][item]
        if hit then return not L.IsClothing(hit.kind) end
    end
    return appearanceSlots[L.Slot(item)] == true
end

local function wornItemsMenu(menu)
    if not catalogue() then return end
    local cat, g = L.Catalogue(), currentGender()
    local other = g == 'male' and 'female' or 'male'
    local worn = L.Worn(PlayerPedId())
    if not worn then
        UI.Disabled(menu, 'The game did not say what you wear')
    else
        local rows = {}
        for _, item in ipairs(worn) do
            if not isAppearance(item) then
                local slot = L.Slot(item)
                local side = cat.byItem[g][item] and g or (cat.byItem[other][item] and other)
                local hit = side and cat.byItem[side][item]
                local e = hit and cat[side][hit.kind][hit.index]
                local typeName = SLOT_NAMES[slot] or (hit and L.KINDS[hit.kind]) or 'Other piece'
                rows[#rows + 1] = { item = item, type = typeName, name = e and e[3] }
            end
        end
        table.sort(rows, function(a, b)
            if a.type ~= b.type then return a.type < b.type end
            return (a.name or '') < (b.name or '')
        end)
        for _, r in ipairs(rows) do
            local label = r.type .. ' - ' .. (r.name or ('%08X'):format(r.item))
            if #label > 40 then label = label:sub(1, 37) .. '...' end
            UI.Button(menu, label, ('Take off %s (item %08X). Press Enter.'):format(r.name or ('this ' .. r.type:lower()
                .. ' piece (nMenu has no name for it)'), r.item), function()
                local ok, err = L.Apply({ removeItems = { [r.item] = true } })
                report(ok, err, (r.name or r.type) .. ' taken off.')
                UI.Refresh(menu)
            end)
        end
        if #rows == 0 then UI.Disabled(menu, 'No clothing worn') end
    end
    UI.Button(menu, 'Refresh', 'Read what you are wearing again.', function() UI.Refresh(menu) end)
end

local function piercingsRow(menu)
    UI.Sub(menu, 'Piercings', 'Earrings, ear, nose, brow and face piercings, by where they go. Pieces in different '
        .. 'places are worn together.', typesMenu({ 'piercings' }))
end

local function wornItemsRow(menu)
    UI.Sub(menu, 'Worn Items', 'Everything you have on, including pieces nMenu has no list for (like earrings). Press '
        .. 'one to take it off.', wornItemsMenu)
end

local function genderRow(menu, after)
    local sides = { 'Female', 'Male' }
    UI.List(menu, 'Wardrobe', sides, currentGender() == 'male' and 2 or 1,
        'Which wardrobe fits your character\'s body. nMenu picks it from your model; change it if the guess is wrong.',
        function(i)
            gender = i == 2 and 'male' or 'female'
            nMenu.SetSetting('appearance.gender', gender)
            if after then after() end
        end)
end

-- Saved records (outfits and characters) -----------------------------------------------------------------------------

-- The character you last saved or spawned is your default: you join (and respawn) as it, like an MP character.
local function setDefault(name)
    if S('appearance.default') == name then return end
    nMenu.SetSetting('appearance.default', name)
    nMenu.SaveSettings()
end

local creatorMenu -- (menu, editing): Create Character, or editing a saved character (below)

-- Saves the current look over a saved entry.
local function saveOver(prefix, entry, clothingOnly)
    local rec = L.Snapshot(currentGender())
    if not rec then return nMenu.Notify('~r~Could not read your look.') end
    nMenu.KvpSave(prefix, entry.name, rec)
    entry.data = rec
    nMenu.Notify(('Saved %s.'):format(entry.name))
    if not clothingOnly then setDefault(entry.name) end
end

-- Editing a saved entry: entering the menu puts it on (a character becomes you; an outfit is worn over your current
-- face), then the creator's or the wardrobe's lists change it and Save Changes writes it back.
local function editMenu(prefix, entry, clothingOnly)
    return function(sub)
        if clothingOnly then
            if not catalogue() then return end
            genderRow(sub, function() UI.Refresh(sub) end)
            wornItemsRow(sub)
            piercingsRow(sub)
            typesMenu({ 'clothes', 'props' })(sub)
            UI.Button(sub, 'Save Changes', 'Save what you are wearing as ' .. entry.name .. '.', function()
                saveOver(prefix, entry, true)
            end)
        else
            creatorMenu(sub, entry)
        end
        if not sub._nmEntered then return end
        if not clothingOnly and type(entry.data) == 'table' then
            gender = entry.data.gender == 'male' and 'male' or 'female'
        end
        CreateThread(function()
            local ok, err = L.ApplyRecord(entry.data, clothingOnly)
            report(ok, err, ('Editing %s. Save Changes keeps what you change.'):format(entry.name))
            if ok then UI.Refresh(sub) end
        end)
    end
end

local function savedMenu(prefix, entry, clothingOnly, canApply, list)
    -- Back to the list of saved entries, rebuilt (after a rename or delete).
    local function backToList(menu)
        menu:GoBack()
        if list then UI.Refresh(list) end
    end
    return function(menu)
        if canApply then
            UI.Button(menu, clothingOnly and 'Wear Outfit' or 'Spawn Character',
                clothingOnly and 'Put this on.' or 'Become this character. It also becomes your default character.', function()
                local ok, err = L.ApplyRecord(entry.data, clothingOnly)
                report(ok, err, ('%s applied.'):format(entry.name))
                if ok and not clothingOnly then setDefault(entry.name) end
            end)
        end
        if nMenu.Allowed('PlayerAppearance.Customize') then
            UI.CachedSub(menu, (clothingOnly and 'outfit-edit:' or 'mpped-edit:') .. entry.name,
                clothingOnly and 'Edit Outfit' or 'Edit Character',
                clothingOnly and 'Wear this outfit and change it. Save Changes writes it back.'
                    or 'Become this character and change it. Save Changes writes it back.',
                editMenu(prefix, entry, clothingOnly))
        end
        if not clothingOnly then
            UI.Check(menu, 'Set As Default Character', 'You join as your default character, and it\'s put on again when you '
                .. 'respawn (Misc Settings > Restore Player Appearance). Saving or spawning a character makes it your default.',
                S('appearance.default') == entry.name, function(on)
                    nMenu.SetSetting('appearance.default', on and entry.name or nil)
                    nMenu.SaveSettings()
                end)
        end
        UI.Button(menu, 'Clone', 'Save a copy of this under a new name.', function()
            local name = nMenu.AskNewName(prefix, 'Name for the copy of ' .. entry.name, entry.name .. ' 2')
            if not name then return end
            nMenu.KvpSave(prefix, name, entry.data)
            nMenu.Notify(('Copied %s as %s.'):format(entry.name, name))
            if list then UI.Refresh(list) end
        end)
        UI.Button(menu, 'Rename', 'Give this a new name.', function()
            local name = nMenu.AskNewName(prefix, 'New name for ' .. entry.name, entry.name)
            if not name then return end
            nMenu.KvpSave(prefix, name, entry.data)
            nMenu.KvpDelete(prefix, entry.name)
            if not clothingOnly and S('appearance.default') == entry.name then
                nMenu.SetSetting('appearance.default', name)
                nMenu.SaveSettings()
            end
            nMenu.Notify(('Renamed %s to %s.'):format(entry.name, name))
            backToList(menu)
        end)
        UI.Confirm(UI.Button(menu, 'Replace With Current Look', 'Save your current look over this one.'), 'replace ' .. entry.name,
            function() saveOver(prefix, entry, clothingOnly) end)
        UI.Confirm(UI.Button(menu, '~r~Delete', 'This can not be undone!'), 'delete ' .. entry.name, function()
            nMenu.KvpDelete(prefix, entry.name)
            if not clothingOnly and S('appearance.default') == entry.name then
                nMenu.SetSetting('appearance.default', nil)
                nMenu.SaveSettings()
            end
            nMenu.Notify(('Deleted %s.'):format(entry.name))
            backToList(menu)
        end)
    end
end

local function saveCurrent(prefix, title)
    if not catalogue() then return end
    local rec = L.Snapshot(currentGender())
    if not rec then return nMenu.Notify('~r~Could not read your look.') end
    local name = nMenu.AskNewName(prefix, title, '')
    if not name then return end
    nMenu.KvpSave(prefix, name, rec)
    nMenu.Notify(('Saved as %s.'):format(name))
    return name
end

-- Player Appearance --------------------------------------------------------------------------------------------------

nMenu.AddModule('player', 30, function(section)
    if not nMenu.Allowed('PlayerAppearance.Menu') then return end
    UI.Sub(section, 'Player Appearance', 'Choose a ped model, customize it and save & load your customized characters.',
        function(menu)
            if nMenu.Allowed('PlayerAppearance.Customize') then
                UI.Sub(menu, 'Ped Customization', 'Change the clothes and accessories your character wears.', function(sub)
                    if not catalogue() then return end
                    genderRow(sub, function() UI.Refresh(sub) end)
                    wornItemsRow(sub)
                    piercingsRow(sub)
                    typesMenu({ 'clothes', 'props' })(sub)
                end)
            end
            if nMenu.Allowed('PlayerAppearance.SpawnSaved') or nMenu.Allowed('PlayerAppearance.Customize') then
                UI.Sub(menu, 'Saved Peds', 'Save your outfit, or wear a saved one.', function(sub)
                    if nMenu.Allowed('PlayerAppearance.Customize') then
                        UI.Button(sub, 'Save Current Outfit', 'Save the clothes you are wearing.', function()
                            if saveCurrent(OUTFIT_PREFIX, 'Outfit name') then UI.Refresh(sub) end
                        end)
                    end
                    for _, entry in ipairs(nMenu.KvpList(OUTFIT_PREFIX)) do
                        UI.CachedSub(sub, 'outfit:' .. entry.name, entry.name, 'A saved outfit.',
                            savedMenu(OUTFIT_PREFIX, entry, true, nMenu.Allowed('PlayerAppearance.SpawnSaved'), sub))
                    end
                end)
            end
            if nMenu.Allowed('PlayerAppearance.SpawnNew') then
                UI.Disabled(menu, 'Spawn Peds', 'Not available on Roam: changing the player\'s ped model needs SetPlayerModel, '
                    .. 'which Roam doesn\'t have.')
            end
            if nMenu.Allowed('PlayerAppearance.AddonPeds') then
                UI.Disabled(menu, 'Addon Peds', 'Not available on Roam: new ped models can\'t be added or spawned as.')
            end
        end)
end)

-- MP Ped Customization -----------------------------------------------------------------------------------------------

local function presetList(menu)
    local cat = L.Catalogue()
    local presets, labels, full = {}, {}, {}
    local unnamed = { n = 0 }
    for _, p in ipairs(cat.presets[currentGender()] or {}) do
        local name = displayName(p.name, unnamed)
        if found(menu, name, p.tag) then
            presets[#presets + 1] = p
            labels[#labels + 1] = name
            full[#full + 1] = p.tag ~= '' and (name .. ', ' .. p.tag) or name
        end
    end
    if #presets == 0 then
        if menu._nmSearch then UI.Disabled(menu, 'Start From Preset', 'No presets match the search.') end
        return
    end
    pieceList(menu, 'Start From Preset', labels, full, 1, 'The game\'s character faces (GTA VI\'s stand-in for vMenu\'s '
        .. 'parents). Press Enter to use one: it replaces your face, hair and body pieces.', nil, function(i)
            local p = presets[i]
            if not p then return end
            local keys = {}
            for _, k in ipairs(p.pieces) do keys[#keys + 1] = L.Key(k[1], k[2]) end
            local ok, err = L.Apply({ add = keys, clearCosmetic = true, clearHairExtra = true })
            report(ok, err, labels[i] .. ' applied.')
        end)
end

-- Body (the trainer's "Skin tone & build", without its extended range): the worn tones, matching both body layers to
-- the face or to a chosen tone, the body pieces sorted by tone, a build, and the 35 body controls at the game's own
-- steps. Everything goes on as wardrobe kits; nothing here writes engine memory.
local bodyFilter = 1 -- 1 any, 2..#groups+1 a group, #groups+2 not tagged

local function bodyFilterMatches(mask, tag)
    local cat = L.Catalogue()
    local n = #cat.groups
    if bodyFilter == 1 then return true end
    if bodyFilter == n + 2 then return (mask or 0) == 0 and (tag == nil or tag == '') end
    local group = cat.groups[bodyFilter - 1]
    if tag ~= nil then return tag == group end
    return ((mask or 0) >> (bodyFilter - 2)) & 1 == 1
end

local function bodyPieceList(menu, kind, worn)
    local cat = L.Catalogue()
    local list = {}
    local function tone(e) return e[5] ~= 0 and L.ToneName(e[5]) or 'Unknown tone' end
    for _, e in ipairs(cat[currentGender()][kind] or {}) do
        if bodyFilterMatches(e[6]) and found(menu, e[3], tone(e)) then list[#list + 1] = e end
    end
    if #list == 0 then return UI.Disabled(menu, L.KINDS[kind], 'No pieces match the ethnicity filter or search.') end
    table.sort(list, function(a, b)
        local ta, tb = a[5] ~= 0 and a[5] or 99, b[5] ~= 0 and b[5] or 99
        if ta ~= tb then return ta < tb end
        return a[3]:lower() < b[3]:lower()
    end)
    local labels, full, at = {}, {}, 1
    for i, e in ipairs(list) do
        labels[i] = tone(e) .. ': ' .. e[3]
        full[i] = labels[i]
        if worn[e[1]] and at == 1 then at = i end
    end
    pieceList(menu, L.KINDS[kind], labels, full, at, 'Lightest tone first. Scroll to try them on.',
        function(index)
            local e = list[index]
            if e then L.Queue(L.EntryEdit(kind, e)) end
        end)
end

local function controlsMenu(groupName, names)
    return function(menu)
        local cat = L.Catalogue()
        local worn = wornSet()
        for si, sl in ipairs(cat.sliders) do
            local prefix = sl.name:match('^([^:]+):')
            if names[prefix] then
                local labels, at = { 'Own' }, 1
                for oi, amount in ipairs(sl.amounts) do
                    labels[#labels + 1] = ('%+.1f'):format(amount)
                    if worn[sl.options[oi]] then at = oi + 1 end
                end
                local label = sl.name:gsub('^[^:]+:%s*', '')
                label = label:sub(1, 1):upper() .. label:sub(2)
                UI.List(menu, label, labels, at, ('%s. "Own" takes this control off.'):format(sl.name), function(index)
                    if index == 1 then
                        L.Queue({ removeSlots = { [sl.layer] = true } })
                    else
                        L.Queue({ add = { L.Key(sl.options[index - 1], 0) } })
                    end
                end)
            end
        end
        if #menu.Items == 0 then UI.Disabled(menu, 'No ' .. groupName:lower() .. ' controls') end
    end
end

local function bodyMenu(menu)
    local cat = catalogue()
    if not cat then return end
    local g = currentGender()
    local wornList = L.Worn(PlayerPedId()) or {}
    local worn = {}
    for _, item in ipairs(wornList) do worn[item] = true end
    local face = L.WornEntry(g, 'heads', wornList)
    local upper = L.WornEntry(g, 'bodyuppers', wornList)
    local lower = L.WornEntry(g, 'bodylowers', wornList)
    local function name(e) return e and L.ToneName(L.ToneOf(e)) or 'None' end

    UI.Disabled(menu, 'Worn Tones', 'Your face, upper body and lower body tones.',
        ('%s / %s / %s'):format(name(face), name(upper), name(lower)))
    local faceTone = L.ToneOf(face)
    UI.Button(menu, 'Match Body To Face', faceTone ~= 0
        and ('Change both body layers to your face\'s tone (%s), keeping the closest variants.'):format(L.ToneName(faceTone))
        or 'Your face\'s tone is unknown.', function()
            if faceTone == 0 then return nMenu.Notify('~r~Your face\'s tone is unknown.') end
            local keys, err = L.MatchBody(g, faceTone)
            if not keys then return report(nil, err) end
            if #keys == 0 then return nMenu.Notify('Your body already matches your face.') end
            local ok, e = L.Apply({ add = keys })
            report(ok, e, 'Body matched to your face (' .. L.ToneName(faceTone) .. ').')
            UI.Refresh(menu)
        end)
    UI.List(menu, 'Body Tone', cat.tones, L.ToneOf(upper) ~= 0 and L.ToneOf(upper) or 1,
        'Press Enter to change both body layers to this tone, keeping the closest variants.', nil, function(i)
            local keys, err = L.MatchBody(g, i)
            if not keys then return report(nil, err) end
            if #keys == 0 then return nMenu.Notify('Your body is already ' .. L.ToneName(i) .. '.') end
            local ok, e = L.Apply({ add = keys })
            report(ok, e, 'Body tone: ' .. L.ToneName(i) .. '.')
            UI.Refresh(menu)
        end)

    searchRow(menu, 'body pieces and builds')
    local filters = { 'Any' }
    for _, group in ipairs(cat.groups) do filters[#filters + 1] = group end
    filters[#filters + 1] = 'Not tagged'
    UI.List(menu, 'Ethnicity', filters, bodyFilter, 'Filters the body pieces and builds below.', function(i)
        bodyFilter = i
        UI.Refresh(menu)
    end)
    bodyPieceList(menu, 'bodyuppers', worn)
    bodyPieceList(menu, 'bodylowers', worn)

    local builds, labels, full = {}, {}, {}
    local unnamed = { n = 0 }
    for _, b in ipairs(cat.builds[g] or {}) do
        local name = displayName(b.name, unnamed)
        if bodyFilterMatches(0, b.tag) and found(menu, name, b.tag) then
            builds[#builds + 1] = b
            labels[#labels + 1] = name
            full[#full + 1] = b.tag ~= '' and (name .. ', ' .. b.tag) or name
        end
    end
    if #builds > 0 then
        pieceList(menu, 'Build', labels, full, 1, 'Press Enter to use it: it replaces all your body controls.', nil,
            function(i)
                if not builds[i] then return end
                local ok, err = L.Apply(L.BuildEdit(builds[i]))
                report(ok, err, 'Build applied: ' .. labels[i] .. '.')
            end)
    else
        UI.Disabled(menu, 'Build', 'No builds match the ethnicity filter or search.')
    end

    UI.Sub(menu, 'Body Controls', 'Shape, muscle and weight, at the game\'s own steps.', function(sub)
        UI.Sub(sub, 'Shape', 'Butt, chest, hip and thigh.', controlsMenu('Shape', { Butt = true, Chest = true, Hip = true, Thigh = true }))
        UI.Sub(sub, 'Muscle', 'Muscle definition by body part.', controlsMenu('Muscle', { Muscle = true }))
        UI.Sub(sub, 'Weight', 'Weight by body part.', controlsMenu('Weight', { Weight = true }))
        UI.Sub(sub, 'Other', 'Controls the game doesn\'t name.', controlsMenu('Other', { Other = true }))
        UI.Confirm(UI.Button(sub, '~r~Reset Body Controls', 'Take every body control off.'), 'reset body controls', function()
            local edit = { removeSlots = {} }
            for layer in pairs(L.Catalogue().shapeLayers) do edit.removeSlots[layer] = true end
            local ok, err = L.Apply(edit)
            report(ok, err, 'Body controls reset.')
        end)
    end)
    UI.Disabled(menu, 'Extended Range & Height', 'Not yet supported: going past the game\'s own steps, and height, need '
        .. 'engine memory writes that Roam\'s scripting doesn\'t offer.')
end

creatorMenu = function(menu, editing)
    if not catalogue() then return end
    genderRow(menu, function() UI.Refresh(menu) end)
    searchRow(menu, 'presets')
    presetList(menu)
    UI.Sub(menu, 'Appearance', 'Face, skin, eyes, hair, facial hair and makeup.', kindsMenu(L.APPEARANCE))
    UI.Sub(menu, 'Clothes', 'Tops, jackets, bottoms, swimwear, socks and shoes, by type.', typesMenu({ 'clothes' }))
    UI.Sub(menu, 'Props', 'Hats, helmets, masks, glasses, headphones, jewellery and gloves, by type.', typesMenu({ 'props' }))
    piercingsRow(menu)
    wornItemsRow(menu)
    UI.Disabled(menu, 'Face Shape', 'Not available: GTA VI faces are whole head pieces (pick one under Appearance); there are '
        .. 'no face sliders.')
    UI.Sub(menu, 'Body', 'Skin tone, body pieces, build and body controls.', bodyMenu)
    if editing then
        UI.Button(menu, 'Save Changes', ('Save this look as %s. It also becomes your default character.'):format(editing.name),
            function() saveOver(CHAR_PREFIX, editing, false) end)
    end
    UI.Button(menu, editing and 'Save As New Character' or 'Save Character',
        'Save this character under a new name. It also becomes your default character.', function()
            local name = saveCurrent(CHAR_PREFIX, 'Character name')
            if name then setDefault(name) end
        end)
end

nMenu.AddModule('player', 40, function(section)
    if not (nMenu.Allowed('PlayerAppearance.Customize') or nMenu.Allowed('PlayerAppearance.SpawnSaved')) then return end
    UI.Sub(section, 'MP Ped Customization', 'Create, edit, save and load multiplayer peds.', function(menu)
        if nMenu.Allowed('PlayerAppearance.Customize') then
            UI.Sub(menu, 'Create Character', 'Create a new character from your current one.', creatorMenu)
        end
        UI.Sub(menu, 'Saved Characters', 'Spawn, edit or delete your saved characters.', function(sub)
            for _, entry in ipairs(nMenu.KvpList(CHAR_PREFIX)) do
                UI.CachedSub(sub, 'mpped:' .. entry.name, entry.name, S('appearance.default') == entry.name
                    and 'Your default character.' or 'A saved character.',
                    savedMenu(CHAR_PREFIX, entry, false, nMenu.Allowed('PlayerAppearance.SpawnSaved'), sub))
            end
            if #sub.Items == 0 then UI.Disabled(sub, 'No saved characters') end
        end)
    end)
end)

-- Restore appearance on respawn (Misc Settings): the default character, else the look before dying.
local beforeDeath
AddEventHandler('nMenu:died', function()
    if nMenu.Allowed('MiscSettings.RestoreAppearance') and S('misc.restoreappearance', true) and L.Catalogue() then
        beforeDeath = L.Snapshot(currentGender())
    end
end)

AddEventHandler('nMenu:respawned', function()
    if not (nMenu.Allowed('MiscSettings.RestoreAppearance') and S('misc.restoreappearance', true)) then return end
    local name = not nMenu.Config.disable_spawning_as_default_character and S('appearance.default') or nil
    local rec = name and nMenu.KvpGet(CHAR_PREFIX, name) or beforeDeath
    if not rec then return end
    Wait(1500)
    local ok, err = L.ApplyRecord(rec, false)
    if not ok then nMenu.Notify('~r~Could not restore your appearance: ' .. tostring(err)) end
end)

-- The default character goes on when the player joins (vMenu spawns its default MP ped on join; the convar
-- nmenu_disable_spawning_as_default_character turns it off). It waits for the server's permissions, not a fixed time.
AddEventHandler('nMenu:spawned', function()
    local name = S('appearance.default')
    if not name or nMenu.Config.disable_spawning_as_default_character then return end
    local deadline = GetGameTimer() + 15000
    while not nMenu.PermsReady and GetGameTimer() < deadline do Wait(100) end
    if not (nMenu.Allowed('PlayerAppearance.Customize') or nMenu.Allowed('PlayerAppearance.SpawnSaved')) then return end
    local rec = nMenu.KvpGet(CHAR_PREFIX, name)
    if rec then
        local ok, err = L.ApplyRecord(rec, false)
        report(ok, err, ('Your default character %s is on.'):format(name))
    end
end)
