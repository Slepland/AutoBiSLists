import json,sys,struct,collections
S=sys.argv[1];b=open(S+"/dbc.bin","rb").read();q=json.load(open(S+"/qdb_Horde.json"));it=json.load(open(S+"/items.json"))
print(struct.unpack("<4sII",b[:12]));p=44;st=collections.Counter();hot={};dele=set()
while p<len(b):
    m,reg,push,uid,th,rid,sz,s=struct.unpack("<4siiIIIIB",b[p:p+29]);assert m==b"XFTH";d=b[p+32:p+32+sz];p+=32+sz
    if th!=2442913102:continue
    st[s]+=1
    if s==1 and sz:
        x=0;t=[]
        for _ in range(5):
            e=d.index(b"\0",x);t.append(d[x:e].decode("utf8","replace"));x=e+1
        r=d[x:]
        hot[str(rid)]=(push,t[4] or t[0],r)
        dele.discard(str(rid))
    elif s in(2,):dele.add(str(rid))
print(st,len(hot),collections.Counter(len(v[2]) for v in hot.values()).most_common(6))
off=int(sys.argv[2])
for i,(a,n,r) in hot.items(): it[i]=[n,r[off],r.hex()]
rw={i:v for i,v in q["Item"].items() if v.get("questRewards")}
mi=[i for i in rw if i not in it];print("mancanti",len(mi),"cancellati",len([i for i in mi if i in dele]),[(i,rw[i]["name"],rw[i].get("itemLevel")) for i in mi][:80])
for i in("6505","6504","10410","873","9449","7713","2042","1121"):print(i,it.get(i,[None,None])[:2])
print(collections.Counter(it[i][1] for i in rw if i in it))
json.dump(it,open(S+"/items2.json","w"))
