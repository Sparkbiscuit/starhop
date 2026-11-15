
import sqlite3,sys,re,collections
db=sys.argv[1]
c=sqlite3.connect('file:'+db+'?mode=ro',uri=True)
def show(coll,n=1,mask=True):
    rows=c.execute("select rowid,key,data,length(metadata) from database2 where collection=? limit ?",(coll,n)).fetchall()
    for rid,key,d,ml in rows:
        print('==',coll,'keylen',len(key),'len',len(d),'meta',ml)
        # hexdump w/ ascii, masking letters in long strings
        out=[]
        for i in range(0,min(len(d),420),16):
            ch=d[i:i+16]
            out.append('%04x  %-48s %s'%(i,' '.join('%02x'%b for b in ch),''.join(chr(b) if 32<=b<127 else '.' for b in ch)))
        print('\n'.join(out))
show('mediaItemAnalyzedData',2)
show('mediaItemTitleIDs',1)
show('historySessionItems',1)
show('historySessions',1)
show('globalMediaItemLocations',1)
# field name census: ascii tokens preceded by 0x08? just regex identifiers
for coll in ['mediaItemAnalyzedData','mediaItemTitleIDs','historySessionItems','historySessions','globalMediaItemLocations','mediaItemUserData']:
    cnt=collections.Counter()
    for (d,) in c.execute("select data from database2 where collection=?",(coll,)):
        for m in set(re.findall(rb'[A-Za-z][A-Za-z0-9_]{3,40}(?=\x00)',d)):
            cnt[m.decode()]+=1
    # only show tokens appearing in >=30% of records (field names, not content)
    tot=c.execute("select count(*) from database2 where collection=?",(coll,)).fetchone()[0]
    print('##',coll,tot,[(k,v) for k,v in cnt.most_common(60) if v>=max(2,0.3*tot)])
# key formats
for coll in ['mediaItemAnalyzedData','mediaItemTitleIDs','historySessionItems','globalMediaItemLocations']:
    ks=[k for (k,) in c.execute("select key from database2 where collection=? limit 300",(coll,))]
    pats=collections.Counter(re.sub(r'[0-9a-f]','h',re.sub(r'[A-Z]','H',k))[:60] for k in ks)
    print('keys',coll,pats.most_common(3))
# are analyzed keys == titleID keys?
a=set(k for (k,) in c.execute("select key from database2 where collection='mediaItemAnalyzedData'"))
t=set(k for (k,) in c.execute("select key from database2 where collection='mediaItemTitleIDs'"))
l=set(k for (k,) in c.execute("select key from database2 where collection='globalMediaItemLocations'"))
print('analyzed∩title',len(a&t),'analyzed∩loc',len(a&l),len(a),len(t),len(l))
# ISRC coverage
n=0
for (d,) in c.execute("select data from database2 where collection='mediaItemTitleIDs'"):
    if re.search(rb'[A-Z]{2}[A-Z0-9]{3}[0-9]{7}',d): n+=1
print('titleIDs with ISRC-like',n)
# source schemes in locations
cnt=collections.Counter()
for (d,) in c.execute("select data from database2 where collection='globalMediaItemLocations'"):
    for m in re.findall(rb'(file|com\.apple\.[a-zA-Z.]+|applemusic|spotify|tidal|beatport|soundcloud|music)[:/]',d): cnt[m.decode()]+=1
print('loc schemes',cnt.most_common(10))
print('yap2',[(e,k,len(d) if d else 0) for e,k,d in c.execute('select extension,key,data from yap2')][:40])
print('bpm frac integer', c.execute("select sum(abs(bpm-round(bpm))<0.01), count(*) from secondaryIndex_mediaItemAnalyzedDataIndex").fetchone())
print('mediaItemIndex', c.execute("select count(*), sum(bpm is not null), sum(musicalKeySignatureIndex is not null) from secondaryIndex_mediaItemIndex").fetchone())
