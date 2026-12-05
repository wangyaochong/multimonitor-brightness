#!/usr/bin/env python3
import json
import os
import re
import shutil
import subprocess
import sys
import time

CONFIG_DIR = os.path.expanduser("~/.config/multimonitor-brightness")
CONFIG_FILE = os.path.join(CONFIG_DIR, "config.json")
STATE_FILE = os.path.join(CONFIG_DIR, "state.json")
KSCREEN_DOCTOR = shutil.which("kscreen-doctor") or "/usr/bin/kscreen-doctor"
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
OUTPUT_RE = re.compile(r"^Output:\s+\d+\s+(\S+)\s+(\S+)")
GEOMETRY_RE = re.compile(r"^Geometry:\s+(-?\d+),(-?\d+)\s+(\d+)x(\d+)")
BRIGHTNESS_RE = re.compile(r"set to\s+(\d+)%")
DIMMING_RE = re.compile(r"dimming to\s+(\d+)%")
MIN_VALUE = 0.05
MAX_VALUE = 1.0


def clamp(value):
    return max(MIN_VALUE, min(MAX_VALUE, float(value)))


def load_config():
    try:
        with open(CONFIG_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        return {"version": 2, "monitors": {}}
    if not isinstance(data, dict):
        return {"version": 2, "monitors": {}}
    if data.get("version") == 2 and isinstance(data.get("monitors"), dict):
        monitors = {}
        for name, entry in data["monitors"].items():
            if not isinstance(entry, dict):
                continue
            mode = entry.get("mode")
            value = entry.get("value")
            if mode not in ("brightness", "dimming"):
                continue
            if not isinstance(value, (int, float)):
                continue
            monitors[str(name)] = {"mode": mode, "value": clamp(value)}
        return {"version": 2, "monitors": monitors}
    backup_legacy_config()
    return {"version": 2, "monitors": {}}


def backup_legacy_config():
    if not os.path.exists(CONFIG_FILE):
        return
    stamp = time.strftime("%Y%m%d-%H%M%S")
    backup = f"{CONFIG_FILE}.bak-{stamp}"
    try:
        shutil.copy2(CONFIG_FILE, backup)
    except Exception as exc:
        print(f"config backup failed: {exc}", file=sys.stderr)


def save_config(config):
    os.makedirs(CONFIG_DIR, exist_ok=True)
    tmp = f"{CONFIG_FILE}.tmp-{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(config, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp, CONFIG_FILE)


def run_kscreen_doctor(*args, timeout=8):
    return subprocess.run(
        [KSCREEN_DOCTOR, *args],
        capture_output=True,
        text=True,
        timeout=timeout,
    )


def parse_outputs(text):
    outputs = []
    current = None
    for raw in text.splitlines():
        line = ANSI_RE.sub("", raw).strip()
        match = OUTPUT_RE.match(line)
        if match:
            if current:
                outputs.append(current)
            current = {
                "id": match.group(1),
                "uuid": match.group(2),
                "enabled": False,
                "connected": False,
                "brightness_supported": False,
                "brightness": None,
                "dimming": None,
                "geometry": None,
            }
            continue
        if current is None:
            continue
        geometry_match = GEOMETRY_RE.match(line)
        if geometry_match:
            current["geometry"] = {
                "x": int(geometry_match.group(1)),
                "y": int(geometry_match.group(2)),
                "width": int(geometry_match.group(3)),
                "height": int(geometry_match.group(4)),
            }
        elif line == "enabled":
            current["enabled"] = True
        elif line == "connected":
            current["connected"] = True
        elif line.startswith("Brightness control:"):
            detail = line.split(":", 1)[1].strip()
            if detail.startswith("supported"):
                current["brightness_supported"] = True
                brightness_match = BRIGHTNESS_RE.search(detail)
                dimming_match = DIMMING_RE.search(detail)
                if brightness_match:
                    current["brightness"] = int(brightness_match.group(1)) / 100.0
                if dimming_match:
                    current["dimming"] = int(dimming_match.group(1)) / 100.0
    if current:
        outputs.append(current)
    return outputs


def get_kwin_pid():
    try:
        result = subprocess.run(
            ["pgrep", "-n", "-x", "kwin_wayland"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        if result.returncode == 0 and result.stdout.strip():
            return int(result.stdout.strip())
    except Exception:
        pass
    return 0


def get_boot_id():
    try:
        with open("/proc/sys/kernel/random/boot_id", "r", encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return "unknown"


def load_state():
    try:
        with open(STATE_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            return data
    except Exception:
        pass
    return {}


def save_state(state):
    os.makedirs(CONFIG_DIR, exist_ok=True)
    tmp = f"{STATE_FILE}.tmp-{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)
        f.write("\n")
    os.replace(tmp, STATE_FILE)


def apply_dimming(name, value):
    pct = int(round(clamp(value) * 100))
    pct = max(1, min(100, pct))
    try:
        result = run_kscreen_doctor(f"output.{name}.dimming.{pct}")
    except Exception as exc:
        print(f"apply dimming {name} failed: {exc}", file=sys.stderr)
        return False
    combined = f"{result.stdout}\n{result.stderr}"
    lowered = combined.lower()
    if result.returncode != 0 or "applying config failed" in lowered or "not found" in lowered:
        print(f"apply dimming {name} failed: {combined.strip()}", file=sys.stderr)
        return False
    return True


def maybe_apply_dimming(targets):
    if not targets:
        return
    state = load_state()
    boot_id = get_boot_id()
    kwin_pid = get_kwin_pid()
    if state.get("boot_id") == boot_id and state.get("kwin_pid") == kwin_pid:
        return
    applied = 0
    for name, value in targets:
        if apply_dimming(name, value):
            applied += 1
    save_state({"boot_id": boot_id, "kwin_pid": kwin_pid, "applied_at": int(time.time())})
    if applied:
        print(f"applied dimming to {applied} output(s) after kwin start", file=sys.stderr)


def axis_band(center, start, size):
    if size <= 0:
        return 1
    if center < start + size / 3.0:
        return 0
    if center > start + 2.0 * size / 3.0:
        return 2
    return 1


def compute_bbox(outputs):
    geometries = [o["geometry"] for o in outputs if o.get("geometry")]
    if not geometries:
        return None
    left = min(g["x"] for g in geometries)
    top = min(g["y"] for g in geometries)
    right = max(g["x"] + g["width"] for g in geometries)
    bottom = max(g["y"] + g["height"] for g in geometries)
    return {"x": left, "y": top, "width": right - left, "height": bottom - top}


def describe_positions(outputs, bbox):
    positioned = [o for o in outputs if o.get("geometry")]
    if not bbox or not positioned:
        return {}
    h_bands = {}
    v_bands = {}
    for output in positioned:
        geometry = output["geometry"]
        center_x = geometry["x"] + geometry["width"] / 2.0
        center_y = geometry["y"] + geometry["height"] / 2.0
        h_bands[output["id"]] = axis_band(center_x, bbox["x"], bbox["width"])
        v_bands[output["id"]] = axis_band(center_y, bbox["y"], bbox["height"])
    use_h = len(set(h_bands.values())) > 1
    use_v = len(set(v_bands.values())) > 1
    h_text = ("左", "中", "右")
    v_text = ("上", "中", "下")
    positions = {}
    for output in positioned:
        name = output["id"]
        h_band = h_text[h_bands[name]]
        v_band = v_text[v_bands[name]]
        if use_h and use_v:
            positions[name] = h_band + v_band
        elif use_h:
            positions[name] = h_band
        elif use_v:
            positions[name] = v_band
        else:
            positions[name] = ""
    return positions


def output_sort_key(output):
    geometry = output.get("geometry")
    if not geometry:
        return (0, 0)
    return (geometry["x"], geometry["y"])


def detect_monitors():
    empty_layout = {"x": 0, "y": 0, "width": 1, "height": 1}
    try:
        result = run_kscreen_doctor("-o")
    except Exception as exc:
        print(f"kscreen-doctor error: {exc}", file=sys.stderr)
        return {"monitors": [], "layout": empty_layout}
    if result.returncode != 0:
        print(f"kscreen-doctor failed: {result.stderr.strip()}", file=sys.stderr)
        return {"monitors": [], "layout": empty_layout}

    outputs = [
        output
        for output in parse_outputs(result.stdout)
        if output["enabled"] and output["connected"]
    ]
    outputs.sort(key=output_sort_key)
    bbox = compute_bbox(outputs)
    positions = describe_positions(outputs, bbox)
    config = load_config()
    monitors = []
    dimming_targets = []
    for output in outputs:
        name = output["id"]
        geometry = output.get("geometry")
        saved = config["monitors"].get(name)
        if output["brightness_supported"]:
            value = output["brightness"]
            if value is None:
                if saved and saved["mode"] == "brightness":
                    value = saved["value"]
                else:
                    value = 1.0
            value = clamp(value)
            config["monitors"][name] = {"mode": "brightness", "value": value}
            label = f"{name}（亮度）"
        else:
            if saved and saved["mode"] == "dimming":
                value = clamp(saved["value"])
            else:
                value = 1.0
            config["monitors"][name] = {"mode": "dimming", "value": value}
            label = f"{name}（调光）"
            dimming_targets.append((name, value))
        monitors.append({
            "id": name,
            "label": label,
            "brightness": value,
            "position": positions.get(name, ""),
            "resolution": f'{geometry["width"]}×{geometry["height"]}' if geometry else "",
            "geometry": geometry,
        })

    save_config(config)
    maybe_apply_dimming(dimming_targets)
    return {"monitors": monitors, "layout": bbox or empty_layout}


if __name__ == "__main__":
    print(json.dumps(detect_monitors(), ensure_ascii=False))
