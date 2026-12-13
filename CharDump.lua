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
  d.version = 14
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
  if sq then refs[sq] = "starts" end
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
  if type(sq) == "number" and sq > 0 then refs[sq] = "starts" end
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
  for q, why in pairs(fromQDB or {}) do
    if why == "starts" or not refs[q] then refs[q] = why end -- "this item starts it" wins
    qdbHas = true
  end
  if next(refs) == nil then return nil end
  local used = (cmHas and qdbHas and "CMaNGOS + QuestieDB") or (cmHas and "CMaNGOS") or "QuestieDB"

  local active, open, closed = {}, {}, {}
  local quests = {}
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
    table.insert(quests, { id = q, label = nameOf(q), status = st, starts = (why == "starts") })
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
  local order = { active = 1, open = 2, done = 3, unavailable = 4 }
  table.sort(quests, function(a, b)
    if order[a.status] ~= order[b.status] then return order[a.status] < order[b.status] end
    return a.label < b.label
  end)
  if #active > 0 then return "keep", "needed for " .. table.concat(active, ", "), used, quests end
  if #open > 0 then return "check", "still used by a quest you haven't done: " .. table.concat(open, ", "), used, quests end
  return "safe", "its quests are finished: " .. table.concat(closed, ", "), used, quests
end

local function myList()
  return CharDumpDeleteList[UnitName("player") or "?"]
end

-- Result of the last scan, used by the window, tooltips and bag icons
local groups = { safe = {}, junk = {}, sell = {}, check = {}, keep = {} }
local verdictById = {} -- [itemId] = { kind = "safe" | "junk" | "sell" | "check" | "keep", why = "...", quests = {...} }
local listInfo         -- { checked, db, lines } once a scan has run
local onListChanged    -- set further down: refreshes the window and bag icons

