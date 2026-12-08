"""Generates index.html, compositions/board.html and compositions/endcard.html from one place.

Run: python3 tools/gen.py   (from the project root). Times are film seconds; see SPEC.md.
"""
import html
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

INK, GROUND, ACCENT, INK2, CARD = "#15202B", "#E8ECF1", "#E04E1B", "#5B6675", "#FFFFFF"
FONTS = """
@font-face { font-family: 'Pretendard'; font-weight: 500; src: url('assets/fonts/Pretendard-Medium.woff2') format('woff2'); }
@font-face { font-family: 'Pretendard'; font-weight: 600; src: url('assets/fonts/Pretendard-SemiBold.woff2') format('woff2'); }
@font-face { font-family: 'Pretendard'; font-weight: 700; src: url('assets/fonts/Pretendard-Bold.woff2') format('woff2'); }
@font-face { font-family: 'Pretendard'; font-weight: 800; src: url('assets/fonts/Pretendard-ExtraBold.woff2') format('woff2'); }
"""
GRAIN = ("url(\"data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='240' height='240'>"
         "<filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.9' numOctaves='2' stitchTiles='stitch'/>"
         "<feColorMatrix values='0 0 0 0 0.08 0 0 0 0 0.12 0 0 0 0 0.17 0 0 0 0.6 0'/></filter>"
         "<rect width='100%' height='100%' filter='url(%23n)'/></svg>\")")

# ---------------------------------------------------------------- captions
CAPTIONS = [  # id, start, end, text, accent word
    ("c1", 0.4, 4.5, "Claude 일꾼 셋이 동시에 일한다", "동시에"),
    ("c2", 8.4, 11.8, "시작은 한 마디", None),
    ("c3", 13.4, 19.4, "지휘자가 과제를 나누고 배분을 적는다", "배분을"),
    ("c4", 21.0, 27.6, "orch.sh가 배분대로 모델을 고른다", "모델을"),
    ("c5", 30.4, 35.6, "탭마다 일꾼 하나, worktree 하나", None),
    ("c6", 36.2, 41.6, "실제 화면 · 5배속", None),
    ("c7", 46.0, 50.8, "다른 PC에서 그대로 들여다본다", "그대로"),
    ("c8", 52.2, 55.3, "끝난 과제는 리뷰어가 따로 본다", "리뷰어가"),
    ("cv1", 56.5, 60.5, "코딩 난이도 3·4는 검증 역할을 따로 띄운다", "검증"),
    ("cv2", 60.9, 64.6, "역할마다 새 탭, 파일로만 주고받는다", "파일로만"),
    ("cv3", 64.8, 68.4, "통과한 검증안은 법(laws/)으로 쌓인다", "법(laws/)으로"),
    ("c10", 68.7, 72.6, "리뷰·검증은 켜고 끈다", None),
    ("c9", 74.0, 78.1, "병합하면 main에 셋 다", None),
]


def caption_html(cid, start, end, text, accent):
    words = text.split(" ")
    spans = []
    for i, w in enumerate(words):
        cls = "w acc" if w == accent else "w"
        spans.append('<span class="%s" id="bd-%s-w%d">%s</span>' % (cls, cid, i, html.escape(w)))
    return ('<div class="cap clip" id="bd-%s" data-start="%.2f" data-duration="%.2f" data-track-index="2">'
            '<div class="cap-in">%s</div></div>' % (cid, start, end - start, " ".join(spans)))


def caption_js(cid, start, end, text):
    n = len(text.split(" "))
    lines = []
    for i in range(n):
        t = start + 0.05 + i * 0.067
        lines.append('tl.fromTo("#bd-%s-w%d",{opacity:0,filter:"blur(6px)"},{opacity:1,filter:"blur(0px)",duration:0.13,ease:"power2.out"},%.3f);' % (cid, i, t))
    lines.append('tl.to("#bd-%s .cap-in",{opacity:0,filter:"blur(6px)",duration:0.2,ease:"power3.in"},%.3f);' % (cid, end - 0.24))
    return "\n".join(lines)


def typed(prefix, text, start, step, cls="ch"):
    spans = "".join('<span class="%s" id="%s%d">%s</span>' % (cls, prefix, i, html.escape(c) if c != " " else "&nbsp;")
                    for i, c in enumerate(text))
    js = "\n".join('tl.fromTo("#%s%d",{opacity:0},{opacity:1,duration:0.01},%.3f);' % (prefix, i, start + i * step)
                   for i in range(len(text)))
    return spans, js


def wire_js(sel, t, dur=0.5):
    return ('(function(){var p=document.querySelector("%s");var L=p.getTotalLength();p.style.strokeDasharray=L;'
            'tl.fromTo(p,{strokeDashoffset:L},{strokeDashoffset:0,duration:%.2f,ease:"power1.inOut"},%.3f);})();' % (sel, dur, t))


