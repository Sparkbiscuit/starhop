
import sqlite3,sys,re,json,collections,struct,unicodedata
db,gt=sys.argv[1],sys.argv[2]
c=sqlite3.connect('file:'+db+'?mode=ro',uri=True)
G=json.load(open(gt))
print(type(G), list(G.keys())[:8] if isinstance(G,dict) else len(G))
songs=G
if isinstance(G,dict):
    for k,v in G.items():
        if isinstance(v,list) and v and isinstance(v[0],dict): songs=v
print('gt sample keys',list(songs[0].keys()))
def norm(s):
    s=unicodedata.normalize('NFKD',s).encode('ascii','ignore').decode().lower()
    s=re.sub(r'\(.*?\)|\[.*?\]|feat\..*','',s)
    return re.sub(r'[^a-z0-9]','',s)
def strs(d):
    return [m.decode('utf8','ignore') for m in re.findall(rb'\x08([^\x00]{1,200})\x00',d)]
rows=c.execute("select d.rowid,d.data,i.bpm,i.keySignatureIndex from database2 d join secondaryIndex_mediaItemAnalyzedDataIndex i on i.rowid=d.rowid where d.collection='mediaItemAnalyzedData'").fetchall()
dj={}
for rid,d,bpm,k in rows:
    s=strs(d)
    try:
        t=s[s.index('title')-1]; a=s[s.index('artist')-1]
    except ValueError: continue
    dj[norm(t)]=(norm(a),bpm,k,t)
print('djay parsed',len(dj))
votes=collections.defaultdict(collections.Counter); bp=[]
n=0
for s in songs:
    t=s.get('title') or s.get('name') or ''
    key=s.get('key'); 
    m=dj.get(norm(t))
    if not m: continue
    n+=1
    votes[m[2]][(str(key),'disputed' if s.get('keyDisputed') else 'ok')]+=1
    bp.append((s.get('bpm'),m[1]))
print('matched',n)
for k in sorted(votes): print(k,dict(votes[k]))
print('bpm pairs (truth, djay):',bp)
print('bpm frac integer', c.execute("select sum(abs(bpm-round(bpm))<0.01), count(*) from secondaryIndex_mediaItemAnalyzedDataIndex").fetchone())
print('bpm hist', c.execute("select sum(bpm<90), sum(bpm>=90 and bpm<150), sum(bpm>=150) from secondaryIndex_mediaItemAnalyzedDataIndex").fetchone())
print('yap2',[(e,k) for e,k,d in c.execute('select extension,key,data from yap2')][:40])
# history: sessions sizes & gaps
items=[]
for (d,) in c.execute("select data from database2 where collection='historySessionItems'"):
    s=strs(d)
    try: sess=s[s.index('sessionUUID')-1]
    except ValueError: continue
    i=d.find(b'\x08startTime\x00'); st=struct.unpack('<d',d[i-8:i])[0]
    j=d.find(b'\x08deckNumber\x00'); deck=d[j-1]
    k=d.find(b'\x08duration\x00'); dur=struct.unpack('<f',d[k-4:k])[0]
    items.append((sess,st,deck,dur))
by=collections.defaultdict(list)
for it in items: by[it[0]].append(it)
import statistics
sizes=sorted(len(v) for v in by.values())
gaps=[];alt=0;tot=0;short=0
for v in by.values():
    v.sort(key=lambda x:x[1])
    for a,b in zip(v,v[1:]):
        g=b[1]-a[1]; gaps.append(g); tot+=1; alt+= a[2]!=b[2]; short+= g<30
print('sessions',len(by),'sizes',sizes)
print('gap s median',statistics.median(gaps),'p10',sorted(gaps)[len(gaps)//10],'p90',sorted(gaps)[len(gaps)*9//10],'deck alternates',alt,'/',tot,'gaps<30s',short)
print('gap/duration ratio median',statistics.median([ (b[1]-a[1])/a[3] for v in by.values() for a,b in zip(v,v[1:]) if a[3]>0]))
import datetime
print('time range',datetime.datetime(2001,1,1)+datetime.timedelta(seconds=min(i[1] for i in items)),datetime.datetime(2001,1,1)+datetime.timedelta(seconds=max(i[1] for i in items)))
dt=collections.Counter()
for (d,) in c.execute("select data from database2 where collection='historySessions'"):
    i=d.find(b'\x08deviceType\x00'); dt[d[i-1]]+=1
print('deviceType marker bytes',dt)
osrc=collections.Counter()
for (d,) in c.execute("select data from database2 where collection='historySessionItems'"):
    s=strs(d); osrc[s[s.index('originSourceID')-1]]+=1
print('origin',osrc)