local function buildDeleteList()
  local qtext = questText()
  local me = CharDumpDB[key()] or {}
  CharDumpDB[key()] = me

  local bagItems = scanContainers(BAGS)
  if #bagItems == 0 then return nil end -- bags not loaded yet; keep the previous list
  local keyItems = scanContainers(KEYRING)
  if bankOpen then
    local b = scanContainers(BANK_BAGS)
    -- An empty result only counts when the bank is readable (it can come back empty while it loads).
    if #b > 0 or (try(numSlots, -1) or 0) > 0 then me.bankScan = b; me.bankTime = date("%Y-%m-%d %H:%M") end
  end

  local items, order = {}, {}
  local function add(list, where)
    for _, e in ipairs(list or {}) do
      local it = items[e.id]
      if not it then
        it = { id = e.id, name = e.name, count = 0, quality = e.quality, where = {}, whereOrder = {}, counts = {} }
        items[e.id] = it
        table.insert(order, it)
      end
      it.count = it.count + (e.count or 1)
      it.counts[where] = (it.counts[where] or 0) + (e.count or 1)
      it.startsQuest = it.startsQuest or e.startsQuest
      it.isQuestItem = it.isQuestItem or e.isQuestItem
      if not it.where[where] then it.where[where] = true; table.insert(it.whereOrder, where) end
    end
  end
  add(bagItems, "bags")
  add(keyItems, "keyring")
  add(me.bankScan, "bank")

  local g = { safe = {}, junk = {}, sell = {}, check = {}, keep = {}, bank = {} }
  local byId = {}
  local function put(kind, it, why)
    local carried, places = 0, {}
    for _, w in ipairs(it.whereOrder) do
      if w ~= "bank" then carried = carried + (it.counts[w] or 0); table.insert(places, w) end
    end
    if carried > 0 then
      table.insert(g[kind], { id = it.id, name = it.name, count = carried, quality = it.quality,
        where = table.concat(places, " + "), why = why, kind = kind })
    end
    if (it.counts.bank or 0) > 0 then
      table.insert(g.bank, { id = it.id, name = it.name, count = it.counts.bank, quality = it.quality,
        where = "bank", why = why, kind = kind })
    end
    byId[it.id] = { kind = kind, why = why, quests = it.quests }
  end
  for _, it in ipairs(order) do
    local verdict, why, used, quests = nil, nil, nil, nil
    if not KEEP[it.id] then verdict, why, used, quests = dbVerdict(it.id) end
    it.quests = quests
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
      put("keep", it, why)
    elseif verdict == "check" then
      put("check", it, why)
    elseif SELL[it.id] then
      put("sell", it, SELL[it.id] == "vendor" and "sell to a vendor" or "sell on the Auction House")
    elseif verdict == "safe" then
      put("safe", it, why)
    elseif it.quality == 0 then
      put("junk", it, "grey item - sell to any vendor")
    elseif SAFE[it.id] then
      put("safe", it, "old quest leftover")
    elseif isQuestClass and not it.startsQuest and (indexState == "ready" or knownToCM) then
      put("safe", it, "quest item that no quest in the database uses")
    elseif it.startsQuest then
      put("check", it, "starts a quest you haven't picked up")
    elseif isQuestClass and not qtext:find(it.name:lower(), 1, true) then
      put("check", it, "quest item, not named in your current quests")
    end
  end

  -- bank list: grouped by verdict, in the same order as the bag sections
  local rank = { safe = 1, junk = 2, sell = 3, check = 4, keep = 5 }
  table.sort(g.bank, function(a, b)
    if rank[a.kind] ~= rank[b.kind] then return rank[a.kind] < rank[b.kind] end
    return a.name < b.name
  end)

  local checked, dbLine
  if me.bankScan then
    checked = "Checked: bags, keyring, bank (bank as of " .. (me.bankTime or "?") .. " - open your bank to refresh)"
  else
    checked = "Checked: bags, keyring. Bank NOT checked yet - open your bank once to include it."
  end
  if indexState == "ready" then
    dbLine = string.format("Also checked against QuestieDB (%d quests, includes WoW Forever quests).", indexCount)
  elseif indexState == "building" then
    dbLine = "QuestieDB is still loading - the list updates in a few seconds."
  elseif indexState == "failed" then
    dbLine = "QuestieDB gave an error - new WoW Forever quests are not checked. Updating Questie may fix it."
  else
    dbLine = "QuestieDB not found - new WoW Forever quests are not checked. Install Questie for those."
  end
  if CM then
    dbLine = "Built-in database: " .. (CM.source or "CMaNGOS Classic-DB") .. " (original Classic quests).\n" .. dbLine
  end

  local lines = {}
  local function section(title, kind)
    if #g[kind] == 0 then return end
    table.insert(lines, title)
    for _, e in ipairs(g[kind]) do
      table.insert(lines, "  - " .. e.name .. (e.count > 1 and (" x" .. e.count) or "") .. "  [" .. e.where .. "]"
        .. (kind ~= "junk" and ("  (" .. e.why .. ")") or ""))
    end
    table.insert(lines, "")
  end
  table.insert(lines, (UnitName("player") or "?") .. " - delete list - " .. date("%Y-%m-%d %H:%M"))
  table.insert(lines, checked)
  for l in dbLine:gmatch("[^\n]+") do table.insert(lines, l) end
  table.insert(lines, "")
  section("SAFE TO DELETE:", "safe")
  section("GREY JUNK (sell to any vendor):", "junk")
  section("SELL, DON'T DELETE:", "sell")
  section("CHECK FIRST:", "check")
  section("KEEP - needed for a quest in your log:", "keep")
  if #g.safe + #g.junk + #g.sell + #g.check == 0 then
    table.insert(lines, "Nothing to clean up in your bags - looking good!")
    table.insert(lines, "")
  end
  if me.bankScan then
    table.insert(lines, "IN YOUR BANK (last checked " .. (me.bankTime or "?") .. "):")
    if #g.bank == 0 then table.insert(lines, "  Nothing to clean up in your bank.") end
    local label = { safe = "Safe to delete", junk = "Grey junk", sell = "Sell", check = "Check first", keep = "Keep" }
    for _, e in ipairs(g.bank) do
      table.insert(lines, "  - [" .. label[e.kind] .. "] " .. e.name .. (e.count > 1 and (" x" .. e.count) or "")
        .. (e.kind ~= "junk" and ("  (" .. e.why .. ")") or ""))
    end
  else
    table.insert(lines, "IN YOUR BANK: not checked yet - open your bank once.")
  end

  local bankTodo = 0
  for _, e in ipairs(g.bank) do if e.kind ~= "keep" then bankTodo = bankTodo + 1 end end
  groups, verdictById = g, byId
  listInfo = { checked = checked, db = dbLine, lines = lines, bankTime = me.bankScan and (me.bankTime or "?") or nil, bankTodo = bankTodo }
  CharDumpDeleteList[UnitName("player") or "?"] = { time = date("%Y-%m-%d %H:%M"),
    safe = #g.safe, junk = #g.junk, sell = #g.sell, check = #g.check, needed = #g.keep, bank = bankTodo,
    db = indexState, lines = lines }
  if onListChanged then pcall(onListChanged) end
  return lines
end

