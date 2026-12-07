#!/usr/bin/env python3
"""Build index.html for the MEDAD site from content.json.

Every path is relative so the site works at a domain root or inside a subfolder.
"""
import json, html, pathlib, sys

ROOT = pathlib.Path(__file__).parent
C = json.loads((ROOT / "content.json").read_text(encoding="utf-8"))
esc = lambda s: html.escape(str(s), quote=True)

ICONS = {
    "check": '<path d="M4 12.5l5 5L20 6.5"/>',
    "key": '<circle cx="8" cy="8" r="4"/><path d="M11 11l9 9M17 17l2-2M14 14l2-2"/>',
    "pulse": '<path d="M3 12h4l2.5-6 4 12 2.5-6h5"/>',
    "report": '<rect x="5" y="3" width="14" height="18" rx="3"/><path d="M9 8h6M9 12h6M9 16h4"/>',
    "camera": '<path d="M4 8h3l1.5-2h7L17 8h3v11H4z"/><circle cx="12" cy="13" r="3.4"/>',
    "chart": '<path d="M4 20V10M10 20V5M16 20v-7M22 20H2"/>',
    "video": '<rect x="3" y="6" width="13" height="12" rx="3"/><path d="M16 11l5-3v8l-5-3z"/>',
    "layers": '<path d="M12 3l9 5-9 5-9-5 9-5z"/><path d="M3 13l9 5 9-5"/>',
}
LOGO = '<svg class="logo" viewBox="0 0 512 512" aria-hidden="true"><rect width="512" height="512" rx="116" fill="#2C211B"/><rect x="124" y="112" width="264" height="288" rx="34" fill="#FBF3E3"/><path d="M330 112h24a34 34 0 0 1 34 34v220a34 34 0 0 1-34 34h-24z" fill="#E8D9C3"/><rect x="146" y="140" width="10" height="232" rx="5" fill="#2C211B" opacity=".28"/><path d="M248 112h40v186l-20-17-20 17z" fill="#F2B6A4"/><rect x="186" y="196" width="120" height="14" rx="7" fill="#2C211B" opacity=".22"/><rect x="186" y="234" width="80" height="14" rx="7" fill="#2C211B" opacity=".12"/></svg>'

T = C["teacher"]; S = C["student"]; L = C["links"]; P = C["pricing"]

def icon(name):
    return ('<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" '
            'stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
            + ICONS.get(name, ICONS["check"]) + "</svg>")

def screens_section():
    scr = C.get("screens") or []
    if not scr:
        return ""
    items = []
    for s in scr:
        items.append(f'''<figure class="shot">
  <button class="shot-btn" type="button" data-full="{esc(s['src'])}" data-cap="{esc(s['alt'])}" aria-label="كبّر صورة: {esc(s['alt'])}">
    <span class="phone"><img src="{esc(s['src'])}" alt="{esc(s['alt'])}" loading="lazy" width="1080" height="2340"></span>
  </button>
  <figcaption>{esc(s['alt'])}</figcaption>
</figure>''')
    return f'''<section class="sect" id="screens">
  <div class="wrap">
    <p class="kicker">من جوه التطبيق</p>
    <h2>شوف الشاشات قبل ما تحمّل</h2>
    <p class="sub">لقطات من تطبيق المدرس نفسه، مش تصميمات.</p>
    <div class="shots" role="list">{''.join(items)}</div>
  </div>
</section>'''

def hero_visual():
    scr = C.get("screens") or []
    if scr:
        return f'<span class="phone phone-hero"><img src="{esc(scr[0]["src"])}" alt="{esc(scr[0]["alt"])}" loading="eager" width="1080" height="2340"></span>'
    return f'<div class="hero-card">{LOGO}<p class="hero-card-name">مِداد</p><p class="hero-card-sub">للمدرس · أندرويد</p></div>'

