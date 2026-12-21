"""Builds the README illustrations (docs/img) as HTML in Console Cabinet's
style and screenshots them with headless Chrome. Needs Chrome and Pillow.

    python tool/readme_figures.py            # every figure
    python tool/readme_figures.py play-wide  # just one
"""
import os, subprocess, sys, tempfile
from PIL import Image

OUT_HTML = tempfile.mkdtemp(prefix='cc_figs_')
DOCS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'docs', 'img')
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"

ACC = '#E01747'
CSS = """
@import url('https://fonts.googleapis.com/css2?family=Montserrat:wght@400;500;600;700;800;900&display=swap');
*{box-sizing:border-box}
body{margin:0;background:#000;color:#F1F1F2;font-family:Montserrat,Segoe UI,sans-serif;overflow:hidden}
.k{font-weight:500;text-transform:uppercase;letter-spacing:.42em}
.l{font-weight:700;text-transform:uppercase;letter-spacing:.08em}
.d{font-weight:800;text-transform:uppercase;letter-spacing:.05em;line-height:1.02;margin:0}
.b{font-size:13px;color:#C9C9CE;line-height:1.55}
.grid{position:absolute;inset:0;background:radial-gradient(ellipse at 75% 20%,#2a2a2f 0%,#0c0c0e 52%,#000 100%)}
.vl{position:absolute;top:0;bottom:0;width:1px;background:rgba(255,255,255,.08)}
.hl{position:absolute;left:0;right:0;height:1px;background:rgba(255,255,255,.08)}
.btn{display:inline-flex;align-items:center;justify-content:center;gap:9px;height:42px;padding:0 20px;font:700 10.5px Montserrat,sans-serif;letter-spacing:.22em;text-transform:uppercase;border:1px solid rgba(255,255,255,.3);color:#fff;background:transparent;white-space:nowrap}
.btn.acc{background:ACC;border-color:ACC;box-shadow:0 0 24px rgba(224,23,71,.45)}
.btn.inv{background:#fff;color:#000;border-color:#fff}
.tag{display:inline-block;background:ACC;color:#fff;font:700 8.5px Montserrat;letter-spacing:.2em;padding:4px 7px;text-transform:uppercase}
.tag.m{background:rgba(255,255,255,.14)}
.panel{background:rgba(15,15,17,.92);border:1px solid rgba(255,255,255,.09)}
.rule{display:flex;align-items:center;gap:12px;font:700 12px Montserrat;letter-spacing:.3em;text-transform:uppercase;color:#fff;margin:0 0 14px}
.rule:after{content:"";flex:1;height:1px;background:rgba(255,255,255,.18)}
.block{border:1px solid rgba(255,255,255,.09);background:rgba(15,15,17,.92);padding:18px 20px}
.bh{font:500 9.5px Montserrat;letter-spacing:.42em;text-transform:uppercase;color:ACC;margin-bottom:8px}
.bt{font:700 14px Montserrat;letter-spacing:.04em;text-transform:uppercase}
.bs{font-size:12px;color:#A2A2A8;margin-top:5px;line-height:1.5}
.tabs{display:flex;gap:0;margin-top:14px;flex-wrap:wrap}
.tabs span{font:700 11px Montserrat;letter-spacing:.16em;text-transform:uppercase;color:#85858B;padding:8px 14px;border-left:1px solid rgba(255,255,255,.14)}
.tabs span:first-child{border-left:none;padding-left:0}
.tabs span.on{color:#fff;box-shadow:inset 0 -2px 0 ACC}
.field{border:1px solid rgba(255,255,255,.18);height:46px;display:flex;align-items:center;padding:0 14px;font-size:13px;color:#F1F1F2;background:rgba(0,0,0,.35)}
.flabel{font:500 9px Montserrat;letter-spacing:.38em;text-transform:uppercase;color:#A2A2A8;margin:16px 0 7px}
.toggle{width:38px;height:20px;border:1px solid ACC;background:ACC;position:relative;flex:none}
.toggle:after{content:"";position:absolute;right:3px;top:3px;width:12px;height:12px;background:#fff}
.toggle.off{background:transparent;border-color:rgba(255,255,255,.3)}
.toggle.off:after{left:3px;right:auto;background:#85858B}
.c{position:absolute;width:30px;height:30px;border-radius:50%;background:#FFD23F;color:#000;font:800 14px Montserrat;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 3px rgba(0,0,0,.65),0 4px 14px rgba(0,0,0,.6);z-index:50}
.cbox{position:absolute;border:2px dashed #FFD23F;z-index:49}
""".replace('ACC', ACC)

LOGO = ('<svg width="30" height="34" viewBox="0 0 30 34" fill="none"><path d="M2 6L8 1H28V33H2Z" stroke="#fff" stroke-width="2"/>'
        '<path d="M2 12.5H28M2 22.5H28" stroke="#fff" stroke-width="1.5"/><rect x="19" y="15.5" width="5" height="4" fill="' + ACC + '"/></svg>')

COVERS = [
    ('#3a0d1a', '#c21843'), ('#0d1f3a', '#2f6fd6'), ('#1b3a0d', '#47b33a'), ('#3a2a0d', '#d8962a'),
    ('#250d3a', '#8a3fd6'), ('#0d3a36', '#2ab3a2'), ('#3a0d33', '#d63fae'), ('#2b2b2f', '#8c8c96'),
]
GAMES = ['Harbor Lights', 'Sky Relay', 'Moss Kingdom', 'Dune Courier', 'Neon Orbit', 'Tide Runner', 'Glass Garden', 'Iron Valley']


