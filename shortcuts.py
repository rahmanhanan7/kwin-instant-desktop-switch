#!/usr/bin/env python3
"""Manage KGlobalAccel Meta+1..9 bindings for Instant Desktop Switch."""

import ast
import json
import os
import re
import subprocess
import sys
import time

ID = "instantdesktopswitch"
GV_RE = re.compile(r"""'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|(@[a-z(){}]+ )|\b(true|false)\b""")
BASE_CMD = [
    "gdbus",
    "call",
    "--session",
    "--dest",
    "org.kde.kglobalaccel",
    "--object-path",
    "/kglobalaccel",
    "--method",
]


def state_file_path():
    xdg = os.environ.get("XDG_STATE_HOME")
    base = xdg if (xdg and os.path.isabs(xdg)) else os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, ID, "replaced.json")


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


def meta_key(n):
    return 0x10000000 + 0x30 + n  # Meta+<n> as a Qt key code


def instant_action_id(n):
    return [
        "kwin",
        f"Instant Switch to Desktop {n}",
        "KWin",
        f"Instant Switch to Desktop {n} (no animation)",
    ]


def default_desktop_action_id(n):
    return ["kwin", f"Switch to Desktop {n}", "KWin", f"Switch to Desktop {n}"]


def parse_gv(out):
    def _repl(m):
        if m.group(1):
            return ""
        if m.group(2):
            return "True" if m.group(2) == "true" else "False"
        return m.group(0)

    cleaned = GV_RE.sub(_repl, out.strip())
    parsed = ast.literal_eval(cleaned)
    return parsed[0] if parsed else None


def call_gv(method, *args):
    out = subprocess.check_output(
        BASE_CMD + [f"org.kde.KGlobalAccel.{method}", *args],
        text=True,
    )
    return parse_gv(out)


def load_state(path):
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise ValueError(f"Expected JSON object in {path}")
    return data


def save_state(path, state):
    state_dir = os.path.dirname(path)
    os.makedirs(state_dir, exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, path)


def remove_state(path):
    if os.path.exists(path):
        os.remove(path)
        try:
            os.rmdir(os.path.dirname(path))
        except OSError:
            pass


def get_component_actions(comp_u, call=call_gv, cache=None):
    if cache is not None and comp_u in cache:
        return cache[comp_u]
    rows = call("allActionsForComponent", gv_str_list([comp_u, "", "", ""])) or []
    actions = {(row[0], row[1]) for row in rows if len(row) >= 2}
    if cache is not None:
        cache[comp_u] = actions
    return actions


def action_exists(comp_u, act_u, call=call_gv, cache=None):
    return (comp_u, act_u) in get_component_actions(comp_u, call=call, cache=cache)


def wait_for_actions(call=call_gv, timeout=5.0, interval=0.1):
    expected = {("kwin", instant_action_id(n)[1]) for n in range(1, 10)}
    deadline = time.monotonic() + timeout
    while True:
        actions = get_component_actions("kwin", call=call)
        if expected.issubset(actions):
            return True
        if time.monotonic() >= deadline:
            return False
        time.sleep(interval)


def cmd_install(state_path=None, call=call_gv, wait_timeout=5.0):
    if state_path is None:
        state_path = state_file_path()
    if not wait_for_actions(call=call, timeout=wait_timeout):
        print(
            "Error: Instant Switch actions were not registered in KGlobalAccel within "
            f"{wait_timeout:.1f}s. Existing shortcuts were left unchanged.",
            file=sys.stderr,
        )
        return 1

    state = load_state(state_path)
    assigned = []
    replaced_lines = []
    warnings = []
    dirty = False

    try:
        for n in range(1, 10):
            meta = meta_key(n)
            instant_id = instant_action_id(n)
            entries = call("globalShortcutsByKey", f"([{meta},0,0,0],)", "(0,)") or []

            already_ours = False
            others = []
            seen = set()
            for entry in entries:
                act_u, act_f, comp_u, comp_f = entry[0], entry[1], entry[2], entry[3]
                ctx_u = entry[4] if len(entry) > 4 else "default"
                if comp_u == "kwin" and act_u == instant_id[1]:
                    already_ours = True
                    continue
                if ctx_u not in ("", "default"):
                    warnings.append(
                        f"  Meta+{n} on {comp_u}: {act_f} uses context '{ctx_u}'; "
                        "KGlobalAccel D-Bus API may not preserve non-default contexts"
                    )
                key = (comp_u, act_u)
                if key not in seen:
                    seen.add(key)
                    others.append([comp_u, act_u, comp_f, act_f])

            had_key = str(n) in state
            prev_val = state.get(str(n))
            prev_dirty = dirty
            backups = []
            row_replaced = []

            try:
                if others:
                    for action_id in others:
                        cur_keys = call("shortcutKeys", gv_str_list([action_id[0], action_id[1], "", ""])) or []
                        orig = [norm_seq(item[0]) for item in cur_keys if not is_empty_key(item[0])]
                        keep = [s for s in orig if not is_meta_key(s, meta)]
                        call("setForeignShortcutKeys", gv_str_list(action_id), format_keys(keep))
                        backups.append((action_id, orig))
                        row_replaced.append(f"  Meta+{n} (was {action_id[0]}: {action_id[3]})")
                    state[str(n)] = others
                    dirty = True
                elif not already_ours and not had_key:
                    state[str(n)] = []
                    dirty = True

                if not (already_ours and not others):
                    call("setForeignShortcutKeys", gv_str_list(instant_id), f"[([{meta},0,0,0],)]")
            except Exception as exc:
                for action_id, orig in reversed(backups):
                    try:
                        call("setForeignShortcutKeys", gv_str_list(action_id), format_keys(orig))
                    except Exception as rb_exc:
                        print(
                            f"Warning: failed to roll back Meta+{n} on {action_id[0]}: "
                            f"{action_id[3]} ({rb_exc})",
                            file=sys.stderr,
                        )
                if had_key:
                    state[str(n)] = prev_val
                else:
                    state.pop(str(n), None)
                dirty = prev_dirty
                raise exc

            replaced_lines.extend(row_replaced)
            assigned.append(f"Meta+{n}")
    finally:
        if dirty:
            save_state(state_path, state)

    print("Installed. Instant switching on:", " ".join(assigned))
    if replaced_lines:
        print("Replaced:")
        print("\n".join(replaced_lines))
    if warnings:
        print("Warnings:", file=sys.stderr)
        print("\n".join(warnings), file=sys.stderr)
    return 0