def features_html(items):
    return "".join(f'''<article class="card reveal">
  <span class="ico">{icon(f["icon"])}</span>
  <h3>{esc(f["title"])}</h3>
  <p>{esc(f["body"])}</p>
</article>''' for f in items)

def steps_html():
    return "".join(f'<li class="reveal"><span class="num">{i+1}</span><span>{esc(s)}</span></li>'
                   for i, s in enumerate(C["steps"]))

def releases_html():
    out = []
    for i, r in enumerate(C["releases"]):
        badge = '<span class="badge">الحالية</span>' if i == 0 else ""
        lis = "".join(f"<li>{esc(x)}</li>" for x in r["items"])
        out.append(f'''<article class="rel reveal">
  <div class="rel-head"><span class="rel-ver">{esc(r["version"])}</span><span class="rel-date">{esc(r["date"])}</span>{badge}</div>
  <h3>{esc(r["title"])}</h3>
  <ul class="ticks">{lis}</ul>
</article>''')
    sr = C["studentRelease"]
    lis = "".join(f"<li>{esc(x)}</li>" for x in sr["items"])
    out.append(f'''<article class="rel rel-student reveal">
  <div class="rel-head"><span class="rel-ver">{esc(sr["version"])}</span><span class="rel-date">{esc(sr["date"])}</span><span class="badge quiet">تطبيق الطالب</span></div>
  <h3>{esc(sr["title"])}</h3>
  <ul class="ticks">{lis}</ul>
</article>''')
    return "".join(out)

def faq_html():
    return "".join(f'''<details class="qa reveal">
  <summary>{esc(f["q"])}</summary>
  <p>{esc(f["a"])}</p>
</details>''' for f in C["faqs"])

