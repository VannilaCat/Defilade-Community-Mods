from pathlib import Path
import collections,json,math,os,re,subprocess,sys
test_dir=Path(__file__).resolve().parent
r=test_dir.parents[2]
version=sys.argv[1] if len(sys.argv)>1 else "2.71"
output=Path(os.environ.get("DEFI_COOP_RESULTS",r/".trainer-check"/"coop"/("v"+version.replace(".","")+"-five-player.json")))
results=[]
for i in range(5):
    env=os.environ|{"DEFI_COOP_WEAK":"1","DEFI_COOP_FULL_ORDERS":"1","DEFI_SEED":str(26701+i)}
    proc=subprocess.Popen([sys.executable,"-X","utf8",str(test_dir/"run.py"),"4",version],env=env,stdout=subprocess.PIPE,text=True,encoding="utf8")
    d=Path(proc.stdout.readline().strip());print("Round",i+1,d,flush=True)
    rc=proc.wait();logs=[(d/f"godot-{n}.log").read_text("utf8",errors="replace") for n in range(5)]
    def rows(log,tag):
        return [json.loads(l[len(tag)+1:]) for l in log.splitlines() if l.startswith(tag+" ")]
    sent_rows=[row for log in logs[1:] for row in rows(log,"SENT")]
    sent={(a,b):t for a,b,t in sent_rows}
    acks=[row for log in logs[1:] for row in rows(log,"NATIVE_ACK")]
    acked={(a,b) for a,b,val in acks if (val is None if b<2 else val is True)}
    execs=rows(logs[0],"EXEC")
    applied={(a,b):t-sent[a,b] for a,b,fn,t,ok in execs if (a,b) in sent and ok==1}
    delays=sorted(applied.values())
    starts=[float(x) for x in re.findall(r"([0-9.]+) s after LIVE",logs[0])]
    boxes=[int(x) for log in logs[1:] for x in re.findall(r"COOP BOX selected=(\d+)",log)]
    dry=[int(x) for log in logs[1:] for x in re.findall(r"^DRY (\d+)$",log,re.M)]
    refused=re.findall(r"extended orders_run=\d+ refused=(\d+)",logs[0])
    result=dict(seed=26701+i,folder=d.name,exit=rc,box=boxes,sent=len(sent),executed=len(applied),refused=int(refused[-1]) if refused else None,delay_p95=delays[math.ceil(.95*len(delays))-1] if delays else None,maximum=max(delays,default=None),dry=dry,catchup=starts,commands=dict(collections.Counter(e[2] for e in execs)))
    result["acks"]=len(acked)
    result["pass"]=rc==0 and len(sent_rows)==24 and len(acks)==24 and acked==set(sent) and len(applied)==len(sent)==len(execs)==24 and len(boxes)==len(starts)==len(dry)==4 and min(boxes)>0 and result["refused"]==0 and max(delays)<=3000
    results.append(result);print(result,flush=True)
    output.write_text(json.dumps(results,indent=2),"utf8")
    if not result["pass"]:sys.exit(1)
