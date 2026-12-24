import json,urllib.request,urllib.parse,time,threading
U=json.load(open('u.json'))
def small(u):
    h=u.split('/')[2]; q='&' if '?' in u else '?'
    if h in('talabat.dhmedia.io','images.deliveryhero.io') or h.endswith('spinneys-egypt.com') or h.endswith('hyperone.com.eg'): return u+q+'width=400'
    if h=='cdn.mafrservices.com': return u+q+'im=Resize=400'
    return u
def run(k,l):
    res=[]
    for u in l:
        s=urllib.parse.quote(small(u.replace('http://','https://')),safe=":/?&=%@!,+()~"); t=time.time()
        bf=k.startswith('bf')
        for a in range(2):
            try:
                r=urllib.request.urlopen(urllib.request.Request(s,method='HEAD' if bf else 'GET',headers={'User-Agent':'Orood/1','Accept':'image/webp,image/png,image/jpeg,image/*;q=0.8'}),timeout=30)
                n=int(r.headers.get('content-length') or 0) if bf else len(r.read()); res.append((n,r.headers.get('content-type'),time.time()-t,u)); break
            except Exception as e:
                if a: res.append((-1,str(e)[:60],time.time()-t,u))
                else: time.sleep(3)
        time.sleep(.6)
    ok=sorted(x[0] for x in res if x[0]>0); bad=[x for x in res if x[0]<=0 or not str(x[1]).startswith('image')]
    print('STORE',k,'n',len(res),'bad',len(bad),'median KB',ok[len(ok)//2]//1024,'p90',ok[int(len(ok)*.9)]//1024,'max',ok[-1]//1024,'| >1.5MB',sum(x>1.5e6 for x in ok),'>4MB',sum(x>4e6 for x in ok),'slow>5s',sum(x[2]>5 for x in res),flush=True)
    for x in bad[:12]: print('  BAD',k,x[1],x[3][:150],flush=True)
T=[threading.Thread(target=run,args=i) for i in U.items()]; [t.start() for t in T]; [t.join() for t in T]
