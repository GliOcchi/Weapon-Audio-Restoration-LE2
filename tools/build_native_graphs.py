"""Append isolated LE3 fire graphs to the LE2 standard weapon bank."""
from collections import defaultdict
from pathlib import Path
import argparse, json, struct, hashlib, xml.etree.ElementTree as ET
from trace_rebuild import ROOT,WORK,OLD,wid,chunks,objects
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--n8', action='store_true', help='Build the N8 compatibility bank separately')
parser.add_argument('--n8-patch', action='store_true', help='Build the integrated N8 bank with cadence-matched LE3 voices and tails')
parser.add_argument('--output', type=Path, help='Write the bank and route reports to a separate build directory')
args = parser.parse_args()
if args.n8 and args.n8_patch:
    parser.error('Choose one N8 build')
n8 = args.n8 or args.n8_patch
destination = args.output or (ROOT / 'work/n8-tails' if args.n8_patch else ROOT / 'work/n8-compat' if n8 else WORK)
P=lambda n:struct.pack('<I',n)
def packobj(t,k,d):return bytes([t])+P(4+len(d))+P(k)+d
def media(ch):
    data=ch.get(b'DATA',b'')
    return {k:data[o:o+n] for k,o,n in struct.iter_unpack('<III',ch.get(b'DIDX',b''))}
def readjson(p):return json.loads(p.read_text(encoding='utf-8-sig'))
inv=readjson(WORK/'inventory.json')
srcs=defaultdict(list)
for row in inv:
    if row['game']=='ME3':srcs[Path(row['file']).stem.lower()].append(row)
guns={}
for g in readjson(ROOT/'work/indexes/vanilla-weapon-identities.json'):
    guns[g['class'].split('.')[-1]]=Path(g['le3_candidate_package']).stem
for dest,src in {
'CollectorAssaultRifle_Player':'AssaultRifle_Collector','TacticalMachinePistol':'SMG_Locust','DesertAssaultRifle':'AssaultRifle_Mattock','LaserPistol':'Pistol_Phalanx','CerberusShotgun':'Shotgun_Eviscerator','IncisorSniperRifle':'SniperRifle_Incisor','BlackWidow':'SniperRifle_BlackWidow','Crusader':'Shotgun_Crusader','Disciple':'Shotgun_Disciple','Eagle':'Pistol_Eagle','Harrier':'AssaultRifle_Cerb_GUN01','Hornet':'SMG_Hornet','Hurricane':'SMG_Hurricane','Indra':'SniperRifle_Indra','Lancer':'AssaultRifle_Lancer','Paladin':'Pistol_Ivory','Valiant':'SniperRifle_Valiant','Valkyrie':'AssaultRifle_Valkyrie','Witcher':'Shotgun_Striker','Cerberus_Harrier':'AssaultRifle_Cerb_GUN01','Cerberus_Hornet':'SMG_Hornet','Cerberus_Talon':'Pistol_Talon','Cerberus_Raptor':'SniperRifle_Raptor','GethSMG':'SMG_Geth_GUN01','Phaeston':'AssaultRifle_Cobra','GethShotgun':'Shotgun_Geth'
}.items():guns['Default__SFXWeapon_'+dest]='SFXWeapon_'+src
guns["Default__SFXHeavyWeapon_Typhoon"]="SFXWeapon_AssaultRifle_LMG_GUN02"
basepath=next((OLD/'le2-comparison-20261120/vanilla-standard').glob('*.bnk'))
base=dict(chunks(basepath.read_bytes()))
targetid=struct.unpack_from('<I',base[b'BKHD'],4)[0]
allobj={i:(t,p) for t,i,p in objects(base[b'HIRC'])}
allmedia=media(base)
# Keep stock IDs intact. Imported player/NPC layers often contain the exact
# same encoded sample; each distinct byte sequence only needs one media ID.
imported_media_ids={}
native=readjson(OLD/'le2-comparison-20261120/le2-init/banks.json')[0]
buses={int(o['ID']) for o in native['hirc'] if o['Type'] in ['AudioBus','MotionBus']}
assert 3043617976 in buses
seen=set(allobj)|set(allmedia)
def new(label):
    key=wid('war3_'+label)
    if key in seen:raise ValueError('ID collision '+label)
    seen.add(key)
    return key
