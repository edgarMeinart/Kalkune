import subprocess,sys,re,glob,os,time
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
H='/tmp/spec/';os.chdir(H)
for a,b in (('front.webp','style.png'),):
    im=Image.open(a).convert('RGB');im.resize((im.width*3,im.height*3),Image.NEAREST).save(b)
STYLE='''Style: pseudo 8-bit pixel art exactly like style.png (the main menu of the game): clean visible square pixels, dusk in late October, low red sun at the right, cold blue shade, muted olive, brown, cream and brass, ordered dithering in the sky. No text, no letters, no numbers, no logo, no watermark, no border, no user interface. No anti-aliasing, no blur, no glossy glow.'''
P={}
exec(open('prompts.py').read())
def run(k):
    refs,text=P[k];t=time.time()
    ask=f'Make exactly ONE image with the built-in image_gen tool (one call, no variants, no retries). The attached files are references: the first one is the style. Do not read files, do not run commands and do not check the result. After the call answer only "done".\n\n{text}\n{STYLE if not k.startswith("I_") else ""}'
    a=['/usr/lib/chatgpt/resources/codex','exec','--skip-git-repo-check','-s','read-only','-m','gpt-6.2-sol','--effort','low','--json','-C',H]
    for r in refs:a+=['-i',r]
    p=subprocess.run(a+['-'],input=ask,capture_output=True,text=True,timeout=900)
    open(f'log_{k}.txt','w').write(p.stdout+p.stderr)
    m=re.search(r'"thread_id":"([^"]+)"',p.stdout);tid=m and m[1]
    fs=sorted(glob.glob(os.path.expanduser(f'~/.codex/generated_images/{tid}/*')),key=os.path.getmtime)
    if fs: Image.open(fs[-1]).save(f'gen_{k}.png')
    print(k,len(fs),fs and Image.open(fs[-1]).size,f'{time.time()-t:.0f}s','' if fs else p.stdout[-400:],flush=True)
with ThreadPoolExecutor(3) as ex:list(ex.map(run,sys.argv[1:] or P))
