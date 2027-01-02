#!/usr/bin/env python3
"""Writes the pages in website/. Run from anywhere: python3 tool/website/build.py"""
import html, re
from pathlib import Path
R = Path(__file__).resolve().parents[2]
W = R / "website"
SITE = "https://tapinfit.in"
GH = "https://github.com/dakshhpanchal/tapIn"
DL = GH + "/releases/latest"
FOODS = "1,500"  # rounded down: see the two Indian packs in assets/food_packs/manifest.json

WM = '<span aria-hidden="true">tap<svg viewBox="0 0 40 70"><path d="M0 0H40V15H29V55H40V70H0V55H11V15H0Z" fill="currentColor"/></svg>n</span>'
LOGO = f'<a class="wm" href="{{home}}" aria-label="tapIn, home"><img src="mark-on-dark.svg" alt="" width="32" height="32">{WM}</a>'

def head(title, desc, slug, extra=""):
    url = SITE + "/" + slug
    return f'''<!doctype html>
<html lang="en-IN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="{url}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="tapIn">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}/media/share.jpg">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:site" content="@tapinfitin">
<meta name="theme-color" content="#0b0b0d">
<link rel="icon" href="favicon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="media/icon-180.png">
<link rel="preload" href="fonts/Sora.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="style.css">
{extra}</head>
<body id="top">
<a class="skip" href="#main">Skip to content</a>
'''

def nav(home):
    p = "" if home else "index.html"
    return f'''<nav aria-label="Main"{' class="over"' if home else ''}><div class="in">
{LOGO.format(home="#top" if home else "index.html")}
<ul id="links"><li><a href="{p}#food">Food</a></li><li><a href="{p}#gym">Gym</a></li><li><a href="{p}#progress">Progress</a></li><li><a href="{p}#trends">Trends</a></li><li><a href="{p}#habits">Habits</a></li><li><a href="{p}#privacy">Privacy</a></li></ul>
<button class="menu" type="button" aria-expanded="false" aria-controls="links">Menu</button>
<a class="btn small" href="{p}#get">Get the app</a>
</div></nav>
'''

FOOT = f'''<footer><div class="in">
<div class="about">{LOGO.format(home="index.html")}<p>Food, gym and habits in one Android app.</p></div>
<div><h2>App</h2><ul><li><a href="index.html#food">Food</a></li><li><a href="index.html#gym">Gym</a></li><li><a href="index.html#trends">Trends</a></li><li><a href="index.html#habits">Habits</a></li><li><a href="{DL}">Download</a></li></ul></div>
<div><h2>Guides</h2><ul><li><a href="indian-food-calorie-counter.html">Indian food calorie counter</a></li><li><a href="workout-tracker.html">Workout tracker</a></li><li><a href="how-it-works.html">How the numbers work</a></li></ul></div>
<div><h2>Follow</h2><ul><li><a href="https://www.youtube.com/@tapin.fitapp">YouTube</a></li><li><a href="https://www.instagram.com/tapinfit.in/">Instagram</a></li><li><a href="https://x.com/tapinfitin">X</a></li><li><a href="{GH}">GitHub</a></li></ul></div>
<div><h2>Help</h2><ul><li><a href="support.html">Support</a></li><li><a href="privacy.html">Privacy policy</a></li><li><a href="credits.html">Credits and licences</a></li></ul></div>
<p class="fine">tapIn is free software under GPL-3.0, built on <a href="https://github.com/simonoppowa/OpenNutriTracker">OpenNutriTracker</a>. Food values are estimates, and tapIn isn’t a medical app.</p>
</div></footer>
<script src="site.js" defer></script>
</body>
</html>
'''

def pic(name, alt, w, h, cls="", sizes="(max-width:700px) 90vw, 600px", small=True, lazy=True):
    ss = f' srcset="media/{name}-s.webp {w//2}w,media/{name}.webp {w}w" sizes="{sizes}"' if small else ""
    return f'<img{f" class={chr(34)}{cls}{chr(34)}" if cls else ""} src="media/{name}.webp"{ss} width="{w}" height="{h}" alt="{alt}"{" loading=lazy" if lazy else ""} decoding="async">'

