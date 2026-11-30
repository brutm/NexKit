-- NexusKit - Data/ReagentMobDrops.lua
-- Database of mob keywords, creature families, and drop rules for tracked reagents.
local addonName, FP = ...
FP.ReagentMobDrops = FP.ReagentMobDrops or {}

local function IsSafeNum(v)
    return type(v) == "number" and not (issecretvalue and issecretvalue(v))
end

local function GetItemCountCompat(item)
    if not item then return 0 end
    if C_Item and C_Item.GetItemCount then
        local ok, c = pcall(C_Item.GetItemCount, item, false)
        if ok and type(c) == "number" then return c end
    elseif GetItemCount then
        local ok, c = pcall(GetItemCount, item, false)
        if ok and type(c) == "number" then return c end
    end
    return 0
end

local function GetItemIconCompat(item)
    if not item then return nil end
    if C_Item and C_Item.GetItemIconByID and type(item) == "number" then
        local ok, tex = pcall(C_Item.GetItemIconByID, item)
        if ok and tex then return tex end
    end
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, icon = pcall(C_Item.GetItemInfoInstant, item)
        if ok and icon then return icon end
    end
    if GetItemInfoInstant then
        local ok, _, _, _, icon = pcall(GetItemInfoInstant, item)
        if ok and icon then return icon end
    end
    return nil
end

local REAGENT_MOB_MAP = {
    -- 1. Class Reagents & Consumables
    [17056] = { -- Light Feather / Piuma Leggera (Mage Slow Fall, Priest Levitate)
        patterns = {
            "harpy", "arpia", "vulture", "avvoltoio", "buzzard", "fire roc", "greater roc", "owlbeast", "gufigufo",
            "moonkin", "wildkin", "carrion bird", "carrion vulture", "falcon", "falco", "eagle", "aquila", "bird",
            "uccello", "seagull", "gabbiano", "fleshripper", "shrieker", "dreadbird", "corvo",
            "crow", "raven", "wind serpent", "serpente alato", "hippogryph", "ippogrifo",
            "gryphon", "grifone", "hawk", "poultry", "chicken", "gallina", "hawkstrider",
            "tallstrider", "condor", "screamer", "plumed", "feathered", "pennuto",
        },
    },
    [17057] = { -- Fish Oil / Olio di Pesce (Shaman Water Walking / Breathing)
        patterns = {
            "murloc", "naga", "siren", "sirena", "frenzy", "shark", "squalo", "crawler", "granchio",
            "makrura", "snapjaw", "tartaruga", "threshadon", "clam", "oyster", "fin", "pinna",
            "deepstrider", "tiderunner", "greymist", "saltscale", "wrathfin", "vilefin", "muckshell",
        },
    },
    [17058] = { -- Shiny Fish Scales / Scaglie di Pesce Brillanti (Shaman Water Walking)
        patterns = {
            "murloc", "naga", "frenzy", "snapjaw", "tartaruga", "makrura", "threshadon",
            "greymist", "saltscale", "wrathfin", "vilefin", "spinescale", "deepstrider",
        },
    },

    -- 2. Cloth (Stoffe)
    [2589] = { -- Linen Cloth / Stoffa di Lino
        patterns = {
            "defias", "kobold", "coboldo", "gnoll", "trogg", "bandit", "bandito", "peon",
            "quilboar", "verrospino", "human", "orco", "orc", "troll", "raider", "scout",
            "thief", "ladro", "brigand", "brigante", "pirate", "pirata", "dark iron", "syndicate",
            "sindacato", "rebel", "ribelle", "outrunner", "grunt", "cultist", "cultista", "footpad",
            "cutpurse", "tagliaborse", "smuggler", "contrabbandiere", "highwayman",
        },
    },
    [2592] = { -- Wool Cloth / Stoffa di Lana
        patterns = {
            "defias", "syndicate", "sindacato", "kolkar", "centaur", "centauro", "kurzen",
            "dark iron", "magram", "gelkis", "galak", "razormane", "bristleback", "dragonmaw",
            "ironband", "dun garok", "witherbark", "scarlet", "scarlatt", "troll", "dwarf",
            "nano", "dwarven", "infiltrator", "renegade", "rinnegato", "marauder",
            "shadowhide", "gnoll", "campomorto", "orc", "orco", "ogre",
        },
    },
    [4306] = { -- Silk Cloth / Stoffa di Seta
        patterns = {
            "syndicate", "scarlet", "scarlatt", "ogre", "troll", "bloodscalp", "skullsplitter",
            "crushridge", "ironmarch", "dunemaul", "firegut", "witherbark", "vilebranch",
            "spirestone", "smolderthorn", "naga", "centaur", "centauro", "wastewander",
        },
    },
    [4338] = { -- Mageweave Cloth / Tessuto di Magia
        patterns = {
            "ogre", "troll", "dunemaul", "wastewander", "sandfury", "woodpaw", "thistlefur",
            "spirestone", "firegut", "smolderthorn", "scarlet", "scarlatt", "cultist",
            "cultista", "undead", "non morto", "sorcerer", "stregone", "necromancer",
            "shadowforge", "bloodpelt", "hatecrest",
        },
    },
    [14047] = { -- Runecloth / Tessuto Runico
        patterns = {
            "cultist", "cultista", "scarlet", "scarlatt", "twilight", "crepuscol", "scourge",
            "flagello", "ghoul", "zombie", "skeleton", "scheletro", "deathknight",
            "cavaliere della morte", "blood elf", "elfo del sangue", "shadowforge", "firebrand",
            "spirestone", "darkvessel", "hexxer", "deathsworn", "vilebranch", "witch doctor",
        },
    },
    [14256] = { -- Felcloth / Stoffa Vile
        patterns = {
            "satyr", "satiro", "felhound", "demone", "demon", "infernale", "infernal",
            "doomguard", "dreadlord", "legion", "legione", "jaedenar", "hateflayer",
            "shadowstalker", "betrayer", "hellcaller", "wildspawn", "bleakheart",
        },
    },

    -- 3. Elementals & Essences (Elementali ed Essenze)
    [7076] = { -- Elemental Earth / Terra Elementale
        patterns = {
            "earth elemental", "elementale della terra", "rock elemental", "geoelemental",
            "golem", "rumbler", "colosso", "rockslide", "earth tremor", "shardling", "stonevault",
        },
    },
    [7078] = { -- Elemental Fire / Fuoco Elementale
        patterns = {
            "fire elemental", "elementale del fuoco", "blazing", "flame", "fiamma",
            "ember", "lava", "magma", "scald", "volcano", "pyro", "cinder", "searing",
        },
    },
    [7080] = { -- Elemental Water / Acqua Elementale
        patterns = {
            "water elemental", "elementale dell'acqua", "sea elemental", "wave", "onda",
            "tiderunner", "hydra", "idra", "surge", "torrent", "spray",
        },
    },
    [7082] = { -- Elemental Air / Aria Elementale
        patterns = {
            "air elemental", "elementale dell'aria", "dust devil", "cyclone", "vortice",
            "storm", "tempesta", "whirlwind", "wind", "gust", "zephyr",
        },
    },
    [12808] = { -- Essence of Water / Essenza d'Acqua
        patterns = { "water elemental", "toxic horror", "hydra", "idra", "elementale dell'acqua", "tiderunner" },
    },
    [12803] = { -- Essence of Fire / Essenza di Fuoco
        patterns = { "fire elemental", "flame", "blazing", "lava", "magma", "elementale del fuoco" },
    },
    [12804] = { -- Essence of Earth / Essenza di Terra
        patterns = { "earth elemental", "colosso", "golem", "rock", "elementale della terra" },
    },
    [12805] = { -- Essence of Air / Essenza d'Aria
        patterns = { "air elemental", "cyclone", "storm", "tempesta", "dust devil", "elementale dell'aria" },
    },
    [12807] = { -- Essence of Undeath / Essenza di Non Morte
        patterns = { "ghoul", "skeleton", "scheletro", "undead", "non morto", "wight", "wraith", "banshee", "shade", "ombra", "scourge" },
    },

    -- 4. Special Drops & Reagents
    [6889] = { -- Small Egg / Uovo Piccolo
        patterns = { "hawkstrider", "tallstrider", "moonkin", "owlbeast", "dragonhawk", "bird", "vulture", "buzzard", "fire roc", "greater roc", "gufigufo", "condor" },
    },
    [4611] = { -- Small Lustrous Pearl
        patterns = { "murloc", "makrura", "naga", "clam", "clam meat", "greymist", "saltscale" },
    },
    [5498] = { -- Iridescent Pearl
        patterns = { "murloc", "makrura", "naga", "clam", "crawler" },
    },
    [7971] = { -- Black Pearl
        patterns = { "naga", "makrura", "murloc", "clam", "giant clam" },
    },
    [13926] = { -- Golden Pearl
        patterns = { "naga", "makrura", "clam", "giant clam", "hatescale", "wrathfin" },
    },
}

