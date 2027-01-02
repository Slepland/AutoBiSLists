-- Auto BiS Lists: upgrade ranking with the way to get each item, and check of the Equipment Manager sets
-- against what is in the bags and in the bank.
-- License: GPLv3, see LICENSE.txt and CREDITS.txt.

local _, ns = ...
local MAX_LEVEL = 60
local GROUP_SLOTS = {
  HEAD = { 1 }, NECK = { 2 }, SHOULDER = { 3 }, CLOAK = { 15 }, CHEST = { 5 }, WRIST = { 9 }, HAND = { 10 },
  WAIST = { 6 }, LEGS = { 7 }, FEET = { 8 }, FINGER = { 11, 12 }, TRINKET = { 13, 14 }, RANGED = { 18 },
}
local SLOT_NAME = {
  "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands", "Ring", "Ring",
  "Trinket", "Trinket", "Back", "Main hand", "Off hand", "Ranged",
}
local WEAPON = { ONEHAND = true, MAINHAND = true, OFFWEAPON = true, TWOHAND = true, OFFHAND = true }
local MIN_GAIN = 0.05

local function At60() return UnitLevel("player") == MAX_LEVEL end

local function Spec()
  local db, specs = ns.DB(), ns.MySpecs()
  for _, s in ipairs(specs) do
    if s.key == db.spec then return s end
  end
  for _, s in ipairs(specs) do
    if PawnIsScaleVisible(s.scale) then return s end
  end
  return specs[1]
end

local function SpecByKey(key)
  for _, s in ipairs(ns.MySpecs()) do
    if s.key == key then return s end
  end
end

----------------------------------------------------------------
-- What the character owns

