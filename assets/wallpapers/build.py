#!/usr/bin/env python3
"""生成手机壁纸。

2026-11-18 起视频用的是 wall-sapphire.svg(旧手机和 GenUI 手机共用同一张,只让"有没有应用"这一处不同)
和 wall-emerald.svg(朋友的手机):深蓝宝石 / 深祖母绿的底,上面几束交错、扭转的细丝和几片丝带,
线条又多又密,穿过界面上的每一块玻璃,折射才看得出来。用户喜欢旧手机原来那张深蓝(wall-ios.svg)的颜色,这里沿用它的色相,
彩度略高一点;构图由 flow_svg() 生成,改 BUNDLES / RIBBONS 重新运行。

下面的 wall-mist.svg、wall-sage.svg(浅色雾蓝 / 鼠尾草,四层圆弧)是 2026-11-14 的版本,已不用,保留生成代码备查。

色板是从主题色 #95aec5 推出的 11 级色阶(OKLCH 里同一色相,只变明度和彩度),
写在 design/visual/tokens.css 的 --mist-50 … --mist-950,和这里的 STEPS 一一对应。

壁纸的构图:浅色的底,右下方四层由远及近的圆弧,层与层之间有白色细边线和柔和的投影,带极细的颗粒。
每一处颜色用"第几级"表示(可以是小数,如 2.5 表示 200 和 300 之间)。
2026-11-14 按用户要求整体加深一级:每个位置在色阶上 +1(DEEPEN = 1)。
要再深或再浅,改 DEEPEN,重新运行:  python3 assets/wallpapers/build.py
"""
import math, os

HERE = os.path.dirname(os.path.abspath(__file__))
DEEPEN = 1.0

# ---------- 色阶:级号 → 明度 L(OKLCH)。500 就是主题色本身 ----------
STEPS = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]
L_AT = [0.975, 0.945, 0.900, 0.845, 0.790, 0.740, 0.665, 0.585, 0.505, 0.425, 0.345]
THEME = "#95aec5"


def _lin(c):
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _gam(c):
    c = 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
    return max(0, min(255, round(c * 255)))


def hex2oklch(h):
    r, g, b = (_lin(int(h[i:i + 2], 16)) for i in (1, 3, 5))
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    return L, math.hypot(A, B), math.degrees(math.atan2(B, A)) % 360


def oklch2hex(L, C, H):
    A, B = C * math.cos(math.radians(H)), C * math.sin(math.radians(H))
    l = (L + 0.3963377774 * A + 0.2158037573 * B) ** 3
    m = (L - 0.1055613458 * A - 0.0638541728 * B) ** 3
    s = (L - 0.0894841775 * A - 1.2914855480 * B) ** 3
    r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
    g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
    b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    return "#%02x%02x%02x" % (_gam(r), _gam(g), _gam(b))


def _interp(xs, ys, x):
    if x <= xs[0]:
        return ys[0] + (ys[1] - ys[0]) * (x - xs[0]) / (xs[1] - xs[0])
    for i in range(len(xs) - 1):
        if xs[i] <= x <= xs[i + 1]:
            t = (x - xs[i]) / (xs[i + 1] - xs[i])
            return ys[i] + (ys[i + 1] - ys[i]) * t
    return ys[-1] + (ys[-1] - ys[-2]) * (x - xs[-1]) / (xs[-1] - xs[-2])


def L_of(idx):
    return _interp(list(range(len(L_AT))), L_AT, idx)


# 色相和彩度随明度变化(越浅越接近灰白,中深处最饱和)。雾蓝按原壁纸和主题色实测;
# 鼠尾草绿按原 wall-sage.svg 实测(它越深越偏青,原样保留),更深处顺势外推。
RAMPS = {
    "mist": {"L": [0.345, 0.425, 0.505, 0.585, 0.665, 0.740, 0.790, 0.845, 0.900, 0.945, 0.975],
             "C": [0.056, 0.062, 0.064, 0.061, 0.054, 0.0434, 0.038, 0.031, 0.020, 0.010, 0.004],
             "H": [248.6, 248.3, 247.8, 247.2, 246.7, 246.2, 246.0, 246.0, 245.5, 244.0, 247.0]},
    "sage": {"L": [0.424, 0.524, 0.631, 0.677, 0.784, 0.808, 0.891, 0.938, 0.968],
             "C": [0.050, 0.054, 0.059, 0.059, 0.050, 0.044, 0.029, 0.012, 0.007],
             "H": [168.0, 161.4, 151.9, 148.0, 138.6, 135.5, 126.8, 121.7, 115.7]},
}


def tone(idx, ramp="mist"):
    """色阶上第 idx 级(0 = 50,5 = 500 = 主题色,10 = 950)的颜色"""
    if ramp == "mist" and abs(idx - 5) < 1e-9:
        return THEME
    r, L = RAMPS[ramp], L_of(idx)
    return oklch2hex(L, max(0.0, _interp(r["L"], r["C"], L)), _interp(r["L"], r["H"], L))


