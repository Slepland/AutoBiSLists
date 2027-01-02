-- Auto BiS Lists: values the items in AtlasLoot (and quest rewards) with Pawn Forever's weights
-- and writes the best ones per slot into AtlasLoot's Favourites.
-- Lists made by hand are never touched: it only uses its own (ids starting with "BiSAuto_").
-- License: GPLv3, see LICENSE.txt and CREDITS.txt.

local _, ns = ...

local MODULES = { "AtlasLootClassic_DungeonsAndRaids", "AtlasLootClassic_Crafting", "AtlasLootClassic_Factions",
  "AtlasLootClassic_PvP", "AtlasLootClassic_Collections" }
local COLLECTIONS = { WorldEpics = true, Darkmoon = true, SilithusAbyssal = true, ElementalInvasions = true }
local MAX_LEVEL = 60
local NOTE = "BiS #"
local ICON = "Interface\\AddOns\\AtlasBiSAuto\\Icon"

local GROUPS = {
  { key = "HEAD", slots = { 1 } }, { key = "NECK", slots = { 2 } }, { key = "SHOULDER", slots = { 3 } },
  { key = "CLOAK", slots = { 15 } }, { key = "CHEST", slots = { 5 } }, { key = "WRIST", slots = { 9 } },
  { key = "HAND", slots = { 10 } }, { key = "WAIST", slots = { 6 } }, { key = "LEGS", slots = { 7 } },
  { key = "FEET", slots = { 8 } }, { key = "FINGER", slots = { 11, 12 }, keep = 4 },
  { key = "TRINKET", slots = { 13, 14 }, keep = 4 }, { key = "RANGED", slots = { 18 } },
}
local KEEP = 3
local EQUIP_GROUP = {
  INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER", INVTYPE_CLOAK = "CLOAK",
  INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "CHEST", INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HAND",
  INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET", INVTYPE_FINGER = "FINGER",
  INVTYPE_TRINKET = "TRINKET", INVTYPE_RANGED = "RANGED", INVTYPE_THROWN = "RANGED", INVTYPE_RANGEDRIGHT = "RANGED",
  INVTYPE_RELIC = "RANGED", INVTYPE_WEAPON = "ONEHAND", INVTYPE_WEAPONMAINHAND = "MAINHAND",
  INVTYPE_WEAPONOFFHAND = "OFFWEAPON", INVTYPE_2HWEAPON = "TWOHAND", INVTYPE_SHIELD = "OFFHAND",
  INVTYPE_HOLDABLE = "OFFHAND",
}

local ns_status, ns_done = "", 0
local db, worker
local lastError
local function Say(msg) print("|cff66ccffBiS|r: " .. msg) end

----------------------------------------------------------------

