#!/usr/bin/env python3
"""Drive docscan's TUI in a pseudo-terminal, replay keystrokes and render screens.

Used for the end-to-end test (tests/e2e.sh) and to regenerate the README screenshots.
Pure standard library: a tiny ANSI/VT renderer that understands what docscan emits
(cursor positioning, 256-colour SGR, erase line/screen).

    tools/tui_driver.py SCRIPT.json [--svg-dir DIR] [--text]

SCRIPT.json: {"cmd": [...], "cols": 80, "rows": 32, "env": {...},
              "steps": [{"wait": 2.0}, {"keys": "\\r"}, {"snap": "idle"}, ...]}
"""
import json, os, pty, re, select, signal, struct, sys, time, fcntl, termios

# xterm 256-colour palette
def _pal():
    base = ["#000000", "#cd0000", "#00cd00", "#cdcd00", "#0000ee", "#cd00cd", "#00cdcd", "#e5e5e5",
            "#7f7f7f", "#ff0000", "#00ff00", "#ffff00", "#5c5cff", "#ff00ff", "#00ffff", "#ffffff"]
    lv = [0, 95, 135, 175, 215, 255]
    cube = [f"#{lv[r]:02x}{lv[g]:02x}{lv[b]:02x}" for r in range(6) for g in range(6) for b in range(6)]
    gray = [f"#{8 + 10 * i:02x}{8 + 10 * i:02x}{8 + 10 * i:02x}" for i in range(24)]
    return base + cube + gray
PAL = _pal()
DEF_FG, DEF_BG = "#d0d0d0", "#1c1c1c"
# box-drawing glyph -> (up, down, left, right)
BOX = {"│": (1, 1, 0, 0), "─": (0, 0, 1, 1), "┌": (0, 1, 0, 1), "┐": (0, 1, 1, 0), "└": (1, 0, 0, 1),
       "┘": (1, 0, 1, 0), "╭": (0, 1, 0, 1), "╮": (0, 1, 1, 0), "╰": (1, 0, 0, 1), "╯": (1, 0, 1, 0)}


class Screen:
    def __init__(self, cols, rows):
        self.cols, self.rows = cols, rows
        self.clear()
        self.y = self.x = 0
        self.fg, self.bg, self.bold = None, None, False
        self.buf = ""

    def clear(self):
        self.cells = [[(" ", None, None, False) for _ in range(self.cols)] for _ in range(self.rows)]

    def feed(self, data: str):
        self.buf += data
        s, i, n = self.buf, 0, len(self.buf)
        while i < n:
            c = s[i]
            if c == "\x1b":
                if i + 1 >= n:
                    break
                nx = s[i + 1]
                if nx == "[":
                    m = re.compile(r"\[([0-9;?<]*)([@-~])").match(s, i + 1)
                    if not m:
                        break
                    self.csi(m.group(1), m.group(2))
                    i = m.end()
                    continue
                if nx == "]":
                    end = s.find("\a", i)
                    if end < 0:
                        break
                    i = end + 1
                    continue
                i += 2
                continue
            if c == "\r":
                self.x = 0
            elif c == "\n":
                self.y = min(self.y + 1, self.rows - 1)
            elif c >= " ":
                if 0 <= self.y < self.rows and 0 <= self.x < self.cols:
                    self.cells[self.y][self.x] = (c, self.fg, self.bg, self.bold)
                self.x += 1
            i += 1
        self.buf = s[i:]

    def csi(self, params, final):
        if params.startswith("?"):
            return
        ps = [int(p) if p.isdigit() else 0 for p in params.split(";")] if params else []
        if final == "H":
            r = ps[0] if ps else 1
            c = ps[1] if len(ps) > 1 else 1
            self.y, self.x = max(r, 1) - 1, max(c, 1) - 1
        elif final == "J":
            if (ps[0] if ps else 0) == 2:
                self.clear()
        elif final == "K":
            if 0 <= self.y < self.rows:
                for x in range(max(self.x, 0), self.cols):
                    self.cells[self.y][x] = (" ", None, self.bg, False)
        elif final == "m":
            ps = ps or [0]
            j = 0
            while j < len(ps):
                p = ps[j]
                if p == 0:
                    self.fg, self.bg, self.bold = None, None, False
                elif p == 1:
                    self.bold = True
                elif p in (38, 48) and j + 2 < len(ps) and ps[j + 1] == 5:
                    if p == 38:
                        self.fg = ps[j + 2]
                    else:
                        self.bg = ps[j + 2]
                    j += 2
                elif p == 39:
                    self.fg = None
                elif p == 49:
                    self.bg = None
                j += 1

    def text(self):
        return "\n".join("".join(c[0] for c in row).rstrip() for row in self.cells)

    def svg(self, title="docscan"):
        cw, ch, pad, bar = 9.0, 19.0, 18, 34
        w = int(self.cols * cw + 2 * pad)
        h = int(self.rows * ch + 2 * pad + bar)
        out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">',
               "<style>text{font-family:'JetBrains Mono','DejaVu Sans Mono',Menlo,Consolas,monospace;"
               "font-size:15px;white-space:pre}</style>",
               f'<rect width="{w}" height="{h}" rx="10" fill="{DEF_BG}"/>',
               f'<rect width="{w}" height="{bar}" rx="10" fill="#2b2b2b"/><rect y="{bar - 10}" width="{w}" height="10" fill="#2b2b2b"/>',
               '<circle cx="20" cy="17" r="6" fill="#ff5f57"/><circle cx="40" cy="17" r="6" fill="#febc2e"/>'
               '<circle cx="60" cy="17" r="6" fill="#28c840"/>',
               f'<text x="{w / 2}" y="22" fill="#9a9a9a" text-anchor="middle" style="font-size:13px">{title}</text>']
        for y, row in enumerate(self.cells):
            ty = pad + bar + y * ch
            x = 0
            while x < self.cols:  # background runs
                bg = row[x][2]
                x2 = x
                while x2 < self.cols and row[x2][2] == bg:
                    x2 += 1
                if bg is not None:
                    out.append(f'<rect x="{pad + x * cw:.1f}" y="{ty:.1f}" width="{(x2 - x) * cw + 0.6:.1f}" '
                               f'height="{ch + 0.6:.1f}" fill="{PAL[bg]}"/>')
                x = x2
            for x, (c, fg, bg, bold) in enumerate(row):
                if c == " ":
                    continue
                if c in "█▏▎▍▌▋▊▉":  # draw block glyphs as rects: fonts render them inconsistently
                    frac = 1.0 if c == "█" else (" ▏▎▍▌▋▊▉".index(c)) / 8
                    out.append(f'<rect x="{pad + x * cw:.1f}" y="{ty:.1f}" width="{cw * frac + 0.6:.1f}" '
                               f'height="{ch + 0.6:.1f}" fill="{PAL[fg] if fg is not None else DEF_FG}"/>')
                    continue
                if c in BOX:  # box drawing as lines, so borders are continuous at any line height
                    up, down, left, right = BOX[c]
                    col = PAL[fg] if fg is not None else DEF_FG
                    cx, cy = pad + x * cw + cw / 2, ty + ch / 2
                    x0, x1 = (pad + x * cw if left else cx), (pad + (x + 1) * cw if right else cx)
                    y0, y1 = (ty if up else cy), (ty + ch if down else cy)
                    if left or right:
                        out.append(f'<line x1="{x0:.1f}" y1="{cy:.1f}" x2="{x1:.1f}" y2="{cy:.1f}" stroke="{col}" stroke-width="1.2"/>')
                    if up or down:
                        out.append(f'<line x1="{cx:.1f}" y1="{y0:.1f}" x2="{cx:.1f}" y2="{y1:.1f}" stroke="{col}" stroke-width="1.2"/>')
                    continue
                esc = c.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
                weight = ' font-weight="bold"' if bold else ""
                out.append(f'<text x="{pad + x * cw:.1f}" y="{ty + 14.5:.1f}" textLength="{cw:.1f}" '
                           f'fill="{PAL[fg] if fg is not None else DEF_FG}"{weight}>{esc}</text>')
        out.append("</svg>")
        return "\n".join(out)


