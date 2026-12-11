#!/usr/bin/env python3
import json
import os
import re
import selectors
import subprocess
import sys
import time


PERSONAL_SECURITY = {"WPA1", "WPA2", "WPA3"}
PSK_KEY = b"802-11-wireless-security.psk"
PSK_PROMPT = b"Password (" + PSK_KEY + b"): "
PROMPT_TIMEOUT = 15
ACTIVATION_TIMEOUT = 95
MAX_PROMPT_OUTPUT = 4096
MAX_PASSWORD_JSON = 4096
PASSWORD_INPUT_TIMEOUT = 5
SECRET_FAILURE = "Wi-Fi activation failed. Check the password and try again."
SECRET_TIMEOUT = "NetworkManager did not complete Wi-Fi authentication in time."
CONTROL_CHAR = re.compile(r"[\x00-\x1f\x7f-\x9f]")


class WifiError(Exception):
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
        raise WifiError("Could not start nmcli.") from exc
    except subprocess.TimeoutExpired as exc:
        raise WifiError("NetworkManager did not respond in time.") from exc
    if result.returncode != 0:
        raise WifiError(result.stderr.strip() or result.stdout.strip() or "nmcli failed.")
    return result.stdout


def terse_rows(output, field_count):
    # nmcli -t escapes both colons and backslashes. Do not trim SSIDs or names.
    for line in output.split("\n"):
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
        if len(fields) == field_count and not escaped:
            yield fields


def wifi_rows(fields, rescan=False):
    return terse_rows(
        nmcli("-t", "-f", fields, "device", "wifi", "list", "--rescan",
              "yes" if rescan else "no", timeout=15 if rescan else 5),
        len(fields.split(",")),
    )


def connection_profiles():
    return terse_rows(nmcli("-t", "-f", "NAME,UUID,TYPE", "connection", "show"), 3)


def profile_ssid(uuid):
    return nmcli("--escape", "no", "-g", "802-11-wireless.ssid",
                 "connection", "show", "uuid", uuid).removesuffix("\n")


def saved_profiles():
    profiles = {}
    for _, uuid, kind in connection_profiles():
        if kind not in ("802-11-wireless", "wifi") or not uuid:
            continue
        try:
            ssid = profile_ssid(uuid)
        except WifiError:
            continue  # A profile can disappear during the scan.
        if ssid:
            profiles.setdefault(ssid, []).append(uuid)
    return profiles


def radio_enabled():
    return nmcli("radio", "wifi").strip() == "enabled"


def active_networks():
    # IN-USE marks the active AP of an activated device, not the profile name.
    return [(ssid, device) for ssid, in_use, device in wifi_rows("SSID,IN-USE,DEVICE")
            if ssid and in_use == "*"]


def get_status():
    status = {"radio": False, "connected_ssid": "Disconnected"}
    try:
        status["radio"] = radio_enabled()
        if status["radio"]:
            active = active_networks()
            if active:
                status["connected_ssid"] = active[0][0]
    except WifiError:
        pass
    return status


def classify_auth(security):
    security = security.strip()
    if security in ("", "--", "OWE"):
        return "open"  # Explicit no-secret OWE only, not OWE transition mode.
    if set(security.split()) <= PERSONAL_SECURITY:
        return "personal"
    return "unsupported"


def scan_networks(rescan=True):
    networks = {}
    for ssid, signal, in_use, security, bssid in wifi_rows("SSID,SIGNAL,IN-USE,SECURITY,BSSID", rescan):
        if not ssid:
            continue
        signal = int(signal) if signal.isdecimal() else 0
        active = in_use == "*"
        previous = networks.get(ssid)
        if previous is None or (active, signal) > (previous["active"], previous["signal"]):
            networks[ssid] = {"ssid": ssid, "signal": signal, "active": active,
                              "security": security.strip(), "auth": classify_auth(security),
                              "bssid": bssid}

    if not networks:
        return []
    try:
        saved = saved_profiles()
    except WifiError:
        saved = {}
    for ssid, network in networks.items():
        profiles = saved.get(ssid, [])
        network["saved"] = bool(profiles)
        network["profile_uuid"] = profiles[0] if len(profiles) == 1 else ""
    return sorted(networks.values(), key=lambda x: (not x["active"], not x["saved"], -x["signal"], x["ssid"].lower()))


