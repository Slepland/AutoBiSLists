import sys,glob,struct,zlib,os
S,D,ENC,ROOTC=sys.argv[1:5]
idx={}
best={}
for f in glob.glob(D+"/data/*.idx"):
    n=os.path.basename(f);b=int(n[:2],16);v=int(n[2:10],16)
    if v>best.get(b,(-1,))[0]:best[b]=(v,f)
for v,f in best.values():
    b=open(f,"rb").read()
    hl=struct.unpack("<I",b[:4])[0]
    p=(8+hl+15)&~15
    n=struct.unpack("<I",b[p:p+4])[0];p+=8
    for i in range(p,p+n//18*18,18):
        o=int.from_bytes(b[i+9:i+14],"big")
        idx[b[i:i+9]]=(o>>30,o&0x3fffffff,struct.unpack("<I",b[i+14:i+18])[0])
print("idx",len(idx))
def blte(b):
    assert b[:4]==b"BLTE",b[:8]
    h=struct.unpack(">I",b[4:8])[0]
    if h==0: ch=[(len(b)-8,0)];p=8
    else:
        c=int.from_bytes(b[9:12],"big");ch=[struct.unpack(">II",b[12+i*24:20+i*24]) for i in range(c)];p=h
    out=[]
    for cs,ds in ch:
        d=b[p:p+cs];p+=cs;t=d[:1]
        if t==b"N":out.append(d[1:])
        elif t==b"Z":out.append(zlib.decompress(d[1:]))
        elif t==b"E":print("encrypted chunk",ds);out.append(b"\0"*ds)
        else:raise Exception(t)
    return b"".join(out)
def ekey(k):
    a,o,s=idx[k[:9]]
    with open(D+"/data/data.%03d"%a,"rb") as f:f.seek(o);b=f.read(s)
    return blte(b[30:])
e=ekey(bytes.fromhex(ENC));assert e[:2]==b"EN"
cl,el=e[3],e[4];cp=struct.unpack(">H",e[5:7])[0]*1024;cc=struct.unpack(">I",e[9:13])[0];es=struct.unpack(">I",e[18:22])[0]
base=22+es+cc*32;enc={}
def look(ck):
    for i in range(cc):
        p=base+i*cp
        # pagine ordinate: salto rapido
        if i+1<cc and e[22+es+(i+1)*32:22+es+(i+1)*32+16]<=ck:continue
        q=p
        while q<p+cp and e[q]:
            n=e[q]
            if e[q+6:q+22]==ck:return [e[q+22+j*16:q+38+j*16] for j in range(n)]
            q+=22+n*16
        return []
def content(ck):
    for k in look(ck):
        if k[:9] in idx:return ekey(k)
    raise Exception("missing "+ck.hex())
r=content(bytes.fromhex(ROOTC));print("root",len(r),r[:32].hex())
hs,ver,tot,named=struct.unpack("<IIII",r[4:20]);p=hs
want={1572924:"itemsparse"};found={}
while p<len(r):
    if ver==2:
        n,loc,c1,c2,c3=struct.unpack("<IIIIB",r[p:p+17]);cf=c1|c2|(c3<<17);p+=17
    else: n,cf,loc=struct.unpack("<III",r[p:p+12]);p+=12
    ds=struct.unpack("<%di"%n,r[p:p+4*n]);p+=4*n;ck=p;p+=16*n
    if not cf&0x10000000:p+=8*n
    f=-1
    for i,d in enumerate(ds):
        f+=d+1
        if f in want:found.setdefault(f,[]).append((loc,cf,r[ck+16*i:ck+16*i+16]))
print("ver",ver,{k:[(hex(a),hex(b),c.hex()) for a,b,c in v] for k,v in found.items()})
for f,v in found.items():
    for loc,cf,ck in v:
        if loc&2 or len(v)==1:
            try:b=content(ck)
            except Exception as x:print(x);continue
            open(S+"/"+want[f]+".db2","wb").write(b);print(want[f],len(b),b[:4],b[8:60]);break