local REAGENT_NAME_TO_ID = {
    ["light feather"] = 17056, ["piuma leggera"] = 17056,
    ["fish oil"] = 17057, ["olio di pesce"] = 17057,
    ["shiny fish scales"] = 17058, ["scaglie di pesce brillanti"] = 17058,
    ["linen cloth"] = 2589, ["stoffa di lino"] = 2589,
    ["wool cloth"] = 2592, ["stoffa di lana"] = 2592,
    ["silk cloth"] = 4306, ["stoffa di seta"] = 4306,
    ["mageweave cloth"] = 4338, ["tessuto di magia"] = 4338,
    ["runecloth"] = 14047, ["tessuto runico"] = 14047,
    ["felcloth"] = 14256, ["stoffa vile"] = 14256,
    ["elemental earth"] = 7076, ["terra elementale"] = 7076,
    ["elemental fire"] = 7078, ["fuoco elementale"] = 7078,
    ["elemental water"] = 7080, ["acqua elementale"] = 7080,
    ["elemental air"] = 7082, ["aria elementale"] = 7082,
    ["essence of water"] = 12808, ["essenza d'acqua"] = 12808,
    ["essence of fire"] = 12803, ["essenza di fuoco"] = 12803,
    ["essence of earth"] = 12804, ["essenza di terra"] = 12804,
    ["essence of air"] = 12805, ["essenza d'aria"] = 12805,
    ["essence of undeath"] = 12807, ["essenza di non morte"] = 12807,
    ["small egg"] = 6889, ["uovo piccolo"] = 6889,
    ["small lustrous pearl"] = 4611, ["perla lucente piccola"] = 4611,
    ["iridescent pearl"] = 5498, ["perla iridescente"] = 5498,
    ["black pearl"] = 7971, ["perla nera"] = 7971,
    ["golden pearl"] = 13926, ["perla dorata"] = 13926,
}

