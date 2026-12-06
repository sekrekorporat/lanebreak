#!/usr/bin/env python3
"""LANEBREAK round 11 (spec 11 MAIN 1 step 1): pace sheet of full demo takes.

usage: pace_sheet.py <out dir> [--before <log> ...] [--title TEXT]
Reads every <out dir>/*.log (one full take each; first line "# take <name> rev <rev> args <args> start ..."),
optional "before" logs (earlier rounds, marked as such), and writes <out dir>/pace_sheet.md (one row per take) and
<out dir>/pace_sheet.jpg (one horizontal timeline per take, 0-45 min, milestone marks per team, 20-35 min band shaded).
Milestones come from the [pace] lines (team = the team that reached it); for logs without [pace] lines (rounds <= 10)
they are derived from [obj] / [end] lines the same way.
"""
import os, re, sys, glob

EVS = ["first_bulwark", "first_colossus", "gate_open", "first_wardstone", "phase2", "end"]
SHORT = {"first_bulwark": "B", "first_colossus": "C", "gate_open": "G", "first_wardstone": "W", "phase2": "P", "end": "E"}
TEAMS = ["Covenant", "Hollow"]


def parse(path, label=None):
    txt = open(path, errors="replace").read().splitlines()
    r = {"path": path, "name": label or os.path.basename(path)[:-4], "args": "", "rev": "", "pace": {}, "end": None,
         "winner": "", "obj": {t: 0 for t in TEAMS}, "ring_in": {t: 0 for t in TEAMS}, "p2_hero": None,
         "stuck": 0, "idle_max": None, "last_t": 0.0, "push_calls": 0, "soften": 0, "demo_end": None}
    gates = {}  # (losing team, lane) -> count of gatewardens down
    for ln in txt:
        if ln.startswith("# take ") or ln.startswith("start "):
            m = re.search(r"rev (\S+)", ln)
            if m: r["rev"] = m.group(1)
            m = re.search(r"args (.*?)( start|$)", ln)
            if m: r["args"] = m.group(1).strip()
        m = re.match(r"\[pace\] (\w+) team=(\w+) t=([\d.]+)", ln)
        if m and m.group(1) in EVS:
            r["pace"].setdefault((m.group(1), m.group(2)), float(m.group(3)))
        m = re.match(r"\[pace\] phase2_dmg team=\w+ hero=(\d+)%", ln)
        if m: r["p2_hero"] = int(m.group(1))
        if ln.startswith("[pace] soften"): r["soften"] += 1
        m = re.match(r"\[obj\] (Covenant|Hollow) (Bulwark|Colossus|Gatewarden|Wardstone)(?: (\w+))? down t=([\d.]+)", ln)
        if m:
            lose, kind, lane, t = m.group(1), m.group(2), m.group(3), float(m.group(4))
            win = TEAMS[1 - TEAMS.index(lose)]
            r["obj"][win] += 1
            ev = {"Bulwark": "first_bulwark", "Colossus": "first_colossus", "Wardstone": "first_wardstone"}.get(kind)
            if kind == "Gatewarden":
                gates[(lose, lane)] = gates.get((lose, lane), 0) + 1
                if gates[(lose, lane)] == 2: ev = "gate_open"
            if ev: r["pace"].setdefault((ev, win), t)   # derived (only if no [pace] line came first)
        m = re.match(r"\[obj\] keystone phase2 team=(\w+) t=(\d+):(\d+)", ln)
        if m:
            win = TEAMS[1 - TEAMS.index(m.group(1))]
            r["pace"].setdefault(("phase2", win), int(m.group(2)) * 60 + int(m.group(3)))
        m = re.match(r"\[end\] winner=(\w+) t=(\d+):(\d+)", ln)
        if m:
            r["winner"] = m.group(1); r["end"] = int(m.group(2)) * 60 + int(m.group(3))
            r["pace"].setdefault(("end", m.group(1)), float(r["end"]))
        m = re.match(r"\[siege\] ring_in team=(\w+)", ln)
        if m: r["ring_in"][m.group(1)] = r["ring_in"].get(m.group(1), 0) + 1
        if ln.startswith("[stuck]"): r["stuck"] += 1
        if ln.startswith("[bot] push_call"): r["push_calls"] += 1
        m = re.match(r"\[idle\] ([\d.]+) s total.*\| (.*)", ln)
        if m:
            vals = [float(x) for x in re.findall(r"([\d.]+) s", m.group(2))]
            r["idle_max"] = max(vals) if vals else 0.0
        m = re.match(r"\[demo\] t=([\d.]+)", ln)
        if m: r["last_t"] = max(r["last_t"], float(m.group(1)))
        m = re.match(r"\[push\] t=(\d+):(\d+)", ln)
        if m: r["last_t"] = max(r["last_t"], int(m.group(1)) * 60 + int(m.group(2)))
        if ln.startswith("exit "): r["demo_end"] = ln
    return r