def arrow_js(sel, t, dur=0.5):
    return wire_js(sel, t, dur) + 'tl.set("%s",{attr:{"marker-end":"url(#ah)"}},%.3f);' % (sel, t + dur)


def wipe_js(sel, t, dur=0.5):
    return 'tl.fromTo("%s",{clipPath:"inset(0 100%% 0 0)"},{clipPath:"inset(0 0%% 0 0)",duration:%.2f,ease:"expo.out"},%.3f);' % (sel, dur, t)


# ---------------------------------------------------------------- allocation table (from SKILL.md)
TABLE = [
    ("code", ["Opus medium", "Opus high", "Opus xhigh", "Fable high"]),
    ("doc", ["Sonnet high", "Opus medium", "Sonnet xhigh", "Opus xhigh"]),
    ("ppt", ["Sonnet medium", "Sonnet high", "Sonnet xhigh", "Opus xhigh"]),
    ("research", ["Sonnet high", "Opus medium", "Opus high", "Opus xhigh"]),
    ("review", ["Fable high (항상)"]),
    ("sec", ["Opus medium", "Opus high", "Opus xhigh", "Mythos high"]),
]


def table_html():
    rows = ['<div class="tr th" id="bd-tr0"><div class="tc cat">배분</div>' +
            "".join('<div class="tc">%d</div>' % i for i in range(1, 5)) + "</div>"]
    for r, (cat, cells) in enumerate(TABLE, 1):
        tds = "".join('<div class="tc%s" id="bd-cell-%s-%d">%s</div>' % (" span4" if len(cells) == 1 else "", cat, i + 1, html.escape(c))
                      for i, c in enumerate(cells))
        rows.append('<div class="tr" id="bd-tr%d"><div class="tc cat mono">%s</div>%s</div>' % (r, cat, tds))
    return '<div id="bd-table"><div id="bd-table-in">%s</div></div>' % "".join(rows)


