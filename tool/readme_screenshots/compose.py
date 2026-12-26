"""Adds the status bar and writes the images to docs/assets. See README.md."""
import os
import shutil

from PIL import Image, ImageDraw, ImageFilter, ImageFont

N=['dashboard','documents','document_viewer','chat','calendar']
# The icon font ships with the Flutter SDK.
F=os.path.join(os.path.dirname(os.path.realpath(shutil.which('flutter'))),'cache/artifacts/material_fonts/')
cp=dict(l.split() for l in open(F+'codepoints'))
ic=ImageFont.truetype(F+'materialicons-regular.otf',56)
tx=ImageFont.truetype('assets/fonts/Roboto-Regular.ttf',50)
ims=[]
for n in N:
    im=Image.open(f'build/readme_screenshots/out/{n}.png').convert('RGB'); assert im.size==(1320,2868)
    d=ImageDraw.Draw(im); c=(27,27,31)
    d.text((72,90),'9:41',font=tx,fill=c,anchor='lm')
    for x,g in((1072,'signal_cellular_4_bar'),(1134,'wifi'),(1200,'battery_full')):
        d.text((x,90),chr(int(cp[g+'_baseline'],16)),font=ic,fill=c,anchor='lm')
    im.save(f'docs/assets/{n}.png',optimize=True); ims.append(im)
W,H=2200,1020
bg=Image.new('RGB',(2,2)); bg.putdata([(15,22,41),(19,32,62),(19,32,62),(30,50,98)])
bg=bg.resize((W,H),Image.BICUBIC).convert('RGBA')
w,h,gap=388,843,36; x0=(W-5*w-4*gap)//2; y=(H-h)//2
m=Image.new('L',(w*4,h*4)); ImageDraw.Draw(m).rounded_rectangle((0,0,w*4-1,h*4-1),44*4,fill=255); m=m.resize((w,h),Image.LANCZOS)
sh=Image.new('RGBA',(W,H))
for i in range(5): sh.paste((0,0,0,120),(x0+i*(w+gap),y+14),m)
bg.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
for i,im in enumerate(ims): bg.paste(im.resize((w,h),Image.LANCZOS),(x0+i*(w+gap),y),m)
bg.convert('RGB').save('docs/assets/showcase.png',optimize=True)