global_media=defaultdict(set)
for file in list((WORK/'banks/ME3').rglob('*.bnk'))+list((OLD/'player-audit-v2/sources').glob('*/*.bnk')):
    for key,data in media(dict(chunks(file.read_bytes()))).items():global_media[key].add(data)
prime_source=OLD/'le2-comparison-20261120/geth-prime'
# The Prime firing bank references these four memory samples from Generic Explosions.
for media_id in (18165382,29248994,169693777,178231):
    payload,=prime_source.glob(f'{media_id}-*.wem')
    global_media[media_id].add(payload.read_bytes())
# LE3 puts these transients in the start event, separate from the per-shot room tail.
dry_attack_media = {
    ('SFXWeapon_AssaultRifle_LMG_GUN02', 'player'): 699529572,
    ('SFXWeapon_SMG_Hurricane', 'player'): 198288114,
    ('SFXWeapon_SMG_Hurricane', 'npc'): 605072351,
}
graphs={};records=[];fail={}
def build(path,event,role,package,stop_event=None,*,prune_shared_mixers=False,preserve_source_plugins=False,action_targets=None,immediate_actions=(),tail_sounds=()):
    key=(str(path),event,package) if package.endswith('_N8') else (str(path),event)
    if key in graphs:return graphs[key]
    ch=dict(chunks(path.read_bytes())); m=media(ch)
    prefix=path.parent.parent.name+'-'+path.parent.name+'-'+path.stem.split('.')[0]
    xml=WORK/'graphs'/prefix/'bank.xml'
    if not xml.exists() and (path.parent/'parsed.xml').exists():xml=path.parent/'parsed.xml'
    if not xml.exists():
        import subprocess,sys
        from trace_rebuild import WW
        xml.parent.mkdir(parents=True,exist_ok=True)
        subprocess.run([sys.executable,str(WW),'-d','xml','-dn',str(xml.with_suffix('')),str(path)],check=True,capture_output=True)
    root=next(r for r in ET.fromstring("<banks>"+xml.read_text(encoding="utf8")+"</banks>") if r.get("filename")==path.name)
    obs={int(o.find("field[@name='ulID']").get('value')):o for o in root.findall(".//object[@name='HircChunk']/list/object")}
    if event not in obs:raise ValueError('Source event absent from bank')
    objdict={i:(t,p) for t,i,p in objects(ch[b'HIRC'])}
    action_targets = action_targets or {}
    todo=[event]; visited=set(); used=set(); dry=None
    stop=534653515 if event==3867848213 else stop_event
    if stop:todo.append(stop)
    dry_source = dry_attack_media.get((package, role))
    if dry_source is not None:
        dry, = (i for i, o in obs.items() if o.get('name') == 'CAkSound'
                and o.find(".//field[@name='sourceID']").get('value') == str(dry_source))
        todo.append(dry)
    while todo:
        i=todo.pop()
        if i in visited:continue
        visited.add(i)
        for f in obs[i].iter('field'):
            n=f.get('name');v=f.get('value')
            if i==event and action_targets and n=='ulActionID' and int(v) not in action_targets:
                continue
            if n=='idExt' and action_targets.get(i) is not None:
                v=str(action_targets[i])
            if prune_shared_mixers and obs[i].get('name')=='CAkActorMixer' and n=='ulChildID':
                # An actor mixer also contains other, independently triggered sounds.
                continue
            if n=='StreamType' and int(v)!=0:
                ident=int(obs[i].find(".//field[@name='sourceID']").get('value'))
                wav=WORK/'cain-streams'/f'{ident}.wem'
                if package!='SFXWeapon_Heavy_Cain' or not wav.is_file():raise ValueError('External media unavailable '+str(ident))
                data=wav.read_bytes()
                assert data[:4]==b'RIFF' and data[8:12]==b'WAVE' and len(data)==8+struct.unpack_from('<I',data,4)[0]
                m[ident]=data
            if n=='sourceID':
                ident=int(v)
                plugin=obs[i].find(".//field[@name='ulPluginID']")
                if ident not in m and plugin is not None and int(plugin.get('value'))&15==1:
                    candidates=global_media[ident]
                    if len(candidates)!=1:raise ValueError(f'Missing or ambiguous original media {ident} in {path.name}')
                    m[ident]=next(iter(candidates))
                if ident in m:used.add(ident)
            if f.get('type')=='tid' and int(v) in obs:todo.append(int(v))
    if not used:raise ValueError('No embedded firing media reachable')
    salt=package+'_'+role
    name='Play_LE2WAR_'+salt
    ids={i:new(salt+'_obj_'+str(i)) for i in sorted(visited) if i not in (event,stop)}
    eid=wid(name)
    if eid in seen:raise ValueError('event collision')
    seen.add(eid);ids[event]=eid
    if stop:
        stopname=name+'_stop'
        stopkey=wid(stopname)
        if stopkey in seen:raise ValueError('stop ID collision')
        seen.add(stopkey);ids[stop]=stopkey
    mids={}
    for source_id in sorted(used):
        sample=m[source_id]
        if sample not in imported_media_ids:
            imported_media_ids[sample]=new('wem_'+hashlib.sha256(sample).hexdigest())
        mids[source_id]=imported_media_ids[sample]
    # Emit the original author's bank loading order; object IDs do not encode it.
    for i in (i for i in objdict if i in visited):
        typ,data=objdict[i]; buf=bytearray(data);o=obs[i]; start=int(o.find("field[@name='ulID']").get('offset'))+4
        if i==event and action_targets:
            assert typ==4 and len(data)==1+4*data[0]
            original_actions=[action for action, in struct.iter_unpack('<I',data[1:])]
            selected=[ids[action] for action in original_actions if action in action_targets]
            assert len(selected)==len(action_targets)
            allobj[ids[i]]=(typ,bytes([len(selected)])+b''.join(map(P,selected)))
            continue
        stream=o.find(".//field[@name='StreamType']")
        if stream is not None and int(stream.get('value'))!=0:
            sid=int(o.find(".//field[@name='sourceID']").get('value'))
            buf[int(stream.get('offset'))-start]=0
            size=int(o.find(".//field[@name='uInMemoryMediaSize']").get('offset'))-start
            buf[size:size+4]=P(len(m[sid]))
            flags=int(o.find(".//field[@name='uSourceBits']").get('offset'))-start
            buf[flags]&=0xfd
        for f in o.iter('field'):
            if f.get('type') not in ('sid','tid'):continue
            n=f.get('name');old=int(f.get('value'));v=None
            if n=='ulID' or not old:continue
            if n=='sourceID':
                # Source plug-ins can reference a HIRC node instead of WEM media.
                v=mids.get(old)
                if preserve_source_plugins and v is None and f.get('type')=='tid':
                    v=ids.get(old)
            elif n=='bankID':v=targetid
            elif n=='OverrideBusId' and old not in buses:v=3043617976
            elif n=='idExt' and action_targets.get(i) is not None:v=ids[action_targets[i]]
            elif f.get('type')=='tid':v=ids.get(old)
            if v is not None:
                off=int(f.get('offset'))-start
                assert off>=0 and buf[off:off+4]==P(old),(n,old)
                buf[off:off+4]=P(v)
        if i in immediate_actions:
            delay_param, = [prop for prop in o.findall(".//list[@name='pProps']/object")
                            if prop.find("field[@name='pID'][@value='15']") is not None]
            value = delay_param.find("field[@name='pValue']")
            off = int(value.get('offset')) - start
            assert 0 < struct.unpack_from('<I', buf, off)[0] < 300
            buf[off:off+4] = P(0)
        if prune_shared_mixers and o.get('name')=='CAkActorMixer':
            count=o.find(".//field[@name='ulNumChilds']")
            offset=int(count.get('offset'))-start
            children=o.findall(".//field[@name='ulChildID']")
            assert len(children)==int(count.get('value')) and offset+4+4*len(children)==len(buf)
            kept=[ids[child] for field in children if (child:=int(field.get('value'))) in visited]
            assert kept
            buf[offset:]=P(len(kept))+b''.join(map(P,kept))
        if o.get('name')=='CAkSound':
            props=o.find(".//object[@name='NodeInitialParams']/object/field[@name='cProps']")
            offset=int(props.get('offset'))-start
            count=buf[offset]
            keys=buf[offset+1:offset+1+count]
            values=offset+1+count
            # The room WEM is a decay layer. Attenuate it for per-round triggering.
            trim = 15.0 if i in tail_sounds else 3.0
            if 0 in keys:  # AkPropID_Volume is expressed in decibels.
                pos=values+4*keys.index(0)
                gain = struct.unpack_from('<f',buf,pos)[0]
                struct.pack_into('<f',buf,pos,gain-trim)
            else:
                buf[offset:values]=bytes([count+1,0])+keys+struct.pack('<f',-trim)
        allobj[ids[i]]=(typ,bytes(buf))
    if dry is not None:
        oldaction=next(int(f.get('value')) for f in obs[event].findall(".//field[@name='ulActionID']") if obs[int(f.get('value'))].get('name')=='CAkActionPlay')
        actiontype, payload=allobj[ids[oldaction]]
        action=bytearray(payload)
        off=int(obs[oldaction].find(".//field[@name='idExt']").get('offset'))-int(obs[oldaction].find("field[@name='ulID']").get('offset'))-4
        action[off:off+4]=P(ids[dry])
        et,ed=allobj.pop(eid); assert len(ed)==1+4*ed[0] and ed[0]<126
        actionid=new(salt+'_dry_play'); allobj[actionid]=(actiontype,bytes(action))
        allobj[eid]=(et,bytes([ed[0]+1])+ed[1:]+P(actionid))
    for i,j in mids.items():allmedia[j]=m[i]
    result=dict(name=name,id=eid,source_event=event,source_bank=str(path),objects=len(visited),media=len(used))
    if dry_source is not None:
        result['dry_attack_source_id'] = dry_source
    if stop:
        result['stop']=dict(name=stopname,id=stopkey,source_event=stop)
    graphs[key]=result
    return result