def cmd_uninstall(state_path=None, call=call_gv):
    if state_path is None:
        state_path = state_file_path()
    had_state_file = os.path.exists(state_path)
    state = load_state(state_path)
    remaining_state = {k: v for k, v in state.items() if k not in {str(i) for i in range(1, 10)}}
    comp_cache = {}
    restored = []
    skipped = []
    kept = []
    errors = []

    for n in range(1, 10):
        key_str = str(n)
        meta = meta_key(n)
        instant_id = instant_action_id(n)
        has_instant = action_exists("kwin", instant_id[1], call=call, cache=comp_cache)

        holds_meta = False
        if has_instant:
            try:
                cur = call("shortcutKeys", gv_str_list([instant_id[0], instant_id[1], "", ""])) or []
                holds_meta = any(is_meta_key(item[0], meta) for item in cur)
            except subprocess.CalledProcessError as exc:
                errors.append(f"  Meta+{n}: failed to read current shortcut ({exc})")
                if key_str in state and state[key_str]:
                    remaining_state[key_str] = state[key_str]
                continue

        if not holds_meta:
            if key_str in state and state[key_str]:
                saved_keys = {(a[0], a[1]) for a in state[key_str] if len(a) >= 2}
                try:
                    holders = call("globalShortcutsByKey", f"([{meta},0,0,0],)", "(0,)") or []
                except subprocess.CalledProcessError:
                    holders = []
                already_back = any((h[2], h[0]) in saved_keys for h in holders if len(h) >= 3)
                if not already_back:
                    remaining_state[key_str] = state[key_str]
                    kept.append(
                        f"  Meta+{n}: instant shortcut was changed or cleared; "
                        "saved binding kept in state file"
                    )
        else:
            try:
                call("setForeignShortcutKeys", gv_str_list(instant_id), "[([0,0,0,0],)]")
            except subprocess.CalledProcessError as exc:
                errors.append(f"  Meta+{n}: failed to clear instant shortcut ({exc})")
                if key_str in state:
                    remaining_state[key_str] = state[key_str]
                continue

            if key_str in state:
                targets = state[key_str]
            else:
                targets = [default_desktop_action_id(n)]

            existing_targets = [
                a for a in targets
                if len(a) >= 4 and action_exists(a[0], a[1], call=call, cache=comp_cache)
            ]
            missing_targets = [
                a for a in targets
                if not (len(a) >= 4 and action_exists(a[0], a[1], call=call, cache=comp_cache))
            ]
            for action_id in missing_targets:
                label = f"{action_id[0]}: {action_id[3]}" if len(action_id) >= 4 else repr(action_id)
                skipped.append(f"  Meta+{n} -> {label} (action no longer exists)")

            if existing_targets:
                if len(existing_targets) > 1:
                    extra = ", ".join(f"{a[0]}: {a[3]}" for a in existing_targets[1:])
                    skipped.append(
                        f"  Meta+{n}: multiple saved actions found; restored first only "
                        f"(skipped: {extra})"
                    )
                action_id = existing_targets[0]
                try:
                    existing = call("shortcutKeys", gv_str_list([action_id[0], action_id[1], "", ""])) or []
                    keys = [norm_seq(item[0]) for item in existing if not is_empty_key(item[0])]
                    if not any(is_meta_key(s, meta) for s in keys):
                        keys.append([meta, 0, 0, 0])
                    call("setForeignShortcutKeys", gv_str_list(action_id), format_keys(keys))
                    restored.append(f"  Meta+{n} -> {action_id[0]}: {action_id[3]}")
                except subprocess.CalledProcessError as exc:
                    errors.append(f"  Meta+{n} -> {action_id[0]}: {action_id[3]} ({exc})")
                    remaining_state[key_str] = targets

        if has_instant:
            try:
                call("unregister", gv_str("kwin"), gv_str(instant_id[1]))
            except subprocess.CalledProcessError as exc:
                errors.append(f"  Meta+{n}: failed to unregister {instant_id[1]} ({exc})")

    if remaining_state:
        save_state(state_path, remaining_state)
    elif had_state_file:
        remove_state(state_path)

    if restored:
        print("Restored:")
        print("\n".join(restored))
    if skipped:
        print("Skipped:")
        print("\n".join(skipped))
    if kept:
        print(f"Kept ({state_path}):")
        print("\n".join(kept))
    if errors:
        print("Errors:", file=sys.stderr)
        print("\n".join(errors), file=sys.stderr)
        return 1
    return 0


def main(argv=None):
    args = sys.argv[1:] if argv is None else argv
    if len(args) != 1 or args[0] not in ("install", "uninstall"):
        print(f"Usage: {sys.argv[0]} {{install|uninstall}}", file=sys.stderr)
        return 2
    if args[0] == "install":
        return cmd_install()
    return cmd_uninstall()


if __name__ == "__main__":
    raise SystemExit(main())