def callout(n, x, y):
    return f'<div class="c" style="left:{x}px;top:{y}px">{n}</div>'


def cbox(x, y, w, h):
    return f'<div class="cbox" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px"></div>'


def page(body, w, h):
    return f'<!doctype html><html><head><meta charset="utf-8"><style>{CSS}</style></head><body style="width:{w}px;height:{h}px;position:relative">{body}</body></html>'


def nav(active, x0=0, width=1440, left_pad=40):
    tabs = ['Home', 'Library', 'PC games', 'Downloads', 'Emulators', 'Profile']
    items = ''
    for t in tabs:
        if t == active:
            items += (f'<div style="height:74px;padding:0 18px 15px;background:{ACC};box-shadow:0 0 28px rgba(224,23,71,.55);display:flex;flex-direction:column;align-items:center;justify-content:flex-end;gap:7px">'
                      f'<svg width="12" height="18" viewBox="0 0 12 18" fill="#fff"><path d="M7 0L0 10h5l-1 8 8-11H7z"/></svg><span class="l" style="font-size:12px">{t}</span></div>')
        else:
            badge = '<span class="tag" style="margin-left:6px">2</span>' if t == 'Downloads' else ''
            items += f'<div style="height:74px;padding:0 16px 15px;display:flex;align-items:flex-end"><span class="l" style="font-size:12px">{t}</span>{badge}</div>'
    return (f'<div style="position:absolute;left:{x0}px;top:0;width:{width}px;height:80px;display:flex;align-items:flex-start;background:linear-gradient(#000e,#0000)">'
            f'<div style="width:{left_pad}px"></div><div style="height:72px;display:flex;align-items:center;gap:12px">{LOGO}'
            f'<div class="k" style="font-size:9px;line-height:1.6;letter-spacing:.42em">Console<br>Cabinet</div></div><div style="flex:1"></div>'
            f'<div style="margin:18px 22px 0 0;width:38px;height:38px;border:1px solid rgba(255,255,255,.3);display:flex;align-items:center;justify-content:center">'
            f'<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.5"><circle cx="7" cy="7" r="5"/><path d="M11 11l4 4"/></svg></div>'
            f'{items}<div style="width:32px"></div></div>')


def poster(i, w, h, tag=None, kicker='PlayStation 2', job=None, lit=False):
    a, b = COVERS[i % len(COVERS)]
    t = f'<div style="position:absolute;left:0;top:0">{tag}</div>' if tag else ''
    bar = (f'<div style="margin:6px auto 0;width:80%;height:6px;background:rgba(255,255,255,.25)"><div style="width:{job}%;height:100%;background:{ACC}"></div></div>' if job is not None else '')
    border = f'border:1px solid {ACC};box-shadow:0 0 22px rgba(224,23,71,.45)' if lit else 'border:1px solid rgba(255,255,255,.09)'
    return (f'<div style="position:relative;width:{w}px;height:{h}px;{border};overflow:hidden;flex:none;background:linear-gradient(160deg,{b} 0%,{a} 55%,#000 100%)">'
            f'<div style="position:absolute;left:50%;top:32%;width:{w*0.45}px;height:{w*0.45}px;transform:translate(-50%,-50%);border-radius:50%;background:radial-gradient(circle,{b}cc,transparent 70%)"></div>'
            f'<div style="position:absolute;inset:0;background:linear-gradient(transparent 42%,#000e)"></div>{t}'
            f'<div style="position:absolute;left:6px;right:6px;bottom:10px;text-align:center"><div class="k" style="font-size:7px;color:#B8B8BE;letter-spacing:.3em">{kicker}</div>'
            f'<div class="l" style="font-size:11px;margin-top:4px">{GAMES[i % len(GAMES)]}</div>{bar}</div></div>')


def frame_bg(w, h, lines=(260, 470, 970, 1180), hline=300):
    s = '<div class="grid"></div>'
    for x in lines:
        s += f'<div class="vl" style="left:{x}px"></div>'
    if hline:
        s += f'<div class="hl" style="top:{hline}px"></div>'
    return s


# ------------------------------------------------------------------ figures