def board():
    cond_spans, cond_js = typed("bd-p", "이 계획 herdr로 해", 6.7, 0.075)
    lap_cmd = "herdr --remote me@workpc --session demo"
    lap_spans, lap_js = typed("bd-l", lap_cmd, 42.9, 0.036)
    tasks = [("T1", "slugify", "code:1", "Opus medium", 250), ("T2", "wordcount", "code:1", "Opus medium", 405),
             ("T3", "사용 안내서", "doc:1", "Sonnet high", 560)]
    task_parts, spec_js = [], []
    for k, (t, lbl, spec, model, y) in enumerate(tasks):
        sp, sj = typed("bd-%s-s" % t.lower(), "배분 " + spec, 15.4 + k * 1.2, 0.06)
        spec_js.append(sj)
        task_parts.append(
            '<div class="card task" id="bd-%s" style="left:980px;top:%dpx">'
            '<div class="row1"><span class="mono tid">%s</span><span class="tlabel">%s</span></div>'
            '<div class="row2 mono">%s<span class="model" id="bd-%s-m"> → %s</span></div></div>'
            % (t.lower(), y, t, html.escape(lbl), sp, t.lower(), model))
    task_html = "".join(task_parts)
    commits = [("088750a", "merge task/T1"), ("acf21fa", "merge task/T2"), ("a4d466c", "merge task/T3")]
    commit_html = "".join(
        '<div class="commit" id="bd-cm%d" style="left:%dpx;top:1125px"><span class="dot"></span>'
        '<span class="mono hash">%s</span><span class="mono msg">%s</span></div>' % (i, 1700 + i * 520, h, m)
        for i, (h, m) in enumerate(commits))
    caps_html = "\n".join(caption_html(*c) for c in CAPTIONS)
    caps_js = "\n".join(caption_js(c[0], c[1], c[2], c[3]) for c in CAPTIONS)

    js = []
    # camera
    s0 = 1920 / 1100.0
    js.append('tl.set("#bd-cam",{x:%.1f,y:%.1f,scale:%.5f},0);' % (-1500 * s0, -150 * s0, s0))
    js.append('tl.to("#bd-cam",{x:-1090,y:40,scale:1,duration:1.0,ease:"power2.inOut"},4.4);')
    js.append('tl.to("#bd-cam",{x:-125,y:-150,scale:1.25,duration:0.9,ease:"power2.inOut"},5.6);')
    js.append('tl.to("#bd-cam",{x:-1090,y:0,scale:1,duration:0.9,ease:"power2.inOut"},29.0);')
    js.append('tl.to(["#bd-cond","#bd-t1","#bd-t2","#bd-t3","#bd-orch","#bd-w0","#bd-w1","#bd-w2","#bd-w3"],{opacity:0,duration:0.35,ease:"power3.in"},29.0);')
    js.append('tl.to("#bd-cam",{x:-2220,y:0,scale:1,duration:0.9,ease:"power2.inOut"},42.0);')
    js.append('tl.to("#bd-cam",{x:-1275,y:-51,scale:0.85,duration:0.9,ease:"power2.inOut"},51.0);')
    js.append('tl.to("#bd-cam",{x:-55,y:-1067,scale:0.92,duration:1.0,ease:"power2.inOut"},55.5);')
    js.append('tl.to("#bd-cam",{x:-1275,y:-340,scale:0.85,duration:1.0,ease:"power2.inOut"},72.8);')
    js.append('tl.to(["#bd-vv","#bd-vc","#bd-vd","#bd-vx","#bd-vr","#bd-laws","#bd-laws-n","#bd-vl-revise","#bd-vl-pass","#bd-vl-plan","#bd-vl-ok","#bd-vl-fail","#bd-cfg1","#bd-cfg2","#bd-cfg1-state","#bd-cfg2-state","#bd-vw1","#bd-vw2","#bd-vw3","#bd-vw4","#bd-vw5","#bd-vw6","#bd-vw7","#bd-vw8"],{opacity:0,duration:0.35,ease:"power3.in"},72.8);')
    js.append('tl.to("#bd-cam",{x:-1600,y:-700,scale:1.2,filter:"blur(14px)",opacity:0,duration:0.45,ease:"power3.in"},78.35);')
    # herdr window placeholder while the camera is away
    js.append('tl.fromTo("#bd-hw-ph",{opacity:0},{opacity:1,duration:0.3,ease:"power2.out"},5.45);')
    js.append('tl.to("#bd-hw-ph",{opacity:0,duration:0.3,ease:"power2.out"},29.0);')
    # conductor + prompt
    js.append(wipe_js("#bd-cond", 5.9, 0.6))
    js.append(cond_js)
    # wires and tasks
    js.append(wire_js("#bd-w0", 12.2, 0.35))
    for i, n in enumerate(["#bd-w1", "#bd-w2", "#bd-w3"]):
        js.append(wire_js(n, 12.5 + i * 0.2, 0.45))
    for i, n in enumerate(["#bd-t1", "#bd-t2", "#bd-t3"]):
        js.append(wipe_js(n, 12.9 + i * 0.2, 0.55))
    js.extend(spec_js)
    # orch.sh drops, table grows from it, highlights, collapses
    js.append('tl.fromTo("#bd-orch",{y:-90,opacity:0},{y:0,opacity:1,duration:0.5,ease:"back.out(1.6)"},20.2);')
    js.append('tl.fromTo("#bd-table",{scale:0.06,opacity:0},{scale:1,opacity:1,duration:0.7,ease:"expo.out"},20.9);')
    for r in range(len(TABLE) + 1):
        js.append('tl.fromTo("#bd-tr%d",{opacity:0},{opacity:1,duration:0.2,ease:"power2.out"},%.2f);' % (r, 21.2 + r * 0.1))
    for cell, t, models in (("code-1", 22.6, ["#bd-t1-m", "#bd-t2-m"]), ("doc-1", 23.8, ["#bd-t3-m"]), ("code-4", 25.0, [])):
        js.append('tl.to("#bd-cell-%s",{backgroundColor:"%s",color:"#FFFFFF",duration:0.12},%.2f);' % (cell, ACCENT, t))
        js.append('tl.to("#bd-cell-%s",{backgroundColor:"#FFE3D8",color:"%s",duration:0.2},%.2f);' % (cell, INK, t + 1.1))
        for m in models:
            js.append('tl.fromTo("%s",{opacity:0},{opacity:1,duration:0.15},%.2f);' % (m, t + 0.15))
    js.append('tl.to("#bd-table",{scale:0.06,opacity:0,duration:0.4,ease:"power3.in"},28.0);')
    # herdr rails
    for i in range(3):
        js.append(wire_js("#bd-r%d" % (i + 1), 31.0 + i * 0.25, 0.6))
        js.append('tl.fromTo("#bd-rl%d",{opacity:0},{opacity:1,duration:0.2},%.2f);' % (i + 1, 31.4 + i * 0.25))
    # laptop
    js.append(wipe_js("#bd-lap", 42.3, 0.6))
    js.append(lap_js)
    js.append('tl.to("#bd-lap-term",{opacity:0,duration:0.15},45.55);')
    # review
    js.append(wipe_js("#bd-rev", 51.6, 0.5))
    for i in range(3):
        js.append(wire_js("#bd-rp%d" % (i + 1), 52.0 + i * 0.12, 0.55))
    js.append('tl.fromTo("#bd-pass",{scale:1.5,opacity:0,rotation:-8},{scale:1,opacity:1,rotation:-8,duration:0.3,ease:"back.out(1.6)"},53.2);')
    # verify-law: 검증자 → 비판자 (REVISE loop / PASS → laws), 개발자 → 테스터 → 검증자 검토 (합격 / 불합격 loop)
    js.append(wipe_js("#bd-vv", 56.3, 0.5))
    js.append(arrow_js("#bd-vw1", 56.7, 0.35))
    js.append(wipe_js("#bd-vc", 57.0, 0.5))
    js.append(arrow_js("#bd-vw2", 57.5, 0.6))
    js.append('tl.fromTo("#bd-vl-revise",{opacity:0},{opacity:1,duration:0.2},57.9);')
    js.append(arrow_js("#bd-vw3", 58.4, 0.35))
    js.append('tl.fromTo("#bd-vl-pass",{opacity:0},{opacity:1,duration:0.2},58.5);')
    js.append('tl.fromTo("#bd-laws",{scale:0.6,opacity:0},{scale:1,opacity:1,duration:0.3,ease:"back.out(1.6)"},58.7);')
    js.append(wipe_js("#bd-vd", 59.4, 0.5))
    js.append(arrow_js("#bd-vw4", 59.8, 0.35))
    js.append(arrow_js("#bd-vw5", 59.8, 0.45))
    js.append('tl.fromTo("#bd-vl-plan",{opacity:0},{opacity:1,duration:0.2},60.0);')
    js.append(wipe_js("#bd-vx", 60.2, 0.5))
    js.append(arrow_js("#bd-vw6", 60.7, 0.35))
    js.append(wipe_js("#bd-vr", 61.0, 0.5))
    js.append(arrow_js("#bd-vw7", 61.9, 0.45))
    js.append('tl.fromTo("#bd-vl-ok",{opacity:0},{opacity:1,duration:0.2},62.1);')
    js.append(arrow_js("#bd-vw8", 62.6, 0.8))
    js.append('tl.fromTo("#bd-vl-fail",{opacity:0},{opacity:1,duration:0.2},63.2);')
    js.append('tl.to("#bd-laws",{backgroundColor:"%s",color:"#FFFFFF",duration:0.15},65.0);' % ACCENT)
    js.append('tl.fromTo("#bd-laws-n",{opacity:0},{opacity:1,duration:0.2},65.2);')
    # toggles for both
    js.append(wipe_js("#bd-cfg1", 68.4, 0.5))
    js.append('tl.to("#bd-knob1",{x:0,duration:0.25,ease:"power2.inOut"},69.3);')
    js.append('tl.to("#bd-track1",{backgroundColor:"#C9D0D8",duration:0.25},69.3);')
    js.append('tl.fromTo("#bd-cfg1-state",{opacity:0},{opacity:1,duration:0.15},69.5);')
    js.append(wipe_js("#bd-cfg2", 69.9, 0.5))
    js.append('tl.fromTo("#bd-cfg2-state",{opacity:0},{opacity:1,duration:0.15},70.6);')
    # merge
    js.append(wire_js("#bd-m0", 73.4, 0.4))
    js.append(wire_js("#bd-m1", 73.7, 0.6))
    js.append('tl.fromTo("#bd-mainlabel",{opacity:0},{opacity:1,duration:0.2},73.8);')
    for i in range(3):
        js.append('tl.fromTo("#bd-cm%d",{opacity:0,scale:0.6},{opacity:1,scale:1,duration:0.3,ease:"back.out(1.6)"},%.2f);' % (i, 74.2 + i * 0.35))
    js.append(caps_js)

    body = f"""<template>
<style>
{FONTS}
#root {{ position:absolute; inset:0; overflow:hidden; font-family:'Pretendard',sans-serif; color:{INK}; }}
#bd-ground {{ position:absolute; inset:0; background:{GROUND}; }}
#bd-grain {{ position:absolute; inset:0; background-image:{GRAIN}; opacity:.05; }}
#bd-cam {{ position:absolute; left:0; top:0; width:4000px; height:2400px; transform-origin:0 0; }}
.mono {{ font-family:'JetBrains Mono','Pretendard',monospace; }}
.card {{ position:absolute; background:{CARD}; border:3px solid {INK}; border-radius:16px; box-shadow:0 8px 0 rgba(21,32,43,.14); }}
#bd-wires {{ position:absolute; left:0; top:0; width:4000px; height:2400px; overflow:visible; }}
#bd-wires path {{ fill:none; stroke:{INK}; stroke-width:3; stroke-linecap:round; stroke-linejoin:round; }}
#bd-wires path.acc {{ stroke:{ACCENT}; stroke-width:5; }}
#bd-wires circle {{ fill:{INK}; }}
#bd-cond {{ left:140px; top:330px; width:460px; height:260px; padding:26px 30px; }}
#bd-cond .hd {{ font-size:34px; font-weight:700; display:flex; align-items:center; gap:14px; }}
#bd-cond .hd i {{ width:22px; height:22px; background:{ACCENT}; border-radius:5px; display:inline-block; }}
#bd-cond .sub {{ font-size:28px; color:{INK2}; margin-top:6px; font-weight:500; }}
#bd-prompt {{ margin-top:40px; font-size:34px; font-weight:600; color:{ACCENT}; white-space:nowrap; }}
#bd-prompt .gt {{ color:{INK}; margin-right:12px; }}
.task {{ width:430px; height:110px; padding:14px 22px; }}
.task .row1 {{ display:flex; gap:16px; align-items:baseline; font-size:34px; font-weight:700; }}
.task .tid {{ font-size:30px; color:{ACCENT}; }}
.task .row2 {{ font-size:28px; color:{INK2}; margin-top:6px; white-space:nowrap; }}
.task .model {{ color:{INK}; font-weight:700; }}
#bd-orch {{ position:absolute; left:684px; top:430px; width:152px; height:60px; background:{INK}; color:#fff; border-radius:30px;
            font-size:28px; display:flex; align-items:center; justify-content:center; }}
#bd-table {{ position:absolute; left:440px; top:150px; width:1080px; transform-origin:320px 310px; }}
#bd-table-in {{ background:{CARD}; border:3px solid {INK}; border-radius:16px; box-shadow:0 8px 0 rgba(21,32,43,.14); overflow:hidden; }}
.tr {{ display:flex; border-top:2px solid #D3D9E0; }}
.tr.th {{ border-top:none; background:{INK}; color:#fff; font-weight:700; }}
.tc {{ width:225px; height:80px; display:flex; align-items:center; padding:0 12px; font-size:28px; font-weight:600; white-space:nowrap; letter-spacing:-0.01em; }}
.tc.cat {{ width:180px; font-size:30px; color:{INK2}; }}
.th .tc.cat {{ color:#fff; }}
.tc.span4 {{ width:900px; }}
#bd-hw {{ left:1500px; top:110px; width:1100px; height:659px; overflow:hidden; padding:0; }}
#bd-hw .bar {{ height:40px; background:{INK}; color:#fff; font-size:28px; display:flex; align-items:center; padding:0 16px; gap:10px; }}
#bd-hw .bar b {{ width:12px; height:12px; border-radius:6px; background:#5B6675; display:inline-block; }}
#bd-hw .scr {{ position:absolute; left:0; top:40px; width:1100px; height:619px; background:#14161B; }}
#bd-hw video {{ position:absolute; left:0; top:0; width:1100px; height:619px; object-fit:cover; }}
#bd-hw-ph {{ position:absolute; left:0; top:40px; width:1100px; height:619px; background:{GROUND};
             border-top:3px dashed {INK2}; display:flex; align-items:center; justify-content:center;
             font-size:60px; font-weight:700; color:{INK2}; }}
.rlabel {{ position:absolute; font-size:34px; color:{INK}; background:{GROUND}; padding:0 6px; }}
#bd-lap {{ position:absolute; left:2800px; top:150px; width:880px; height:560px; }}
#bd-lap .bezel {{ position:absolute; left:60px; top:0; width:760px; height:470px; background:{INK}; border-radius:22px; }}
#bd-lap .screen {{ position:absolute; left:84px; top:24px; width:712px; height:401px; background:#14161B; overflow:hidden; }}
#bd-lap video {{ position:absolute; left:0; top:0; width:712px; height:401px; object-fit:cover; }}
#bd-lap .base {{ position:absolute; left:0; top:470px; width:880px; height:34px; background:{INK};
                 clip-path:polygon(4% 0,96% 0,100% 100%,0 100%); }}
#bd-lap .notch {{ position:absolute; left:380px; top:470px; width:120px; height:10px; background:#3A4654; border-radius:0 0 8px 8px; }}
#bd-lap-term {{ position:absolute; left:0; top:0; width:712px; height:401px; padding:28px; color:#D7DAE0; font-size:28px; line-height:1.5; }}
#bd-lap-term .ps {{ color:#98C379; }}
#bd-lap-term .cmd {{ color:{ACCENT}; word-break:break-all; }}
#bd-rev {{ left:2690px; top:790px; width:480px; height:126px; padding:16px 24px; }}
#bd-rev .t {{ font-size:34px; font-weight:700; }}
#bd-rev .s {{ font-size:34px; color:{INK2}; }}
#bd-pass {{ position:absolute; left:2950px; top:720px; padding:6px 22px; border:5px solid {ACCENT}; color:{ACCENT};
           font-family:'JetBrains Mono',monospace; font-size:44px; font-weight:700; border-radius:10px; background:{GROUND}; }}
.cfg {{ height:96px; padding:0 22px; display:flex; align-items:center; gap:22px; }}
.cfg .cmd {{ font-size:34px; white-space:nowrap; }}
.track {{ position:relative; width:84px; height:44px; border-radius:22px; background:{ACCENT}; flex:none; }}
.knob {{ position:absolute; left:4px; top:4px; width:36px; height:36px; border-radius:18px; background:#fff; border:2px solid {INK}; }}
.vcard {{ width:400px; height:120px; padding:14px 24px; }}
.vcard .t {{ font-size:36px; font-weight:700; }}
.vcard .s {{ font-size:32px; color:{INK2}; margin-top:4px; white-space:nowrap; }}
#bd-laws {{ position:absolute; padding:18px 26px; background:{CARD}; border:4px solid {ACCENT}; border-radius:14px; font-size:34px; font-weight:700; color:{INK}; }}
.vlabel {{ position:absolute; font-size:32px; font-weight:600; color:{INK2}; white-space:nowrap; background:{GROUND}; padding:0 8px; }}
.commit {{ position:absolute; display:flex; align-items:center; gap:14px; transform-origin:13px 50%; background:{GROUND}; padding-right:14px; }}
.commit .dot {{ width:26px; height:26px; border-radius:13px; flex:none; background:{ACCENT}; border:3px solid {INK}; }}
.commit .hash {{ font-size:34px; color:{INK2}; }}
.commit .msg {{ font-size:38px; font-weight:700; }}
#bd-mainlabel {{ position:absolute; left:1580px; top:1080px; font-size:38px; font-weight:700; }}
.cap {{ position:absolute; left:120px; top:888px; }}
.cap-in {{ display:inline-block; background:{CARD}; border:3px solid {INK}; border-radius:14px; box-shadow:0 8px 0 rgba(21,32,43,.14);
           padding:14px 30px 16px; font-size:58px; font-weight:700; letter-spacing:-0.02em; white-space:nowrap; }}
.cap .w {{ display:inline-block; }}
.cap .acc {{ color:{ACCENT}; }}
</style>
<div id="root" data-composition-id="board" data-width="1920" data-height="1080">
  <div id="bd-ground"></div>
  <div id="bd-grain"></div>
  <div id="bd-cam" data-layout-allow-overflow>
    <svg id="bd-wires" viewBox="0 0 4000 2400">
      <defs><marker id="ah" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0 0 L10 5 L0 10 z" style="fill:#15202B;stroke:none"/></marker></defs>
      <path id="bd-w0" d="M600 460 H760"/>
      <path id="bd-w1" d="M760 460 V305 H980"/>
      <path id="bd-w2" d="M760 460 H980"/>
      <path id="bd-w3" d="M760 460 V615 H980"/>
      <path id="bd-r1" d="M1720 769 V875 H2690"/>
      <path id="bd-r2" d="M2050 769 V845 H2690"/>
      <path id="bd-r3" d="M2380 769 V815 H2690"/>
      <path id="bd-rp1" class="acc" d="M1720 769 V875 H2690"/>
      <path id="bd-rp2" class="acc" d="M2050 769 V845 H2690"/>
      <path id="bd-rp3" class="acc" d="M2380 769 V815 H2690"/>
      <path id="bd-m0" d="M2900 916 V1138"/>
      <path id="bd-m1" d="M1580 1150 H3300"/>
      <path id="bd-vw1" d="M540 1360 H750"/>
      <path id="bd-vw2" d="M960 1300 V1240 H340 V1292"/>
      <path id="bd-vw3" d="M1160 1360 H1370"/>
      <path id="bd-vw4" d="M540 1660 H750"/>
      <path id="bd-vw5" d="M960 1420 V1592"/>
      <path id="bd-vw6" d="M1160 1660 H1370"/>
      <path id="bd-vw7" d="M1580 1600 V1428"/>
      <path id="bd-vw8" d="M1580 1720 V1800 H340 V1728"/>
    </svg>
    <div class="card" id="bd-cond">
      <div class="hd"><i></i>지휘자 Claude</div>
      <div class="sub">계획 · 분할 · 검증 · 병합</div>
      <div id="bd-prompt" class="mono"><span class="gt">&gt;</span>{cond_spans}</div>
    </div>
    {task_html}
    <div id="bd-orch" class="mono">orch.sh</div>
    {table_html()}
    <div class="card" id="bd-hw">
      <div class="bar"><b></b><b></b><b></b><span class="mono" data-layout-ignore>herdr · demo</span></div>
      <div class="scr">
        <video id="bd-v-hook" class="clip" src="assets/footage/herdr-hook.mp4" data-start="0" data-duration="5.5" data-track-index="3" muted playsinline></video>
        <video id="bd-v-work" class="clip" src="assets/footage/herdr-work.mp4" data-start="29" data-duration="49.8" data-track-index="3" muted playsinline></video>
      </div>
      <div id="bd-hw-ph">herdr</div>
    </div>
    <div class="rlabel mono" id="bd-rl1" style="left:1734px;top:790px">task/T1</div>
    <div class="rlabel mono" id="bd-rl2" style="left:2064px;top:782px">task/T2</div>
    <div class="rlabel mono" id="bd-rl3" style="left:2394px;top:775px">task/T3</div>
    <div id="bd-lap">
      <div class="bezel"></div>
      <div class="screen">
        <div id="bd-lap-term" class="mono"><span class="ps">me@laptop ~ %</span> <span class="cmd">{lap_spans}</span></div>
        <video id="bd-v-remote" class="clip" src="assets/footage/herdr-remote.mp4" data-start="45.7" data-duration="19.3" data-track-index="4" muted playsinline></video>
      </div>
      <div class="base"></div><div class="notch"></div>
    </div>
    <div class="card" id="bd-rev"><div class="t">리뷰어</div><div class="s mono">review → Fable high</div></div>
    <div id="bd-pass">PASS</div>
    <div class="card vcard" id="bd-vv" style="left:140px;top:1300px"><div class="t">검증자</div><div class="s mono">plans/T.md</div></div>
    <div class="card vcard" id="bd-vc" style="left:760px;top:1300px"><div class="t">비판자</div><div class="s mono">critic/T.md</div></div>
    <div id="bd-laws" class="mono" style="left:1380px;top:1312px">laws/L-001.md</div>
    <div id="bd-laws-n" class="vlabel" style="left:1380px;top:1218px">다음 과제는 법부터 쓴다</div>
    <div class="card vcard" id="bd-vd" style="left:140px;top:1600px"><div class="t">개발자</div><div class="s">검증안은 못 본다</div></div>
    <div class="card vcard" id="bd-vx" style="left:760px;top:1600px"><div class="t">테스터</div><div class="s mono">results/T.md</div></div>
    <div class="card vcard" id="bd-vr" style="left:1380px;top:1600px"><div class="t">검증자 검토</div><div class="s">합격 · 불합격</div></div>
    <div id="bd-vl-revise" class="vlabel mono" style="left:430px;top:1190px">REVISE · 최대 3회</div>
    <div id="bd-vl-pass" class="vlabel mono" style="left:1196px;top:1314px">PASS</div>
    <div id="bd-vl-plan" class="vlabel" style="left:978px;top:1484px">통과된 검증안</div>
    <div id="bd-vl-ok" class="vlabel" style="left:1598px;top:1484px">합격: 병합 + 법으로 승격</div>
    <div id="bd-vl-fail" class="vlabel" style="left:560px;top:1812px">불합격 → fail/T-r1.md · 보완 최대 3회</div>
    <div class="card cfg" id="bd-cfg1" style="left:140px;top:1900px"><span class="cmd mono">/herdr-config review off</span><div class="track" id="bd-track1"><div class="knob" id="bd-knob1"></div></div></div>
    <div id="bd-cfg1-state" class="vlabel" style="left:150px;top:2008px">리뷰어 끔</div>
    <div class="card cfg" id="bd-cfg2" style="left:860px;top:1900px"><span class="cmd mono">/herdr-config verify 4</span><div class="track" id="bd-track2"><div class="knob" id="bd-knob2"></div></div></div>
    <div id="bd-cfg2-state" class="vlabel" style="left:870px;top:2008px">verify-law는 코딩 4만</div>
    <div id="bd-mainlabel" class="mono">main</div>
    {commit_html}
  </div>
  {caps_html}
</div>
<script>
(function(){{
const tl = gsap.timeline({{ paused: true }});
gsap.set(["#bd-knob1","#bd-knob2"],{{x:40}});
gsap.set(["#bd-cond","#bd-t1","#bd-t2","#bd-t3","#bd-lap","#bd-rev","#bd-cfg1","#bd-cfg2","#bd-vv","#bd-vc","#bd-vd","#bd-vx","#bd-vr"],{{clipPath:"inset(0 100% 0 0)"}});
gsap.set(["#bd-laws","#bd-laws-n","#bd-vl-revise","#bd-vl-pass","#bd-vl-plan","#bd-vl-ok","#bd-vl-fail","#bd-cfg1-state","#bd-cfg2-state"],{{opacity:0}});
gsap.set(["#bd-orch","#bd-table","#bd-pass","#bd-t1-m","#bd-t2-m","#bd-t3-m","#bd-rl1","#bd-rl2","#bd-rl3","#bd-hw-ph"],{{opacity:0}});
gsap.set(".commit",{{opacity:0}});
gsap.set("#bd-mainlabel",{{opacity:0}});
gsap.set(".ch",{{opacity:0}});
{chr(10).join(js)}
window.__timelines["board"] = tl;
}})();
</script>
</template>
"""
    return body