local ANIMAL_KEYWORDS = {
    ["boar"]        = { "boar", "cinghiale", "porco", "swine", "goretusk", "bellygrub", "helboar", "felboar" },
    ["cinghiale"]   = { "boar", "cinghiale", "porco", "swine", "goretusk", "bellygrub", "helboar", "felboar" },
    ["wolf"]        = { "wolf", "lupo", "worg", "coyote", "prowler", "ghostpaw", "bloodmaw", "howler" },
    ["lupo"]        = { "wolf", "lupo", "worg", "coyote", "prowler", "ghostpaw", "bloodmaw", "howler" },
    ["bear"]        = { "bear", "orso", "grizzly", "kodiak", "shardtooth", "iceclaw" },
    ["orso"]        = { "bear", "orso", "grizzly", "kodiak", "shardtooth", "iceclaw" },
    ["spider"]      = { "spider", "ragno", "tarantula", "tarantola", "recluse", "widow", "webspinner", "moss stalker", "deepmoss", "timberweb", "smolderweb", "boneweb", "bloodweb", "crystal fang", "chatter" },
    ["ragno"]       = { "spider", "ragno", "tarantula", "tarantola", "recluse", "widow", "webspinner", "moss stalker", "deepmoss", "timberweb", "smolderweb", "boneweb", "bloodweb", "crystal fang", "chatter" },
    ["crocolisk"]   = { "crocolisk", "coccodrillo", "alligator" },
    ["coccodrillo"] = { "crocolisk", "coccodrillo", "alligator" },
    ["raptor"]      = { "raptor", "velociraptor", "bloodfen", "lashtail", "sunscale" },
    ["velociraptor"] = { "raptor", "velociraptor", "bloodfen", "lashtail", "sunscale" },
    ["lion"]        = { "lion", "leone", "panther", "pantera", "tiger", "tigre", "cat", "gatto", "leopard", "cougar", "savannah huntress", "savannah patriarch", "savannah highmane", "savannah prowler", "flatland prowler", "ridge stalker", "crag stalker", "shadowmaw", "moonstalker", "nightsaber", "frostsaber", "lynx", "lince", "saber" },
    ["leone"]       = { "lion", "leone", "panther", "pantera", "tiger", "tigre", "cat", "gatto", "leopard", "cougar", "savannah huntress", "savannah patriarch", "savannah highmane", "savannah prowler", "flatland prowler", "ridge stalker", "crag stalker", "shadowmaw", "moonstalker", "nightsaber", "frostsaber", "lynx", "lince", "saber" },
    ["tiger"]       = { "tiger", "tigre", "panther", "pantera", "cat", "cougar", "lion", "leone", "shadowmaw", "moonstalker", "nightsaber", "frostsaber", "saber" },
    ["tigre"]       = { "tiger", "tigre", "panther", "pantera", "cat", "cougar", "lion", "leone", "shadowmaw", "moonstalker", "nightsaber", "frostsaber", "saber" },
    ["turtle"]      = { "turtle", "tartaruga", "tortoise", "testuggine", "snapjaw", "mudrock", "spikeshell", "steelshell", "sparkleshell", "ironback", "gammerita", "gritjaw" },
    ["tartaruga"]   = { "turtle", "tartaruga", "tortoise", "testuggine", "snapjaw", "mudrock", "spikeshell", "steelshell", "sparkleshell", "ironback", "gammerita", "gritjaw" },
    ["tortoise"]    = { "turtle", "tartaruga", "tortoise", "testuggine", "snapjaw", "mudrock", "spikeshell", "steelshell", "sparkleshell", "ironback", "gammerita", "gritjaw" },
    ["murloc"]      = { "murloc", "torn fin", "bluegill", "greymist", "saltscale", "wrathfin", "vilefin", "rockjaw", "grimscale", "blindlight", "mirefin" },
    ["scorpid"]     = { "scorpid", "scorpione", "silithid", "deathstinger", "venomtail" },
    ["scorpione"]   = { "scorpid", "scorpione", "silithid", "deathstinger", "venomtail" },
    ["gorilla"]     = { "gorilla", "skymane", "mistvale", "elder mistvale" },
    ["bat"]         = { "bat", "pipistrello" },
    ["pipistrello"] = { "bat", "pipistrello" },
    ["crab"]        = { "crab", "granchio", "crawler", "surf crawler", "tide crawler", "drysnap", "muckshell", "reef crawler", "clackers" },
    ["granchio"]    = { "crab", "granchio", "crawler", "surf crawler", "tide crawler", "drysnap", "muckshell", "reef crawler", "clackers" },
    ["crawler"]     = { "crawler", "crab", "granchio", "drysnap", "muckshell", "reef crawler", "clackers" },
    ["stag"]        = { "stag", "cervo", "gazelle", "gazella", "elk" },
    ["cervo"]       = { "stag", "cervo", "gazelle", "gazella", "elk" },
    ["snake"]       = { "snake", "serpente", "adder", "cobra", "viper", "wind serpent", "cloud serpent", "pridewing", "hakkari" },
    ["serpente"]    = { "snake", "serpente", "adder", "cobra", "viper", "wind serpent", "cloud serpent", "pridewing", "hakkari" },
    ["basilisk"]    = { "basilisk", "basilisco", "stonebasilisk", "crystalhide", "glasshide", "jadespine", "scalebelly", "dampscale" },
    ["basilisco"]   = { "basilisk", "basilisco", "stonebasilisk", "crystalhide", "glasshide", "jadespine", "scalebelly", "dampscale" },
    ["dragon"]      = { "dragon", "drago", "whelp", "draghetto", "drake", "dragonkin", "wyrmkin" },
    ["drago"]       = { "dragon", "drago", "whelp", "draghetto", "drake", "dragonkin", "wyrmkin" },
    ["whelp"]       = { "whelp", "draghetto", "dragonkin" },
    ["draghetto"]   = { "whelp", "draghetto", "dragonkin" },
    ["hyena"]       = { "hyena", "iena", "snickerfang", "redfang", "blisterpaw" },
    ["iena"]        = { "hyena", "iena", "snickerfang", "redfang", "blisterpaw" },
    ["shark"]       = { "shark", "squalo" },
    ["squalo"]      = { "shark", "squalo" },
    ["chimaera"]    = { "chimaera", "chimera" },
    ["chimera"]     = { "chimaera", "chimera" },
    ["yeti"]        = { "yeti", "wendigo", "icebeard" },
    ["ogre"]        = { "ogre", "crushridge", "mo'grosh", "dunemaul", "gordunni", "splinterfist", "firegut", "boulderfist", "warmaul" },
    ["kodo"]        = { "kodo" },
    ["zhevra"]      = { "zhevra" },
    ["coyote"]      = { "coyote", "wolf", "lupo", "prowler" },
    ["condor"]      = { "condor", "vulture", "avvoltoio", "buzzard", "fleshripper", "roc", "fire roc", "windroc", "bonestripper" },
    ["vulture"]     = { "vulture", "avvoltoio", "condor", "buzzard", "carrion bird", "fleshripper", "roc", "fire roc", "windroc", "bonestripper" },
    ["avvoltoio"]   = { "vulture", "avvoltoio", "condor", "buzzard", "carrion bird", "fleshripper", "roc", "fire roc", "windroc", "bonestripper" },
    ["buzzard"]     = { "buzzard", "vulture", "avvoltoio", "condor", "fleshripper", "roc", "fire roc", "windroc", "bonestripper" },
    ["roc"]         = { "roc", "fire roc", "searing roc", "windroc", "owlbeast", "buzzard", "vulture" },
    ["goretusk"]    = { "goretusk" },
    ["fleshripper"] = { "fleshripper", "vulture" },
    ["helboar"]     = { "helboar", "felboar", "boar" },
    ["plainstrider"] = { "plainstrider", "strider", "zampalesta" },
    ["strider"]     = { "strider", "plainstrider", "tallstrider", "zampalesta", "fen strider" },
    ["ravager"]     = { "ravager", "devastatore" },
    ["talbuk"]      = { "talbuk" },
    ["clefthoof"]   = { "clefthoof" },
    ["cougar"]      = { "cougar", "panther", "pantera", "lion", "leone", "tiger", "tigre", "lynx", "saber", "flatland prowler", "ridge stalker" },
    ["panther"]     = { "panther", "pantera", "cougar", "lion", "leone", "tiger", "tigre", "saber", "shadowmaw" },
    ["lynx"]        = { "lynx", "lince", "cougar", "cat", "panther", "tiger" },
    ["owlbeast"]    = { "owlbeast", "gufigufo", "moonkin", "wildkin" },
    ["bogstrok"]    = { "bogstrok", "fen strider", "umberfen", "sporebat", "marshfang" },
    ["sporebat"]    = { "sporebat", "marshfang" },
    ["feather"]     = { "harpy", "arpia", "vulture", "avvoltoio", "buzzard", "fire roc", "greater roc", "owlbeast", "gufigufo", "falcon", "eagle", "aquila", "bird", "arakkoa", "skettis" },
    ["piuma"]       = { "harpy", "arpia", "vulture", "avvoltoio", "buzzard", "fire roc", "greater roc", "owlbeast", "gufigufo", "falcon", "eagle", "aquila", "bird", "arakkoa", "skettis" },
}

