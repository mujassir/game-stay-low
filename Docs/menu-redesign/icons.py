#!/usr/bin/env python3
"""Draws the menus' and Home's icons, for the drawings here and for both apps:

    python3 -I Docs/menu-redesign/icons.py

It writes Docs/*/icons/*.svg, the iPhone's image sets and Android's vector drawables. Change an icon
here, never in what it writes.
"""
import json
import math
import pathlib
import re
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parents[2]

# light, main and side of each color
C=dict(red=('#FF8F8A','#F23B3F','#A3121F'),gold=('#FFE98A','#FFC21A','#C97F00'),blue=('#7DBBFF','#2272EA','#0D3F98'),
 white=('#FFFFFF','#E9EEFA','#A9B5D3'),green=('#8FEA7A','#35B945','#14702A'),purple=('#B794FF','#7A3CF0','#45199C'),
 orange=('#FFC27A','#FF8A1F','#B65200'),pink=('#FF9FD6','#E63D9F','#961860'),sky=('#A8E8FF','#2BAEEB','#0C6C9F'),
 brown=('#D79A62','#99592A','#5A300F'),navy=('#8494DB','#4353A0','#222C63'),silver=('#F6F8FF','#C3CCE2','#8590B0'),
 bronze=('#FFC796','#E08A44','#96501B'),cyan=('#D5FAFF','#6FDDF7','#2A93B8'),dark=('#5A5490','#2A2358','#120D30'),wood=('#E9B27A','#B9723A','#74401A'))
def _m(a,b,t):
    p=lambda h:[int(h[i:i+2],16) for i in(1,3,5)]
    return '#%02X%02X%02X'%tuple(round(x+(y-x)*t) for x,y in zip(p(a),p(b)))
C={k:(_m(a,b,.3) if k!='white' else a,_m(b,'#FFFFFF',.06 if k in('blue','purple','navy','dark') else .1) if k!='white' else '#F6F9FF',_m(c,b,.3)) for k,(a,b,c) in C.items()}
def E(d,c,dy=3,rim=True):
    dy=dy*.6
    return f'<path d="{d}" transform="translate(0 {dy})" fill="{C[c][2]}" stroke="{C[c][2]}" stroke-width="1.6" stroke-linejoin="round"/><path d="{d}" fill="url(#g-{c})"'+(' stroke="#fff" stroke-opacity=".35" stroke-width="1.2" stroke-linejoin="round"' if rim else '')+'/>'
def K(d,c,w,dy=2.4):
    dy=dy*.6
    return f'<path d="{d}" transform="translate(0 {dy})" fill="none" stroke="{C[c][2]}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/><path d="{d}" fill="none" stroke="{C[c][1]}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'