def require_profile(ssid, uuid):
    if not uuid or profile_ssid(uuid) != ssid:
        raise WifiError("No unique saved Wi-Fi profile matches this network.")


def profile_key_mgmt(uuid):
    return nmcli("--escape", "no", "-g", "802-11-wireless-security.key-mgmt",
                 "connection", "show", "uuid", uuid).removesuffix("\n")


def read_password():
    # Read through EOF to also reject a second value. A final newline is
    # optional. Bound both the input size and the wait for the caller to close.
    raw = bytearray()
    deadline = time.monotonic() + PASSWORD_INPUT_TIMEOUT
    try:
        fd = sys.stdin.fileno()
        with selectors.PollSelector() as selector:
            selector.register(fd, selectors.EVENT_READ)
            while len(raw) <= MAX_PASSWORD_JSON:
                remaining = deadline - time.monotonic()
                if remaining <= 0 or not selector.select(remaining):
                    raise WifiError("Timed out waiting for the Wi-Fi password input to close.")
                chunk = os.read(fd, MAX_PASSWORD_JSON + 1 - len(raw))
                if not chunk:
                    break
                raw.extend(chunk)
    except OSError as exc:
        raise WifiError("Could not read the Wi-Fi password input.") from exc
    if len(raw) > MAX_PASSWORD_JSON:
        raise WifiError("Wi-Fi password input is too large.")
    try:
        password = json.loads(raw.decode("utf-8"))
        if not isinstance(password, str):
            raise WifiError("Expected one UTF-8 JSON string for the Wi-Fi password.")
        encoded = password.encode("utf-8")
    except (ValueError, RecursionError) as exc:
        raise WifiError("Expected one UTF-8 JSON string for the Wi-Fi password.") from exc
    if not encoded or CONTROL_CHAR.search(password):
        raise WifiError("The Wi-Fi password must be nonempty and contain no control characters.")
    return encoded


def selected_ap(ssid, security, bssid, *, active=False):
    try:
        return any(name == ssid and mac.lower() == bssid.lower() and sec.strip() == security
                   and (not active or in_use == "*")
                   for name, mac, sec, in_use in wifi_rows("SSID,BSSID,SECURITY,IN-USE"))
    except WifiError:
        return False  # Never propagate nmcli output from a password operation.


