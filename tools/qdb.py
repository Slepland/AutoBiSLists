import sys,re,base64,zlib,json,struct
S=sys.argv[1]; R=sys.argv[2]; FAC=sys.argv[3]; sys.path.insert(0,S+"/lib")
from lupa.lua51 import LuaRuntime
L=LuaRuntime(encoding=None)
md={};files=[]
for l in open(R+"/QuestieDB_Forever.toc",encoding="utf8"):
    l=l.rstrip("\r\n")
    if l.startswith("## "):
        k,_,v=l[3:].partition(":"); md[k.encode()]=v.strip().encode()
    elif l and not l.startswith("#"): files.append(l.replace("\\","/"))
def cbor(b):
    p=0
    def rd():
        nonlocal p
        i=b[p];p+=1;m=i>>5;a=i&31
        if m==7:
            if a==20:return False
            if a==21:return True
            if a in(22,23):return None
            if a==25:
                h=struct.unpack(">e",b[p:p+2])[0];p+=2;return h
            if a==26:
                h=struct.unpack(">f",b[p:p+4])[0];p+=4;return h
            if a==27:
                h=struct.unpack(">d",b[p:p+8])[0];p+=8;return h
            raise Exception(a)
        if a<24:n=a
        elif a<28:
            z=1<<(a-24);n=int.from_bytes(b[p:p+z],"big");p+=z
        else:n=None
        if m==0:return n
        if m==1:return -1-n
        if m in(2,3):
            s=b[p:p+n];p+=n;return s
        t=L.table()
        if m==4:
            j=1
            while (n is None and b[p]!=255) or (n is not None and j<=n):
                t[j]=rd();j+=1
            if n is None:p+=1
            return t
        if m==5:
            j=0
            while (n is None and b[p]!=255) or (n is not None and j<n):
                k=rd();t[k]=rd();j+=1
            if n is None:p+=1
            return t
        if m==6:return rd()
    return rd()
g=L.globals()
g.PYMD=lambda a,k: md.get(k)
g.PYB64=lambda s: base64.b64decode(s+b"="*(-len(s)%4))
def dec(s,m=None):
    for w in(15,-15,31):
        try:return zlib.decompress(s,w)
        except zlib.error:pass
    raise Exception("dec")
g.PYDEC=dec; g.PYCBOR=cbor
L.execute(b'''
C_AddOns={GetAddOnMetadata=function(a,k) return PYMD(a,k) end}
C_EncodingUtil={DecodeBase64=function(s) return PYB64(s) end,DecompressString=function(s,m) return PYDEC(s) end,DeserializeCBOR=function(s) return PYCBOR(s) end}
function GetLocale() return "enUS" end function UnitFactionGroup() return FAC,FAC end
function UnitClassBase() return "SHAMAN",7 end function UnitClass() return "Shaman","SHAMAN",7 end
function UnitRace() return "Orc","Orc",2 end function GetBuildInfo() return "1.60.1","71619","",16001 end
WOW_PROJECT_ID=0 function wipe(t) for k in pairs(t) do t[k]=nil end return t end
function debugprofilestop() return 0 end function GetTime() return 0 end
function CreateFrame() return setmetatable({},{__index=function() return function() end end}) end
SlashCmdList={} bit={band=function(a,b) local r,p=0,1 while a>0 and b>0 do if a%2==1 and b%2==1 then r=r+p end a=math.floor(a/2) b=math.floor(b/2) p=p*2 end return r end}
function bit.bor(a,b) local r,p=0,1 while a>0 or b>0 do if a%2==1 or b%2==1 then r=r+p end a=math.floor(a/2) b=math.floor(b/2) p=p*2 end return r end
strsplit=nil tinsert=table.insert
''')
g[b"FAC"]=FAC.encode()
ns=L.table()
for f in files:
    src=open(R+"/"+f,"rb").read()
    if src.startswith(b"\xef\xbb\xbf"): src=src[3:]
    fn,err=(L.eval(b"function(s,n) return loadstring(s,n) end"))(src,("@"+f).encode()) if True else 0, None
    if isinstance(fn,tuple): fn,err=fn
    if fn is None: print("SYN",f,err);continue
    try: fn(b"QuestieDB",ns)
    except Exception as e: print("ERR",f,str(e)[:300])
def py(v,d=0):
    if isinstance(v,bytes): return v.decode("utf8","replace")
    if hasattr(v,"items"):
        it=list(v.items())
        if all(isinstance(k,(int,float)) for k,_ in it):
            m=int(max([k for k,_ in it],default=0))
            if m<=max(64,len(it)*4):
                a=[None]*m
                for k,x in it:a[int(k)-1]=py(x)
                return a
        return {str(py(k)):py(x) for k,x in it}
    return v
out={}
for ent in ["Quest","Item","Npc","Object"]:
    e=ns[ent.encode()]; names=[k.decode() for k in e[b"meta"][b"keys"].keys()]
    if ent=="Npc" : names=[n for n in names if n in("name","zoneID","spawns","friendlyToFaction","minLevel","maxLevel","rank","questStarts","questEnds")]
    if ent=="Object": names=[n for n in names if n in("name","zoneID","spawns")]
    ids=[int(x) for x in e[b"GetAllIds"]().values()]; d={}
    get=e[b"Get"]
    for i in ids:
        r={}
        for n in names:
            v=py(get(i,n.encode()))
            if v not in(None,0,[],""): r[n]=v
        d[i]=r
    out[ent]=d; print(ent,len(d))
json.dump(out,open(S+"/qdb_"+FAC+".json","w"))