def H(d,w=2.4,o=.8): return f'<path d="{d}" fill="none" stroke="#fff" stroke-opacity="{o}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"/>'
def rr(x,y,w,h,r): return f'M{x+r} {y}h{w-2*r}a{r} {r} 0 0 1 {r} {r}v{h-2*r}a{r} {r} 0 0 1 -{r} {r}h-{w-2*r}a{r} {r} 0 0 1 -{r} -{r}v-{h-2*r}a{r} {r} 0 0 1 {r} -{r}z'
def ci(x,y,r): return f'M{x-r} {y}a{r} {r} 0 1 1 {2*r} 0a{r} {r} 0 1 1 -{2*r} 0z'
STAR='M24 4L29.9 17.9 44.9 19.2 33.5 29.1 36.9 43.8 24 36 11.1 43.8 14.5 29.1 3.1 19.2 18.1 17.9z'
BURST='M24 2L28.3 10.7 36.9 6.2 35.3 15.8 44.9 17.2 38 24 44.9 30.8 35.3 32.2 36.9 41.8 28.3 37.3 24 46 19.7 37.3 11.1 41.8 12.7 32.2 3.1 30.8 10 24 3.1 17.2 12.7 15.8 11.1 6.2 19.7 10.7z'
GEAR='M39.9 19.6L46.7 20.1V27.9L39.9 28.4 38.4 32.1 42.8 37.3 37.3 42.8 32.1 38.4 28.4 39.9 27.9 46.7H20.1L19.6 39.9 15.9 38.4 10.7 42.8 5.2 37.3 9.6 32.1 8.1 28.4 1.3 27.9V20.1L8.1 19.6 9.6 15.9 5.2 10.7 10.7 5.2 15.9 9.6 19.6 8.1 20.1 1.3H27.9L28.4 8.1 32.1 9.6 37.3 5.2 42.8 10.7 38.4 15.9z'
def person(c): return E('M-14 27c0-11 5-16 14-16s14 5 14 16z',c)+E(ci(0,0,8.8),c)+'<ellipse cx="-3" cy="-4" rx="3.4" ry="2" fill="#fff" opacity=".85"/>'
BALL='<circle cx="24" cy="24" r="20" fill="url(#ball)"/><ellipse cx="17" cy="14.500" rx="7" ry="4.400" fill="#fff" opacity=".85" transform="rotate(-24 17 14.500)"/><path d="M12 36a18 18 0 0 0 24 0" stroke="#FFB27A" stroke-opacity=".7" stroke-width="2.400" fill="none" stroke-linecap="round"/>'
I={
'missions':E(rr(8,8,32,37,5),'white')+E('M8 18v-5a5 5 0 0 1 5-5h22a5 5 0 0 1 5 5v5z','red',1.5)+K('M16 4v8M24 4v8M32 4v8','silver',3.4,1)+K('M13 26l2.600 2.800 5-5.600M13 36l2.600 2.800 5-5.600','green',3.6,1)+'<path d="M26 26h8M26 36h8" stroke="#8A93BC" stroke-width="3.400" stroke-linecap="round"/>',
'inventory':K('M16 12V9a8 8 0 0 1 16 0v3','brown',4)+E('M8 23a13 13 0 0 1 13-13h6a13 13 0 0 1 13 13v18a4 4 0 0 1-4 4H12a4 4 0 0 1-4-4z','orange')+E(rr(14,28,20,15,4),'gold',2)+E(rr(20,20,8,10,2.5),'white',1.5)+H('M13 21a9 9 0 0 1 7-6'),
'shop':K('M1 6h6l3 9','silver',4)+E('M9 14H47l-5.500 18H15z','gold')+'<path d="M22 15l2 16M34 15l-2 16M12 23h31" stroke="#B87400" stroke-opacity=".6" stroke-width="2.200" stroke-linecap="round"/>'+E(ci(19,41,4.4),'white',1.6)+E(ci(36,41,4.4),'white',1.6),
'ranks':K('M14 9H6c0 9 4 13 10 13M34 9h8c0 9-4 13-10 13','gold',4)+E('M12 3h24v14a12 12 0 0 1-24 0z','gold')+E(rr(20,28,8,8,1.5),'orange',1)+E(rr(12,35,24,9,3),'white')+H('M15.500 7.500v5.500',2.2)+'<path d="M24.500 9.500l2.200 4.400 4.800.7-3.500 3.400.8 4.800-4.300-2.300-4.300 2.300.8-4.800-3.500-3.400 4.800-.7z" fill="#fff"/>',
'practice':E(rr(1,17,8,14,3),'white')+E(rr(39,17,8,14,3),'white')+E(rr(13,20.5,22,7,2.5),'silver')+E(rr(8,10,9,27,3.5),'gold')+E(rr(31,10,9,27,3.5),'gold')+H('M11 14v8M34 14v8',2),
'help':K('M13.500 16a10.500 10.500 0 1 1 15.500 9.300c-3.500 2-5 3.700-5 7.200','white',8.4,3)+E(ci(24,43,4.4),'white',2.4,False),
'map':E('M2 11l14-6v34L2 45z','white')+E('M16 5l16 6v34l-16-6z','green')+E('M32 11l14-6v34l-14 6z','white')+'<path d="M7 35c4-6 8-1 14-6" stroke="#2272EA" stroke-width="3.400" fill="none" stroke-linecap="round"/>'+E('M32 30c-7-8-9.500-11-9.500-15a9.500 9.500 0 0 1 19 0c0 4-2.500 7-9.500 15z','red',2)+E(ci(32,15,3.6),'white',0,False),
'arcade':E('M13 1h22l3 14-3 7v24H13V22l-3-7z','red')+E(rr(15,6,18,11,3),'cyan',1)+E('M10 27l3-6h22l3 6v4H10z','gold',2)+K('M18 26v-5','silver',3,0)+E(ci(18,18.500,3.4),'white',1,False)+E(ci(30,26,2.2),'blue',1,False)+f'<path d="{rr(19,36,10,6,2)}" fill="#5B0A14"/>'+H('M18.500 9.500l3-1.500',2.4),
'friends':'<g transform="translate(34 13) scale(.86)">'+person('sky')+'</g><g transform="translate(16 17)">'+person('white')+'</g>',
'settings':E(GEAR,'silver')+f'<path d="{ci(24,24,8)}" fill="#6D7799"/><path d="M17 22a7.500 7.500 0 0 1 14 0" stroke="#3E4766" stroke-width="2.600" fill="none"/>',
'gem':E('M13 6h22l11 13-22 24L2 19z','purple')+'<path d="M13 6l4 13h14l4-13z" fill="#fff" opacity=".5"/><path d="M17 19l7 24 7-24z" fill="#fff" opacity=".22"/><path d="M8 17l5-7" stroke="#fff" stroke-width="2.600" stroke-linecap="round" opacity=".9"/>',
'ring':f'<circle cx="24" cy="27" r="15" fill="none" stroke="{C["gold"][2]}" stroke-width="12"/><circle cx="24" cy="23.500" r="15" fill="none" stroke="url(#g-gold)" stroke-width="12"/><circle cx="24" cy="23.500" r="20.400" fill="none" stroke="#fff" stroke-opacity=".7" stroke-width="1.500"/><path d="M11.500 18a14 14 0 0 1 9-8.500" fill="none" stroke="#fff" stroke-width="3.600" stroke-linecap="round"/>',
'ball':BALL,
'burst':E(BURST,'orange')+'<path d="M24 12L26.200 17.300 31.100 14.300 29.700 19.900 35.400 20.300 31 24 35.400 27.700 29.700 28.100 31.100 33.700 26.200 30.700 24 36 21.800 30.700 16.900 33.700 18.300 28.100 12.600 27.700 17 24 12.600 20.300 18.300 19.900 16.900 14.300 21.800 17.300z" fill="url(#g-gold)"/><ellipse cx="21" cy="20" rx="4" ry="2.500" fill="#fff" opacity=".8"/>',
'flag':K('M10 6v38','silver',4.6)+E('M12 6h29l-7 9.500 7 9.500H12z','red')+H('M17 11h15'),
'speed':E('M4 9l18 15L4 39z','green')+E('M24 9l20 15-20 15z','green')+H('M8 16l5 4M28 16l5 4'),
'star':E(STAR,'gold')+H('M20.500 20.500l3-7',2.6),
'staroff':f'<path d="{STAR}" fill="#1B1440" opacity=".2"/>',
'flame':E('M25 3c3 9 15 13 15 26a16 16 0 0 1-32 0c0-7 4-11 7-15 1 4 3 5 5 6 1-7 1-11 5-17z','red')+'<path d="M24 24c2 5 8 6 8 12a8 8 0 0 1-16 0c0-5 5-7 8-12z" fill="url(#g-gold)"/>',
'gift':E(rr(7,21,34,22,4),'pink')+E(rr(4,13,40,11,4),'pink',2)+E('M20 13h8v30h-8z','gold',0,False)+K('M24 12C18 1 9 4 13 10c1 2 6 2 11 2zM24 12C30 1 39 4 35 10c-1 2-6 2-11 2z','gold',4,1.6)+H('M9 17h7'),
'crown':E('M5 38L3 13l12 9 9-15 9 15 12-9-2 25z','gold')+E(ci(24,30,3),'red',0,False)+H('M9 21l1 11'),
'bars':E(rr(4,5,40,10,5),'brown')+E(rr(4,20,40,10,5),'sky')+E(rr(4,35,40,9,4.5),'pink')+H('M10 8.500h18M10 23.500h18M10 38h18',2),
'landing':E(rr(3,33,42,9,4.5),'sky')+f'<g transform="translate(12 8) scale(.52)">{BALL}</g>'+K('M7 26l-4-5M41 26l4-5M10 17l-5-3M38 17l5-3','gold',3.4,1),
'effects':f'<g transform="translate(-2 6) scale(.62)">{E(BURST,"pink")}</g><g transform="translate(21 0) scale(.52)">{E(BURST,"gold")}</g><g transform="translate(24 24) scale(.44)">{E(BURST,"blue")}</g>',
'check':K('M9 25l10 11 20-24','white',8.5,3),
'checkg':K('M9 25l10 11 20-24','green',8.5,3),
'back':'<path d="M29 11L16 24l13 13" stroke="#1B1440" stroke-width="6" fill="none" stroke-linecap="round" stroke-linejoin="round"/>',
'plus':K('M24 10v28M10 24h28','white',8,3),
'plusd':'<path d="M24 11v26M11 24h26" stroke="#1B1440" stroke-width="7" stroke-linecap="round"/>',
'minusd':'<path d="M11 24h26" stroke="#1B1440" stroke-width="7" stroke-linecap="round"/>',
'arrow':K('M6 24h32M27 12l12 12-12 12','orange',7,3),
'share':'<path d="M34 11L14 24l20 13" stroke="#1B1440" stroke-width="4.500" fill="none"/><circle cx="35" cy="11" r="7" fill="#1B1440"/><circle cx="13" cy="24" r="7" fill="#1B1440"/><circle cx="35" cy="37" r="7" fill="#1B1440"/>',
}

