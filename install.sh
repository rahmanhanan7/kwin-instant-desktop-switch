#!/bin/sh
# Install the KWin script and move Meta+1..9 to the instant-switch actions.
set -e
cd "$(dirname "$0")"
ID=instantdesktopswitch

if kpackagetool6 --type KWin/Script --show "$ID" >/dev/null 2>&1; then
    kpackagetool6 --type KWin/Script --upgrade package
else
    kpackagetool6 --type KWin/Script --install package
fi
kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" true
qdbus6 org.kde.KWin /KWin reconfigure
sleep 1

python3 - <<'PY'
import ast, json, os, re, subprocess

ID = "instantdesktopswitch"
STATE_FILE = os.path.join(
    os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state"),
    ID,
    "replaced.json",
)
GV_RE = re.compile(r"""'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|(@[a-z(){}]+ )""")
BASE_CMD = [
    "gdbus", "call", "--session",
    "--dest", "org.kde.kglobalaccel",
    "--object-path", "/kglobalaccel",
    "--method",
]

def gv_str(s):
    return (
        "'"
        + s.replace("\\", "\\\\")
           .replace("'", "\\'")
           .replace("\n", "\\n")
           .replace("\r", "\\r")
           .replace("\t", "\\t")
        + "'"
    )

def gv_str_list(items):
    return "[" + ",".join(gv_str(s) for s in items) + "]"

def norm_seq(seq):
    return (list(seq) + [0, 0, 0, 0])[:4]

def is_meta_key(seq, meta):
    return norm_seq(seq) == [meta, 0, 0, 0]

def is_empty_key(seq):
    return all(k == 0 for k in seq)

def format_keys(seqs):
    if not seqs:
        return "[([0,0,0,0],)]"
    return "[" + ",".join(f"([{','.join(map(str, s))}],)" for s in seqs) + "]"

def call_gv(method, *args):
    out = subprocess.check_output(BASE_CMD + [f"org.kde.KGlobalAccel.{method}", *args], text=True)
    cleaned = GV_RE.sub(lambda m: "" if m.group(1) else m.group(0), out.strip())
    parsed = ast.literal_eval(cleaned)
    return parsed[0] if parsed else None

def save_state(state):
    state_dir = os.path.dirname(STATE_FILE)
    os.makedirs(state_dir, exist_ok=True)
    tmp = STATE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, STATE_FILE)

state = {}
if os.path.exists(STATE_FILE):
    with open(STATE_FILE, encoding="utf-8") as f:
        state = json.load(f)

assigned = []
replaced_lines = []
dirty = False
try:
    for n in range(1, 10):
        meta = 0x10000000 + 0x30 + n   # Meta+<n> as a Qt key code
        entries = call_gv("globalShortcutsByKey", f"([{meta},0,0,0],)", "(0,)")
        instant_id = ["kwin", f"Instant Switch to Desktop {n}", "KWin", f"Instant Switch to Desktop {n} (no animation)"]

        already_ours = False
        others = []
        seen = set()
        for entry in entries:
            act_u, act_f, comp_u, comp_f = entry[0], entry[1], entry[2], entry[3]
            if comp_u == "kwin" and act_u == instant_id[1]:
                already_ours = True
                continue
            key = (comp_u, act_u)
            if key not in seen:
                seen.add(key)
                others.append([comp_u, act_u, comp_f, act_f])

        if others:
            state[str(n)] = others
            dirty = True
            for action_id in others:
                cur_keys = call_gv("shortcutKeys", gv_str_list([action_id[0], action_id[1], "", ""]))
                keep = [
                    norm_seq(item[0])
                    for item in cur_keys
                    if not is_empty_key(item[0]) and not is_meta_key(item[0], meta)
                ]
                call_gv("setForeignShortcutKeys", gv_str_list(action_id), format_keys(keep))
                replaced_lines.append(f"  Meta+{n} (was {action_id[0]}: {action_id[3]})")
        elif not already_ours:
            state[str(n)] = []
            dirty = True

        call_gv("setForeignShortcutKeys", gv_str_list(instant_id), f"[([{meta},0,0,0],)]")
        assigned.append(f"Meta+{n}")
finally:
    if dirty:
        save_state(state)

print("Installed. Instant switching on:", " ".join(assigned))
if replaced_lines:
    print("Replaced:")
    print("\n".join(replaced_lines))
PY
exit 0
