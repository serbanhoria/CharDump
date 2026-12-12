-- CharDump: snapshot of the current character into SavedVariables (CharDumpDB).
CharDumpDB = CharDumpDB or {}

local function try(f, ...)
  local ok, a, b, c, d, e, g, h, i = pcall(f, ...)
  if ok then return a, b, c, d, e, g, h, i end
end

local function itemInfo(link, count)
  if not link then return nil end
  local id = tonumber(link:match("item:(%d+)"))
  local name = link:match("%[(.-)%]")
  return { id = id, name = name, link = link, count = count }
end

local function containerLink(bag, slot)
  if C_Container and C_Container.GetContainerItemLink then
    local link = C_Container.GetContainerItemLink(bag, slot)
    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
    return link, info and info.stackCount
  end
  local _, count = GetContainerItemInfo(bag, slot)
  return GetContainerItemLink(bag, slot), count
end

local function numSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) end
  return GetContainerNumSlots(bag)
end

local function dumpBags(list)
  local out = {}
  for _, bag in ipairs(list) do
    local n = try(numSlots, bag) or 0
    for slot = 1, n do
      local link, count = try(containerLink, bag, slot)
      if link then table.insert(out, itemInfo(link, count)) end
    end
  end
  return out
end

local SLOTS = { "Head","Neck","Shoulder","Shirt","Chest","Waist","Legs","Feet","Wrist","Hands",
  "Finger0","Finger1","Trinket0","Trinket1","Back","MainHand","SecondaryHand","Ranged","Tabard" }

local function key()
  return UnitName("player") or "?"
end

