"""Quest.lua gets the quest id of every reward; Chains.lua the steps that lead to it.
Usage: python generate_chains.py <work dir with qdb_*.json> <addon dir>"""
import json, re, sys
S, D = sys.argv[1:3]
Q, N, O, I = {}, {}, {}, {}
friendly = {}
for F in ("Horde", "Alliance"):
    q = json.load(open(S + "/qdb_%s.json" % F, encoding="utf8"))
    for store, key in ((Q, "Quest"), (N, "Npc"), (O, "Object"), (I, "Item")):
        for k, v in q[key].items():
            store.setdefault(k, v)

# add the quest id as 7th field, matching item + quest name + level
by = {}
for x, z in Q.items():
    name = z.get("name", "").replace("\\", "").replace('"', "'")
    for i, it in I.items():
        pass
    by.setdefault((name, max(z.get("requiredLevel") or 0, 0)), []).append(x)
rewards = {}
for i, it in I.items():
    for x in it.get("questRewards", []):
        rewards.setdefault(int(i), []).append(str(x))
lines, wanted, missing = [], set(), 0
row = re.compile(r'  \{ (\d+), (\d+), (\d), (\d+), (\d), "(.*)"(?:, \d+)? \},')
for line in open(D + "/Quest.lua", encoding="utf8").read().splitlines():
    m = row.match(line)
    if m:
        item, level, name = int(m[1]), int(m[2]), m[6]
        ids = [x for x in by.get((name, level), []) if x in rewards.get(item, [])]
        if ids:
            x = sorted(ids, key=int)[0]
            wanted.add(x)
            line = '  { %s, %s, %s, %s, %s, "%s", %s },' % (m[1], m[2], m[3], m[4], m[5], name, x)
        else:
            missing += 1
    lines.append(line)
open(D + "/Quest.lua", "w", encoding="utf8", newline="\n").write("\n".join(lines) + "\n")

def ids(v):
    return [str(x) for x in (v or []) if x and x > 0 and str(x) in Q]

todo, seen = list(wanted), set()
while todo:
    x = todo.pop()
    if x in seen:
        continue
    seen.add(x)
    z = Q[x]
    todo += ids(z.get("preQuestSingle")) + ids(z.get("preQuestGroup"))
    p = z.get("parentQuest")
    if p and str(p) in Q:
        todo.append(str(p))

def s(t):
    return '"' + re.sub(r"\s+", " ", str(t)).replace("\\", "").replace('"', "'") + '"'

def place(store, i):
    """name, area id, x, y of an npc or object"""
    e = store.get(str(i))
    if not e:
        return None
    spawns = e.get("spawns")
    area, x, y = e.get("zoneID") or 0, 0, 0
    if isinstance(spawns, list):  # qdb.py writes low area ids as list positions
        spawns = {str(n + 1): v for n, v in enumerate(spawns) if v}
    if isinstance(spawns, dict) and spawns:
        key = str(area) if str(area) in spawns else next(iter(spawns))
        area = int(key)
        pts = spawns[key]
        if pts and pts[0] and len(pts[0]) >= 2 and pts[0][0] > 0:
            x, y = pts[0][0], pts[0][1]
    return "{%s,%d,%.1f,%.1f}" % (s(e.get("name", "?")), area, x, y)

def who(groups):
    g = (groups or []) + [None, None, None]
    # neutral and Horde/Alliance givers of the same quest: the neutral one first
    npcs = sorted(g[0] or [], key=lambda i: 0 if (N.get(str(i)) or {}).get("friendlyToFaction") == "AH" else 1)
    for store, lst in ((N, npcs), (O, g[1])):
        for i in lst or []:
            r = place(store, i)
            if r:
                return r
    for i in g[2] or []:
        if str(i) in I:
            return "{%s,0,0,0,true}" % s(I[str(i)].get("name", "?"))
    return None

out = ["-- Quest chains from QuestieDB (GPLv3): name, level, races, classes, all of, one of, giver, turn-in, objective",
       "-- giver and turn-in: { name, area id, x, y, [true = starts from an item] }; last: has objectives",
       "BISAUTO_CHAIN = {"]
for x in sorted(seen, key=int):
    z = Q[x]
    group = ids(z.get("preQuestGroup"))
    p = z.get("parentQuest")
    if p and str(p) in Q:
        group.append(str(p))
    text = z.get("objectivesText") or []
    text = " ".join(t for t in text if t) if isinstance(text, list) else str(text)
    fields = [s(z.get("name", "?")), str(max(z.get("requiredLevel") or 0, 0)), str(z.get("requiredRaces") or 0),
              str(z.get("requiredClasses") or 0), "{%s}" % ",".join(group),
              "{%s}" % ",".join(ids(z.get("preQuestSingle"))), who(z.get("startedBy")) or "false",
              who(z.get("finishedBy")) or "false", s(text),
              # something to do between taking the quest and handing it in
              "true" if any(z.get("objectives") or []) or z.get("triggerEnd") or z.get("requiredSourceItems") else "false"]
    out.append("[%s]={%s}," % (x, ",".join(fields)))
out.append("}")
open(D + "/Chains.lua", "w", encoding="utf8", newline="\n").write("\n".join(out) + "\n")
print("reward quests", len(wanted), "rows without id", missing, "quests with chain", len(seen))
