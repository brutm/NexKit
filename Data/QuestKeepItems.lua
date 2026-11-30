-------------------------------------------------------------------------------
-- NexusKit - Data/QuestKeepItems.lua
-- Database and live Quest Log matcher for vendible / non-quest-tagged items
-- required by current, same-zone, or upcoming leveling quests (Levels 1-60).
-------------------------------------------------------------------------------
local addonName, FP = ...

local function IsSecret(v)
    return issecretvalue and issecretvalue(v)
end

local function IsSafeNum(v)
    return type(v) == "number" and not IsSecret(v)
end

local function IsSafeStr(v)
    return type(v) == "string" and not IsSecret(v) and v ~= ""
end

local function NormalizeName(name)
    if not IsSafeStr(name) then return nil end
    return string.lower((name:match("^%s*(.-)%s*$") or ""))
end

local function GetContinentForMap(mapID)
    if not IsSafeNum(mapID) or mapID <= 0 or not C_Map or not C_Map.GetMapInfo then
        return nil
    end
    local cur = mapID
    for _ = 1, 4 do
        local ok, info = pcall(C_Map.GetMapInfo, cur)
        if not ok or type(info) ~= "table" then break end
        if Enum and Enum.UIMapType and info.mapType == Enum.UIMapType.Continent then
            return cur
        elseif not (Enum and Enum.UIMapType) and info.mapType == 2 then
            return cur
        end
        if IsSafeNum(info.parentMapID) and info.parentMapID > 0 and info.parentMapID ~= cur then
            cur = info.parentMapID
        else
            break
        end
    end
    return nil
end

local function GetLocalizedZoneName(mapID, fallback)
    if IsSafeNum(mapID) and mapID > 0 and C_Map and C_Map.GetMapInfo then
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if ok and type(info) == "table" and IsSafeStr(info.name) then
            return info.name
        end
    end
    return fallback or ""
end

local function GetLocalizedQuestTitle(questId, fallback)
    if IsSafeNum(questId) and questId > 0 then
        if C_QuestLog and C_QuestLog.GetTitleForQuestID then
            local ok, title = pcall(C_QuestLog.GetTitleForQuestID, questId)
            if ok and IsSafeStr(title) then
                return title
            end
        end
        if QuestUtils_GetQuestName then
            local okQ, qName = pcall(QuestUtils_GetQuestName, questId)
            if okQ and IsSafeStr(qName) then
                return qName
            end
        end
        if C_QuestLog and C_QuestLog.RequestLoadQuestByID then
            pcall(C_QuestLog.RequestLoadQuestByID, questId)
        end
    end
    return fallback or ("Quest #" .. tostring(questId or "?"))
end

local function IsQuestCompleted(questId)
    if not IsSafeNum(questId) or questId <= 0 then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, questId)
        if ok and type(done) == "boolean" then
            return done
        end
    elseif IsQuestFlaggedCompleted then
        local ok, done = pcall(IsQuestFlaggedCompleted, questId)
        if ok and type(done) == "boolean" then
            return done
        end
    end
    return false
end

local function IsQuestInLog(questId)
    if not IsSafeNum(questId) or questId <= 0 then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        local ok, onQuest = pcall(C_QuestLog.IsOnQuest, questId)
        if ok and type(onQuest) == "boolean" then
            return onQuest
        end
    elseif GetQuestLogIndexByID then
        local ok, idx = pcall(GetQuestLogIndexByID, questId)
        if ok and IsSafeNum(idx) and idx > 0 then
            return true
        end
    end
    return false
end

local function GetItemCountCompat(item, includeBank)
    if not item then return 0 end
    if C_Item and C_Item.GetItemCount then
        local ok, cnt = pcall(C_Item.GetItemCount, item, includeBank)
        if ok and IsSafeNum(cnt) then return cnt end
    elseif GetItemCount then
        local ok, cnt = pcall(GetItemCount, item, includeBank)
        if ok and IsSafeNum(cnt) then return cnt end
    end
    return 0
end