I['lock'] = K('M15 23v-8a9 9 0 0 1 18 0v8', 'silver', 5.5) + E(rr(8, 21, 32, 23, 7), 'gold') + f'<path d="{ci(24, 31, 3.6)}" fill="#7A4B00"/><path d="M24 32v5" fill="none" stroke="#7A4B00" stroke-width="3.4" stroke-linecap="round"/>' + H('M14 26h10', 2.2)
I['magnet'] = E('M7 7h11v18a6 6 0 0 0 12 0V7h11v18a17 17 0 0 1-34 0z', 'red') + E('M7 7h11v8H7z', 'white', 0) + E('M30 7h11v8H30z', 'white', 0) + H('M12 20v6a12 12 0 0 0 3 7')
I['slow'] = K('M19 3h10', 'silver', 5, 1) + E(ci(24, 25, 18), 'blue') + f'<path d="{ci(24, 25, 12.5)}" fill="#F6F9FF"/>' + K('M24 17v8l6 4', 'red', 3.6, 1)
I['shield'] = E('M24 4L41 10V23C41 33.500 33.500 41 24 44.500C14.500 41 7 33.500 7 23V10Z', 'green') + K('M16 24.500L22 30.500L33 18.500', 'white', 5, 0)
I['pencil'] = E('M8 40l3-12L31 8l9 9-20 20z', 'gold') + E('M31 8l3-3a4 4 0 0 1 6 0l3 3a4 4 0 0 1 0 6l-3 3z', 'pink', 1.5) + E('M8 40l3-12 9 9z', 'white', 0) + '<path d="M8 40l1.300-5 3.700 3.700z" fill="#1B1440"/>'