def fmt(t):
    return "–" if t is None else "%d:%02d" % (int(t) // 60, int(t) % 60)


def main():
    a = sys.argv[1:]
    if not a:
        print(__doc__); sys.exit(2)
    out = a[0]
    before = []
    title = "LANEBREAK round 11 — 5 full takes"
    i = 1
    while i < len(a):
        if a[i] == "--before": before.append(a[i + 1]); i += 2
        elif a[i] == "--title": title = a[i + 1]; i += 2
        else: i += 1
    takes = [parse(p) for p in sorted(glob.glob(os.path.join(out, "*.log")))]
    bef = [parse(p, "BEFORE " + p.split("/")[-2] + "/" + os.path.basename(p)[:-4]) for p in before if os.path.exists(p)]
    rows = bef + takes
    L = ["# " + title, "",
         "Milestones per team (team that reached it), game time m:ss. Band: first Bulwark 3:45-7:00, first Colossus 8:00-13:00, "
         "gate open 12:00-18:00, first Wardstone 15:00-22:00, phase 2 18:00-30:00, end 20:00-35:00. "
         "Running takes show the game time reached so far.", ""]
    hdr = "| take | args | " + " | ".join("%s C/H" % SHORT[e] for e in EVS) + " | winner | end | obj C/H | ring_in C/H | p2 hero % | stuck | idle max | push calls | reached |"
    L += [hdr, "|" + "---|" * (hdr.count("|") - 1)]
    for r in rows:
        cells = ["%s / %s" % (fmt(r["pace"].get((e, "Covenant"))), fmt(r["pace"].get((e, "Hollow")))) for e in EVS]
        L.append("| %s | %s | %s | %s | %s | %d / %d | %d / %d | %s | %d | %s | %d | %s |" % (
            r["name"], r["args"], " | ".join(cells), r["winner"] or "–", fmt(r["end"]), r["obj"]["Covenant"], r["obj"]["Hollow"],
            r["ring_in"]["Covenant"], r["ring_in"]["Hollow"], "–" if r["p2_hero"] is None else r["p2_hero"], r["stuck"],
            "–" if r["idle_max"] is None else "%.1f" % r["idle_max"], r["push_calls"], fmt(r["last_t"]) + (" (done)" if (r["demo_end"] or r["idle_max"] is not None) else " (running)")))
    # acceptance (takes only)
    ended = [r for r in takes if r["end"] is not None]
    inband = [r for r in ended if 1200 <= r["end"] <= 2100]
    fb = [r for r in takes if any(225 <= (r["pace"].get(("first_bulwark", t)) or -1) <= 420 for t in TEAMS)
          and min([x for x in [r["pace"].get(("first_bulwark", t)) for t in TEAMS] if x is not None] or [9e9]) >= 225]
    go = [r for r in takes if min([x for x in [r["pace"].get(("gate_open", t)) for t in TEAMS] if x is not None] or [9e9]) <= 1080]
    L += ["", "## Acceptance (spec 11 MAIN 1, takes only, %d takes, %d finished)" % (len(takes), sum(1 for r in takes if r["demo_end"])),
          "- [end] between 20:00 and 35:00: **%d of %d** (want >= 4 of 5); reached 45:00 without an end: %d" % (
              len(inband), len(takes), sum(1 for r in takes if r["end"] is None and r["last_t"] >= 2690)),
          "- first Bulwark (earliest of both teams) 3:45-7:00: **%d of %d**; first gate open <= 18:00: **%d of %d**" % (len(fb), len(takes), len(go), len(takes)),
          "- ended takes with >= 1 ring_in and phase-2 hero share >= 50 %%: **%d of %d**" % (
              sum(1 for r in ended if sum(r["ring_in"].values()) >= 1 and (r["p2_hero"] or 0) >= 50), len(ended)),
          "- winners: %s" % (", ".join(r["winner"] for r in ended) or "–"),
          "- [stuck] per take: %s; idle max per take: %s" % (", ".join(str(r["stuck"]) for r in takes),
                                                         ", ".join("–" if r["idle_max"] is None else "%.1f" % r["idle_max"] for r in takes)),
          "", "Abilities' share of phase-2 damage is not split out in the logs (hero = gun + abilities)."]
    open(os.path.join(out, "pace_sheet.md"), "w").write("\n".join(L) + "\n")
    try:
        draw(rows, os.path.join(out, "pace_sheet.jpg"), title)
    except Exception as e:  # pragma: no cover
        print("image failed:", e)
    print("\n".join(L))


def draw(rows, path, title):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    n = max(1, len(rows))
    fig, ax = plt.subplots(figsize=(12.8, 1.0 + 0.62 * n), dpi=100)
    ax.axvspan(20, 35, color="#d9f2d9", zorder=0)
    ax.text(27.5, n - 0.35, "end band 20-35 min", ha="center", va="bottom", fontsize=8, color="#2f6f2f")
    col = {"Covenant": "#2f7fe0", "Hollow": "#e0452f"}
    for i, r in enumerate(rows):
        y = n - 1 - i
        ax.plot([0, min(45, r["last_t"] / 60.0)], [y, y], color="#999", lw=2, zorder=1)
        for t in TEAMS:
            dy = 0.14 if t == "Covenant" else -0.14
            for e in EVS:
                v = r["pace"].get((e, t))
                if v is None: continue
                x = v / 60.0
                ax.plot([x], [y + dy], marker="o" if e != "end" else "*", ms=7 if e != "end" else 15, color=col[t], zorder=3)
                ax.text(x, y + dy + (0.1 if dy > 0 else -0.24), SHORT[e], fontsize=7, ha="center", color=col[t])
        lab = r["name"] + ("  " + r["winner"] + " " + fmt(r["end"]) if r["end"] else "  no end (" + fmt(r["last_t"]) + ")")
        ax.text(-0.5, y, lab, ha="right", va="center", fontsize=8)
    ax.set_xlim(0, 45); ax.set_ylim(-0.7, n - 0.1)
    ax.set_yticks([]); ax.set_xticks(range(0, 46, 5)); ax.set_xlabel("game minutes  (blue = Covenant, red = Hollow; B C G W P E = Bulwark, Colossus, gate open, Wardstone, phase 2, end)")
    ax.set_title(title, fontsize=10)
    plt.subplots_adjust(left=0.30, right=0.98, top=0.88, bottom=0.18 if n < 6 else 0.1)
    fig.savefig(path, pil_kwargs={"quality": 88})


if __name__ == "__main__":
    main()