for cls,src in guns.items():
    rows=srcs[src.lower()]
    if not rows:fail[cls]='Missing source package';continue
    row=rows[0]; target=next((c for c in reversed(row['classes']) if c['routes'].get('PlayerFireSound') and c['routes'].get('FireSound')),None)
    if cls.endswith('GethShotgun'):target=dict(routes=dict(NonPlayerFireSound='Wwise_Weapons_NP_GethShot.Play_wep_np_gethshot_fire',**{f'PlayerFire{k}Sound':f'Wwise_Weapons_P_GethShot.Play_wep_p_gethshot_fire_{k.lower()}' for k in ['Low','Med','High']}))
    if not target:fail[cls]='Missing paired source defaults';continue
    routes={}
    for prop in target['routes']:
        role={'PlayerFireSound':'player','FireSound':'npc'}.get(prop,prop)
        if cls=='Default__SFXWeapon_GethSMG' and prop=='PlayerFireSound':
            target=dict(routes={**target['routes'],prop:'Wwise_Weapons_S_GethSMG_SP.Play_wep_p_gethsmg_fire_start_SP'})
        route=target['routes'][prop];ev=next((e for e in row['events'] if e['name'].lower()==route.lower()),None)
        bank=next((b for b in row['banks'] if b['name'].split('.')[0].lower()==route.split('.')[0].lower()),None)
        if not bank and src in ('SFXWeapon_SniperRifle_Mantis','SFXWeapon_SniperRifle_Valiant') and role=='player':
            alias='wpn_snpa_mdl' if src.endswith('Mantis') else 'wpn_snph_mdl'
            bank=dict(file=str(next((OLD/'player-audit-v2/sources'/alias).glob('*.bnk'))))
        if not bank or not ev:fail[cls]='Source bank or event external: '+route;break
        try:
            if cls=='Default__SFXWeapon_AutoPistol' and role=='player':
                assert ev['id']==2467763566
                # LE3 posts this sound once per six rounds. LE2 posts per shot.
                # Keep the first attack, one body layer, and the first room tail.
                selected = {12095318:None, 997129331:24083439, 399128328:None}
                if n8 and not args.n8_patch:
                    # Restore another original burst layer for the faster N8 attack.
                    selected[837408167] = 244537400
                if args.n8_patch:
                    # The original dry body largely decays inside the 41 ms N8 interval.
                    selected = {997129331:24083439, 399128328:444859982}
                routes[prop]=build(Path(bank['file']),ev['id'],role,src,
                    prune_shared_mixers=True,preserve_source_plugins=True,action_targets=selected,
                    immediate_actions=(837408167,) if n8 and not args.n8_patch else (),
                    tail_sounds=(444859982,) if args.n8_patch else ())
            elif n8 and cls=='Default__SFXWeapon_SMG' and role=='player':
                assert ev['id']==3485001723
                routes[prop]=build(Path(bank['file']),ev['id'],role,src,
                    prune_shared_mixers=True,preserve_source_plugins=True,action_targets={876215115:766321103, 599732698:728542732} if args.n8_patch else {
                        879859176:558085608, 876215115:766321103, 905061082:581003070,
                        641579515:377840782, 599732698:None,
                    },tail_sounds=(728542732,) if args.n8_patch else ())
            else:
                routes[prop]=build(Path(bank['file']),ev['id'],role,src)
        except ValueError as e:fail[cls]=str(e);break
    if (len(routes)==len(target['routes']) and len(routes)>=2) or (cls=='Default__SFXWeapon_GethSMG' and set(routes)=={'FireSound'}):records.append(dict(cls=cls,source=src,routes=routes))
