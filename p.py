import urllib.request,urllib.parse,time,re
def g(u,m='GET'):
    s=urllib.parse.quote(u,safe=":/?&=%@!,+()"); t=time.time()
    try:
        r=urllib.request.urlopen(urllib.request.Request(s,method=m,headers={'User-Agent':'Orood/1','Accept':'image/webp,image/png,image/jpeg,image/*;q=0.8'}),timeout=40); b=r.read()
        dim=''
        if b[:4]==b'\x89PNG': dim='%dx%d'%(int.from_bytes(b[16:20],'big'),int.from_bytes(b[20:24],'big'))
        return r.status,len(b),r.headers.get('content-type'),dim,round(time.time()-t,1),r.headers.get('cf-cache-status') or r.headers.get('server')
    except Exception as e: return (getattr(e,'code',str(e)[:40]),0,'','',round(time.time()-t,1),'')
for i,u in enumerate(open('u.txt',encoding='utf8').read().split('\n')):
    print('ORIG',g(u),u[-70:],flush=True); time.sleep(.4)
    if re.search(r'uploads/20\d\d/',u):
        a=u.rsplit('.',1)
        for z in ('300x300','600x600') if i<12 else ('300x300',): print('   ',z,g(a[0]+'-'+z+'.'+a[1])); time.sleep(.4)
    if i<3:
        for v in (u+'?width=300',u+'?w=300',u.replace('.com/','.com/cdn-cgi/image/width=300/'),'https://wsrv.nl/?w=300&output=webp&url='+urllib.parse.quote(u[8:],safe='')): print('    VAR',g(v),v[:60]); time.sleep(.4)