HEART = 'M24 42C9 31 4 24.5 4 16 4 9.500 9 5.500 14.500 5.500c4 0 7.500 2 9.500 6 2-4 5.500-6 9.500-6C39 5.500 44 9.500 44 16 44 24.500 39 31 24 42z'
CHEVRON = 'M12 {0}l12 11 12-11'
I['combo'] = ''.join(f'<path d="{CHEVRON.format(y)}" stroke="{c}" stroke-width="{w}" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'
                     for y in (6, 17.5, 29) for c, w in (('#C24A10', 9), ('#FF9433', 5.500)))
I['heart'] = E(HEART, 'red') + H('M10.500 15a5.500 5.500 0 0 1 4-4', 3)
I['heartoff'] = f'<path d="{HEART}" fill="#1B1440" opacity=".2"/>'
I['replay'] = '<path d="M35.500 30a13 13 0 1 1 0-12" stroke="#1B1440" stroke-width="6" fill="none" stroke-linecap="round"/><path d="M41 7v15H26z" fill="#1B1440"/>'
I['noresume'] = (f'<path d="{ci(24, 24, 20)}" fill="#FFFFFF"/>' + '<path d="M31.500 28.500a9 9 0 1 1 0-9" stroke="#1B1440" stroke-width="4.400" fill="none" stroke-linecap="round"/><path d="M36 12v11H25z" fill="#1B1440"/>'
                 + f'<path d="{ci(24, 24, 20)}M10 10l28 28" stroke="#E8343B" stroke-width="5" fill="none" stroke-linecap="round"/>')
