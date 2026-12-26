"""A pretend provider: made-up channels, guide, movies and shows, with real playing video."""
import json,base64,time,subprocess,os,re,threading
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from urllib.parse import urlparse,parse_qs
D='/tmp/media'; os.makedirs(D,exist_ok=True)
def ff(*a): subprocess.run(['ffmpeg','-y','-loglevel','error',*a],check=True)
if not os.path.exists(D+'/wide.ts'):
    ff('-f','lavfi','-i','testsrc2=s=1280x720:r=30','-f','lavfi','-i','sine=440','-f','lavfi','-i','sine=880','-map','0:v','-map','1:a','-map','2:a','-metadata:s:a:0','language=eng','-metadata:s:a:1','language=spa','-t','120','-c:v','libx264','-preset','ultrafast','-g','30','-pix_fmt','yuv420p','-c:a','aac',D+'/wide.ts')
    ff('-f','lavfi','-i','testsrc2=s=640x480:r=30','-f','lavfi','-i','sine=300','-t','120','-c:v','libx264','-preset','ultrafast','-g','30','-pix_fmt','yuv420p','-c:a','aac',D+'/square.ts')
    open(D+'/c.srt','w').write(''.join(f'{i+1}\n00:0{i*3//60}:{i*3%60:02d},000 --> 00:0{(i*3+2)//60}:{(i*3+2)%60:02d},900\nI told you the ferry leaves at nine.\nYou should have been there.\n\n' for i in range(66)))
    ff('-stream_loop','1','-i',D+'/wide.ts','-i',D+'/c.srt','-map','0:v','-map','0:a:0','-map','1:s','-vf','scale=960:540,fps=24','-c:v','libx264','-preset','ultrafast','-crf','30','-g','60','-c:a','copy','-c:s','mov_text','-metadata:s:s:0','language=eng','-t','200','-movflags','+faststart',D+'/movie.mp4')
now=int(time.time()); h=now-now%1800
def e(s): return base64.b64encode(s.encode()).decode()
CATS=[('1','US Entertainment'),('2','NHL Center Ice (Sports)'),('3','NFL Sunday Ticket / RedZone (Sports)'),('4','Christmas 24/7'),('5','Jamaican / Caribbean'),('6','Xite Music')]
CH=[(100,'Greensboro NC CBS 2','1','2',1),(101,'Channel Four HD','1','4',0),(102,'News Twelve','1','12',0),(103,'Square Picture TV','1','7',0),(104,'Carib MTV_Classic','1','',0),(105,'Movie House','1','20',0),(106,'US | WRAL CBS 5','1','5',0),(107,'A&E HD','1','',0),(108,'HBO 2','1','',0),
 (713,'ANAHEIM DUCKS','2','A',0),(714,'BOSTON BRUINS','2','B',0),(715,'BUFFALO SABRES','2','C',0),(716,'CALGARY FLAMES','2','D',0),(800,'RedZone','3','R',0),(3000,'(Xmas) Top Christmas and Winter Movies All Day Long','4','',0),(3001,'(Xmas) Christmas Songs','4','',0),(1402,'Carib TVJ_Sports_Network','5','',0),(1403,'Island TV','5','',0)]+[(5000+i,f'Music {i+1}','6','',0) for i in range(60)]