def heavy(target_name,source_name,properties):
    cls='Default__SFXHeavyWeapon_'+target_name
    src='SFXWeapon_Heavy_'+source_name
    row=srcs[src.lower()][0]
    audio=row['classes'][-1]['audio']; events={e['name'].lower():e for e in row['events']}
    banks={b['name'].split('.')[0].lower():Path(b['file']) for b in row['banks']}
    routes={}
    for key,src_key,down,src_down in properties:
        eventpath=audio[src_key].lower()
        bank=banks.get(eventpath.split('.')[0])
        if not bank:
            external=list((WORK/'banks/ME3/BioGame/SFXGame').glob(eventpath.split('.')[0]+'.*.bnk'))
            if len(external)==1:bank=external[0]
        if not bank:
            fail[cls]='Source bank is external: '+eventpath;return
        stopid=events[audio[src_down].lower()]['id'] if down else None
        z=build(bank,events[eventpath]['id'],key,src,stopid)
        routes[key]={k:v for k,v in z.items() if k!='stop'}
        if down:routes[down]={**z['stop'],'control':True,'source_bank':str(bank)}
    records.append(dict(cls=cls,source=src,routes=routes))
for name in ['GrenadeLauncher','MissileLauncher']:
    heavy(name,name,[(k,k,None,None) for k in ('PlayerFireSound','FireSound')])