def endcard():
    name = "herdr-orchestrate-kit"
    letters = "".join('<span class="l" id="ec-l%d">%s</span>' % (i, c) for i, c in enumerate(name))
    js = ['tl.fromTo("#ec-kicker",{opacity:0,filter:"blur(8px)"},{opacity:1,filter:"blur(0px)",duration:0.2},0.25);']
    js += ['tl.fromTo("#ec-l%d",{opacity:0.0,filter:"blur(4px)"},{opacity:1,filter:"blur(0px)",duration:0.12},%.3f);' % (i, 0.45 + i * 0.045)
           for i in range(len(name))]
    js.append('tl.fromTo("#ec-install",{clipPath:"inset(0 100% 0 0)"},{clipPath:"inset(0 0% 0 0)",duration:0.5,ease:"expo.out"},1.9);')
    js.append('tl.fromTo("#ec-os",{opacity:0,filter:"blur(6px)"},{opacity:1,filter:"blur(0px)",duration:0.2},2.6);')
    return f"""<template>
<style>
{FONTS}
#root {{ position:absolute; inset:0; overflow:hidden; font-family:'Pretendard',sans-serif; color:{INK}; }}
#ec-ground {{ position:absolute; inset:0; background:{GROUND}; }}
#ec-grain {{ position:absolute; inset:0; background-image:{GRAIN}; opacity:.05; }}
#ec-block {{ position:absolute; left:160px; top:330px; }}
#ec-kicker {{ font-size:40px; font-weight:600; color:{INK2}; }}
#ec-name {{ font-size:132px; font-weight:800; letter-spacing:-0.035em; color:{ACCENT}; margin-top:6px; white-space:nowrap; }}
#ec-install {{ display:inline-block; margin-top:34px; background:{INK}; color:#fff; border-radius:14px; padding:18px 30px;
               font-family:'JetBrains Mono',monospace; font-size:40px; }}
#ec-install .ps {{ color:#98C379; margin-right:14px; }}
#ec-os {{ margin-top:30px; font-size:40px; font-weight:700; }}
#ec-os span {{ color:{INK2}; font-weight:600; }}
</style>
<div id="root" data-composition-id="endcard" data-width="1920" data-height="1080">
  <div id="ec-ground"></div>
  <div id="ec-grain"></div>
  <div id="ec-block">
    <div id="ec-kicker">Claude Code 스킬 · herdr로 일꾼을 지휘한다</div>
    <div id="ec-name">{letters}</div>
    <div id="ec-install"><span class="ps">$</span>./install.sh</div>
    <div id="ec-os">맥 · 리눅스 · 윈도우 <span>— 설치 한 줄, 계정 하나면 끝</span></div>
  </div>
</div>
<script>
(function(){{
const tl = gsap.timeline({{ paused: true }});
{chr(10).join(js)}
window.__timelines["endcard"] = tl;
}})();
</script>
</template>
"""