def home(tour):
    W, H = 1440, 900
    col = 1008  # 70% of 1440, under the 1080 cap
    x0 = (W - col) // 2
    s = frame_bg(W, H, lines=(x0, x0 + 300, x0 + col - 300, x0 + col), hline=None)
    s += f'<div style="position:absolute;left:{x0+300}px;top:0;width:{col-600}px;height:520px;background:linear-gradient(#7a0f2b,#2a0612 70%,#0000)"></div>'
    s += f'<div style="position:absolute;left:{W//2-90}px;top:120px;width:180px;height:180px;border-radius:50%;background:radial-gradient(circle,#ff5a3a,#e01747 35%,transparent 70%)"></div>'
    s += nav('Home', x0, col, 0)
    s += (f'<div style="position:absolute;left:{x0}px;top:150px;width:260px;display:flex;gap:16px"><div style="width:2px;background:{ACC}"></div>'
          f'<div><div class="d" style="font-size:24px">Must play</div><div class="b" style="font-size:12px;margin-top:6px">Critic score 90 or higher. Picked from your RomM library this week.</div></div></div>')
    s += (f'<div style="position:absolute;left:{x0}px;width:{col}px;top:330px;text-align:center"><div class="k" style="font-size:13px">PlayStation 2 · 2001</div>'
          f'<div class="d" style="font-size:54px;margin-top:12px">Harbor Lights</div>'
          f'<div style="margin-top:22px;display:flex;gap:12px;justify-content:center"><span class="btn inv">View game</span><span class="btn acc">&#9654;&nbsp; Play</span></div></div>')
    s += f'<div style="position:absolute;left:{x0}px;top:560px;width:{col}px"><div class="rule">Jump back in</div><div style="display:flex;gap:16px">'
    pw = (col - 16 * 6) / 7
    for i in range(7):
        tag = '<span class="tag">On device</span>' if i in (0, 1, 3, 5) else ('<span class="tag m">On PS2</span>' if i == 4 else None)
        s += poster(i, pw, pw * 1.42, tag=tag, job=62 if i == 2 else None, lit=(i == 0 and tour))
    s += '</div></div>'
    if tour:
        s += cbox(x0 - 4, 4, 170, 70) + callout(1, x0 + 168, 6)
        s += cbox(x0 + 266, 14, 48, 48) + callout(2, x0 + 252, 52)
        s += cbox(x0 + 324, 0, col - 324, 78) + callout(3, x0 + col - 30, 82)
        s += cbox(x0 - 6, 140, 280, 100) + callout(4, x0 + 260, 128)
        s += cbox(x0 + 250, 320, col - 500, 180) + callout(5, x0 + col - 262, 318)
        s += cbox(x0 - 6, 596, pw + 12, pw * 1.42 + 12) + callout(6, x0 - 40, 640)
        s += cbox(x0 + 2 * (pw + 16) - 6, 596, pw + 12, pw * 1.42 + 12) + callout(7, x0 + 2 * (pw + 16) + pw - 14, 584)
        s += f'<div class="cbox" style="left:{x0}px;top:0;width:{col}px;height:{H}px;border-color:rgba(255,210,63,.55)"></div>' + callout(8, x0 + col + 8, 440)
    return page(s, W, H), (W, H)


def emulators():
    W, H = 1440, 900
    x0, col = 216, 1008
    s = frame_bg(W, H, lines=(x0, x0 + col), hline=None) + nav('Emulators', x0, col, 0)
    s += (f'<div style="position:absolute;left:{x0}px;top:130px;width:{col}px"><div style="display:flex;align-items:center;gap:14px">'
          f'<div style="width:16px;height:16px;border:2px solid {ACC};border-radius:50%;display:flex;align-items:center;justify-content:center"><div style="width:6px;height:6px;background:{ACC};border-radius:50%"></div></div>'
          f'<div class="k" style="font-size:10px;color:{ACC}">Set up your consoles</div></div><div class="d" style="font-size:46px;margin-top:10px">Emulators</div></div>')
    cons = [('Nintendo', 'SNES', 'RetroArch', True, None), ('Nintendo', 'GameCube', 'Dolphin', True, None), ('Nintendo', '3DS', 'Azahar', False, None),
            ('Nintendo', 'Switch', 'Eden', False, None), ('Sony', 'PS2', 'PCSX2', True, None), ('Sony', 'PS3', 'RPCS3', False, None),
            ('Sony', 'PSP', 'PPSSPP', False, None), ('Sony', 'PS Vita', 'Vita3K', False, None)]
    s += f'<div style="position:absolute;left:{x0}px;top:236px;width:{col}px" class="rule">Nintendo</div>'
    s += f'<div style="position:absolute;left:{x0}px;top:418px;width:{col}px" class="rule">Sony</div>'
    s += f'<div style="position:absolute;left:{x0}px;top:270px;width:{col}px;display:grid;grid-template-columns:repeat(4,1fr);row-gap:64px;column-gap:14px">'
    for maker, short, emu, sel, inst in cons:
        bd = f'border:1px solid {ACC};box-shadow:0 0 22px rgba(224,23,71,.4)' if sel else 'border:1px solid rgba(255,255,255,.09)'
        chk = (f'<div style="position:absolute;right:12px;top:12px;width:18px;height:18px;background:{ACC};display:flex;align-items:center;justify-content:center;color:#fff;font-size:12px">&#10003;</div>' if sel
               else '<div style="position:absolute;right:12px;top:12px;width:18px;height:18px;border:1px solid rgba(255,255,255,.35)"></div>')
        t = f'<span class="tag m" style="margin-top:10px">{inst}</span>' if inst else ''
        s += (f'<div style="position:relative;height:118px;background:rgba(15,15,17,.92);{bd};padding:16px">{chk}'
              f'<div class="k" style="font-size:8px;color:#A2A2A8">{maker}</div><div class="d" style="font-size:26px;margin-top:8px">{short}</div>'
              f'<div class="b" style="font-size:11px;margin-top:6px;color:#A2A2A8">{emu}</div>{t}</div>')
    s += '</div>'
    s += (f'<div style="position:absolute;left:{x0}px;top:640px;width:{col}px;display:flex;gap:12px;align-items:center"><span class="btn acc" style="height:46px">Set up 3 consoles</span>'
          f'<span class="btn" style="height:46px">Clear</span><div style="flex:1"></div><div class="k" style="font-size:8.5px;color:#66666C">Catalog · latest from GitHub</div></div>')
    s += cbox(x0 - 6, 228, 130, 32) + callout(1, x0 + 124, 214)
    s += cbox(x0 - 6, 264, (col - 42) / 4 + 12, 130) + callout(2, x0 - 20, 252)
    s += cbox(x0 + 3 * ((col - 42) / 4 + 14) - 6, 446, (col - 42) / 4 + 12, 130) + callout(3, x0 + col - 20, 434)
    s += cbox(x0 - 6, 634, 205, 58) + callout(4, x0 + 186, 620)
    return page(s, W, H), (W, H)