-- ---------------------------------------------------------------------------
-- How each verdict looks (window, tooltips, bag icons)
-- ---------------------------------------------------------------------------
local KIND = {
  safe  = { label = "Safe to delete",           r = 0.40, g = 1.00, b = 0.40, icon = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
  junk  = { label = "Grey junk",                r = 0.62, g = 0.62, b = 0.62, icon = "Interface\\MoneyFrame\\UI-CopperIcon" },
  sell  = { label = "Sell, don't delete",       r = 1.00, g = 0.82, b = 0.00, icon = "Interface\\MoneyFrame\\UI-GoldIcon" },
  check = { label = "Check first",              r = 1.00, g = 0.55, b = 0.20, icon = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
  keep  = { label = "Keep - quest in your log", r = 0.45, g = 0.75, b = 1.00, icon = "Interface\\GossipFrame\\ActiveQuestIcon" },
}
local KIND_ORDER = { "safe", "junk", "sell", "check", "keep" }

local function itemIcon(id)
  local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  local icon = getInstant and select(5, try(getInstant, id))
  return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function vendorPrice(id)
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not getInfo then return 0 end
  local r = { pcall(getInfo, id) } -- not try(): it only passes on 8 values, the price is the 11th
  return (r[1] and r[12]) or 0
end

local function money(copper)
  local fmt = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
  if fmt then
    local ok, text = pcall(fmt, copper)
    if ok and text then return text end
  end
  return string.format("%.2fg", copper / 10000)
end

local function isCollapsed(kind)
  local c = CharDumpSettings.collapsed
  if c and c[kind] ~= nil then return c[kind] end
  return kind == "keep" -- "keep" starts folded: nothing to do there
end

-- Counts per section, for the minimap and bag buttons
local function summaryTooltip(owner, hints)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip:AddLine("CharDump")
  if listInfo then
    for _, kind in ipairs(KIND_ORDER) do
      local k, n = KIND[kind], #groups[kind]
      if n > 0 then GameTooltip:AddDoubleLine("|T" .. k.icon .. ":14|t " .. k.label, n, k.r, k.g, k.b, 1, 1, 1) end
    end
    if listInfo.bankTime then
      GameTooltip:AddDoubleLine("In your bank (to clean up)", listInfo.bankTodo or 0, 0.8, 0.8, 0.8, 1, 1, 1)
    else
      GameTooltip:AddLine("Bank not checked yet - open your bank once", 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine((CM and "Checked against CMaNGOS" or "Checked")
      .. (indexState == "ready" and (CM and " + QuestieDB" or " against QuestieDB") or ""), 0.6, 0.6, 0.6)
  end
  if hints then
    GameTooltip:AddLine(" ")
    for _, h in ipairs(hints) do GameTooltip:AddLine(h, 0.8, 0.8, 0.8) end
  end
  GameTooltip:Show()
end

-- ---------------------------------------------------------------------------
-- Item tooltips: one CharDump line on any item you own (bags, bank, links)
-- ---------------------------------------------------------------------------
local function addTooltipInfo(tt, itemId)
  local v = itemId and verdictById[itemId]
  if not v then return end
  local k = KIND[v.kind]
  tt:AddLine("|T" .. k.icon .. ":14|t CharDump: " .. k.label, k.r, k.g, k.b)
  if v.kind ~= "junk" and v.why then tt:AddLine(v.why, 0.75, 0.75, 0.75, true) end
end

do
  local hooked = false
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    hooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tt, data)
      if tt == GameTooltip or tt == ItemRefTooltip then pcall(addTooltipInfo, tt, data and data.id) end
    end)
  end
  if not hooked then
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
      pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self)
        local _, link = self:GetItem()
        pcall(addTooltipInfo, self, link and tonumber(link:match("item:(%d+)")))
      end)
    end
  end
end

-- ---------------------------------------------------------------------------
-- Sell grey junk at a vendor (12 per click: the buyback tab holds 12)
-- ---------------------------------------------------------------------------
local merchantOpen = false

local function sellJunk()
  if not merchantOpen then print("|cff00ff00CharDump:|r open a vendor first.") return end
  local use = (C_Container and C_Container.UseContainerItem) or UseContainerItem
  local sold, left, total = 0, 0, 0
  for _, bag in ipairs(BAGS) do
    for slot = 1, (try(numSlots, bag) or 0) do
      local info = C_Container and C_Container.GetContainerItemInfo and try(C_Container.GetContainerItemInfo, bag, slot)
      local v = info and info.itemID and verdictById[info.itemID]
      if v and v.kind == "junk" and info.quality == 0 and not info.hasNoValue and not info.isLocked then
        if sold < 12 then
          if pcall(use, bag, slot) then
            sold = sold + 1
            total = total + vendorPrice(info.itemID) * (info.stackCount or 1)
          end
        else
          left = left + 1
        end
      end
    end
  end
  if sold == 0 then
    print("|cff00ff00CharDump:|r no grey junk to sell.")
  else
    print(string.format("|cff00ff00CharDump:|r sold %d grey item%s for %s.%s", sold, sold == 1 and "" or "s", money(total),
      left > 0 and (" " .. left .. " left - click Sell junk again.") or ""))
  end
end


-- ---------------------------------------------------------------------------
-- Right-click an item in the window: the quests it is connected to
-- ---------------------------------------------------------------------------
local STATUS_TEXT = {
  active      = "|cff73bfffin your quest log|r",
  open        = "|cffff8c33not done yet|r",
  done        = "|cff66ff66done|r",
  unavailable = "|cff999999not for your race or class|r",
}

local areaToUiMap -- [areaId] = uiMapId, from QuestieDB's zone tables
local function uiMapFor(areaId)
  if areaToUiMap == nil then
    areaToUiMap = false
    local lib = getQDB()
    local zdb = lib and lib.Support and lib.Support.Get and try(lib.Support.Get, "ZoneDB")
    local src = zdb and zdb.private and zdb.private.areaIdToUiMapId
    if type(src) == "string" and loadstring then
      local fn = loadstring(src)
      local ok, t = pcall(fn or error)
      if ok and type(t) == "table" then areaToUiMap = t end
    elseif type(src) == "table" then
      areaToUiMap = src
    end
  end
  return areaToUiMap and areaToUiMap[areaId] or nil
end

local function zoneName(areaId, uiMapId)
  local info = uiMapId and C_Map and C_Map.GetMapInfo and try(C_Map.GetMapInfo, uiMapId)
  if info and info.name then return info.name end
  local area = C_Map and C_Map.GetAreaInfo and try(C_Map.GetAreaInfo, areaId)
  return area or ("zone " .. tostring(areaId))
end