local function snapshot()
  local d = CharDumpDB[key()] or {}
  d.time = date("%Y-%m-%d %H:%M")
  d.version = 10
  d.name = UnitName("player")
  d.realm = GetRealmName()
  d.level = UnitLevel("player")
  d.race = UnitRace("player")
  d.class = UnitClass("player")
  d.faction = UnitFactionGroup("player")
  d.gold = (GetMoney() or 0) / 10000
  d.xp = { cur = UnitXP("player"), max = UnitXPMax("player") }

  -- stats
  local s = { health = UnitHealthMax("player"), mana = UnitPowerMax("player", 0) }
  local names = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }
  for i, n in ipairs(names) do s[n] = select(2, try(UnitStat, "player", i)) end
  s.armor = select(2, try(UnitArmor, "player"))
  s.meleeCrit = try(GetCritChance)
  s.spellCritHoly = try(GetSpellCritChance, 2)
  s.spellPowerHoly = try(GetSpellBonusDamage, 2)
  s.bonusHealing = try(GetSpellBonusHealing)
  s.hitMelee = try(GetHitModifier)
  s.hitSpell = try(GetSpellHitModifier)
  s.dodge = try(GetDodgeChance)
  s.parry = try(GetParryChance)
  s.block = try(GetBlockChance)
  local base, pos, neg = try(UnitAttackPower, "player")
  if base then s.attackPower = base + (pos or 0) + (neg or 0) end
  d.stats = s

  -- equipped gear
  d.gear = {}
  for _, slotName in ipairs(SLOTS) do
    local id = try(GetInventorySlotInfo, slotName .. "Slot")
    if id then d.gear[slotName] = itemInfo(GetInventoryItemLink("player", id)) or "empty" end
  end

  -- bags (backpack 0 + bags 1-4, plus the bag items themselves)
  d.bags = dumpBags({ 0, 1, 2, 3, 4 })

  -- talents
  local t = {}
  local tabs = try(GetNumTalentTabs) or 0
  for tab = 1, tabs do
    local info = { try(GetTalentTabInfo, tab) }
    local tree = { info = info, talents = {} }
    for i = 1, (try(GetNumTalents, tab) or 0) do
      local name, _, tier, col, rank, maxRank = try(GetTalentInfo, tab, i)
      if name and rank and rank > 0 then
        table.insert(tree.talents, string.format("%s %d/%d (row %d)", name, rank, maxRank or 0, tier or 0))
      end
    end
    t[tab] = tree
  end
  d.talents = t

  -- professions / skills
  d.skills = {}
  for i = 1, (try(GetNumSkillLines) or 0) do
    local name, header, _, rank, _, _, maxRank = try(GetSkillLineInfo, i)
    if name and not header then table.insert(d.skills, string.format("%s %d/%d", name, rank or 0, maxRank or 0)) end
  end

  -- newer-style APIs (WoW Forever may use these instead of the classic ones)
  if #d.skills == 0 and GetProfessions then
    local profs = { try(GetProfessions) }
    for _, idx in pairs(profs) do
      if idx then
        local name, _, rank, maxRank = try(GetProfessionInfo, idx)
        if name then table.insert(d.skills, string.format("%s %d/%d", name, rank or 0, maxRank or 0)) end
      end
    end
  end
  if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
    local spec = try(C_SpecializationInfo.GetSpecialization)
    if spec then d.spec = { try(C_SpecializationInfo.GetSpecializationInfo, spec) } end
  elseif GetSpecialization then
    local spec = try(GetSpecialization)
    if spec then d.spec = { try(GetSpecializationInfo, spec) } end
  end
  if C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits then
    local cfg = try(C_ClassTalents.GetActiveConfigID)
    local ci = cfg and try(C_Traits.GetConfigInfo, cfg)
    d.traits = {}
    if ci and ci.treeIDs then
      for _, tree in ipairs(ci.treeIDs) do
        for _, node in ipairs(try(C_Traits.GetTreeNodes, tree) or {}) do
          local n = try(C_Traits.GetNodeInfo, cfg, node)
          if n and (n.currentRank or 0) > 0 then
            local entry = n.activeEntry and n.activeEntry.entryID
            local e = entry and try(C_Traits.GetEntryInfo, cfg, entry)
            local def = e and e.definitionID and try(C_Traits.GetDefinitionInfo, e.definitionID)
            local nm = def and (def.overrideName or (def.spellID and try(GetSpellInfo, def.spellID)))
            if not nm and def and def.spellID and C_Spell and C_Spell.GetSpellName then nm = try(C_Spell.GetSpellName, def.spellID) end
            table.insert(d.traits, string.format("%s %d/%d", tostring(nm or ("node " .. node)), n.currentRank, n.maxRanks or 0))
          end
        end
      end
    end
  end

  -- quest log
  d.quests = {}
  local QL = C_QuestLog
  if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
    local n = try(QL.GetNumQuestLogEntries) or 0
    local zone
    for i = 1, n do
      local info = try(QL.GetInfo, i)
      if info then
        if info.isHeader then zone = info.title
        else
          local q = { id = info.questID, title = info.title, level = info.level, zone = zone }
          if QL.IsComplete then q.complete = try(QL.IsComplete, info.questID) end
          q.objectives = {}
          for _, o in ipairs((QL.GetQuestObjectives and try(QL.GetQuestObjectives, info.questID)) or {}) do
            table.insert(q.objectives, (o.text or "?") .. (o.finished and " (done)" or ""))
          end
          table.insert(d.quests, q)
        end
      end
    end
  elseif GetNumQuestLogEntries then
    local n = try(GetNumQuestLogEntries) or 0
    local zone
    for i = 1, n do
      local title, level, _, isHeader, _, isComplete, _, questID = try(GetQuestLogTitle, i)
      if title then
        if isHeader then zone = title
        else
          local q = { id = questID, title = title, level = level, zone = zone, complete = (isComplete == 1), objectives = {} }
          for o = 1, (try(GetNumQuestLeaderBoards, i) or 0) do
            local text, _, finished = try(GetQuestLogLeaderBoard, o, i)
            if text then table.insert(q.objectives, text .. (finished and " (done)" or "")) end
          end
          table.insert(d.quests, q)
        end
      end
    end
  end

  -- which APIs exist in this client (helps me fix anything still missing)
  d.api = {}
  for _, n in ipairs({ "GetNumTalentTabs", "GetTalentInfo", "GetTalentTabInfo", "GetNumSkillLines", "GetSkillLineInfo",
      "GetProfessions", "GetProfessionInfo", "GetSpecialization", "GetNumSpecializations", "C_ClassTalents",
      "C_Traits", "C_SpecializationInfo", "C_TradeSkillUI", "C_Talent", "C_TalentUI", "GetActiveTalentGroup" }) do
    d.api[n] = type(_G[n])
  end
  for k in pairs(_G) do
    if type(k) == "string" and (k:find("Talent") or k:find("Profession") or k:find("SkillLine")) and type(_G[k]) ~= "nil" then
      if type(_G[k]) == "function" or (type(_G[k]) == "table" and k:sub(1, 2) == "C_") then
        d.api[k] = type(_G[k])
      end
    end
  end

  CharDumpDB[key()] = d
  return d
end

local function dumpBank()
  local d = CharDumpDB[key()] or {}
  local list = { -1 }
  for b = 5, 11 do table.insert(list, b) end
  d.bank = dumpBags(list)
  d.bankTime = date("%Y-%m-%d %H:%M")
  CharDumpDB[key()] = d
