#!/usr/bin/env python3
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time

CONFIG_DIR = os.path.expanduser("~/.config/multimonitor-brightness")
CONFIG_FILE = os.path.join(CONFIG_DIR, "config.json")
KSCREEN_DOCTOR = shutil.which("kscreen-doctor") or "/usr/bin/kscreen-doctor"
ANSI_RE = re.compile(r"\x1b\[[0-9;]*m")
OUTPUT_RE = re.compile(r"^Output:\s+\d+\s+(\S+)\s+(\S+)")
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


def output_supports_brightness(text, name):
    current = None
    for raw in text.splitlines():
        line = ANSI_RE.sub("", raw).strip()
        match = OUTPUT_RE.match(line)
        if match:
            if current == name:
                return None
            current = match.group(1)
            continue
        if current == name and line.startswith("Brightness control:"):
            detail = line.split(":", 1)[1].strip()
            return detail.startswith("supported")
    return None


def fail(message):
    print(json.dumps({"error": message}, ensure_ascii=False), file=sys.stderr)
    sys.exit(1)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--id", required=True)
    parser.add_argument("--value", required=True, type=float)
    args = parser.parse_args()

    value = clamp(args.value)
    try:
        result = run_kscreen_doctor("-o")
    except Exception as exc:
        fail(f"kscreen-doctor error: {exc}")
    if result.returncode != 0:
        fail(f"kscreen-doctor failed: {result.stderr.strip()}")

    supports_brightness = output_supports_brightness(result.stdout, args.id)
    if supports_brightness is None:
        fail(f"output {args.id} not found")

    mode = "brightness" if supports_brightness else "dimming"
    pct = int(round(value * 100))
    pct = max(1, min(100, pct))
    try:
        result = run_kscreen_doctor(f"output.{args.id}.{mode}.{pct}")
    except Exception as exc:
        fail(f"failed to set {mode} for {args.id}: {exc}")

    combined = f"{result.stdout}\n{result.stderr}"
    lowered = combined.lower()
    if result.returncode != 0 or "applying config failed" in lowered or "not found" in lowered:
        fail(combined.strip())

    config = load_config()
    config["monitors"][args.id] = {"mode": mode, "value": value}
    save_config(config)
    print(json.dumps({"id": args.id, "brightness": value}, ensure_ascii=False))


if __name__ == "__main__":
    main()