def setup():
    W, H = 760, 820
    s = '<div class="grid"></div><div style="position:absolute;inset:36px">'
    s += f'<div class="k" style="font-size:9px;color:{ACC}">Setup ▾</div><div class="d" style="font-size:34px;margin-top:8px">Set up 1 console</div><div class="b" style="margin-top:6px">PlayStation 2 · 1 emulator · 1 file from your console</div>'
    s += '<div style="height:26px"></div><div class="rule">Emulators</div>'
    s += (f'<div class="block" style="display:flex;align-items:center;gap:16px"><div style="flex:1"><div class="bt">PCSX2</div><div class="bs">Installed to ES-DE\\Emulators\\PCSX2</div>'
          f'<div style="margin-top:10px;height:5px;background:rgba(255,255,255,.2)"><div style="width:100%;height:100%;background:{ACC}"></div></div></div><span class="btn" style="height:38px">Launch</span></div>')
    s += '<div style="height:24px"></div><div class="rule">Official firmware</div>'
    s += '<div class="block"><div class="bs" style="margin:0">PS2 has no official firmware download. Nothing to do here.</div></div>'
    s += '<div style="height:24px"></div><div class="rule">Files only you can provide</div>'
    s += (f'<div class="block"><div style="display:flex;align-items:center;gap:14px"><div style="flex:1"><div class="bt">PS2 BIOS</div>'
          f'<div class="bs">Dump it from your own PS2. Console Cabinet checks the file and copies it to PCSX2\'s bios folder.</div></div><span class="btn acc" style="height:38px">Import</span></div>'
          f'<div style="margin-top:14px;padding-top:12px;border-top:1px solid rgba(255,255,255,.09);display:flex;gap:10px;align-items:center"><span class="tag m">Required</span>'
          f'<span class="b" style="font-size:11px;color:#85858B">Accepted: .bin, 4 MB</span></div></div>')
    s += '<div style="height:26px"></div><span class="btn acc">Done</span></div>'
    s += callout(1, 700, 188) + callout(2, 700, 352) + callout(3, 700, 468) + callout(4, 14, 526)
    return page(s, W, H), (W, H)


def connect():
    W, H = 760, 640
    s = '<div class="grid"></div><div style="position:absolute;inset:40px">'
    s += f'<div class="k" style="font-size:10px">Connect to your</div><div class="d" style="font-size:40px;margin-top:8px">RomM server</div>'
    s += '<div class="flabel">Server address</div><div class="field">192.168.1.5:8080</div>'
    s += '<div class="tabs"><span class="on">Password</span><span>API token</span></div>'
    s += '<div style="display:grid;grid-template-columns:1fr 1fr;gap:14px"><div><div class="flabel">Username</div><div class="field">player1</div></div><div><div class="flabel">Password</div><div class="field">••••••••••</div></div></div>'
    s += '<div style="display:flex;align-items:center;gap:12px;margin-top:20px"><div class="toggle off"></div><div class="b" style="font-size:12px">Allow a self-signed certificate for this server</div></div>'
    s += '<div style="margin-top:24px;display:flex;gap:12px;align-items:center"><span class="btn acc">Connect</span><span class="b" style="font-size:11px;color:#85858B">Your password or token is stored in Windows Credential Manager.</span></div></div>'
    s += callout(1, 690, 148) + callout(2, 290, 214) + callout(3, 690, 290) + callout(4, 360, 321) + callout(5, 166, 420)
    return page(s, W, H), (W, H)


def roms_folder():
    W, H = 760, 600
    s = '<div class="grid"></div><div style="position:absolute;inset:40px">'
    s += f'<div class="k" style="font-size:10px;color:{ACC}">ROMs folder</div><div class="d" style="font-size:36px;margin-top:8px">Where do your ROMs live?</div>'
    s += '<div class="b" style="margin-top:10px;max-width:600px">Found ES-DE on this device, so its ROMs folder is used. Each console gets ES-DE\'s system folder inside it.</div>'
    s += f'<div class="block" style="margin-top:22px"><div class="bh">Suggested · from ES-DE</div><div class="bt" style="text-transform:none;letter-spacing:0">/storage/emulated/0/ROMs</div></div>'
    s += '<div style="margin-top:18px;display:flex;gap:12px"><span class="btn acc">Use /storage/emulated/0/ROMs</span><span class="btn">Choose another folder</span></div>'
    s += '<div style="height:26px"></div><div class="rule">Folder layout</div>'
    s += ('<pre style="margin:0;font:500 12px Consolas,monospace;color:#C9C9CE;line-height:1.7">ROMs/\n├─ nes/        ├─ psx/        ├─ gc/\n├─ snes/       ├─ ps2/        ├─ wii/\n├─ gba/        ├─ psp/        ├─ switch/\n└─ n64/        └─ n3ds/       └─ switch-2/</pre></div>')
    s += callout(1, 690, 196) + callout(2, 326, 250) + callout(3, 690, 410)
    return page(s, W, H), (W, H)