def palette(ramp="mist"):
    return {s: tone(i, ramp) for i, s in enumerate(STEPS)}


# ---------- 构图:每处颜色是色阶上的位置(加深前的位置,DEEPEN 在生成时加上) ----------
# 位置取自原壁纸(2026-11-12 版)实测的明度。
LAYOUT = {
    "bg": (0.1, 1.0),            # 底:上 → 下
    "g0": (0.45, 1.7),           # 最远的一层圆弧
    "g1": (1.85, 3.25),
    "g2": (3.8, 5.5),
    "g3": (6.05, 7.4),           # 最近、最深的一层
}
ARCS = [  # (名字, 圆心 x, 圆心 y, 半径, 渐变角度, 白边不透明度)
    ("g0", 473, 566, 432, 35, 0.60),
    ("g1", 503, 697, 402, 40, 0.60),
    ("g2", 523, 838, 372, 45, 0.55),
    ("g3", 533, 969, 332, 50, 0.50),
]


def svg(colors, shadow_rgb, grain_rgb, grain_alpha):
    W, H = 393, 852
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" preserveAspectRatio="xMidYMid slice">',
           "<defs>",
           f'<filter id="sh" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="-6" dy="-10" stdDeviation="16" flood-color="{shadow_rgb}" flood-opacity=".24"/></filter>',
           f'<filter id="grain" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" seed="7"/><feColorMatrix values="0 0 0 0 {grain_rgb[0]}  0 0 0 0 {grain_rgb[1]}  0 0 0 0 {grain_rgb[2]}  0 0 0 {grain_alpha} 0"/></filter>',
           f'<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{colors["bg"][0]}"/><stop offset="1" stop-color="{colors["bg"][1]}"/></linearGradient>']
    for name, _, _, _, ang, _ in ARCS:
        a, b = colors[name]
        out.append(f'<linearGradient id="{name}" gradientTransform="rotate({ang} .5 .5)"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>')
    out.append("</defs>")
    out.append(f'<rect width="{W}" height="{H}" fill="url(#bg)"/>')
    for name, cx, cy, r, _, edge in ARCS:
        out.append(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#{name})" filter="url(#sh)"/>'
                   f'<circle cx="{cx}" cy="{cy}" r="{r - 0.75}" fill="none" stroke="#fff" stroke-opacity="{edge}" stroke-width="1.5"/>')
    out.append(f'<rect width="{W}" height="{H}" filter="url(#grain)"/>')
    out.append("</svg>\n")
    return "\n".join(out)


def build():
    mist = {k: (tone(a + DEEPEN), tone(b + DEEPEN)) for k, (a, b) in LAYOUT.items()}
    # 朋友的手机:同样的构图和明度,换成鼠尾草绿
    sage = {k: (tone(a + DEEPEN, "sage"), tone(b + DEEPEN, "sage")) for k, (a, b) in LAYOUT.items()}
    with open(os.path.join(HERE, "wall-mist.svg"), "w") as f:
        f.write(svg(mist, "#14263a", (".30", ".38", ".46"), "0.07"))
    with open(os.path.join(HERE, "wall-sage.svg"), "w") as f:
        f.write(svg(sage, "#1a3426", (".32", ".42", ".36"), "0.07"))
    return mist, sage


# ---------- 2026-11-18:蓝宝石 / 祖母绿的流动丝线 ----------
GEMS = {
    # 底(左上 → 右下)、丝带的填充(深、浅)、细丝的颜色(暗、亮)
    "sapphire": {"bg": ["#080b22", "#121a46", "#25337a"], "rib": [("#1b2557", "#0c1131"), ("#2c3c86", "#141b44"), ("#4a60b4", "#1d295e")],
                 "line": ("#8ea2e8", "#e4eaff"), "shadow": "#03051a"},
    "emerald": {"bg": ["#03130e", "#0a2b22", "#145443"], "rib": [("#0f3a2e", "#06191a"), ("#1a5a47", "#0b2a22"), ("#2e8a6c", "#123f33")],
                "line": ("#86d9b7", "#e2fff2"), "shadow": "#010a07"},
}
W2, H2 = 393, 852
# 丝带:一条上边线,下面填满到屏幕外;(起点, 控制点 1, 控制点 2, 终点),填充色序号
RIBBONS = [
    (((-40, 330), (90, 250), (190, 190), (440, -30)), 0),
    (((-40, 600), (130, 470), (260, 420), (440, 250)), 1),
    (((40, 900), (170, 760), (300, 700), (440, 470)), 2),
]
# 细丝束:两条贝塞尔边界 A、B,中间插 n 条线;A、B 在中途交叉,整束就像一条扭转的丝带
BUNDLES = [
    # A 曲线, B 曲线, 线数, 线宽, 不透明度
    ((((-40, 110), (110, 140), (240, 430), (440, 520)), ((-40, 250), (120, 300), (250, 300), (440, 300))), 22, 0.75, 0.55),
    ((((-40, 780), (110, 620), (230, 360), (440, 170)), ((-40, 640), (140, 600), (260, 470), (440, 330))), 20, 0.7, 0.5),
    ((((90, -40), (300, 220), (20, 560), (250, 900)), ((250, -40), (140, 260), (330, 560), (120, 900))), 18, 0.6, 0.42),
    ((((-40, 520), (100, 640), (280, 820), (440, 760)), ((-40, 600), (160, 580), (300, 700), (440, 900))), 14, 0.6, 0.38),
    ((((-40, 30), (120, 10), (260, 90), (440, 40)), ((-40, 70), (140, 120), (300, 20), (440, 120))), 12, 0.5, 0.32),
]


