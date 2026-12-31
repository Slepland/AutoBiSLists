import sys,json;S=sys.argv[1];sys.path.insert(0,S)
from cx import *
o,st,inf=db2(fid(841626));print(inf);ks=(25,16977,9588,11824);[print(k,[v for v,_ in o[k][0]]) for k in ks if k in o]
json.dump({i:[v for v,_ in x[0]] for i,x in o.items()},open(S+"/itemcls.json","w"))