CSS = """
*,*::before,*::after{box-sizing:border-box}
:root{
  --ivory:#FBF3E3; --cream:#FFFDF9; --cream2:#F6EEDF; --espresso:#2C211B;
  --ink:#2A211C; --ink2:#6F645C; --rose:#D98F82; --peach:#F2B6A4;
  --blush:#F8DDD7; --rose-deep:#9E4F3B; --line:rgba(44,33,27,.10);
  --sh1:0 1px 2px rgba(58,38,22,.05),0 3px 12px rgba(58,38,22,.05);
  --sh2:0 2px 8px rgba(58,38,22,.06),0 18px 44px rgba(58,38,22,.10);
  --r:24px; --maxw:1120px;
  --font:'IBM Plex Sans Arabic','Noto Sans Arabic','Cairo','Segoe UI',Tahoma,Arial,sans-serif;
}
html{-webkit-text-size-adjust:100%;scroll-behavior:smooth}
body{margin:0;font-family:var(--font);color:var(--ink);background:var(--ivory);line-height:1.75;font-size:16px;overflow-x:hidden;
  background-image:radial-gradient(120% 60% at 100% 0%,#FFF9EE 0%,rgba(255,249,238,0) 55%),radial-gradient(90% 50% at 0% 100%,#F7E9D6 0%,rgba(247,233,214,0) 60%);
  background-attachment:fixed}
img,svg{max-width:100%}
a{color:var(--rose-deep);text-decoration:none}
a:hover{text-decoration:underline}
h1,h2,h3{line-height:1.3;margin:0;color:var(--espresso)}
.wrap{max-width:var(--maxw);margin:0 auto;padding:0 18px}
.kicker{margin:0 0 6px;font-size:12px;letter-spacing:.12em;text-transform:uppercase;font-weight:700;color:var(--rose-deep)}
.sect{padding:52px 0}
.sect h2{font-size:26px;margin-bottom:6px}
.sub{margin:0;color:var(--ink2);font-size:15px}
.logo{width:100%;height:100%;border-radius:14px;display:block}

/* header */
.hdr{position:sticky;top:0;z-index:60;background:rgba(251,243,227,.86);backdrop-filter:blur(16px) saturate(150%);border-bottom:1px solid rgba(44,33,27,.06)}
.hdr-in{display:flex;align-items:center;gap:14px;min-height:64px}
.brand{display:flex;align-items:center;gap:10px;font-weight:700;color:var(--espresso);font-size:17px}
.brand .mark{width:34px;height:34px;flex:0 0 auto}
.nav{display:none;gap:22px;margin-inline-start:auto;font-size:14.5px;font-weight:600}
.nav a{color:var(--ink2)}
.nav a:hover{color:var(--espresso);text-decoration:none}
.hdr .btn{margin-inline-start:auto}
.nav+.btn{margin-inline-start:12px}
.burger{margin-inline-start:auto;width:44px;height:44px;border-radius:12px;border:1px solid var(--line);background:var(--cream);display:grid;place-items:center;cursor:pointer}
.burger span{display:block;width:18px;height:2px;background:var(--espresso);position:relative}
.burger span::before,.burger span::after{content:'';position:absolute;left:0;width:18px;height:2px;background:var(--espresso)}
.burger span::before{top:-6px}.burger span::after{top:6px}
.mnav{display:none;padding:6px 0 14px;border-top:1px solid rgba(44,33,27,.06)}
.mnav.open{display:block}
.mnav a{display:block;padding:12px 2px;font-weight:600;color:var(--espresso);border-bottom:1px solid rgba(44,33,27,.05)}

/* buttons */
.btn{display:inline-flex;align-items:center;justify-content:center;gap:8px;min-height:48px;padding:0 20px;border-radius:14px;font:inherit;font-weight:600;font-size:15px;border:1px solid transparent;cursor:pointer;text-decoration:none!important;transition:transform .16s ease,background-color .16s ease}
.btn:active{transform:scale(.98)}
.btn-primary{background:var(--rose-deep);color:#FFFDF9;box-shadow:0 6px 18px rgba(158,79,59,.26)}
.btn-primary:hover{background:#8B4432}
.btn-ghost{background:transparent;color:var(--espresso);border-color:var(--line)}
.btn-ghost:hover{background:var(--cream2)}
.btn-sm{min-height:40px;padding:0 14px;font-size:13.5px;border-radius:11px}

/* hero */
.hero{padding:36px 0 10px}
.hero-grid{display:grid;gap:26px}
.hero h1{font-size:33px;letter-spacing:-.3px;margin-bottom:12px}
.hero .lead{color:var(--ink2);font-size:16px;max-width:46ch;margin:0 0 20px}
.chips{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:14px}
.chip{font-size:12.5px;font-weight:700;padding:5px 11px;border-radius:999px;background:var(--blush);color:#7C3E2E}
.chip.dark{background:var(--espresso);color:var(--ivory)}
.cta{display:flex;flex-wrap:wrap;gap:10px}
.note{font-size:12.5px;color:var(--ink2);margin:12px 0 0}
.hero-visual{display:flex;justify-content:center}
.phone{display:block;width:min(280px,74vw);border-radius:38px;background:var(--espresso);padding:9px;box-shadow:var(--sh2);overflow:hidden}
.phone img{display:block;width:100%;height:auto;border-radius:30px}
.hero-card{background:var(--espresso);border-radius:30px;padding:30px;text-align:center;width:min(300px,80vw);box-shadow:var(--sh2)}
.hero-card .logo{width:84px;height:84px;margin:0 auto 14px;border-radius:20px;box-shadow:0 10px 30px rgba(0,0,0,.35)}
.hero-card-name{color:#FFFCF4;font-weight:700;font-size:22px;margin:0}
.hero-card-sub{color:rgba(251,243,227,.7);font-size:13px;margin:2px 0 0}

/* screens */
.shots{display:flex;gap:14px;overflow-x:auto;padding:18px 2px 8px;scroll-snap-type:x mandatory;-webkit-overflow-scrolling:touch}
.shot{flex:0 0 auto;width:230px;margin:0;scroll-snap-align:start}
.shot-btn{padding:0;border:0;background:none;cursor:zoom-in;display:block;width:100%}
.shot .phone{width:100%;padding:7px;border-radius:30px}
.shot .phone img{border-radius:24px}
.shot figcaption{margin-top:8px;font-size:12.5px;color:var(--ink2);text-align:center}

/* features */
.grid{display:grid;gap:12px;margin-top:20px}
.card{background:var(--cream);border:1px solid var(--line);border-radius:var(--r);padding:20px;box-shadow:var(--sh1);transition:transform .2s ease,box-shadow .2s ease}
.card:hover{transform:translateY(-2px);box-shadow:var(--sh2)}
.card h3{font-size:16.5px;margin:10px 0 6px}
.card p{margin:0;color:var(--ink2);font-size:14.5px}
.ico{display:inline-grid;place-items:center;width:42px;height:42px;border-radius:13px;background:var(--blush);color:#7C3E2E}

/* steps */
.steps{list-style:none;margin:20px 0 0;padding:0;display:grid;gap:10px;counter-reset:none}
.steps li{display:flex;gap:12px;align-items:flex-start;background:var(--cream);border:1px solid var(--line);border-radius:18px;padding:15px 16px;font-size:14.5px;color:var(--ink2)}
.steps .num{flex:0 0 auto;width:28px;height:28px;border-radius:10px;display:grid;place-items:center;background:var(--espresso);color:var(--ivory);font-size:13px;font-weight:700;margin-top:2px}

/* releases */
.timeline{display:grid;gap:12px;margin-top:20px}
.rel{background:var(--cream);border:1px solid var(--line);border-radius:20px;padding:20px}
.rel-student{background:var(--cream2)}
.rel-head{display:flex;flex-wrap:wrap;align-items:center;gap:10px;margin-bottom:8px}
.rel-ver{font-weight:700;font-size:15px;background:var(--blush);color:var(--espresso);padding:2px 10px;border-radius:999px}
.rel-date{font-size:12.5px;color:var(--ink2)}
.badge{font-size:11.5px;font-weight:700;color:#3F6B52;background:#E6F0E7;padding:2px 9px;border-radius:999px}
.badge.quiet{color:var(--ink2);background:rgba(44,33,27,.06)}
.rel h3{font-size:16px;margin:0 0 4px}
.ticks{margin:6px 0 0;padding-inline-start:18px;color:var(--ink2);font-size:14.5px;line-height:1.85}
.ticks li{margin-bottom:3px}
.more{display:inline-block;margin-top:16px;font-weight:600;font-size:14px}

/* download */
.dl{display:grid;gap:22px;margin-top:20px;background:var(--ivory);border:1px solid rgba(44,33,27,.07);border-radius:26px;padding:22px;box-shadow:var(--sh1)}
.dl-head{display:flex;align-items:center;gap:12px}
.dl-head .logo{width:52px;height:52px;border-radius:14px}
.dl-name{margin:0;font-weight:700;font-size:18px}
.dl-ver{margin:0;font-size:13px;color:var(--ink2)}
.facts{display:grid;gap:8px;margin:18px 0 0}
.facts div{display:flex;justify-content:space-between;gap:12px;border-bottom:1px dashed rgba(44,33,27,.12);padding-bottom:8px;font-size:14px}
.facts dt{color:var(--ink2);margin:0}
.facts dd{margin:0;font-weight:600;color:var(--espresso)}
.dl-actions{display:flex;flex-wrap:wrap;gap:10px;margin-top:18px}
.warn{background:var(--cream2);border-radius:16px;padding:14px 16px;font-size:13.5px;color:#6B4A1E;margin-top:14px}

/* student + pricing */
.panel{background:var(--cream);border:1px solid var(--line);border-radius:var(--r);padding:22px;margin-top:14px}
.panel h3{font-size:17px;margin-bottom:6px}
.panel p{color:var(--ink2);font-size:14.5px;margin:0 0 10px}
.price{display:grid;gap:18px;background:var(--espresso);color:var(--ivory);border-radius:26px;padding:26px 22px;margin-top:26px}
.price .kicker{color:var(--peach)}
.price-num{font-size:36px;font-weight:700;color:#FFFCF4;margin:0;line-height:1.2}
.price-num span{font-size:15px;color:rgba(251,243,227,.72);font-weight:600}
.price p{color:rgba(251,243,227,.82);font-size:14.5px;margin:6px 0}
.price .btn-primary{background:var(--rose);color:#2C211B;box-shadow:none}
.price .btn-primary:hover{background:var(--peach)}
.price .btn-ghost{color:var(--ivory);border-color:rgba(251,243,227,.3)}
.copy{display:flex;flex-wrap:wrap;gap:10px;align-items:center;margin-top:14px}

/* faq */
.faq{display:grid;gap:8px;margin-top:20px}
.qa{background:var(--cream);border:1px solid var(--line);border-radius:16px;padding:2px 16px}
.qa summary{list-style:none;cursor:pointer;display:flex;justify-content:space-between;align-items:center;gap:12px;min-height:48px;font-weight:600;font-size:15px;color:var(--espresso)}
.qa summary::-webkit-details-marker{display:none}
.qa summary::after{content:'+';font-size:20px;color:var(--rose-deep)}
.qa[open] summary::after{content:'−'}
.qa p{margin:0 0 14px;color:var(--ink2);font-size:14.5px}

/* footer */
.ftr{border-top:1px solid var(--line);margin-top:40px;padding:26px 0 34px;display:grid;gap:16px}
.ftr-brand{display:flex;align-items:center;gap:12px}
.ftr-brand .logo{width:40px;height:40px;border-radius:12px}
.ftr-name{margin:0;font-weight:700;font-size:16px}
.ftr-line{margin:0;font-size:12.5px;color:var(--ink2)}
.ftr-links{display:flex;flex-wrap:wrap;gap:8px 18px;font-size:13.5px;font-weight:600}
.ftr-small{font-size:12px;color:var(--ink2);margin:0}

/* lightbox */
dialog.lb{border:0;padding:0;background:transparent;max-width:100vw;max-height:100vh}
dialog.lb::backdrop{background:rgba(20,14,11,.86)}
.lb-in{display:flex;flex-direction:column;align-items:center;gap:10px;padding:16px}
.lb-in img{max-height:82vh;width:auto;border-radius:18px}
.lb-cap{color:#FBF3E3;font-size:13px;margin:0}
.lb-close{position:absolute;top:10px;inset-inline-end:10px;width:44px;height:44px;border-radius:50%;border:0;background:rgba(255,253,249,.92);font-size:22px;line-height:1;cursor:pointer}

/* reveal */
html.js .reveal{opacity:0;transform:translateY(14px);transition:opacity .5s ease,transform .5s ease}
html.js .reveal.in{opacity:1;transform:none}

@media (min-width:760px){
  .sect{padding:70px 0}
  .sect h2{font-size:32px}
  .hero h1{font-size:46px}
  .hero .lead{font-size:17.5px}
  .hero-grid{grid-template-columns:1.1fr .9fr;align-items:center;gap:40px}
  .grid{grid-template-columns:1fr 1fr;gap:14px}
  .grid.three{grid-template-columns:repeat(3,1fr)}
  .price{grid-template-columns:1fr 1fr;align-items:center;padding:34px}
  .dl{grid-template-columns:1.15fr .85fr;align-items:start;padding:30px}
  .ftr{grid-template-columns:1fr auto;align-items:center}
  .ftr-small{grid-column:1/-1}
  .shot{width:270px}
}
@media (min-width:980px){
  .nav{display:flex}
  .burger,.mnav{display:none!important}
  .hdr .btn{margin-inline-start:12px}
  .grid{grid-template-columns:repeat(4,1fr)}
  .grid.two{grid-template-columns:1fr 1fr}
}
@media (prefers-reduced-motion:reduce){
  html{scroll-behavior:auto}
  *{transition:none!important;animation:none!important}
  html.js .reveal{opacity:1;transform:none}
}
"""

