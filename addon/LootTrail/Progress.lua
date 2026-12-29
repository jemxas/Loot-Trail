-- Loot Trail: progress touches (1.6).
--
-- - Each guide item's level (the level the game says you need to wear it) and
--   whether it's Bind on Equip (so it might be on the Auction House).
-- - New gear unlocked: when you reach the level for guide gear, the same warning
--   box and sound as Roll Need, and a gold NEW tag on it in the Loot Trail window.
--   Hovering it dims the tag; the next time the window opens, dimmed tags are gone.
-- - Milestone complete: every piece of a milestone collected gives a gold crown on
--   its tab and a popup with a victory sound of its own.
-- - Zone line: entering a zone with guide gear says "N items in this zone" in chat.
-- - Crafting: crafted guide gear, with materials read from your own profession
--   window and counted from your bags.
-- - Talent highlights: the talent your guide says to take next gets a gold box in
--   the game's talent window, or in Daylight UI's when that stands in for it.

local _, ns = ...
if ns.off then return end
local GT = ns.GT

local P = {}   -- this file's helpers, kept in one table

-- The bubbles' colors, from the window's palette: gold NEW, purple Lv, green AH,
-- and on Crafting: orange skill needed, blue BOE, pink BOP, teal alt.
GT.BADGE = {
    gold = { 0.949, 0.722, 0.322 }, goldBg = { 0.949, 0.722, 0.322, 0.25 },
    purple = { 0.663, 0.545, 0.878 }, purpleInk = { 0.89, 0.85, 0.98 }, purpleBg = { 0.663, 0.545, 0.878, 0.16 },
    green = { 0.55, 0.85, 0.55 }, greenBg = { 0.55, 0.85, 0.55, 0.16 },
    orange = { 0.937, 0.604, 0.337 }, orangeInk = { 0.973, 0.741, 0.553 }, orangeBg = { 0.937, 0.604, 0.337, 0.16 },
    blue = { 0.498, 0.722, 0.918 }, blueInk = { 0.71, 0.847, 0.969 }, blueBg = { 0.498, 0.722, 0.918, 0.16 },
    pink = { 0.91, 0.529, 0.627 }, pinkInk = { 0.969, 0.706, 0.773 }, pinkBg = { 0.91, 0.529, 0.627, 0.16 },
    teal = { 0.435, 0.812, 0.753 }, tealInk = { 0.663, 0.91, 0.867 }, tealBg = { 0.435, 0.812, 0.753, 0.16 },
    copper = { 0.851, 0.573, 0.353 }, copperInk = { 0.94, 0.725, 0.541 }, copperBg = { 0.851, 0.573, 0.353, 0.16 },
}

-- Runs a game function: its answers, or nil when it fails. An answer the game hides from
-- add-ons is nil too, so it's never tested or compared (that's an error).
function P.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    local n = table.maxn(r)
    for i = 2, n do if GT.IsSecret(r[i]) then r[i] = nil end end
    return unpack(r, 2, n)
end

function P.Lower(s) return type(s) == "string" and string.lower(s) or "" end

-- Saved per character: { guides = { [guide] = { unlocked, new, crowns, seedLevel, crownSeeded } }, recipes, scanned }.
function P.Char()
    LootTrailCharDB = type(LootTrailCharDB) == "table" and LootTrailCharDB or {}
    local c = LootTrailCharDB
    c.lt16 = type(c.lt16) == "table" and c.lt16 or {}
    local s = c.lt16
    s.guides = type(s.guides) == "table" and s.guides or {}
    s.recipes = type(s.recipes) == "table" and s.recipes or {}
    s.scanned = type(s.scanned) == "table" and s.scanned or {}
    -- The first 1.6 beta could save other players' linked professions: start over once.
    if s.recipesV ~= 2 then s.recipes, s.scanned, s.recipesV = {}, {}, 2 end
    return s
end
function P.Book(g)
    local s = P.Char()
    local k = (g.title or "") .. "|" .. (g.madeBy or "")
    s.guides[k] = type(s.guides[k]) == "table" and s.guides[k] or {}
    local b = s.guides[k]
    b.unlocked = type(b.unlocked) == "table" and b.unlocked or {}
    b.new = type(b.new) == "table" and b.new or {}
    b.crowns = type(b.crowns) == "table" and b.crowns or {}
    return b
end
function P.Guide()
    local g = GT.ActiveGuide and GT.ActiveGuide()
    if g and g.format == 2 then return g end
    return nil
end

-- Item facts --------------------------------------------------------------------------------

local facts = {}
-- { minLevel, bind, boe } for an item, from the game once it knows the item (it asks for it if not).
function GT.ItemFacts(itemID, name)
    local id = tonumber(itemID) or 0
    local key = id > 0 and id or P.Lower(name)
    if key == "" then return {} end
    local f = facts[key]
    if f and (f.done or f.failed) then return f end
    f = f or {}
    facts[key] = f
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local q = id > 0 and id or name
    local n, _, _, _, minLevel, _, _, _, _, _, _, _, _, bind = P.Call(get, q)
    n = GT.Plain and GT.Plain(n) or n
    if n then
        f.minLevel = tonumber(GT.Plain and GT.Plain(minLevel) or minLevel) or 0
        f.bind = tonumber(GT.Plain and GT.Plain(bind) or bind)   -- 1 = when picked up, 2 = when equipped
        f.boe = f.bind == 2
        f.done = true
    elseif id > 0 then
        f.asked = f.asked or ((GetTime and GetTime()) or 0)
        if C_Item and C_Item.RequestLoadItemDataByID then P.Call(C_Item.RequestLoadItemDataByID, id) end
    end
    return f
end
function GT.ClearItemFacts() facts = {} end

-- True while the game is still loading an item, so its level isn't known yet.
-- After FACT_WAIT seconds the guide's own level is used instead.
P.FACT_WAIT = 30
function P.StillLoading(r)
    local f = GT.ItemFacts(r.itemID, r.name)
    if f.done or f.failed or not f.asked then return false end
    return ((GetTime and GetTime()) or 0) - f.asked < P.FACT_WAIT
end
-- The game finished loading an item: true if Loot Trail was waiting for it.
-- One the game doesn't have isn't asked for again; the guide's level is used.
function P.FactArrived(itemID, ok)
    local f = facts[tonumber(itemID) or 0]
    if not f or f.done or f.failed then return false end
    if ok == false then f.failed = true end
    return true
end

-- The level you need to wear it: the game's, or the guide's when the game doesn't know yet.
function GT.ReqLevel(r)
    if not r then return 0 end
    local f = GT.ItemFacts(r.itemID, r.name)
    if (f.minLevel or 0) > 0 then return f.minLevel end
    return tonumber(r.level) or 0
end
function GT.IsBoE(r)
    if not r then return false end
    return GT.ItemFacts(r.itemID, r.name).boe == true
end

-- The warning box (the same one as Roll Need) ------------------------------------------------

function P.Popup(title, text, sound)
    if not GT.Opt("alert") then return end
    if GT.ShowAlert then pcall(GT.ShowAlert, text, nil, title) end
    if not GT.Opt("sound") then return end
    if sound == "victory" then
        GT.PlayVictory()
    elseif PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING)
    end
end

-- Victory sounds to pick from (Config > Behavior, or /ltrail sounds to hear them all).
GT.VICTORY_SOUNDS = {
    { label = "Level up", kit = "LEVELUP", id = 888 },
    { label = "Quest complete", kit = "IG_QUEST_LIST_COMPLETE", id = 878 },
    { label = "Legendary loot", kit = "UI_LEGENDARY_LOOT_TOAST", id = 63971 },
    { label = "Ready check", kit = "READY_CHECK", id = 8960 },
}
function GT.PlayVictory(n)
    local s = GT.VICTORY_SOUNDS[tonumber(n) or tonumber(GT.Opt("victorySound")) or 1] or GT.VICTORY_SOUNDS[1]
    if not PlaySound then return false end
    local kit = SOUNDKIT and SOUNDKIT[s.kit]
    if kit and P.Call(PlaySound, kit) then return true end
    return P.Call(PlaySound, s.id) and true or false