def _bez(c, t):
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = c
    u = 1 - t
    return (u ** 3 * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t ** 3 * x3,
            u ** 3 * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t ** 3 * y3)


def flow_svg(g, steps=56):
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W2} {H2}" width="{W2}" height="{H2}" preserveAspectRatio="xMidYMid slice">',
           "<defs>",
           f'<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{g["bg"][0]}"/><stop offset=".55" stop-color="{g["bg"][1]}"/><stop offset="1" stop-color="{g["bg"][2]}"/></linearGradient>',
           f'<filter id="sh" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="-8" dy="6" stdDeviation="14" flood-color="{g["shadow"]}" flood-opacity=".6"/></filter>',
           '<filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="1.4"/></filter>',
           '<filter id="glow" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="3.2"/></filter>',
           f'<linearGradient id="fadeX" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="{g["line"][0]}" stop-opacity=".35"/><stop offset=".45" stop-color="{g["line"][1]}"/><stop offset="1" stop-color="{g["line"][0]}" stop-opacity=".5"/></linearGradient>',
           f'<linearGradient id="fadeY" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{g["line"][0]}" stop-opacity=".4"/><stop offset=".5" stop-color="{g["line"][1]}"/><stop offset="1" stop-color="{g["line"][0]}" stop-opacity=".4"/></linearGradient>']
    for k, (a, b) in enumerate(g["rib"]):
        out.append(f'<linearGradient id="r{k}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>')
    out.append("</defs>")
    out.append(f'<rect width="{W2}" height="{H2}" fill="url(#bg)"/>')
    pts = lambda c: [_bez(c, i / steps) for i in range(steps + 1)]
    path = lambda ps: "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in ps)
    # 丝带:下方填满,上边一道柔和的亮边
    for c, k in RIBBONS:
        ps = pts(c)
        out.append(f'<path d="{path(ps)} L 440 900 L -40 900 Z" fill="url(#r{k})" filter="url(#sh)"/>')
        out.append(f'<path d="{path(ps)}" fill="none" stroke="{g["line"][1]}" stroke-opacity=".55" stroke-width="1.6" filter="url(#soft)"/>')
    # 细丝束
    for (A, B), n, w, op in BUNDLES:
        pa, pb = pts(A), pts(B)
        vertical = abs(A[3][1] - A[0][1]) > abs(A[3][0] - A[0][0])
        grad = "url(#fadeY)" if vertical else "url(#fadeX)"
        lines = []
        for j in range(n):
            t = j / (n - 1)
            ps = [(xa + (xb - xa) * t, ya + (yb - ya) * t) for (xa, ya), (xb, yb) in zip(pa, pb)]
            edge = 1.0 if j in (0, n - 1) else 0.62 + 0.38 * abs(math.sin(j * 1.7))   # 两边最亮,中间深浅交错
            lines.append((ps, edge))
        # 整束先铺一层很淡的面,像丝带的正面
        poly = pa + pb[::-1]
        out.append(f'<path d="{path(poly)} Z" fill="{g["line"][0]}" fill-opacity=".05"/>')
        for ps, edge in (lines[0], lines[-1]):
            out.append(f'<path d="{path(ps)}" fill="none" stroke="{g["line"][1]}" stroke-opacity="{op * 0.6:.2f}" stroke-width="{w * 3.5:.2f}" filter="url(#glow)"/>')
        for ps, edge in lines:
            out.append(f'<path d="{path(ps)}" fill="none" stroke="{grad}" stroke-opacity="{op * edge:.2f}" stroke-width="{w * (1.5 if edge == 1.0 else 1):.2f}"/>')
    out.append("</svg>\n")
    return "\n".join(out)


def build_flow():
    for name, g in GEMS.items():
        with open(os.path.join(HERE, f"wall-{name}.svg"), "w") as f:
            f.write(flow_svg(g))


if __name__ == "__main__":
    build_flow()
    print("wall-sapphire.svg, wall-emerald.svg")
    import sys
    if "--old" not in sys.argv:
        raise SystemExit

    print("主题色", THEME, "OKLCH", tuple(round(v, 4) for v in hex2oklch(THEME)))
    print("色阶", palette())
    mist, sage = build()
    print("wall-mist", mist)
    print("wall-sage", sage)