heavy('ParticleBeam','ParticleBeam',[(k+'PowerUpSound',k+'PowerUpSound',k+'PowerDownSound',k+'PowerDownSound') for k in ('','NPC')])
heavy('FlameThrower_Player','Flamethrower_Player',[(k+'PowerUpSound','PowerUpSound1',k+'PowerDownSound','PowerDownSound1') for k in ('','NPC')])
fail['Default__SFXHeavyWeapon_ArcProjector']='LE3 dedicated bank exports empty fire and charge events (zero actions). Preserve LE2 firing.'
fail['Default__SFXHeavyWeapon_FreezeGun']='No playable media reached for the inspected LE3 cryo player event. Preserve LE2.'
heavy('NukeLauncher','Cain',[('PowerUpSound','PowerUpSound','PowerDownSound','PowerDownSound')])
prime_bank=prime_source/'Wwise_Crt_Geth_Prime_SFX.Wwise_Crt_Geth_Prime_SFX.bnk'
prime=build(prime_bank,794792207,'npc','SFXPawn_GethPrime',prune_shared_mixers=True)
records.append(dict(cls='Default__SFXHeavyWeapon_GethPrimeCannon',source='SFXPawn_GethPrime',
                    routes={'FireSound':prime,'PlayerFireSound':prime}))