local FACTION_KEYWORDS = {
    ["harpy"]       = { "harpy", "arpia", "witchwing", "windfury", "bloodfeather", "dustwind", "northspring" },
    ["arpia"]       = { "harpy", "arpia", "witchwing", "windfury", "bloodfeather", "dustwind", "northspring" },
    ["naga"]        = { "naga", "spitelash", "hatescale", "daggerspine", "wrathfin", "coilfang", "bloodscale", "darkcrest" },
    ["satyr"]       = { "satyr", "satiro", "jadefire", "legashi", "xavian", "jaedenar" },
    ["satiro"]      = { "satyr", "satiro", "jadefire", "legashi", "xavian", "jaedenar" },
    ["quilboar"]    = { "quilboar", "verrospino", "razormane", "bristleback" },
    ["centaur"]     = { "centaur", "centauro", "kolkar", "galak", "magram", "gelkis" },
    ["centauro"]    = { "centaur", "centauro", "kolkar", "galak", "magram", "gelkis" },
    ["gnoll"]       = { "gnoll", "shadowhide", "redridge", "riverpaw", "mudsnout", "rothide", "palemane" },
    ["kobold"]      = { "kobold", "coboldo", "drywhisker", "goldtooth", "gravelsnout" },
    ["coboldo"]     = { "kobold", "coboldo", "drywhisker", "goldtooth", "gravelsnout" },
    ["trogg"]       = { "trogg", "stonesplinter", "gravel" },
    ["troll"]       = { "troll", "witherbark", "bloodscalp", "skullsplitter", "smolderthorn", "vilebranch", "aman'i" },
    ["ghoul"]       = { "ghoul", "rotting", "plagued", "flesh", "scourge", "flagello", "nightbane" },
    ["skeleton"]    = { "skeleton", "scheletro", "skeletal", "rattlecage", "bone chewer" },
    ["scheletro"]   = { "skeleton", "scheletro", "skeletal", "rattlecage", "bone chewer" },
    ["wraith"]      = { "wraith", "spettro", "ghost", "fantasma" },
    ["defias"]      = { "defias" },
    ["syndicate"]   = { "syndicate", "sindacato" },
    ["sindacato"]   = { "syndicate", "sindacato" },
    ["witherbark"]  = { "witherbark" },
    ["bloodscalp"]  = { "bloodscalp" },
    ["skullsplitter"] = { "skullsplitter" },
    ["smolderthorn"] = { "smolderthorn" },
    ["vilebranch"]  = { "vilebranch" },
    ["crushridge"]  = { "crushridge" },
    ["dun garok"]   = { "dun garok" },
    ["wastewander"] = { "wastewander" },
    ["southsea"]    = { "southsea" },
    ["venture"]     = { "venture" },
    ["kurzen"]      = { "kurzen" },
    ["scarlet"]     = { "scarlet", "scarlatt" },
    ["scarlatt"]    = { "scarlet", "scarlatt" },
    ["twilight"]    = { "twilight", "crepuscol" },
    ["dark iron"]   = { "dark iron", "shadowforge" },
    ["shadowhide"]  = { "shadowhide" },
    ["blackrock"]   = { "blackrock" },
    ["frostwolf"]   = { "frostwolf" },
    ["stormpike"]   = { "stormpike" },
    ["winterfall"]  = { "winterfall" },
    ["timbermaw"]   = { "timbermaw", "deadwood" },
    ["deadwood"]    = { "deadwood" },
    ["jaedenar"]    = { "jaedenar" },
    ["jadefire"]    = { "jadefire" },
    ["arakkoa"]     = { "arakkoa", "skettis", "sethekk", "windtrader" },
    ["elemental"]   = { "elemental", "elementale", "rumbler", "blazing", "voidwalker" },
    ["elementale"]  = { "elemental", "elementale", "rumbler", "blazing", "voidwalker" },
    ["ooze"]        = { "ooze", "slime", "melma" },
}

