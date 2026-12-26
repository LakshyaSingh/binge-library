#!/usr/bin/env python3
"""Builds the website's poster sheets and app screens (needs ffmpeg and cwebp).

usage: website-assets.py <folder of 342x513 posters named by title> <folder of 3024x1716 app captures>
Posters are packed 8 x 5 per sheet; the order here is the order main.js counts in. The first 21 are
the posters in the app's library screenshot, left to right, so they can land on it exactly.
"""
import json, subprocess, sys, tempfile, os
posters, caps = sys.argv[1:3]
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../website/assets")
names = """hide-and-see sunshine-girls last-note girls-like-girls a-grand-biltmore-christmas in-waves proxies
maxton-hall-the-world-between-us you-me-tuscany oh-hi the-nights-before-christmas bad-monkey trinity the-trouble-with-mistletoe
verity gentle-monster valentina-and-the-12-signs christmas-at-fields-ranch mr-365 severance the-boys
stranger-things the-queen-s-gambit black-mirror bridgerton one-piece the-witcher suits cobra-kai outer-banks the-umbrella-academy berlin you
reacher invincible gen-v house-of-cards game-of-thrones vikings sense8 killing-eve
wake-up-dead-man-a-knives-out-mystery spider-man-across-the-spider-verse spider-noir marvel-s-the-punisher arrow marvel-s-agents-of-s-h-i-e-l-d
emily-in-paris selling-sunset my-life-with-the-walter-boys perfect-liars outlander virgin-river the-night-agent the-recruit the-terminal-list
the-terminal-list-dark-wolf industry nocturne imperfect-women last-seen defending-jacob 12-12-12 3-body-problem doctor-foster dark-winds
murder-in-a-small-town the-hunting-wives owning-manhattan brooklyn-nine-nine how-i-met-your-mother seinfeld young-sheldon mom heartland
sweet-magnolias firefly-lane never-have-i-ever the-summer-i-turned-pretty the-blacklist black-doves zero-day hostage hit-run fool-me-once stay-close
safe hold-tight missing-you caught just-one-look gone-for-good the-innocent the-woods the-snow-girl a-man-on-the-inside supacell
black-sails spartacus the-borgias victoria queen-charlotte-a-bridgerton-story the-undoing the-affair dirty-john the-staircase the-better-sister
the-girlfriend the-couple-next-door absentia izombie the-gifted batman-caped-crusader s-w-a-t designated-survivor the-resident pulse
rizzoli-isles carrie paradise blade-runner-2099 army-of-thieves extraction rebel-ridge lift bright war-dogs zero-dark-thirty zodiac midway
lincoln air molly-s-game may-december the-adjustment-bureau dracula-untold morbius the-whisper-man wuthering-heights the-edge-of-seventeen
a-walk-to-remember eat-pray-love just-go-with-it two-weeks-notice jersey-girl love-hard set-it-up purple-hearts the-idea-of-you to-all-the-boys-i-ve-loved-before
the-kissing-booth-3 the-princess-switch love-guaranteed murder-mystery-2 my-octopus-teacher holidate extraordinary-attorney-woo normal-people the-l-word sex-and-the-city
outer-banks californication elite survivor harlan-coben-s-lazarus the-body the-teacher""".split()
names = list(dict.fromkeys(names))
have = [n for n in names if os.path.exists(f"{posters}/{n}.jpg")]
print("missing:", [n for n in names if n not in have])
names = have[:160]; assert len(names) == 160, len(names)
W, H = 220, 330
run = lambda *a, **k: subprocess.run(a, check=True, capture_output=True, **k)
os.makedirs(f"{out}/cast", exist_ok=True); os.makedirs(f"{out}/app", exist_ok=True)
avg = []
for s in range(4):
    group = names[s * 40:s * 40 + 40]
    # Each poster to plain RGB first: mixed JPEG color formats would restart the tile filter.
    raw = b"".join(run("ffmpeg", "-v", "error", "-i", f"{posters}/{n}.jpg", "-vf", f"scale={W}:{H}:flags=lanczos,format=rgb24", "-frames:v", "1", "-f", "rawvideo", "-").stdout for n in group)
    fmt = ["-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-i", "-"]
    with tempfile.TemporaryDirectory() as t:
        run("ffmpeg", "-v", "error", "-y", *fmt, "-vf", "tile=8x5", "-frames:v", "1", f"{t}/s.png", input=raw)
        run("cwebp", "-quiet", "-q", "64", "-m", "6", f"{t}/s.png", "-o", f"{out}/cast/{s}.webp")
    dots = run("ffmpeg", "-v", "error", *fmt, "-vf", "scale=1:1:flags=area", "-f", "rawvideo", "-pix_fmt", "rgb24", "-", input=raw).stdout
    avg += [dots[i * 3:i * 3 + 3].hex() for i in range(40)]
json.dump({"names": names, "avg": avg}, open(f"{out}/cast/cast.json", "w"), separators=(",", ":"))
for n in "library detail episodes foryou updates review panels".split():
    if not os.path.exists(f"{caps}/{n}.png"): continue
    src = f"{caps}/{n}.png"
    if n == "episodes":  # no service logos on the site: soften the trailer still, which has one in its artwork
        src = f"{tempfile.gettempdir()}/episodes-site.png"
        run("ffmpeg", "-v", "error", "-y", "-i", f"{caps}/{n}.png", "-filter_complex", "[0]crop=520:190:494:1526,gblur=sigma=26[b];[0][b]overlay=494:1526", src)
    run("cwebp", "-quiet", "-q", "80", "-m", "6", "-resize", "2400", "0", src, "-o", f"{out}/app/{n}.webp")