def ask_for_psk(ssid, bssid, password):
    if CONTROL_CHAR.search(ssid):
        raise WifiError("This Wi-Fi network name cannot be used with the password prompt.")
    # NetworkManager 1.58.1 prints the Wi-Fi secret agent's message to stdout
    # immediately before the readline prompt. Require that whole conversation,
    # starting at byte zero, not a prompt-shaped substring of arbitrary output.
    messages = (
        "Passwords or encryption keys are required to access the wireless network '%s'.\n",
        "Push of the WPS button on the router or a password is required to access the wireless network '%s'.\n",
    )
    env = {**nmcli_env(), "TERM": "dumb", "INPUTRC": "/dev/null"}
    try:
        frames = tuple((message % ssid).encode("utf-8") + PSK_PROMPT for message in messages)
        with selectors.DefaultSelector() as selector, subprocess.Popen(
            ["nmcli", "--colors", "no", "--ask", "device", "wifi", "connect", bssid],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            env=env, start_new_session=True,
        ) as child:
            try:
                selector.register(child.stdout, selectors.EVENT_READ)
                os.set_blocking(child.stdin.fileno(), False)
                start = time.monotonic()
                deadline = start + PROMPT_TIMEOUT
                output = bytearray()
                size = 0
                sent = False
                while True:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0 or not selector.select(remaining):
                        raise WifiError(SECRET_TIMEOUT)
                    chunk = os.read(child.stdout.fileno(), MAX_PROMPT_OUTPUT - size + 1)
                    if not chunk:
                        break
                    size += len(chunk)
                    if size > MAX_PROMPT_OUTPUT:
                        raise WifiError("Unexpected output during Wi-Fi authentication.")
                    output.extend(chunk)
                    if sent:
                        # Ignore the first line (readline can echo input on a
                        # pipe) but refuse any later request for the same key.
                        if b"\n" + PSK_PROMPT in output:
                            raise WifiError("NetworkManager requested the Wi-Fi password again.")
                        continue
                    if not any(frame.startswith(output) for frame in frames):
                        raise WifiError("Unexpected NetworkManager prompt; no Wi-Fi password was sent.")
                    if output not in frames:
                        continue
                    # The prompt is not newline-terminated. Refuse any
                    # adjacent output or EOF before answering the exact frame.
                    if selector.select(max(0, min(0.05, deadline - time.monotonic()))):
                        continue
                    if time.monotonic() >= deadline:
                        raise WifiError(SECRET_TIMEOUT)
                    line = password + b"\n"
                    if os.write(child.stdin.fileno(), line) != len(line):
                        raise WifiError(SECRET_FAILURE)
                    child.stdin.close()
                    sent = True
                    output.clear()
                    deadline = start + ACTIVATION_TIMEOUT
                if not sent:
                    raise WifiError("NetworkManager did not request the expected Wi-Fi password.")
                if child.wait(timeout=max(0, deadline - time.monotonic())) != 0:
                    raise WifiError(SECRET_FAILURE)
            finally:
                if child.poll() is None:
                    child.kill()
    except subprocess.TimeoutExpired as exc:
        raise WifiError(SECRET_TIMEOUT) from exc
    except (OSError, UnicodeError) as exc:
        raise WifiError(SECRET_FAILURE) from exc


def activate_saved_psk(uuid, bssid, password):
    # nmcli's passwd-file parser unescapes backslashes and strips unescaped
    # edge spaces. The first colon splits key/value; later colons are literal.
    escaped = password.replace(b"\\", b"\\\\")
    escaped = re.sub(rb"^ +| +$", lambda match: b"\\040" * len(match[0]), escaped)
    entry = PSK_KEY + b":" + escaped + b"\n"
    try:
        fd = os.memfd_create("mewline-wifi-password", os.MFD_CLOEXEC)
        try:
            if os.write(fd, entry) != len(entry):
                raise WifiError(SECRET_FAILURE)
            os.lseek(fd, 0, os.SEEK_SET)
            result = subprocess.run(
                ["nmcli", "connection", "up", "uuid", uuid, "ap", bssid,
                 "passwd-file", f"/proc/self/fd/{fd}"],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                env=nmcli_env(), pass_fds=(fd,), timeout=ACTIVATION_TIMEOUT,
            )
            if result.returncode != 0:
                raise WifiError(SECRET_FAILURE)
        finally:
            os.close(fd)
    except subprocess.TimeoutExpired as exc:
        raise WifiError(SECRET_TIMEOUT) from exc
    except OSError as exc:
        raise WifiError(SECRET_FAILURE) from exc


def connect_with_password(ssid, security, saved, uuid, bssid, password):
    if saved:
        try:
            require_profile(ssid, uuid)
            key_mgmt = profile_key_mgmt(uuid)
        except WifiError as exc:
            raise WifiError("Could not verify the saved Wi-Fi profile.") from exc
        if key_mgmt not in ("wpa-psk", "sae"):
            raise WifiError("The saved profile does not use WPA-Personal; no password was sent.")
    else:
        # nmcli/NM chooses PSK for a mixed WPA2/WPA3 AP and SAE for SAE-only.
        key_mgmt = "sae" if security == "WPA3" else "wpa-psk"
    if key_mgmt == "wpa-psk" and not (8 <= len(password) <= 63 or re.fullmatch(rb"[0-9a-fA-F]{64}", password)):
        raise WifiError("WPA-Personal requires 8–63 password bytes or a 64-digit hexadecimal key.")
    if not selected_ap(ssid, security, bssid):
        raise WifiError("The selected Wi-Fi access point or its security has changed. Rescan and try again.")
    if saved:
        activate_saved_psk(uuid, bssid, password)
    else:
        ask_for_psk(ssid, bssid, password)
    if not selected_ap(ssid, security, bssid, active=True):
        raise WifiError("NetworkManager did not activate the selected Wi-Fi access point.")
    return ""