local QUEST_DROP_KEYWORD_MAP = {
    { needle = "helcular",          beast = true,  pats = { "yeti", "hillsbrad yeti" } },
    { needle = "salt flat venom",   beast = true,  pats = { "scorpid", "salty scorpid", "silithid" } },
    { needle = "hardened tortoise", beast = true,  pats = { "turtle", "tortoise", "sparkleshell", "snapjaw" } },
    { needle = "tortoise shell",    beast = true,  pats = { "turtle", "tortoise", "sparkleshell", "snapjaw" } },
    { needle = "giant egg",         beast = true,  pats = { "roc", "fire roc", "searing roc", "owlbeast", "moonkin", "wildkin", "windroc", "buzzard", "vulture" } },
    { needle = "uovo gigante",      beast = true,  pats = { "roc", "fire roc", "searing roc", "owlbeast", "moonkin", "wildkin", "windroc", "buzzard", "vulture" } },
    { needle = "zesty clam",        beast = false, pats = { "murloc", "naga", "makrura", "crawler", "torn fin", "bluegill", "saltscale" } },
    { needle = "clam meat",         beast = false, pats = { "murloc", "naga", "makrura", "crawler", "torn fin", "bluegill", "saltscale" } },
    { needle = "singing crystal",   beast = true,  pats = { "basilisk", "basilisco", "crystalhide", "ironjaw" } },
    { needle = "singing blue",      beast = true,  pats = { "basilisk", "basilisco", "crystalhide", "ironjaw" } },
    { needle = "elixir of agony",   beast = false, pats = { "dun garok", "hillsbrad", "gray bear", "moss stalker", "torn fin", "murloc" } },
    { needle = "elixir of suffering", beast = false, pats = { "gray bear", "moss stalker", "creeper", "torn fin", "murloc" } },
    { needle = "sack of oats",      beast = false, pats = { "harvest" } },
    { needle = "sack of barley",    beast = false, pats = { "harvest" } },
    { needle = "bundle of hops",    beast = false, pats = { "harvest" } },
    { needle = "okra",              beast = false, pats = { "harvest" } },
    { needle = "water pouch",       beast = false, pats = { "wastewander" } },
}