JS = """
(function(){
  var b=document.querySelector('.burger'),m=document.querySelector('.mnav');
  if(b&&m){b.addEventListener('click',function(){var o=m.classList.toggle('open');b.setAttribute('aria-expanded',o?'true':'false')});}
  var reduce=window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var items=document.querySelectorAll('.reveal');
  if(reduce||!('IntersectionObserver' in window)){items.forEach(function(el){el.classList.add('in')});}
  else{var io=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting){e.target.classList.add('in');io.unobserve(e.target)}})},{rootMargin:'0px 0px -8% 0px'});items.forEach(function(el){io.observe(el)});}
  var dlg=document.querySelector('dialog.lb');
  document.querySelectorAll('.shot-btn').forEach(function(btn){
    btn.addEventListener('click',function(){
      if(!dlg)return;
      var img=dlg.querySelector('img'),cap=dlg.querySelector('.lb-cap');
      img.src=btn.getAttribute('data-full');img.alt=btn.getAttribute('data-cap')||'';
      cap.textContent=btn.getAttribute('data-cap')||'';
      if(dlg.showModal){dlg.showModal()}else{dlg.setAttribute('open','')}
    });
  });
  if(dlg){
    dlg.addEventListener('click',function(e){if(e.target===dlg)dlg.close();});
    var c=dlg.querySelector('.lb-close');if(c)c.addEventListener('click',function(){dlg.close()});
  }
  document.querySelectorAll('[data-copy]').forEach(function(el){
    el.addEventListener('click',function(){
      var t=el.getAttribute('data-copy'),old=el.textContent;
      function done(){el.textContent='اتنسخ ✓';setTimeout(function(){el.textContent=old},1600)}
      if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t).then(done,function(){fallback()})}else{fallback()}
      function fallback(){var ta=document.createElement('textarea');ta.value=t;document.body.appendChild(ta);ta.select();try{document.execCommand('copy');done()}catch(e){el.textContent='مش قادر ينسخ'}document.body.removeChild(ta)}
    });
  });
})();
"""

