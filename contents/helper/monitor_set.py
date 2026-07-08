#!/usr/bin/env python3
import json
import subprocess
import sys
import argparse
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


def set_xrandr_brightness(output, value):
    subprocess.run(
        ["xrandr", "--output", output, "--brightness", str(round(value, 2))],
        capture_output=True, text=True, timeout=5
    )
    return round(value, 2)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--id", required=True)
    parser.add_argument("--value", required=True, type=float)
    args = parser.parse_args()

    try:
        new_br = set_xrandr_brightness(args.id, args.value)
        cfg = load_config()
        cfg[args.id] = new_br
        save_config(cfg)
        print(json.dumps({"id": args.id, "brightness": new_br}))
    except Exception as e:
        print(json.dumps({"id": args.id, "error": str(e)}), file=sys.stderr)
        sys.exit(1)
