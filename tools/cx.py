import sys,glob,struct,zlib,os,pickle
S=os.path.dirname(os.path.abspath(__file__));D="Data"
def init():
    K=[l.split("|") for l in open(".build.info") if "wowf" in l][0][2]
    cfg=dict(l.strip().split(" = ",1) for l in open(D+"/config/%s/%s/%s"%(K[:2],K[2:4],K)) if " = " in l)
    best={}
    for f in glob.glob(D+"/data/*.idx"):
        n=os.path.basename(f);b=int(n[:2],16);v=int(n[2:10],16)
        if v>best.get(b,(-1,))[0]:best[b]=(v,f)
    idx={}
    for v,f in best.values():
        b=open(f,"rb").read();p=(8+struct.unpack("<I",b[:4])[0]+15)&~15
        n=struct.unpack("<I",b[p:p+4])[0];p+=8
        for i in range(p,p+n//18*18,18):
            o=int.from_bytes(b[i+9:i+14],"big");idx[b[i:i+9]]=(o>>30,o&0x3fffffff,struct.unpack("<I",b[i+14:i+18])[0])
    return cfg,idx
cfg,idx=init()
def blte(b):
    h=struct.unpack(">I",b[4:8])[0]
    if h==0:ch=[(len(b)-8,0)];p=8
    else:
        c=int.from_bytes(b[9:12],"big");ch=[struct.unpack(">II",b[12+i*24:20+i*24]) for i in range(c)];p=h
    out=[]
    for cs,ds in ch:
        d=b[p:p+cs];p+=cs;t=d[:1]
        out.append(d[1:] if t==b"N" else zlib.decompress(d[1:]) if t==b"Z" else b"\0"*ds)
    return b"".join(out)
def ekey(k):
    a,o,s=idx[k[:9]]
    with open(D+"/data/data.%03d"%a,"rb") as f:f.seek(o);b=f.read(s)
    return blte(b[30:])
e=ekey(bytes.fromhex(cfg["encoding"].split()[1]))
cp=struct.unpack(">H",e[5:7])[0]*1024;cc=struct.unpack(">I",e[9:13])[0];es=struct.unpack(">I",e[18:22])[0];ix=22+es;base=ix+cc*32
import bisect
firsts=[e[ix+i*32:ix+i*32+16] for i in range(cc)]
def content(ck):
    i=bisect.bisect_right(firsts,ck)-1;q=base+i*cp;end=q+cp
    while q<end and e[q]:
        n=e[q]
        if e[q+6:q+22]==ck:
            for j in range(n):
                k=e[q+22+j*16:q+38+j*16]
                if k[:9] in idx:return ekey(k)
            return None
        q+=22+n*16
    return None
r=content(bytes.fromhex(cfg["root"]))
def root():
    p=struct.unpack("<I",r[4:8])[0];m={}
    while p<len(r):
        n,loc,c1,c2,c3=struct.unpack("<IIIIB",r[p:p+17]);cf=c1|c2|(c3<<17);p+=17
        ds=struct.unpack("<%di"%n,r[p:p+4*n]);p+=4*n;ck=p;p+=16*n
        if not cf&0x10000000:p+=8*n
        if not loc&2:continue
        f=-1
        for i,d in enumerate(ds):
            f+=d+1
            m.setdefault(f,[]).append(ck+16*i)
    return m
R=root()
def fid(f):
    for o in R.get(f,[]):
        b=content(r[o:o+16])
        if b:return b
def db2(b):
    h=struct.unpack("<9I2H7I",b[136:204]);rc,fc,rs,sts,th,lh,mn,mx,loc,fl,idf,tfc,bo,lc,fsi,cds,pds,sc=h
    p=204;secs=[struct.unpack("<QIIIIIIII",b[p+i*40:p+i*40+40]) for i in range(sc)];p+=40*sc+4*tfc
    fs=[struct.unpack("<HHIIIII",b[p+24*i:p+24*i+24]) for i in range(fsi//24)];p+=fsi
    pal=b[p:p+pds];p+=pds;com=b[p:p+cds];po=co=0;info=[]
    for f in fs:
        d=None
        if f[3] in(3,4):d=pal[po:po+f[2]];po+=f[2]
        elif f[3]==2:
            d={struct.unpack("<I",com[i:i+4])[0]:struct.unpack("<I",com[i+4:i+8])[0] for i in range(co,co+f[2],8)};co+=f[2]
        info.append((f,d))
    out={};tot=sum(s[2]*rs for s in secs);recoff=0;rels={}
    strt=b"".join(b[s[1]+s[2]*rs:s[1]+s[2]*rs+s[3]] for s in secs)
    for s in secs:
        q=s[1];q2=q+s[2]*rs+s[3];ids=struct.unpack("<%dI"%(s[5]//4),b[q2:q2+s[5]]);q2+=s[5]
        cps=[struct.unpack("<II",b[q2+8*i:q2+8*i+8]) for i in range(s[8])];q2+=8*s[8]+6*s[7]
        rel={}
        if s[6]:
            n=struct.unpack("<I",b[q2:q2+4])[0]
            for i in range(n):
                v,j=struct.unpack("<II",b[q2+12+8*i:q2+20+8*i]);rel[j]=v
        enc=s[0] and not any(b[q:q+min(s[2]*rs,400)])
        if enc: recoff+=s[2]*rs;continue
        for i in range(s[2]):
            rec=b[q+i*rs:q+i*rs+rs];big=int.from_bytes(rec,"little");row=[]
            for (o,sz,ad,ty,a1,a2,a3),d in info:
                if ty==0:
                    n=sz//32 if sz>32 and sz%32==0 else 1;w=sz//n
                    x=[big>>(o+k*w)&((1<<w)-1) for k in range(n)];row.append((x if n>1 else x[0],o))
                else:
                    x=big>>o&((1<<sz)-1) if sz else 0
                    if ty==5 and x>>(sz-1):x-=1<<sz
                    if ty==3:x=struct.unpack("<I",d[4*x:4*x+4])[0]
                    if ty==4:x=list(struct.unpack("<%dI"%a3,d[4*a3*x:4*a3*(x+1)]))
                    row.append((x,o))
            id_=ids[i] if ids else row[idf][0]
            row=[(info[k][1].get(id_,info[k][0][4]) if info[k][0][3]==2 else v,o) for k,(v,o) in enumerate(row)]
            out[id_]=(row,recoff+i*rs,rel.get(i))
        recoff+=s[2]*rs
        for a,c in cps:
            if c in out:out[a]=out[c]
    def st(row,ro,k):
        v,o=row[k];z=ro+o//8+v-tot
        return strt[z:strt.index(b"\0",z)].decode("utf8","replace") if 0<=z<len(strt) else "?"
    return out,st,(th,hex(lh),rc,fc,rs,idf,[(f[1],f[3]) for f in fs])