local LOOT_DROP_NOUNS = {
    ["meat"] = true, ["carne"] = true,
    ["fur"] = true, ["pelliccia"] = true,
    ["pelt"] = true, ["pelle"] = true, ["pelts"] = true, ["pelli"] = true,
    ["hide"] = true, ["hides"] = true, ["cuoio"] = true,
    ["bone"] = true, ["bones"] = true, ["osso"] = true, ["ossa"] = true,
    ["tooth"] = true, ["teeth"] = true, ["dente"] = true, ["denti"] = true,
    ["fang"] = true, ["fangs"] = true, ["zanna"] = true, ["zanne"] = true,
    ["tusk"] = true, ["tusks"] = true,
    ["scale"] = true, ["scales"] = true, ["scaglia"] = true, ["scaglie"] = true,
    ["tail"] = true, ["tails"] = true, ["coda"] = true, ["code"] = true,
    ["wing"] = true, ["wings"] = true, ["ala"] = true, ["ali"] = true,
    ["horn"] = true, ["horns"] = true, ["corno"] = true, ["corna"] = true,
    ["blood"] = true, ["sangue"] = true,
    ["ichor"] = true, ["icore"] = true,
    ["venom"] = true, ["veleno"] = true,
    ["sac"] = true, ["sacs"] = true, ["sacca"] = true, ["sacche"] = true,
    ["eye"] = true, ["eyes"] = true, ["occhio"] = true, ["occhi"] = true,
    ["heart"] = true, ["hearts"] = true, ["cuore"] = true, ["cuori"] = true,
    ["liver"] = true, ["livers"] = true, ["fegato"] = true, ["fegati"] = true,
    ["snout"] = true, ["snouts"] = true, ["grugno"] = true, ["muso"] = true,
    ["gizzard"] = true, ["gizzards"] = true, ["ventriglio"] = true,
    ["rib"] = true, ["ribs"] = true, ["costina"] = true, ["costine"] = true,
    ["flank"] = true, ["flanks"] = true, ["cosciotto"] = true,
    ["claw"] = true, ["claws"] = true, ["artiglio"] = true, ["artigli"] = true,
    ["fin"] = true, ["fins"] = true, ["pinna"] = true, ["pinne"] = true,
    ["shell"] = true, ["shells"] = true, ["guscio"] = true, ["carapace"] = true,
    ["stinger"] = true, ["stingers"] = true, ["pungiglione"] = true,
    ["gland"] = true, ["glands"] = true, ["ghiandola"] = true,
    ["feather"] = true, ["feathers"] = true, ["piuma"] = true, ["piume"] = true,
    ["hoof"] = true, ["hooves"] = true, ["zoccolo"] = true, ["zoccoli"] = true,
    ["beak"] = true, ["beaks"] = true, ["becco"] = true,
    ["talon"] = true, ["talons"] = true,
    ["silk"] = true, ["seta"] = true,
    ["egg"] = true, ["eggs"] = true, ["uovo"] = true, ["uova"] = true,
    ["brain"] = true, ["brains"] = true, ["cervello"] = true,
    ["tongue"] = true, ["tongues"] = true, ["lingua"] = true,
    ["ear"] = true, ["ears"] = true, ["orecchio"] = true, ["orecchie"] = true,
    ["scalp"] = true, ["scalps"] = true, ["scalpo"] = true,
    ["skull"] = true, ["skulls"] = true, ["teschio"] = true,
    ["head"] = true, ["testa"] = true,
    ["bandana"] = true, ["bandanas"] = true,
    ["pouch"] = true, ["pouches"] = true, ["sacco"] = true,
    ["insignia"] = true, ["badge"] = true, ["badges"] = true, ["distintivo"] = true,
    ["medallion"] = true, ["medaglione"] = true, ["pendant"] = true, ["ciondolo"] = true,
    ["beads"] = true, ["mojo"] = true, ["essence"] = true, ["essenza"] = true,
    ["scraps"] = true, ["brandelli"] = true, ["sample"] = true, ["campione"] = true,
}

local LOOT_NOISE_WORDS = {
    ["light"] = true, ["chiaro"] = true,
    ["dark"] = true, ["scuro"] = true,
    ["large"] = true, ["grande"] = true,
    ["small"] = true, ["piccolo"] = true,
    ["fresh"] = true, ["fresco"] = true,
    ["piece"] = true, ["pezzo"] = true,
    ["chunk"] = true, ["chunks"] = true,
    ["crisp"] = true, ["croccante"] = true,
    ["tough"] = true, ["duro"] = true,
    ["tender"] = true, ["tenero"] = true,
    ["succulent"] = true, ["stringy"] = true, ["lean"] = true, ["mystery"] = true,
    ["raw"] = true, ["crudo"] = true, ["aged"] = true, ["giant"] = true, ["great"] = true,
    ["red"] = true, ["rosso"] = true, ["rossa"] = true,
    ["black"] = true, ["nero"] = true, ["nera"] = true,
    ["white"] = true, ["bianco"] = true, ["bianca"] = true,
    ["green"] = true, ["verde"] = true,
    ["blue"] = true, ["blu"] = true,
    ["golden"] = true, ["dorato"] = true,
    ["of"] = true, ["the"] = true, ["and"] = true, ["for"] = true, ["from"] = true, ["with"] = true,
    ["in"] = true, ["to"] = true, ["a"] = true, ["an"] = true, ["on"] = true,
    ["di"] = true, ["del"] = true, ["della"] = true, ["dei"] = true, ["degli"] = true, ["da"] = true,
    ["su"] = true, ["per"] = true,
    ["collected"] = true, ["gather"] = true, ["gathered"] = true, ["obtained"] = true, ["found"] = true, ["dropped"] = true,
    ["raccolto"] = true, ["raccolti"] = true, ["raccolta"] = true, ["raccolte"] = true,
    ["ottenuto"] = true, ["ottenuti"] = true, ["ottenuta"] = true, ["ottenute"] = true,
    ["trovato"] = true, ["trovati"] = true, ["trovata"] = true, ["trovate"] = true,
    ["slain"] = true, ["killed"] = true, ["ucciso"] = true, ["uccisi"] = true, ["uccisa"] = true, ["uccise"] = true,
}