-------------------------------------------------------------------------------
-- Curated Classic Leveling Quest-Keep Database (vendible / white / grey items)
-------------------------------------------------------------------------------
FP.QUEST_KEEP_ITEMS = {
    -- Alliance Low-Level (Elwynn, Dun Morogh, Loch Modan, Westfall, Redridge, Duskwood)
    [159] = {
        en = "Refreshing Spring Water",
        quests = {
            { questId = 16, name = "Give Gerard a Drink", level = 1, mapID = 1429, zone = "Elwynn Forest", faction = "Alliance", count = 1 },
        },
    },
    [750] = {
        en = "Tough Wolf Meat",
        quests = {
            { questId = 33, name = "Wolves Across the Border", level = 2, mapID = 1429, zone = "Elwynn Forest", faction = "Alliance", count = 8 },
            { questId = 179, name = "Dwarven Outfitters", level = 2, mapID = 1426, zone = "Dun Morogh", faction = "Alliance", count = 8 },
        },
    },
    [772] = {
        en = "Large Candle",
        quests = {
            { questId = 60, name = "Kobold Candles", level = 7, mapID = 1429, zone = "Elwynn Forest", faction = "Alliance", count = 8 },
        },
    },
    [2886] = {
        en = "Crag Boar Rib",
        quests = {
            { questId = 384, name = "Beer Basted Boar Ribs", level = 7, mapID = 1426, zone = "Dun Morogh", faction = "Alliance", count = 6 },
        },
    },
    [3172] = {
        en = "Boar Intestines",
        quests = {
            { questId = 418, name = "Thelsamar Blood Sausages", level = 12, mapID = 1432, zone = "Loch Modan", faction = "Alliance", count = 3 },
        },
    },
    [3173] = {
        en = "Bear Meat",
        quests = {
            { questId = 418, name = "Thelsamar Blood Sausages", level = 12, mapID = 1432, zone = "Loch Modan", faction = "Alliance", count = 3 },
        },
    },
    [3174] = {
        en = "Spider Ichor",
        quests = {
            { questId = 418, name = "Thelsamar Blood Sausages", level = 12, mapID = 1432, zone = "Loch Modan", faction = "Alliance", count = 3 },
        },
    },
    [723] = {
        en = "Goretusk Liver",
        quests = {
            { questId = 22, name = "Goretusk Liver Pie", level = 12, mapID = 1436, zone = "Westfall", faction = "Alliance", count = 8 },
        },
    },
    [731] = {
        en = "Goretusk Snout",
        quests = {
            { questId = 38, name = "Westfall Stew", level = 13, mapID = 1436, zone = "Westfall", faction = "Alliance", count = 3 },
        },
    },
    [729] = {
        en = "Stringy Vulture Meat",
        quests = {
            { questId = 38, name = "Westfall Stew", level = 13, mapID = 1436, zone = "Westfall", faction = "Alliance", count = 3 },
        },
    },
    [730] = {
        en = "Murloc Eye",
        quests = {
            { questId = 38, name = "Westfall Stew", level = 13, mapID = 1436, zone = "Westfall", faction = "Alliance", count = 3 },
        },
    },
    [732] = {
        en = "Okra",
        quests = {
            { questId = 38, name = "Westfall Stew", level = 13, mapID = 1436, zone = "Westfall", faction = "Alliance", count = 3 },
        },
    },
    [1274] = {
        en = "Hops",
        quests = {
            { questId = 117, name = "Thunderbrew Lager", level = 15, mapID = 1436, zone = "Westfall", faction = "Alliance", count = 5 },
        },
    },
    [1262] = {
        en = "Keg of Thunderbrew Lager",
        quests = {
            { questId = 116, name = "Dry Times", level = 15, mapID = 1433, zone = "Redridge Mountains", faction = "Alliance", count = 1 },
        },
    },
    [814] = {
        en = "Flask of Oil",
        quests = {
            { questId = 103, name = "Keeper of the Flame", level = 16, mapID = 1436, zone = "Westfall", faction = "Alliance", count = 5 },
        },
    },
    [2296] = {
        en = "Great Goretusk Snout",
        quests = {
            { questId = 92, name = "Redridge Goulash", level = 18, mapID = 1433, zone = "Redridge Mountains", faction = "Alliance", count = 5 },
        },
    },
    [1080] = {
        en = "Tough Condor Meat",
        quests = {
            { questId = 92, name = "Redridge Goulash", level = 18, mapID = 1433, zone = "Redridge Mountains", faction = "Alliance", count = 5 },
        },
    },
    [1081] = {
        en = "Crisp Spider Meat",
        quests = {
            { questId = 92, name = "Redridge Goulash", level = 18, mapID = 1433, zone = "Redridge Mountains", faction = "Alliance", count = 5 },
        },
    },
    [1468] = {
        en = "Murloc Fin",
        quests = {
            { questId = 150, name = "Murloc Poachers", level = 20, mapID = 1433, zone = "Redridge Mountains", faction = "Alliance", count = 8 },
        },
    },
    [1015] = {
        en = "Lean Wolf Flank",
        quests = {
            { questId = 90, name = "Seasoned Wolf Kabobs", level = 25, mapID = 1431, zone = "Duskwood", faction = "Alliance", count = 10 },
        },
    },
    [4371] = {
        en = "Bronze Tube",
        quests = {
            { questId = 181, name = "Look To The Stars", level = 25, mapID = 1431, zone = "Duskwood", faction = "Alliance", count = 1 },
        },
    },

    -- Horde Early & Mid-Level (Tirisfal, Mulgore, The Barrens, Ashenvale, Arathi)
    [2876] = {
        en = "Duskbat Pelt",
        quests = {
            { questId = 375, name = "The Chill of Death", level = 8, mapID = 1420, zone = "Tirisfal Glades", faction = "Horde", count = 5 },
        },
    },
    [4740] = {
        en = "Plainstrider Feather",
        quests = {
            { questId = 747, name = "The Hunt Begins", level = 3, mapID = 1412, zone = "Mulgore", faction = "Horde", count = 7 },
        },
    },
    [5086] = {
        en = "Zhevra Hooves",
        quests = {
            { questId = 845, name = "The Zhevra", level = 13, mapID = 1413, zone = "The Barrens", faction = "Horde", count = 4 },
        },
    },
    [5062] = {
        en = "Raptor Head",
        quests = {
            { questId = 869, name = "Raptor Thieves", level = 13, mapID = 1413, zone = "The Barrens", faction = "Horde", count = 12 },
        },
    },
    [5075] = {
        en = "Blood Shard",
        quests = {
            { questId = 5052, name = "Blood Shards of Agamaggan", level = 14, mapID = 1413, zone = "The Barrens", faction = "Horde", count = 1 },
        },
    },
    [4369] = {
        en = "Deadly Blunderbuss",
        quests = {
            { questId = 6571, name = "Warsong Supplies", level = 25, mapID = 1440, zone = "Ashenvale", faction = "Horde", count = 1 },
        },
    },
    [4513] = {
        en = "Raptor Heart",
        quests = {
            { questId = 701, name = "Guile of the Raptor", level = 37, mapID = 1417, zone = "Arathi Highlands", faction = "Horde", count = 12 },
        },
    },

    -- Hillsbrad Foothills (30-36)
    [3712] = {
        en = "Turtle Meat",
        quests = {
            { questId = 555,  name = "Soothing Turtle Bisque", level = 31, mapID = 1424, zone = "Hillsbrad Foothills", faction = "Alliance", count = 10 },
            { questId = 7321, name = "Soothing Turtle Bisque", level = 31, mapID = 1424, zone = "Hillsbrad Foothills", faction = "Horde",    count = 10 },
        },
    },
    [3720] = {
        en = "Yeti Fur",
        quests = {
            { questId = 565, name = "Bartolo's Yeti Fur Cloak", level = 34, mapID = 1424, zone = "Hillsbrad Foothills", faction = "Alliance", count = 10 },
        },
    },
    [3719] = {
        en = "Hillman's Cloak",
        quests = {
            { questId = 565, name = "Bartolo's Yeti Fur Cloak", level = 34, mapID = 1424, zone = "Hillsbrad Foothills", faction = "Alliance", count = 1 },
        },
    },
    [2997] = {
        en = "Bolt of Woolen Cloth",
        quests = {
            { questId = 565, name = "Bartolo's Yeti Fur Cloak", level = 34, mapID = 1424, zone = "Hillsbrad Foothills", faction = "Alliance", count = 1 },
        },
    },
    [2321] = {
        en = "Fine Thread",
        quests = {
            { questId = 565, name = "Bartolo's Yeti Fur Cloak", level = 34, mapID = 1424, zone = "Hillsbrad Foothills", faction = "Alliance", count = 1 },
        },
    },

    -- Stranglethorn Vale (33-42)
    [3918] = {
        en = "Singing Crystal Shard",
        quests = {
            { questId = 605, name = "Singing Blue Shards", level = 35, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 10 },
        },
    },
    [4278] = {
        en = "Lesser Bloodstone Ore",
        quests = {
            { questId = 627, name = "Favor for Krazek", level = 37, mapID = 1434, zone = "Stranglethorn Vale", faction = "Alliance", count = 4 },
        },
    },
    [2725] = { en = "Green Hills of Stranglethorn - Page 1",  quests = { { questId = 339, name = "Chapter I",   level = 36, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2728] = { en = "Green Hills of Stranglethorn - Page 4",  quests = { { questId = 339, name = "Chapter I",   level = 36, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2730] = { en = "Green Hills of Stranglethorn - Page 6",  quests = { { questId = 339, name = "Chapter I",   level = 36, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2732] = { en = "Green Hills of Stranglethorn - Page 8",  quests = { { questId = 339, name = "Chapter I",   level = 36, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2734] = { en = "Green Hills of Stranglethorn - Page 10", quests = { { questId = 340, name = "Chapter II",  level = 38, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2735] = { en = "Green Hills of Stranglethorn - Page 11", quests = { { questId = 340, name = "Chapter II",  level = 38, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2738] = { en = "Green Hills of Stranglethorn - Page 14", quests = { { questId = 340, name = "Chapter II",  level = 38, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2740] = { en = "Green Hills of Stranglethorn - Page 16", quests = { { questId = 340, name = "Chapter II",  level = 38, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2742] = { en = "Green Hills of Stranglethorn - Page 18", quests = { { questId = 341, name = "Chapter III", level = 40, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2744] = { en = "Green Hills of Stranglethorn - Page 20", quests = { { questId = 341, name = "Chapter III", level = 40, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2745] = { en = "Green Hills of Stranglethorn - Page 21", quests = { { questId = 341, name = "Chapter III", level = 40, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2748] = { en = "Green Hills of Stranglethorn - Page 24", quests = { { questId = 341, name = "Chapter III", level = 40, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2749] = { en = "Green Hills of Stranglethorn - Page 25", quests = { { questId = 342, name = "Chapter IV",  level = 42, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2750] = { en = "Green Hills of Stranglethorn - Page 26", quests = { { questId = 342, name = "Chapter IV",  level = 42, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },
    [2751] = { en = "Green Hills of Stranglethorn - Page 27", quests = { { questId = 342, name = "Chapter IV",  level = 42, mapID = 1434, zone = "Stranglethorn Vale", faction = "Both", count = 1 } } },

    -- Badlands (36-45)
    [4611] = {
        en = "Blue Pearl",
        quests = {
            { questId = 705, name = "Pearl Diving", level = 37, mapID = 1418, zone = "Badlands", faction = "Both", count = 9 },
        },
    },
    [3829] = {
        en = "Frost Oil",
        quests = {
            { questId = 713, name = "Coolant Heads Prevail", level = 37, mapID = 1418, zone = "Badlands", faction = "Both", count = 1 },
        },
    },
    [4389] = {
        en = "Gyrochronatom",
        quests = {
            { questId = 714, name = "Gyro... What?", level = 37, mapID = 1418, zone = "Badlands", faction = "Both", count = 1 },
        },
    },
    [929] = {
        en = "Healing Potion",
        quests = {
            { questId = 715, name = "Liquid Stone", level = 37, mapID = 1418, zone = "Badlands", faction = "Both", count = 1 },
        },
    },
    [3823] = {
        en = "Lesser Invisibility Potion",
        quests = {
            { questId = 715, name = "Liquid Stone", level = 37, mapID = 1418, zone = "Badlands", faction = "Both", count = 1 },
        },
    },
    [2868] = {
        en = "Patterned Bronze Bracers",
        quests = {
            { questId = 716, name = "Stone Is Better than Cloth", level = 42, mapID = 1418, zone = "Badlands", faction = "Both", count = 1 },
        },
    },
    [3404] = {
        en = "Buzzard Wing",
        quests = {
            { questId = 703, name = "Barbecued Buzzard Wings", level = 40, mapID = 1418, zone = "Badlands", faction = "Both", count = 4 },
        },
    },

    -- Tanaris, Feralas, Un'Goro Crater (43-55)
    [8483] = {
        en = "Wastewander Water Pouch",
        quests = {
            { questId = 1707, name = "Water Pouch Bounty", level = 44, mapID = 1446, zone = "Tanaris", faction = "Both", count = 5 },
        },
    },
    [7974] = {
        en = "Zesty Clam Meat",
        quests = {
            { questId = 6610, name = "Clamlette Surprise", level = 45, mapID = 1446, zone = "Tanaris", faction = "Both", count = 10 },
        },
    },
    [12207] = {
        en = "Giant Egg",
        quests = {
            { questId = 6610, name = "Clamlette Surprise", level = 45, mapID = 1446, zone = "Tanaris", faction = "Both", count = 12 },
        },
    },
    [3825] = {
        en = "Elixir of Fortitude",
        quests = {
            { questId = 3842, name = "A Short Incubation", level = 47, mapID = 1441, zone = "Thousand Needles", faction = "Alliance", count = 2 },
        },
    },
    [11018] = {
        en = "Un'Goro Soil",
        quests = {
            { questId = 3764, name = "Un'Goro Soil", level = 50, mapID = 1449, zone = "Un'Goro Crater", faction = "Alliance", count = 20 },
            { questId = 3761, name = "Un'Goro Soil", level = 50, mapID = 1449, zone = "Un'Goro Crater", faction = "Horde",    count = 20 },
        },
    },
    [11040] = {
        en = "Morrowgrain",
        quests = {
            { questId = 3791, name = "The Mystery of Morrowgrain", level = 52, mapID = 1444, zone = "Feralas",     faction = "Alliance", count = 10 },
            { questId = 3786, name = "Morrowgrain Research",       level = 50, mapID = 1412, zone = "Thunder Bluff", faction = "Horde",  count = 10 },
        },
    },
    [11184] = {
        en = "Blue Power Crystal",
        quests = {
            { questId = 4284, name = "Crystals of Power", level = 53, mapID = 1449, zone = "Un'Goro Crater", faction = "Both", count = 7 },
        },
    },
    [11185] = {
        en = "Green Power Crystal",
        quests = {
            { questId = 4284, name = "Crystals of Power", level = 53, mapID = 1449, zone = "Un'Goro Crater", faction = "Both", count = 7 },
        },
    },
    [11186] = {
        en = "Red Power Crystal",
        quests = {
            { questId = 4284, name = "Crystals of Power", level = 53, mapID = 1449, zone = "Un'Goro Crater", faction = "Both", count = 7 },
        },
    },
    [11188] = {
        en = "Yellow Power Crystal",
        quests = {
            { questId = 4284, name = "Crystals of Power", level = 53, mapID = 1449, zone = "Un'Goro Crater", faction = "Both", count = 7 },
        },
    },

    -- Blasted Lands, Felwood, Winterspring, Eastern Plaguelands (50-60)
    [8391] = {
        en = "Snickerfang Jowl",
        quests = {
            { questId = 2581, name = "Snickerfang Jowls", level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 3 },
            { questId = 2603, name = "Vulture's Vigor",   level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 2 },
        },
    },
    [8392] = {
        en = "Blasted Boar Lung",
        quests = {
            { questId = 2583, name = "A Boar's Vitality", level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 3 },
            { questId = 2581, name = "Snickerfang Jowls", level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 2 },
        },
    },
    [8393] = {
        en = "Scorpok Pincer",
        quests = {
            { questId = 2585, name = "The Decisive Striker", level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 3 },
            { questId = 2583, name = "A Boar's Vitality",    level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 2 },
        },
    },
    [8394] = {
        en = "Basilisk Brain",
        quests = {
            { questId = 2601, name = "The Basilisk's Bite", level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 10 },
            { questId = 2583, name = "A Boar's Vitality",   level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 1 },
        },
    },
    [8396] = {
        en = "Vulture Gizzard",
        quests = {
            { questId = 2603, name = "Vulture's Vigor",      level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 10 },
            { questId = 2601, name = "The Basilisk's Bite",  level = 50, mapID = 1419, zone = "Blasted Lands", faction = "Both", count = 2 },
        },
    },
    [12367] = {
        en = "Pristine Yeti Horn",
        quests = {
            { questId = 977, name = "Are We There, Yeti?", level = 58, mapID = 1452, zone = "Winterspring", faction = "Both", count = 2 },
        },
    },
    [21377] = {
        en = "Deadwood Headdress Feather",
        quests = {
            { questId = 8466, name = "Feathers for Grazle", level = 52, mapID = 1448, zone = "Felwood", faction = "Both", count = 5, repeatable = true },
        },
    },
    [21383] = {
        en = "Winterfall Spirit Beads",
        quests = {
            { questId = 8469, name = "Beads for Salfa", level = 56, mapID = 1452, zone = "Winterspring", faction = "Both", count = 5, repeatable = true },
        },
    },
    [22525] = {
        en = "Crypt Fiend Parts",
        quests = {
            { questId = 9124, name = "Crypt Fiend Parts", level = 58, mapID = 1423, zone = "Eastern Plaguelands", faction = "Both", count = 30, repeatable = true },
        },
    },
    [22526] = {
        en = "Bone Fragments",
        quests = {
            { questId = 9127, name = "Bone Fragments", level = 58, mapID = 1423, zone = "Eastern Plaguelands", faction = "Both", count = 30, repeatable = true },
        },
    },
    [22527] = {
        en = "Core of Elements",
        quests = {
            { questId = 9129, name = "Core of Elements", level = 60, mapID = 1423, zone = "Eastern Plaguelands", faction = "Both", count = 30, repeatable = true },
        },
    },
    [22528] = {
        en = "Dark Iron Scraps",
        quests = {
            { questId = 9132, name = "Dark Iron Scraps", level = 60, mapID = 1423, zone = "Eastern Plaguelands", faction = "Both", count = 30, repeatable = true },
        },
    },
    [22529] = {
        en = "Savage Frond",
        quests = {
            { questId = 9137, name = "Savage Fronds", level = 60, mapID = 1423, zone = "Eastern Plaguelands", faction = "Both", count = 30, repeatable = true },
        },
    },

    -- Darkmoon Faire Grey/White Beast Drops
    [5134] = {
        en = "Small Furry Paw",
        quests = {
            { questId = 7899, name = "Small Furry Paws", level = 1, mapID = 0, zone = "Darkmoon Faire", faction = "Both", count = 5, repeatable = true, event = "Darkmoon" },
        },
    },
    [4582] = {
        en = "Soft Bushy Tail",
        quests = {
            { questId = 7901, name = "Soft Bushy Tails", level = 10, mapID = 0, zone = "Darkmoon Faire", faction = "Both", count = 5, repeatable = true, event = "Darkmoon" },
        },
    },
    [5117] = {
        en = "Vibrant Plume",
        quests = {
            { questId = 7902, name = "Vibrant Plumes", level = 20, mapID = 0, zone = "Darkmoon Faire", faction = "Both", count = 5, repeatable = true, event = "Darkmoon" },
        },
    },
    [11404] = {
        en = "Evil Bat Eye",
        quests = {
            { questId = 7903, name = "Evil Bat Eyes", level = 40, mapID = 0, zone = "Darkmoon Faire", faction = "Both", count = 10, repeatable = true, event = "Darkmoon" },
        },
    },
    [19933] = {
        en = "Glowing Scorpid Blood",
        quests = {
            { questId = 8223, name = "More Glowing Scorpid Blood", level = 40, mapID = 0, zone = "Darkmoon Faire", faction = "Both", count = 10, repeatable = true, event = "Darkmoon" },
        },
    },
}

-------------------------------------------------------------------------------
-- Name-index + Live Quest Log Cache
-------------------------------------------------------------------------------
local keepByNormName = {}
for itemID, entry in pairs(FP.QUEST_KEEP_ITEMS) do
    local norm = NormalizeName(entry.en)
    if norm and not keepByNormName[norm] then
        keepByNormName[norm] = itemID
    end
end

local cachedQuestTextByID = {}
local activeLogIndex = nil
local activeLogLastBuild = -1

local function StripQuestLevelPrefix(title)
    if not IsSafeStr(title) then return nil end
    return (title:gsub("^%s*%[%d+[%+%*%-]?%]%s*", ""))
end

local function ExtractItemIDFromLink(link)
    if not IsSafeStr(link) then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

local function ExtractObjectiveItemCandidates(rawText)
    local out = {}
    if not IsSafeStr(rawText) then return out end
    local s = rawText:match("^%s*(.-)%s*$") or rawText
    -- Strip trailing completion tags e.g. "(Complete)", "(Completata)", "(Fertig)"
    s = s:gsub("%s*%([^%)]*[Cc]omplet[^%)]*%)%s*$", "")
    s = s:gsub("%s*%([Dd]one%)%s*$", "")
    s = s:gsub("%s*%([Ff]ertig%)%s*$", "")
    s = s:gsub("%s*%([Tt]ermin[^%)]*%)%s*$", "")
    -- Strip leading counter ("0/8 Bandana" -> "Bandana") or trailing counter ("Bandana: 0/8" -> "Bandana")
    local noLead = s:gsub("^%d+%s*/%s*%d+%s*[:%-]?%s*", "")
    local noTrail = noLead:match("^(.-)%s*:%s*%d+%s*/%s*%d+.*$")
        or noLead:gsub("%s*%d+%s*/%s*%d+.*$", "")
        or noLead
    local core = NormalizeName(noTrail)
    if core and core ~= "" then
        out[#out + 1] = core
        local cleaned = core
            :gsub("^raccogli%s+", "")
            :gsub("^trova%s+", "")
            :gsub("^recupera%s+", "")
            :gsub("^collect%s+", "")
            :gsub("^obtain%s+", "")
            :gsub("^recover%s+", "")
            :gsub("^loot%s+", "")
            :gsub("%s+raccolt[oaie]$", "")
            :gsub("%s+consegnat[oaie]$", "")
            :gsub("%s+trovat[oaie]$", "")
            :gsub("%s+uccis[oaie]$", "")
            :gsub("%s+collected$", "")
            :gsub("%s+recovered$", "")
            :gsub("%s+looted$", "")
            :gsub("%s+slain$", "")
        cleaned = NormalizeName(cleaned)
        if cleaned and cleaned ~= "" and cleaned ~= core then
            out[#out + 1] = cleaned
        end
    end
    return out
end

local function IsObjectiveNameSimilar(normItem, normCand)
    if not IsSafeStr(normItem) or not IsSafeStr(normCand) then return false end
    if normItem == normCand then return true end
    local lenA, lenB = #normItem, #normCand
    if lenA < 5 or lenB < 5 then return false end
    -- Substring containment when lengths closely match (e.g. "Kobold Candle" vs "Kobold Candles")
    local minLen, maxLen = math.min(lenA, lenB), math.max(lenA, lenB)
    if minLen >= math.floor(maxLen * 0.72) and (normCand:find(normItem, 1, true) or normItem:find(normCand, 1, true)) then
        return true
    end
    -- Word-by-word inflection check (e.g. "Artiglio di orso" vs "Artigli di orso", "Zanna" vs "Zanne")
    local wordsA, wordsB = {}, {}
    for w in normItem:gmatch("%S+") do wordsA[#wordsA + 1] = w end
    for w in normCand:gmatch("%S+") do wordsB[#wordsB + 1] = w end
    if #wordsA == 1 and #wordsB == 1 then
        local wa, wb = wordsA[1], wordsB[1]
        local minW = math.min(#wa, #wb)
        if minW >= 6 and math.abs(#wa - #wb) <= 1 and wa:sub(1, minW - 1) == wb:sub(1, minW - 1) then
            return true
        end
    elseif #wordsA >= 2 and #wordsA == #wordsB then
        for i = 1, #wordsA do
            local wa, wb = wordsA[i], wordsB[i]
            if wa ~= wb then
                local minW = math.min(#wa, #wb)
                if minW < 4 or math.abs(#wa - #wb) > 2 then
                    return false
                end
                local stemLen = math.max(3, minW - 2)
                if wa:sub(1, stemLen) ~= wb:sub(1, stemLen) then
                    return false
                end
            end
        end
        return true
    end
    return false
end

local function ParseObjectiveProgress(text, obj)
    local have = (type(obj) == "table" and IsSafeNum(obj.numFulfilled)) and obj.numFulfilled or nil
    local req = (type(obj) == "table" and IsSafeNum(obj.numRequired) and obj.numRequired > 0) and obj.numRequired or nil
    if (not have or not req) and IsSafeStr(text) then
        local c, m = text:match("(%d+)%s*/%s*(%d+)")
        if c and m then
            have = have or tonumber(c)
            req = req or tonumber(m)
        end
    end
    local done = (type(obj) == "table" and obj.finished == true) or (have and req and have >= req)
    return have or (done and 1 or 0), req or 1, (req ~= nil and req > 0) or (IsSafeStr(text) and text:find("%d+%s*/%s*%d+") ~= nil), done
end

local function GetContainerItemQuestInfoCompat(bag, slot)
    if not IsSafeNum(bag) or not IsSafeNum(slot) or slot <= 0 then
        return false, nil, false
    end
    local fn = (C_Container and C_Container.GetContainerItemQuestInfo) or _G.GetContainerItemQuestInfo
    if not fn then return false, nil, false end
    local ok, r1, r2, r3 = pcall(fn, bag, slot)
    if not ok then return false, nil, false end
    if type(r1) == "table" then
        local qID = IsSafeNum(r1.questID) and r1.questID > 0 and r1.questID or nil
        return (r1.isQuestItem == true or qID ~= nil), qID, (r1.isActive == true)
    end
    local qID = IsSafeNum(r2) and r2 > 0 and r2 or nil
    return (r1 == true or r1 == 1 or qID ~= nil), qID, (r3 == true or r3 == 1)
end

local function IsItemQuestTagged(itemID, itemLink, bag, slot, hintTagged)
    if hintTagged == true then return true end
    local isQ, qID = GetContainerItemQuestInfoCompat(bag, slot)
    if isQ or qID then return true end
    local qRef = itemLink or itemID
    local questClass = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
    local questBind = (Enum and Enum.ItemBind and Enum.ItemBind.Quest) or 4
    if qRef and C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, qRef)
        if ok and IsSafeNum(classID) and classID == questClass then
            return true
        end
    end
    if qRef then
        local fn = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
        if fn then
            local ok, _, _, _, _, _, _, _, _, _, _, _, classID, _, bindType = pcall(fn, qRef)
            if ok and ((IsSafeNum(classID) and classID == questClass) or (IsSafeNum(bindType) and bindType == questBind)) then
                return true
            end
        end
    end
    return false
end

local function RegisterKeepItemName(itemID, itemName)
    if not IsSafeNum(itemID) or not IsSafeStr(itemName) then return end
    if FP.QUEST_KEEP_ITEMS[itemID] then
        local norm = NormalizeName(itemName)
        if norm and not keepByNormName[norm] then
            keepByNormName[norm] = itemID
        end
    end
end

local function RebuildActiveLogIndex()
    local now = (GetTime and GetTime()) or 0
    if activeLogIndex and activeLogLastBuild >= 0 and (now - activeLogLastBuild) < 0.8 then
        return activeLogIndex
    end
    activeLogLastBuild = now

    local index = {
        byNormObj = {},
        byItemID  = {},
        byQuestID = {},
        objList   = {},
        entries   = {},
    }

    local numEntries = 0
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
        if okN and IsSafeNum(n) then numEntries = n end
    elseif GetNumQuestLogEntries then
        local okN, n = pcall(GetNumQuestLogEntries)
        if okN and IsSafeNum(n) then numEntries = n end
    end

    -- Read quest descriptions safely only while QuestLogFrame is closed so we never disrupt user selection
    local canReadLogText = (GetQuestLogQuestText ~= nil and SelectQuestLogEntry ~= nil)
        and not (QuestLogFrame and QuestLogFrame.IsVisible and QuestLogFrame:IsVisible())
    local origSel = (canReadLogText and GetQuestLogSelection) and select(2, pcall(GetQuestLogSelection)) or nil
    local playerLvl = UnitLevel("player") or 1

    for i = 1, numEntries do
        local qid, rawTitle, lvl, isHeader, isComplete
        if C_QuestLog and C_QuestLog.GetInfo then
            local okI, info = pcall(C_QuestLog.GetInfo, i)
            if okI and type(info) == "table" then
                qid = info.questID
                rawTitle = info.title
                lvl = info.level
                isHeader = info.isHeader
                isComplete = info.readyForTurnIn == true or info.isComplete == true or info.isComplete == 1
            end
        end
        if (not isHeader) and (not IsSafeNum(qid) or not IsSafeStr(rawTitle)) and GetQuestLogTitle then
            local okT, t, l, _, hdr, _, cmp, _, q = pcall(GetQuestLogTitle, i)
            if okT then
                rawTitle = rawTitle or t
                lvl = lvl or l
                if isHeader == nil then isHeader = hdr end
                if not isComplete then isComplete = (cmp == 1 or cmp == true) end
                if not IsSafeNum(qid) and IsSafeNum(q) and q > 0 then qid = q end
            end
        end
        if (not IsSafeNum(qid) or qid <= 0) and GetQuestLink then
            local okL, qLink = pcall(GetQuestLink, i)
            local linkQ = (okL and IsSafeStr(qLink)) and qLink:match("quest:(%d+)") or nil
            if linkQ then qid = tonumber(linkQ) end
        end

        if not isHeader and IsSafeNum(qid) and qid > 0 then
            local cleanTitle = GetLocalizedQuestTitle(qid, StripQuestLevelPrefix(rawTitle) or rawTitle)
            local questLvl = IsSafeNum(lvl) and lvl or playerLvl
            local questReady = isComplete == true
            if not questReady and C_QuestLog and C_QuestLog.ReadyForTurnIn then
                local okR, r = pcall(C_QuestLog.ReadyForTurnIn, qid)
                if okR and r == true then questReady = true end
            end

            local rawObjs = {}
            if C_QuestLog and C_QuestLog.GetQuestObjectives then
                local okO, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
                if okO and type(objs) == "table" and #objs > 0 then
                    rawObjs = objs
                end
            end
            if #rawObjs == 0 and GetQuestLogLeaderBoard then
                local numLB = 0
                if GetNumQuestLeaderBoards then
                    local okLB, cnt = pcall(GetNumQuestLeaderBoards, i)
                    if okLB and IsSafeNum(cnt) then numLB = cnt end
                end
                for j = 1, numLB do
                    local okD, desc, objType, done = pcall(GetQuestLogLeaderBoard, j, i)
                    if okD and IsSafeStr(desc) then
                        rawObjs[#rawObjs + 1] = {
                            text     = desc,
                            type     = objType,
                            finished = (done == true or done == 1),
                        }
                    end
                end
            end

            local textChunks = { string.lower(cleanTitle) }
            if GetQuestLogSpecialItemInfo then
                local okSp, spLink = pcall(GetQuestLogSpecialItemInfo, i)
                local spID = okSp and ExtractItemIDFromLink(spLink) or nil
                if IsSafeNum(spID) and spID > 0 then
                    index.byItemID[spID] = index.byItemID[spID] or {}
                    table.insert(index.byItemID[spID], {
                        questId   = qid,
                        title     = cleanTitle,
                        level     = questLvl,
                        count     = 1,
                        have      = 1,
                        hasCount  = false,
                        isUseItem = true,
                        isReady   = questReady,
                        inLog     = true,
                    })
                end
            end

            for _, obj in ipairs(rawObjs) do
                if type(obj) == "table" and IsSafeStr(obj.text) then
                    textChunks[#textChunks + 1] = string.lower(obj.text)
                    local have, req, hasCount, objDone = ParseObjectiveProgress(obj.text, obj)
                    local objEntry = {
                        questId  = qid,
                        title    = cleanTitle,
                        level    = questLvl,
                        count    = req,
                        have     = have,
                        hasCount = hasCount,
                        isReady  = questReady or objDone,
                        inLog    = true,
                        objType  = obj.type,
                        cands    = ExtractObjectiveItemCandidates(obj.text),
                    }
                    index.objList[#index.objList + 1] = objEntry
                    for _, cand in ipairs(objEntry.cands) do
                        index.byNormObj[cand] = index.byNormObj[cand] or {}
                        table.insert(index.byNormObj[cand], objEntry)
                    end
                end
            end

            if canReadLogText and not cachedQuestTextByID[qid] then
                local okS = pcall(SelectQuestLogEntry, i)
                if okS then
                    local okQT, qDesc, qObj = pcall(GetQuestLogQuestText)
                    if okQT then
                        local full = string.lower((IsSafeStr(qObj) and qObj or "") .. " " .. (IsSafeStr(qDesc) and qDesc or ""))
                        cachedQuestTextByID[qid] = full
                    end
                end
            end
            if cachedQuestTextByID[qid] then
                textChunks[#textChunks + 1] = cachedQuestTextByID[qid]
            end

            local summaryEntry = {
                questId       = qid,
                title         = cleanTitle,
                level         = questLvl,
                isReady       = questReady,
                inLog         = true,
                fullTextLower = table.concat(textChunks, " "),
            }
            index.byQuestID[qid] = summaryEntry
            index.entries[#index.entries + 1] = summaryEntry
        end
    end

    if origSel and IsSafeNum(origSel) and origSel > 0 and SelectQuestLogEntry then
        pcall(SelectQuestLogEntry, origSel)
    end

    activeLogIndex = index
    return activeLogIndex
end

--- Clear cached active-quest-log item mappings after quest state changes.
function FP:InvalidateQuestKeepCache()
    activeLogLastBuild = -1
    activeLogIndex = nil
end

local function ShouldIncludeQuestEntry(q, playerFaction, playerLevel, playerMapID, playerParentMapID, inLog)
    if not q or not IsSafeNum(q.questId) then return false end
    if q.faction and q.faction ~= "Both" and playerFaction and q.faction ~= playerFaction then
        return false
    end
    if not q.repeatable and IsQuestCompleted(q.questId) then
        return false
    end
    if inLog then
        return true
    end

    local qLvl = q.level or 1
    local sameZone = (IsSafeNum(q.mapID) and q.mapID > 0 and (q.mapID == playerMapID or q.mapID == playerParentMapID))
    if sameZone then
        -- Warn for same-zone quests unless far outleveled
        return (qLvl >= playerLevel - 8) or (playerLevel <= 12)
    end

    if q.event == "Darkmoon" then
        return (playerLevel >= qLvl - 2) and (playerLevel <= qLvl + 14)
    end

    -- Upcoming level / adjacent-zone window
    return (qLvl >= playerLevel - 3) and (qLvl <= playerLevel + 14)
end

local function AddResolvedQuestMatch(matches, seenQuests, data)
    if not data or not IsSafeNum(data.questId) then return end
    local existing = seenQuests[data.questId]
    if existing then
        if data.startsQuest then existing.startsQuest = true end
        if data.isUseItem then existing.isUseItem = true end
        if data.isReady then existing.isReady = true end
        if data.hasCount and not existing.hasCount then
            existing.hasCount = true
            existing.count = data.count
            existing.have = data.have
        end
        return
    end
    seenQuests[data.questId] = data
    table.insert(matches, data)
end

--- Resolve all quest references for an item (active log, special quest item, starter, or curated DB).
--- @param itemID number|nil
--- @param itemName string|nil
--- @param opts table|nil  { bag, slot, lootSlot, itemLink, hintQuestTagged, includeVendorKeep }
--- @return table|nil
function FP:GetItemQuestInfo(itemID, itemName, opts)
    opts = type(opts) == "table" and opts or {}
    local resolvedID = IsSafeNum(itemID) and itemID or ExtractItemIDFromLink(opts.itemLink)
    if resolvedID and IsSafeStr(itemName) then
        RegisterKeepItemName(resolvedID, itemName)
    end
    if not resolvedID and IsSafeStr(itemName) then
        resolvedID = keepByNormName[NormalizeName(itemName) or ""]
    end

    local bag = opts.bag
    local slot = opts.slot
    local lootSlot = opts.lootSlot
    local isQuestTagged = IsItemQuestTagged(resolvedID, opts.itemLink, bag, slot, opts.hintQuestTagged)

    local bagQuestFlag, bagQuestID, bagQuestActive = GetContainerItemQuestInfoCompat(bag, slot)
    if bagQuestFlag then isQuestTagged = true end

    local lootQuestID = nil
    if IsSafeNum(lootSlot) and lootSlot > 0 and GetLootSlotInfo then
        local okL, _, _, _, _, _, _, isLootQuest, qidL = pcall(GetLootSlotInfo, lootSlot)
        if okL then
            if isLootQuest == true then isQuestTagged = true end
            if IsSafeNum(qidL) and qidL > 0 then lootQuestID = qidL end
        end
    end

    local dbEntry = resolvedID and FP.QUEST_KEEP_ITEMS[resolvedID] or nil
    local normName = NormalizeName(itemName) or (dbEntry and NormalizeName(dbEntry.en)) or nil
    local activeIdx = RebuildActiveLogIndex()

    local playerFaction = self.GetPlayerFaction and self:GetPlayerFaction() or UnitFactionGroup("player")
    local playerLevel = self.GetPlayerLevel and self:GetPlayerLevel() or (UnitLevel("player") or 1)
    local playerMapID = (C_Map and C_Map.GetBestMapForUnit) and select(2, pcall(C_Map.GetBestMapForUnit, "player")) or nil
    local playerParentMapID = nil
    if IsSafeNum(playerMapID) and C_Map and C_Map.GetMapInfo then
        local okP, mInfo = pcall(C_Map.GetMapInfo, playerMapID)
        if okP and type(mInfo) == "table" and IsSafeNum(mInfo.parentMapID) and mInfo.parentMapID > 0 then
            playerParentMapID = mInfo.parentMapID
        end
    end
    local curZoneName = GetLocalizedZoneName(playerMapID, "")
    local playerCont = GetContinentForMap(playerMapID)

    local bagCount = resolvedID and GetItemCountCompat(resolvedID, false) or 0
    local totalCount = resolvedID and GetItemCountCompat(resolvedID, true) or bagCount

    local matches = {}
    local seenQuests = {}
    local hasActiveMatch = false

    local function AddDirectQuestID(qID, forceStarter)
        if not IsSafeNum(qID) or qID <= 0 then return end
        local logEntry = activeIdx.byQuestID[qID]
        local inLog = (logEntry ~= nil) or IsQuestInLog(qID)
        hasActiveMatch = true
        AddResolvedQuestMatch(matches, seenQuests, {
            questId     = qID,
            title       = (logEntry and logEntry.title) or GetLocalizedQuestTitle(qID),
            level       = (logEntry and logEntry.level) or playerLevel,
            zoneName    = curZoneName,
            mapID       = playerMapID or 0,
            count       = 1,
            have        = totalCount > 0 and 1 or 0,
            hasCount    = false,
            inLog       = inLog,
            startsQuest = forceStarter and not inLog,
            isReady     = logEntry and logEntry.isReady or false,
            sameZone    = true,
            sameCont    = true,
        })
    end

    -- 1) Direct quest reference from container/loot API
    if bagQuestID then AddDirectQuestID(bagQuestID, not bagQuestActive) end
    if lootQuestID then AddDirectQuestID(lootQuestID, false) end

    -- 2) Active usable quest item exact itemID match
    if resolvedID and activeIdx.byItemID[resolvedID] then
        for _, aq in ipairs(activeIdx.byItemID[resolvedID]) do
            hasActiveMatch = true
            AddResolvedQuestMatch(matches, seenQuests, {
                questId   = aq.questId,
                title     = aq.title,
                level     = aq.level,
                zoneName  = curZoneName,
                mapID     = playerMapID or 0,
                count     = aq.count or 1,
                have      = aq.have or 1,
                hasCount  = aq.hasCount == true,
                isUseItem = aq.isUseItem == true,
                isReady   = aq.isReady == true,
                inLog     = true,
                sameZone  = true,
                sameCont  = true,
            })
        end
    end

    -- 3) Active Quest Log objective matches (exact first, then inflection/prefix similarity)
    if normName then
        local exactObjs = activeIdx.byNormObj[normName]
        if exactObjs then
            for _, aq in ipairs(exactObjs) do
                hasActiveMatch = true
                AddResolvedQuestMatch(matches, seenQuests, {
                    questId  = aq.questId,
                    title    = aq.title,
                    level    = aq.level,
                    zoneName = curZoneName,
                    mapID    = playerMapID or 0,
                    count    = aq.count or 1,
                    have     = aq.have or totalCount,
                    hasCount = aq.hasCount ~= false,
                    isReady  = aq.isReady == true,
                    inLog    = true,
                    sameZone = true,
                    sameCont = true,
                })
            end
        elseif #normName >= 5 then
            for _, aq in ipairs(activeIdx.objList) do
                if isQuestTagged or aq.objType == "item" or aq.objType == "object" or aq.objType == "collect" or aq.objType == nil then
                    for _, cand in ipairs(aq.cands) do
                        if IsObjectiveNameSimilar(normName, cand) then
                            hasActiveMatch = true
                            AddResolvedQuestMatch(matches, seenQuests, {
                                questId  = aq.questId,
                                title    = aq.title,
                                level    = aq.level,
                                zoneName = curZoneName,
                                mapID    = playerMapID or 0,
                                count    = aq.count or 1,
                                have     = aq.have or totalCount,
                                hasCount = aq.hasCount ~= false,
                                isReady  = aq.isReady == true,
                                inLog    = true,
                                sameZone = true,
                                sameCont = true,
                            })
                            break
                        end
                    end
                end
            end
        end
    end

    -- 4) Curated QUEST_KEEP_ITEMS database (include if vendor warning enabled, already matched/active, or quest-tagged)
    if dbEntry and type(dbEntry.quests) == "table" then
        for _, q in ipairs(dbEntry.quests) do
            local inLog = (activeIdx.byQuestID[q.questId] ~= nil) or IsQuestInLog(q.questId)
            local allow = inLog or (opts.includeVendorKeep == true and ShouldIncludeQuestEntry(q, playerFaction, playerLevel, playerMapID, playerParentMapID, false))
                or (isQuestTagged and (not q.faction or q.faction == "Both" or not playerFaction or q.faction == playerFaction) and (q.repeatable or not IsQuestCompleted(q.questId)))
            if allow then
                if inLog then hasActiveMatch = true end
                local sameZone = IsSafeNum(q.mapID) and q.mapID > 0 and (q.mapID == playerMapID or q.mapID == playerParentMapID)
                local sameCont = (not playerCont) or (not IsSafeNum(q.mapID)) or q.mapID <= 0 or (GetContinentForMap(q.mapID) == playerCont)
                local logQ = activeIdx.byQuestID[q.questId]
                AddResolvedQuestMatch(matches, seenQuests, {
                    questId    = q.questId,
                    title      = GetLocalizedQuestTitle(q.questId, q.name),
                    level      = (logQ and logQ.level) or q.level or 1,
                    zoneName   = GetLocalizedZoneName(q.mapID, q.zone),
                    mapID      = q.mapID or 0,
                    count      = q.count or 1,
                    hasCount   = true,
                    inLog      = inLog,
                    isReady    = (logQ and logQ.isReady) or (totalCount >= (q.count or 1)),
                    sameZone   = sameZone,
                    sameCont   = sameCont,
                    repeatable = q.repeatable == true,
                    event      = q.event,
                })
            end
        end
    end

    -- 5) Fallback for confirmed Blizzard Quest Items mentioned by name inside active quest description text
    if isQuestTagged and #matches == 0 and normName and #normName >= 5 then
        for _, aq in ipairs(activeIdx.entries) do
            if aq.fullTextLower and aq.fullTextLower:find(normName, 1, true) then
                hasActiveMatch = true
                AddResolvedQuestMatch(matches, seenQuests, {
                    questId  = aq.questId,
                    title    = aq.title,
                    level    = aq.level,
                    zoneName = curZoneName,
                    mapID    = playerMapID or 0,
                    count    = 1,
                    have     = 1,
                    hasCount = false,
                    inLog    = true,
                    isReady  = aq.isReady == true,
                    sameZone = true,
                    sameCont = true,
                })
            end
        end
    end

    if #matches == 0 then
        return nil
    end

    table.sort(matches, function(a, b)
        if (a.startsQuest == true) ~= (b.startsQuest == true) then return a.startsQuest == true end
        if a.inLog ~= b.inLog then return a.inLog end
        if a.sameZone ~= b.sameZone then return a.sameZone end
        if a.sameCont ~= b.sameCont then return a.sameCont end
        if a.level ~= b.level then return a.level < b.level end
        return (a.questId or 0) < (b.questId or 0)
    end)

    return {
        itemID         = resolvedID,
        isQuestTagged  = isQuestTagged,
        hasActiveMatch = hasActiveMatch,
        bagCount       = bagCount,
        totalCount     = totalCount,
        quests         = matches,
        primary        = matches[1],
    }
end

--- Return structured quest-keep advice for an item if it should not be vendored.
--- @param itemID number|nil
--- @param itemName string|nil
--- @param bag number|nil
--- @param slot number|nil
--- @return table|nil
function FP:GetQuestKeepInfo(itemID, itemName, bag, slot)
    local s = NexusKitDB and NexusKitDB.settings
    if s and s.warnKeepQuestLoot == false then return nil end
    return self:GetItemQuestInfo(itemID, itemName, {
        bag               = bag,
        slot              = slot,
        includeVendorKeep = true,
    })
end

--- Scan carried bags for vendible items needed by active, same-zone, or upcoming quests.
--- @return table[]
function FP:ScanBagsForQuestKeepItems()
    local results = {}
    local seen = {}
    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
        return results
    end

    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local okSlots, n = pcall(C_Container.GetContainerNumSlots, bag)
        if okSlots and IsSafeNum(n) then
            for slot = 1, n do
                local okI, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                if okI and type(info) == "table" and IsSafeNum(info.itemID) then
                    local key = tostring(info.itemID)
                    if not seen[key] then
                        seen[key] = true
                        local keepInfo = self:GetQuestKeepInfo(info.itemID, info.itemName, bag, slot)
                        if keepInfo and not keepInfo.isQuestTagged then
                            table.insert(results, {
                                itemID   = info.itemID,
                                itemName = info.itemName,
                                itemLink = info.hyperlink,
                                keepInfo = keepInfo,
                            })
                        end
                    end
                end
            end
        end
    end
    return results
end