collector_bank=ROOT/'work/collector-smg/lmp.bnk'
collector_source='SFXWeapon_SMG_Collector'
collector_routes={
    prop:build(collector_bank,event,role,collector_source,prune_shared_mixers=True,preserve_source_plugins=True)
    for prop,event,role in (
        ('PlayerFireSound',1120831823,'player'),
        ('FireSound',668041129,'npc'),
    )
}
records.append(dict(cls='Default__SFXWeapon_ClcSMG',source=collector_source,routes=collector_routes))
if n8:
    # Modern and Cerberus share a WAR event. Give the N8-tuned Modern weapon
    # its own event so the Cerberus route keeps its original audio.
    hornet=next(row for row in records if row['cls']=='Default__SFXWeapon_Hornet')
    source=hornet['routes']['PlayerFireSound']
    assert source['source_event']==499264885
    hornet['routes']['PlayerFireSound']=build(Path(source['source_bank']),499264885,'player','SFXWeapon_SMG_Hornet_N8',
        prune_shared_mixers=True,preserve_source_plugins=True,action_targets={618213948:8063686, 535382848:990241408} if args.n8_patch else {
            618213948:8063686, 1032032891:222419711, 641633010:169901132, 535382848:None,
        },immediate_actions=() if args.n8_patch else (1032032891,641633010),
        tail_sounds=(990241408,) if args.n8_patch else ())
idx=bytearray();dat=bytearray()
for key,data in sorted(allmedia.items()):
    dat.extend(bytes(-len(dat)%16));idx.extend(struct.pack('<III',key,len(dat),len(data)));dat.extend(data)
actions=set()
owned=set()
for node,(t,payload) in allobj.items():
    if t==3:
        actions.add(node)
    elif t==4:
        assert len(payload)==1+4*payload[0]
        for action, in struct.iter_unpack('<I',payload[1:]):
            if action not in actions or action in owned:
                raise ValueError(f'Invalid event action order or ownership: {node} -> {action}')
            owned.add(action)
base[b'HIRC']=P(len(allobj))+b''.join(packobj(t,k,p) for k,(t,p) in allobj.items())
base[b'DIDX']=idx;base[b'DATA']=dat
# BKHD v134 has five uint32 fields followed by padding to align the DATA
# payload after the variable-sized DIDX. WEM offsets are relative to DATA.
header=base[b'BKHD']
assert list(base)[:3]==[b'BKHD',b'DIDX',b'DATA'] and struct.unpack_from('<I',header)[0]==134 and not any(header[20:])
base[b'BKHD']=header[:20]+bytes(-(3*8+20+len(idx))%16)
out=b''.join(k+P(len(v))+v for k,v in base.items())
destination.mkdir(parents=True,exist_ok=True)
(destination/'Standard-WAR.bnk').write_bytes(out)
(destination/'routes.json').write_text(json.dumps(records,indent=2))
(destination/'unresolved.json').write_text(json.dumps(fail,indent=2))
print(len(records),'class mappings',len(graphs),'graphs',len(out),'bytes',fail)