I['starlost'] = I['staroff'] + '<path d="M9 40L39 8" stroke="#E8343B" stroke-width="5.500" fill="none" stroke-linecap="round"/>'

HOME = 'missions inventory ranks practice help map arcade friends settings shop gem ring'.split()
MENU = dict(ball='ball', bars='bars', burst='burst', check='checkg', crown='crown', effects='effects', flame='flame', gift='gift',
            head='flag', landing='landing', lock='lock', magnet='magnet', pencil='pencil', slow='slow', speed='speed', star='star')
MENU.update({'star-off': 'staroff', 'star-lost': 'starlost', 'heart': 'heart', 'combo': 'combo', 'heart-off': 'heartoff', 'replay': 'replay', 'shield': 'shield', 'no-resume': 'noresume'})


def points(d):
    """Points on a path, close enough together for its bounds."""
    tokens = re.findall(r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)', d)
    out, i, x, y, sx, sy, cmd, last = [], 0, 0.0, 0.0, 0.0, 0.0, '', None

    def take(n):
        nonlocal i
        values = [float(t) for t in tokens[i:i + n]]
        i += n
        return values

    while i < len(tokens):
        if tokens[i].isalpha():
            cmd = tokens[i]
            i += 1
            if cmd in 'zZ':
                x, y = sx, sy
                continue
        up, rel = cmd.upper(), cmd.islower()
        ox, oy = (x, y) if rel else (0, 0)
        if up in 'ML':
            a, b = take(2)
            x, y = ox + a, oy + b
            if up == 'M':
                sx, sy, cmd = x, y, 'l' if rel else 'L'
        elif up == 'H':
            x = ox + take(1)[0]
        elif up == 'V':
            y = oy + take(1)[0]
        elif up in 'CSQ':
            v = take({'C': 6, 'S': 4, 'Q': 4}[up])
            p = [(ox + v[k], oy + v[k + 1]) for k in range(0, len(v), 2)]
            if up == 'S':
                p.insert(0, (2 * x - last[0], 2 * y - last[1]) if last else (x, y))
            if up == 'Q':
                p = [p[0], p[0], p[1]]
            for k in range(1, 9):
                t = k / 9
                out.append(tuple((1 - t) ** 3 * q0 + 3 * (1 - t) ** 2 * t * q1 + 3 * (1 - t) * t * t * q2 + t ** 3 * q3
                                 for q0, q1, q2, q3 in zip((x, y), *p)))
            last = p[1]
            x, y = p[2]
        elif up == 'A':
            rx, ry, _, large, sweep, a, b = take(7)
            nx, ny = ox + a, oy + b
            dx, dy = (x - nx) / 2, (y - ny) / 2
            grow = max(1, math.sqrt((dx / rx) ** 2 + (dy / ry) ** 2))
            rx, ry = rx * grow, ry * grow
            under = (rx * dy) ** 2 + (ry * dx) ** 2
            f = math.sqrt(max(0, (rx * ry) ** 2 - under) / under) if under else 0
            if large == sweep:
                f = -f
            cx, cy = f * rx * dy / ry + (x + nx) / 2, -f * ry * dx / rx + (y + ny) / 2
            start = math.atan2((y - cy) / ry, (x - cx) / rx)
            turn = math.atan2((ny - cy) / ry, (nx - cx) / rx) - start
            if sweep and turn < 0:
                turn += 2 * math.pi
            if not sweep and turn > 0:
                turn -= 2 * math.pi
            out += [(cx + rx * math.cos(start + turn * k / 12), cy + ry * math.sin(start + turn * k / 12)) for k in range(13)]
            x, y = nx, ny
        else:
            raise ValueError(cmd)
        if up not in 'CS':
            last = None
        out.append((x, y))
    return out