local function BankBags()
  local list, seen = {}, {}
  local function Add(id)
    if id and not seen[id] and not (id >= 0 and id <= 4) then
      seen[id] = true
      list[#list + 1] = id
    end
  end
  Add(-1)
  for id = 5, 12 do Add(id) end
  for name, id in pairs(Enum and Enum.BagIndex or {}) do
    if name:match("BankTab") or name == "Bank" then Add(id) end
  end
  return list
end

local function ReadBags(bags, where, out)
  for _, bag in ipairs(bags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local link = C_Container.GetContainerItemLink(bag, slot)
      if link then
        local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
        out[#out + 1] = { link = link, where = where, bound = info and info.isBound }
      end
    end
  end
end

local bankOpen = false

local function SaveBank()
  local db = ns.DB()
  if not (db and bankOpen) then return end
  local items = {}
  ReadBags(BankBags(), "bank", items)
  local links = {}
  for _, e in ipairs(items) do
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(e.link)
    if ns.EQUIP_GROUP[equipLoc] then links[#links + 1] = e.link end
  end
  db.bank = links
end

local function Owned()
  local all = {}
  for slot = 1, 18 do
    local link = GetInventoryItemLink("player", slot)
    if link then all[#all + 1] = { link = link, where = "equipped", slot = slot } end
  end
  ReadBags({ 0, 1, 2, 3, 4 }, "bags", all)
  for _, link in ipairs(ns.DB().bank or {}) do all[#all + 1] = { link = link, where = "bank" } end
  local out = {}
  for _, e in ipairs(all) do
    local id, _, _, equipLoc = C_Item.GetItemInfoInstant(e.link)
    if ns.EQUIP_GROUP[equipLoc] then
      e.id, e.group = id, ns.EQUIP_GROUP[equipLoc]
      out[#out + 1] = e
    end
  end
  return out
end

local asked = {} -- when each unread item was first requested

-- value of one owned item for a spec; nil while the client is still loading it
local function Score(entry, spec)
  local ok, item = pcall(PawnGetItemData, entry.link)
  if not (ok and item and (item.UnenchantedStats or item.Stats)) then
    C_Item.RequestLoadItemDataByID(entry.id)
    asked[entry.link] = asked[entry.link] or GetTime()
    -- some items never give Pawn anything to read: do not wait for them forever
    if GetTime() - asked[entry.link] < 6 then return nil end
    return { v = 0, d = 0, g = entry.group, id = entry.id, link = entry.link, where = entry.where, unread = true }
  end
  local value, dps = ns.Value(item, spec, At60())
  return { v = value, d = dps, g = entry.group, id = entry.id, link = entry.link, where = entry.where }
end

local function Usable(entry)
  if entry.where == "equipped" then return true end
  local now = ns.Requirements(entry.id)
  local _, _, _, _, minLevel = C_Item.GetItemInfo(entry.link)
  return now and (minLevel or 0) <= UnitLevel("player")
end

----------------------------------------------------------------
-- Weapons: the two hands are valued together

local function IsTwo(e) return e and e.g == "TWOHAND" end
local function CanMain(e) return e.g == "ONEHAND" or e.g == "MAINHAND" or e.g == "TWOHAND" end
local function OffValue(e)
  if e.g == "OFFHAND" then return e.v end
  if (e.g == "ONEHAND" or e.g == "OFFWEAPON") and ns.CanUseTwoWeapons(At60()) then return e.v - (e.d or 0) / 2 end
end

local function Pair(main, off)
  if IsTwo(main) then return main.v end
  return (main and main.v or 0) + (off and OffValue(off) or 0)
end

-- best main + off hand out of a list of items (each entry can be used once)
local function BestPair(list)
  local value, main, off = 0, nil, nil
  local mains, offs = {}, {}
  for _, e in ipairs(list) do
    if CanMain(e) then mains[#mains + 1] = e end
    if OffValue(e) then offs[#offs + 1] = e end
  end
  table.sort(mains, function(a, b) return a.v > b.v end)
  table.sort(offs, function(a, b) return OffValue(a) > OffValue(b) end)
  for i = 0, #mains do
    local m, o = mains[i], nil
    if not IsTwo(m) then
      for _, c in ipairs(offs) do
        if c ~= m then o = c break end
      end
    end
    local v = Pair(m, o)
    if v > value then value, main, off = v, m, o end
  end
  return value, main, off
end

----------------------------------------------------------------
-- Upgrades against what is equipped

local function QuestDone(id)
  return C_QuestLog.IsQuestFlaggedCompleted(id)
end

local ChainLevel -- defined with the quest chains below

-- sources still open to this character: a quest already turned in does not give the item again
local function OpenSources(from)
  local quest
  for _, f in ipairs(from) do quest = quest or f.q end
  local out = {}
  for _, f in ipairs(from) do
    -- AtlasLoot also lists some quest rewards as if they were a boss ("... (Horde Quest)")
    local copy = quest and not f.q and not f.p and f.t:find("Quest%)$")
    if not (copy or ns.EnemyText(f.t) or f.q and QuestDone(f.q)) then out[#out + 1] = f end
  end
  return out
end

-- level the character still has to reach before any of the sources can be used, or nil
local function Wait(from)
  local level, least = UnitLevel("player"), nil
  for _, f in ipairs(from) do
    local need = f.q and ChainLevel(f.q) or 0
    if need <= level then return end
    least = math.min(least or need, need)
  end
  return least
end

-- returns the list sorted by gain, and how many equipped items are still loading
local function Upgrades(spec)
  local scan = ns.DB().scan and ns.DB().scan[spec.key]
  if not scan then return end
  local worn, have, spare, loading = {}, {}, {}, 0
  for _, e in ipairs(Owned()) do
    have[e.id] = e.where
    local s = Score(e, spec)
    if e.where == "equipped" then
      if s then worn[e.slot] = s else loading = loading + 1 end
    elseif s and WEAPON[s.g] and Usable(e) then
      spare[#spare + 1] = s
    end
  end
  local main, off = worn[16], worn[17]
  local current = Pair(main, off)
  local list = {}
  for id, c in pairs(scan.items) do
    local from = have[id] ~= "equipped" and OpenSources(c.from) or {}
    if (#from > 0 or have[id] and have[id] ~= "equipped") and c.r <= UnitLevel("player") then
      local cand = { v = c.v, d = c.d, g = c.g, id = id }
      local gain, slot, note, against
      if WEAPON[c.g] then
        local best = 0
        if CanMain(cand) then
          local partner = off
          if IsTwo(cand) then partner = nil end
          if not IsTwo(cand) and (IsTwo(main) or not main) then
            for _, e in ipairs(spare) do
              if e.id ~= id and OffValue(e) and (not partner or OffValue(e) > OffValue(partner)) then partner = e end
            end
            if partner then note = "together with " .. partner.link end
          end
          best, slot = Pair(cand, partner), 16
        end
        if OffValue(cand) then
          local partner = main
          if IsTwo(main) or not main then
            partner = nil
            for _, e in ipairs(spare) do
              if e.id ~= id and CanMain(e) and not IsTwo(e) and (not partner or e.v > partner.v) then partner = e end
            end
          end
          local v = Pair(partner, cand)
          if v > best then
            best, slot = v, 17
            note = partner ~= main and partner and ("together with " .. partner.link) or nil
          end
        end
        gain, against = best - current, current
      else
        for _, s in ipairs(GROUP_SLOTS[c.g] or {}) do
          local v = worn[s] and worn[s].v or 0
          if not against or v < against then against, slot = v, s end
        end
        gain = against and c.v - against
      end
      if gain and gain > MIN_GAIN then
        list[#list + 1] = { id = id, gain = gain, pct = against > 0 and gain / against * 100 or nil,
          slot = slot, from = from, note = note, have = have[id],
          wait = have[id] == nil and Wait(from) or nil }
      end
    end
  end
  table.sort(list, function(a, b)
    -- what can be done now comes first
    if (a.wait == nil) ~= (b.wait == nil) then return a.wait == nil end
    if a.gain ~= b.gain then return a.gain > b.gain end
    return a.id < b.id
  end)
  return list, loading, scan
end

----------------------------------------------------------------
-- How to get it

local function AreaName(area)
  return area and area > 0 and C_Map.GetAreaInfo(area) or nil
end

local function Where(point)
  if not point then return "?" end
  if point[5] then return "item |cffffffff" .. point[1] .. "|r (it drops: use it to start the quest)" end
  local area, text = AreaName(point[2]), point[1]
  if area then text = text .. ", " .. area end
  if point[3] > 0 then text = text .. (" (%.0f, %.0f)"):format(point[3], point[4]) end
  return text
end

local function HasBit(mask, n)
  return mask == 0 or math.floor(mask / 2 ^ (n - 1)) % 2 == 1
end

local function ForMe(id)
  local q = BISAUTO_CHAIN[id]
  if not q then return false end
  local _, _, race = UnitRace("player")
  local _, _, class = UnitClass("player")
  return HasBit(q[3], race) and HasBit(q[4], class)
end

-- quests in the order to do them, the reward quest last
local function Chain(id)
  local out, seen = {}, {}
  local function Walk(x)
    local q = BISAUTO_CHAIN[x]
    if seen[x] or not q then return end
    seen[x] = true
    if not QuestDone(x) then
      for _, p in ipairs(q[5]) do
        if ForMe(p) then Walk(p) end
      end
      local one
      for _, p in ipairs(q[6]) do
        if QuestDone(p) then one = false break end
        if ForMe(p) and (not one or C_QuestLog.IsOnQuest(p)) then one = p end
      end
      if one then Walk(one) end
    end
    out[#out + 1] = x
  end
  Walk(id)
  return out
end

function ChainLevel(id)
  local need = 0
  for _, x in ipairs(Chain(id)) do
    if not QuestDone(x) then need = math.max(need, BISAUTO_CHAIN[x][2]) end
  end
  return need
end

-- text for one quest source; also returns the point to go to next
local function QuestText(id)
  local chain = Chain(id)
  if #chain == 0 then return "Quest data not available.", nil end
  local lines, target, level = {}, nil, UnitLevel("player")
  lines[#lines + 1] = (#chain > 1 and "Quest chain, %d steps:" or "Quest, %d step:"):format(#chain)
  for i, x in ipairs(chain) do
    local q = BISAUTO_CHAIN[x]
    local name = ("%d. %s"):format(i, q[1])
    if QuestDone(x) then
      lines[#lines + 1] = "|cff888888" .. name .. " - done|r"
    else
      local log = C_QuestLog.IsOnQuest(x)
      local first = target == nil
      local color = first and "|cff40ff40" or "|cffffd100"
      local tag = log and " - in your quest log" or ""
      if q[2] > level then tag = tag .. (" |cffff4040(needs level %d)|r"):format(q[2]) end
      lines[#lines + 1] = color .. name .. "|r" .. tag
      if not log then lines[#lines + 1] = "    Pick up: " .. Where(q[7]) end
      if q[9] ~= "" then lines[#lines + 1] = "    Do: " .. q[9] end
      lines[#lines + 1] = "    Turn in: " .. Where(q[8])
      if first then
        target = (log and q[8]) or q[7]
        if target and (target[5] or target[3] == 0) then target = nil end
        target = target or false
      end
    end
  end
  return table.concat(lines, "\n"), target or nil
end

local function PriceLine(id)
  if not (TSM_API and TSM_API.GetCustomPriceValue) then return end
  local _, _, _, _, _, _, _, _, _, _, _, _, _, bind = C_Item.GetItemInfo(id)
  if bind == 1 or bind == 4 then return end
  local ok, price = pcall(TSM_API.GetCustomPriceValue, "dbmarket", "i:" .. id)
  if ok and price then return "Auction House market price: " .. C_CurrencyInfo.GetCoinTextureString(price) end
end

local function CraftText(spell)
  local data = AtlasLoot.Data.Profession.GetProfessionData(spell)
  if not data then return end
  local lines = { ("Crafted with skill %d. Materials:"):format(data[3] or 0) }
  for i, item in ipairs(data[6] or {}) do
    local name = C_Item.GetItemNameByID(item)
    if not name then C_Item.RequestLoadItemDataByID(item) end
    local count = data[7] and data[7][i] or 1
    lines[#lines + 1] = ("    %dx %s (you have %d)"):format(count, name or ("item " .. item), C_Item.GetItemCount(item, true) or 0)
  end
  return table.concat(lines, "\n")
end

local function HowTo(u)
  local parts, target = {}, nil
  if u.have then parts[#parts + 1] = "|cff40ff40You already have it in your " .. u.have .. ": equip it.|r" end
  if u.note then parts[#parts + 1] = "Best " .. u.note end
  for i, f in ipairs(u.from) do
    local text
    if f.q then
      local t, point = QuestText(f.q)
      text, target = "|cff66ccff" .. f.t .. "|r\n" .. t, target or point
    elseif f.p then
      text = "|cff66ccff" .. f.t .. "|r\n" .. (CraftText(f.p) or "")
    else
      text = "|cff66ccffDrop / vendor: " .. f.t .. "|r" .. (f.raid and " (raid)" or "")
    end
    parts[#parts + 1] = (#u.from > 1 and ("Way %d: "):format(i) or "") .. text
    -- long chains make every further source hard to find
    if i == 3 then break end
  end
  local price = PriceLine(u.id)
  if price then parts[#parts + 1] = price end
  return table.concat(parts, "\n\n"), target
end

local function Waypoint(point)
  if not (TomTom and TomTom.AddWaypoint) then return end
  local zone = AreaName(point[2])
  local function Find(root)
    for _, m in ipairs(C_Map.GetMapChildrenInfo(root, Enum.UIMapType.Zone, true) or {}) do
      if m.name == zone then return m.mapID end
    end
  end
  local map = zone and (Find(947) or Find(946))
  if not map then return ns.Say("no map for that place: " .. Where(point)) end
  TomTom:AddWaypoint(map, point[3] / 100, point[4] / 100, { title = point[1], from = "Auto BiS" })
  ns.Say("TomTom arrow set: " .. Where(point))
end

----------------------------------------------------------------
-- Guidelime guide for a quest chain

local GUIDE_GROUP = "Auto BiS"

local function Plain(t) return (tostring(t):gsub("[%[%]%*\\|]", "")) end

local function GuideText(quest, title)
  local faction = UnitFactionGroup("player")
  local steps, low, high = {}, nil, 0
  for _, x in ipairs(Chain(quest)) do
    local q = BISAUTO_CHAIN[x]
    low, high = math.min(low or q[2], q[2]), math.max(high, q[2])
    local from = q[7] and q[7][5] and (" (starts from the item " .. Plain(q[7][1]) .. ")") or ""
    steps[#steps + 1] = ("Accept [QA%d]%s"):format(x, from)
    if q[10] then steps[#steps + 1] = ("Complete [QC%d]"):format(x) end
    steps[#steps + 1] = ("Turn in [QT%d]"):format(x)
  end
  if #steps == 0 then return end
  low = math.max(1, low)
  return ("[GA %s]\n[N%d-%d %s]\n[D Quest chain for this item, made by Auto BiS.]\n%s")
    :format(faction, low, math.max(low, high), Plain(title), table.concat(steps, "\n"))
end

local function Register(text)
  local ok, guide = pcall(Guidelime.registerGuide, text, GUIDE_GROUP)
  if ok then return guide end
  ns.Say("Guidelime could not read the guide: " .. tostring(guide))
end

-- saved guides must exist again before Guidelime opens the current one at login
local function RestoreGuides()
  if not (Guidelime and Guidelime.registerGuide) then return end
  for _, text in pairs(AtlasBiSAutoDB and AtlasBiSAutoDB.guides or {}) do Register(text) end
end

local function MakeGuide(quest, title)
  local text = GuideText(quest, title)
  local guide = text and Register(text)
  if not guide then return end
  local db = ns.DB()
  db.guides = db.guides or {}
  db.guides[quest] = text
  if GuidelimeDataChar then
    GuidelimeDataChar.currentGuide = guide.name
    GuidelimeDataChar.mainFrameShowing = true
  end
  ns.Say(("Guidelime guide created: %s > %s"):format(GUIDE_GROUP, title))
  StaticPopup_Show("ATLASBISAUTO_RELOAD", title)
end

StaticPopupDialogs.ATLASBISAUTO_RELOAD = {
  text = "Guide \"%s\" created.\nReload the interface to open it in Guidelime?",
  button1 = "Reload",
  button2 = "Later",
  OnAccept = function() ReloadUI() end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

----------------------------------------------------------------
-- Equipment Manager sets

local function Sets()
  local out = {}
  if not C_EquipmentSet then return out end
  for _, setID in ipairs(C_EquipmentSet.GetEquipmentSetIDs()) do
    local name = C_EquipmentSet.GetEquipmentSetInfo(setID)
    local ignored = C_EquipmentSet.GetIgnoredSlots and C_EquipmentSet.GetIgnoredSlots(setID) or {}
    local items = C_EquipmentSet.GetItemIDs(setID)
    for slot = 1, 18 do
      if ignored[slot] then items[slot] = 1 end
    end
    out[#out + 1] = { id = setID, name = name, items = items }
  end
  return out
end

-- spec chosen for a set; the first guess looks for the spec name inside the set name
local function SetSpec(set)
  local db = ns.DB()
  db.setSpec = db.setSpec or {}
  local chosen = SpecByKey(db.setSpec[set.name])
  if chosen then return chosen end
  local name = set.name:lower()
  for _, s in ipairs(ns.MySpecs()) do
    for word in s.label:lower():gmatch("%a%a%a+") do
      if name:find(word:sub(1, 3), 1, true) then return s end
    end
  end
  return Spec()
end

local function CheckSet(set, spec, owned)
  local scored, loading = {}, 0
  for _, e in ipairs(owned) do
    local s = Score(e, spec)
    if s then
      s.slot, s.usable = e.slot, Usable(e)
      scored[#scored + 1] = s
    else
      loading = loading + 1
    end
  end
  -- which owned copy each slot of the set stands for
  local used, worn, missing = {}, {}, {}
  for slot = 1, 18 do
    local id = set.items[slot]
    if id and id > 1 and slot ~= 4 then
      local pick
      for _, s in ipairs(scored) do
        if s.id == id and not used[s] and (not pick or s.slot == slot) then pick = s end
      end
      if pick then
        used[pick], worn[slot] = true, pick
      else
        missing[#missing + 1] = slot
      end
    end
  end
  local free = {}
  for _, s in ipairs(scored) do
    if not used[s] and s.usable and s.v > 0 then free[#free + 1] = s end
  end
  table.sort(free, function(a, b) return a.v > b.v end)

  local found, taken = {}, {}
  for slot = 1, 18 do
    if slot ~= 4 and slot ~= 16 and slot ~= 17 and (set.items[slot] or 0) ~= 1 then
      local now = worn[slot]
      for _, s in ipairs(free) do
        local fits = false
        for _, x in ipairs(GROUP_SLOTS[s.g] or {}) do fits = fits or x == slot end
        -- of the two ring or trinket slots, only replace the weaker one
        local other = slot == 11 and 12 or slot == 12 and 11 or slot == 13 and 14 or slot == 14 and 13
        local weaker = not other or (now and now.v or 0) <= (worn[other] and worn[other].v or 0)
        if fits and weaker and not taken[s] and s.v > (now and now.v or 0) + MIN_GAIN then
          taken[s] = true
          found[#found + 1] = { slot = slot, item = s, instead = now, gain = s.v - (now and now.v or 0) }
          break
        end
      end
    end
  end
  if (set.items[16] or 0) ~= 1 then
    local pool = {}
    for _, s in ipairs(scored) do
      if WEAPON[s.g] and (used[s] and (worn[16] == s or worn[17] == s) or not used[s] and s.usable) then
        pool[#pool + 1] = s
      end
    end
    local best, main, off = BestPair(pool)
    local current = Pair(worn[16], worn[17])
    if best > current + MIN_GAIN then
      for slot, s in pairs({ [16] = main, [17] = off }) do
        if s and s ~= worn[16] and s ~= worn[17] then
          found[#found + 1] = { slot = slot, item = s, instead = worn[slot], gain = best - current }
        end
      end
    end
  end
  table.sort(found, function(a, b) return a.gain > b.gain end)
  return found, missing, loading
end

----------------------------------------------------------------
-- Building a spec's set, and what no set uses

local PAIRS = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }
local pending -- set waiting for the pieces to be worn: { name, id, target, ignored }

local function ScoreAll(spec, owned)
  local scored, loading, first, unread = {}, 0, nil, {}
  for _, e in ipairs(owned) do
    local s = Score(e, spec)
    if s and s.unread then unread[e] = true end
    if not s then
      loading, first = loading + 1, first or e.link
    elseif s.v > 0 and Usable(e) then
      s.slot, s.entry = e.slot, e
      scored[#scored + 1] = s
    end
  end
  -- on equal value the worn copy wins, so nothing is swapped for nothing
  table.sort(scored, function(a, b)
    if a.v ~= b.v then return a.v > b.v end
    return a.where == "equipped" and b.where ~= "equipped"
  end)
  return scored, loading, first, unread
end

-- best owned piece for every slot
local function Best(scored)
  local best, taken, weapons = {}, {}, {}
  for _, slot in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 18 }) do
    for _, s in ipairs(scored) do
      local fits = false
      for _, x in ipairs(GROUP_SLOTS[s.g] or {}) do fits = fits or x == slot end
      if fits and not taken[s] then
        best[slot], taken[s] = s, true
        break
      end
    end
  end
  for _, s in ipairs(scored) do
    if WEAPON[s.g] then weapons[#weapons + 1] = s end
  end
  local _, main, off = BestPair(weapons)
  best[16], best[17] = main, off
  return best
end

-- only a set with the spec's name, or one the player assigned to it, is ever overwritten
local function SetFor(spec)
  local db, name = ns.DB(), spec.label:sub(1, 16)
  local chosen
  for _, set in ipairs(Sets()) do
    if not (db.ignored or {})[set.name] then
      if set.name == name then return set, name end
      if (db.setSpec or {})[set.name] == spec.key then chosen = chosen or set end
    end
  end
  return chosen, chosen and chosen.name or name
end

local function Missing()
  local list = {}
  for slot = 1, 18 do
    local want = pending.target[slot]
    if want and GetInventoryItemID("player", slot) ~= want.id then
      -- ring and trinket: either of the two slots will do
      local other = PAIRS[slot]
      local swapped = other and GetInventoryItemID("player", other) == want.id
        and not (pending.target[other] and pending.target[other].id == want.id)
      if not swapped then list[#list + 1] = { slot = slot, item = want } end
    end
  end
  return list
end

-- The game can only save a set from what is worn: wear the pieces, save, put the previous gear back.
local driver = CreateFrame("Frame")

local function Worn()
  local out = {}
  for slot = 1, 18 do
    if slot ~= 4 then out[slot] = { id = GetInventoryItemID("player", slot), link = GetInventoryItemLink("player", slot) } end
  end
  return out
end

-- slots that still differ from the gear worn before (rings and trinkets may have changed places)
local function Changed()
  local list = {}
  for slot = 1, 18 do
    local was = pending.previous[slot]
    if was then
      local id, other = GetInventoryItemID("player", slot), PAIRS[slot]
      local swapped = other and was.id and GetInventoryItemID("player", other) == was.id
        and GetInventoryItemID("player", other) ~= pending.previous[other].id
      if id ~= was.id and not swapped then list[#list + 1] = slot end
    end
  end
  return list
end

local function Equip(link, slot)
  local equip = C_Item.EquipItemByName or EquipItemByName
  equip(link, slot)
end

-- a slot that was empty before: move its piece to a free bag slot
local function Unequip(slot)
  for bag = 0, 4 do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if free and free > 0 and (family or 0) == 0 then
      for i = 1, C_Container.GetContainerNumSlots(bag) do
        if not C_Container.GetContainerItemLink(bag, i) then
          PickupInventoryItem(slot)
          C_Container.PickupContainerItem(bag, i)
          return
        end
      end
    end
  end
end

local function Finish(message)
  pending = nil
  driver:SetScript("OnUpdate", nil)
  if message then ns.Say(message) end
  ns.ScanDone()
end

local function Restore()
  pending.restoring, pending.started, pending.tries = true, GetTime(), {}
end

local function Save()
  local set = pending
  C_EquipmentSet.ClearIgnoredSlotsForSave()
  C_EquipmentSet.IgnoreSlotForSave(4)
  C_EquipmentSet.IgnoreSlotForSave(19)
  for slot in pairs(set.ignored) do C_EquipmentSet.IgnoreSlotForSave(slot) end
  if set.id then
    C_EquipmentSet.SaveEquipmentSet(set.id)
  else
    C_EquipmentSet.CreateEquipmentSet(set.name, GetInventoryItemTexture("player", 16) or 134400)
    local db = ns.DB()
    db.setSpec = db.setSpec or {}
    db.setSpec[set.name] = set.spec
  end
  C_EquipmentSet.ClearIgnoredSlotsForSave()
  ns.Say(("equipment set \"%s\" saved"):format(set.name))
end

-- one move at a time, asked again only after a few seconds without effect
local function Try(slot, action)
  local t = pending.tries[slot]
  if t and (t.n >= 2 or GetTime() - t.at < 3) then return false end
  pending.tries[slot] = { n = (t and t.n or 0) + 1, at = GetTime() }
  action()
  return true
end

local function Step()
  if not pending or InCombatLockdown() then return end
  if not pending.restoring then
    local missing = Missing()
    if #missing == 0 then
      Save()
      Restore()
      ns.ScanDone()
      return
    end
    for _, m in ipairs(missing) do
      -- a piece that binds is asked for once: the game may be waiting for an answer
      if not (m.item.binds and pending.tries[m.slot]) and Try(m.slot, function() Equip(m.item.link, m.slot) end) then return end
    end
    return
  end
  local changed = Changed()
  if #changed == 0 then return Finish("your previous gear is back on") end
  for _, slot in ipairs(changed) do
    local was = pending.previous[slot]
    if Try(slot, function() if was.link then Equip(was.link, slot) else Unequip(slot) end end) then return end
  end
  if GetTime() - pending.started > 15 then
    local names = {}
    for _, slot in ipairs(changed) do names[#names + 1] = SLOT_NAME[slot] end
    Finish("could not put back: " .. table.concat(names, ", ") .. " (bags full?)")
  end
end

local function Wear()
  pending.tries, pending.previous = {}, Worn()
  local since = 0
  driver:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since > 0.3 then
      since = 0
      Step()
    end
  end)
  Step()
end

-- giving up: whatever was already changed goes back
local function Stop()
  if pending and not pending.restoring then Restore() end
end

StaticPopupDialogs.ATLASBISAUTO_BIND = {
  text = "These pieces bind to you when worn and can no longer be sold:\n%s\nWear them?",
  button1 = "Wear them",
  button2 = "Cancel",
  OnAccept = function() if pending then Wear() end end,
  OnCancel = function()
    pending = nil
    ns.ScanDone()
  end,
  timeout = 0,
  whileDead = false,
  hideOnEscape = true,
}

local waiting -- spec whose set is waiting for the items to load

local function StartSet(spec)
  waiting = nil
  if InCombatLockdown() then return ns.Say("not in combat: try again after the fight") end
  local set, name = SetFor(spec)
  if not set and #C_EquipmentSet.GetEquipmentSetIDs() >= (MAX_EQUIPMENT_SETS_PER_PLAYER or 10) then
    return ns.Say("no room for another equipment set: delete one first")
  end
  -- two sets cannot share a name
  for _, other in ipairs(Sets()) do
    if not set and other.name == name then
      return ns.Say(("the set \"%s\" is ignored: press Track on it to update it"):format(name))
    end
  end
  local owned = Owned()
  local scored, loading, first = ScoreAll(spec, owned)
  if loading > 0 then
    waiting = { spec = spec, done = #owned - loading, total = #owned, item = first }
    return
  end
  local ignored = {}
  if set then
    for slot = 1, 18 do
      if set.items[slot] == 1 then ignored[slot] = true end
    end
  end
  local target = Best(scored)
  for slot in pairs(ignored) do target[slot] = nil end
  pending = { name = name, id = set and set.id, spec = spec.key, target = target, ignored = ignored, tries = {}, previous = {} }

  local bank, binding = {}, {}
  for _, m in ipairs(Missing()) do
    if m.item.where == "bank" then bank[#bank + 1] = m.item.link end
    local bind = select(14, C_Item.GetItemInfo(m.item.link))
    if bind == 2 and m.item.where == "bags" and not m.item.entry.bound then
      m.item.binds = true
      binding[#binding + 1] = m.item.link
    end
  end
  if #bank > 0 then
    pending = nil
    return ns.Say("take these from the bank first, then press the button again: " .. table.concat(bank, ", "))
  end
  if #binding > 0 then
    StaticPopup_Show("ATLASBISAUTO_BIND", table.concat(binding, "\n"))
  else
    Wear()
  end
end

-- weapons and armor in bags and bank that no set counts on
local function Leftovers(owned)
  local need, sets = {}, Sets()
  for _, set in ipairs(sets) do
    local count = {}
    for slot = 1, 18 do
      local id = set.items[slot]
      if id and id > 1 then count[id] = (count[id] or 0) + 1 end
    end
    for id, n in pairs(count) do need[id] = math.max(need[id] or 0, n) end
  end
  for _, e in ipairs(owned) do
    if e.where == "equipped" and need[e.id] then need[e.id] = need[e.id] - 1 end
  end

  -- a second look is due for pieces that are the best owned for some spec
  local bestFor, loading, unread = {}, 0, {}
  for _, spec in ipairs(ns.MySpecs()) do
    local scored, wait, _, failed = ScoreAll(spec, owned)
    loading = math.max(loading, wait)
    for e in pairs(failed) do unread[e] = true end
    for _, s in pairs(Best(scored)) do
      bestFor[s.entry] = bestFor[s.entry] or spec.label
    end
  end

  local out = {}
  for _, e in ipairs(owned) do
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(e.link)
    local tool = classID == 2 and (subclassID == 14 or subclassID == 20) -- mining pick, fishing pole...
    if e.where ~= "equipped" and not tool then
      if (need[e.id] or 0) > 0 then
        need[e.id] = need[e.id] - 1
      else
        local name, _, _, _, minLevel, _, _, _, _, _, price, _, _, bind = C_Item.GetItemInfo(e.link)
        if not name then loading = loading + 1 end
        local warn
        if unread[e] then
          warn = "could not be read: check it"
        elseif bestFor[e] then
          warn = "best you own for " .. bestFor[e]
        elseif (minLevel or 0) > UnitLevel("player") then
          warn = "usable at level " .. minLevel
        end
        local ah
        if not e.bound and bind ~= 1 and bind ~= 4 and TSM_API and TSM_API.GetCustomPriceValue then
          local ok, value = pcall(TSM_API.GetCustomPriceValue, "dbmarket", "i:" .. e.id)
          ah = ok and value or nil
        end
        out[#out + 1] = { link = e.link, where = e.where, price = price or 0, ah = ah, warn = warn }
      end
    end
  end
  table.sort(out, function(a, b)
    if (a.warn == nil) ~= (b.warn == nil) then return a.warn == nil end
    if (a.ah or a.price) ~= (b.ah or b.price) then return (a.ah or a.price) > (b.ah or b.price) end
    return a.link < b.link
  end)
  return out, loading, #sets
end

----------------------------------------------------------------
-- One macro per set, to wear it from the action bars

local function MakeMacro(set)
  if InCombatLockdown() then return ns.Say("macros cannot be changed in combat") end
  local body = "#showtooltip\n/equipset " .. set.name
  local _, icon = C_EquipmentSet.GetEquipmentSetInfo(set.id)
  local index = GetMacroIndexByName(set.name)
  if index and index > 0 then
    -- a macro of the same name that does something else is the player's own
    if not (GetMacroBody(index) or ""):find("/equipset", 1, true) then
      return ns.Say(("you already have a macro called \"%s\": rename it first"):format(set.name))
    end
    EditMacro(index, set.name, icon or 134400, body)
    ns.Say(("macro \"%s\" updated: it is on your cursor, drop it on an action bar"):format(set.name))
  else
    local _, mine = GetNumMacros()
    if mine >= (MAX_CHARACTER_MACROS or 18) then return ns.Say("no room for another character macro: delete one first") end
    CreateMacro(set.name, icon or 134400, body, true)
    ns.Say(("macro \"%s\" created: it is on your cursor, drop it on an action bar"):format(set.name))
  end
  PickupMacro(set.name)
end

----------------------------------------------------------------
-- Window: one place for everything, four tabs

local frame, selected, target, retry, guideQuest, guideTitle
local progress -- { fraction, text } while something is being worked on
local tab = "get"
local rows = {}
local Refresh

local function Row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, frame.list)
  r:SetSize(420, 20)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
  r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.text:SetPoint("LEFT", 4, 0)
  r.text:SetWidth(412)
  r.text:SetJustifyH("LEFT")
  r.text:SetWordWrap(false)
  r:SetScript("OnClick", function(self) if self.click then self.click() end end)
  r:SetScript("OnEnter", function(self)
    if not self.link then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(self.link)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.toggle = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
  r.toggle:SetSize(72, 18)
  r.toggle:SetPoint("RIGHT", -2, 0)
  r.toggle:SetScript("OnClick", function() if r.flip then r.flip() end end)
  r.macro = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
  r.macro:SetSize(60, 18)
  r.macro:SetPoint("RIGHT", -76, 0)
  r.macro:SetText("Macro")
  r.macro:SetScript("OnClick", function() if r.set then MakeMacro(r.set) end end)
  rows[i] = r
  return r
end

local function Link(id)
  local _, link = C_Item.GetItemInfo(id)
  if link then return link end
  C_Item.RequestLoadItemDataByID(id)
  return "item " .. id, true
end

local function Later()
  if retry then return end
  retry = true
  C_Timer.After(1, function()
    retry = false
    if frame:IsShown() then Refresh() end
  end)
end

local function SetDetail(text)
  frame.detail.text:SetText(text or "")
  frame.detail:SetHeight(math.max(10, frame.detail.text:GetStringHeight() + 10))
end

local function GetTab(lines)
  local spec = Spec()
  if not spec then
    frame.info:SetText("Pawn Forever weights not found for your class.")
    return
  end
  frame.choose:SetText("Spec: " .. spec.label .. "  (change)")
  local list, loading, scan = Upgrades(spec)
  frame.scan:SetText(ns.Busy() and "Scanning..." or scan and "Scan again" or "Scan")
  if not list then
    frame.info:SetText(ns.Busy() and ns.StatusText()
      or "Check the spec, then press Scan. It takes a few minutes and you can keep playing.")
    SetDetail("")
    return
  end
  local info = "Most Pawn points first; red levels are for later. Click one to see how."
  if scan.level < UnitLevel("player") then
    info = ("You levelled up since the last scan (level %d): press Scan again."):format(scan.level)
  end
  if #list == 0 then info = "Nothing better than what you wear for this spec." end
  if ns.Busy() then info = ns.StatusText() end
  frame.info:SetText(info)

  local chosen
  for i = 1, math.min(#list, 100) do
    if list[i].id == selected then chosen = list[i] end
  end
  -- the first one is open from the start, so the lower half explains itself
  chosen = chosen or list[1]
  selected = chosen and chosen.id
  for i = 1, math.min(#list, 100) do
    local u = list[i]
    local link, waiting = Link(u.id)
    if waiting then Later() end
    lines[#lines + 1] = {
      text = ("%s%d. %s: %s  |cff40ff40+%.0f pts|r (%s)%s"):format(u == chosen and "|cff40ff40>|r " or "", i, SLOT_NAME[u.slot], link,
        u.gain, u.pct and ("+%d%%"):format(math.max(1, u.pct)) or "empty slot",
        u.have and ("  (in your " .. u.have .. ")") or u.wait and ("  |cffff4040level " .. u.wait .. "|r") or ""),
      link = not waiting and link or nil,
      click = function() selected = u.id Refresh() end,
    }
  end
  if loading > 0 then Later() end
  if chosen then
    for _, f in ipairs(chosen.from) do
      if f.q and BISAUTO_CHAIN[f.q] then
        guideQuest, guideTitle = f.q, (C_Item.GetItemInfo(chosen.id)) or BISAUTO_CHAIN[f.q][1]
        break
      end
    end
    local text, point = HowTo(chosen)
    target = point
    SetDetail("|cffffd100How to get it|r\n\n" .. text)
  else
    SetDetail("")
  end
end

local function SellTab(lines)
  local owned = Owned()
  local list, loading, sets = Leftovers(owned)
  if loading > 0 then
    Later()
    progress = { (#owned - loading) / math.max(1, #owned), ("Reading your items: %d of %d"):format(math.max(0, #owned - loading), #owned) }
  end
  local marked, total = 0, 0
  for _, e in ipairs(list) do
    if e.warn then marked = marked + 1 else total = total + e.price end
  end
  local info = ("In no set: %d pieces, %d marked to check. Unmarked ones are worth %s at a vendor."):format(
    #list, marked, C_CurrencyInfo.GetCoinTextureString(total))
  if sets == 0 then info = "You have no sets yet, so everything you are not wearing is listed." end
  if not ns.DB().bank then info = info .. " Open your bank once to include it." end
  frame.info:SetText(info)
  for _, e in ipairs(list) do
    local value = e.ah and ("AH " .. C_CurrencyInfo.GetCoinTextureString(e.ah))
      or e.price > 0 and ("vendor " .. C_CurrencyInfo.GetCoinTextureString(e.price)) or "no vendor price"
    lines[#lines + 1] = {
      text = ("%s (%s)  %s%s"):format(e.link, e.where, e.warn and ("|cffff4040" .. e.warn .. "|r  ") or "", value),
      link = e.link,
    }
  end
end

local function WearTab(lines)
  local sets, owned = Sets(), Owned()
  local db, spec = ns.DB(), Spec()
  if not spec then
    frame.info:SetText("Pawn Forever weights not found for your class.")
    return
  end
  frame.choose:SetText("Spec: " .. spec.label .. "  (change)")
  if pending and pending.spec ~= spec.key then Stop() end
  local existing, name = SetFor(spec)
  frame.save:SetText((pending or waiting) and "Cancel" or (existing and "Update" or "Create") .. " the set \"" .. name .. "\"")
  if waiting and waiting.spec.key ~= spec.key then waiting = nil end
  if waiting then
    progress = { waiting.done / math.max(1, waiting.total),
      ("Reading your items: %d of %d. Waiting for %s"):format(waiting.done, waiting.total, waiting.item) }
    return
  end
  if pending then
    if pending.restoring then
      frame.save:SetText("Putting your gear back...")
      frame.info:SetText("Set saved or cancelled: your previous gear is coming back on.")
      return
    end
    frame.info:SetText(("Wearing these to save \"%s\", then your gear comes back."):format(pending.name))
    for _, m in ipairs(Missing()) do
      lines[#lines + 1] = {
        text = ("    %s: %s |cff888888(%s)|r"):format(SLOT_NAME[m.slot], m.item.link,
          m.item.where == "bank" and "take it from the bank" or m.item.where),
        link = m.item.link,
      }
    end
    return
  end
  frame.info:SetText(("Wears your best pieces, saves \"%s\" and gives you back your gear. Other sets are not touched."):format(name)
    .. (db.bank and "" or " Open your bank once to include it."))
  db.ignored = db.ignored or {}
  local skipped = {}
  local function Flip(set)
    return function()
      db.ignored[set.name] = not db.ignored[set.name] or nil
      Refresh()
    end
  end
  for _, set in ipairs(sets) do
    if db.ignored[set.name] then
      skipped[#skipped + 1] = set
    else
    local spec = SetSpec(set)
    local found, missing, loading = CheckSet(set, spec, owned)
    if loading > 0 then Later() end
    lines[#lines + 1] = {
      text = ("|cffffd100Set \"%s\"|r, judged as %s |cff888888(click to change)|r"):format(set.name, spec.label),
      click = function()
        local specs = ns.MySpecs()
        for i, s in ipairs(specs) do
          if s.key == spec.key then db.setSpec[set.name] = specs[i % #specs + 1].key end
        end
        Refresh()
      end,
      toggle = "Ignore", flip = Flip(set), set = set,
    }
    if existing and set.name == existing.name then
      lines[#lines + 1] = { text = "    |cff40ff40This is the set the button above updates.|r" }
    end
    if #found == 0 then lines[#lines + 1] = { text = "    Fine as it is." } end
    for _, f in ipairs(found) do
      lines[#lines + 1] = {
        text = ("    %s: use %s from your %s |cff888888instead of|r %s"):format(SLOT_NAME[f.slot], f.item.link,
          f.item.where == "equipped" and "worn gear" or f.item.where, f.instead and f.instead.link or "nothing"),
        link = f.item.link,
      }
    end
    for _, slot in ipairs(missing) do
      lines[#lines + 1] = { text = ("    |cffff8040%s: the piece saved in the set was not found|r"):format(SLOT_NAME[slot]) }
    end
    lines[#lines + 1] = { text = "" }
    end
  end
  for _, set in ipairs(skipped) do
    lines[#lines + 1] = { text = ("|cff888888Set \"%s\": not tracked|r"):format(set.name), toggle = "Track", flip = Flip(set), set = set }
  end
end

function Refresh()
  local lines = {}
  target, guideQuest = nil, nil
  for key, b in pairs(frame.tabs) do b:SetEnabled(key ~= tab) end
  frame.choose:SetShown(tab == "get" or tab == "wear")
  frame.save:SetShown(tab == "wear")
  progress = nil
  local top = tab == "wear" and -128 or -98
  frame.info:ClearAllPoints()
  frame.info:SetPoint("TOPLEFT", 14, top)
  frame.bar:ClearAllPoints()
  frame.bar:SetPoint("TOPLEFT", 14, top)
  local listTop = tab == "wear" and -164 or tab == "sell" and -146 or -128
  frame.list.scroll:ClearAllPoints()
  frame.list.scroll:SetPoint("TOPLEFT", 12, listTop)
  frame.scan:SetShown(tab == "get")
  frame.weights:SetShown(tab == "get")
  frame.phase:SetShown(tab == "options")
  frame.delete:SetShown(tab == "options")
  frame.list.scroll:SetShown(tab ~= "options")
  frame.detail.scroll:SetShown(tab == "get")
  frame.list.scroll:SetHeight(tab == "get" and 190 or 538 + listTop - 42)
  if tab == "get" then
    GetTab(lines)
  elseif tab == "wear" then
    WearTab(lines)
  elseif tab == "sell" then
    SellTab(lines)
  else
    frame.phase:SetText("Game phase: " .. ns.DB().phase)
    frame.info:SetText("Phase: which content is searched. Every scan also writes the BiS lists in AtlasLoot Favourites.")
  end
  if tab == "get" and ns.Busy() then progress = { ns.Progress(), ns.StatusText() } end
  frame.bar:SetShown(progress ~= nil)
  frame.info:SetShown(progress == nil)
  if progress then
    frame.bar:SetValue(progress[1])
    frame.bar.text:SetText(progress[2])
  end
  frame.waypoint:SetShown(tab == "get" and target ~= nil and TomTom ~= nil)
  frame.guide:SetShown(tab == "get" and guideQuest ~= nil and Guidelime ~= nil)
  for i, line in ipairs(lines) do
    local r = Row(i)
    r.text:SetText(line.text)
    r.link, r.click, r.flip = line.link, line.click, line.flip
    r.set = line.set
    r.macro:SetShown(line.set ~= nil)
    r.text:SetWidth(line.toggle and 272 or 412)
    r.toggle:SetShown(line.toggle ~= nil)
    r.toggle:SetText(line.toggle or "")
    r:Show()
  end
  for i = #lines + 1, #rows do rows[i]:Hide() end
  frame.list:SetHeight(math.max(10, #lines * 20))
end

local function Button(parent, text, width, x, y, click)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 24)
  b:SetPoint("TOPLEFT", x, y)
  b:SetText(text)
  b:SetScript("OnClick", click)
  return b
end

local function Scroll(parent, y, height, name)
  local s = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
  s:SetPoint("TOPLEFT", 12, y)
  s:SetSize(424, height)
  local child = CreateFrame("Frame", nil, s)
  child:SetSize(420, 10)
  s:SetScrollChild(child)
  child.scroll = s
  return child
end

local function Create()
  frame = CreateFrame("Frame", "AtlasBiSUpgradeFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetSize(470, 540)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetToplevel(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  if frame.SetBackdrop then
    frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    frame:SetBackdropColor(0.05, 0.05, 0.08, 0.97)
  end
  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -12)
  title:SetText("Auto BiS")
  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)
  frame.tabs = {}
  for i, t in ipairs({ { "get", "What to get" }, { "wear", "What to wear" }, { "sell", "To sell" }, { "options", "Options" } }) do
    frame.tabs[t[1]] = Button(frame, t[2], 108, 14 + (i - 1) * 111, -36, function()
      tab = t[1]
      Refresh()
    end)
  end
  frame.choose = Button(frame, "Spec", 210, 14, -68, function()
    local specs, now = ns.MySpecs(), Spec()
    for i, s in ipairs(specs) do
      if now and s.key == now.key then ns.DB().spec = specs[i % #specs + 1].key end
    end
    selected = nil
    Refresh()
  end)
  -- Pawn's own window, on the weights of this spec
  frame.weights = Button(frame, "Weights", 88, 227, -68, function()
    local spec = Spec()
    if not (spec and PawnUIShowTab) then return end
    frame:Hide() -- it would cover Pawn
    PawnUIShowTab(PawnUIValuesTabPage)
    PawnUI_SelectScale(spec.scale)
    if UnitLevel("player") < MAX_LEVEL then
      ns.Say("Pawn shows the weights used for what you can use now; the level 60 lists use Pawn Forever's endgame weights.")
    end
  end)
  frame.scan = Button(frame, "Scan", 137, 319, -68, function()
    local spec = Spec()
    if not spec or ns.Busy() then return end
    ns.Start(spec)
    frame.ticker = 0
    Refresh()
  end)
  frame.save = Button(frame, "Create set", 442, 14, -98, function()
    local spec = Spec()
    if not spec then return end
    if pending or waiting then waiting = nil Stop() else StartSet(spec) end
    Refresh()
  end)
  frame.bar = CreateFrame("StatusBar", nil, frame)
  frame.bar:SetSize(440, 18)
  frame.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  frame.bar:SetStatusBarColor(0.15, 0.55, 0.15)
  frame.bar:SetMinMaxValues(0, 1)
  local back = frame.bar:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints()
  back:SetColorTexture(0, 0, 0, 0.6)
  frame.bar.text = frame.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.bar.text:SetPoint("LEFT", 4, 0)
  frame.bar.text:SetWidth(432)
  frame.bar.text:SetWordWrap(false)
  frame.bar:Hide()
  frame.info = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  frame.info:SetPoint("TOPLEFT", 14, -98)
  frame.info:SetWidth(440)
  frame.info:SetJustifyH("LEFT")
  frame.list = Scroll(frame, -128, 190, "AtlasBiSUpgradeList")
  frame.detail = Scroll(frame, -326, 172, "AtlasBiSUpgradeDetail")
  frame.detail.text = frame.detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.detail.text:SetPoint("TOPLEFT", 2, -2)
  frame.detail.text:SetWidth(414)
  frame.detail.text:SetJustifyH("LEFT")
  frame.detail.text:SetSpacing(2)
  frame.waypoint = Button(frame, "Show me the way", 160, 14, -506, function()
    if target then Waypoint(target) end
  end)
  frame.guide = Button(frame, "Make Guidelime guide", 190, 184, -506, function()
    if guideQuest then MakeGuide(guideQuest, guideTitle) end
  end)
  frame.phase = Button(frame, "Game phase", 160, 14, -140, function()
    ns.DB().phase = ns.DB().phase % 6 + 1
    Refresh()
  end)
  -- two clicks: the lists also hold what was added to them by hand
  local armed
  frame.delete = Button(frame, "Delete BiS lists", 160, 14, -172, function(self)
    if armed then
      ns.DeleteLists()
      self:SetText("Delete BiS lists")
    else
      self:SetText("Click again to delete")
      C_Timer.After(4, function()
        armed = false
        self:SetText("Delete BiS lists")
      end)
    end
    armed = not armed
  end)
  frame:SetScript("OnUpdate", function(_, elapsed)
    frame.ticker = (frame.ticker or 0) + elapsed
    if frame.ticker < 0.3 then return end
    frame.ticker = 0
    if waiting then
      StartSet(waiting.spec)
      Refresh()
    elseif ns.Busy() and tab == "get" then
      frame.bar:SetShown(true)
      frame.info:SetShown(false)
      frame.bar:SetValue(ns.Progress())
      frame.bar.text:SetText(ns.StatusText())
    end
  end)
  tinsert(UISpecialFrames, "AtlasBiSUpgradeFrame")
end

local function Show(what)
  if not frame then Create() end
  tab = what or tab
  frame:Show()
  Refresh()
end

function ns.ShowUpgrades() Show("get") end
function ns.ShowSets() Show("wear") end
function ns.Toggle()
  if frame and frame:IsShown() then frame:Hide() else Show() end
end
function ns.ScanDone()
  if frame and frame:IsShown() then C_Timer.After(0.2, Refresh) end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED",
  "ADDON_LOADED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "QUEST_TURNED_IN", "EQUIPMENT_SETS_CHANGED" }) do
  pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name == "AtlasBiSAuto" then RestoreGuides() end
    return
  end
  if event == "BANKFRAME_OPENED" then bankOpen = true end
  if event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
    if pending and frame and frame:IsShown() then Later() end
  end
  -- the bank is read while it is open; at the closing event its content is already unreliable
  if event == "BANKFRAME_CLOSED" then bankOpen = false else SaveBank() end
  if frame and frame:IsShown() then Later() end
end)
