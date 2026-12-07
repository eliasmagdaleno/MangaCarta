import json, pathlib, subprocess, sys
raw=pathlib.Path(sys.argv[1]); out=pathlib.Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
for bundle in sorted(raw.glob('*.xcresult')):
    name=bundle.stem
    for command,suffix in [('summary','summary'),('tests','tests')]:
        data=subprocess.check_output(['xcrun','xcresulttool','get','test-results',command,'--path',str(bundle),'--compact'],text=True)
        json.loads(data); (out/(name+'-'+suffix+'.json')).write_text(data)
    tree=json.loads((out/(name+'-tests.json')).read_text()); cases=[]; nodes=[]
    def walk(v):
        if isinstance(v,dict):
            nodes.append(v)
            if v.get('nodeType')=='Test Case': cases.append(v)
            for x in v.values(): walk(x)
        elif isinstance(v,list):
            for x in v: walk(x)
    walk(tree)
    audit={'caseNodes':len(cases),'cases':cases,'systemFailures':[n for n in nodes if 'System Failures' in str(n.get('name',''))]}
    (out/(name+'-case-audit.json')).write_text(json.dumps(audit,indent=2)+'\n')
    if 'MK01' in name or 'baseline' in name:
        data=subprocess.check_output(['xcrun','xcresulttool','get','test-results','test-details','--path',str(bundle),'--test-id','MangaKatanaEngineTests/testPopularIsFiniteHotMangaInSiteOrder()','--compact'],text=True)
        json.loads(data);(out/(name+'-details.json')).write_text(data)
    print(name, len(cases), [(c.get('name'),c.get('result')) for c in cases], 'systemFailures', len(audit['systemFailures']))