def run(script, svg_dir=None, show_text=False):
    cols, rows = script.get("cols", 80), script.get("rows", 32)
    env = dict(os.environ, TERM="xterm-256color", **script.get("env", {}))
    for k in script.get("unset", []):
        env.pop(k, None)
    pid, fd = pty.fork()
    if pid == 0:
        os.execvpe(script["cmd"][0], script["cmd"], env)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))
    os.kill(pid, signal.SIGWINCH)
    scr = Screen(cols, rows)
    snaps = {}

    def pump(seconds):
        end = time.time() + seconds
        while True:
            left = end - time.time()
            if left <= 0:
                return True
            r, _, _ = select.select([fd], [], [], left)
            if r:
                try:
                    data = os.read(fd, 65536)
                except OSError:
                    return False
                if not data:
                    return False
                scr.feed(data.decode("utf-8", "replace"))

    alive = True
    timeouts = []
    for st in script["steps"]:
        if "wait" in st:
            alive = pump(st["wait"]) and alive
        if "until" in st:  # wait for text to appear on screen (robust on slow/loaded machines)
            end = time.time() + st.get("timeout", 30)
            while st["until"] not in scr.text() and time.time() < end and alive:
                alive = pump(0.1) and alive
            if st["until"] not in scr.text():
                timeouts.append(st["until"])
                print(f"timeout waiting for {st['until']!r}", file=sys.stderr)
        if "keys" in st:
            os.write(fd, st["keys"].encode())
            alive = pump(st.get("after", 0.4)) and alive
        if "snap" in st:
            snaps[st["snap"]] = scr.text()
            if show_text:
                print(f"===== {st['snap']} =====\n{scr.text()}\n")
            if svg_dir and st.get("svg"):
                with open(os.path.join(svg_dir, st["svg"]), "w") as fh:
                    fh.write(scr.svg(st.get("title", "docscan")))
    status = -1
    end = time.time() + 15  # give the program time to exit on its own
    while time.time() < end:
        pump(0.2)
        done, st_ = os.waitpid(pid, os.WNOHANG)
        if done:
            status = os.waitstatus_to_exitcode(st_)
            break
    else:
        os.kill(pid, signal.SIGTERM)
        os.waitpid(pid, 0)
    if timeouts and status == 0:
        status = 1
    return snaps, status


if __name__ == "__main__":
    args = sys.argv[1:]
    svg_dir = args[args.index("--svg-dir") + 1] if "--svg-dir" in args else None
    with open(args[0]) as fh:
        sc = json.load(fh)
    snaps, status = run(sc, svg_dir, "--text" in args)
    out = os.environ.get("SNAPS_JSON")
    if out:
        with open(out, "w") as fh:
            json.dump({"snaps": snaps, "status": status}, fh, ensure_ascii=False, indent=1)
    sys.exit(0 if status in (0,) else 1)
