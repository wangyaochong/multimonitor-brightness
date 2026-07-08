#!/usr/bin/env python3
import json
import subprocess
import sys
import os

CONFIG_DIR = os.path.expanduser("~/.config/multimonitor-brightness")
CONFIG_FILE = os.path.join(CONFIG_DIR, "config.json")


def load_config():
    try:
        with open(CONFIG_FILE, "r") as f:
            return json.load(f)
    except Exception:
        return {}


def save_config(brightness):
    os.makedirs(CONFIG_DIR, exist_ok=True)
    with open(CONFIG_FILE, "w") as f:
        json.dump(brightness, f, indent=2)


def apply_brightness(output, value):
    try:
        subprocess.run(
            ["xrandr", "--output", output, "--brightness", str(round(value, 2))],
            capture_output=True, text=True, timeout=5
        )
    except Exception:
        pass


def get_xrandr_brightness(output):
    result = subprocess.run(
        ["xrandr", "--verbose"],
        capture_output=True, text=True, timeout=5
    )
    if result.returncode == 0:
        in_output = False
        for line in result.stdout.split("\n"):
            if line.startswith(output + " connected"):
                in_output = True
            elif in_output and "Brightness:" in line:
                br = float(line.split("Brightness:")[1].strip())
                return round(br, 2)
            elif in_output and line and not line.startswith(" ") and not line.startswith("\t"):
                in_output = False
    return 1.0


def detect_monitors():
    saved = load_config()
    monitors = []
    try:
        result = subprocess.run(
            ["xrandr", "--query"],
            capture_output=True, text=True, timeout=5
        )
        if result.returncode == 0:
            for line in result.stdout.split("\n"):
                if " connected" in line:
                    name = line.split()[0]
                    br = get_xrandr_brightness(name)
                    if name in saved:
                        br = saved[name]
                        apply_brightness(name, br)
                    monitors.append({
                        "id": name,
                        "label": name,
                        "brightness": br
                    })
    except Exception as e:
        print(f"xrandr error: {e}", file=sys.stderr)

    save_config({m["id"]: m["brightness"] for m in monitors})
    return monitors


if __name__ == "__main__":
    print(json.dumps(detect_monitors()))