def number(v):
    return f'{float(v):.3f}'.rstrip('0').rstrip('.')


class Icon:
    """One drawing as an SVG and as a vector drawable: paths and groups only, with gradients in the paths' own units."""

    def __init__(self, body, box):
        self.box, self.defs, self.svg, self.vector = box, [], [], []
        for child in ET.fromstring(f'<g>{body}</g>'):
            self.add(child, 1.0)

    def add(self, e, _):
        a = dict(e.attrib)
        moves = re.findall(r'(translate|scale|rotate)\(([^)]*)\)', a.pop('transform', ''))
        for kind, values in moves:
            v = [float(n) for n in re.split(r'[ ,]+', values.strip())]
            self.svg.append(f'<g transform="{kind}({" ".join(map(number, v))})">')
            if kind == 'translate':
                self.vector.append(f'<group android:translateX="{number(v[0])}" android:translateY="{number(v[1] if len(v) > 1 else 0)}">')
            elif kind == 'scale':
                self.vector.append(f'<group android:scaleX="{number(v[0])}" android:scaleY="{number(v[-1])}">')
            else:
                self.vector.append(f'<group android:rotation="{number(v[0])}" android:pivotX="{number(v[1])}" android:pivotY="{number(v[2])}">')
        if e.tag == 'g':
            for child in e:
                self.add(child, 1.0)
        else:
            self.path(e.tag, a)
        for _ in moves:
            self.svg.append('</g>')
            self.vector.append('</group>')

    def path(self, tag, a):
        n = lambda k: float(a[k])
        if tag == 'circle':
            d = f'M{number(n("cx") - n("r"))} {number(n("cy"))}a{number(n("r"))} {number(n("r"))} 0 1 1 {number(2 * n("r"))} 0a{number(n("r"))} {number(n("r"))} 0 1 1 {number(-2 * n("r"))} 0z'
        elif tag == 'ellipse':
            d = f'M{number(n("cx") - n("rx"))} {number(n("cy"))}a{number(n("rx"))} {number(n("ry"))} 0 1 1 {number(2 * n("rx"))} 0a{number(n("rx"))} {number(n("ry"))} 0 1 1 {number(-2 * n("rx"))} 0z'
        else:
            d = a['d']
        # A sign or a letter may follow a number at once; VectorDrawable's lint likes it spelled out.
        d = re.sub(r'(?<=\d)-', ' -', d)
        svg, vector, inner = [f'd="{d}"'], [f'android:pathData="{d}"'], []
        opacity = float(a.get('opacity', 1))
        dash = a.get('stroke-dasharray')
        assert not dash, 'VectorDrawable has no dashes'
        for what in ('fill', 'stroke'):
            paint = a.get(what, 'none' if what == 'stroke' else '#000000')
            if paint == 'none':
                if what == 'fill':
                    svg.append('fill="none"')
                continue
            if paint == '#fff':
                paint = '#FFFFFF'
            alpha = opacity * float(a.get(f'{what}-opacity', 1))
            if paint.startswith('url('):
                paint, items = self.gradient(paint[5:-1], d)
                inner.append(f'<aapt:attr name="android:{what}Color">{items}</aapt:attr>')
            else:
                vector.append(f'android:{what}Color="{paint}"')
            svg.append(f'{what}="{paint}"')
            if alpha < 1:
                svg.append(f'{what}-opacity="{number(alpha)}"')
                vector.append(f'android:{what}Alpha="{number(alpha)}"')
            if what == 'stroke':
                svg.append(f'stroke-width="{number(a["stroke-width"])}"')
                vector.append(f'android:strokeWidth="{number(a["stroke-width"])}"')
                for key, name in (('linecap', 'LineCap'), ('linejoin', 'LineJoin')):
                    if f'stroke-{key}' in a:
                        svg.append(f'stroke-{key}="{a[f"stroke-{key}"]}"')
                        vector.append(f'android:stroke{name}="{a[f"stroke-{key}"]}"')
        self.svg.append(f'<path {" ".join(svg)}/>')
        self.vector.append(f'<path {" ".join(vector)}' + (f'>{"".join(inner)}</path>' if inner else ' />'))

    def gradient(self, name, d):
        p = points(d)
        left, right, top, bottom = min(q[0] for q in p), max(q[0] for q in p), min(q[1] for q in p), max(q[1] for q in p)
        key = f'p{len(self.defs)}'
        if name == 'ball':
            side = right - left
            x, y, r = left + 0.36 * side, top + 0.28 * side, 0.8 * side
            stops = [(0, '#FFC08A'), (0.42, '#FF6A22'), (1, '#B02E00')]
            shape = f'radialGradient id="{key}" gradientUnits="userSpaceOnUse" cx="{number(x)}" cy="{number(y)}" r="{number(r)}"'
            droid = f'android:type="radial" android:centerX="{number(x)}" android:centerY="{number(y)}" android:gradientRadius="{number(r)}"'
        else:
            light, main, _ = C[name[2:]]
            stops = [(0, light), (0.62, main)]
            shape = f'linearGradient id="{key}" gradientUnits="userSpaceOnUse" x1="0" y1="{number(top)}" x2="0" y2="{number(bottom)}"'
            droid = f'android:type="linear" android:startX="0" android:startY="{number(top)}" android:endX="0" android:endY="{number(bottom)}"'
        self.defs.append(f'<{shape}>' + ''.join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in stops) + f'</{shape.split()[0]}>')
        items = ''.join(f'<item android:offset="{o}" android:color="{c}" />' for o, c in stops)
        return f'url(#{key})', f'<gradient {droid}>{items}</gradient>'

    def as_svg(self):
        x, y, side = self.box
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{side}" height="{side}" viewBox="{x} {y} {side} {side}">\n'
                f'<defs>{"".join(self.defs)}</defs>\n' + '\n'.join(self.svg) + '\n</svg>\n')

    def as_vector(self):
        x, y, side = self.box
        return ('<vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt"\n'
                f'    android:width="{side}dp" android:height="{side}dp" android:viewportWidth="{side}" android:viewportHeight="{side}">\n'
                f'    <group android:translateX="{-x}" android:translateY="{-y}">\n        ' + '\n        '.join(self.vector) + '\n    </group>\n</vector>\n')


