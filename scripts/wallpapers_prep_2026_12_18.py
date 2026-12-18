# Préparation des 69 fonds du 2026-12-18 (gardée pour refaire un lot) : JPEG 1206x2622 + vignette 536 px, imagesets, lignes Swift du catalogue.
import json, os, sys
from PIL import Image, ImageStat
K='C:/Users/Etudiant/ardane-tools/kaggle-fonds/lot-1216/out/'
H='C:/Users/Etudiant/Documents/GitHub/tessera/pub/fonds-ecran/higgsfield-2026-12-15/'
A='C:/Users/Etudiant/Documents/GitHub/tessera/App/Assets.xcassets/Wallpapers/'
# (source, nom final, ambiance, gratuit)
L=[]
def k(n,cat,free1=False,free2=False):
    L.append((K+n+'-1.png',n+'-1',cat,free1)); L.append((K+n+'-2.png',n+'-2',cat,free2))
k('bois-noyer','texture',True); k('ceramique-craquelee','texture'); k('cuir-cognac','texture',True)
k('eau-turquoise-caustiques','sea',True); k('encre-aquarelle-indigo','soft',True); k('feuilles-monstera-ombre','forest',True)
k('fleurs-sechees-pastel','soft'); k('glace-givre-bleu','texture'); k('marbre-noir-or','texture',True)
k('neon-lignes-rose','night',True); k('nuage-coucher-pastel','soft',True); k('origami-gris-graphite','mono',True)
k('papier-plisse-sauge','texture'); k('perles-nacre','texture',True); k('plumes-blanches','mono')
k('sable-ondule-dore','sea'); k('terre-cuite-arches','texture'); k('tweed-bleu-marine','texture')
k('velours-emeraude','texture',True); k('verre-cannele-ambre','texture')
def h(f,n,cat,free=False): L.append((H+f+'.png',n,cat,free))
h('01-satin-perles','satin-perles-1','soft',True); h('02-dentelle-rose','dentelle-rose-1','soft')
h('04-leopard-rose','leopard-rose-1','soft'); h('05-argent-liquide','argent-liquide-1','texture')
h('07-ange-marbre','ange-marbre-1','mono'); h('09-nacre','nacre-1','soft')
h('10-bordeaux-or','bordeaux-or-1','texture'); h('13-marbre-or','marbre-or-1','texture')
h('15-fourrure-lavande','fourrure-lavande-1','soft'); h('18-alu-froisse','alu-froisse-1','mono')
h('19-velours-emeraude','velours-emeraude-3','texture'); h('23-pivoines-lait','pivoines-lait-1','soft',True)
h('25-rayures-ruban','rayures-ruban-1','soft'); h('26-chrome-noir','chrome-noir-1','mono')
h('27-verre-fume','verre-fume-1','night'); h('28-champagne-or','champagne-or-1','texture')
h('30-verre-givre','verre-givre-1','soft'); h('31-satin-noir','satin-noir-1','night',True)
h('33-buste-grec','buste-grec-1','mono'); h('34-holographique','holographique-3','soft')
h('35-vernis-cerise','vernis-cerise-1','texture'); h('36-polaroids-rose','polaroids-rose-1','soft')
h('37-mercure-etoiles','mercure-etoiles-1','night',True); h('38-orage-argent','orage-argent-1','night')
h('39-daim-chocolat','daim-chocolat-1','texture'); h('40-lin-sauge','lin-sauge-1','soft')
h('41-soie-leopard-rose','soie-leopard-rose-1','soft'); h('42-sequins-argent','sequins-argent-1','night')
h('44-ceramique-noire-or','ceramique-noire-or-1','texture')
W,HH=1206,2622
def cs(name,fn):
    return json.dumps({"images":[{"filename":fn,"idiom":"universal"}],"info":{"author":"xcode","version":1}},indent=2)+"\n"
out=[]
for src,n,cat,free in L:
    name='wp-photo-'+n
    assert not os.path.exists(A+name+'.imageset'), name
    im=Image.open(src).convert('RGB'); w,hh=im.size
    tw=round(hh*W/HH)
    if tw<w: x=(w-tw)//2; im=im.crop((x,0,x+tw,hh))
    elif tw>w: th=round(w*HH/W); y=(hh-th)//2; im=im.crop((0,y,w,y+th))
    im=im.resize((W,HH),Image.LANCZOS)
    for suf,img in (('',im),('-thumb',im.resize((536,round(536*HH/W)),Image.LANCZOS))):
        d=A+name+suf+'.imageset/'; os.makedirs(d)
        img.save(d+name+suf+'.jpg',quality=82,optimize=True,progressive=False)
        open(d+'Contents.json','w',newline='\n').write(cs(name+suf,name+suf+'.jpg'))
    t='%02X%02X%02X'%tuple(int(v) for v in ImageStat.Stat(im.crop((0,0,W,HH//2))).mean)
    b='%02X%02X%02X'%tuple(int(v) for v in ImageStat.Stat(im.crop((0,HH//2,W,HH))).mean)
    out.append((cat,f'        add(.{cat}, .photo("{name}"), ["{t}", "{b}"]'+(', free: true' if free else '')+')'))
order=['sea','mono','soft','night','forest','texture']
print('\n'.join(l for c in order for cc,l in out if cc==c))
print(len(L),'free',sum(1 for x in L if x[3]))