end


-- ---------------------------------------------------------------------------
-- Delete list: which bag items are safe to delete / sell / worth checking
-- ---------------------------------------------------------------------------
CharDumpDeleteList = CharDumpDeleteList or {}

-- Leftovers from old low-level quests (checked by hand)
local SAFE = {
  [6996] = true,  -- Jordan's Weapon Notes
  [3248] = true,  -- Translated Letter from The Embalmer
  [3898] = true,  -- Library Scrip
  [4529] = true,  -- Enchanted Agate
  [4649] = true,  -- Bonegrip's Note
  [10773] = true, -- Hakkari Urn
  [4614] = true,  -- Pendant of Myzrael
  [11482] = true, -- Crystal Pylon User's Manual
  [9240] = true,  -- Mallet of Zul'Farrak
}
-- Worth money: sell instead of deleting
local SELL = {
  [16251] = "Auction House",  -- Formula: Enchant Bracer - Superior Stamina
  [264230] = "Auction House", -- Schematic: SAF-T Emergency Ripper: Everlook
  [19280] = "Auction House",  -- Four of Portals
  [19275] = "Auction House",  -- Eight of Elementals
  [12808] = "Auction House",  -- Essence of Undeath
  [276403] = "vendor",        -- Scarlet Bonebreaker
  [227935] = "vendor",        -- Hammer of the Fallen Thane
  [10455] = "vendor",         -- Chained Essence of Eranikus
  [13171] = "vendor",         -- Smokey's Lighter
}
-- Never flag these
local KEEP = {
  [6948] = true, [14644] = true, [12846] = true, [12844] = true, [12840] = true,
  [12841] = true, [11078] = true, [20559] = true, [20560] = true, [211527] = true,
}

local function questText()
  local parts = {}
  local QL = C_QuestLog
  if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
    for i = 1, (try(QL.GetNumQuestLogEntries) or 0) do
      local info = try(QL.GetInfo, i)
      if info and not info.isHeader then
        table.insert(parts, info.title or "")
        for _, o in ipairs((QL.GetQuestObjectives and try(QL.GetQuestObjectives, info.questID)) or {}) do
          table.insert(parts, o.text or "")
        end
      end
    end
  end
  return table.concat(parts, "\n"):lower()
end

local function classOf(id)
  local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not getInstant then return nil end
  return select(6, try(getInstant, id))
end

local bankOpen = false
local BANK_BAGS = { -1, 5, 6, 7, 8, 9, 10, 11 }
local BAGS = { 0, 1, 2, 3, 4 }
local KEYRING = { -2 }

-- Read items from containers into a flat list of { id, name, count, quality, startsQuest, isQuestItem }
local function scanContainers(list)
  local out = {}
  if not (C_Container and C_Container.GetContainerItemInfo) then return out end
  for _, bag in ipairs(list) do
    for slot = 1, (try(numSlots, bag) or 0) do
      local info = try(C_Container.GetContainerItemInfo, bag, slot)
      if info and info.itemID then
        local e = { id = info.itemID, count = info.stackCount or 1, quality = info.quality,
          name = info.hyperlink and info.hyperlink:match("%[(.-)%]") or info.itemName or ("item " .. info.itemID) }
        local qi = C_Container.GetContainerItemQuestInfo and try(C_Container.GetContainerItemQuestInfo, bag, slot)
        if qi then e.startsQuest = (qi.questID and not qi.isActive) or nil; e.isQuestItem = qi.isQuestItem or nil end
        table.insert(out, e)
      end
    end
  end
  return out
end

-- ---------------------------------------------------------------------------
-- QuestieDB: which quests use each item, checked against this character
-- ---------------------------------------------------------------------------
local QDB          -- the library, false when unavailable
local itemQuests = {} -- [itemId] = { [questId] = "objective" | "used" | "given" | "needed" }
local indexState = "none" -- none | building | ready | unavailable | failed
local indexCount = 0

local function getQDB()
  if QDB ~= nil then return QDB or nil end
  local lib
  if type(GetLibQuestieDB) == "function" then
    local ok, l = pcall(GetLibQuestieDB, 6, "CharDump") -- QuestieDB 1.1.12 and newer
    lib = ok and l or nil
  else
    lib = _G.LibQuestieDB -- older QuestieDB
  end
  if type(lib) == "table" and type(lib.Quest) == "table" and type(lib.Item) == "table" then QDB = lib else QDB = false end
  return QDB or nil