def game_page():
    W, H = 1440, 900
    x0, col = 216, 1008
    s = frame_bg(W, H, lines=(x0, x0 + col), hline=None)
    a, b = COVERS[0]
    s += f'<div style="position:absolute;right:0;top:0;width:760px;height:620px;background:radial-gradient(ellipse at 60% 40%,{b}88,transparent 65%)"></div>'
    s += nav('Library', x0, col, 0)
    s += (f'<div style="position:absolute;left:{x0}px;top:140px;width:600px"><div class="k" style="font-size:10px;color:{ACC}">PlayStation 2 · 2001</div>'
          f'<div class="d" style="font-size:58px;margin-top:10px">Harbor Lights</div>'
          f'<div class="b" style="margin-top:14px;max-width:520px">A night-time delivery game set in a fog-bound port town. Placeholder summary from RomM metadata.</div>'
          f'<div class="flabel" style="margin-top:22px">Version</div><div class="tabs" style="margin-top:0"><span class="on">USA</span><span>Europe</span><span>Japan</span></div>'
          f'<div style="margin-top:24px;display:flex;gap:10px;align-items:center"><span class="btn acc">&#9654;&nbsp; Play</span><span class="btn">Re-download</span>'
          f'<span class="btn" style="width:42px;padding:0"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="1.8"><path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/></svg></span></div>'
          f'<div class="b" style="font-size:11px;color:#85858B;margin-top:12px">4.1 GB · saves to ROMs/ps2</div></div>')
    s += f'<div style="position:absolute;left:{x0+col-280}px;top:120px">' + poster(0, 280, 400, tag='<span class="tag">On device</span>') + '</div>'
    s += (f'<div style="position:absolute;left:{x0}px;top:560px;width:{col}px;display:grid;grid-template-columns:repeat(3,1fr);gap:14px">'
          f'<div class="block"><div class="bh">Status</div><div class="bt">Now playing</div><div class="tabs" style="margin-top:10px"><span class="on">Playing</span><span>Finished</span><span>Backlog</span></div></div>'
          f'<div class="block"><div class="bh">RetroAchievements</div><div class="bt">12 / 40 unlocked</div><div style="margin-top:12px;height:6px;background:rgba(255,255,255,.2)"><div style="width:30%;height:100%;background:{ACC}"></div></div></div>'
          f'<div class="block"><div class="bh">Rating</div><div class="bt">8 / 10</div><div class="bs">Difficulty 6 · Completion 45%</div></div></div>')
    s += cbox(x0 - 6, 310, 300, 44) + callout(1, x0 + 288, 300)
    s += cbox(x0 - 6, 362, 336, 58) + callout(2, x0 + 324, 352)
    s += cbox(x0 + col - 286, 114, 292, 412) + callout(3, x0 + col - 300, 102)
    s += cbox(x0 - 6, 554, col + 12, 130) + callout(4, x0 + col - 4, 540)
    return page(s, W, H), (W, H)