-- Where a quest starts, from QuestieDB: { who, areaId, uiMapId, zone, x, y } or nil
local function questStart(q)
  local lib = indexState == "ready" and getQDB()
  if not lib then return nil end
  local sb = try(lib.Quest.startedBy, q)
  if type(sb) ~= "table" then return nil end
  local function first(entity, ids)
    for _, id in ipairs(ids or {}) do
      local who = try(lib[entity].name, id)
      local spawns = try(lib[entity].spawns, id)
      for areaId, coords in pairs(spawns or {}) do
        local c = coords[1]
        if c then
          local uiMapId = uiMapFor(areaId)
          return { who = who or ("#" .. id), areaId = areaId, uiMapId = uiMapId, zone = zoneName(areaId, uiMapId),
            x = c[1], y = c[2], inside = (c[1] or 0) < 0 }
        end
      end
      if who then return { who = who } end
    end
  end
  local start = first("Npc", sb[1]) or first("Object", sb[2])
  if not start and sb[3] and sb[3][1] then
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    start = { who = (getInfo and try(getInfo, sb[3][1])) or ("item #" .. sb[3][1]), byItem = true }
  end
  return start
end

local function startText(st)
  if not st then return nil end
  if st.byItem then return "Starts from the item " .. st.who end
  if not st.zone then return "Quest giver: " .. st.who end
  if st.inside then return string.format("Quest giver: %s, inside %s", st.who, st.zone) end
  return string.format("Quest giver: %s, %s (%.0f, %.0f)", st.who, st.zone, st.x or 0, st.y or 0)
end

local function blockedHere()
  if InCombatLockdown and InCombatLockdown() then
    print("|cff00ff00CharDump:|r not during combat - try again after the fight.")
    return true
  end
  -- Opening the quest log or map from addon code crashes WoW Forever in controller mode (found by Questie)
  if InputUtil and InputUtil.IsGamepadUIEnabled and try(InputUtil.IsGamepadUIEnabled) then
    print("|cff00ff00CharDump:|r not available in controller mode - open it with your controller.")
    return true
  end
  return false
end

local function openMap(uiMapId)
  if not uiMapId then return end
  if C_Map and C_Map.OpenWorldMap then
    pcall(C_Map.OpenWorldMap, uiMapId)
  elseif WorldMapFrame then
    if not WorldMapFrame:IsShown() then pcall(ShowUIPanel or function(f) f:Show() end, WorldMapFrame) end
    pcall(WorldMapFrame.SetMapID, WorldMapFrame, uiMapId)
  end
end

-- Same steps Questie uses on WoW Forever: select the quest, then let the game open its map.
-- (On Forever the quest log is a panel of the world map; opening its details from addon code
-- breaks the map in combat, so the quest is only selected there.)
local function openInQuestLog(q, label)
  if blockedHere() then return end
  local QL = C_QuestLog or {}
  if QL.SetSelectedQuest then
    pcall(QL.SetSelectedQuest, q)
    local uiMapId = GetQuestUiMapID and try(GetQuestUiMapID, q)
    if (not uiMapId or uiMapId == 0) and QL.GetNextWaypoint then uiMapId = try(QL.GetNextWaypoint, q) end
    if not uiMapId or uiMapId == 0 then uiMapId = C_Map and C_Map.GetBestMapForUnit and try(C_Map.GetBestMapForUnit, "player") end
    openMap(uiMapId)
    C_Timer.After(0.3, function()
      -- On Forever the quest log is a side panel of the map; it is hidden on a full-screen map or when
      -- you closed it. Opening it from addon code breaks the map in combat, so ask instead: L shows it.
      if QuestMapFrame and WorldMapFrame and WorldMapFrame:IsShown() and not QuestMapFrame:IsShown() then
        print("|cff00ff00CharDump:|r " .. (label or "The quest") .. " is selected in your quest log - press |cffffff00L|r to see it next to the map.")
      end
    end)
  elseif QuestLogFrame and GetQuestLogIndexByID and QuestLog_SetSelection then
    local index = try(GetQuestLogIndexByID, q)
    if index and index > 0 then
      pcall(ShowUIPanel, QuestLogFrame)
      pcall(QuestLog_SetSelection, index)
    end
  end
end

local function showStartOnMap(st)
  if blockedHere() then return end
  openMap(st.uiMapId)
end

local function pinStart(st, title)
  if TomTom and TomTom.AddWaypoint then
    pcall(TomTom.AddWaypoint, TomTom, st.uiMapId, st.x / 100, st.y / 100, { title = title })
    print("|cff00ff00CharDump:|r TomTom arrow set to " .. title .. ".")
  elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(st.uiMapId, st.x / 100, st.y / 100))
    if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    print("|cff00ff00CharDump:|r " .. (ok and "map pin placed at " or "couldn't place a map pin for ") .. title .. ".")
  end
end

local function canPin()
  return (TomTom and TomTom.AddWaypoint) or (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates)
end

-- Put a link into the chat box (ChatFrameUtil on Forever; the old names are deprecated aliases)
local function insertLink(link)
  local CFU = ChatFrameUtil
  local insert = (CFU and CFU.InsertLink) or ChatEdit_InsertLink
  if insert and insert(link) then return end
  local open = (CFU and CFU.OpenChat) or ChatFrame_OpenChat
  if open then open(link) end
end

local function linkQuest(q, label)
  local name = label:gsub(" %(lvl %d+%)$", "")
  local lvl = tonumber(label:match("%(lvl (%d+)%)$")) or 0
  local link = string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", q, lvl, name)
  insertLink(link)
end

local MAX_QUESTS = 15