def epg(i):
    if i in (104,1403,3000,3001): return []
    if 713<=i<=716: return [(h-3600*4,h+3600*3,'No Game Today','Next Game: NHL Hockey on 2026-12-27 at 08:00PM EST'),(h+3600*3,h+3600*7,'No Game Today','Next Game: NHL Hockey on 2026-12-27 at 08:00PM EST')]
    names=[('Morning News ᴺᵉʷ','Local headlines, weather and traffic, plus a look at what is happening this weekend around the Triad and the big game everybody is talking about tonight.'),('The Price of Cake','A baker races the clock.'),('Champs 2022','High school track and field from the National Stadium, with the sprint finals and relays. Highlights and interviews all afternoon.'),('Family Table',''),('Late Movie: Harbor Lights','A ferry captain comes home.')]
    o=[];t=h-3600*6
    k=i%5
    while t<h+3600*30:
        d=[1800,3600,1800,5400][(t//1800+i)%4]; n=names[k%5]; o.append((t,t+d,n[0],n[1])); t+=d; k+=1
    return o
MC=['In Cinema','Trending','New Releases','Last Year','Adventure','Action','Animation','Comedy','Crime','Documentary','Drama','Family','Horror','Sci-Fi']
SC=['A&E','Abc','Acorn','Adul_ Swim','Alibi','Amazon','Amc+','Animal_Planet','Apple','Audience','At-x','Bbc','Bet+','Britbox','Cbs']
A=['Harbor','Long','Second','Cold','Sunday','Night','Maple','Golden','Quiet','Paper','Silver','Red','Lost','Little','Blue']
B=['Lights','Porch','Verse','River','Best','Shift','Street','Hour','Storm','Moon','Road','Garden','House','Star']
PL='A ferry captain comes home to run the family boatyard and finds the whole town has been keeping a secret from her. Now she has one summer to put it right.'
def title(n): return f'{A[n%15]} {B[(n*3+n//15)%14]}'
M=[];S=[]
for c,_ in enumerate(MC):
    for k in range([29,40,59,33][c%4]): n=c*60+k; M.append(dict(num=n,name=f'{title(n)} ({2026-(n%4)})',stream_id=9000+n,stream_icon=f'http://127.0.0.1:8099/p/{n}.jpg',rating=str(5+n%5),added=str(now-n*7000),category_id=str(100+c),container_extension='mp4'))
G=['Drama','Comedy','Action, Adventure','Crime, Drama','Reality','Documentary','Family']
for c,_ in enumerate(SC):
    for k in range([59,12,7,20][c%4]): n=c*60+k; S.append(dict(num=n,name=f'{title(n+5)} ({2026-(n%5)})',series_id=n+1,cover=f'http://127.0.0.1:8099/p/{n+5}.jpg',plot=PL,genre=G[n%7],cast='Dana Whitlock, Marcus Reed' if n%9==0 else '',releaseDate=f'{2026-(n%5)}-03-01',last_modified=str(now-n*9000),rating='7.6',backdrop_path=[f'http://127.0.0.1:8099/b/{n}.jpg'],category_id=str(200+c)))
LOG=open('/tmp/shots/server.log','a')
class H(BaseHTTPRequestHandler):
    protocol_version='HTTP/1.1'
    def log_message(self,*a): pass
    def out(self,b,t='application/json',c=200):
        self.send_response(c); self.send_header('Content-Type',t); self.send_header('Content-Length',str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        u=urlparse(self.path); q={k:v[0] for k,v in parse_qs(u.query).items()}; p=u.path
        LOG.write(f"{time.strftime('%X')} {self.headers.get('User-Agent','')[:22]} {self.path[:110]}\n"); LOG.flush()
        J=lambda o:self.out(json.dumps(o).replace('127.0.0.1:8099',self.headers.get('Host','127.0.0.1:8099')).encode())
        if p=='/player_api.php':
            a=q.get('action')
            if q.get('username')=='wrong': return J(dict(user_info=dict(auth=0)))
            if q.get('username')=='old': return J(dict(user_info=dict(auth=1,status='Expired')))
            if not a: return J(dict(user_info=dict(auth=1,exp_date=str(now+86400*200),active_cons='0',max_connections='4'),server_info={}))
            if a=='get_live_categories': return J([dict(category_id=i,category_name=n) for i,n in CATS])
            if a=='get_live_streams': return J([dict(num=i,name=n,stream_id=i,category_id=c,stream_icon=f'http://127.0.0.1:8099/l/{l}.png' if l else '',tv_archive=arc,epg_channel_id=f'c{i}') for i,n,c,l,arc in CH])
            if a in('get_simple_data_table','get_short_epg'): return J(dict(epg_listings=[dict(start_timestamp=str(s),stop_timestamp=str(t),title=e(n),description=e(d)) for s,t,n,d in epg(int(q['stream_id']))]))
            if a=='get_vod_categories': return J([dict(category_id=str(100+i),category_name=n) for i,n in enumerate(MC)])
            if a=='get_series_categories': return J([dict(category_id=str(200+i),category_name=n) for i,n in enumerate(SC)])
            if a=='get_vod_streams': time.sleep(.3); return J([m for m in M if q.get('category_id') in(None,m['category_id'])])
            if a=='get_series': time.sleep(.3); return J([m for m in S if q.get('category_id') in(None,m['category_id'])])
            if a=='get_vod_info': n=int(q['vod_id'])-9000; return J(dict(info=dict(plot=PL,genre='Drama, Family',duration_secs=6300,rating='7.4',releasedate='2026-05-01',backdrop_path=[f'http://127.0.0.1:8099/b/{n}.jpg']),movie_data=dict(container_extension='mp4')))
            if a=='get_series_info': return J(dict(info=dict(plot=PL),episodes={str(s):[dict(id=str(s*100+k),title=f"{title(int(q['series_id'])+4)} - S{s:02d}E{k:02d} - {title(k*s)}",container_extension='mp4',season=s,episode_num=k,info=dict(duration_secs=2640,plot=PL)) for k in range(1,10)] for s in(1,2,3)}))
            return J([])
        if p.startswith('/xmltv'): return self.out(b'<tv></tv>','text/xml')
        m=re.match(r'/([lpb])/(.*)\.(png|jpg)',p)
        if m:
            f=f'{D}/{m[1]}{m[2]}.{m[3]}'
            if not os.path.exists(f):
                k,v=m[1],m[2]
                if k=='l': subprocess.run(['convert','-size','108x72','xc:#1c5fa5','-fill','white','-gravity','center','-pointsize','44','-annotate','0',v,f])
                else:
                    n=int(v); c1,c2=[f'hsl({(n*47+x)%360},{s}%,{l}%)' for x,s,l in((0,48,38),(50,55,12))]
                    if k=='p': subprocess.run(['convert','-size','300x432',f'gradient:{c1}-{c2}','-fill','white','-gravity','south','-pointsize','40','-size','270x','-annotate','+0+40',title(n).replace(' ','\n'),f])
                    else: subprocess.run(['convert','-size','1280x720',f'gradient:{c1}-{c2}','-fill','#ffffff22','-draw','circle 950,250 950,40','-draw','circle 760,430 760,300',f])
            return self.out(open(f,'rb').read(),'image/'+m[3])
        if p.startswith('/live/'):
            i=int(re.search(r'/(\d+)\.',p)[1])
            if i==102 or p.endswith('m3u8'): return self.out(b'no','text/plain',404)
            self.send_response(200); self.send_header('Content-Type','video/mp2t'); self.send_header('Connection','close'); self.end_headers()
            src=D+('/square.ts' if i==103 else '/wide.ts')
            try:
                t0=time.time(); sent=0; size=os.path.getsize(src); rate=size/120
                with open(src,'rb') as fh:
                    while True:
                        b=fh.read(65536)
                        if not b: break
                        self.wfile.write(b); sent+=len(b)
                        d=sent/rate-(time.time()-t0)-4
                        if d>0: time.sleep(d)
            except Exception: pass
            self.close_connection=True; return
        if p.startswith(('/movie/','/series/')):
            b=open(D+'/movie.mp4','rb').read(); r=re.match(r'bytes=(\d+)-(\d*)',self.headers.get('Range',''))
            s=int(r[1]) if r else 0; t=int(r[2]) if r and r[2] else len(b)-1
            self.send_response(206 if r else 200); self.send_header('Content-Type','video/mp4'); self.send_header('Accept-Ranges','bytes'); self.send_header('Content-Length',str(t-s+1))
            if r: self.send_header('Content-Range',f'bytes {s}-{t}/{len(b)}')
            self.end_headers()
            try: self.wfile.write(b[s:t+1])
            except Exception: self.close_connection=True
            return
        self.out(b'','text/plain',404)
ThreadingHTTPServer(('0.0.0.0',8099),H).serve_forever()