def play_screen(wide):
    if wide:
        W, H = 2560, 1080
    else:
        W, H = 1440, 900
    a, b = COVERS[1]
    game = (f'<div style="position:absolute;inset:0;background:linear-gradient(180deg,#0b2a5c,#06122a 60%,#0a0a12)"></div>'
            f'<div style="position:absolute;left:0;right:0;bottom:0;height:38%;background:linear-gradient(#1c3d2a,#0c1f14)"></div>'
            f'<div style="position:absolute;left:12%;bottom:30%;width:18%;height:22%;background:#13263f;clip-path:polygon(0 100%,50% 0,100% 100%)"></div>'
            f'<div style="position:absolute;left:52%;bottom:30%;width:28%;height:34%;background:#0f2036;clip-path:polygon(0 100%,45% 0,100% 100%)"></div>'
            f'<div style="position:absolute;left:46%;top:46%;width:6%;height:9%;background:#ffd23f;clip-path:polygon(50% 0,100% 100%,0 100%)"></div>'
            f'<div style="position:absolute;left:3%;top:4%;font:800 15px Consolas,monospace;color:#fff;opacity:.85">SCORE 004120 &nbsp; ★ 3</div>'
            f'<div style="position:absolute;right:3%;top:4%;font:800 12px Consolas,monospace;color:#ffd23f;opacity:.85">EMULATOR WINDOW</div>')
    s = '<div class="grid"></div>'
    ratio = 4 / 3
    import math
    if not wide:
        pad, header, strip = 24, 70, 76
        bw = math.sqrt(0.78 * W * H * ratio); bh = bw / ratio
        fit = min(1, (W - 2 * pad) / bw, (H - header - strip - pad) / bh)
        bw, bh = bw * fit, bh * fit
        bx = (W - bw) / 2
        by = header + (H - header - strip - bh) / 2
        s += (f'<div style="position:absolute;left:{pad}px;right:{pad}px;top:0;height:{header}px;display:flex;align-items:center">'
              f'<div style="flex:1"><div class="k" style="font-size:10px;color:{ACC}">Nintendo GameCube</div><div class="d" style="font-size:22px;margin-top:4px">Sky Relay</div></div>'
              f'<div class="k" style="font-size:13px;color:#A2A2A8">12:47</div></div>')
        s += f'<div style="position:absolute;left:{bx}px;top:{by}px;width:{bw}px;height:{bh}px;border:1px solid rgba(255,255,255,.18);overflow:hidden">{game}</div>'
        sw = max(bw, 520)
        s += (f'<div style="position:absolute;left:{(W-sw)/2}px;width:{sw}px;top:{H-strip}px;height:{strip}px;display:flex;align-items:center;gap:10px">'
              f'<div class="k" style="flex:1;font-size:10px;color:#A2A2A8">Dolphin &nbsp;·&nbsp; F11 full screen</div><span class="btn">&#x26F6;&nbsp; Full screen</span><span class="btn acc">&#9632;&nbsp; Stop</span></div>')
        s += callout(1, 200, 22) + cbox(bx - 4, by - 4, bw + 8, bh + 8) + callout(2, bx + bw - 14, by - 14)
        s += callout(3, (W - sw) / 2 - 34, H - strip + 22) + callout(4, (W + sw) / 2 - 250, H - strip - 8) + callout(5, (W + sw) / 2 - 16, H - strip - 8)
    else:
        pad, panel_min = 28, 320
        bw = math.sqrt(0.78 * W * H * ratio); bh = bw / ratio
        fit = min(1, (W - panel_min - pad * 3) / bw, (H - pad * 2) / bh)
        bw, bh = bw * fit, bh * fit
        by = (H - bh) / 2
        s += f'<div style="position:absolute;left:{pad}px;top:{by}px;width:{bw}px;height:{bh}px;border:1px solid rgba(255,255,255,.18);overflow:hidden">{game}</div>'
        px = pad * 2 + bw
        facts = ''.join(f'<div style="display:flex;margin-bottom:12px"><div class="k" style="width:110px;font-size:10px;color:#66666C">{k}</div><div class="b" style="font-size:15px;color:#F1F1F2">{v}</div></div>'
                        for k, v in [('Console', 'Nintendo GameCube'), ('Emulator', 'Dolphin'), ('Time', '12:47'), ('View', 'Windowed')])
        s += (f'<div style="position:absolute;left:{px}px;top:{pad}px;width:{W-px-pad}px;height:{H-2*pad}px">'
              f'<div class="panel" style="width:{(W-px-pad)/1.4}px;height:{(H-2*pad)/1.4}px;zoom:1.4;padding:30px;display:flex;flex-direction:column">'
              f'<div class="k" style="font-size:11px;color:{ACC}">Nintendo GameCube</div><div class="d" style="font-size:38px;margin-top:6px">Sky Relay</div>'
              f'<div style="height:28px"></div><div class="rule">Now playing</div>{facts}<div style="flex:1"></div>'
              f'<div class="rule">View</div><div class="tabs" style="margin-top:0"><span class="on">Windowed</span><span>Full screen</span></div>'
              f'<div class="b" style="font-size:13px;color:#66666C;margin-top:10px">F11 switches view while you play.</div>'
              f'<div class="btn" style="margin-top:22px;width:100%;height:48px">&#9632;&nbsp; Stop game</div></div></div>')
        s += cbox(pad - 5, by - 5, bw + 10, bh + 10) + callout(1, pad + bw - 18, by - 16)
        s += callout(2, W - pad - 18, pad + 18) + callout(3, W - pad - 18, pad + 210) + callout(4, W - pad - 18, H - pad - 190) + callout(5, W - pad - 18, H - pad - 64)
        s = s.replace('class="c"', 'class="c" data-big="1"')
        s = '<style>.c[data-big]{width:44px;height:44px;font-size:20px}.cbox{border-width:3px}</style>' + s
    return page(s, W, H), (W, H)


def console_settings():
    W, H = 760, 700
    s = '<div class="grid"></div><div style="position:absolute;inset:36px">'
    s += f'<div class="k" style="font-size:9px;color:#66666C">PS2 · CFG ▾</div><div class="d" style="font-size:34px;margin-top:8px">PlayStation 2</div><div class="k" style="font-size:9px;color:{ACC};margin-top:8px">Console settings</div>'
    s += ('<div class="block" style="margin-top:24px"><div class="bh">Emulator</div><div class="bt">PCSX2</div><div class="bs">Games start in PCSX2 automatically.</div>'
          '<div class="tabs"><span class="on">Automatic</span><span>PCSX2</span></div></div>')
    s += ('<div class="block" style="margin-top:16px"><div class="bh">Download folder</div><div class="bt">Current folder</div><div class="bs">C:\\Users\\you\\ROMs\\ps2</div>'
          '<div class="flabel">Sub-folder inside your ROMs folder</div><div class="field">ps2</div><div class="b" style="font-size:10.5px;color:#85858B;margin-top:6px">ES-DE default: ps2</div></div>')
    s += ('<div class="block" style="margin-top:16px;display:flex;align-items:center;gap:16px"><div style="flex:1"><div class="bh">Archives</div><div class="bt">Unzip after download</div>'
          '<div class="bs">Extract .zip and .7z files. Off by default for PS2.</div></div><div class="toggle off"></div></div></div>')
    s += callout(1, 690, 158) + callout(2, 360, 230) + callout(3, 690, 300)
    return page(s, W, H), (W, H)