end
function GT.SoundTest()
    for i, s in ipairs(GT.VICTORY_SOUNDS) do
        local play = function()
            GT.Say("Victory sound " .. i .. ": " .. s.label .. (GT.PlayVictory(i) and "" or " (this game doesn't have it)"))
        end
        if C_Timer and C_Timer.After then C_Timer.After((i - 1) * 3, play) else play() end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(#GT.VICTORY_SOUNDS * 3, function() GT.Say("Pick one in Config > Behavior > Milestone complete sound.") end)
    end
end

-- New gear unlocked ------------------------------------------------------------------------

-- Marks guide gear you've reached the level for. The first look at a guide only
-- remembers what's already open (no tags); after that, newly opened gear gets NEW.
-- Items the game is still loading wait for a later look, and only gear that needs
-- more than your level at the first look counts as newly opened.
function GT.CheckUnlocks(quiet)
    local g = P.Guide()
    if not g then return 0 end
    local b = P.Book(g)
    local level = GT.PlayerLevel()
    -- (A guide first looked at by an older beta has no first level saved: it starts from now.)
    b.seedLevel = tonumber(b.seedLevel) or level
    local fresh = 0
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        local k = P.Lower(r.name)
        if k ~= "" and not b.unlocked[k] and not P.StillLoading(r) then
            local req = GT.ReqLevel(r)
            if req <= level then
                b.unlocked[k] = true
                if req > b.seedLevel and not r.have then
                    if not b.new[k] then fresh = fresh + 1 end
                    b.new[k] = 1
                end
            end
        end
    end
    if fresh > 0 and not quiet and GT.Opt("gearUnlocked") then
        P.Popup("New gear unlocked")   -- just that, to keep the screen clean
    end
    if fresh > 0 and GT.WindowRefresh then pcall(GT.WindowRefresh) end
    return fresh
end

-- 1 bright NEW, 2 dimmed (hovered since the window opened), nil none.
function GT.NewTag(name)
    local g = P.Guide()
    if not g then return nil end
    return P.Book(g).new[P.Lower(name)]
end
function GT.SeeNew(name)
    local g = P.Guide()
    if not g then return false end
    local b = P.Book(g)
    local k = P.Lower(name)
    if b.new[k] == 1 then b.new[k] = 2; return true end
    return false
end
-- The window opened: tags hovered last time are gone.
function GT.ClearSeenNew()
    local g = P.Guide()
    if not g then return end
    local b = P.Book(g)
    for k, v in pairs(b.new) do if v ~= 1 then b.new[k] = nil end end
end

-- Milestone complete -----------------------------------------------------------------------

-- Have and total for a milestone, one piece per slot (as My Loot Trail Path counts them).
function GT.MilestoneCount(g, bracket)
    local bySlot, have, total = {}, 0, 0
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        if r.bracket == bracket and not bySlot[r.slot] then
            bySlot[r.slot] = true
            total = total + 1
            if r.have then have = have + 1 end
        end
    end
    return have, total
end
function GT.HasCrown(bracket)
    local g = P.Guide()
    return g and P.Book(g).crowns[bracket] == true or false
end
function P.MilestoneName(bracket) return bracket == "bis" and "Best in slot" or ("Level " .. bracket) end
function GT.CheckCrowns(quiet)
    local g = P.Guide()
    if not g then return 0 end
    local b = P.Book(g)
    local first = not b.crownSeeded
    local won = 0
    for _, m in ipairs(GT.MILESTONES or {}) do
        local have, total = GT.MilestoneCount(g, m[1])
        if total > 0 and have >= total and not b.crowns[m[1]] then
            b.crowns[m[1]] = true
            if not first then
                won = won + 1
                if not quiet and GT.Opt("crownAlert") then
                    P.Popup(P.MilestoneName(m[1]) .. " gear complete", nil, "victory")
                end
            end
        end
    end
    b.crownSeeded = true
    if won > 0 and GT.WindowRefresh then pcall(GT.WindowRefresh) end
    return won
end

-- Zone line -------------------------------------------------------------------------------

-- One spelling per zone: lower case, no "The", and the names guides use for the same place.
P.ZONE_ALIAS = { ["sunken temple"] = "temple of atal'hakkar", ["stormwind stockade"] = "stockade", ["stormwind stockades"] = "stockade",
    ["upper blackrock spire"] = "blackrock spire", ["lower blackrock spire"] = "blackrock spire" }
function P.ZoneKey(name)
    local z = string.gsub(P.Lower(name), "^%s+", "")
    z = string.gsub(z, "%s+$", "")
    z = string.gsub(z, "^the%s+", "")
    return P.ZONE_ALIAS[z] or z
end
-- The zones a gear piece can be in, as a set of zone keys. Guides write them as
-- "Wailing Caverns", "Scarlet Monastery: Library", "WANTED: Hogger (Elwynn Forest)",
-- "Agmond's Fate [Uldaman]", "The Green Drake (Hunter class quest, Sunken Temple)",
-- "Illiyana Moonblaze (Warsong Gulch, Honored)" or "Pix Xizzix, Stranglethorn Vale (75 ...)".
function GT.GearZones(r)
    local out = {}
    local where = r and r.where or ""
    local function add(text)
        for part in string.gmatch(text, "[^,]+") do
            local k = P.ZoneKey(part)
            if k ~= "" then out[k] = true end
            local wing = string.match(part, "^(.-):")   -- a dungeon's wing: the dungeon counts
            if wing and P.ZoneKey(wing) ~= "" then out[P.ZoneKey(wing)] = true end
        end
    end
    local before, inside = string.match(where, "^(.-)%s*[%(%[]([^%)%]]*)[%)%]]%s*$")
    if inside then add(inside) end
    -- A quest's own name isn't a zone, unless it's all there is.
    if not inside then add(where) elseif r.source ~= "Quest" then add(before) end
    return out
end
-- Guide gear in this zone that you can wear now or soon, and don't have.
function GT.ZoneItems(zone)
    local g = P.Guide()
    local out, seen = {}, {}
    if not (g and type(zone) == "string" and zone ~= "") then return out end
    local level = GT.PlayerLevel()
    local want = { [GT.BracketNow and GT.BracketNow(level) or ""] = true }
    if GT.CurrentMilestone then want[GT.CurrentMilestone(level)] = true end
    local z = P.ZoneKey(zone)
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        local k = P.Lower(r.name)
        if not r.have and want[r.bracket] and not seen[k] and GT.GearZones(r)[z] and GT.ReqLevel(r) <= level + 2 then
            seen[k] = true
            out[#out + 1] = r
        end
    end
    return out
end
P.lastZone, P.lastAt = nil, 0
function GT.ZoneLine()
    if not GT.Opt("zoneLine") then return nil end
    local zone = GT.Plain and GT.Plain(P.Call(GetRealZoneText)) or P.Call(GetRealZoneText)
    if type(zone) ~= "string" or zone == "" then return nil end
    local now = (GetTime and GetTime()) or 0
    if zone == P.lastZone and now - P.lastAt < 10 then return nil end
    P.lastZone, P.lastAt = zone, now
    local n = #GT.ZoneItems(zone)
    if n == 0 then return nil end
    local line = n == 1 and "1 item in this zone" or (n .. " items in this zone")
    GT.Say(line)
    return line
end

-- Crafting --------------------------------------------------------------------------------

P.CRAFTER = { blacksmithing = "Blacksmith", leatherworking = "Leatherworker", tailoring = "Tailor", engineering = "Engineer",
    jewelcrafting = "Jewelcrafter", alchemy = "Alchemist", enchanting = "Enchanter", inscription = "Scribe", cooking = "Cook" }
function GT.Crafter(prof) return P.CRAFTER[P.Lower(prof)] or ((prof or "crafter") .. " crafter") end
-- "Ask a Tailor", "Ask an Enchanter".
function GT.AskCrafter(prof)
    local who = GT.Crafter(prof)
    return (string.find(who, "^[AEIOUaeiou]") and "Ask an " or "Ask a ") .. who
end

-- Your professions (lower case names) and your skill in each: a number, or true when it isn't known.
function GT.MyProfessions()
    local out = {}
    if GetProfessions and GetProfessionInfo then
        local a, b, c, d, e, f = P.Call(GetProfessions)
        for _, i in pairs({ a, b, c, d, e, f }) do
            if i then
                local name, _, rank = P.Call(GetProfessionInfo, i)
                if type(name) == "string" then out[string.lower(name)] = tonumber(rank) or true end
            end
        end
    end
    if GetNumSkillLines and GetSkillLineInfo then
        for i = 1, (P.Call(GetNumSkillLines) or 0) do
            local name, header, _, rank = P.Call(GetSkillLineInfo, i)
            if type(name) == "string" and not header then out[string.lower(name)] = tonumber(rank) or true end
        end
    end
    for prof in pairs(P.Char().scanned) do out[prof] = out[prof] or true end
    return out
end

-- True when the open profession window isn't yours: linked in chat, a guild member's, or an NPC's.
function P.NotMyTradeSkill()
    local T = C_TradeSkillUI
    return (T and (P.Call(T.IsTradeSkillLinked) or P.Call(T.IsTradeSkillGuild) or P.Call(T.IsTradeSkillGuildMember) or P.Call(T.IsNPCCrafting))
        or P.Call(IsTradeSkillLinked)) and true or false
end
-- Reads your open profession window: every recipe you know, with its materials.
function GT.ScanTradeSkill()
    if P.NotMyTradeSkill() then return 0 end
    local s = P.Char()
    local found = 0
    local prof
    local function keep(product, mats)
        if type(product) == "string" and product ~= "" then
            s.recipes[string.lower(product)] = { prof = prof, mats = mats }
            found = found + 1
        end
    end
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
        local base = P.Call(C_TradeSkillUI.GetBaseProfessionInfo)
        prof = type(base) == "table" and base.professionName or nil
        for _, id in ipairs(P.Call(C_TradeSkillUI.GetAllRecipeIDs) or {}) do
            local info = P.Call(C_TradeSkillUI.GetRecipeInfo, id)
            if type(info) == "table" and info.learned then
                local sch = P.Call(C_TradeSkillUI.GetRecipeSchematic, id, false)
                local mats = {}
                local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
                for _, slot in ipairs(type(sch) == "table" and sch.reagentSlotSchematics or {}) do
                    local rg = slot.reagents and slot.reagents[1]
                    -- Only what the recipe always takes, not its optional extras.
                    if rg and rg.itemID and (not basic or slot.reagentType == nil or slot.reagentType == basic) then
                        local rn = P.Call((C_Item and C_Item.GetItemNameByID) or GetItemInfo, rg.itemID)
                        mats[#mats + 1] = { id = rg.itemID, name = rn or ("Item " .. rg.itemID), need = slot.quantityRequired or 1 }
                    end
                end
                local product = sch and sch.outputItemID and P.Call((C_Item and C_Item.GetItemNameByID) or GetItemInfo, sch.outputItemID)
                keep(product or info.name, mats)
            end
        end
    elseif GetNumTradeSkills and GetTradeSkillInfo then
        prof = P.Call(GetTradeSkillLine)
        for i = 1, (P.Call(GetNumTradeSkills) or 0) do
            local name, kind = P.Call(GetTradeSkillInfo, i)
            if name and kind ~= "header" and kind ~= "subheader" then
                local mats = {}
                for r = 1, (P.Call(GetTradeSkillNumReagents, i) or 0) do
                    local rn, _, need = P.Call(GetTradeSkillReagentInfo, i, r)
                    local link = P.Call(GetTradeSkillReagentItemLink, i, r)
                    local id = type(link) == "string" and tonumber(string.match(link, "item:(%d+)")) or nil
                    if rn then mats[#mats + 1] = { id = id, name = rn, need = tonumber(need) or 1 } end
                end
                local link = P.Call(GetTradeSkillItemLink, i)
                local product = type(link) == "string" and string.match(link, "%[(.-)%]") or name
                keep(product, mats)
            end
        end
    end
    if type(prof) == "string" and prof ~= "" and found > 0 then s.scanned[string.lower(prof)] = true end
    if found > 0 and GT.WindowRefresh then pcall(GT.WindowRefresh) end
    return found
end

-- How many you have in your bags (not the bank).
function GT.BagCount(id, name)
    local q = (tonumber(id) or 0) > 0 and tonumber(id) or name
    if not q then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    return tonumber(P.Call(fn, q, false)) or 0
end

-- How many are in your bank. The game may only count the bank while it's open, so Loot Trail
-- keeps what it saw at your last visit (P.SaveBank) and uses that when the game says none.
function GT.BankCount(id, name)
    local q = (tonumber(id) or 0) > 0 and tonumber(id) or name
    if not q then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    local live = math.max(0, (tonumber(P.Call(fn, q, true, false, true)) or 0) - GT.BagCount(id, name))
    if live > 0 or P.bankOpen then return live end
    local saved = P.Char().bank
    return type(saved) == "table" and tonumber(saved[tostring(q)]) or 0
end
-- With the bank open: remembers how many of each material you have there.
function P.SaveBank()
    if not P.bankOpen then return end
    local s, bank = P.Char(), {}
    for _, rec in pairs(s.recipes) do
        for _, m in ipairs(type(rec) == "table" and rec.mats or {}) do
            local q = (tonumber(m.id) or 0) > 0 and tonumber(m.id) or m.name
            local n = q and GT.BankCount(m.id, m.name) or 0
            if n > 0 then bank[tostring(q)] = n end
        end
    end
    s.bank = bank
end

-- Your characters' professions, so Crafting can name an alt:
-- { name, ruleset, faction, profs = { [lower name] = skill } }, by first name and surname.
-- WoW Forever has one realm for each ruleset (Normal, PvP, Roleplay...), so its name tells the ruleset.
function P.Me()
    local name, surname = P.Call(UnitName, "player")
    if type(name) ~= "string" then return nil end
    return name, type(surname) == "string" and surname ~= "" and (name .. " " .. surname) or name,
        P.Call(UnitFactionGroup, "player"), P.Call(GetRealmName)
end
function P.SaveAlt()
    local name, full, faction, ruleset = P.Me()
    if not (name and type(faction) == "string") then return end
    local profs, any = {}, false
    for prof, skill in pairs(GT.MyProfessions()) do
        if type(skill) == "number" then profs[prof] = skill; any = true end
    end
    if not any then return end   -- none yet, or the game hasn't loaded them
    P.Seen()                     -- makes the saved table
    LootTrailDB.alts = type(LootTrailDB.alts) == "table" and LootTrailDB.alts or {}
    LootTrailDB.alts[full .. "|" .. (ruleset or "")] = { name = name, ruleset = ruleset, faction = faction, profs = profs }
end
-- Your alt with the most skill in a profession: { name, skill }, or nil. Only one on your faction
-- and ruleset, because no other can send you the gear.
function GT.AltWith(prof)
    local name, full, faction, ruleset = P.Me()
    local all = type(LootTrailDB) == "table" and LootTrailDB.alts
    local best
    if not (name and faction and type(all) == "table") then return nil end
    for key, a in pairs(all) do
        local skill = type(a) == "table" and type(a.profs) == "table" and tonumber(a.profs[P.Lower(prof)])
        if skill and key ~= full .. "|" .. (ruleset or "") and a.faction == faction and a.ruleset == ruleset
            and (not best or skill > best.skill or (skill == best.skill and a.name < best.name)) then
            best = { name = a.name, skill = skill }
        end
    end
    return best
end

-- The profession skill you need to learn each crafted item's recipe, by lower-case item name.
-- The game doesn't tell add-ons this, so the list is kept by hand: when a guide gets new crafted
-- gear, add it here. Only checked numbers go in; an item that isn't listed
-- shows the skill its guide code gives (the website's prompt asks for it), or no number.
GT.RECIPE_SKILL = {
    -- Blacksmithing
    ["copper claymore"] = 25,
    ["barbaric iron helm"] = 150, ["barbaric iron shoulders"] = 135,
    ["crusader's silvered chain helm"] = 95, ["crusader's silvered chain leggings"] = 125,
    ["depleted thorium sabatons"] = 300, ["evergreen shield"] = 300, ["forest defender's axe"] = 300,
    ["greenhammer"] = 300, ["heavy mithril pants"] = 185, ["justice gauntlets"] = 300,
    ["justice legguards"] = 300, ["justice pauldrons"] = 300, ["lionheart helm"] = 300,
    ["ornate mithril gloves"] = 195, ["ornate mithril pants"] = 195, ["patterned bronze bracers"] = 95, ["persuader"] = 300,
    ["sageblade"] = 300, ["shining mithril breastplate"] = 195, ["silvered bronze shoulders"] = 100,
    ["stalwart helm"] = 300, ["titanic leggings"] = 300, ["truesilver gauntlets"] = 200, ["veteran's gloves"] = 80,
    -- Enchanting
    ["frozen heart of the mountain"] = 265, ["greater magic wand"] = 70, ["lesser magic wand"] = 10, ["libram of invocation"] = 210,
    ["tenets of the silver hand"] = 130, ["torch of light"] = 300,
    -- Engineering
    ["core marksman rifle"] = 300, ["gnomish universal remote"] = 125,
    -- Leatherworking
    ["brawler's leather hood"] = 100, ["dawn armor"] = 300, ["devilsaur gauntlets"] = 265,
    ["devilsaur leggings"] = 290, ["grimstitch boots"] = 300, ["grimstitch pants"] = 300,
    ["hide of the wild"] = 300, ["might of the timbermaw"] = 265, ["shifting cloak"] = 300,
    ["stormshroud armor"] = 260, ["stormshroud gloves"] = 290, ["stormshroud pants"] = 250,
    ["stormshroud shoulders"] = 270,
    -- Tailoring
    ["belt of the archmage"] = 295, ["demonheart gloves"] = 300, ["demonheart spaulders"] = 300, ["dreamweave circlet"] = 205, ["dreamweave gloves"] = 190, ["dreamweave vest"] = 190,
    ["fel cape"] = 300, ["fiery sandals"] = 235, ["green silk armor"] = 130, ["hands of darkness"] = 120,
    ["heavy woolen cloak"] = 80, ["icy cloak"] = 165, ["manaflare boots"] = 300, ["manaflare gloves"] = 300,
    ["mantle of the timbermaw"] = 290, ["mooncloth circlet"] = 280, ["mooncloth gloves"] = 280,
    ["netherflame cuffs"] = 205, ["netherfroth cuffs"] = 205, ["nethergeld cuffs"] = 205,
    ["pauldrons of conviction"] = 300, ["pristine circlet"] = 100, ["red mageweave pants"] = 180,
    ["reinforced woolen shoulders"] = 95, ["robe of the archmage"] = 295, ["runecloth cloak"] = 220,
    ["shadow circlet"] = 100, ["shadow hood"] = 135, ["silky circlet"] = 100, ["spidersilk boots"] = 100, ["star belt"] = 165,
    ["swarmtender's footpads"] = 295, ["truefaith vestments"] = 295, ["wisdom of the timbermaw"] = 255,
}

-- Where each recipe comes from, checked in WoW Forever sources, by lower-case item name.
-- An item that isn't listed shows what its guide code says, or nothing until you see it in game.
-- { A = , H = } when each faction has its own vendor.
GT.RECIPE_FROM = {
    ["barbaric iron helm"] = "Quest: Horns of Frenzy",
    ["barbaric iron shoulders"] = "Quest: On Iron Pauldrons",
    ["belt of the archmage"] = "In Knot Thimblejack's Cache (Dire Maul)",
    ["brawler's leather hood"] = { A = "Sold by Daniel Stitchsong (Redridge Mountains)", H = "Sold by Pawani (The Barrens)" },
    ["copper claymore"] = "Taught by trainers",
    ["crusader's silvered chain helm"] = { A = "Sold by Stondry Darkhammer (Redridge Mountains)", H = "Sold by Gor'mak (The Barrens)" },
    ["crusader's silvered chain leggings"] = { A = "Sold by Stondry Darkhammer (Redridge Mountains)", H = "Sold by Gor'mak (The Barrens)" },
    ["dawn armor"] = "Dropped by Gordok Ogre-Mage (Feralas)",
    ["demonheart gloves"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["demonheart spaulders"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["depleted thorium sabatons"] = "Dropped by raid trash (Hyjal Summit, The Barrow Deeps)",
    ["devilsaur gauntlets"] = "Sold by Nergal or dropped by Devilsaur (Un'Goro Crater)",
    ["devilsaur leggings"] = "Drops in Un'Goro Crater",
    ["dreamweave circlet"] = "Taught by trainers",
    ["dreamweave gloves"] = "Taught by trainers",
    ["dreamweave vest"] = "Taught by trainers",
    ["evergreen shield"] = "Dropped by raid trash (The Barrow Deeps)",
    ["fel cape"] = "Dropped by raid trash (Hyjal Summit, The Barrow Deeps)",
    ["fiery sandals"] = { A = "Sold by Mivin Shadowweave (Redridge Mountains)", H = "Sold by Jim'bek (The Barrens)" },
    ["forest defender's axe"] = "Dropped by raid trash (Hyjal Summit, The Barrow Deeps)",
    ["frozen heart of the mountain"] = "Dropped by Mor Grayhoof (Blackrock Spire)",
    ["gnomish universal remote"] = { A = "Sold by Gearcutter Cogspinner (Ironforge)", H = "Sold by Jinky Twizzlefixxit (Thousand Needles)" },
    ["greater magic wand"] = "Taught by trainers",
    ["green silk armor"] = "World drop",
    ["greenhammer"] = "Dropped by raid trash (The Barrow Deeps)",
    ["grimstitch boots"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["grimstitch pants"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["hands of darkness"] = "World drop",
    ["heavy mithril pants"] = "World drop",
    ["heavy woolen cloak"] = "World drop",
    ["hide of the wild"] = "In Knot Thimblejack's Cache (Dire Maul)",
    ["icy cloak"] = "Dropped by Shadowforge Surveyor (Badlands)",
    ["justice gauntlets"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["justice legguards"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["justice pauldrons"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["lesser magic wand"] = "Taught by trainers",
    ["libram of invocation"] = { A = "Sold by Alynsia (Redridge Mountains)", H = "Sold by Beneris (The Barrens)" },
    ["lionheart helm"] = "World drop (best odds: Azuregos)",
    ["manaflare boots"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["manaflare gloves"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["mantle of the timbermaw"] = "Sold by Meilosh (Felwood)",
    ["might of the timbermaw"] = "Sold by Meilosh (Felwood)",
    ["mooncloth circlet"] = "World drop (best odds: Ysondre, Azuregos)",
    ["mooncloth gloves"] = "In Knot Thimblejack's Cache (Dire Maul)",
    ["netherflame cuffs"] = { A = "Sold by Mivin Shadowweave (Redridge Mountains)", H = "Sold by Jim'bek (The Barrens)" },
    ["netherfroth cuffs"] = { A = "Sold by Mivin Shadowweave (Redridge Mountains)", H = "Sold by Jim'bek (The Barrens)" },
    ["nethergeld cuffs"] = { A = "Sold by Mivin Shadowweave (Redridge Mountains)", H = "Sold by Jim'bek (The Barrens)" },
    ["ornate mithril gloves"] = "Quest: The Great Silver Deceiver",
    ["ornate mithril pants"] = "Quest: Smelt On, Smelt Off",
    ["patterned bronze bracers"] = "Taught by trainers",
    ["pauldrons of conviction"] = "Sold by Aisarra Nightmeadow (Mount Hyjal)",
    ["persuader"] = "World drop (best odds: Lethon)",
    ["pristine circlet"] = { A = "Sold by Mivin Shadowweave (Redridge Mountains)", H = "Sold by Jim'bek (The Barrens)" },
    ["red mageweave pants"] = "World drop",
    ["reinforced woolen shoulders"] = "World drop",
    ["robe of the archmage"] = "Dropped by Firebrand Pyromancer (Blackrock Spire)",
    ["runecloth cloak"] = "Sold by Darnall (Moonglade)",
    ["sageblade"] = "World drop (best odds: Ysondre, Taerar)",
    ["shadow circlet"] = { A = "Sold by Mivin Shadowweave (Redridge Mountains)", H = "Sold by Jim'bek (The Barrens)" },
    ["shadow hood"] = "World drop",
    ["shifting cloak"] = "In Knot Thimblejack's Cache (Dire Maul)",
    ["shining mithril breastplate"] = "Dropped by Outcast Necromancer, Magram Necromancer",
    ["silky circlet"] = { A = "Sold by Mivin Shadowweave (Redridge Mountains)", H = "Sold by Jim'bek (The Barrens)" },
    ["silvered bronze shoulders"] = "World drop",
    ["spidersilk boots"] = "Taught by trainers",
    ["stalwart helm"] = "Dropped by Bloodaxe Veteran (Blackrock Spire)",
    ["star belt"] = "World drop",
    ["stormshroud armor"] = "Dropped by Arkkoran Oracle (Azshara)",
    ["stormshroud gloves"] = "Dropped by The Windreaver, Princess Tempestria",
    ["stormshroud pants"] = { A = "Sold by Leonard Porter (Western Plaguelands)", H = "Sold by Werg Thickblade (Tirisfal Glades)" },
    ["stormshroud shoulders"] = "Dropped by Son of Arkkoroc (Azshara)",
    ["swarmtender's footpads"] = "Sold by Mishta (Silithus)",
    ["tenets of the silver hand"] = { A = "Sold by Alynsia (Redridge Mountains)", H = "Sold by Beneris (The Barrens)" },
    ["titanic leggings"] = "World drop (best odds: Taerar, Ysondre)",
    ["torch of light"] = "Dropped by raid trash (Hyjal Summit, The Barrow Deeps)",
    ["truefaith vestments"] = "Dropped by Grand Crusader Dathrohan (Stratholme)",
    ["truesilver gauntlets"] = "Taught by trainers",
    ["veteran's gloves"] = { A = "Sold by Stondry Darkhammer (Redridge Mountains)", H = "Sold by Gor'mak (The Barrens)" },
    ["wisdom of the timbermaw"] = "Sold by Meilosh (Felwood)",
}

-- Each crafted item's ID, for guides that only give its name: the game needs it to say whether it binds.
GT.CRAFTED_ID = {
    ["barbaric iron helm"] = 7915,
    ["barbaric iron shoulders"] = 7913,
    ["belt of the archmage"] = 18405,
    ["brawler's leather hood"] = 252504,
    ["copper claymore"] = 7955,
    ["core marksman rifle"] = 18282,
    ["crusader's silvered chain helm"] = 250532,
    ["crusader's silvered chain leggings"] = 250527,
    ["dawn armor"] = 252483,
    ["demonheart gloves"] = 273941,
    ["demonheart spaulders"] = 273942,
    ["depleted thorium sabatons"] = 279263,
    ["devilsaur gauntlets"] = 15063,
    ["devilsaur leggings"] = 15062,
    ["dreamweave circlet"] = 10041,
    ["dreamweave gloves"] = 10019,
    ["dreamweave vest"] = 10021,
    ["evergreen shield"] = 279262,
    ["fel cape"] = 279269,
    ["fiery sandals"] = 254111,
    ["forest defender's axe"] = 279260,
    ["frozen heart of the mountain"] = 249469,
    ["gnomish universal remote"] = 7506,
    ["greater magic wand"] = 11288,
    ["green silk armor"] = 7065,
    ["greenhammer"] = 279261,
    ["grimstitch boots"] = 273931,
    ["grimstitch pants"] = 273928,
    ["hands of darkness"] = 7047,
    ["heavy mithril pants"] = 7921,
    ["heavy woolen cloak"] = 4311,
    ["hide of the wild"] = 18510,
    ["icy cloak"] = 4327,
    ["justice gauntlets"] = 273909,
    ["justice legguards"] = 273916,
    ["justice pauldrons"] = 273918,
    ["lesser magic wand"] = 11287,
    ["libram of invocation"] = 249442,
    ["lionheart helm"] = 12640,
    ["manaflare boots"] = 273907,
    ["manaflare gloves"] = 273905,
    ["mantle of the timbermaw"] = 19050,
    ["might of the timbermaw"] = 19044,
    ["mooncloth circlet"] = 14140,
    ["mooncloth gloves"] = 18409,
    ["netherflame cuffs"] = 254065,
    ["netherfroth cuffs"] = 254063,
    ["nethergeld cuffs"] = 254061,
    ["ornate mithril gloves"] = 7927,
    ["ornate mithril pants"] = 7926,
    ["patterned bronze bracers"] = 2868,
    ["pauldrons of conviction"] = 273926,
    ["persuader"] = 22384,
    ["pristine circlet"] = 253949,
    ["red mageweave pants"] = 10009,
    ["reinforced woolen shoulders"] = 4315,
    ["robe of the archmage"] = 14152,
    ["runecloth cloak"] = 13860,
    ["sageblade"] = 22383,
    ["shadow circlet"] = 253955,
    ["shadow hood"] = 4323,
    ["shifting cloak"] = 18511,
    ["shining mithril breastplate"] = 250540,
    ["silky circlet"] = 253951,
    ["silvered bronze shoulders"] = 3481,
    ["spidersilk boots"] = 4320,
    ["stalwart helm"] = 250599,
    ["star belt"] = 4329,
    ["stormshroud armor"] = 15056,
    ["stormshroud gloves"] = 21278,
    ["stormshroud pants"] = 15057,
    ["stormshroud shoulders"] = 15058,
    ["swarmtender's footpads"] = 275609,
    ["tenets of the silver hand"] = 249397,
    ["titanic leggings"] = 22385,
    ["torch of light"] = 279246,
    ["truefaith vestments"] = 14154,
    ["truesilver gauntlets"] = 7938,
    ["veteran's gloves"] = 250508,
    ["wisdom of the timbermaw"] = 19047,
}

-- How you get each crafting material, by lower-case name, checked on WoW Forever sites. One that
-- couldn't be confirmed isn't listed, and the Crafting page then says nothing about it.
-- Fiery Core and Lava Core are left out on purpose: Molten Core isn't in WoW Forever yet.
GT.MATERIAL_FROM = {
    ["arcanite bar"] = "Alchemy: Thorium Bar, Arcane Crystal",
    ["black pearl"] = "Opened from Big-mouth Clams (Azshara)",
    ["blood of the mountain"] = "Mining: Dark Iron Deposits",
    ["bolt of mageweave"] = "Tailoring: 5 Mageweave Cloth",
    ["bolt of runecloth"] = "Tailoring: 5 Runecloth",
    ["bolt of silk cloth"] = "Tailoring: 4 Silk Cloth",
    ["bolt of woolen cloth"] = "Tailoring: 3 Wool Cloth",
    ["bronze bar"] = "Mining: smelt Copper Bar and Tin Bar",
    ["coarse grinding stone"] = "Blacksmithing: Coarse Stone",
    ["copper bar"] = "Mining: smelt Copper Ore",
    ["core of earth"] = "Drop: Silithus, Burning Steppes",
    ["cured rugged hide"] = "Leatherworking: cure a Rugged Hide",
    ["dark iron bar"] = "Mining: smelt Dark Iron Ore",
    ["dark rune"] = "Drop: Scholomance",
    ["delicate arcanite converter"] = "Engineering: from an Arcanite Bar",
    ["devilsaur leather"] = "Skinning: Un'Goro Crater",
    ["dream dust"] = "Disenchant green gear, level 41 to 50",
    ["elemental flux"] = "Vendor",
    ["enchanted leather"] = "Enchanting: from Rugged Leather",
    ["enchanted thorium bar"] = "Enchanting: from a Thorium Bar",
    ["essence of air"] = "Drop: Silithus",
    ["essence of earth"] = "Drop: Silithus",
    ["essence of fire"] = "Drop: Un'Goro Crater",
    ["essence of undeath"] = "Drop: Stratholme",
    ["essence of water"] = "Drop: Felwood, Eastern Plaguelands",
    ["fel leather"] = "Skinning: Mount Hyjal",
    ["fine thread"] = "Vendor: tailoring supplies",
    ["flask of oil"] = "Drop: harvest golems, Westfall",
    ["flask of supreme power"] = "Alchemy: Dreamfoil, Black Lotus",
    ["flask of the titans"] = "Alchemy: Gromsblood, Black Lotus",
    ["frost oil"] = "Alchemy: Khadgar's Whisker, Wintersbite",
    ["ghost dye"] = "Alchemy",
    ["globe of water"] = "Drop: Felwood",
    ["gold bar"] = "Mining: smelt Gold Ore",
    ["golden pearl"] = "Opened from Big-mouth Clams (Azshara)",
    ["greater magic essence"] = "Enchanting: disenchant gear",
    ["greater nether essence"] = "Enchanting: disenchant gear",
    ["green dye"] = "Vendor: leatherworking supplies",
    ["guardian stone"] = "Drop: Stone Guardians, Un'Goro Crater",
    ["heart of fire"] = "Drop: Un'Goro Crater",
    ["heart of the wild"] = "Drop: Felwood",
    ["heavy grinding stone"] = "Blacksmithing: Heavy Stone",
    ["heavy leather"] = "Skinning",
    ["heavy silken thread"] = "Vendor: tailoring supplies",
    ["heavy thorium bar"] = "Mining: smelt Heavy Thorium Ore",
    ["iridescent pearl"] = "Opened from Big-mouth Clams (Azshara)",
    ["iron bar"] = "Mining: smelt Iron Ore",
    ["iron buckle"] = "Blacksmithing: Iron Bar",
    ["ironweb spider silk"] = "Drop: Silithus",
    ["large brilliant shard"] = "Disenchant blue gear, level 51 to 60",
    ["large fang"] = "Drop: beasts, Stranglethorn Vale",
    ["large glimmering shard"] = "Enchanting: disenchant gear",
    ["large radiant shard"] = "Disenchant blue gear, level 41 to 45",
    ["larval acid"] = "Drop: Eastern Plaguelands",
    ["legionite bar"] = "Alchemy: Heavy Thorium Bar, Fel Crystal",
    ["lesser eternal essence"] = "Enchanting: disenchant gear",
    ["lesser magic essence"] = "Enchanting: disenchant gear",
    ["light leather"] = "Skinning",
    ["living essence"] = "Drop: Un'Goro Crater, Dire Maul",
    ["magenta dye"] = "Alchemy: Rosecap, Leaded Vial",
    ["malachite"] = "Mining: rare find in Copper Veins",
    ["medium leather"] = "Skinning",
    ["mithril bar"] = "Mining: smelt Mithril Ore",
    ["mooncloth"] = "Tailoring: 2 Felcloth at a moonwell",
    ["nexus crystal"] = "Disenchant epic gear, level 51 to 60",
    ["powerful mojo"] = "Drop: Eastern Plaguelands",
    ["pristine leather"] = "Skinning: rare extra find",
    ["pristine scale"] = "Skinning: rare extra find",
    ["red dye"] = "Vendor: tailoring supplies",
    ["righteous orb"] = "Drop: Stratholme",
    ["rough grinding stone"] = "Blacksmithing: Rough Stone",
    ["rugged leather"] = "Skinning: Winterspring",
    ["rune thread"] = "Vendor: tailoring supplies",
    ["shadow oil"] = "Alchemy",
    ["shadow protection potion"] = "Alchemy: Grave Moss, Kingsblood",
    ["sharp claw"] = "Drop: beasts",
    ["silken thread"] = "Vendor: tailoring supplies",
    ["silver bar"] = "Mining: smelt Silver Ore",
    ["simple wood"] = "Vendor: trade supplies",
    ["skin of shadow"] = "Drop: Scholomance",
    ["small brilliant shard"] = "Disenchant blue gear, level 46 to 50",
    ["small lustrous pearl"] = "Opened from clams",
    ["solid grinding stone"] = "Blacksmithing: Solid Stone",
    ["spider's silk"] = "Drop: Arathi Highlands",
    ["strange dust"] = "Enchanting: disenchant gear",
    ["sulfuric acid"] = "Alchemy: made from Pyrite",
    ["thick spider's silk"] = "Drop: Eastern Plaguelands",
    ["thorium bar"] = "Mining: smelt Thorium Ore",
    ["thorium tube"] = "Engineering: from Thorium Bars",
    ["tigerseye"] = "Mining: rare find in Copper Veins",
    ["truesilver bar"] = "Mining: smelt Truesilver Ore",
    ["viridian dye"] = "Alchemy: Stranglevine, Crystal Vial",
    ["weak flux"] = "Vendor",
    ["wildvine"] = "Herbalism: found with Purple Lotus",
}

-- Auction prices ---------------------------------------------------------------------------
-- Only listens: when you search the auction house yourself, the lowest price of any material your
-- recipes use is kept with the time. Loot Trail never searches or scans on its own.
-- LootTrailDB.prices = { [ruleset and faction] = { [item ID] = { price, at } } }, since each has its own auctions.
function P.Prices()
    local _, _, faction, ruleset = P.Me()
    if type(faction) ~= "string" then return nil end
    P.Seen()   -- makes the saved table
    local key = (ruleset or "") .. "|" .. faction
    LootTrailDB.prices = type(LootTrailDB.prices) == "table" and LootTrailDB.prices or {}
    LootTrailDB.prices[key] = type(LootTrailDB.prices[key]) == "table" and LootTrailDB.prices[key] or {}
    return LootTrailDB.prices[key]
end
-- The item IDs of every material in the recipes you know.
function P.Materials()
    local out = {}
    for _, rec in pairs(P.Char().recipes) do
        for _, m in ipairs(type(rec) == "table" and rec.mats or {}) do
            if tonumber(m.id) then out[tonumber(m.id)] = true end
        end
    end
    return out
end
function P.Number(v) if GT.IsSecret(v) then return nil end return tonumber(v) end
function P.KeepPrice(id, price, wanted)
    id, price = P.Number(id), P.Number(price)
    if not (id and price and price > 0 and wanted[id]) then return end
    local all = P.Prices()
    if all then all[id] = { price = math.floor(price), at = P.Call(time) or 0 } end
end
-- A list of search results: { itemKey = { itemID }, minPrice, totalQuantity }.
function P.ReadBrowse(list)
    local wanted = P.Materials()
    for _, b in ipairs(type(list) == "table" and list or {}) do
        if type(b) == "table" and type(b.itemKey) == "table" and (P.Number(b.totalQuantity) or 0) > 0 then
            P.KeepPrice(b.itemKey.itemID, b.minPrice, wanted)
        end
    end
end
-- One item opened in the auction house; the cheapest is listed first.
function P.ReadCommodity(id)
    local info = C_AuctionHouse and P.Call(C_AuctionHouse.GetCommoditySearchResultInfo, id, 1)
    if type(info) == "table" then P.KeepPrice(id, info.unitPrice, P.Materials()) end
end
-- "2s 40c", "1g 5s".
function P.Money(n)
    local out = {}
    for _, u in ipairs({ { "g", math.floor(n / 10000) }, { "s", math.floor(n / 100) % 100 }, { "c", n % 100 } }) do
        if u[2] > 0 then out[#out + 1] = u[2] .. u[1] end
    end
    return table.concat(out, " ")
end
-- "AH: 2s 40c each, seen 2 days ago", or nil when you haven't searched for it.
function GT.PriceLine(id)
    local all = tonumber(id) and P.Prices()
    local p = all and all[tonumber(id)]
    if type(p) ~= "table" or not tonumber(p.price) then return nil end
    local days = math.max(0, math.floor(((P.Call(time) or 0) - (tonumber(p.at) or 0)) / 86400))
    return "AH: " .. P.Money(p.price) .. " each, seen " .. (days == 0 and "today" or days == 1 and "1 day ago" or days .. " days ago")
end

-- Recipes you've seen in game --------------------------------------------------------------
-- When the game shows a recipe (at a trainer, at a vendor, on a body, or in a tooltip), its skill
-- and where you saw it are kept for every character: { skill, from }, by lower-case item name.
-- That beats the list above and the guide's own numbers.
function P.Seen()
    LootTrailDB = type(LootTrailDB) == "table" and LootTrailDB or {}
    local db = LootTrailDB
    db.recipesSeen = type(db.recipesSeen) == "table" and db.recipesSeen or {}
    return db.recipesSeen
end
-- What a recipe item makes: "Pattern: Star Belt" -> "star belt".
function P.RecipeMakes(name)
    local made = type(name) == "string" and string.match(name, "^[^:]+:%s*(.+)$")
    return made and P.Lower(made) or nil
end
-- Keeps what was seen. A place never overwrites one you already have.
function P.KeepRecipe(key, skill, from)
    if not key or key == "" then return false end
    skill = tonumber(skill)
    if skill and (skill < 1 or skill > 300) then skill = nil end
    if not skill and not from then return false end
    local seen = P.Seen()
    local r = type(seen[key]) == "table" and seen[key] or {}
    local changed = false
    if skill and r.skill ~= skill then r.skill = skill; changed = true end
    if from and not r.from then r.from = from; changed = true end
    seen[key] = r
    if changed and GT.WindowPane and GT.WindowPane() == "crafting" and GT.WindowRefresh then pcall(GT.WindowRefresh) end
    return changed
end
-- The skill in a tooltip line, "Requires Tailoring (205)" in the game's own language.
function P.SkillInLine(text)
    text = GT.Plain(text)
    if not text then return nil end
    if not P.minSkill then
        local f = type(ITEM_MIN_SKILL) == "string" and ITEM_MIN_SKILL or "Requires %s (%d)"
        f = string.gsub(f, "%%%d?%$?s", "\1"); f = string.gsub(f, "%%%d?%$?d", "\2")
        f = string.gsub(f, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        P.minSkill = "^" .. string.gsub(string.gsub(f, "\1", ".-"), "\2", "(%%d+)") .. "$"
    end
    return tonumber(string.match(string.gsub(string.gsub(text, "|c%x%x%x%x%x%x%x%x", ""), "|r", ""), P.minSkill))
end
function P.SkillInTooltip(data)
    for _, line in ipairs(type(data) == "table" and type(data.lines) == "table" and data.lines or {}) do
        local n = P.SkillInLine(line.leftText)
        if n then return n end
    end
    return nil
end
-- A recipe item's link: its product's key and the skill on its tooltip, or nil when it isn't a recipe.
function P.ReadRecipe(link)
    link = GT.Plain(link)
    local id = link and tonumber(string.match(link, "item:(%d+)"))
    if not id then return nil end
    local _, _, _, _, _, class = P.Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, id)
    if class ~= 9 then return nil end   -- 9: recipes
    return P.RecipeMakes(string.match(link, "%[(.-)%]")), P.SkillInTooltip(P.Call(C_TooltipInfo and C_TooltipInfo.GetHyperlink, link))
end
function P.Here() return GT.Plain(P.Call(GetRealZoneText)) end
-- "Taught by Josef Gregorian (Undercity)"
function P.Place(what, who)
    local zone = P.Here()
    if who and who ~= "" then return what .. " " .. who .. (zone and (" (" .. zone .. ")") or "") end
    return nil
end

function GT.ReadTrainer()
    local from = P.Place("Taught by", GT.Plain(P.Call(UnitName, "npc")))
    for i = 1, tonumber(P.Call(GetNumTrainerServices)) or 0 do
        local name = GT.Plain(P.Call(GetTrainerServiceInfo, i))
        local skill, rank = P.Call(GetTrainerServiceSkillReq, i)
        -- Class trainers have no skill line; categories have no name of a recipe.
        if name and skill and tonumber(rank) then P.KeepRecipe(P.Lower(name), rank, from) end
    end
end
function GT.ReadMerchant()
    local from = P.Place("Sold by", GT.Plain(P.Call(UnitName, "npc")))
    for i = 1, tonumber(P.Call(GetMerchantNumItems)) or 0 do
        local key, skill = P.ReadRecipe(P.Call(GetMerchantItemLink, i))
        if key then P.KeepRecipe(key, skill, from) end
    end
end
function GT.ReadLoot()
    for i = 1, tonumber(P.Call(GetNumLootItems)) or 0 do
        local key, skill = P.ReadRecipe(P.Call(GetLootSlotLink, i))
        if key then
            -- Only name the mob when it's surely the one you're looting.
            local guid = GT.Plain(P.Call(GetLootSourceInfo, i))
            local target = GT.Plain(P.Call(UnitGUID, "target"))
            local who = guid and guid == target and string.find(guid, "^Creature") and GT.Plain(P.Call(UnitName, "target")) or nil
            P.KeepRecipe(key, skill, P.Place("Dropped by", who))
        end
    end
end
-- Hovering a recipe anywhere (bags, chat, the Auction House) reads its skill.
function P.HookRecipeTips()
    if P.recipeTips or not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
    P.recipeTips = true
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(_, data)
        pcall(function()
            local id = type(data) == "table" and data.id
            if GT.IsSecret(id) or not tonumber(id) then return end
            local _, _, _, _, _, class = P.Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, id)
            if class ~= 9 then return end
            local key = P.RecipeMakes(GT.Plain(P.Call((C_Item and C_Item.GetItemNameByID) or GetItemInfo, id)))
            if key then P.KeepRecipe(key, P.SkillInTooltip(data)) end
        end)
    end)
end

-- A recipe that makes crafted gear on your guide: true when you have its profession, don't know it
-- and don't have the gear yet. Second result: true when the recipe is already in your bags or bank.
-- It gets the same tag and glow as guide gear (GT.IsGuideItem in Reward.lua asks here).
function GT.IsGuideRecipe(itemID, name)
    local g = P.Guide()
    if not g then return false end
    local id = tonumber(itemID)
    if not id or id <= 0 then id = GT.ItemIDOf and GT.ItemIDOf(nil, name) end
    if not id then return false end
    local _, _, subType, _, _, class = P.Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, id)
    if class ~= 9 then return false end   -- 9: recipes
    if type(name) ~= "string" then name = GT.Plain(P.Call((C_Item and C_Item.GetItemNameByID) or GetItemInfo, id)) end
    local key = P.RecipeMakes(name)
    local row
    for _, r in ipairs(key and g.gear or {}) do
        if P.MadeBy(r.source, r.where) and P.Lower(r.item) == key then row = r; break end
    end
    if not row then return false end
    -- Only your own profession: a recipe you can't learn isn't yours to roll Need on.
    local profs = GT.MyProfessions()
    if not (profs[P.Lower(subType)] or profs[P.Lower(P.MadeBy(row.source, row.where))]) then return false end
    if P.Char().recipes[key] then return false end
    for _, line in ipairs((P.Call(C_TooltipInfo and C_TooltipInfo.GetItemByID, id) or {}).lines or {}) do
        local text = GT.Plain(line.leftText)
        if text and text == ITEM_SPELL_KNOWN then return false end   -- "Already known"
    end
    local gear = GT.ItemIDOf and GT.ItemIDOf(row.itemID, row.item)
    if gear and GT.HaveItem(gear) then return false end
    if GT.HaveItem(id) then return false, true end
    return true
end

function P.RecipeFrom(key)
    local v = GT.RECIPE_FROM[key]
    if type(v) == "table" then v = v[P.Call(UnitFactionGroup, "player") == "Horde" and "H" or "A"] end
    return v
end
-- The profession that makes a guide item, or nil. Some guides file crafted gear under Other, with
-- the profession as the place ("Enchanting; auction house").
function P.MadeBy(source, where)
    if source == "Crafted" then return (where or "") ~= "" and where or "Crafting" end
    local first = source == "Other" and string.match(where or "", "^%a+")
    return first and P.CRAFTER[P.Lower(first)] and first or nil
end

-- The crafted gear on your guide: { name, slot, prof, needs (skill for the recipe, nil if not known), from (where the recipe comes from, or nil),
-- skill (yours), level, have, known, scanned, mats = { name, need, have } }.
function GT.CraftedGear()
    local g = P.Guide()
    local out, seen = {}, {}
    if not g then return out end
    local s = P.Char()
    local profs = GT.MyProfessions()
    local guideSkill, guideFrom, seenIn = {}, {}, P.Seen()
    for _, r in ipairs(g.gear or {}) do
        local k = P.Lower(r.item)
        guideSkill[k] = guideSkill[k] or r.skill
        guideFrom[k] = guideFrom[k] or r.from
    end
    for _, r in ipairs(GT.MyGear and GT.MyGear(g) or {}) do
        local k = P.Lower(r.name)
        local prof = P.MadeBy(r.source, r.where)
        if prof and k ~= "" and not seen[k] then
            seen[k] = true
            local rec = s.recipes[k]
            local got = type(seenIn[k]) == "table" and seenIn[k] or {}
            local id = (tonumber(r.itemID) or 0) > 0 and r.itemID or GT.CRAFTED_ID[k] or r.itemID
            -- Where the recipe comes from: what you saw in game first. But a world drop stays one
            -- after you loot it, or it would look like only that enemy drops it.
            local from = P.RecipeFrom(k) or guideFrom[k]
            if got.from and not (string.find(from or "", "^World drop") and string.find(got.from, "^Dropped by")) then from = got.from end
            local e = { name = r.name, itemID = id, slot = r.slot, prof = prof, needs = got.skill or GT.RECIPE_SKILL[k] or guideSkill[k],
                from = from, level = GT.ReqLevel({ itemID = id, name = r.name, level = r.level }),
                have = r.have or (GT.HaveItem and GT.HaveItem(id)) or false, bind = GT.ItemFacts(id, r.name).bind,
                known = rec ~= nil, mine = profs[P.Lower(prof)] ~= nil, skill = tonumber(profs[P.Lower(prof)]), scanned = s.scanned[P.Lower(prof)] == true, mats = {} }
            for _, m in ipairs(rec and rec.mats or {}) do
                -- Saved before the game had loaded its name: ask again.
                if m.id and string.find(m.name or "", "^Item %d+$") then
                    m.name = GT.Plain(P.Call((C_Item and C_Item.GetItemInfo) or GetItemInfo, m.id)) or m.name
                end
                e.mats[#e.mats + 1] = { name = m.name, need = m.need or 1, have = GT.BagCount(m.id, m.name), bank = GT.BankCount(m.id, m.name) }
                local x = e.mats[#e.mats]
                -- Only for what you still miss: how to get it, and the last auction price you saw.
                if x.have + x.bank < x.need then x.from, x.price = GT.MATERIAL_FROM[P.Lower(m.name)], GT.PriceLine(m.id) end
            end
            -- Skill points still missing, and an alt who could make it. Gear that binds when picked up
            -- stays with its maker, so it never names an alt; neither does gear whose binding isn't known.
            local needs = tonumber(e.needs)
            if not e.have and not e.known then
                if needs and e.skill and e.skill < needs then e.short = needs - e.skill end
                if e.bind and e.bind ~= 1 then e.alt = GT.AltWith(prof) end
                if e.alt and needs and e.alt.skill < needs then e.alt.short = needs - e.alt.skill end
                if e.alt and needs and not e.alt.short then e.altCan = true end
            end
            out[#out + 1] = e
        end
    end
    table.sort(out, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.name < b.name end)
    return out
end

-- Talent highlights -----------------------------------------------------------------------

-- The guide's talent order: { lo, hi, name, target } rows ("10–14 · Redoubt · Protection · 5/5").
function GT.TalentOrder(g)
    local out = {}
    local t = g and g.text and g.text.talents
    if type(t) ~= "string" then return out end
    for line in string.gmatch(t .. " // ", "(.-) // ") do
        local cells = {}
        for c in string.gmatch(line .. " · ", "(.-) · ") do cells[#cells + 1] = (string.gsub(c, "^%s+", ""):gsub("%s+$", "")) end
        local lv = string.gsub(cells[1] or "", "\226\128[\147\148]", "-")   -- an en or em dash
        local lo, hi = string.match(lv, "^(%d+)%s*%-%s*(%d+)$")
        lo = tonumber(lo or string.match(lv, "^(%d+)$"))
        local target = tonumber(string.match(cells[4] or "", "^(%d+)%s*/"))
        if P.Lower(cells[4]) == "max" then target = math.huge end   -- as many points as the talent takes
        if lo and cells[2] and target then
            out[#out + 1] = { lo = lo, hi = tonumber(hi) or lo, name = cells[2], target = target }
        end
    end
    return out
end
-- The guide for the spec you're in, also while you peek at the other spec's guide.
function P.SpecGuide()
    local g = P.Guide()
    if not (GT.SpecSlots and GT.ActiveSpec) then return g end
    local codes, c = GT.SpecSlots()
    local now = GT.ActiveSpec()
    if c.slot == now then return g end
    local code = codes[now]
    if type(code) ~= "string" or code == "" then return nil end
    if P.specCode ~= code then P.specCode, P.specGuide = code, GT.Parse(code) end
    return P.specGuide and P.specGuide.format == 2 and P.specGuide or nil
end

-- The game's talent window (Blizzard_PlayerSpells). It loads the first time you open it.
function P.TalentFrame()
    local f = type(PlayerSpellsFrame) == "table" and PlayerSpellsFrame.TalentsFrame or nil
    return type(f) == "table" and f.EnumerateAllTalentButtons and f or nil
end
-- Daylight UI's own talent window: its talents part and the page they're on (made the first time
-- its window is), or nil without Daylight UI. The game's window stays alive out of sight under it.
function P.DaylightTalents()
    local D = _G.DaylightUI
    local book = type(D) == "table" and D.Book or nil
    local t = type(book) == "table" and book.Talents or nil
    if type(t) ~= "table" or type(t.Fill) ~= "function" then return nil end
    return t, type(t.page) == "table" and t.page or nil
end
function P.TalentKey(name) return (string.gsub(P.Lower(name), "\226\128\153", "'")) end   -- a curly apostrophe
-- The talents in the open window: name -> { button, rank }, and how many there are. Points you've
-- placed but not applied yet count. Nothing while you inspect someone or look at the spec you're not in.
function GT.MyTalents()
    local out, n = {}, 0
    local day, page = P.DaylightTalents()
    if page and GT.Ask(page, "IsVisible") then
        if day.group ~= nil then return out, n end   -- the talent set you're not in
        for _, tree in ipairs(page.trees or {}) do
            for _, b in ipairs(GT.Ask(tree, "IsShown") and tree.tiles or {}) do
                local node = b.node
                local name = node and GT.Plain(node.name)
                if name and name ~= "" and not GT.IsSecret(node.rank) and not GT.IsSecret(node.max) then
                    -- Its rank ring reaches 3 px past the talent, so the box goes around that,
                    -- and under the rank number.
                    out[P.TalentKey(name)] = { button = b, rank = tonumber(node.rank) or 0, max = tonumber(node.max) or 1, out = 3, above = 1 }
                    n = n + 1
                end
            end
        end
        return out, n
    end
    local f = P.TalentFrame()
    if not (f and GT.Ask(f, "IsVisible")) or P.Call(f.IsInspecting, f) or P.Call(f.IsActiveTabSelected, f) == false then return out, n end
    for b in f:EnumerateAllTalentButtons() do
        local info, node = P.Call(b.GetDefinitionInfo, b), P.Call(b.GetNodeInfo, b)
        if info and node then
            local name = GT.Plain(info.overrideName)
            if not name or name == "" then name = info.spellID and P.Call(C_Spell and C_Spell.GetSpellName, info.spellID) end
            name = GT.Plain(name)
            local rank, max = node.ranksPurchased, node.maxRanks
            if name and not GT.IsSecret(rank) and not GT.IsSecret(max) then
                out[P.TalentKey(name)] = { button = b, rank = tonumber(rank) or 0, max = tonumber(max) or 1 }
                n = n + 1
            end
        end
    end
    return out, n
end
-- The talent your guide says to put your next point in. When the window has no talent by the
-- name the guide gives, nothing is picked rather than a wrong one (rows for levels you've passed are skipped).
function GT.NextTalent()
    local g = P.SpecGuide()
    if not g then return nil end
    local mine, n = GT.MyTalents()
    if n == 0 then return nil end
    for _, row in ipairs(GT.TalentOrder(g)) do
        local t = mine[P.TalentKey(row.name)]
        local target = t and math.min(row.target, t.max)
        if t and t.rank < target then
            return { name = row.name, button = t.button, rank = t.rank, target = target, lo = row.lo, out = t.out, above = t.above }
        elseif not t and row.hi >= GT.PlayerLevel() then
            return nil, row.name
        end
    end
    return nil
end

-- The gold box and tint: one frame of ours that moves to the talent it lights.
function P.TalentBox()
    if P.talentBox then return P.talentBox end
    local o = CreateFrame("Frame")
    local gold = GT.BADGE.gold
    o.fill = o:CreateTexture(nil, "OVERLAY")
    o.fill:SetAllPoints(); o.fill:SetColorTexture(gold[1], gold[2], gold[3], 0.28)
    if o.fill.SetBlendMode then o.fill:SetBlendMode("ADD") end
    local e = {}
    for i = 1, 4 do
        e[i] = o:CreateTexture(nil, "OVERLAY", nil, 7)
        e[i]:SetColorTexture(gold[1], gold[2], gold[3], 1)
    end
    e[1]:SetPoint("TOPLEFT", -2, 2); e[1]:SetPoint("TOPRIGHT", 2, 2); e[1]:SetHeight(2)
    e[2]:SetPoint("BOTTOMLEFT", -2, -2); e[2]:SetPoint("BOTTOMRIGHT", 2, -2); e[2]:SetHeight(2)
    e[3]:SetPoint("TOPLEFT", -2, 2); e[3]:SetPoint("BOTTOMLEFT", -2, -2); e[3]:SetWidth(2)
    e[4]:SetPoint("TOPRIGHT", 2, 2); e[4]:SetPoint("BOTTOMRIGHT", 2, -2); e[4]:SetWidth(2)
    P.talentBox = o
    return o
end
-- Lights the next talent in the open talent window. Returns the button lit, if any.
function GT.TalentGlow()
    local nxt = GT.Opt("talentGlow") and GT.NextTalent() or nil
    if not nxt then
        if P.talentBox then P.talentBox:Hide() end
        return nil
    end
    local o, b = P.TalentBox(), nxt.button
    o:SetParent(b)
    local out = nxt.out or 0
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", b, "TOPLEFT", -out, out); o:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", out, -out)
    o:SetFrameLevel((GT.Ask(b, "GetFrameLevel") or 1) + (nxt.above or 2))
    o:Show()
    return b
end
-- Looks again a moment after the talent window changes: it redraws in bursts.
function P.TalentSoon()
    if P.talentWait then return end
    if not (C_Timer and C_Timer.After) then pcall(GT.TalentGlow); return end
    P.talentWait = true
    C_Timer.After(0.1, function() P.talentWait = false; pcall(GT.TalentGlow) end)
end
function GT.TalentCheck()
    local _, n = GT.MyTalents()
    if n == 0 then GT.Say("Talent check: open your talent window on your active spec, then type this again."); return end
    local nxt, missing = GT.NextTalent()
    GT.Say("Talent check: " .. (nxt and ("next talent is " .. nxt.name .. " (" .. nxt.rank .. "/" .. nxt.target .. ")")
        or missing and ("your guide's next talent, " .. missing .. ", isn't in the talent window by that name")
        or "no next talent from your guide") .. "; talents found: " .. n .. ".")
    if GT.TalentGlow() then GT.Say("It has a gold box in the talent window.") end
end
-- Daylight UI fills its page again after every talent change, and only shows it when nothing changed.
function P.HookDaylight()
    local t, page = P.DaylightTalents()
    if not t then return end
    if not P.dayHooked and hooksecurefunc then
        P.dayHooked = true
        hooksecurefunc(t, "Fill", function() P.HookDaylight(); P.TalentSoon() end)
    end
    if page and not P.dayPage and page.HookScript then
        P.dayPage = true
        page:HookScript("OnShow", P.TalentSoon)
        P.TalentSoon()
    end
end
function P.HookTalents()
    local f = P.TalentFrame()
    if P.talentHooked or not f then return end
    P.talentHooked = true
    f:HookScript("OnShow", P.TalentSoon)
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("TalentFrameBase.ButtonsUpdated", P.TalentSoon, P)
    end
    P.TalentSoon()
end

-- Events ----------------------------------------------------------------------------------

if CreateFrame then
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
        "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "GET_ITEM_INFO_RECEIVED", "ADDON_LOADED", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE",
        "TRAIT_NODE_CHANGED", "TRAIT_NODE_CHANGED_PARTIAL", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "TRAINER_SHOW", "TRAINER_UPDATE", "MERCHANT_SHOW", "MERCHANT_UPDATE", "LOOT_OPENED",
        "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "SKILL_LINES_CHANGED",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    local function later(t, fn) if C_Timer and C_Timer.After then C_Timer.After(t, fn) else fn() end end
    local bagWait, factWait, skillWait = false, false, false
    local function redrawCrafting() if GT.WindowPane and GT.WindowPane() == "crafting" and GT.WindowRefresh then pcall(GT.WindowRefresh) end end
    ev:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "PLAYER_ENTERING_WORLD" then
            later(3, function() pcall(GT.CheckUnlocks); pcall(GT.CheckCrowns); pcall(GT.ZoneLine); pcall(P.SaveAlt) end)
            -- Again once items that never loaded fall back to the guide's level.
            later(P.FACT_WAIT + 5, function() pcall(GT.CheckUnlocks) end)
            P.HookTalents()
            P.HookDaylight()
            P.HookRecipeTips()
        elseif event == "PLAYER_LEVEL_UP" then
            -- A guide pasted since you logged in hasn't been looked at yet: gear for the new level is new.
            pcall(function()
                local g, new = P.Guide(), tonumber(arg1)
                local b = g and new and P.Book(g)
                if b then b.seedLevel = tonumber(b.seedLevel) or new - 1 end
            end)
            -- The new level shows up a moment later.
            later(1, function() pcall(GT.CheckUnlocks) end)
        elseif event == "ZONE_CHANGED_NEW_AREA" then
            later(1, function() pcall(GT.ZoneLine) end)
        elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
            pcall(P.SaveBank)   -- right away: closing the bank within the 2 seconds would leave old counts
            if not bagWait then
                bagWait = true
                later(2, function() bagWait = false; pcall(GT.CheckCrowns); redrawCrafting() end)
            end
        elseif event == "BANKFRAME_OPENED" then
            P.bankOpen = true
            later(0.5, function() pcall(P.SaveBank); redrawCrafting() end)
        elseif event == "BANKFRAME_CLOSED" then
            P.bankOpen = false
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            pcall(function() P.ReadBrowse(C_AuctionHouse and P.Call(C_AuctionHouse.GetBrowseResults)) end)
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            pcall(P.ReadBrowse, arg1)
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            pcall(P.ReadCommodity, arg1)
        elseif event == "SKILL_LINES_CHANGED" then
            if not skillWait then
                skillWait = true
                later(1, function() skillWait = false; pcall(P.SaveAlt); redrawCrafting() end)
            end
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            -- Items arrive in bursts: look once they've settled.
            if not factWait and P.FactArrived(arg1, arg2) then
                factWait = true
                later(1, function()
                    factWait = false
                    pcall(GT.CheckUnlocks)
                    local pane = GT.WindowPane and GT.WindowPane()
                    if (pane == "path" or pane == "crafting" or pane == "guide") and GT.WindowRefresh then pcall(GT.WindowRefresh) end
                end)
            end
        elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE" then
            pcall(GT.ScanTradeSkill)
            pcall(P.SaveAlt)
        elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
            pcall(GT.ReadTrainer)
        elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
            pcall(GT.ReadMerchant)
        elseif event == "LOOT_OPENED" then
            pcall(GT.ReadLoot)
        elseif event == "ADDON_LOADED" then
            if arg1 == "Blizzard_PlayerSpells" then P.HookTalents() end
        elseif P.talentHooked then   -- the rest are talent changes
            P.TalentSoon()
        end
    end)
end
