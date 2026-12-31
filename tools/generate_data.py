import re,sys,os
A=sys.argv[2];S=sys.argv[1];D=sys.argv[3]
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"generate_guides.py"),encoding="utf8").read();exec(src[:src.index("files=[]")])
w=open(A+"/Pawn_Forever/Weights.lua",encoding="utf8").read();lic=open(A+"/Pawn_Forever/LICENSE.txt",encoding="utf8").read()
o=["--[[ Level 60 weights copied from Pawn Forever 1.4.2 (Weights.lua).\n"+lic.strip()+"\n]]","BISAUTO_PESI60 = {"]
n=0
for c,k,sid,l,mx in re.findall(r'class = "(\w+)", classID = \d+, key = "(\w+)", specID = (\w+), label = "([^"]+)",\s*leveling = \{[^}]*\},\s*max = \{([^}]*)\}',w):
    n+=1;o.append('  %s = { label = "%s", values = {%s} },'%(c+sid if sid!="nil" else c+"_"+k,l,mx))
o.append("}");open(D+"/Pesi60.lua","w",encoding="utf8",newline="\n").write("\n".join(o)+"\n");print("spec",n,w.count("classID ="))
R={}
for F,bit in(("Horde",1),("Alliance",2)):
    q=json.load(open(S+"/qdb_%s.json"%F));Q=q["Quest"];N=q["Npc"]
    for i,v in q["Item"].items():
        if v.get("class") not in(2,4) or i not in it or it[i][1]<2:continue
        for x in map(str,v.get("questRewards",[])):
            z=Q.get(x)
            if not z or x in bl:continue
            r=z.get("requiredRaces")
            if r and not r&MASK[F]:continue
            fr=[(N.get(str(a)) or {}).get("friendlyToFaction") for a in ((z.get("startedBy") or [None])[0] or []) if str(a) in N]
            if fr and all(y and F[0] not in y for y in fr):continue
            zz=z.get("zoneOrSort",0) or 0
            if zz in BG:continue
            nm=z.get("name","");rz=dz.get(zz) or dz.get(par.get(zz))
            if raidz(zz) and rz not in("Molten Core","Onyxia's Lair") or nm=="The Lord of Blackrock":continue
            ONY=nm in("For All To See","Victory for the Alliance","Celebrating Good Times")
            e=R.setdefault((int(i),x),[0,z.get("requiredLevel") or 0,z.get("requiredClasses") or 0,int(zz>0 and bool(raidz(zz)) or tg.get(x)==62 or ONY),z.get("name","?")]);e[0]|=bit
L=["-- Quest rewards from QuestieDB (GPLv3): item, level, faction, classes, raid, quest name","BISAUTO_QUEST = {"]
for (i,x),(f,l,c,ra,nm_) in sorted(R.items()):L.append('  { %d, %d, %d, %d, %d, "%s" },'%(i,max(l,0),f,c,ra,nm_.replace("\\","").replace('"',"'")))
L.append("}");open(D+"/Quest.lua","w",encoding="utf8",newline="\n").write("\n".join(L)+"\n");print("ricompense",len(R),"raid",sum(v[3] for v in R.values()),"max",max(v[1] for v in R.values()))