def build():
    scr = C.get("screens") or []
    base = (C["site"].get("url") or "").rstrip("/")
    og_image = (base + "/assets/og.png") if base else "assets/og.png"
    canonical_tag = f'<link rel="canonical" href="{base}/">' if base else ""
    nav = [("features","المميزات"),("screens","الشاشات"),("updates","التحديثات"),("download","التحميل"),("faq","الأسئلة")]
    nav_html = "".join(f'<a href="#{a}">{esc(t)}</a>' for a,t in nav if a != "screens" or scr)
    mnav_html = "".join(f'<a href="#{a}">{esc(t)}</a>' for a,t in nav if a != "screens" or scr)
    doc = f"""<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>مِداد — {esc(C['site']['tagline'])}</title>
<meta name="description" content="مِداد تطبيق أندرويد للمدرسين: امتحانات أونلاين، كود لكل طالب، تصحيح تلقائي، متابعة لحظية، وتقرير ولي أمر بضغطة واتساب.">
<meta property="og:title" content="مِداد — {esc(C['site']['tagline'])}">
<meta property="og:description" content="امتحانك أونلاين، وتصحيحه بيخلص لوحده. تطبيق أندرويد للمدرسين.">
<meta property="og:type" content="website">
<meta property="og:image" content="{og_image}">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#FBF3E3">
<link rel="icon" href="assets/logo.svg" type="image/svg+xml">
{canonical_tag}
<script>document.documentElement.classList.add("js")</script>
<style>{CSS}</style>
</head>
<body>
<header class="hdr">
  <div class="wrap hdr-in">
    <a class="brand" href="#top"><span class="mark">{LOGO}</span><span>مِداد</span></a>
    <nav class="nav" aria-label="أقسام الموقع">{nav_html}</nav>
    <a class="btn btn-primary btn-sm" href="{esc(T['arm64'])}">حمّل التطبيق</a>
    <button class="burger" type="button" aria-label="القائمة" aria-expanded="false" aria-controls="mnav"><span></span></button>
  </div>
  <nav class="mnav" id="mnav" aria-label="أقسام الموقع">{mnav_html}<a href="{esc(L['whatsapp'])}">واتساب {esc(L['phone'])}</a></nav>
</header>

<main id="top">
<section class="hero">
  <div class="wrap hero-grid">
    <div>
      <div class="chips"><span class="chip dark">أندرويد فقط</span><span class="chip">نسخة {esc(T['version'])}</span><span class="chip">مش على جوجل بلاي</span></div>
      <h1>{esc(C['hero']['title'])}</h1>
      <p class="lead">{esc(C['hero']['lead'])}</p>
      <div class="cta">
        <a class="btn btn-primary" href="{esc(T['arm64'])}">حمّل التطبيق للأندرويد</a>
        <a class="btn btn-ghost" href="#features">اكتشف المميزات</a>
      </div>
      <p class="note">{esc(C['hero']['note'])}</p>
    </div>
    <div class="hero-visual">{hero_visual()}</div>
  </div>
</section>

{screens_section()}

<section class="sect" id="features">
  <div class="wrap">
    <p class="kicker">المميزات</p>
    <h2>كل اللي المدرس محتاجه في مكان واحد</h2>
    <p class="sub">كل حاجة مكتوبة هنا موجودة في النسخة اللي بتنزّلها من الموقع.</p>
    <div class="grid">{features_html(C['features'])}</div>
  </div>
</section>

<section class="sect" id="how">
  <div class="wrap">
    <p class="kicker">إزاي بتبدأ</p>
    <h2>من التحميل لأول امتحان</h2>
    <ol class="steps">{steps_html()}</ol>
  </div>
</section>

<section class="sect" id="updates">
  <div class="wrap">
    <p class="kicker">التحديثات</p>
    <h2>آخر تحديثات التطبيق</h2>
    <p class="sub">النسخة الحالية {esc(T['version'])}، وآخر تحديث {esc(T['released'])}.</p>
    <div class="timeline">{releases_html()}</div>
    <a class="more" href="{esc(T['allReleases'])}">كل الإصدارات وملفات التحميل</a>
  </div>
</section>

<section class="sect" id="download">
  <div class="wrap">
    <p class="kicker">التحميل</p>
    <h2>حمّل مِداد للمدرس</h2>
    <p class="sub">أندرويد فقط. مفيش نسخة iOS ولا ويندوز.</p>
    <div class="dl">
      <div>
        <div class="dl-head"><span class="logo">{LOGO}</span><div><p class="dl-name">مِداد للمدرس</p><p class="dl-ver">نسخة {esc(T['version'])} · أندرويد</p></div></div>
        <dl class="facts">
          <div><dt>آخر تحديث</dt><dd>{esc(T['released'])}</dd></div>
          <div><dt>حجم نسخة 64</dt><dd>{esc(T['sizeArm64'])}</dd></div>
          <div><dt>حجم نسخة 32</dt><dd>{esc(T['sizeArm32'])}</dd></div>
          <div><dt>بيشتغل على</dt><dd>أندرويد فقط</dd></div>
        </dl>
        <div class="dl-actions">
          <a class="btn btn-primary" href="{esc(T['arm64'])}">تحميل نسخة 64</a>
          <a class="btn btn-ghost" href="{esc(T['arm32'])}">نسخة 32</a>
        </div>
        <p class="note">التطبيق مش على جوجل بلاي، التحميل من صفحة الإصدارات. <a href="{esc(T['releasePage'])}">صفحة الإصدار</a></p>
      </div>
      <div>
        <div class="warn">قبل ما تثبّت: جرّب نسخة 64 الأول. لو موبايلك رفضها، نزّل نسخة 32. لو بلاي بروتكت وقف التثبيت، اضغط «التثبيت على أي حال».</div>
        <div class="panel">
          <h3>للطلبة</h3>
          <p>الطالب بيدخل بكود من مدرسه، مش بحساب. الكود بيشتغل مرة واحدة من أي موبايل من غير تحميل.</p>
          <div class="cta"><a class="btn btn-ghost btn-sm" href="{esc(L['web'])}">دخول الطالب بكود</a><a class="btn btn-ghost btn-sm" href="{esc(S['releasePage'])}">تطبيق الطالب {esc(S['version'])}</a></div>
        </div>
        <div class="panel">
          <h3>للمدرس على الكمبيوتر</h3>
          <p>نفس الحساب على نسخة الويب، لو حابب ترفع امتحان من اللابتوب.</p>
          <a class="btn btn-ghost btn-sm" href="{esc(L['teacherWeb'])}">دخول المدرس</a>
        </div>
      </div>
    </div>

    <div class="price">
      <div>
        <p class="kicker">الاشتراك</p>
        <p class="price-num">{esc(P['monthly'])} <span>جنيه / شهر</span></p>
        <p>أو {esc(P['yearly'])} جنيه في السنة.</p>
        <p>{esc(P['model'])}</p>
        <p>{esc(P['firstFive'])}</p>
      </div>
      <div>
        <p>{esc(P['pay'])}</p>
        <p>بعد التحويل ابعت رسالة واتساب فيها اسمك، والاشتراك بيتفعّل.</p>
        <div class="copy">
          <a class="btn btn-primary" href="{esc(L['whatsapp'])}">كلّمنا على واتساب</a>
          <button class="btn btn-ghost btn-sm" type="button" data-copy="{esc(P['vodafone'])}">انسخ الرقم</button>
        </div>
      </div>
    </div>
  </div>
</section>

<section class="sect" id="faq">
  <div class="wrap">
    <p class="kicker">الأسئلة الشائعة</p>
    <h2>أسئلة بتتكرر</h2>
    <div class="faq">{faq_html()}</div>
  </div>
</section>
</main>

<footer class="ftr">
  <div class="wrap ftr" style="border:0;margin:0;padding:0;display:contents"></div>
  <div class="wrap" style="display:grid;gap:16px">
    <div class="ftr-brand"><span class="logo">{LOGO}</span><div><p class="ftr-name">مِداد</p><p class="ftr-line">امتحانات أونلاين للمدرسين · أندرويد فقط</p></div></div>
    <div class="ftr-links">
      <a href="#features">المميزات</a><a href="#updates">التحديثات</a><a href="#download">التحميل</a><a href="#faq">الأسئلة الشائعة</a>
      <a href="{esc(L['whatsapp'])}">واتساب {esc(L['phone'])}</a>
    </div>
    <p class="ftr-small">صفحة فيسبوك رسمية: لسه بتتجهز. حقوق مِداد {C['site']['year']}. {esc(C['site']['checked'])}.</p>
  </div>
</footer>

<dialog class="lb"><div class="lb-in"><button class="lb-close" type="button" aria-label="اقفل">×</button><img src="" alt=""><p class="lb-cap"></p></div></dialog>
<script>{JS}</script>
</body>
</html>
"""
    (ROOT / "index.html").write_text(doc, encoding="utf-8")
    print("index.html", len(doc), "bytes; screens:", len(scr))

if __name__ == "__main__":
    build()