def index():
    return f"""<!doctype html>
<html lang="ko">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=1920, height=1080" />
    <script src="https://cdn.jsdelivr.net/npm/gsap@3.15.0/dist/gsap.min.js"></script>
    <style>
      * {{ margin: 0; padding: 0; box-sizing: border-box; }}
      html, body {{ margin: 0; width: 1920px; height: 1080px; overflow: hidden; background: {GROUND}; }}
    </style>
  </head>
  <body>
    <div id="root" data-composition-id="main" data-start="0" data-duration="85.8" data-width="1920" data-height="1080">
      <div id="board" data-composition-id="board" data-composition-src="compositions/board.html"
           data-start="0" data-duration="78.8" data-track-index="1" data-track-kind="graphics" data-width="1920" data-height="1080"></div>
      <div id="endcard" data-composition-id="endcard" data-composition-src="compositions/endcard.html"
           data-start="78.8" data-duration="7" data-track-index="1" data-track-kind="graphics" data-width="1920" data-height="1080"></div>
      <audio id="soundtrack" class="clip" src="assets/audio/soundtrack.wav" data-start="0" data-duration="85.8" data-track-index="5" data-volume="1"></audio>
    </div>
    <script>
      window.__timelines["main"] = gsap.timeline({{ paused: true }});
    </script>
  </body>
</html>
"""


if __name__ == "__main__":
    os.makedirs(os.path.join(ROOT, "compositions"), exist_ok=True)
    open(os.path.join(ROOT, "index.html"), "w", encoding="utf-8").write(index())
    open(os.path.join(ROOT, "compositions", "board.html"), "w", encoding="utf-8").write(board())
    open(os.path.join(ROOT, "compositions", "endcard.html"), "w", encoding="utf-8").write(endcard())
    print("generated")
