from pathlib import Path
import json,struct,subprocess,sys,re,concurrent.futures
ROOT=Path(__file__).resolve().parents[1]
WORK=ROOT/'work/rebuild'
OLD=ROOT.parent/'LE1 Weapon Audio Restoration/work'
WW=OLD/'tools/wwiser-v20260808-silencefix/wwiser.pyz'
def wid(name):
    h=2166136261
    for b in name.lower().encode('ascii'):h=((h*16777619)&0xffffffff)^b
    return h
def chunks(data):
    pos=0
    while pos<len(data):
        tag,n=struct.unpack_from('<4sI',data,pos)
        if pos+8+n>len(data):raise ValueError('invalid chunk')
        yield tag,data[pos+8:pos+8+n]
        pos+=8+n
def objects(data):
    pos=4
    for _ in range(struct.unpack_from('<I',data)[0]):
        typ,n,key=struct.unpack_from('<BII',data,pos)
        yield typ,key,data[pos+9:pos+5+n]
        pos+=5+n
    assert pos==len(data)
def parse(bank):
    path=Path(bank['file'])
    raw=dict(chunks(path.read_bytes()))
    ids={k for typ,k,_ in objects(raw[b'HIRC']) if typ==4}
    return path,ids
def process(args):
    key,path,ids=args
    folder=WORK/'graphs'/key
    folder.mkdir(parents=True,exist_ok=True)
    xml=folder/'bank.xml'
    if not xml.exists():subprocess.run([sys.executable,str(WW),'-d','xml','-dn',str(xml.with_suffix('')),'-g','-go',str(folder),str(path)],capture_output=True,check=True)
    return key, str(path),ids
if __name__=='__main__':
    x=json.loads((WORK/'inventory.json').read_text(encoding='utf-8-sig')); jobs={}; mapped={}
    for a in x:
        if a['game']!='ME3':continue
        for b in a['banks']:
            path,ids=parse(b)
            for e in a['events']:
                name=e['name'].split('.')[-1]
                if not re.search(r'^Play_wep_(p|np)_',name,re.I) or wid(name) not in ids:continue
                key=path.parent.parent.name+'-'+path.parent.name+'-'+path.stem.split('.')[0]
                jobs[key]=(key,path,list(ids))
                mapped.setdefault(Path(a['file']).stem,[]).append(dict(name=name,id=wid(name),key=key,bank=str(path)))
    with concurrent.futures.ThreadPoolExecutor(6) as pool:list(pool.map(process,jobs.values()))
    (WORK/'source-events.json').write_text(json.dumps(mapped,indent=2))
    print(len(jobs),'banks',len(mapped),'source packages')
