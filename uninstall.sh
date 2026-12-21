#!/bin/sh
# Remove the KWin script and restore Meta+1..9 to their previous actions.
ID=instantdesktopswitch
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

state = {}
if os.path.exists(STATE_FILE):
    with open(STATE_FILE, encoding="utf-8") as f:
        state = json.load(f)

restored = []
for n in range(1, 10):
    meta = 0x10000000 + 0x30 + n
    instant_id = ["kwin", f"Instant Switch to Desktop {n}", "KWin", f"Instant Switch to Desktop {n} (no animation)"]
    try:
        cur = call_gv("shortcutKeys", gv_str_list([instant_id[0], instant_id[1], "", ""]))
    except subprocess.CalledProcessError:
        continue
    # Only give Meta+<n> back if this script had it.
    if not any(is_meta_key(item[0], meta) for item in cur):
        continue
    call_gv("setForeignShortcutKeys", gv_str_list(instant_id), "[([0,0,0,0],)]")

    if str(n) in state:
        targets = state[str(n)]
    else:
        targets = [["kwin", f"Switch to Desktop {n}", "KWin", f"Switch to Desktop {n}"]]

    for action_id in targets:
        try:
            existing = call_gv("shortcutKeys", gv_str_list([action_id[0], action_id[1], "", ""]))
            keys = [norm_seq(item[0]) for item in existing if not is_empty_key(item[0])]
            if not any(is_meta_key(s, meta) for s in keys):
                keys.append([meta, 0, 0, 0])
            call_gv("setForeignShortcutKeys", gv_str_list(action_id), format_keys(keys))
            restored.append(f"  Meta+{n} -> {action_id[0]}: {action_id[3]}")
        except subprocess.CalledProcessError:
            pass

if os.path.exists(STATE_FILE):
    os.remove(STATE_FILE)
    try:
        os.rmdir(os.path.dirname(STATE_FILE))
    except OSError:
        pass

if restored:
    print("Restored:")
    print("\n".join(restored))
PY
kwriteconfig6 --file kwinrc --group Plugins --key "${ID}Enabled" false
qdbus6 org.kde.KWin /KWin reconfigure
kpackagetool6 --type KWin/Script --remove "$ID"
echo "Removed. Instant Desktop Switch has been uninstalled."
