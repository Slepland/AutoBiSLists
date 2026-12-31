import json,sys,re,collections,os
S,A,OUT=sys.argv[1:4]  # work dir, AddOns dir (with QuestieDB), output dir
it=json.load(open(S+"/items2.json"));bl,tg=json.load(open(S+"/bl.json"))
bl={k for k,v in bl.items() if v is True}
dz={};par={}
for l in open(A+"/QuestieDB/support/Forever/Zones/dungeons.lua",encoding="utf8"):
    if "Expansions.Current" in l: break
    m=re.match(r'\s*\[(\d+)\] = \{"([^"]+)",(\{[\d,]+\}|nil),',l)
    if m:
        dz[int(m[1])]=m[2]
        for a in re.findall(r"\d+",m[3]): dz[int(a)]=m[2]
for l in open(A+"/QuestieDB/support/Forever/Zones/subZoneToParentZone.lua",encoding="utf8"):
    m=re.match(r"\s*\[(\d+)\] = (\d+),",l)
    if m:par[int(m[1])]=int(m[2])
dz.update({17803:"Blackrock Depths",17804:"Blackrock Spire",16560:"City of Dalaran"})
NOT={"Zul'Gurub","Blackwing Lair","Molten Core","Temple of Ahn'Qiraj","Ruins of Ahn'Qiraj","Naxxramas","Onyxia's Lair","Karazhan","Alterac Valley","Warsong Gulch","Arathi Basin","Hall of Legends","Champions' Hall","Deeprun Tram","Hyjal Summit"}
BG={2597,3277,3358}
def dun(z):
    n=dz.get(z) or dz.get(par.get(z))
    return n if n and n not in NOT else None