def profile_play():
    W, H = 760, 520
    s = '<div class="grid"></div><div style="position:absolute;inset:36px">'
    s += ('<div class="block"><div class="bh">Play</div><div class="bt">Windowed</div><div class="bs">How games start. Windowed keeps the game in the app with its details alongside. F11 switches while playing.</div>'
          '<div class="tabs"><span class="on">Windowed</span><span>Full screen</span></div></div>')
    sw = ''.join(f'<div style="width:34px;height:34px;background:{c};{"box-shadow:0 0 0 2px #000,0 0 0 4px #fff" if i == 0 else ""}"></div>'
                 for i, c in enumerate(['#E01747', '#F2C230', '#2BD46B', '#FF6A1F', '#3D7BFF', '#9B4DFF', '#FF4FAE', '#C9CED6', '#CD8A4E', '#D9B442']))
    s += (f'<div class="block" style="margin-top:16px"><div class="bh">Appearance</div><div class="bt">Red · Dark</div><div class="bs">Saved on this device</div>'
          f'<div class="tabs"><span class="on">Dark</span><span>Light</span><span>Match system</span></div><div style="display:flex;gap:10px;margin-top:16px">{sw}</div></div>')
    s += ('<div class="block" style="margin-top:16px"><div class="bh">Storage</div><div class="bt">ROMs folder</div><div class="bs">C:\\Users\\you\\ROMs · from ES-DE</div></div></div>')
    s += callout(1, 690, 60) + callout(2, 690, 200) + callout(3, 690, 450)
    return page(s, W, H), (W, H)


def mobile():
    W, H = 1240, 860
    pw, ph = 360, 760

    def phone(inner, nav_active):
        tabs = ['Home', 'Library', 'Queue', 'Emulators', 'Profile']
        nb = ''.join(
            (f'<div style="flex:1;height:64px;margin-top:-10px;background:{ACC};display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px">'
             f'<svg width="10" height="15" viewBox="0 0 12 18" fill="#fff"><path d="M7 0L0 10h5l-1 8 8-11H7z"/></svg><span class="l" style="font-size:8.5px">{t}</span></div>')
            if t == nav_active else f'<div style="flex:1;display:flex;align-items:center;justify-content:center"><span class="l" style="font-size:8.5px;color:#A2A2A8">{t}</span></div>'
            for t in tabs)
        return (f'<div style="position:relative;width:{pw}px;height:{ph}px;border:10px solid #1b1b1f;border-radius:38px;overflow:hidden;background:#000;flex:none">'
                f'<div class="grid"></div><div style="position:absolute;inset:0;padding:44px 18px 0">{inner}</div>'
                f'<div style="position:absolute;left:0;right:0;bottom:0;height:56px;background:#0b0b0d;border-top:1px solid rgba(255,255,255,.09);display:flex">{nb}</div></div>')

    home_in = (f'<div style="display:flex;align-items:center;gap:10px">{LOGO}<div class="k" style="font-size:8px;line-height:1.6">Console<br>Cabinet</div></div>'
               f'<div style="margin:22px -18px 0;height:250px;background:linear-gradient(#7a0f2b,#100308);position:relative"><div style="position:absolute;left:0;right:0;bottom:22px;text-align:center">'
               f'<div class="k" style="font-size:9px">PS2 · 2001</div><div class="d" style="font-size:28px;margin-top:8px">Harbor Lights</div>'
               f'<div style="display:flex;gap:8px;justify-content:center;margin-top:14px"><span class="btn inv" style="height:36px;font-size:9px;padding:0 14px">View</span><span class="btn acc" style="height:36px;font-size:9px;padding:0 14px">&#9654; Play</span></div></div></div>'
               f'<div class="rule" style="margin-top:22px;font-size:10px">Jump back in</div><div style="display:flex;gap:10px">'
               + ''.join(poster(i, 98, 140, tag='<span class="tag">On device</span>' if i != 2 else None, kicker='PS2') for i in range(3)) + '</div>')
    lib_in = (f'<div class="k" style="font-size:9px;color:{ACC}">PlayStation 2</div><div class="d" style="font-size:26px;margin-top:6px">142 games</div>'
              f'<div class="field" style="margin-top:14px;height:40px;font-size:12px;color:#85858B">Search PS2</div>'
              f'<div class="tabs" style="margin-top:8px"><span class="on" style="font-size:9px">All</span><span style="font-size:9px">On device</span><span style="font-size:9px">Not on device</span></div>'
              f'<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-top:10px">'
              + ''.join(poster(i, 98, 140, tag='<span class="tag">On device</span>' if i % 3 == 0 else None, kicker='PS2', job=40 if i == 4 else None) for i in range(6)) + '</div>')
    game_in = (f'<div style="margin:-44px -18px 0;height:300px;background:linear-gradient(160deg,{COVERS[0][1]},{COVERS[0][0]} 55%,#000);position:relative">'
               f'<div style="position:absolute;inset:0;background:linear-gradient(transparent 40%,#000)"></div></div>'
               f'<div style="margin-top:-70px;position:relative"><div class="k" style="font-size:9px;color:{ACC}">PlayStation 2 · 2001</div><div class="d" style="font-size:30px;margin-top:6px">Harbor Lights</div>'
               f'<div style="display:flex;gap:8px;margin-top:16px"><span class="btn acc" style="flex:1;height:46px">&#9654; Play</span><span class="btn" style="flex:1;height:46px">Re-download</span></div>'
               f'<div class="b" style="font-size:11px;margin-top:14px">A night-time delivery game set in a fog-bound port town.</div>'
               f'<div class="block" style="margin-top:14px;padding:12px 14px"><div class="bh">Status</div><div class="bt" style="font-size:12px">Now playing</div></div></div>')
    s = '<div class="grid"></div>'
    s += f'<div style="position:absolute;inset:0;display:flex;gap:40px;align-items:center;justify-content:center">{phone(home_in, "Home")}{phone(lib_in, "Library")}{phone(game_in, "Library")}</div>'
    return page(s, W, H), (W, H)


