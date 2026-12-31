import sys,struct,json
S=sys.argv[1];b=open(S+"/itemsparse.db2","rb").read()
h=struct.unpack("<9I2H7I",b[136:136+68]);rc,fc,rs,sts,th,lh,mn,mx,loc,fl,idf,tfc,bo,lc,fsi,cds,pds,sc=h
print(h,hex(lh));p=204;secs=[struct.unpack("<QIIIIIIII",b[p+i*40:p+i*40+40]) for i in range(sc)]
rec={}
for t,fo,n,ss,ore,ils,rel,omc,cc in secs:
    if t and not any(b[fo:fo+200]):continue
    p=ore;ids=struct.unpack("<%dI"%(ils//4),b[p:p+ils]);p+=ils
    cp=[struct.unpack("<II",b[p+8*i:p+8*i+8]) for i in range(cc)];p+=8*cc
    om=[struct.unpack("<IH",b[p+6*i:p+6*i+6]) for i in range(omc)];p+=6*omc
    p2=p; a=struct.unpack("<%dI"%omc,b[p:p+4*omc])
    k=ids if ils else a
    for i,(o,s) in zip(k,om):
        if any(b[o:o+s]):rec[i]=b[o:o+s]
    for n1,o1 in cp:
        if o1 in rec:rec[n1]=rec[o1]
print(len(rec),len(secs))
def split(r):
    p=0;st=[]
    for _ in range(5):
        e=r.index(b"\0",p);st.append(r[p:e].decode("utf8","replace"));p=e+1
    return st,r[p:]
P={}
for i,r in rec.items():
    try:P[i]=split(r)
    except ValueError:pass
from collections import Counter
print(Counter(len(x[1]) for x in P.values()).most_common(5))
for i in (19019,2589,873,1121,6948): print(i,P[i][0],P[i][1].hex()) if i in P else print(i,None)
# qualita' note Classic
K={6948:1,2589:1,2592:1,4306:1,19019:5,17182:5,18832:4,19364:4,17076:4,16866:4,871:4,2244:4,1121:3,873:3,2933:2,6414:3,6324:3,7717:3,12590:4,11684:4,13262:4,10328:3,7786:2,2575:1,117:1,159:1,769:1,4865:0,4867:0,5571:1,14047:1,8952:1,12784:4,13505:4,2059:3,6341:3,1155:3,776:3,2271:3,10413:3,6627:3,6642:3}
K={k:v for k,v in K.items() if k in P}
L=min(len(P[k][1]) for k in K)
sc=[(sum(P[k][1][o]==v for k,v in K.items()),o) for o in range(L)]
sc.sort(reverse=True);print(len(K),L,sc[:4]);o=sc[0][1]
print("diff",[(k,P[k][0][-1] or P[k][0],v,P[k][1][o]) for k,v in K.items() if P[k][1][o]!=v])
print(Counter(x[1][o] for x in P.values()))
json.dump({i:[(x[0][4] or x[0][0]),x[1][o],x[1].hex()] for i,x in P.items()},open(S+"/items.json","w"))