end

local function addRef(item, quest, why)
  if type(item) ~= "number" or item == 0 then return end
  local t = itemQuests[item]
  if not t then t = {}; itemQuests[item] = t end
  if not t[quest] then t[quest] = why end
end

local function indexQuest(lib, q)
  local obj = try(lib.Quest.objectives, q)
  if type(obj) == "table" then
    for _, o in ipairs(obj[3] or {}) do addRef(o[1], q, "objective") end
    for _, o in ipairs(obj[6] or {}) do addRef(o[3], q, "used") end
  end
  addRef(try(lib.Quest.sourceItemId, q), q, "given")
  for _, it in ipairs(try(lib.Quest.requiredSourceItems, q) or {}) do addRef(it, q, "needed") end
  for _, eo in ipairs(try(lib.Quest.extraObjectives, q) or {}) do
    for _, ref in ipairs((type(eo) == "table" and eo[5]) or {}) do
      if ref[1] == "item" then addRef(ref[2], q, "used") end
    end
  end
end

local function buildIndex(onDone)
  local lib = getQDB()
  if not lib then indexState = "unavailable"; onDone(); return end
  local ok, ids = pcall(lib.Quest.GetAllIds)
  if not ok or type(ids) ~= "table" then indexState = "failed"; CharDumpSettings.dbError = tostring(ids); onDone(); return end
  indexState = "building"
  itemQuests, indexCount = {}, #ids
  local i = 1
  local function step()
    local ok2, err = pcall(function()
      local stop = math.min(i + 299, #ids)
      for k = i, stop do indexQuest(lib, ids[k]) end
      i = stop + 1
    end)
    if not ok2 then indexState = "failed"; CharDumpSettings.dbError = tostring(err); onDone(); return end
    if i <= #ids then C_Timer.After(0, step) else indexState = "ready"; CharDumpSettings.dbError = nil; onDone() end
  end
  C_Timer.After(0, step)
end

local function hasBit(mask, bitValue)
  return math.floor(mask / bitValue) % 2 == 1 -- arithmetic, masks can exceed 32 bits
end

-- "active" (in your log), "done", "unavailable" (not for your race/class or locked out), "open"
local function questStatus(q)
  local QL = C_QuestLog or {}
  if QL.IsOnQuest and try(QL.IsOnQuest, q) then return "active" end
  if QL.GetLogIndexForQuestID and try(QL.GetLogIndexForQuestID, q) then return "active" end
  if QL.IsQuestFlaggedCompleted and try(QL.IsQuestFlaggedCompleted, q) then return "done" end
  local lib = getQDB()
  local enum = lib and lib.Enum or {}
  local races = try(lib.Quest.requiredRaces, q)
  local raceId = select(3, UnitRace("player"))
  local raceBit = enum.raceMaskById and raceId and enum.raceMaskById[raceId]
  if type(races) == "number" and races > 0 and raceBit and not hasBit(races, raceBit) then return "unavailable" end
  local classes = try(lib.Quest.requiredClasses, q)
  local classBit = enum.classKeys and enum.classKeys[select(2, UnitClass("player")) or ""]
  if type(classes) == "number" and classes > 0 and classBit and not hasBit(classes, classBit) then return "unavailable" end
  for _, x in ipairs(try(lib.Quest.exclusiveTo, q) or {}) do
    if QL.IsQuestFlaggedCompleted and try(QL.IsQuestFlaggedCompleted, x) then return "unavailable" end
  end
  return "open"
end

local function questLabel(q)
  local lib = getQDB()
  local name = lib and try(lib.Quest.name, q) or ("quest " .. q)
  local lvl = lib and try(lib.Quest.questLevel, q)
  return lvl and lvl > 0 and string.format("%s (lvl %d)", name, lvl) or name
end

-- ---------------------------------------------------------------------------
-- Built-in database (CMaNGOS Classic-DB, see CharDumpData.lua)
-- ---------------------------------------------------------------------------
local CM = type(CharDumpData) == "table" and CharDumpData or nil

local function cmRefs(itemId)
  if not CM then return nil end
  local refs = {}
  for _, q in ipairs(CM.itemQuests[itemId] or {}) do refs[q] = "used" end
  local sq = CM.itemStarts[itemId]
  if sq then refs[sq] = refs[sq] or "starts" end
  return refs
end

-- "unavailable" or "open" for a quest the player has neither done nor picked up
local function cmAvailability(q)
  local info = CM and CM.quests[q]
  if not info then return nil end
  if info[6] == 1 then return "unavailable" end -- disabled in Classic-DB
  local raceId = select(3, UnitRace("player"))
  -- Classic masks only know races 1-8; for other races (e.g. Skyborne) skip the race check.
  if info[3] > 0 and raceId and raceId >= 1 and raceId <= 8 and not hasBit(info[3], 2 ^ (raceId - 1)) then return "unavailable" end
  local classId = select(3, UnitClass("player"))
  if info[4] > 0 and classId and classId >= 1 and not hasBit(info[4], 2 ^ (classId - 1)) then return "unavailable" end
  if info[5] > 0 then
    local QL = C_QuestLog or {}
    for _, other in ipairs(CM.exclusiveGroups[info[5]] or {}) do
      if other ~= q and QL.IsQuestFlaggedCompleted and try(QL.IsQuestFlaggedCompleted, other) then return "unavailable" end
    end
  end
  return "open"
end

-- QuestieDB's view of the same thing (only used when the index is ready)
local function qdbRefs(itemId)
  if indexState ~= "ready" then return nil end
  local lib = getQDB()
  local refs = {}
  for q, why in pairs(itemQuests[itemId] or {}) do refs[q] = why end
  local sq = try(lib.Item.startQuest, itemId)
  if type(sq) == "number" and sq > 0 then refs[sq] = refs[sq] or "starts" end
  for _, q in ipairs(try(lib.Item.relatedQuests, itemId) or {}) do refs[q] = refs[q] or "used" end
  return refs
end

local function qdbKnowsQuest(q)
  local lib = indexState == "ready" and getQDB()
  return lib and try(lib.Quest.name, q) ~= nil
end

local function gameStatus(q)
  local QL = C_QuestLog or {}
  if QL.IsOnQuest and try(QL.IsOnQuest, q) then return "active" end
  if QL.GetLogIndexForQuestID and try(QL.GetLogIndexForQuestID, q) then return "active" end
  if QL.IsQuestFlaggedCompleted and try(QL.IsQuestFlaggedCompleted, q) then return "done" end
  return nil
end

local function nameOf(q)
  local lib = indexState == "ready" and getQDB()
  local name = lib and try(lib.Quest.name, q)
  local lvl = lib and try(lib.Quest.questLevel, q)
  local info = CM and CM.quests[q]
  name = name or (info and info[1]) or ("quest " .. q)
  lvl = (lvl and lvl > 0 and lvl) or (info and info[2] > 0 and info[2]) or nil
  return lvl and string.format("%s (lvl %d)", name, lvl) or name
end

-- Combine both databases. Returns nil when neither knows a quest for the item,
-- otherwise verdict "keep" | "check" | "safe", a reason, and which databases were used.
local function dbVerdict(itemId)
  local fromCM, fromQDB = cmRefs(itemId), qdbRefs(itemId)
  local refs, cmHas, qdbHas = {}, false, false
  for q, why in pairs(fromCM or {}) do refs[q] = why; cmHas = true end
  for q, why in pairs(fromQDB or {}) do refs[q] = refs[q] or why; qdbHas = true end
  if next(refs) == nil then return nil end
  local used = (cmHas and qdbHas and "CMaNGOS + QuestieDB") or (cmHas and "CMaNGOS") or "QuestieDB"

  local active, open, closed = {}, {}, {}
  for q, why in pairs(refs) do
    local st = gameStatus(q)
    if not st then
      -- Only "not for you" when every database that knows the quest says so.
      local views = {}
      local cmView = cmAvailability(q)
      if cmView then table.insert(views, cmView) end
      if qdbKnowsQuest(q) then table.insert(views, questStatus(q) == "unavailable" and "unavailable" or "open") end
      st = "open"
      if #views > 0 then
        st = "unavailable"
        for _, v in ipairs(views) do if v ~= "unavailable" then st = "open" end end
      end
    end
    if st == "active" then table.insert(active, nameOf(q))
    elseif st == "open" then table.insert(open, nameOf(q) .. (why == "starts" and ", this item starts it" or ""))
    else table.insert(closed, nameOf(q) .. (st == "done" and " - done" or " - not for you")) end
  end
  local function uniq(list)
    table.sort(list)
    local out, last = {}, nil
    for _, v in ipairs(list) do if v ~= last then table.insert(out, v) end; last = v end
    return out
  end
  active, open, closed = uniq(active), uniq(open), uniq(closed)
  if #active > 0 then return "keep", "needed for " .. table.concat(active, ", "), used end
  if #open > 0 then return "check", "still used by a quest you haven't done: " .. table.concat(open, ", "), used end
  return "safe", "its quests are finished: " .. table.concat(closed, ", "), used
end

local function myList()
  return CharDumpDeleteList[UnitName("player") or "?"]
end

local function buildDeleteList()
  local qtext = questText()
  local me = CharDumpDB[key()] or {}
  CharDumpDB[key()] = me

  local bagItems = scanContainers(BAGS)
  if #bagItems == 0 then return nil end -- bags not loaded yet; keep the previous list
  local keyItems = scanContainers(KEYRING)
  if bankOpen then
    local b = scanContainers(BANK_BAGS)
    if #b > 0 then me.bankScan = b; me.bankTime = date("%Y-%m-%d %H:%M") end
  end

  local items, order = {}, {}
  local function add(list, where)
    for _, e in ipairs(list or {}) do
      local it = items[e.id]
      if not it then
        it = { id = e.id, name = e.name, count = 0, quality = e.quality, where = {}, whereOrder = {} }
        items[e.id] = it
        table.insert(order, it)
      end
      it.count = it.count + (e.count or 1)
      it.startsQuest = it.startsQuest or e.startsQuest
      it.isQuestItem = it.isQuestItem or e.isQuestItem
      if not it.where[where] then it.where[where] = true; table.insert(it.whereOrder, where) end
    end
  end
  add(bagItems, "bags")
  add(keyItems, "keyring")
  add(me.bankScan, "bank")

  local safe, junk, sell, check, needed = {}, {}, {}, {}, {}
  for _, it in ipairs(order) do
    local label = it.name .. (it.count > 1 and (" x" .. it.count) or "") .. "  [" .. table.concat(it.whereOrder, " + ") .. "]"
    local verdict, why, used = nil, nil, nil
    if not KEEP[it.id] then verdict, why, used = dbVerdict(it.id) end
    if why then why = why .. " [" .. used .. "]" end
    local knownToCM = CM and it.id <= (CM.maxItemId or 0)
    local cls = classOf(it.id)
    local isQuestClass = (cls == 12 or it.isQuestItem)
    -- Consumables (0), reagents (5), ammo (6) and trade goods (7) are used by many repeatable
    -- turn-in quests; for them the databases only decide "keep", never "safe" or "check".
    if (cls == 0 or cls == 5 or cls == 6 or cls == 7) and verdict ~= "keep" then verdict, why = nil, nil end
    if KEEP[it.id] then
      -- keep
    elseif verdict == "keep" then
      table.insert(needed, label .. "  (" .. why .. ")")
    elseif verdict == "check" then
      table.insert(check, label .. "  (" .. why .. ")")
    elseif SELL[it.id] then
      table.insert(sell, label .. "  (" .. SELL[it.id] .. ")")
    elseif verdict == "safe" then
      table.insert(safe, label .. "  (" .. why .. ")")
    elseif it.quality == 0 then
      table.insert(junk, label)
    elseif SAFE[it.id] then
      table.insert(safe, label .. "  (old quest leftover)")
    elseif isQuestClass and not it.startsQuest and (indexState == "ready" or knownToCM) then
      table.insert(safe, label .. "  (quest item that no quest in the database uses)")
    elseif it.startsQuest then
      table.insert(check, label .. "  (starts a quest you haven't picked up)")
    elseif isQuestClass and not qtext:find(it.name:lower(), 1, true) then
      table.insert(check, label .. "  (quest item, not named in your current quests)")
    end
  end

  local lines = {}
  local function section(title, list)
    if #list == 0 then return end
    table.insert(lines, title)
    for _, l in ipairs(list) do table.insert(lines, "  - " .. l) end
    table.insert(lines, "")
  end
  table.insert(lines, (UnitName("player") or "?") .. " - delete list - " .. date("%Y-%m-%d %H:%M"))
  if me.bankScan then
    table.insert(lines, "Checked: bags, keyring, bank (bank as of " .. (me.bankTime or "?") .. " - open your bank to refresh)")
  else
    table.insert(lines, "Checked: bags, keyring. Bank NOT checked yet - open your bank once to include it.")
  end
  if CM then
    table.insert(lines, "Built-in database: " .. (CM.source or "CMaNGOS Classic-DB") .. " (original Classic quests).")
  end
  if indexState == "ready" then
    table.insert(lines, string.format("Also checked against QuestieDB (%d quests, includes WoW Forever quests).", indexCount))
  elseif indexState == "building" then
    table.insert(lines, "QuestieDB is still loading - the list updates in a few seconds.")
  elseif indexState == "failed" then
    table.insert(lines, "QuestieDB gave an error - new WoW Forever quests are not checked. Updating Questie may fix it.")
  else
    table.insert(lines, "QuestieDB not found - new WoW Forever quests are not checked. Install Questie for those.")
  end
  table.insert(lines, "")
  section("SAFE TO DELETE:", safe)
  section("GREY JUNK (sell to any vendor):", junk)
  section("SELL, DON'T DELETE:", sell)
  section("CHECK FIRST:", check)
  section("KEEP - needed for a quest in your log:", needed)
  if #safe + #junk + #sell + #check == 0 then table.insert(lines, "Nothing to clean up - looking good!") end

  CharDumpDeleteList[UnitName("player") or "?"] = { time = date("%Y-%m-%d %H:%M"),
    safe = #safe, junk = #junk, sell = #sell, check = #check, needed = #needed, db = indexState, lines = lines }
  return lines
end

local listWin
local function showList()
  if listWin and listWin:IsShown() then listWin:Hide() return end
  local lines = buildDeleteList() or (myList() and myList().lines) or { "Bags not loaded yet - try again." }
  local ok = pcall(function()
    if not listWin then
      listWin = CreateFrame("Frame", "CharDumpListFrame", UIParent, "BasicFrameTemplateWithInset")
      listWin:SetSize(480, 440)
      listWin:SetPoint("CENTER")
      listWin:SetMovable(true)
      listWin:EnableMouse(true)
      listWin:RegisterForDrag("LeftButton")
      listWin:SetScript("OnDragStart", listWin.StartMoving)
      listWin:SetScript("OnDragStop", listWin.StopMovingOrSizing)
      listWin:SetFrameStrata("DIALOG")
      local title = listWin:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      title:SetPoint("TOP", 0, -5)
      title:SetText("CharDump - items you can clean up")
      local sf = CreateFrame("ScrollFrame", nil, listWin, "UIPanelScrollFrameTemplate")
      sf:SetPoint("TOPLEFT", 12, -30)
      sf:SetPoint("BOTTOMRIGHT", -32, 40)
      local sel = CreateFrame("Button", nil, listWin, "UIPanelButtonTemplate")
      sel:SetSize(120, 22)
      sel:SetPoint("BOTTOMLEFT", 12, 10)
      sel:SetText("Select all")
      local hint = listWin:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
      hint:SetPoint("LEFT", sel, "RIGHT", 8, 0)
      hint:SetText("then press Ctrl+C to copy")
      sel:SetScript("OnClick", function() listWin.eb:SetFocus(); listWin.eb:HighlightText() end)
      local eb = CreateFrame("EditBox", nil, sf)
      eb:SetMultiLine(true)
      eb:SetFontObject(ChatFontNormal)
      eb:SetWidth(420)
      eb:SetAutoFocus(false)
      eb:SetScript("OnEscapePressed", function() eb:ClearFocus(); listWin:Hide() end)
      eb:SetScript("OnEditFocusLost", function() eb:HighlightText(0, 0) end)
      eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(listWin.text or "") end end) -- read-only
      sf:SetScrollChild(eb)
      listWin.eb = eb
      table.insert(UISpecialFrames, "CharDumpListFrame")
    end
    listWin.text = table.concat(lines, "\n")
    listWin.eb:SetText(listWin.text)
    listWin:Show()
  end)
  if not ok then for _, l in ipairs(lines) do print(l) end end
end

local pending = false
local function refreshSoon()
  if pending then return end
  pending = true
  C_Timer.After(2, function() pending = false; pcall(buildDeleteList) end)
end


-- ---------------------------------------------------------------------------
-- Minimap button (drag to move, left-click list, right-click save)
-- ---------------------------------------------------------------------------
CharDumpSettings = CharDumpSettings or {}
local mmButton

local function saveCharacter()
  pcall(buildDeleteList)
  local ok, err = pcall(snapshot)
  if ok then
    print("|cff00ff00CharDump v10:|r saved (" .. #(CharDumpDB[key()].quests or {}) .. " quests). Now type /reload so the file is written to disk.")
  else
    print("|cffff0000CharDump error:|r " .. tostring(err))
  end
end

local function placeButton()
  local angle = math.rad(CharDumpSettings.minimapAngle or 215)
  local r = (Minimap:GetWidth() / 2) + 5
  mmButton:ClearAllPoints()
  mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function createMinimapButton()
  if mmButton or not Minimap then return end
  mmButton = CreateFrame("Button", "CharDumpMinimapButton", Minimap)
  mmButton:SetSize(31, 31)
  mmButton:SetFrameStrata("MEDIUM")
  mmButton:SetFrameLevel(8)
  mmButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mmButton:RegisterForDrag("LeftButton")
  mmButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local bg = mmButton:CreateTexture(nil, "BACKGROUND")
  bg:SetSize(20, 20)
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetPoint("TOPLEFT", 7, -5)
  local icon = mmButton:CreateTexture(nil, "ARTWORK")
  icon:SetSize(17, 17)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
  icon:SetPoint("TOPLEFT", 7, -6)
  local border = mmButton:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")

  mmButton:SetScript("OnClick", function(_, button)
    if button == "RightButton" then saveCharacter() else showList() end
  end)
  mmButton:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local sc = Minimap:GetEffectiveScale()
      local atan2 = math.atan2 or math.atan
      CharDumpSettings.minimapAngle = math.deg(atan2(py / sc - my, px / sc - mx))
      placeButton()
    end)
  end)
  mmButton:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  mmButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("CharDump")
    local d = myList()
    if d and d.lines then
      GameTooltip:AddLine(string.format("%d safe to delete, %d grey junk, %d to sell, %d to check",
        d.safe or 0, d.junk or 0, d.sell or 0, d.check or 0), 1, 1, 1)
      GameTooltip:AddLine("Checked against CMaNGOS" .. (d.db == "ready" and " + QuestieDB" or ""), 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffff00Left-click:|r show/hide delete list", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("|cffffff00Right-click:|r save character (then /reload)", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("|cffffff00Drag:|r move this button", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  mmButton:SetScript("OnLeave", function() GameTooltip:Hide() end)

  placeButton()
  if CharDumpSettings.hideMinimap then mmButton:Hide() end
end

-- Addon compartment (the addons menu button next to the minimap)
function CharDump_OnAddonCompartmentClick(_, button)
  if button == "RightButton" then saveCharacter() else showList() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("BANKFRAME_CLOSED")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("QUEST_LOG_UPDATE")
f:SetScript("OnEvent", function(_, event, name)
  if event == "BANKFRAME_OPENED" then
    bankOpen = true
    C_Timer.After(0.5, function()
      pcall(dumpBank)
      if pcall(buildDeleteList) and myList() then
        print("|cff00ff00CharDump:|r bank checked - delete list updated.")
      end
    end)
  elseif event == "BANKFRAME_CLOSED" then
    pcall(buildDeleteList)
    bankOpen = false
  elseif event == "PLAYER_LOGIN" then
    pcall(createMinimapButton)
    C_Timer.After(3, function()
      buildIndex(function()
        if pcall(buildDeleteList) and myList() and myList().lines then
          local d = myList()
          local src = (CM and indexState == "ready" and "CMaNGOS + QuestieDB") or (CM and "CMaNGOS") or (indexState == "ready" and "QuestieDB") or "basic rules"
          print(string.format("|cff00ff00CharDump|r (%s): %d safe to delete, %d grey junk, %d to sell, %d to check. Click the minimap button.",
            src, d.safe or 0, d.junk or 0, d.sell or 0, d.check or 0))
        end
      end)
    end)
  elseif event == "PLAYER_ENTERING_WORLD" then
    C_Timer.After(5, function() pcall(buildDeleteList) end)
  elseif event == "BAG_UPDATE_DELAYED" or event == "QUEST_LOG_UPDATE" then
    refreshSoon()
  elseif name == "CharDump" then
    if type(CharDumpDeleteList) ~= "table" or CharDumpDeleteList.lines then CharDumpDeleteList = {} end -- old single-character format
    for k, v in pairs(CharDumpDB) do
      if type(k) == "string" and k:find(" %- ") then CharDumpDB[k] = nil end -- old-format entries
    end
  end
end)

SLASH_CHARDUMP1 = "/chardump"
SlashCmdList.CHARDUMP = function(msg)
  msg = (msg or ""):lower()
  if msg:match("list") then showList() return end
  if msg:match("minimap") then
    CharDumpSettings.hideMinimap = not CharDumpSettings.hideMinimap
    if mmButton then mmButton:SetShown(not CharDumpSettings.hideMinimap) end
    print("|cff00ff00CharDump:|r minimap button " .. (CharDumpSettings.hideMinimap and "hidden" or "shown") .. ".")
    return
  end
  saveCharacter()
end