def size(name):
    from PIL import Image
    return Image.open(W / "media" / f"{name}.webp").size

def img(name, alt, cls="", sizes="(max-width:700px) 90vw, 560px", lazy=True):
    w, h = size(name)
    return pic(name, alt, w, h, cls, sizes, (W / "media" / f"{name}-s.webp").exists(), lazy)

def device(name, alt, cls="", lazy=True, video=False):
    """A capture or recording inside the rendered phone frame (media/frame.webp has a see-through screen)."""
    w, h = size(name)
    inner = (f'<video muted loop playsinline preload="none" poster="media/{name}.webp" data-src="media/{name}.mp4" width="{w}" height="{h}" aria-label="{alt}"></video>'
             if video else img(name, alt, "", "(max-width:700px) 70vw, 340px", lazy))
    return f'<div class="device {cls}">{inner}<img class="frame" src="media/frame.webp" width="878" height="1860" alt="" loading="lazy" decoding="async"></div>'

# ---------------------------------------------------------------- home
def home():
    faq = [
     ("Is tapIn really free?", "Yes. There are no ads, no subscription and nothing locked behind a paid plan."),
     ("Does it work without internet?", "Yes. Your log, the built-in foods, workouts and habits all work offline. Searching packaged products and new barcodes needs a connection."),
     ("Which Indian foods are in it?", f"Over {FOODS} foods and dishes, from the Indian Food Composition Tables and the Indian Nutrient Databank. For packaged food, search or scan it through Open Food Facts."),
     ("What happens if I change phones?", "Export a backup file from Settings, move it to the new phone and import it there. Nothing is uploaded, so without that file a lost phone means a lost log."),
     ("Can I bring my data from another app?", "You can import a Loop Habit Tracker backup and an OpenNutriTracker export."),
     ("Is there an iPhone version?", "Not yet. tapIn is for Android 8 and newer."),
     ("How accurate are the numbers?", "They’re estimates. Food tables are averages and packets can be wrong, so watch your weekly trend more than any single day."),
    ]
    import json
    ld = json.dumps({"@context": "https://schema.org", "@graph": [
        {"@type": "MobileApplication", "name": "tapIn", "operatingSystem": "Android 8.0+", "applicationCategory": "HealthApplication", "url": SITE + "/", "downloadUrl": DL, "image": SITE + "/media/share.jpg", "offers": {"@type": "Offer", "price": "0", "priceCurrency": "INR"}},
        {"@type": "FAQPage", "mainEntity": [{"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in faq]}]}, ensure_ascii=False)
    b = head("tapIn: food, gym and habits in one Android app", "Log Indian food, workouts and habits in one free Android app. No account, no ads, and your log stays on your phone.", "", f'<script type="application/ld+json">{ld}</script>\n') + nav(True)
    b += f'''<main id="main">
<header class="hero">
<video class="bg" autoplay muted loop playsinline poster="media/hero.webp" aria-hidden="true"><source src="media/hero-m.mp4" type="video/mp4" media="(max-width:700px)"><source src="media/hero.mp4" type="video/mp4"></video>
<div class="in">
<div class="txt"><h1>Eat.<br>Train.<br>Track.</h1>
<p>Your food, your workouts and your habits in one Android app.</p>
<div class="go"><a class="btn" href="#get">Get the app</a><a class="txtlink" href="#film">See it move</a></div>
<p class="small">Free. No account. Android 8 and newer.</p></div>
{img("r-hero", "Two phones running tapIn: the Home screen with calories left, and an exercise’s progress chart", "shot", "(max-width:700px) 92vw, 50vw", False)}
</div>
<button class="pause" type="button" aria-label="Pause the background video" aria-pressed="false"><svg viewBox="0 0 20 20" aria-hidden="true"><path class="p1" d="M6 4V16M14 4V16"/><path class="p2" d="M6 3.500L16 10L6 16.500Z"/></svg></button>
</header>

<ul class="facts in"><li><b>{FOODS}+</b> Indian foods, offline</li><li><b>0</b> ads</li><li><b>0</b> accounts to make</li><li><b>₹0</b> for everything</li></ul>

<section class="sec film" id="film">
<div class="in mid rv"><h2>Your whole day, on one phone</h2><p class="lead">What you ate, what you lifted and what you kept up, side by side. So the week makes sense at a glance.</p></div>
<div class="reel rv"><video muted loop playsinline preload="none" poster="media/film.webp" data-src="media/film.mp4" width="1920" height="1080" aria-label="Five phones on a dark floor showing Home, Diary, Gym, Trends and Habits in tapIn"></video></div>
</section>

<section class="plate" id="food">
<div class="photo">
<img src="media/thali.webp" srcset="media/thali-s.webp 1200w,media/thali.webp 2400w" sizes="(max-width:860px) 100vw, 60vw" width="2400" height="1800" loading="lazy" alt="A steel plate with a roti, a bowl of dal, bhindi and raita, on a woven mat">
<div id="tags" role="group" aria-label="Tap a food to add one more serving"></div>
</div>
<div class="say"><h2>Log what’s on your plate</h2>
<p>Count roti in rotis and dal in bowls. tapIn does the grams. Go on, tap the food.</p>
<ul id="bill"></ul>
<p class="sum"><span>This lunch</span><b><output id="kcal">532</output> kcal</b></p>
</div>
</section>

<section class="sec"><div class="in">
<div class="bento">
<div class="tile a rv"><div class="tx"><h3>Search it, set the serving, done</h3><p>That’s the real app at normal speed. Kela finds banana, palak finds spinach, and what you eat often is one tap away.</p></div>{device("vid-food", "Screen recording: searching chapati, choosing two and adding them to dinner", "", True, True)}</div>
<figure class="tile b rv">{img("dosa", "Two masala dosas on steel plates with chutney and sambar", "", "(max-width:900px) 92vw, 560px")}<figcaption><b>Masala dosa</b><span>1 dosa, 346 kcal</span></figcaption></figure>
<div class="tile c rv"><div class="tx"><h3>Packets too</h3><p>Scan the barcode and the food comes up. If nobody has added it yet, you can.</p></div><div class="scan" aria-hidden="true"><svg viewBox="0 0 100 34" preserveAspectRatio="none">{"".join(f'<rect x="{x}" width="{w}" height="34"/>' for x,w in [(0,3),(6,2),(11,5),(19,2),(24,3),(31,6),(40,2),(45,4),(52,2),(57,6),(66,3),(72,2),(77,5),(85,2),(90,3),(97,3)])}</svg><i></i></div></div>
<div class="tile d rv">{img("r-ring", "Close-up of the Home screen: calories left, carbs, fat and protein", "", "(max-width:900px) 92vw, 760px")}<div class="tx"><h3>Not only calories</h3><p>Carbs, fat and protein against your own targets, plus fibre, iron, calcium and more.</p></div></div>
</div>
</div></section>

<section class="gym" id="gym">
<div class="rack" aria-hidden="true"><img src="media/rack.webp" srcset="media/rack-s.webp 1300w,media/rack.webp 2600w" sizes="100vw" width="2600" height="1406" loading="lazy" alt=""><img src="media/rack.webp" srcset="media/rack-s.webp 1300w,media/rack.webp 2600w" sizes="100vw" width="2600" height="1406" loading="lazy" alt=""></div>
<div class="in"><h2>Know what to beat<br>before you lift</h2></div>
</section>

<section class="sec tight"><div class="in steps">
<div class="hold">{device("vid-gym", "Screen recording: ticking off sets of bench press, with last time’s numbers under each", "", True, True)}</div>
<ol>
<li><h3>Last time is right there</h3><p>Every set shows the weight, reps and RIR from your last session, straight under today’s boxes. No scrolling back.</p></li>
<li><h3>Tick it and move on</h3><p>Same as last time? One tap. Did more? Change the number first. Your next session starts from there.</p></li>
<li><h3>Lock the phone</h3><p>The current exercise, last time’s numbers and the timer stay on your lock screen while you train.</p></li>
<li><h3>Your plan, your machines</h3><p>Build workouts from your own exercises, in kilos, pounds or plate numbers. Save the seat setting and a note for next time.</p></li>
</ol>
</div></section>

<section class="sec light" id="progress"><div class="in split">
<div class="pic rv">{img("r-progress", "Two phones: an exercise chart with weight, reps and RIR for each session, and the Progress screen with every lift from first to latest", "shot", "(max-width:900px) 92vw, 640px")}</div>
<div class="rv"><h2>Proof that it’s working</h2><p class="lead">Every exercise keeps its own chart, from your first workout to your latest.</p>
<ul class="list"><li><b>Records that count</b><span>A heavier weight is a record. So are more reps at the same weight.</span></li><li><b>Sets for each muscle</b><span>See what you trained this week, and what you skipped.</span></li><li><b>Rest days are days too</b><span>Log one, and the gap in your week is a choice.</span></li></ul></div>
</div></section>

<section class="macro" id="trends">
{img("r-weight", "Close-up of the weight chart in Trends, going down over two months", "", "100vw")}
<div class="in"><h2>One day means nothing. The week does.</h2><p class="lead">A salty dinner can add a kilo overnight. tapIn averages each week and compares it with the one before.</p></div>
</section>
<section class="sec burn"><div class="in">
<div class="versus rv"><div><b>3,075</b><span>kcal a day, says the formula</span></div><div><b>2,410</b><span>kcal a day, say the logs</span></div></div>
<div class="top rv"><h3>What you really burn</h3><div><p class="lead">A formula guesses your maintenance from your age and height. After about two weeks of logs, tapIn works it out from what you ate and what your weight did. If your goal is off, it suggests a small change. Nothing moves until you tap Apply.</p><a class="txtlink" href="how-it-works.html">See the maths</a><p class="small">The numbers are from the sample profile in these screenshots.</p></div></div>
</div></section>

<section class="sec habits" id="habits"><div class="in mid">
<h2 class="rv">Small things, every day</h2>
<p class="lead rv">Creatine, a walk, sleep by eleven. Tick them in the app, on a home screen widget or straight from the reminder.</p>
{img("r-habits", "Three phones: the Habits list in the middle, with one habit’s calendar and score on either side", "shot rv", "(max-width:900px) 120vw, 1100px")}
<ul class="three rv"><li><b>Miss a day without losing it all</b><span>The score dips and recovers. It doesn’t go back to zero.</span></li><li><b>Any rhythm</b><span>Every day, three times a week, or a number like pages read.</span></li><li><b>Coming from Loop Habit Tracker?</b><span>Import your backup and keep every streak.</span></li></ul>
</div></section>

<section class="sec also"><div class="in">
<h2 class="rv">And the rest of your day</h2>
<div class="bento">
<div class="tile e rv">{img("r-themes", "Three phones showing Home in light, dark and Material You colours", "", "(max-width:900px) 92vw, 760px")}<div class="tx"><h3>Light, dark or your own colours</h3><p>Material You takes them from your wallpaper.</p></div></div>
<div class="tile f rv"><div class="tx"><h3>Steps</h3><p>Type them in, or let Health Connect fill them.</p></div>{img("c-stepbar", "Today’s steps on Home: 7,842 of 8,000", "ui bar")}{img("c-steps", "Steps over 30 days against a daily goal", "ui")}</div>
<div class="tile g rv"><div class="tx"><h3>Water</h3><p>Add a glass from Home. Switch it off if you don’t want it.</p></div>{img("c-water", "Water chart against a daily goal", "ui")}</div>
<div class="tile g rv"><div class="tx"><h3>Fasting timer</h3><p>Just a clock. No streaks and no pressure.</p></div>{img("c-fast", "Fasting timer at 11 hours of 16", "ui ring")}</div>
<div class="tile g rv"><div class="tx"><h3>Family profiles</h3><p>Separate logs for each person on one phone.</p></div>{img("c-profiles", "Two profiles on one phone", "ui")}</div>
</div>
</div></section>

<section class="sec light free"><div class="in">
<p class="zero rv">₹0</p>
<div class="rv"><h2>Free means free</h2><p class="lead">There’s no trial that runs out and no Pro plan hiding the good parts. The code is public, so anyone can check what it does.</p><a class="txtlink" href="{GH}">Read the code on GitHub</a></div>
</div></section>

<section class="sec" id="privacy"><div class="in">
<div class="top rv"><h2>Your log stays on your phone</h2><p class="lead">No account and no tapIn server. What you eat, lift, weigh and tick is encrypted and kept on your phone.</p></div>
<div class="sides"><div class="rv"><h3>Never leaves</h3><ul><li>Your diary, weight and water</li><li>Your workouts and records</li><li>Your habits and steps</li><li>Your height, age and goals</li></ul></div>
<div class="rv"><h3>Leaves only when you use it</h3><ul><li>Packaged food searches and barcodes go to Open Food Facts</li><li>Products you choose to share, after you’ve checked them</li><li>AI meal reading, off until you add your own key</li></ul></div></div>
<p class="more"><a class="txtlink" href="privacy.html">Read the privacy policy</a></p>
</div></section>

<section class="sec light" id="questions"><div class="in qs">
<h2 class="rv">Questions</h2>
<div>{"".join(f"<details><summary>{q}</summary><p>{a}</p></details>" for q, a in faq)}</div>
</div></section>

<section class="end" id="get">
<img class="bgi" src="media/end.webp" srcset="media/end-s.webp 1280w,media/end.webp 2560w" sizes="100vw" width="2560" height="1440" loading="lazy" alt="">
<div class="in"><div class="txt"><h2>Log your next meal</h2>
<p>Download tapIn from GitHub and open the file on your phone. Most phones need the one marked <span class="nb">arm64-v8a</span>. Google Play is coming.</p>
<div class="go"><a class="btn" href="{DL}">Download for Android</a><a class="txtlink" href="support.html#install">Help with installing</a></div></div>
{img("r-end", "Three phones showing tapIn’s Gym, Home and Diary screens", "shot", "(max-width:900px) 100vw, 56vw")}</div>
</section>
</main>
'''
    return b + FOOT

# ------------------------------------------------------------ other pages
def page(slug, title, desc, h1, lead, body, cls=""):
    return head(title, desc, slug) + nav(False) + f'<main id="main" class="doc {cls}"><div class="in"><h1>{h1}</h1>{f"<p class=lead>{lead}</p>" if lead else ""}\n{body}\n</div></main>\n' + FOOT

def policy():
    out, ul = [], False
    lead = ""
    for l in (R / "assets/legal/privacy_policy.txt").read_text().splitlines():
        l = l.strip()
        if ul and not l.startswith("- "): out.append("</ul>"); ul = False
        if not l or l == "# Privacy Policy": continue
        t = html.escape(l, quote=False).replace("'", "’").replace("support@tapinfit.in", '<a href="mailto:support@tapinfit.in">support@tapinfit.in</a>')
        if l.startswith("Last updated"): lead = t
        elif l.startswith("# "): out.append(f"<h2>{t[2:].capitalize().replace('health connect','Health Connect')}</h2>")
        elif l.startswith("- "):
            if not ul: out.append("<ul>"); ul = True
            out.append(f"<li>{t[2:]}</li>")
        else: out.append(f"<p>{t}</p>")
    if ul: out.append("</ul>")
    return page("privacy", "Privacy policy | tapIn", "What tapIn stores, what leaves your phone, and how to delete it.", "Privacy policy", lead, "\n".join(out))

def pages():
    cta = f'<p class="cta"><a class="btn" href="{DL}">Download for Android</a></p>'
    yield "index.html", home()
    yield "privacy.html", policy()
    yield "support.html", page("support", "Support | tapIn", "Help with installing tapIn, moving your data and deleting it.", "Support", 'Write to <a href="mailto:support@tapinfit.in">support@tapinfit.in</a>. Say which phone you have and what you expected to happen.', f'''
<h2 id="install">Installing</h2><ol><li>Open the <a href="{DL}">latest release</a> on your phone.</li><li>Download the file marked <span class="nb">arm64-v8a</span>. Older 32-bit phones need <span class="nb">armeabi-v7a</span>.</li><li>Open it. Android will ask you to allow installs from your browser the first time.</li></ol>
<h2>Updating</h2><p>Install the newer file over the old one. Your data stays. Don’t uninstall first, because that deletes your log.</p>
<h2>Moving to a new phone</h2><p>Go to Settings and export your data. Send the file to the new phone, then import it from Settings there. The file isn’t encrypted, so keep it somewhere safe.</p>
<h2>Reminders arrive late or not at all</h2><p>Some phones stop apps in the background to save battery. In Android’s settings, open tapIn’s battery options and choose the unrestricted one.</p>
<h2>A food has the wrong numbers</h2><p>For a packaged product, you can correct it on Open Food Facts from inside the app. For a built-in food, email us its name.</p>
<h2 id="delete">Deleting your data</h2><p>tapIn has no account and no server, so there’s nothing for us to delete. You can remove single entries, use the reset options in Settings, or uninstall the app, which deletes everything on the phone. Backup files you exported are yours to delete.</p>
<p>If you submitted products to Open Food Facts, contact them about those.</p>
<h2>Reporting a bug</h2><p>Email us, or open an issue on <a href="{GH}/issues">GitHub</a>.</p>''')
    yield "how-it-works.html", page("how-it-works", "How the numbers work | tapIn", "Where tapIn’s calorie goal, maintenance estimate, weight trend and food values come from.", "How the numbers work", "Every number in tapIn is an estimate. This is how each one is made, so you can decide how much to trust it.", f'''
<h2>Your first calorie goal</h2><p>It starts from the Institute of Medicine’s 2005 energy equation, which uses your age, height, weight, sex and activity level. Your weekly weight goal is added or taken off, at 7,700 kcal for each kilo. You can type your own goal instead.</p>
<h2>Maintenance from your logs</h2><p>This looks at the last 28 days.</p>
<p class="sumline">average kcal eaten − (change in average weight × 7,700 ÷ days)</p>
<p>It needs at least 14 logged days. Days under 1,000 kcal don’t count, because they’re usually half logged. Days you didn’t log are assumed to look like the ones you did, so patchy logging makes it less accurate.</p>
<p><b>An example.</b> You ate 2,190 kcal a day and your average weight dropped 1.4 kg in 29 days. That’s 1.4 × 7,700 ÷ 29, or about 370 kcal a day from your body. So you burn about 2,560.</p>
<h2>Suggested goal changes</h2><p>If your goal is 100 kcal or more away from what your plan needs, tapIn suggests a change. It’s never more than 150 kcal at a time, and it only happens if you tap Apply.</p>
<h2>Your weight trend</h2><p>Weight jumps around with salt, sleep and water. tapIn draws a 7-day average through your weigh-ins and uses that for the weekly change, not single readings.</p>
<h2>Averages in Trends</h2><p>Only finished days count. Today joins tomorrow, so a half-logged day never drags your average down. A week with fewer than 4 logged days, or fewer than 3 weigh-ins, is shown faded.</p>
<h2>RIR</h2><p>RIR is reps in reserve: how many more reps you could have done. It sits next to weight and reps on every set, so the same weight at a higher RIR shows up as progress.</p>
<h2>Food values</h2><p>Indian foods come from ICMR-NIN’s Indian Food Composition Tables 2017 and the Indian Nutrient Databank. Packaged products come from Open Food Facts, which anyone can edit. Dishes vary from kitchen to kitchen, and oil makes the biggest difference. We corrected dishes that counted all the frying oil as eaten, using how much oil similar published dishes take up, so fried foods are our estimate and not a lab value.</p>
<p>See <a href="credits.html">all the sources</a>.</p>''')
    yield "indian-food-calorie-counter.html", page("indian-food-calorie-counter", "Indian food calorie counter for Android | tapIn", f"Count calories and protein in roti, dal, dosa, poha and over {FOODS} Indian foods. Free, works offline, no account.", "Indian food calorie counter", f"tapIn has over {FOODS} Indian foods and dishes built in. They work offline, and you log them by the piece, the bowl or the plate.", f'''
{img("thali-crop", "A steel plate with roti, dal, bhindi and raita", "wide", "(max-width:900px) 92vw, 840px", False)}
<h2>Everyday foods and their calories</h2>
<table><thead><tr><th scope="col">Food</th><th scope="col">Serving</th><th scope="col">kcal</th><th scope="col">Protein</th></tr></thead><tbody>{"".join(f"<tr><td>{a}</td><td>{b}</td><td>{c}</td><td>{d}</td></tr>" for a,b,c,d in TABLE)}</tbody></table>
<p class="note">From the Indian Nutrient Databank, as used in the app. Your kitchen’s recipe will differ, mostly because of oil and portion size.</p>
<h2>How to log a home-cooked meal</h2><ol><li>Search each item on the plate and pick a serving, like 2 chapatis or 1 bowl of dal.</li><li>If your bowl is bigger, change the number or switch to grams.</li><li>For something you make often, save it as a recipe with your own oil and ingredients. After that, log it by the serving.</li></ol>
<h2>Outside food and packets</h2><p>Scan the barcode on a packet. At a restaurant, pick the closest dish and move on. One rough entry is better than a blank day.</p>
{cta}''')
    yield "workout-tracker.html", page("workout-tracker", "Workout tracker and gym log for Android | tapIn", "Log sets, reps, weight and RIR with last time’s numbers under every set. Free, works offline, no account.", "Workout tracker", "Log your sets with last time’s numbers right under them. It’s free, it works offline, and it lives next to your food log.", f'''
<div class="shots">{device("workout", "Logging bench press, with last time’s weight, reps and RIR under each set", "", False)}{device("bench", "Bench press progress chart with weight, reps and RIR", "", False)}{device("gym", "Gym tab with sets for each muscle this week", "", False)}</div>
<h2>While you train</h2><p>Start a workout and tick each set as you finish it. Change the weight or reps if you did more. The set you’re on stays on your lock screen with the timer.</p>
<h2>Plans that follow you</h2><p>If you add an exercise or change the order mid-workout, the plan can keep the change. Skipping something asks first, so one bad day doesn’t rewrite your plan.</p>
<h2>Reading your progress</h2><p>Each exercise has a chart with weight, reps and RIR together. Up in any one of them, with the others the same, is progress.</p>
<h2>What it doesn’t do</h2><p>tapIn doesn’t write your program for you and doesn’t have exercise videos. It’s a log. Bring a plan you trust.</p>
{cta}''')
    yield "credits.html", page("credits", "Credits and licences | tapIn", "The projects, food tables and photographers behind tapIn.", "Credits and licences", "tapIn stands on a lot of other people’s work. Thank you.", f'''
<h2>Software</h2><ul><li><a href="https://github.com/simonoppowa/OpenNutriTracker">OpenNutriTracker</a> by Simon Oppowa and contributors, GPL-3.0. tapIn began as a fork of it.</li><li><a href="https://github.com/iSoron/uhabits">Loop Habit Tracker</a> by Álinson Santos Xavier and contributors, GPL-3.0. Habits in tapIn are a port of it.</li><li>tapIn itself is GPL-3.0 too. The <a href="{GH}">source code</a> is public.</li></ul>
<h2>Food data</h2><ul><li><a href="https://world.openfoodfacts.org">Open Food Facts</a>, available under the <a href="https://opendatacommons.org/licenses/odbl/">Open Database License</a>.</li><li>Indian Food Composition Tables 2017: Longvah T, Ananthan R, Bhaskarachary K, Venkaiah K. ICMR-National Institute of Nutrition.</li><li><a href="https://github.com/lindsayjaacks/Indian-Nutrient-Databank-INDB-">Indian Nutrient Databank</a>, Lindsay Jaacks and others, 2024.</li><li>USDA FoodData Central, the UK’s CoFID 2021, the Canadian Nutrient File 2015 and the Australian Food Composition Database.</li></ul>
<h2>Photos and video</h2><ul>
<li><a href="https://commons.wikimedia.org/wiki/File:Thali_with_Roti_and_sabji_(vegetables)_and_gravy_(Dal)_in_Uttarakhand_home_01.jpg">Thali</a> by PJeganathan, <a href="https://creativecommons.org/licenses/by-sa/4.0">CC BY-SA 4.0</a>, cropped.</li>
<li><a href="https://commons.wikimedia.org/wiki/File:Dumbbells_on_rack_20180112.jpg">Dumbbells on rack</a> by Santeri Viinamäki, <a href="https://creativecommons.org/licenses/by-sa/4.0">CC BY-SA 4.0</a>, cropped and darkened.</li>
<li><a href="https://commons.wikimedia.org/wiki/File:Masala_dosa_2.jpg">Masala dosa</a> by Harpreet 712, <a href="https://creativecommons.org/licenses/by-sa/4.0">CC BY-SA 4.0</a>, cropped.</li>
<li><a href="https://commons.wikimedia.org/wiki/File:Masala_Chai.jpg">Masala chai</a> by Ganesh Mohan T, <a href="https://creativecommons.org/licenses/by-sa/4.0">CC BY-SA 4.0</a>, cropped.</li>
<li>Gym video from <a href="https://mixkit.co/free-stock-video/man-doing-push-ups-using-dumbbells-40248/">Mixkit</a>, Mixkit Free License.</li></ul>
<p>The edited photos are shared under the same licences.</p>
<h2>Font</h2><p>Sora by the Sora Project Authors, <a href="fonts/OFL.txt">SIL Open Font License 1.1</a>.</p>''')
    yield "404.html", page("404", "Page not found | tapIn", "This page doesn’t exist.", "This page doesn’t exist", "The link may be old, or there’s a typo in it.", '<p class="cta"><a class="btn" href="/">Go to the home page</a></p>').replace("<head>", '<head>\n<base href="/">\n<meta name="robots" content="noindex">')

def table():
    import json
    foods = {f[1]: f for f in json.loads((R / "assets/food_packs/indb.json").read_text())["foods"]}
    want = [("Chapati/Roti", "Chapati"), ("Plain dosa", "Plain dosa"), ("Masala dosa", "Masala dosa"), ("Idli", "Idli"), ("Poha", "Poha"), ("Vegetable upma", "Vegetable upma"), ("Mixed dal", "Mixed dal"), ("Kidney bean curry (Rajmah curry)", "Rajma"), ("Boiled rice (Uble chawal)", "Boiled rice"), ("Spinach paneer (Palak paneer)", "Palak paneer"), ("Pea paneer curry (Matar paneer)", "Matar paneer"), ("Okra/Lady's fingers fry (Bhindi sabzi/sabji/subji)", "Bhindi"), ("Cucumber raita (Kheere ka raita)", "Kheera raita"), ("Hot tea (Garam Chai)", "Chai"), ("Poori", "Poori"), ("Potato samosa (Aloo ka samosa)", "Samosa")]
    for k, n in want:
        f = foods.get(k)
        if not f or not f[-1]: print("not in the table any more:", k); continue
        (s, g) = f[-1][0]
        yield n, s.replace("tea cup", "cup"), round(f[3] * g / 100), f"{f[4] * g / 100:.1f} g"

if __name__ == "__main__":
    TABLE = list(table())
    slugs = []
    for name, text in pages():
        (W / name).write_text(text)
        if name != "404.html": slugs.append("" if name == "index.html" else name[:-5])
    (W / "sitemap.xml").write_text('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' + "".join(f"<url><loc>{SITE}/{s}</loc></url>\n" for s in slugs) + "</urlset>\n")
    (W / "robots.txt").write_text(f"User-agent: *\nAllow: /\n\nSitemap: {SITE}/sitemap.xml\n")
    (W / "_headers").write_text("""/*
  X-Content-Type-Options: nosniff
  Referrer-Policy: strict-origin-when-cross-origin
  X-Frame-Options: DENY
  Permissions-Policy: camera=(), microphone=(), geolocation=()
  Content-Security-Policy: default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; script-src 'self'; base-uri 'self'; frame-ancestors 'none'; form-action 'none'
/fonts/*
  Cache-Control: public, max-age=31536000, immutable
/media/*
  Cache-Control: public, max-age=604800
""")
    print("wrote", len(slugs) + 1, "pages")
