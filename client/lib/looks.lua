-- The local player's look, the trainer's way (looks.rs, kit_cache.rs), on Roam's outfit natives.
--
-- A GTA VI look is a list of kit keys (item | state << 32): face, skin, eyes, hair, makeup, body skin and every piece
-- of clothing. A change is one transaction on temporary outfit collections:
--   1. copy the worn outfit into two collections (one kept untouched to roll back to),
--   2. in the working one, remove what the new pieces replace (same game slot) and insert the new keys,
--   3. load the working collection's kits (the async FETCH the game's scripts await), then put it on the ped with the
--      async apply (_AddInventoryItemToPed, the trainer's APPLY),
--   4. read the worn outfit back; if a new piece is missing, the untouched copy goes back on.
-- Roam.asi syncs the local player's worn look to the other players, so only the local ped changes here.
--
-- Differences from the trainer: the working collection is a full copy of the worn outfit (as the game scripts'
-- request + update + fetch path) instead of an appearance + clothing merge with FILL; and Roam's key arrays read back
-- the item half of each key, so the worn look is known by items (states come from the catalogue).

local L = {}
nMenu.Looks = L

L.KINDS = {
    heads = 'Face', skintone = 'Skin Tone', bodyuppers = 'Upper Body', bodylowers = 'Lower Body', eyes = 'Eyes',
    eyecaps = 'Eye Details', brows = 'Eyebrows', lashes = 'Eyelashes', teeth = 'Teeth', beard = 'Facial Hair',
    hair = 'Hair', barber = 'Hairstyle', haircolour = 'Hair Colour', makeup = 'Makeup', tops = 'Tops',
    bottoms = 'Bottoms', underwear = 'Underwear', shoes = 'Shoes', bags = 'Bags', other = 'Other Clothing',
    hats = 'Hats', glasses = 'Glasses', jewellery = 'Jewellery', piercings = 'Piercings',
}
L.APPEARANCE = { 'heads', 'skintone', 'bodyuppers', 'bodylowers', 'eyes', 'eyecaps', 'brows', 'lashes', 'teeth', 'beard',
    'hair', 'barber', 'haircolour', 'makeup' }
L.CLOTHES = { 'tops', 'bottoms', 'underwear', 'shoes', 'bags', 'other' }
L.PROPS = { 'hats', 'glasses', 'jewellery', 'piercings' }
local CLOTHING = { tops = true, bottoms = true, underwear = true, shoes = true, bags = true, other = true, hats = true,
    glasses = true, jewellery = true, piercings = true }
function L.IsClothing(kind) return CLOTHING[kind] == true end

-- Ped models whose catalogue side is known (CHARACTER.md section 2; the story models for reference).
local FEMALE_MODELS = { [0x34AC974D6DDD663E] = true, [0x71458D0B04B43BE6] = true, [0x6B13B6B43F959856] = true }
local MALE_MODELS = { [0xCDE2077F65E4A194] = true, [0x51EBB88A92DCC30F] = true, [0x4554DD7544D4916D] = true,
    [0x964E50D3F75B1144] = true, [0xFBF1DAE41545B75D] = true }

-- The catalogue ------------------------------------------------------------------------------------------------------

local cat
function L.Catalogue()
    if cat then return cat end
    local d = nMenu.LoadJson('data/appearance.json')
    if not d then return nil end
    cat = d
    cat.byItem = { female = {}, male = {} }
    cat.slotOf = {}
    for _, g in ipairs({ 'female', 'male' }) do
        for kind, list in pairs(d[g]) do
            for i, e in ipairs(list) do
                local item = e[1]
                if not cat.byItem[g][item] then cat.byItem[g][item] = { kind = kind, index = i } end
                local slot = (e[4] and e[4] ~= 0) and e[4] or d.slots[kind]
                if slot and slot ~= 0 and not cat.slotOf[item] then cat.slotOf[item] = slot end
            end
        end
    end
    cat.cosmeticSet = {}
    for _, item in ipairs(d.cosmetic or {}) do cat.cosmeticSet[item] = true end
    -- Makeup is worn as its kits: most catalogue looks are sets of several (lips, eyes, blush...), and those kits
    -- aren't catalogue pieces of their own. Every makeup kit is a cosmetic item; its state comes from its look.
    cat.cosmeticState = {}
    for _, g in ipairs({ 'female', 'male' }) do
        for _, e in ipairs(d[g].makeup or {}) do
            local set = d.sets[tostring(e[1])]
            for _, k in ipairs(set or { { e[1], e[2] } }) do
                if cat.cosmeticState[k[1]] == nil then cat.cosmeticState[k[1]] = k[2] end
            end
        end
    end
    -- The 35 body and face shape controls: each option is a kit in the control's own layer (state 0x44E21C90, the
    -- catalogue's state index 0), at the game's own steps. Only the trainer's extended range needs engine memory.
    cat.sliderOf = {}
    cat.shapeLayers = {}
    for si, sl in ipairs(d.sliders or {}) do
        cat.shapeLayers[sl.layer] = true
        for oi, item in ipairs(sl.options) do
            cat.sliderOf[item] = { slider = si, option = oi }
            cat.slotOf[item] = sl.layer
        end
    end
    cat.models = {}
    for i, m in ipairs(d.npc.models or {}) do cat.models[i] = math.tointeger(tonumber(m)) end
    return cat
end

-- A kit key from an item and a catalogue state index.
function L.Key(item, stateIndex)
    local state = cat.states[(stateIndex or 0) + 1] or cat.states[1]
    return (item & 0xFFFFFFFF) | ((state & 0xFFFFFFFF) << 32)
end

local slotCache = {}
-- The game slot (layer) an item goes in: the catalogue's, else the game's kit category.
function L.Slot(item)
    item = item & 0xFFFFFFFF
    local s = cat and cat.slotOf[item]
    if s then return s end
    s = slotCache[item]
    if s == nil then
        s = nMenu.U32(_GetKitCategory(item))
        slotCache[item] = s
    end
    return s
end

-- Outfit collections -------------------------------------------------------------------------------------------------

local function newCollection()
    local h = _RequestOutfitCollection()
    if not h or h == 0 or (h & 0xFFFF) == 0xFFFF then return nil end
    return h
end

local function release(list)
    for _, h in ipairs(list) do _ReleaseOutfitCollection(h) end
end

-- Loads a collection's kits: the game's scripts await this (_FETCH_OUTFIT_COLLECTION_KITS_ASYNC, unnamed in the
-- native list) after editing a collection and before _AddInventoryItemToPed; without it the apply leaves new kits off.
-- Async in Roam's native table from Roam 0.7.5.
local function fetch(collection)
    local ok, err = pcall(_0x7cb2c44217ad78a0, collection)
    if ok then return true end
    if tostring(err):find('argument cells', 1, true) then
        return nil, 'This needs a newer Roam client (0.7.5 or later) to change your look.'
    end
    return nil, 'The game could not load the pieces (' .. tostring(err) .. ').'
end

local function items(collection)
    local ok, t = _GetElementsOfOutfit(collection, OutArray(), 1)
    if not ok or type(t) ~= 'table' then return nil end
    local out = {}
    for _, v in ipairs(t) do out[#out + 1] = v & 0xFFFFFFFF end
    return out
end

-- The items the ped wears (faces, hair and clothing). nil if the game wouldn't say.
function L.Worn(ped)
    local c = newCollection()
    if not c then return nil end
    local out
    if _CopyPedOutfitToCollection(ped, c) then out = items(c) end
    release({ c })
    return out
end

-- NPC-owned pieces (kit_cache.rs): a kit an NPC model owns only exists while that model (or its named outfit) is
-- streamed in. The catalogue names donor models; requested models are held until the resource stops.
local heldModels, heldCount = {}, 0
local MAX_MODELS = 24

local function known(item) return _DoesKitExist(0, item & 0xFFFFFFFF) end

local function ensureKit(item)
    item = item & 0xFFFFFFFF
    if known(item) then return true end
    local donors = cat.npc.sources[tostring(item)]
    if not donors then return false end
    for _, donor in ipairs(donors) do
        local model = cat.models[donor[1] + 1]
        if model and IsModelAPed(model) then
            if not heldModels[model] then
                if heldCount >= MAX_MODELS then return false end
                RequestModel(model, false)
                heldModels[model] = true
                heldCount = heldCount + 1
            end
            local deadline = GetGameTimer() + 2000
            while GetGameTimer() < deadline and not HasModelLoaded(model) do Wait(0) end
            if known(item) then return true end
            if donor[2] and donor[2] ~= 0 and HasModelLoaded(model) then
                -- The model's named outfit that holds the piece (held for the session: Roam gives back only half of
                -- the outfit request's value, which its release needs).
                pcall(_RequestOutfitFromModel, model, donor[2])
                for _ = 1, 30 do
                    if known(item) then return true end
                    Wait(0)
                end
            end
        end
    end
    return known(item)
end

-- The wardrobe record (the trainer's sync_appearance) ---------------------------------------------------------------
-- The game keeps each story character's appearance in its wardrobe (persistent character outfit 0x3DB5F65A) and puts
-- it back on that character's ped. Roam's player ped is still Lucia's or Jason's to the game, so an appearance that
-- only lives on the ped gets reset to the stored one; after each change the worn appearance (no clothing) is stored.

local APPEARANCE_SLOT = 0x3DB5F65A
local STORY = { [0xD058819F] = true, [0x072B3FF4] = true } -- Lucia, Jason

local function storyCharacter(ped)
    local ok, ref = pcall(_GetPerscharIndexFromPedIndex, ped)
    if not ok or not ref or ref == 0 then return nil end
    local ok2, h = pcall(_GetPerscharInfoHash, ref)
    if not ok2 then return nil end
    h = nMenu.U32(h)
    if STORY[h] then return h end
end

local function isGarment(item)
    local hit = cat.byItem.female[item] or cat.byItem.male[item]
    return hit ~= nil and L.IsClothing(hit.kind)
end

local function sortedSet(list)
    local t = {}
    for _, v in ipairs(list or {}) do t[#t + 1] = v end
    table.sort(t)
    return table.concat(t, ',')
end

-- Stores the worn appearance as the story character's wardrobe appearance. Returns true (also when there's nothing
-- to do), or nil and a message.
local function syncWardrobe(ped)
    local character = storyCharacter(ped)
    if not character then return true end
    local c = newCollection()
    if not c then return nil, 'the game gave no outfit collection' end
    local function fail(msg) release({ c }) return nil, msg end
    if not _CopyAppearanceOfPedToOutfitCollection(ped, c) then return fail('could not copy your appearance') end
    -- Never store clothing as appearance (some builds return worn pieces in the appearance copy).
    for _, item in ipairs(items(c) or {}) do
        if isGarment(item) then
            if not _RemoveOutfitCollectionItem(c, item) then return fail('clothing in the appearance copy') end
        end
    end
    local keys = items(c)
    if not keys then return fail('could not read your appearance') end
    -- A partial copy (no face or body) must not replace a complete record.
    local slots = {}
    for _, item in ipairs(keys) do slots[L.Slot(item)] = true end
    for _, kind in ipairs({ 'heads', 'bodyuppers', 'bodylowers' }) do
        if not slots[cat.slots[kind]] then return fail('incomplete appearance (' .. L.KINDS[kind]:lower() .. ')') end
    end
    local want = sortedSet(keys)
    local function stored()
        local h = _GetHandleOfPerscharOutfit(character, APPEARANCE_SLOT) -- the character's; never edited or released
        if not h or (h & 0xFFFF) == 0xFFFF then return nil end
        return sortedSet(items(h))
    end
    if stored() == want then release({ c }) return true end
    if not _CopyOutfitCollectionToPerscharOutfit(character, c, APPEARANCE_SLOT) then
        return fail('the game refused the wardrobe update')
    end
    release({ c })
    if stored() ~= want then return nil, 'the wardrobe read back different' end
    return true
end

-- Transactions -------------------------------------------------------------------------------------------------------

local busy = false
function L.Busy() return busy end

-- Applies an edit to the local player's look:
--   add          kit keys to put on (each replaces what's in its slot)
--   removeItems  items to take off
--   removeSlots  slots to empty ({ [slot] = true })
--   clearCosmetic  take all makeup off first; clearHairExtra  take the extra hair layer off first
-- Call from a thread. Returns true, or nil and a message.
function L.Apply(edit)
    if not L.Catalogue() then return nil, 'The appearance catalogue is missing.' end
    if busy then return nil, 'Another change is still being applied.' end
    busy = true
    local ok, a, b = pcall(function()
        local ped = PlayerPedId()
        local orig, work = newCollection(), newCollection()
        local held = { orig, work }
        if not orig or not work then release(held) return nil, 'The game gave no outfit collection.' end
        if not _CopyPedOutfitToCollection(ped, orig) or not _CopyPedOutfitToCollection(ped, work) then
            release(held)
            return nil, 'Could not read your current look.'
        end
        local worn = items(work)
        if not worn then release(held) return nil, 'Could not read your current look.' end
        -- What comes off.
        local remove = {}
        local addSlots = {}
        for _, key in ipairs(edit.add or {}) do addSlots[L.Slot(key)] = true end
        for _, item in ipairs(worn) do
            local slot = L.Slot(item)
            if (slot ~= 0 and (addSlots[slot] or (edit.removeSlots and edit.removeSlots[slot])))
                or (edit.removeItems and edit.removeItems[item])
                or (edit.clearCosmetic and cat.cosmeticSet[item])
                or (edit.clearHairExtra and slot == cat.hairExtra) then
                remove[#remove + 1] = item
            end
        end
        for _, item in ipairs(remove) do _RemoveOutfitCollectionItem(work, item) end
        -- What goes on.
        for _, key in ipairs(edit.add or {}) do
            local inserted = _InsertOutfitCollectionItem(work, key)
            if not inserted and ensureKit(key) then inserted = _InsertOutfitCollectionItem(work, key) end
            if not inserted then
                release(held)
                return nil, ('The game refused a piece (%08X).'):format(key & 0xFFFFFFFF)
            end
        end
        local fetched, ferr = fetch(work)
        if not fetched then release(held) return nil, ferr end
        if PlayerPedId() ~= ped then release(held) return nil, 'Your character changed.' end
        local applied, err = pcall(_AddInventoryItemToPed, ped, work)
        if not applied then
            release(held)
            return nil, 'The game did not apply the look (' .. tostring(err) .. ').'
        end
        -- Check: every new piece is worn. The game may take off a piece that doesn't go with a new one (its own
        -- wardrobe does that); a missing new piece rolls the whole change back.
        local now = L.Worn(ped) or {}
        local wornSet = {}
        for _, item in ipairs(now) do wornSet[item] = true end
        for _, key in ipairs(edit.add or {}) do
            if not wornSet[key & 0xFFFFFFFF] then
                if fetch(orig) then pcall(_AddInventoryItemToPed, ped, orig) end
                release(held)
                return nil, 'The game did not put the new piece on; your previous look is back.'
            end
        end
        release(held)
        local synced, serr = syncWardrobe(ped)
        if not synced then
            nMenu.Notify('~r~Your look is on, but the game\'s wardrobe wasn\'t updated (' .. tostring(serr)
                .. '); the game may put your old appearance back.')
        end
        return true
    end)
    busy = false
    if not ok then return nil, tostring(a) end
    return a, b
end

-- A change from the menus: scrolling a list asks for many in a row, so only the newest waits and goes once the
-- current one is done (and the player stopped scrolling for a moment).
local pending, worker = nil, false
function L.Queue(edit, done)
    pending = { edit = edit, done = done, at = GetGameTimer() }
    if worker then return end
    worker = true
    CreateThread(function()
        while pending do
            while pending and GetGameTimer() - pending.at < 350 do Wait(50) end
            local job = pending
            pending = nil
            if job then
                local ok, err = L.Apply(job.edit)
                if job.done then job.done(ok, err) elseif not ok then nMenu.Notify('~r~' .. tostring(err)) end
            end
        end
        worker = false
    end)
end

-- Pieces and records -------------------------------------------------------------------------------------------------

-- The keys a catalogue entry puts on (a set when the piece is several kits together).
function L.EntryKeys(entry)
    local set = cat.sets[tostring(entry[1])]
    if set then
        local keys = {}
        for _, k in ipairs(set) do keys[#keys + 1] = L.Key(k[1], k[2]) end
        return keys
    end
    return { L.Key(entry[1], entry[2]) }
end

-- The edit that puts one catalogue piece of `kind` on.
function L.EntryEdit(kind, entry)
    return { add = L.EntryKeys(entry), clearCosmetic = kind == 'makeup', clearHairExtra = kind == 'hair' or kind == 'barber' }
end

-- Which catalogue side ('female' or 'male') fits the player: the model when it's a known one, else the side more of
-- the worn pieces come from.
function L.Gender(ped)
    ped = ped or PlayerPedId()
    local model = GetEntityModel(ped)
    if FEMALE_MODELS[model] then return 'female' end
    if MALE_MODELS[model] then return 'male' end
    if not L.Catalogue() then return 'female' end
    local f, m = 0, 0
    for _, item in ipairs(L.Worn(ped) or {}) do
        if cat.byItem.female[item] then f = f + 1 end
        if cat.byItem.male[item] then m = m + 1 end
    end
    return m > f and 'male' or 'female'
end

-- A record of the worn look, as nMenu saves characters and outfits: the catalogue pieces worn (item and state
-- index): one per appearance kind, every clothing piece (tops can be several layers), the makeup kits (version 4:
-- each worn makeup kit; earlier versions missed the kits of makeup sets), and the body and face shape controls
-- (version 3). Pieces outside the catalogue aren't recorded.
function L.Snapshot(gender, ped)
    if not L.Catalogue() then return nil end
    gender = gender or L.Gender(ped)
    local rec = { version = 4, gender = gender, pieces = {}, clothes = {}, makeup = {}, shape = {} }
    for _, item in ipairs(L.Worn(ped or PlayerPedId()) or {}) do
        local hit = cat.byItem[gender][item]
        if cat.sliderOf[item] then
            table.insert(rec.shape, item)
        elseif cat.cosmeticSet[item] then
            table.insert(rec.makeup, { item, cat.cosmeticState[item] or 0 })
        elseif hit then
            local e = cat[gender][hit.kind][hit.index]
            if hit.kind == 'makeup' then
                table.insert(rec.makeup, { e[1], e[2] })
            elseif L.IsClothing(hit.kind) then
                table.insert(rec.clothes, { e[1], e[2] })
            else
                rec.pieces[hit.kind] = { e[1], e[2] }
            end
        end
    end
    return rec
end

-- Every slot clothing of a catalogue side goes in.
local clothingSlots = {}
function L.ClothingSlots(gender)
    if clothingSlots[gender] then return clothingSlots[gender] end
    local set = {}
    for kind in pairs(CLOTHING) do
        for _, e in ipairs(cat[gender][kind] or {}) do
            local s = L.Slot(e[1])
            if s ~= 0 then set[s] = true end
        end
    end
    clothingSlots[gender] = set
    return set
end

-- Puts a record on. clothingOnly: only the clothing (Player Appearance's saved outfits over the current face).
-- Clothing slots the record leaves bare are emptied, so the outfit is exactly the saved one.
function L.ApplyRecord(rec, clothingOnly)
    if not L.Catalogue() or type(rec) ~= 'table' or type(rec.pieces) ~= 'table' then return nil, 'Invalid record.' end
    local gender = rec.gender == 'male' and 'male' or 'female'
    local keys, makeup = {}, {}
    local function add(piece, into)
        into = into or keys
        if type(piece) ~= 'table' or not piece[1] then return end
        local set = cat.sets[tostring(piece[1])]
        if set then
            for _, k in ipairs(set) do into[#into + 1] = L.Key(k[1], k[2]) end
        else
            into[#into + 1] = L.Key(piece[1], piece[2])
        end
    end
    if not clothingOnly then
        for kind, piece in pairs(rec.pieces) do if L.KINDS[kind] then add(piece) end end
        -- Makeup kits all go on (they aren't deduplicated by slot like the rest).
        for _, piece in ipairs(rec.makeup or {}) do add(piece, makeup) end
        for _, item in ipairs(rec.shape or {}) do
            if cat.sliderOf[item] then keys[#keys + 1] = L.Key(item, 0) end
        end
    end
    for _, piece in ipairs(rec.clothes or {}) do add(piece) end
    -- Two pieces can't share a slot: the last one wins.
    local bySlot = {}
    for _, key in ipairs(keys) do bySlot[L.Slot(key)] = key end
    -- The old makeup comes off when the record has makeup, and (version 4, which records makeup reliably) when it has
    -- none: a character saved without makeup is put on without it.
    local version = tonumber(rec.version) or 0
    local edit = { add = {}, removeSlots = {}, clearCosmetic = not clothingOnly and (#makeup > 0 or version >= 4) }
    for _, key in pairs(bySlot) do edit.add[#edit.add + 1] = key end
    for _, key in ipairs(makeup) do edit.add[#edit.add + 1] = key end
    for s in pairs(L.ClothingSlots(gender)) do
        if not bySlot[s] then edit.removeSlots[s] = true end
    end
    -- A character saved with its body controls (version 3) clears the controls it doesn't have; older records leave
    -- the worn ones alone.
    if not clothingOnly and version >= 3 then
        for layer in pairs(cat.shapeLayers) do
            if not bySlot[layer] then edit.removeSlots[layer] = true end
        end
    end
    return L.Apply(edit)
end

-- Body (the trainer's "Skin tone & build") --------------------------------------------------------------------------

local BODY_KINDS = { 'bodyuppers', 'bodylowers' }
L.BODY_KINDS = BODY_KINDS

-- The catalogue entry of `kind` the player wears, if any.
function L.WornEntry(gender, kind, worn)
    for _, item in ipairs(worn or L.Worn(PlayerPedId()) or {}) do
        local hit = cat.byItem[gender][item]
        if hit and hit.kind == kind then return cat[gender][kind][hit.index] end
    end
end

-- A piece's tone number (1-6, 0 unknown), and its tone name.
function L.ToneOf(entry) return entry and entry[5] or 0 end
function L.ToneName(tone) return cat.tones[tone] or 'Unknown' end

-- The body pieces that give both body layers `tone`, keeping the closest variants (trainer match_body: same model,
-- then same normal map). A layer already in that tone stays. Returns the keys to put on, or nil and a message.
function L.MatchBody(gender, tone, worn)
    worn = worn or L.Worn(PlayerPedId()) or {}
    local keys = {}
    for _, kind in ipairs(BODY_KINDS) do
        local current = L.WornEntry(gender, kind, worn)
        if L.ToneOf(current) ~= tone then
            local best, bestScore
            for _, e in ipairs(cat[gender][kind] or {}) do
                if e[5] == tone then
                    local score = 0
                    if current and current[7] and current[7] ~= '0000000000000000' and current[7] == e[7] then score = score + 4 end
                    if current and current[8] and current[8] ~= '0000000000000000' and current[8] == e[8] then score = score + 2 end
                    if not bestScore or score > bestScore then best, bestScore = e, score end
                end
            end
            if not best then return nil, ('No %s in the %s tone.'):format(L.KINDS[kind]:lower(), L.ToneName(tone)) end
            keys[#keys + 1] = L.Key(best[1], best[2])
        end
    end
    return keys
end

-- The shape keys of a build, and every shape layer (a build replaces all the controls).
function L.BuildEdit(build)
    local edit = { add = {}, removeSlots = {} }
    for layer in pairs(cat.shapeLayers) do edit.removeSlots[layer] = true end
    for _, item in ipairs(build.items or {}) do edit.add[#edit.add + 1] = L.Key(item, 0) end
    return edit
end

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    for model in pairs(heldModels) do SetModelAsNoLongerNeeded(model) end
end)