def write(name, key, docs, images):
    folder = ROOT / f'StayLow/Resources/Assets.xcassets/{images}/{name}.imageset'
    if not folder.exists():
        folder.mkdir()
        (folder / 'Contents.json').write_text(json.dumps({
            'images': [{'filename': f'{name}.svg', 'idiom': 'universal'}], 'info': {'author': 'xcode', 'version': 1},
            'properties': {'preserves-vector-representation': True}}, indent=2) + '\n')
    # The ball fills its picture, as bars and switches place it by its edge.
    icon = Icon(I[key], (3, 3, 42) if key == 'ball' else (-3, -3, 54))
    (ROOT / docs / f'{name.split("-", 1)[1]}.svg').write_text(icon.as_svg())
    (ROOT / f'StayLow/Resources/Assets.xcassets/{images}/{name}.imageset/{name}.svg').write_text(icon.as_svg())
    (ROOT / f'android-native/app/src/main/res/drawable/ic_{name.replace("-", "_")}.xml').write_text(icon.as_vector())


if __name__ == '__main__':
    for name in HOME:
        write(f'home-{name}', name, 'Docs/home-redesign/icons', 'HomeIcons')
    for name, key in MENU.items():
        write(f'menu-{name}', key, 'Docs/menu-redesign/icons', 'MenuIcons')