def raidz(z): return (dz.get(z) or dz.get(par.get(z))) in NOT
CL={1:"Warrior",2:"Paladin",4:"Hunter",8:"Rogue",16:"Priest",64:"Shaman",128:"Mage",256:"Warlock",1024:"Druid"}
COL={2:"ff1eff00",3:"ff0070dd",4:"ffa335ee",5:"ffff8000"}
MASK={"Horde":8589934770,"Alliance":4294967373}
SK={129:"First Aid",164:"Blacksmithing",165:"Leatherworking",171:"Alchemy",182:"Herbalism",185:"Cooking",186:"Mining",197:"Tailoring",202:"Engineering",333:"Enchanting",356:"Fishing",393:"Skinning"}
G="Blue Trail"
FN={int(b):a.replace("_"," ").title() for a,b in re.findall(r"^\s+([A-Z_0-9]+) = (\d+)",open(A+"/QuestieDB/src/corrections/enum/factions.lua",encoding="utf8").read(),re.M)}
clean=lambda s:re.sub(r"\s+"," ",s.replace("[","(").replace("]",")").replace("--","-").replace("*","")).strip()
files=[];rep={}
os.makedirs(OUT,exist_ok=True)
for F in("Horde","Alliance"):
    q=json.load(open(S+"/qdb_%s.json"%F));Q=q["Quest"];I=q["Item"];N=q["Npc"];O=q["Object"]
    nz=lambda i:(N.get(str(i)) or {})
    rew=collections.defaultdict(list)
    for i,v in I.items():
        for x in v.get("questRewards",[]):
            if i in it and it[i][1]>=2 and v.get("class") in(2,4): rew[str(x)].append((it[i][1],it[i][0]))
    for v in rew.values(): v.sort(key=lambda t:(-t[0],t[1]))
    def st(k): return Q[k].get("startedBy") or []
    def ok(k):
        v=Q.get(k)
        if not v or k in bl: return False
        r=v.get("requiredRaces")
        if r and not r&MASK[F]: return False
        ns=(st(k)+[None])[0] or []
        fr=[nz(n).get("friendlyToFaction") for n in ns if str(n) in N]
        if fr and all(x and F[0] not in x for x in fr): return False
        return True
    def spawnd(e):  # dungeon di un npc/oggetto, solo se compare solo in dungeon
        zs=set(map(int,(e.get("spawns") or {}).keys())) if isinstance(e.get("spawns"),dict) else set()
        if not zs and e.get("zoneID"): zs={e["zoneID"]}
        ds={dun(z) for z in zs}
        return ds.pop() if len(ds)==1 else None
    def where(k):
        v=Q[k];c=collections.Counter()
        ob=(v.get("objectives") or [])+[None]*6
        for e in ob[0] or []:
            if e: c[spawnd(nz(e[0] if not isinstance(e[0],list) else e[0][0]))]+=1
        for e in ob[1] or []:
            if e: c[spawnd(O.get(str(e[0]),{}))]+=1
        for e in ob[2] or []:
            if not e: continue
            x=I.get(str(e[0]),{});s={spawnd(nz(n)) for n in x.get("npcDrops",[])}|{spawnd(O.get(str(n),{})) for n in x.get("objectDrops",[])}
            if len(s)==1: c[s.pop()]+=1
        for e in ob[4] or []:
            if e and isinstance(e[0],list):
                for n in e[0][:1]: c[spawnd(nz(n))]+=1
        t=v.get("triggerEnd")
        if t and len(t)>1 and isinstance(t[1],dict):
            for z in t[1]: c[dun(int(z))]+=1
        c.pop(None,None)
        return c.most_common(1)[0][0] if c else None
    npc_in=lambda k,f:next((d for g in (Q[k].get(f) or []) for n in (g or []) for d in [spawnd(nz(n)) or None] if d),None)
    D={};unk=[]
    for k,v in Q.items():
        if not ok(k) or v.get("specialFlags",0)&1: continue
        z=v.get("zoneOrSort",0)
        if z in BG or raidz(z): continue
        d=dun(z) if z>0 else None
        if d is None and tg.get(k)==81 or d is None and where(k) and tg.get(k)==62:
            d=where(k) or npc_in(k,"finishedBy") or npc_in(k,"startedBy")
            if d is None: unk.append(k)
        elif d is None and where(k): d=where(k)
        if d: D[k]=d
    gear=lambda k:[r for r in rew.get(k,[]) if r[0]>=3]
    B={k for k in Q if ok(k) and any(r[0]==3 for r in rew.get(k,[])) and not Q[k].get("specialFlags",0)&1 and Q[k].get("zoneOrSort") not in BG and not raidz(Q[k].get("zoneOrSort",0))}
    def pre(k):
        v=Q[k];o=[str(x) for x in v.get("preQuestGroup",[]) if x and x>0 and ok(str(x))]
        s=[str(x) for x in v.get("preQuestSingle",[]) if x and x>0 and ok(str(x))]
        if len(s)>1:
            gen=[x for x in s if not Q[x].get("requiredClasses") or Q[x].get("requiredClasses")==v.get("requiredClasses")]
            gr=[x for x in gen if (Q[x].get("requiredRaces") or MASK[F])&MASK[F]==(v.get("requiredRaces") or MASK[F])&MASK[F]]
            if gr: s=[min(gr,key=lambda x:(x not in D and x not in B,int(x)))]
        p=v.get("parentQuest")
        if p and p>0 and ok(str(p)): o.append(str(p))
        return list(dict.fromkeys(o+s))
    memo={}
    def chain(k,seen=()):
        if k in memo: return memo[k]
        out=[]
        for p in pre(k):
            if p in seen or p==k: continue
            for x in chain(p,seen+(k,)):
                if x not in out: out.append(x)
        out=[x for x in out if x!=k]+[k]
        if not seen: memo[k]=out
        return out
    def deliver(k):
        v=Q[k];return not any(v.get("objectives") or []) and not v.get("triggerEnd") and not v.get("requiredSourceItems")
    def tagc(k):
        c=Q[k].get("requiredClasses") or 0
        n=[b for a,b in CL.items() if c&a]
        return "" if not c or len(n)>=8 else "[A %s]"%",".join(n)
    def note(k):
        v=Q[k];o=[]
        if v.get("requiredSkill"): o.append("requires %s %s"%(SK.get(v["requiredSkill"][0],"a profession"),v["requiredSkill"][1]))
        m=v.get("requiredMinRep")
        if m and (m[1] or 0)>0: o.append("requires %s reputation %d"%(FN.get(m[0],""),m[1]))
        if any(ok(str(x)) and x and str(x)!=k for x in v.get("exclusiveTo") or []): o.append("alternative to another quest: skip it if you do not see it")
        s=st(k)
        if len(s)>2 and s[2] and not(s[0] or s[1]): o.append("starts from the item "+clean(I.get(str(s[2][0]),{}).get("name","?")))
        return " (%s)"%"; ".join(o) if o else ""
    def rtxt(k,mn=3):
        r=[x for x in rew.get(k,[]) if x[0]>=mn]
        return ", ".join("|c%s%s|r"%(COL[min(a,5)],clean(n)) for a,n in r)
    lv=lambda k:Q[k].get("requiredLevel") or 1
    QA=lambda k:"%sAccept [QA%s] lvl %d%s"%(tagc(k),k,lv(k),note(k))
    QC=lambda k:None if deliver(k) else "%sComplete [QC%s]"%(tagc(k),k)
    QT=lambda k:"%sTurn in [QT%s]%s"%(tagc(k),k,"  Reward: "+rtxt(k) if gear(k) else "")
    guides=[]
    ini=lambda k:bool(npc_in(k,"startedBy") or (len(st(k))>2 and st(k)[2] and not st(k)[0] and not st(k)[1]))
    byd=collections.defaultdict(list)
    for k,d in D.items(): byd[d].append(k)
    usedC=set()
    for d,ks in byd.items():
        ks=set(ks);need=set(ks)
        # seguito della catena
        for k in list(ks):
            x=k
            for _ in range(12):
                n=str(Q[x].get("nextQuestInChain") or "")
                if n in Q and ok(n) and n not in need and not Q[n].get("specialFlags",0)&1 and D.get(n,d)==d and x in pre(n): need.add(n);x=n
                else: break
        for k in list(need): need|=set(chain(k))
        order=[]
        for k in sorted(need,key=lambda k:(lv(k),int(k))):
            for x in chain(k):
                if x in need and x not in order: order.append(x)
        usedC|=need
        # ondata = quante quest del dungeon vanno consegnate prima
        w={}
        inside=lambda k:k in ks and (not deliver(k) or ini(k))
        def wave(k):
            if k in w: return w[k]
            w[k]=0
            m=0
            for p in pre(k):
                if p in need: m=max(m,wave(p)+(1 if inside(p) else 0))
            w[k]=m;return m
        for k in order: wave(k)
        mx=max(w.values());last=max((w[k] for k in ks),default=0);L=[]
        for i in range(mx+1):
            W=[k for k in order if w[k]==i];inn=[k for k in W if inside(k)];out=[k for k in W if k not in inn]
            # le consegne che dipendono da una quest interna della stessa ondata non esistono: sarebbero nell'ondata dopo
            if out:
                L.append("*%s*"%("Preparation outside the dungeon" if i==0 else "Rest of the chain"))
                left=list(out)
                for t in [k for k in order if k in ks and k not in out]+out:
                    ch=[x for x in chain(t) if x in left]
                    if not ch: continue
                    if t not in ch or len(ch)>1: L.append("%s*Chain: %s* %s"%(tagc(t),clean(Q[t]["name"]),rtxt(t)))
                    for k in ch: L+=[QA(k),QC(k),QT(k)];left.remove(k)
            if inn:
                L.append("*%s*"%("Before you go in" if i==0 else "Part %d: unlocks after the turn-ins"%(i+1)))
                a=[k for k in inn if not ini(k)];b=[k for k in inn if k not in a]
                L+=[QA(k) for k in a];L.append("*Inside: %s*"%d);L+=[QA(k) for k in b]+[QC(k) for k in inn];L.append("*Turn-ins*");L+=[QT(k) for k in inn]
        blu=[k for k in order if gear(k)]
        a=min([lv(k) for k in ks if lv(k)>5] or [1]);z=max(Q[k].get("questLevel") or 1 for k in ks);z=min(60,max(a,z))
        guides.append((a,z,d,"%d dungeon quests, %d in total with their chains. Blue or better rewards: %d quests."%(len(ks),len(order),len(blu)),L,order,True))
    ks=sorted((k for k in unk if Q[k].get("zoneOrSort")!=-344 and k not in usedC),key=lambda k:(lv(k),int(k)))
    L=[];al=[]
    for k in ks:
        if k in al or any(k!=o and k in chain(o) for o in ks): continue
        L.append("%s*Chain: %s* %s"%(tagc(k),clean(Q[k]["name"]),rtxt(k)))
        for x in chain(k):
            if x not in al: L+=[QA(x),QC(x),QT(x)];al.append(x)
    usedC|=set(al);guides.append((min(lv(k) for k in ks),60,"Other dungeon quests","Quests marked as dungeon quests that span several places or have no single one.",L,al,False))
    rest=sorted((k for k in B if k not in usedC),key=lambda k:(lv(k),int(k)))
    bands=[(1,19),(20,29),(30,39),(40,49),(50,60)]
    for a,z in bands:
        ks=[k for k in rest if a<=lv(k)<=z]
        ks=[k for k in ks if not any(k!=o and k in chain(o) for o in ks)]
        if not ks: continue
        L=[];al=[]
        for k in ks:
            ch=[x for x in chain(k) if x not in al]
            L.append("%s*%s* (lvl %d, %d quests) %s"%(tagc(k),clean(Q[k]["name"]),lv(k),len(chain(k)),rtxt(k)))
            for x in ch: L+=[QA(x),QC(x),QT(x)]
            al+=ch
        guides.append((a,z,"Blue quests outside dungeons","Chains (%d) that end with a blue item. Class steps only show for the right class."%len(ks),L,al,False))
    guides.sort(key=lambda g:(g[0],g[1],g[2]))
    miss=[k for k in B if k not in {x for g in guides for x in g[5]}]
    os.makedirs(OUT+"/"+F,exist_ok=True)
    for j,(a,z,t,desc,L,order,isd) in enumerate(guides):
        T=["[GA %s]"%F,"[N%d-%d %s]"%(a,z,t)]
        if j+1<len(guides): T.append("[NX%d-%d %s]"%guides[j+1][:3])
        T.append("[D %s Generated from QuestieDB data (GPLv3) and the Forever 1.60.1 client.]"%desc)
        H=[]
        for x in L:
            if not x: continue
            x=x.rstrip();mm=re.match(r"(\[A [^\]]+\])?(.*)",x,re.S);step="[Q" in x
            if not step: H.append((mm[1] or "",mm[2]));continue
            here=mm[1] or ""
            keep=[h for h in H if h[0]!=here]   # titolo con filtro di classe diverso: riga propria
            T+=[h[0]+h[1] for h in keep];T.append(here+"".join(h[1]+" \\\\" for h in H if h[0]==here)+mm[2]);H=[]
        assert not H,H
        fn="%02d-%02d %s.lua"%(a,z,re.sub(r"[^A-Za-z' ]","",t))
        body="\n".join(T);assert "]=]" not in body
        open(OUT+"/%s/%s"%(F,fn),"w",encoding="utf8",newline="\n").write("Guidelime.registerGuide([=[\n%s\n]=], \"%s\")\n"%(body,G+" "+F));files.append("%s\\%s"%(F,fn))
    print("==",F,"guide",len(guides),"dungeon",len(byd),"blu",len(B),"non coperte",miss,"tag dungeon senza luogo",[(k,Q[k]["name"],Q[k].get("zoneOrSort")) for k in unk])
    for g in guides: print("  %d-%d %-32s %s"%(g[0],g[1],g[2],g[3]))
open(OUT+"/Guidelime_BlueTrail.toc","w",encoding="utf8",newline="\n").write("## Interface: 16001\n## Title: Guidelime - Blue Trail\n## Notes: Guidelime guides: every quest chain that rewards a blue item, plus all dungeon quests.\n## Version: 1.0.0\n## X-License: GPL-3.0\n## Dependencies: Guidelime\n## IconTexture: Interface\\AddOns\\Guidelime_BlueTrail\\Icon\n\n"+"\n".join(files)+"\n")
