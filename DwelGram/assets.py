import gzip,json,sys
from pathlib import Path
out=Path(sys.argv[1])/'Animations'
out.mkdir(parents=True,exist_ok=True)
names=[]
for root in ('Telegram','submodules'):
    for path in sorted(Path(root).rglob('*')):
        if path.suffix not in ('.tgs','.json') or path.is_symlink(): continue
        data=path.read_bytes()
        if data.startswith(b'\x1f\x8b'):data=gzip.decompress(data)
        try: obj=json.loads(data)
        except (ValueError,UnicodeError): continue
        if not isinstance(obj,dict) or not {'layers','fr','op','ip','w','h'}<=obj.keys(): continue
        name=path.stem
        if name in names:name=str(path).replace('/','_')
        (out/(name+'.json')).write_bytes(data)
        names.append(name)
assert {'IntroPhone','GiftUpgraded','GiftUnpack','PremiumStar'}<=set(names)
(out/'index.json').write_text(json.dumps(sorted(names)))
print(len(names),'animations')