def connect_network(ssid, security, saved, uuid, bssid, password=None):
    if not re.fullmatch(r"[0-9a-fA-F]{2}(?::[0-9a-fA-F]{2}){5}", bssid):
        raise WifiError("The selected Wi-Fi access point is unavailable.")
    security = security.strip()
    auth = classify_auth(security)
    modes = set(security.split())
    if modes & {"802.1X", "WPA-EAP-SUITE-B-192"}:
        unsupported = "Enterprise Wi-Fi (802.1X) needs a profile configured in NetworkManager; it does not use a PSK."
    else:
        unsupported = "This authentication is not supported here. Configure the Wi-Fi profile in NetworkManager first."
    if password is not None:
        if auth == "unsupported":
            raise WifiError(unsupported)
        if auth != "personal":
            raise WifiError("The selected Wi-Fi network does not use a password.")
        return connect_with_password(ssid, security, saved, uuid, bssid, password)
    if saved:
        require_profile(ssid, uuid)
    if security == "OWE":
        # OWE is a no-secret mode, not a request to connect to a plain open
        # AP or to use a saved profile that does not require OWE.
        if not selected_ap(ssid, security, bssid) or (saved and profile_key_mgmt(uuid) != "owe"):
            raise WifiError("Could not verify OWE for the selected Wi-Fi access point.")
    elif {"OWE", "OWE-TM"} & modes:
        raise WifiError("OWE transition or mixed security is not supported.")
    if saved:
        output = nmcli("connection", "up", "uuid", uuid, "ap", bssid, timeout=95)
    elif auth == "open":
        # Select by BSSID even when the SSID looks like a BSSID or is shared.
        output = nmcli("device", "wifi", "connect", bssid, timeout=95)
    elif auth == "personal":
        raise WifiError("A Wi-Fi password is required to connect to this network.")
    else:
        raise WifiError(unsupported)
    if security == "OWE" and not selected_ap(ssid, security, bssid, active=True):
        raise WifiError("NetworkManager did not activate the selected OWE access point.")
    return output


def disconnect_network(ssid):
    for name, device in active_networks():
        if name == ssid and device:
            return nmcli("device", "disconnect", device, timeout=15)
    raise WifiError("This Wi-Fi network is no longer connected.")


def main():
    action, *args = sys.argv[1:] or ["scan"]
    if action == "status":
        print(json.dumps(get_status()))
        return 0
    if action == "scan":
        try:
            networks = scan_networks(args != ["no"])
        except WifiError:
            networks = []
        print(json.dumps(networks))
        return 0

    try:
        if action == "toggle-radio":
            output = nmcli("radio", "wifi", "off" if radio_enabled() else "on")
        elif action in ("connect", "connect-password") and len(args) == 5:
            ssid, security, saved, uuid, bssid = args
            if saved not in ("yes", "no"):
                raise WifiError("Invalid saved Wi-Fi profile flag.")
            password = read_password() if action == "connect-password" else None
            output = connect_network(ssid, security, saved == "yes", uuid, bssid, password)
        elif action == "disconnect" and len(args) == 1:
            output = disconnect_network(args[0])
        elif action == "forget" and len(args) == 2:
            ssid, uuid = args
            require_profile(ssid, uuid)
            output = nmcli("connection", "delete", "uuid", uuid, timeout=15)
        else:
            raise WifiError("Invalid Wi-Fi action.")
    except WifiError as exc:
        print(json.dumps({"success": False, "output": str(exc)}))
        return 1
    print(json.dumps({"success": True, "output": output.strip()}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
