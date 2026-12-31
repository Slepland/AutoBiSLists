import sys,json,re
S,A=sys.argv[1:3];sys.path.insert(0,S+"/lib")
from lupa.lua51 import LuaRuntime
L=LuaRuntime()
L.execute(r'''
M={} QuestieLoader={}
function QuestieLoader:ImportModule(n) M[n]=M[n] or setmetatable({private={}},{__index=function(t,k) return nil end}) return M[n] end
QuestieLoader.CreateModule=QuestieLoader.ImportModule
local E=QuestieLoader:ImportModule("Expansions") E.Era=1 E.Tbc=2 E.Wotlk=3 E.Cata=4 E.MoP=5 E.Current=1
Questie={IsForever=true,Debug=function() end}
M.l10n=setmetatable({private={}},{__call=function(s,x) return x end})
''')
def run(f): 
    L.eval("function(s,n) local f,e=loadstring(s,n) if not f then error(e) end f('Questie',{}) end")(open(A+"/Questie/Database/Corrections/"+f,encoding="utf8").read(),f)
run("ContentPhases/ContentPhases.lua")
for x in("Anniversary","BurningCrusade","Forever","MistsOfPandaria","SeasonOfDiscovery","SeasonOfMastery"):
    run("ContentPhases/%s.lua"%x)
run("QuestieQuestBlacklist.lua");run("questTagInfoCorrections.lua")
r=L.eval("M.QuestieQuestBlacklist:Load()")
bl={int(k):v if isinstance(v,(bool,str)) else True for k,v in r.items() if v}
L.execute("M.QuestieDB.private.InitializeQuestTagInfoCorrections()")
tg={int(k):v[1] for k,v in L.eval("M.QuestieDB.private.questTagCorrections").items()}
print(len(bl),len(tg));print([k for k,v in bl.items() if isinstance(v,str)][:10])
json.dump([bl,tg],open(S+"/bl.json","w"))