local function MySpecs()
  local _, _, classID = UnitClass("player")
  local out = {}
  for name, scale in pairs(PawnCommon and PawnCommon.Scales or {}) do
    local key = name:match('^"PawnForever":(.+)$')
    if key and scale.ClassID == classID and scale.Values then
      out[#out + 1] = { key = key, scale = name, label = (scale.LocalizedName or BISAUTO_PESI60[key].label):gsub(" Forever$", "") }
    end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end

----------------------------------------------------------------

local function Clean(text)
  return (tostring(text):gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+$", ""))
end

local MAX_SOURCES = 6

-- from: how to get it ({ q = quest id }, { p = profession spell id } or nothing for a plain drop)
-- what only the other faction can get: its reputations, and AtlasLoot entries named after it
local FACTION_IDS = {
  Alliance = { 72, 47, 69, 54, 730, 890, 509, 589, 2586 },
  Horde = { 76, 530, 81, 68, 729, 889, 510, 2587 },
}

local function Enemy()
  return UnitFactionGroup("player") == "Horde" and "Alliance" or "Horde"
end

local function EnemyText(text)
  local enemy = Enemy()
  text = tostring(text)
  return (text:find("(" .. enemy, 1, true) or text:find(enemy .. " Only", 1, true)) ~= nil
end

local enemyIDs, enemyNames = {}, nil

local function EnemyFaction(id)
  if not next(enemyIDs) then
    for _, x in ipairs(FACTION_IDS[Enemy()]) do enemyIDs[x] = true end
  end
  return enemyIDs[id] or false
end

-- true when a tooltip line asks for reputation with a faction of the other side
local function EnemyReputation(text)
  if not enemyNames then
    enemyNames = {}
    for _, id in ipairs(FACTION_IDS[Enemy()]) do
      local data = C_Reputation and C_Reputation.GetFactionDataByID and C_Reputation.GetFactionDataByID(id)
      local name = data and data.name or GetFactionInfoByID and GetFactionInfoByID(id)
      if type(name) == "string" and name ~= "" then enemyNames[#enemyNames + 1] = name end
    end
  end
  for _, name in ipairs(enemyNames) do
    if text:find(name, 1, true) then return true end
  end
  return false
end

local function AddItem(items, id, src, raid, req, from)
  local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(id)
  if not (classID == 2 or classID == 4) or not EQUIP_GROUP[equipLoc] then return end
  local old = items[id]
  if not old then
    old = { src = src, raid = raid, req = req or 0, group = EQUIP_GROUP[equipLoc], from = {} }
    items[id] = old
  elseif (old.raid and not raid) or (old.raid == raid and (req or 0) < old.req) then
    old.src, old.raid, old.req = src, raid, req or 0
  end
  if from and #old.from < MAX_SOURCES then
    for _, f in ipairs(old.from) do
      if f.t == src and f.q == from.q then return end
    end
    from.t, from.raid = src, raid or nil
    old.from[#old.from + 1] = from
  end
end

local function IsRaid(module, content)
  local types = module:GetContentTypes()
  local entry = types and types[content.ContentType or 0]
  return entry ~= nil and (entry[1] == AtlasLoot.Locales["20 Raids"] or entry[1] == AtlasLoot.Locales["40 Raids"]
    or entry[1] == "Forever Raids")
end

local function CollectAtlas(items)
  local ItemDB, Phase, Profession = AtlasLoot.ItemDB, AtlasLoot.Data.ContentPhase, AtlasLoot.Data.Profession
  local enemy = UnitFactionGroup("player") == "Horde" and "alliance" or "horde"
  for _, addon in ipairs(MODULES) do
    AtlasLoot.Loader:LoadModule(addon)
    local module = ItemDB:Get(addon)
    for _, key in ipairs(module and ItemDB:GetModuleList(addon) or {}) do
      local content = module[key]
      if (content.ContentPhase or 0) <= db.phase and (addon ~= "AtlasLootClassic_Collections" or COLLECTIONS[key])
          and not EnemyText(content.name) and not EnemyFaction(content.FactionID) then
        local raid = IsRaid(module, content)
        local okName, place = pcall(content.GetName, content, true)
        for bossID, boss in ipairs(content.items) do
          if (boss.ContentPhase or 0) <= db.phase and not boss.link and not EnemyText(boss.name) then
            local okBoss, bossName = pcall(content.GetNameForItemTable, content, bossID, true)
            local src = Clean(okName and place or key) .. (okBoss and bossName and bossName ~= place and ": " .. Clean(bossName) or "")
            for dif, data in ipairs(module:GetDifficultys()) do
              if boss[dif] and data.uniqueName ~= enemy then
                local ok, list, typ = pcall(ItemDB.GetItemTable, ItemDB, addon, key, bossID, dif)
                local kind = ok and type(typ) == "table" and typ[1]
                if type(list) == "table" and (kind == "Item" or kind == "Profession") then
                  for _, row in pairs(list) do
                    local id = type(row) == "table" and row[2]
                    -- rows can be marked as belonging to one faction
                    local mark = _G["ATLASLOOT_IT_" .. Enemy():upper()]
                    if mark and type(row) == "table" and row[mark] then id = nil end
                    if type(id) == "number" then
                      local spell
                      if kind == "Profession" then spell, id = id, Profession.GetCreatedItemID(id) end
                      if type(id) == "number" and (Phase:GetForItemID(id) or 0) <= db.phase then
                        AddItem(items, id, src, raid, nil, { p = spell })
                      end
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end

local function CollectQuests(items)
  local side = UnitFactionGroup("player") == "Horde" and 1 or 2
  local _, _, classID = UnitClass("player")
  local classBit = 2 ^ (classID - 1)
  for _, q in ipairs(BISAUTO_QUEST) do
    if (AtlasLoot.Data.ContentPhase:GetForItemID(q[1]) or 0) <= db.phase and (q[3] == 3 or q[3] == side) and (q[4] == 0 or q[4] % (classBit * 2) >= classBit) then
      AddItem(items, q[1], "Quest: " .. q[6], q[5] == 1, q[2], { q = q[7] })
    end
  end
end

----------------------------------------------------------------

local function ToPattern(template)
  if type(template) ~= "string" then return end
  local p = template:gsub("%%%d?%$?[sd]", "\001"):gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0"):gsub("\001", ".+")
  return "^" .. p .. "$"
end
local LEVEL_LINE, REPUTATION_LINE = ToPattern(ITEM_MIN_LEVEL), ToPattern(ITEM_REQ_REPUTATION)

local function IsRed(c) return c and c.r > 0.9 and c.g < 0.2 and c.b < 0.2 end

local function Requirements(id)
  local tip = C_TooltipInfo.GetItemByID(id)
  if not tip or not tip.lines then return false, false end
  local now = true
  for i, line in ipairs(tip.lines) do
    if i > 1 and IsRed(line.leftColor) and line.leftText and line.leftText ~= "" then
      local text = line.leftText
      local fine = (LEVEL_LINE and text:match(LEVEL_LINE))
        or (REPUTATION_LINE and text:match(REPUTATION_LINE) and not EnemyReputation(text))
      if not fine then return false, false end
    end
    if IsRed(line.rightColor) and line.rightText and line.rightText ~= "" then now = false end
  end
  return now, true
end

local function Value(item, spec, at60)
  local stats = item.UnenchantedStats or item.Stats
  local scale = PawnCommon.Scales[spec.scale]
  local original = scale.Values
  if at60 then
    local values = {}
    for k, v in pairs(original) do values[k] = v end
    local weights = BISAUTO_PESI60[spec.key].values
    for k in pairs(values) do
      if values[k] > -1000 and not weights[k] then values[k] = nil end
    end
    for k, v in pairs(weights) do values[k] = v end
    scale.Values = values
  end
  local ok, value = pcall(PawnGetItemValue, stats, item.Level, nil, spec.scale, false, true, true)
  local dps = (scale.Values.MeleeDps or 0) * (stats.MeleeDps or 0)
  scale.Values = original
  if not ok then lastError = value end
  return ok and value or 0, dps
end

----------------------------------------------------------------

local function Better(a, b)
  if a.value ~= b.value then return a.value > b.value end
  return a.id < b.id
end

local function Top(list, n, out)
  table.sort(list, Better)
  for i = 1, math.min(n, #list) do
    list[i].rank = i
    out[#out + 1] = list[i]
  end
end

local function CanUseTwoWeapons(at60)
  local _, class = UnitClass("player")
  if CanDualWield and CanDualWield() then return true end
  return at60 and (class == "WARRIOR" or class == "ROGUE" or class == "HUNTER") or false
end

local function Choose(pool, at60)
  local by = {}
  for _, e in ipairs(pool) do
    by[e.group] = by[e.group] or {}
    table.insert(by[e.group], e)
  end
  local picked, main = {}, {}
  for _, g in ipairs(GROUPS) do
    local list = by[g.key] or {}
    Top(list, g.keep or KEEP, picked)
    for i, slot in ipairs(g.slots) do
      if list[i] then main[slot] = list[i].id end
    end
  end
  local hands, offs, two = {}, {}, by.TWOHAND or {}
  for _, k in ipairs({ "ONEHAND", "MAINHAND" }) do
    for _, e in ipairs(by[k] or {}) do hands[#hands + 1] = e end
  end
  for _, e in ipairs(by.OFFHAND or {}) do offs[#offs + 1] = e end
  if CanUseTwoWeapons(at60) then
    for _, k in ipairs({ "ONEHAND", "OFFWEAPON" }) do
      for _, e in ipairs(by[k] or {}) do
        offs[#offs + 1] = { id = e.id, value = e.value - e.dps / 2, dps = e.dps, group = "OFF", src = e.src, req = e.req }
      end
    end
  end
  Top(two, KEEP, picked)
  Top(hands, KEEP, picked)
  table.sort(offs, Better)
  local mainHand, off = hands[1], nil
  for _, e in ipairs(offs) do
    if not mainHand or e.id ~= mainHand.id then off = e break end
  end
  local kept = 0
  for _, e in ipairs(offs) do
    if kept < KEEP and not (mainHand and e.id == mainHand.id) then
      kept = kept + 1
      local dup
      for _, p in ipairs(picked) do dup = dup or p.id == e.id end
      if not dup then
        e.rank = kept
        picked[#picked + 1] = e
      end
    end
  end
  local pair = (mainHand and mainHand.value or 0) + (off and off.value or 0)
  if two[1] and two[1].value >= pair then
    main[16], main[17] = two[1].id, true
  else
    main[16], main[17] = mainHand and mainHand.id, off and off.id
  end
  return picked, main
end

----------------------------------------------------------------

local function WriteList(id, name, picked, main)
  local fav = AtlasLoot.Addons:GetAddon("Favourites")
  local old = fav.db.lists[id] or {}
  local list = { __name = name, __icon = ICON, mainItems = main, notes = {} }
  for k in pairs(old) do
    local note = type(k) == "number" and old.notes and old.notes[k]
    if type(k) == "number" and not (note and note:sub(1, #NOTE) == NOTE) then
      list[k], list.notes[k] = true, note
    end
  end
  for _, e in ipairs(picked) do
    list[e.id] = true
    list.notes[e.id] = NOTE .. e.rank .. " - " .. e.src
  end
  fav.db.lists[id] = list
end

local function ShowLists(ids)
  local fav = AtlasLoot.Addons:GetAddon("Favourites")
  local active = fav.db.activeList
  if type(active[1]) == "string" and not active[1]:match("^BiSAuto_") then
    fav.db.activeSubLists[active[1]] = active[2] == true
  end
  for _, id in ipairs(ids) do fav.db.activeSubLists[id] = false end
  fav.db.activeList = { ids[1], false }
  fav:CleanUpShownLists()
  AtlasLoot.Addons:UpdateStatus("Favourites")
  if AtlasLoot.GUI.frame and AtlasLoot.GUI.frame:IsShown() then AtlasLoot.GUI.ItemFrame:Refresh(true) end
end

----------------------------------------------------------------

local function Status(text, done)
  ns_status, ns_done = text, done or 0
end

local function Pause() coroutine.yield() end

local function Build(spec)
  local level = UnitLevel("player")
  local items = {}
  Status("Reading AtlasLoot...")
  CollectAtlas(items)
  CollectQuests(items)
  for slot = 1, 18 do
    local id = GetInventoryItemID("player", slot)
    if id then
      AddItem(items, id, "already equipped", false)
      if items[id] then items[id].link = GetInventoryItemLink("player", slot) end
    end
  end
  Pause()

  local ids = {}
  for id in pairs(items) do
    if C_Item.DoesItemExistByID(id) then ids[#ids + 1] = id end
  end
  table.sort(ids)

  local start = GetTime()
  local clock = debugprofilestop()
  local pools = { now = {}, pre = {}, raid = {} }
  local found = {}

  local function Score(id, link, minLevel)
    local info = items[id]
    local now, later = Requirements(id)
    local req = math.max(minLevel or 0, info.req)
    if not (later and req <= MAX_LEVEL) then return end
    local ok, item = pcall(PawnGetItemData, info.link or link)
    if not (ok and item and (item.UnenchantedStats or item.Stats)) then return end
    local function Put(pool, at60)
      local value, dps = Value(item, spec, at60)
      if value > 0 then
        pool[#pool + 1] = { id = id, value = value, dps = dps, group = info.group, req = req,
          src = info.src .. (at60 and "" or (" (lvl %d)"):format(req)) }
      end
    end
    if now and req <= level and (not info.raid or level == MAX_LEVEL) then
      Put(pools.now, level == MAX_LEVEL)
      local value, dps = Value(item, spec, level == MAX_LEVEL)
      -- kept between sessions for the upgrade ranking
      if value > 0 and #info.from > 0 then
        found[id] = { v = value, d = dps, g = info.group, r = req, from = info.from }
      end
    end
    if not info.raid then Put(pools.pre, true) end
    Put(pools.raid, true)
  end

  -- The client may drop item data again soon after loading it, so every item is scored as soon as
  -- its data is there, in small batches: asking for thousands at once leaves most unanswered.
  local pending = ids
  local finished = 0
  for pass = 1, 3 do
    if #pending == 0 or GetTime() - start > 600 then break end
    local missed = {}
    for first = 1, #pending, 50 do
      if GetTime() - start > 600 then
        for i = first, #pending do missed[#missed + 1] = pending[i] end
        break
      end
      local batch, warm = {}, {}
      for i = first, math.min(first + 49, #pending) do
        batch[#batch + 1] = pending[i]
        C_Item.RequestLoadItemDataByID(pending[i])
      end
      local progress = GetTime()
      while #batch > 0 and GetTime() - progress < 2 do
        local left = {}
        for _, id in ipairs(batch) do
          local _, link, _, _, minLevel = C_Item.GetItemInfo(id)
          if link and warm[id] then
            Score(id, link, minLevel)
            finished, progress = finished + 1, GetTime()
          else
            -- first sighting: ask for the tooltip now and read it a frame later, when its effects are in
            if link then
              C_TooltipInfo.GetItemByID(id)
              warm[id] = true
            end
            left[#left + 1] = id
          end
          if debugprofilestop() - clock > 8 then
            Status(("Scoring items: %d of %d"):format(finished, #ids), finished / #ids)
            Pause()
            clock = debugprofilestop()
          end
        end
        batch = left
        if #batch > 0 then
          Status(("Scoring items: %d of %d (pass %d)"):format(finished, #ids, pass), finished / #ids)
          Pause()
          clock = debugprofilestop()
        end
      end
      for _, id in ipairs(batch) do missed[#missed + 1] = id end
    end
    pending = missed
  end
  local waiting = #pending

  local base = "BiSAuto_" .. spec.key
  local written = {}
  local function Make(suffix, name, pool, at60)
    if #pool == 0 then return end
    local picked, main = Choose(pool, at60)
    WriteList(base .. suffix, name, picked, main)
    written[#written + 1] = base .. suffix
  end
  if level < MAX_LEVEL then Make("_now", ("BiS now (%d) - %s"):format(level, spec.label), pools.now, false) end
  Make("_pre", "BiS 60 pre-raid - " .. spec.label, pools.pre, true)
  Make("_raid", "BiS 60 with raids - " .. spec.label, pools.raid, true)
  if #written == 0 then error("no item could be scored. " .. tostring(lastError or ""), 0) end
  ShowLists(written)
  db.spec, db.level = spec.key, level
  db.scan = db.scan or {}
  db.scan[spec.key] = { level = level, phase = db.phase, items = found }
  if ns.ScanDone then ns.ScanDone() end
  Status(("Done: %d lists in AtlasLoot Favourites"):format(#written))
  Say(("%s: %d items scored, %d lists created. You find them in AtlasLoot Favourites."):format(spec.label, #ids - waiting, #written))
  if waiting > 0 then Say(("%d items did not load in time: run it again to include them."):format(waiting)) end
end

local function Start(spec)
  if worker then return Say("still working, one moment") end
  if InCombatLockdown() then return Say("wait until you are out of combat") end
  worker = coroutine.create(Build)
  local first = true
  AtlasBiSAutoTicker:SetScript("OnUpdate", function(self)
    if InCombatLockdown() then return end
    local ok, err = coroutine.resume(worker, first and spec or nil)
    first = false
    if coroutine.status(worker) == "dead" then
      worker = nil
      self:SetScript("OnUpdate", nil)
      if not ok then
        Status("Error")
        Say("error: " .. tostring(err))
      end
    end
  end)
end

----------------------------------------------------------------

local function DeleteLists()
  local fav = AtlasLoot.Addons:GetAddon("Favourites")
  for id in pairs(fav.db.lists) do
    if type(id) == "string" and id:match("^BiSAuto_") then fav.db.lists[id] = nil end
  end
  if type(fav.db.activeList[1]) == "string" and fav.db.activeList[1]:match("^BiSAuto_") then
    fav.db.activeList = { "ProfileBase", false }
  end
  fav:CleanUpShownLists()
  AtlasLoot.Addons:UpdateStatus("Favourites")
  Status("Automatic lists deleted")
  Say("automatic lists deleted")
end

local function ToggleWindow() ns.Toggle() end

local function AddAtlasButton()
  local parent = _G["AtlasLoot_GUI-Frame"]
  if not parent or AtlasBiSAutoButton then return end
  local b = CreateFrame("Button", "AtlasBiSAutoButton", parent, "UIPanelButtonTemplate")
  b:SetSize(110, 22)
  b:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", 0, 2)
  b:SetText("Auto BiS")
  b:SetScript("OnClick", ToggleWindow)
end

local minimap

local function PlaceMinimap()
  local radius = Minimap:GetWidth() / 2 + 6
  local a = math.rad(db.angle)
  minimap:ClearAllPoints()
  minimap:SetPoint("CENTER", Minimap, "CENTER", radius * math.cos(a), radius * math.sin(a))
end

local function CreateMinimapButton()
  if minimap or not Minimap then return end
  db.angle = db.angle or 225
  minimap = CreateFrame("Button", "AtlasBiSAutoMinimapButton", Minimap)
  minimap:SetSize(31, 31)
  minimap:SetFrameStrata("MEDIUM")
  minimap:SetFrameLevel(8)
  minimap:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  minimap:RegisterForDrag("LeftButton")
  local icon = minimap:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("TOPLEFT", 7, -5)
  local border = minimap:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  minimap:SetScript("OnClick", function()
    ns.Toggle()
  end)
  minimap:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local scale = Minimap:GetEffectiveScale()
      local cx, cy = GetCursorPosition()
      db.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
      PlaceMinimap()
    end)
  end)
  minimap:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  minimap:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Auto BiS")
    GameTooltip:AddLine("Click to open: what to get and what to wear", 1, 1, 1)
    GameTooltip:AddLine("Drag to move", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  minimap:SetScript("OnLeave", function() GameTooltip:Hide() end)
  PlaceMinimap()
end

SLASH_ATLASBISAUTO1 = "/bis"
SlashCmdList.ATLASBISAUTO = function(msg)
  local cmd, arg = msg:lower():match("^(%S*)%s*(%S*)")
  local n = tonumber(arg)
  if cmd == "phase" and n and n >= 1 and n <= 6 then
    db.phase = n
    Say(("content up to phase %d is included: create the lists again to update them"):format(n))
  elseif cmd == "clear" then
    DeleteLists()
  elseif cmd == "" then
    ToggleWindow()
  elseif cmd == "up" or cmd == "upgrades" then
    ns.ShowUpgrades()
  elseif cmd == "sets" then
    ns.ShowSets()
  else
    Say("/bis (window) | up | sets | phase 1-6 | clear")
  end
end

-- shared with Upgrade.lua
ns.Say, ns.MySpecs, ns.Value, ns.Requirements, ns.Start = Say, MySpecs, Value, Requirements, Start
ns.EQUIP_GROUP, ns.CanUseTwoWeapons = EQUIP_GROUP, CanUseTwoWeapons
ns.EnemyText = EnemyText
ns.DB = function() return db end
ns.Busy = function() return worker ~= nil end
ns.StatusText = function() return ns_status end
ns.Progress = function() return ns_done end
ns.DeleteLists = DeleteLists

CreateFrame("Frame", "AtlasBiSAutoTicker")
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent", function(_, event, level)
  if event == "PLAYER_LOGIN" then
    AtlasBiSAutoDB = AtlasBiSAutoDB or {}
    db = AtlasBiSAutoDB
    db.phase = db.phase or 1
    db.diag = nil
    if AtlasLoot.GUI.Create then hooksecurefunc(AtlasLoot.GUI, "Create", AddAtlasButton) end
    AddAtlasButton()
    CreateMinimapButton()
  elseif db and db.level and level % 2 == 0 then
    Say("level " .. level .. ": open Auto BiS and press Scan again")
  end
end)