def colorways():
    W, H = 1200, 260
    ways = [('Red', '#E01747', '#C8123F'), ('Yellow', '#F2C230', '#9A7400'), ('Green', '#2BD46B', '#11804A'), ('Orange', '#FF6A1F', '#C94A00'), ('Blue', '#3D7BFF', '#1F55D6'),
            ('Purple', '#9B4DFF', '#7429DB'), ('Pink', '#FF4FAE', '#CC1477'), ('Silver', '#C9CED6', '#5E6672'), ('Bronze', '#CD8A4E', '#965A24'), ('Gold', '#D9B442', '#957414')]
    cells = ''
    for n, d, l in ways:
        cells += (f'<div style="flex:1"><div style="height:90px;background:#0b0b0d;border:1px solid rgba(255,255,255,.09);display:flex;align-items:flex-end;padding:10px"><div style="height:30px;flex:1;background:{d}"></div></div>'
                  f'<div style="height:90px;background:#F4F4F6;display:flex;align-items:flex-end;padding:10px"><div style="height:30px;flex:1;background:{l}"></div></div>'
                  f'<div class="l" style="font-size:10px;margin-top:10px;text-align:center">{n}</div></div>')
    s = f'<div style="position:absolute;inset:20px;display:flex;gap:10px">{cells}</div>'
    return page(s, W, H), (W, H)


def esde_layout():
    W, H = 1200, 520
    def tree(title, sub, lines, n):
        return (f'<div class="block" style="flex:1;position:relative;padding:22px 24px"><div class="bh">{sub}</div><div class="bt">{title}</div>'
                f'<pre style="margin:16px 0 0;font:500 13px Consolas,monospace;color:#C9C9CE;line-height:1.75">{lines}</pre>'
                f'<div class="c" style="right:-14px;top:-14px">{n}</div></div>')
    a = tree('Games', 'ES-DE ROMs folder', 'ROMs/                  <span style="color:#85858B">from es_settings.xml</span>\n├─ snes/\n│  └─ Moss Kingdom.sfc\n├─ psx/\n│  └─ Tide Runner/\n│     ├─ Tide Runner.m3u   <span style="color:#FFD23F">◀ started</span>\n│     ├─ Disc 1.chd\n│     └─ Disc 2.chd\n└─ switch-2/', 1)
    b = tree('Emulators (Windows)', 'ES-DE install folder', 'ES-DE/\n├─ ES-DE.exe\n└─ Emulators/\n   ├─ RetroArch-Win64/\n   │  └─ cores/snes9x_libretro.dll\n   ├─ Dolphin-x64/\n   ├─ duckstation/\n   └─ PCSX2/', 2)
    c = tree('Settings', 'ES-DE settings', '~/ES-DE/settings/\n└─ es_settings.xml\n   ROMDirectory = ""\n   <span style="color:#85858B">empty = default:</span>\n   <span style="color:#85858B">Android: /storage/emulated/0/ROMs</span>\n   <span style="color:#85858B">Windows: %USERPROFILE%\\ROMs</span>', 3)
    s = '<div class="grid"></div>' + f'<div style="position:absolute;inset:30px;display:flex;gap:22px">{a}{b}{c}</div>'
    return page(s, W, H), (W, H)


def logo():
    W = H = 168
    s = (f'<div style="position:absolute;inset:0;background:#0b0b0d;border-radius:34px;display:flex;align-items:center;justify-content:center;box-shadow:inset 0 0 0 1px rgba(255,255,255,.1)">'
         f'<div style="transform:scale(2.9)">{LOGO}</div></div>')
    return page(s, W, H).replace('background:#000;', 'background:transparent;'), (W, H)


FIGS = {
    'logo': logo,
    'hero': lambda: home(False), 'ui-tour': lambda: home(True), 'emulators': emulators, 'setup': setup, 'connect': connect,
    'roms-folder': roms_folder, 'game-page': game_page, 'play-windowed': lambda: play_screen(False), 'play-wide': lambda: play_screen(True),
    'console-settings': console_settings, 'profile': profile_play, 'mobile': mobile, 'colorways': colorways, 'esde-layout': esde_layout,
}
JPG = {'hero', 'ui-tour', 'game-page', 'play-windowed', 'play-wide', 'mobile', 'emulators'}

os.makedirs(DOCS, exist_ok=True)
only = sys.argv[1:] or list(FIGS)
for name in only:
    html, (w, h) = FIGS[name]()
    hp = os.path.join(OUT_HTML, name + '.html')
    open(hp, 'w', encoding='utf-8').write(html)
    png = os.path.join(OUT_HTML, name + '.png')
    subprocess.run([CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars', '--default-background-color=00000000', '--virtual-time-budget=5000',
                    f'--window-size={w},{h}', f'--screenshot={png}', 'file:///' + hp.replace('\\', '/')],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
    im = Image.open(png)
    im = im if name == 'logo' else im.convert('RGB')
    if name == 'play-wide':
        im = im.resize((1920, 810), Image.LANCZOS)
    if name in JPG:
        im.save(os.path.join(DOCS, name + '.jpg'), quality=86, optimize=True)
    else:
        im.save(os.path.join(DOCS, name + '.png'), optimize=True)
    print('ok', name, im.size)