local function MobMatchesPattern(mobName, pattern)
    if not mobName or not pattern or pattern == "" then return false end
    local escaped = pattern:gsub("([%%%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    if mobName:find("%f[%a]" .. escaped .. "%f[%A]") then
        return true
    end
    if mobName:find("%f[%a]" .. escaped .. "s%f[%A]") then
        return true
    end
    return false
end

local function IsHumanoidType(t)
    if not t then return false end
    return t:find("human") or t:find("uman") or t:find("mensch")
end

local function IsBeastType(t)
    if not t then return false end
    return t:find("beast") or t:find("best") or t:find("wildtier") or t:find("bête")
end

local function IsElementalType(t)
    if not t then return false end
    return t:find("element")
end

local function IsNonLootCreatureType(t)
    if not t then return false end
    return t:find("critter") or t:find("creatura") or t:find("mechanical") or t:find("meccanico") or t:find("totem")
end

local function SafeLowerCreatureType(unit)
    if not (unit and UnitCreatureType) then return nil end
    local okT, ct = pcall(UnitCreatureType, unit)
    if not okT or type(ct) ~= "string" then return nil end
    if issecretvalue and issecretvalue(ct) then return nil end
    return string.lower(ct)
end

local function SingularLootToken(w)
    if not w or #w <= 3 then return w end
    if #w > 4 and w:sub(-3) == "ies" then return w:sub(1, -4) .. "y" end
    if #w > 4 and w:sub(-2) == "es" then return w:sub(1, -3) end
    if #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" then return w:sub(1, -2) end
    if #w > 3 and w:sub(-1) == "i" then return w:sub(1, -2) .. "o" end
    return w
end

function FP:ExtractQuestLootHints(qObj, qDesc)
    local combined = ((type(qObj) == "string" and not (issecretvalue and issecretvalue(qObj))) and qObj or "")
        .. " "
        .. ((type(qDesc) == "string" and not (issecretvalue and issecretvalue(qDesc))) and qDesc or "")
    local clean = string.lower(combined):gsub("[%p%c]", " ")
    if clean:gsub("%s+", "") == "" then return nil end

    local seen = {}
    local hints = {}
    local function AddHint(tok, isBeast)
        if tok and tok ~= "" and not seen[tok] then
            seen[tok] = true
            hints[#hints + 1] = { key = tok, beast = isBeast and true or false }
        end
    end

    for _, entry in ipairs(QUEST_DROP_KEYWORD_MAP) do
        if clean:find(entry.needle, 1, true) then
            for _, p in ipairs(entry.pats) do
                AddHint(p, entry.beast)
            end
        end
    end

    for w in clean:gmatch("%S+") do
        local s = SingularLootToken(w)
        if ANIMAL_KEYWORDS[w] or ANIMAL_KEYWORDS[s] then
            AddHint(w, true)
        elseif FACTION_KEYWORDS[w] or FACTION_KEYWORDS[s] then
            AddHint(w, false)
        end
    end

    return (#hints > 0) and hints or nil
end

local function MatchPatternsForKeyword(lowerMobName, lowerType, pats, isBeast, keyWord)
    if isBeast and lowerType and (IsHumanoidType(lowerType) or IsElementalType(lowerType)) then
        return false
    end
    local isTurtleKeyword = (keyWord == "turtle" or keyWord == "tartaruga" or keyWord == "tortoise")
    if isTurtleKeyword and (lowerMobName:find("crocolisk") or lowerMobName:find("coccodrillo")) then
        return false
    end
    for _, p in ipairs(pats) do
        if MobMatchesPattern(lowerMobName, p) then
            return true
        end
    end
    return false
end

function FP:MatchesQuestLootMob(unit, lowerMobName, cleanObjText, questHints)
    if type(lowerMobName) ~= "string" or lowerMobName == "" or type(cleanObjText) ~= "string" or cleanObjText == "" then
        return false
    end
    if (issecretvalue and (issecretvalue(lowerMobName) or issecretvalue(cleanObjText))) then
        return false
    end

    local lowerType = SafeLowerCreatureType(unit)
    if IsNonLootCreatureType(lowerType) then
        return false
    end

    local cleanText = string.lower(cleanObjText)
    cleanText = cleanText:gsub("^%d+%s*/%s*%d+%s*", "")
    cleanText = cleanText:gsub("^%d+%s+of%s+%d+%s*", "")
    cleanText = cleanText:gsub("%s*:%s*%d+%s*/%s*%d+%s*$", "")
    cleanText = cleanText:gsub("%s*%d+%s*/%s*%d+%s*$", "")
    cleanText = cleanText:gsub("%s*%(.-%)%s*$", "")
    cleanText = cleanText:gsub("[%p%c]", " ")

    local hasDropNoun = false
    local subjectWords = {}
    for w in cleanText:gmatch("%S+") do
        if LOOT_DROP_NOUNS[w] then
            hasDropNoun = true
        elseif not LOOT_NOISE_WORDS[w] then
            subjectWords[#subjectWords + 1] = w
        end
    end

    -- 1. Known Classic/TBC quest-drop phrase patterns (e.g. "Helcular's Rod", "Salt Flat Venom")
    for _, entry in ipairs(QUEST_DROP_KEYWORD_MAP) do
        if cleanText:find(entry.needle, 1, true) then
            if MatchPatternsForKeyword(lowerMobName, lowerType, entry.pats, entry.beast, entry.needle) then
                return true
            end
        end
    end

    -- 2. Creature / animal / faction keyword match (e.g. "Turtle Meat" -> "Snapjaw", "Yeti Fur" -> "Hillsbrad Yeti")
    for _, w in ipairs(subjectWords) do
        local s = SingularLootToken(w)
        local animalPats = ANIMAL_KEYWORDS[w] or ANIMAL_KEYWORDS[s]
        if animalPats and MatchPatternsForKeyword(lowerMobName, lowerType, animalPats, true, s) then
            return true
        end
        local factionPats = FACTION_KEYWORDS[w] or FACTION_KEYWORDS[s]
        if factionPats and MatchPatternsForKeyword(lowerMobName, lowerType, factionPats, false, s) then
            return true
        end
    end

    -- 3. Subject word match when an explicit loot noun is present (e.g. "Bloodscalp Tusk", "Red Defias Bandana")
    if hasDropNoun and #subjectWords >= 1 then
        local allMatched = true
        for _, sw in ipairs(subjectWords) do
            if not (MobMatchesPattern(lowerMobName, sw) or MobMatchesPattern(lowerMobName, SingularLootToken(sw))) then
                allMatched = false
                break
            end
        end
        if allMatched then
            return true
        end
    end

    -- 4. Quest Log description/summary hints (e.g. "from the scorpids in Shimmering Flats")
    if type(questHints) == "table" then
        for _, hint in ipairs(questHints) do
            local key = hint.key
            local s = SingularLootToken(key)
            local pats = ANIMAL_KEYWORDS[key] or ANIMAL_KEYWORDS[s] or FACTION_KEYWORDS[key] or FACTION_KEYWORDS[s] or { key }
            if MatchPatternsForKeyword(lowerMobName, lowerType, pats, hint.beast, s) then
                return true
            end
        end
    end

    return false
end

function FP:GetUnitTrackedReagent(unit, lowerMobName)
    if not lowerMobName or lowerMobName == "" then return nil end
    local db = NexKitCharDB or NexusKitCharDB
    if not (db and db.trackedReagents) then return nil end

    local creatureType = unit and UnitCreatureType and UnitCreatureType(unit)
    local lowerType = creatureType and string.lower(creatureType) or nil

    for key, rec in pairs(db.trackedReagents) do
        if type(rec) == "table" and (rec.name or rec.itemID) then
            local itemID = rec.itemID
            if not itemID and rec.name then
                local cleanN = rec.name:lower():gsub("^%s*(.-)%s*$", "%1")
                itemID = REAGENT_NAME_TO_ID[cleanN]
            end
            local targetCount = tonumber(rec.target)
            local curBags = itemID and GetItemCountCompat(itemID) or 0

            -- If a target goal was set and already achieved, do not highlight
            local isGoalReached = (targetCount and targetCount > 0 and curBags >= targetCount)
            if not isGoalReached then
                local isCategoryBlocked = false
                local isFeatherItem = (itemID == 17056) or (rec.name and (rec.name:lower():find("feather") or rec.name:lower():find("piuma")))
                local isClothItem = (itemID == 2589 or itemID == 2592 or itemID == 4306 or itemID == 4338 or itemID == 14047 or itemID == 14256)
                    or (rec.name and (rec.name:lower():find("cloth") or rec.name:lower():find("stoffa") or rec.name:lower():find("tessuto")))
                local isAnimalMeatOrPelt = rec.name and (rec.name:lower():find("meat") or rec.name:lower():find("carne") or rec.name:lower():find("pelt") or rec.name:lower():find("pelle") or rec.name:lower():find("hide") or rec.name:lower():find("cuoio"))
                local isElementalItem = (itemID == 7076 or itemID == 7078 or itemID == 7080 or itemID == 7082 or itemID == 12808 or itemID == 12803 or itemID == 12804 or itemID == 12805)

                if isFeatherItem and lowerType then
                    if IsHumanoidType(lowerType) then
                        local isHarpy = lowerMobName:find("harpy", 1, true) or lowerMobName:find("arpia", 1, true)
                        if not isHarpy then
                            isCategoryBlocked = true
                        end
                    elseif not IsBeastType(lowerType) then
                        isCategoryBlocked = true
                    end
                elseif isClothItem and lowerType then
                    if IsBeastType(lowerType) or lowerType:find("critter") or lowerType:find("creatura") or lowerType:find("mechanical") or lowerType:find("meccanico") then
                        isCategoryBlocked = true
                    end
                elseif isAnimalMeatOrPelt and lowerType then
                    if IsHumanoidType(lowerType) or IsElementalType(lowerType) or lowerType:find("mechanical") or lowerType:find("meccanico") then
                        isCategoryBlocked = true
                    end
                elseif isElementalItem and lowerType then
                    if IsBeastType(lowerType) or IsHumanoidType(lowerType) then
                        isCategoryBlocked = true
                    end
                end

                if not isCategoryBlocked then
                    local isMatch = false

                    -- 1. Check explicit itemID pattern list
                    if itemID and REAGENT_MOB_MAP[itemID] then
                        local pats = REAGENT_MOB_MAP[itemID].patterns
                        for _, p in ipairs(pats) do
                            if MobMatchesPattern(lowerMobName, p) then
                                isMatch = true
                                break
                            end
                        end
                    end

                    -- 2. Check dynamic animal/creature keywords from item name
                    -- Strict: only match verified creature keywords in ANIMAL_KEYWORDS
                    if not isMatch and rec.name then
                        local cleanItemName = string.lower(rec.name:gsub("[%p%c]", " "))
                        for word in cleanItemName:gmatch("%S+") do
                            if ANIMAL_KEYWORDS[word] then
                                for _, p in ipairs(ANIMAL_KEYWORDS[word]) do
                                    if MobMatchesPattern(lowerMobName, p) then
                                        isMatch = true
                                        break
                                    end
                                end
                                if isMatch then break end
                            end
                        end
                    end

                    if isMatch then
                        local icon = rec.icon
                        if (not icon or icon == "Interface\\Icons\\INV_Misc_QuestionMark") and itemID then
                            icon = GetItemIconCompat(itemID) or icon
                        end
                        local tagText = (targetCount and targetCount > 0) and string.format("%d/%d", curBags, targetCount) or string.format("%d", curBags)
                        local fullTitle = rec.name .. ((targetCount and targetCount > 0) and string.format(" (%d/%d)", curBags, targetCount) or string.format(" (%d)", curBags))
                        return {
                            key = key,
                            itemID = itemID,
                            name = rec.name,
                            icon = icon or "Interface\\Icons\\INV_Misc_Bag_08",
                            curCount = curBags,
                            targetCount = targetCount,
                            tagText = tagText,
                            fullTitle = fullTitle,
                        }
                    end
                end
            end
        end
    end
    return nil
end
