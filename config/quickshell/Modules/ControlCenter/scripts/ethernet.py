#!/usr/bin/env python3
import json
import os
import re
import subprocess
import sys
from pathlib import Path

SYSFS_NET = Path("/sys/class/net")
DEVICE_RE = re.compile(r"^[A-Za-z0-9_.:@-]{1,32}$")
DEVICE_SHOW_FIELDS = (
    "GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,"
    "GENERAL.CON-UUID,GENERAL.HWADDR,GENERAL.NM-MANAGED,GENERAL.IS-SOFTWARE,"
    "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS"
)
FALLBACK_SHOW_FIELDS = (
    "GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,"
    "GENERAL.HWADDR,GENERAL.NM-MANAGED,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS"
)


class EthernetError(Exception):
    pass


def nmcli_env():
    return {**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": "C"}


def nmcli(*args, timeout=5):
    try:
        result = subprocess.run(
            ["nmcli", *args], stdin=subprocess.DEVNULL, capture_output=True,
            encoding="utf-8", errors="replace", env=nmcli_env(), timeout=timeout,
        )
    except OSError as exc:
        raise EthernetError("Could not start nmcli.") from exc
    except subprocess.TimeoutExpired as exc:
        raise EthernetError("NetworkManager did not respond in time.") from exc
    if result.returncode != 0:
        raise EthernetError(result.stderr.strip() or result.stdout.strip() or "nmcli failed.")
    return result.stdout


def terse_fields(line):
    # nmcli -t escapes both colons and backslashes.
    fields = [""]
    escaped = False
    for char in line:
        if escaped:
            fields[-1] += char
            escaped = False
        elif char == "\\":
            escaped = True
        elif char == ":":
            fields.append("")
        else:
            fields[-1] += char
    if escaped:
        fields[-1] += "\\"
    return fields


def parse_state(raw):
    text = raw.strip()
    match = re.match(r"^\d+\s+\((.+)\)$", text)
    label = match.group(1).strip() if match else text
    connected = label == "connected" or label.startswith("connected ")
    return label, connected


def parse_device_blocks(output):
    blocks = []
    current = {}
    for raw_line in output.splitlines():
        if not raw_line.strip():
            if current:
                blocks.append(current)
                current = {}
            continue
        fields = terse_fields(raw_line)
        if len(fields) < 2:
            continue
        key = fields[0]
        value = ":".join(fields[1:])
        if key == "GENERAL.DEVICE" and current:
            blocks.append(current)
            current = {}
        current[key] = value
    if current:
        blocks.append(current)
    return blocks


def indexed_values(block, prefix):
    plain = []
    indexed = []
    for key, value in block.items():
        value = value.strip()
        if not value:
            continue
        if key == prefix:
            plain.append(value)
        elif key.startswith(prefix + "[") and key.endswith("]"):
            try:
                index = int(key[len(prefix) + 1:-1])
            except ValueError:
                index = 10 ** 6
            indexed.append((index, value))
    indexed.sort(key=lambda item: item[0])
    return plain + [value for _, value in indexed]


def read_text(path):
    try:
        return path.read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return ""


def read_int(path):
    text = read_text(path)
    try:
        return int(text)
    except ValueError:
        return None


def device_speed(device):
    value = read_int(SYSFS_NET / device / "speed")
    if value is None or value <= 0:
        return 0
    return value


def device_carrier(device):
    text = read_text(SYSFS_NET / device / "carrier")
    if text == "1":
        return True
    if text == "0":
        return False
    return None


def is_virtual(block):
    software = block.get("GENERAL.IS-SOFTWARE", "").strip()
    if software == "yes":
        return True
    if software == "no":
        return False
    # Older NetworkManager versions do not expose GENERAL.IS-SOFTWARE. A
    # physical NIC has a device symlink under /sys/class/net; veth, bridges
    # and other software interfaces do not.
    name = block.get("GENERAL.DEVICE", "")
    net = SYSFS_NET / name
    return net.exists() and not (net / "device").exists()


def fetch_blocks():
    try:
        output = nmcli("-t", "-f", DEVICE_SHOW_FIELDS, "device", "show")
    except EthernetError:
        output = nmcli("-t", "-f", FALLBACK_SHOW_FIELDS, "device", "show")
    return parse_device_blocks(output)


def list_devices():
    devices = []
    for block in fetch_blocks():
        if block.get("GENERAL.TYPE", "").strip() != "ethernet":
            continue
        if is_virtual(block):
            continue
        device = block.get("GENERAL.DEVICE", "").strip()
        if not device:
            continue
        state, connected = parse_state(block.get("GENERAL.STATE", ""))
        devices.append({
            "device": device,
            "state": state,
            "connected": connected,
            "connection": block.get("GENERAL.CONNECTION", "").strip(),
            "uuid": block.get("GENERAL.CON-UUID", "").strip(),
            "mac": block.get("GENERAL.HWADDR", "").strip(),
            "ip4": indexed_values(block, "IP4.ADDRESS"),
            "gateway": block.get("IP4.GATEWAY", "").strip(),
            "dns": indexed_values(block, "IP4.DNS"),
            "speed": device_speed(device),
            "carrier": device_carrier(device),
            "managed": block.get("GENERAL.NM-MANAGED", "").strip() == "yes",
        })
    devices.sort(key=lambda item: (not item["connected"], item["device"].lower()))
    return devices


def get_status():
    devices = list_devices()
    connected = next((device for device in devices if device["connected"]), None)
    return {
        "devices": devices,
        "connected": connected is not None,
        "connected_device": connected["device"] if connected else "",
    }


def require_device(name):
    if not DEVICE_RE.fullmatch(name):
        raise EthernetError("Invalid Ethernet device name.")
    for device in list_devices():
        if device["device"] == name:
            return device
    raise EthernetError("This Ethernet device is not available.")


def connect_device(name):
    device = require_device(name)
    if device["connected"]:
        return ""
    if not device["managed"]:
        raise EthernetError("This Ethernet device is not managed by NetworkManager.")
    return nmcli("device", "connect", name, timeout=60).strip()


def disconnect_device(name):
    device = require_device(name)
    if not device["connected"]:
        return ""
    return nmcli("device", "disconnect", name, timeout=15).strip()


def main():
    action, *args = sys.argv[1:] or ["status"]
    if action == "status":
        try:
            print(json.dumps(get_status()))
        except EthernetError:
            print(json.dumps({"devices": [], "connected": False, "connected_device": ""}))
        return 0

    try:
        if action == "connect" and len(args) == 1:
            output = connect_device(args[0])
        elif action == "disconnect" and len(args) == 1:
            output = disconnect_device(args[0])
        else:
            raise EthernetError("Invalid Ethernet action.")
    except EthernetError as exc:
        print(json.dumps({"success": False, "output": str(exc)}))
        return 1
    print(json.dumps({"success": True, "output": output}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