-- Objectives of a quest in the log, finished ones in green
local function objectivesOf(q)
  local out = {}
  local QL = C_QuestLog or {}
  for _, o in ipairs((QL.GetQuestObjectives and try(QL.GetQuestObjectives, q)) or {}) do
    if o.text and o.text ~= "" then
      table.insert(out, (o.finished and "|cff66ff66" or "|cffffffff") .. o.text .. "|r")
    end
  end
  return out
end

-- Quests with the same name and status (e.g. the city "A Donation of Runecloth" quests) share one line
local function groupQuests(quests)
  local groups, byKey = {}, {}
  for _, q in ipairs(quests or {}) do
    local k = q.label .. "|" .. q.status
    local g = byKey[k]
    if not g then
      g = { label = q.label, status = q.status, quests = {} }
      byKey[k] = g
      table.insert(groups, g)
    end
    g.starts = g.starts or q.starts
    table.insert(g.quests, q)
  end
  return groups
end

local function whereText(st)
  if not st then return nil end
  if st.byItem then return "from the item " .. st.who end
  if not st.zone then return st.who end
  if st.inside then return st.who .. ", inside " .. st.zone end
  return string.format("%s, %s (%.0f, %.0f)", st.who, st.zone, st.x or 0, st.y or 0)
end

local function groupLine(g)
  return g.label .. (#g.quests > 1 and (" |cffffffffx" .. #g.quests .. "|r") or "") .. " - " .. STATUS_TEXT[g.status]
    .. (g.starts and " |cff999999(this item starts it)|r" or "")
end

-- Plain-text version, used in chat when the game has no context menus
local function printQuests(itemName, v)
  local groups = groupQuests(v.quests)
  print("|cff00ff00CharDump:|r " .. itemName .. (#groups > 0 and " is connected to:" or " - no connected quest found."))
  for i, g in ipairs(groups) do
    if i > MAX_QUESTS then print("  ... and " .. (#groups - MAX_QUESTS) .. " more") break end
    print("  " .. groupLine(g))
    if g.status == "active" then
      for _, line in ipairs(objectivesOf(g.quests[1].id)) do print("      " .. line) end
    elseif g.status == "open" then
      for _, q in ipairs(g.quests) do
        local st = questStart(q.id)
        if st then print("      Quest giver: " .. whereText(st)) end
      end
    end
  end
end

-- The actions for one quest
local function fillActions(m, q, st, whereInLabel)
  if q.status == "active" then
    for _, line in ipairs(objectivesOf(q.id)) do m:CreateTitle(line) end
    m:CreateButton("Show on map (selects it in your quest log)", function() openInQuestLog(q.id, q.label) end)
  elseif q.status == "open" then
    st = st or questStart(q.id)
    if st then
      if not whereInLabel then m:CreateTitle("Quest giver: " .. whereText(st)) end
      if st.uiMapId and not st.inside then
        m:CreateButton("Show on map", function() showStartOnMap(st) end)
        if canPin() then m:CreateButton("Set a waypoint", function() pinStart(st, st.who) end) end
      end
    else
      m:CreateTitle(indexState == "ready" and "|cff999999Quest giver location unknown.|r"
        or "|cff999999Quest giver location needs Questie.|r")
    end
  end
  m:CreateButton("Link quest in chat", function() linkQuest(q.id, q.label) end)
end

local function openQuestMenu(owner, itemId, itemName)
  local v = verdictById[itemId]
  if not v then return end
  if not (MenuUtil and MenuUtil.CreateContextMenu) then printQuests(itemName, v) return end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(itemName)
    local groups = groupQuests(v.quests)
    if #groups == 0 then
      root:CreateTitle("|cff999999No quest in the databases uses this item.|r")
      if v.why then root:CreateTitle("|cff999999" .. v.why .. "|r") end
      return
    end
    for i, g in ipairs(groups) do
      if i > MAX_QUESTS then
        root:CreateTitle(string.format("|cff999999... and %d more|r", #groups - MAX_QUESTS))
        break
      end
      local sub = root:CreateButton(groupLine(g))
      if #g.quests == 1 or g.status ~= "open" then
        -- done or not for you: one line is enough
        fillActions(sub, g.quests[1])
      else
        -- one entry per quest, named after its quest giver
        local list = {}
        for _, q in ipairs(g.quests) do
          local st = questStart(q.id)
          table.insert(list, { q = q, st = st, text = st and whereText(st) or (g.label .. " (#" .. q.id .. ")") })
        end
        table.sort(list, function(a, b) return a.text < b.text end)
        for _, e in ipairs(list) do
          fillActions(sub:CreateButton(e.text), e.q, e.st, e.st ~= nil)
        end
      end
    end
  end)
end

-- ---------------------------------------------------------------------------
-- The cleanup window
-- ---------------------------------------------------------------------------
local listWin
local renderList
local LIST_HINT = "Right-click an item for its quests"

local function makeHeader(parent)
  local h = CreateFrame("Button", nil, parent)
  h:SetHeight(22)
  local bg = h:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(1, 1, 1, 0.07)
  local hl = h:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.08)
  h.toggle = h:CreateTexture(nil, "ARTWORK")
  h.toggle:SetSize(14, 14)
  h.toggle:SetPoint("LEFT", 4, 0)
  h.icon = h:CreateTexture(nil, "ARTWORK")
  h.icon:SetSize(16, 16)
  h.icon:SetPoint("LEFT", h.toggle, "RIGHT", 4, 0)
  h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  h.text:SetPoint("LEFT", h.icon, "RIGHT", 6, 0)
  h.extra = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  h.extra:SetPoint("RIGHT", -6, 0)
  h:SetScript("OnClick", function(self)
    CharDumpSettings.collapsed = CharDumpSettings.collapsed or {}
    CharDumpSettings.collapsed[self.kind] = not isCollapsed(self.kind)
    renderList()
  end)
  return h
end

local function makeRow(parent)
  local r = CreateFrame("Button", nil, parent)
  r:SetHeight(32)
  local hl = r:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.08)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(26, 26)
  r.icon:SetPoint("LEFT", 6, 0)
  r.where = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  r.where:SetPoint("TOPRIGHT", -6, -4)
  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
  r.name:SetPoint("RIGHT", r.where, "LEFT", -6, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r.why = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.why:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 6, 0)
  r.why:SetPoint("RIGHT", -6, 0)
  r.why:SetJustifyH("LEFT")
  r.why:SetWordWrap(false)
  r.why:SetTextColor(0.7, 0.7, 0.7)
  r:SetScript("OnEnter", function(self)
    if not self.id or self.id == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.id) -- the tooltip hook adds the full CharDump reason
    GameTooltip:AddLine("|cffffff00Right-click:|r connected quests  |cffffff00Shift-click:|r link", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r:SetScript("OnClick", function(self, button)
    if not self.id or self.id == 0 then return end
    if button == "RightButton" then
      openQuestMenu(self, self.id, self.itemName or "")
    elseif IsModifiedClick("CHATLINK") then
      local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
      local link = select(2, try(getInfo, self.id))
      if link then insertLink(link) end
    end
  end)
  return r
end

local function hex(k)
  return string.format("|cff%02x%02x%02x", math.floor(k.r * 255 + 0.5), math.floor(k.g * 255 + 0.5), math.floor(k.b * 255 + 0.5))
end

renderList = function()
  local w = listWin
  if not w then return end
  for _, h in ipairs(w.headers) do h:Hide() end
  for _, r in ipairs(w.rows) do r:Hide() end
  local width = w.content:GetWidth()
  local y, nh, nr = 0, 0, 0

  local clean = listInfo and (#groups.safe + #groups.junk + #groups.sell + #groups.check == 0)
  w.empty:SetShown(clean and true or false)
  if clean then y = 30 end

  local function header(key, iconTex, text, r, g, b, extra)
    nh = nh + 1
    local h = w.headers[nh] or makeHeader(w.content)
    w.headers[nh] = h
    h.kind = key
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 0, -y)
    h:SetWidth(width)
    h.toggle:SetTexture(isCollapsed(key) and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
    h.icon:SetTexture(iconTex)
    h.text:SetText(text)
    h.text:SetTextColor(r, g, b)
    h.extra:SetText(extra or "")
    h:Show()
    y = y + 24
  end

  local function row(e, whyText)
    nr = nr + 1
    local r = w.rows[nr] or makeRow(w.content)
    w.rows[nr] = r
    r.id = e.id
    r.itemName = e.name
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetWidth(width)
    r.icon:SetTexture(itemIcon(e.id))
    r.name:SetText(e.name .. (e.count > 1 and ("  |cffffffffx" .. e.count .. "|r") or ""))
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.quality or 1]
    if c then r.name:SetTextColor(c.r, c.g, c.b) else r.name:SetTextColor(1, 1, 1) end
    r.where:SetText(e.where)
    r.why:SetText(whyText or "")
    r:Show()
    y = y + 33
  end

  local function junkWhy(e)
    local p = vendorPrice(e.id) * (e.count or 1)
    return p > 0 and ("vendor price " .. money(p)) or ""
  end

  for _, kind in ipairs(KIND_ORDER) do
    local list = groups[kind]
    if #list > 0 then
      local k = KIND[kind]
      local total = 0
      if kind == "junk" then
        for _, e in ipairs(list) do total = total + vendorPrice(e.id) * (e.count or 1) end
      end
      header(kind, k.icon, string.format("%s (%d)", k.label, #list), k.r, k.g, k.b, total > 0 and money(total) or nil)
      if not isCollapsed(kind) then
        for _, e in ipairs(list) do row(e, kind == "junk" and junkWhy(e) or e.why) end
      end
      y = y + 6
    end
  end

  -- The bank, in its own foldable section
  if listInfo then
    y = y + 6
    local bankText
    if listInfo.bankTime then
      bankText = string.format("In your bank (%d) - checked %s", #groups.bank, listInfo.bankTime:sub(12))
    else
      bankText = "In your bank - open your bank once to check it"
    end
    header("bank", "Interface\\Icons\\INV_Misc_Bag_10", bankText, 0.85, 0.85, 0.85)
    if listInfo.bankTime and not isCollapsed("bank") then
      if #groups.bank == 0 then
        row({ id = 0, name = "Nothing to clean up in your bank", count = 1, quality = 1, where = "" }, "")
        w.rows[nr].icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
      end
      for _, e in ipairs(groups.bank) do
        local k = KIND[e.kind]
        local why = e.kind == "junk" and junkWhy(e) or e.why
        row(e, hex(k) .. k.label .. "|r" .. ((why and why ~= "") and (" - " .. why) or ""))
      end
    end
    y = y + 6
  end
  w.content:SetHeight(math.max(y, 1))

  if listInfo then
    w.status:SetText(listInfo.checked .. "\n" .. listInfo.db)
    w.text = table.concat(listInfo.lines, "\n")
  else
    w.status:SetText("Bags not loaded yet - try again in a moment.")
    w.text = ""
  end
  if w.textView:IsShown() then w.eb:SetText(w.text) end
  w.sellBtn:SetEnabled(merchantOpen and #groups.junk > 0)
end

local function createWindow()
  local w = CreateFrame("Frame", "CharDumpListFrame", UIParent, "BasicFrameTemplateWithInset")
  w:SetSize(440, 500)
  w:SetPoint("CENTER")
  w:SetMovable(true)
  w:SetClampedToScreen(true)
  w:EnableMouse(true)
  w:RegisterForDrag("LeftButton")
  w:SetScript("OnDragStart", w.StartMoving)
  w:SetScript("OnDragStop", w.StopMovingOrSizing)
  w:SetFrameStrata("DIALOG")
  local title = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOP", 0, -5)
  title:SetText("CharDump - bag cleanup")
  w.headers, w.rows = {}, {}

  -- list view
  local sf = CreateFrame("ScrollFrame", "CharDumpListScroll", w, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 10, -30)
  sf:SetPoint("BOTTOMRIGHT", -30, 78)
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(396, 1)
  sf:SetScrollChild(content)
  w.listView, w.content = sf, content
  w.empty = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  w.empty:SetPoint("TOPLEFT", 6, -6)
  w.empty:SetText("|cff66ff66Nothing to clean up - looking good!|r")

  -- text view, for copying
  local tsf = CreateFrame("ScrollFrame", "CharDumpTextScroll", w, "UIPanelScrollFrameTemplate")
  tsf:SetPoint("TOPLEFT", 12, -30)
  tsf:SetPoint("BOTTOMRIGHT", -30, 78)
  local eb = CreateFrame("EditBox", nil, tsf)
  eb:SetMultiLine(true)
  eb:SetFontObject(ChatFontNormal)
  eb:SetWidth(390)
  eb:SetAutoFocus(false)
  eb:SetScript("OnEscapePressed", function() eb:ClearFocus(); w:Hide() end)
  eb:SetScript("OnEditFocusLost", function() eb:HighlightText(0, 0) end)
  eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(w.text or "") end end) -- read-only
  tsf:SetScrollChild(eb)
  tsf:Hide()
  w.textView, w.eb = tsf, eb

  w.status = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  w.status:SetPoint("BOTTOMLEFT", 14, 38)
  w.status:SetPoint("RIGHT", w, "RIGHT", -14, 0)
  w.status:SetJustifyH("LEFT")

  local sell = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
  sell:SetSize(110, 22)
  sell:SetPoint("BOTTOMLEFT", 12, 10)
  sell:SetText("Sell junk")
  if sell.SetMotionScriptsWhileDisabled then sell:SetMotionScriptsWhileDisabled(true) end
  sell:SetScript("OnClick", function() sellJunk() end)
  sell:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Sell grey junk")
    GameTooltip:AddLine(merchantOpen and "Sells up to 12 at a time, so you can still buy any of them back."
      or "Open a vendor window first.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  sell:SetScript("OnLeave", function() GameTooltip:Hide() end)
  w.sellBtn = sell

  local copy = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
  copy:SetSize(110, 22)
  copy:SetPoint("LEFT", sell, "RIGHT", 6, 0)
  copy:SetText("Copy as text")
  w.hint = w:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  w.hint:SetPoint("LEFT", copy, "RIGHT", 8, 0)
  w.hint:SetPoint("RIGHT", w, "RIGHT", -12, 0)
  w.hint:SetJustifyH("LEFT")
  w.hint:SetText(LIST_HINT)
  copy:SetScript("OnClick", function(self)
    if w.textView:IsShown() then
      w.textView:Hide()
      w.listView:Show()
      self:SetText("Copy as text")
      w.hint:SetText(LIST_HINT)
    else
      w.listView:Hide()
      w.textView:Show()
      w.eb:SetText(w.text or "")
      w.eb:SetFocus()
      w.eb:HighlightText()
      self:SetText("Back to list")
      w.hint:SetText("Press Ctrl+C to copy")
    end
  end)

  table.insert(UISpecialFrames, "CharDumpListFrame")
  listWin = w
end

local function showList()
  if listWin and listWin:IsShown() then listWin:Hide() return end
  pcall(buildDeleteList)
  local ok, err = pcall(function()
    if not listWin then createWindow() end
    renderList()
    listWin:Show()
  end)
  if not ok then
    print("|cffff0000CharDump window error:|r " .. tostring(err))
    for _, l in ipairs((listInfo and listInfo.lines) or (myList() and myList().lines) or {}) do print(l) end
  end
end

-- ---------------------------------------------------------------------------
-- Baganator: icons on bag items and a CharDump button in the backpack footer
-- ---------------------------------------------------------------------------
local baganatorButton
local lastSignature

if Baganator and Baganator.API then
  if Baganator.API.RegisterCornerWidget then
    pcall(Baganator.API.RegisterCornerWidget, "CharDump: delete / sell / check", "chardump",
      function(tex, details)
        local v = details and details.itemID and verdictById[details.itemID]
        if not v or v.kind == "junk" then return false end -- Baganator already marks grey junk
        tex:SetTexture(KIND[v.kind].icon)
        return true
      end,
      function(itemButton)
        local tex = itemButton:CreateTexture(nil, "OVERLAY", nil, 7)
        tex:SetSize(14, 14)
        return tex
      end,
      { corner = "top_left", priority = 1 })
  end
  if Baganator.API.RegisterRegion then
    pcall(function()
      local b = CreateFrame("Button", "CharDumpBaganatorButton", UIParent, "BaganatorTooltipIconButtonTemplate")
      b.Icon = b:CreateTexture(nil, "ARTWORK")
      b.Icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
      b.Icon:SetSize(16, 16)
      b.Icon:SetPoint("CENTER")
      b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
      b.count:SetPoint("BOTTOMRIGHT", -2, 2)
      if Baganator.Skins and Baganator.Skins.AddFrame then pcall(Baganator.Skins.AddFrame, "IconButton", b) end
      b:SetScript("OnClick", function() showList() end)
      b:SetScript("OnEnter", function(self) summaryTooltip(self, { "|cffffff00Click:|r show/hide the cleanup list" }) end)
      b:SetScript("OnLeave", function() GameTooltip:Hide() end)
      Baganator.API.RegisterRegion("CharDump", "chardump", "backpack", "bottom_left", b)
      baganatorButton = b
    end)
  end
end

-- ---------------------------------------------------------------------------
-- Default Blizzard bags (when Baganator is not installed): same corner icons
-- ---------------------------------------------------------------------------
local useBlizzardBags = not (Baganator and Baganator.API)

local function paintButton(btn, bag)
  local info = bag and C_Container and C_Container.GetContainerItemInfo and try(C_Container.GetContainerItemInfo, bag, btn:GetID())
  local v = info and info.itemID and verdictById[info.itemID]
  local tex = btn.CharDumpIcon
  if v then
    if not tex then
      tex = btn:CreateTexture(nil, "OVERLAY", nil, 7)
      tex:SetSize(14, 14)
      tex:SetPoint("TOPLEFT", 2, -2)
      btn.CharDumpIcon = tex
    end
    tex:SetTexture(KIND[v.kind].icon)
    tex:Show()
  elseif tex then
    tex:Hide()
  end
end

-- Newer bag frames (one combined bag or one per bag) list their buttons;
-- older ones name them "ContainerFrameNItemM".
local function updateBlizzardBag(frame)
  if not frame then return end
  if frame.EnumerateValidItems or frame.Items then
    local function one(btn)
      paintButton(btn, btn.GetBagID and btn:GetBagID() or btn:GetParent():GetID())
    end
    if frame.EnumerateValidItems then
      for _, btn in frame:EnumerateValidItems() do one(btn) end
    else
      for _, btn in ipairs(frame.Items) do if btn:IsShown() then one(btn) end end
    end
  elseif frame.GetName and frame:GetName() then
    local name, bag = frame:GetName(), frame:GetID()
    for i = 1, (frame.size or 0) do
      local btn = _G[name .. "Item" .. i]
      if btn then paintButton(btn, bag) end
    end
  end
end

local function blizzardBagFrames()
  local frames = { ContainerFrameCombinedBags }
  local i = 1
  while _G["ContainerFrame" .. i] do
    frames[#frames + 1] = _G["ContainerFrame" .. i]
    i = i + 1
  end
  return frames
end

local function updateAllBlizzardBags()
  for _, frame in ipairs(blizzardBagFrames()) do
    if frame:IsShown() then pcall(updateBlizzardBag, frame) end
  end
end

if useBlizzardBags then
  local hooked = false
  for _, frame in ipairs(blizzardBagFrames()) do
    if frame.UpdateItems then
      hooksecurefunc(frame, "UpdateItems", function(self) pcall(updateBlizzardBag, self) end)
      hooked = true
    end
  end
  if not hooked and type(ContainerFrame_Update) == "function" then
    hooksecurefunc("ContainerFrame_Update", function(frame) pcall(updateBlizzardBag, frame) end)
  end
end

-- Called after every scan
onListChanged = function()
  if listWin and listWin:IsShown() then pcall(renderList) end
  if useBlizzardBags then updateAllBlizzardBags() end
  if baganatorButton then
    local n = #groups.safe + #groups.junk
    baganatorButton.count:SetText(n > 0 and n or "")
  end
  local parts = {}
  for id, v in pairs(verdictById) do parts[#parts + 1] = id .. v.kind end
  table.sort(parts)
  local sig = table.concat(parts, ",")
  if sig ~= lastSignature then
    lastSignature = sig
    if Baganator and Baganator.API and Baganator.API.RequestItemButtonsRefresh then
      pcall(Baganator.API.RequestItemButtonsRefresh)
    end
  end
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
    print("|cff00ff00CharDump v14:|r saved (" .. #(CharDumpDB[key()].quests or {}) .. " quests). Now type /reload so the file is written to disk.")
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
    summaryTooltip(self, {
      "|cffffff00Left-click:|r show/hide the cleanup list",
      "|cffffff00Right-click:|r save character (then /reload)",
      "|cffffff00Drag:|r move this button",
    })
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
f:RegisterEvent("MERCHANT_SHOW")
f:RegisterEvent("MERCHANT_CLOSED")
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
  elseif event == "MERCHANT_SHOW" or event == "MERCHANT_CLOSED" then
    merchantOpen = (event == "MERCHANT_SHOW")
    if listWin and listWin:IsShown() then pcall(renderList) end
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
