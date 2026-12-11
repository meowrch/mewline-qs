import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = (
    Path(__file__).resolve().parents[2]
    / "config/quickshell/Modules/ControlCenter/scripts/wifi.py"
)
spec = importlib.util.spec_from_file_location("wifi", SCRIPT)
wifi = importlib.util.module_from_spec(spec)
spec.loader.exec_module(wifi)

SSID = " Кот : Hall\\ "
UUID = "879867f5-45ea-4f05-a458-99916d691cbc"
OTHER_UUID = "896e570d-d741-432b-b117-e0ebc88a9679"
BSSID = "12:34:56:78:90:ab"
PASSWORD = '  :Кот\\x " hall:  '
PASSWORD_BYTES = PASSWORD.encode("utf-8")
PASSWORD_JSON = json.dumps(PASSWORD, ensure_ascii=False).encode("utf-8")
PROFILES = ["-t", "-f", "NAME,UUID,TYPE", "connection", "show"]
AP_FIELDS = "SSID,BSSID,SECURITY,IN-USE"
UP = ["connection", "up", "uuid", UUID, "ap", BSSID]
ASK = ["--colors", "no", "--ask", "device", "wifi", "connect", BSSID]


def row(*fields):
    return ":".join(field.replace("\\", "\\\\").replace(":", "\\:") for field in fields) + "\n"


def ap_list(fields, rescan="no"):
    return ["-t", "-f", fields, "device", "wifi", "list", "--rescan", rescan]


def profile(uuid=UUID):
    return ["--escape", "no", "-g", "802-11-wireless.ssid", "connection", "show", "uuid", uuid]


def key_mgmt(uuid=UUID):
    return ["--escape", "no", "-g", "802-11-wireless-security.key-mgmt", "connection", "show", "uuid", uuid]


def nmcli(args, out="", err="", code=0):
    return subprocess.CompletedProcess(["nmcli", *args], code, out, err)


class IsolatedWifiTest(unittest.TestCase):
    def setUp(self):
        self.private = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.bin = self.private / "bin"
        self.bin.mkdir()
        env = {key: str(self.private / key) for key in (
            "HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME", "XDG_RUNTIME_DIR",
        )}
        for directory in env.values():
            Path(directory).mkdir(mode=0o700)
        bus = f"unix:path={self.private / 'no-dbus'}"
        self.enterContext(patch.dict(os.environ, {
            **env, "PATH": str(self.bin), "DBUS_SYSTEM_BUS_ADDRESS": bus, "DBUS_SESSION_BUS_ADDRESS": bus,
        }, clear=True))


class WifiTest(IsolatedWifiTest):
    def invoke(self, args, *fixtures):
        stdout = io.StringIO()
        with (
            patch.object(wifi.sys, "argv", [str(SCRIPT), *args]),
            patch.object(wifi.subprocess, "run", side_effect=fixtures) as run,
            contextlib.redirect_stdout(stdout),
        ):
            code = wifi.main()
        self.assertEqual([call.args[0] for call in run.call_args_list], [f.args for f in fixtures])
        return code, json.loads(stdout.getvalue())

    def test_scan_uses_real_profile_ssid_and_keeps_active_ap(self):
        code, networks = self.invoke(
            ["scan"],
            nmcli(ap_list("SSID,SIGNAL,IN-USE,SECURITY,BSSID", "yes"),
                  row(SSID, "98", " ", "", "aa:aa:aa:aa:aa:aa")
                  + row(SSID, "72", "*", "WPA2", BSSID)
                  + row("Just active", "60", "*", "", "bb:bb:bb:bb:bb:bb")),
            nmcli(PROFILES, row("Alias: Personal \\ Wi-Fi", UUID, "802-11-wireless")
                  + row("Just active", OTHER_UUID, "ethernet")),
            nmcli(profile(), SSID + "\n"),  # The saved profile has never been activated.
        )
        self.assertEqual(code, 0)
        self.assertEqual(networks[0], {"ssid": SSID, "active": True, "signal": 72, "security": "WPA2",
                                       "auth": "personal", "saved": True, "profile_uuid": UUID, "bssid": BSSID})
        self.assertTrue(networks[1]["active"])
        self.assertEqual(networks[1]["auth"], "open")
        self.assertFalse(networks[1]["saved"])
        self.assertEqual(networks[1]["profile_uuid"], "")

    def test_saved_activation_and_reported_failure_do_not_delete_profile(self):
        args = ["connect", SSID, "WPA2", "yes", UUID, BSSID]
        up = ["connection", "up", "uuid", UUID, "ap", BSSID]
        for result in (nmcli(up, "activated\n"), nmcli(up, "", "Activation failed: <no secrets>\n", 4)):
            with self.subTest(returncode=result.returncode):
                code, response = self.invoke(args, nmcli(profile(), SSID + "\n"), result)
                self.assertEqual(code, int(result.returncode != 0))
                self.assertEqual(response, {"success": code == 0, "output": (result.stderr or result.stdout).strip()})

    def test_new_open_network_connects_to_selected_ap(self):
        code, response = self.invoke(
            ["connect", "Open : Café", "", "no", "", BSSID],
            nmcli(["device", "wifi", "connect", BSSID]),
        )
        self.assertEqual(code, 0)
        self.assertTrue(response["success"])

    def test_scan_classifies_nmcli_security_labels(self):
        expected = {
            "--": "open", "OWE": "open", "WPA1 WPA2": "personal", "WPA3": "personal",
            "WPA2 WPA3": "personal", "WPA2 WPA3 802.1X": "unsupported", "WEP": "unsupported",
            "WPA-EAP-SUITE-B-192": "unsupported", "OWE-TM": "unsupported", "WPA3 OWE": "unsupported",
            "WPA2 unknown": "unsupported",
        }
        _, networks = self.invoke(
            ["scan", "no"],
            nmcli(ap_list("SSID,SIGNAL,IN-USE,SECURITY,BSSID"),
                  "".join(row(label, "50", "", label, BSSID) for label in expected)),
            nmcli(PROFILES),
        )
        self.assertEqual({network["security"]: network["auth"] for network in networks}, expected)

    def test_ambiguous_saved_profiles_keep_saved_but_do_not_activate_by_ssid(self):
        _, networks = self.invoke(
            ["scan", "no"], nmcli(ap_list("SSID,SIGNAL,IN-USE,SECURITY,BSSID"), row(SSID, "42", "", "WPA2", BSSID)),
            nmcli(PROFILES, row("First", UUID, "wifi") + row("Second", OTHER_UUID, "wifi")),
            nmcli(profile(), SSID + "\n"), nmcli(profile(OTHER_UUID), SSID + "\n"),
        )
        self.assertTrue(networks[0]["saved"])
        self.assertEqual(networks[0]["profile_uuid"], "")
        self.assertEqual(self.invoke(["connect", SSID, "WPA2", "yes", "", BSSID])[0], 1)

    def test_unsaved_personal_and_enterprise_do_not_activate(self):
        for security, message in (("WPA2 WPA3", "password is required"), ("WPA2 802.1X", "in NetworkManager")):
            with self.subTest(security=security):
                code, response = self.invoke(["connect", SSID, security, "no", "", BSSID])
                self.assertEqual(code, 1)
                self.assertIn(message, response["output"])

    def test_saved_enterprise_can_use_existing_credentials_without_asking(self):
        result = self.invoke(["connect", SSID, "WPA2 802.1X", "yes", UUID, BSSID],
                             nmcli(profile(), SSID + "\n"), nmcli(UP))
        self.assertEqual(result, (0, {"success": True, "output": ""}))

    def test_owe_only_without_downgrade(self):
        open_ap = nmcli(ap_list(AP_FIELDS), row(SSID, BSSID, "", "*"))
        owe_ap = nmcli(ap_list(AP_FIELDS), row(SSID, BSSID, "OWE", "*"))
        activate = nmcli(["device", "wifi", "connect", BSSID])
        args = ["connect", SSID, "OWE", "no", "", BSSID]
        self.assertEqual(self.invoke(args, owe_ap, activate, owe_ap)[0], 0)
        self.assertEqual(self.invoke(args, open_ap)[0], 1)
        self.assertEqual(self.invoke(args, owe_ap, activate, open_ap)[0], 1)
        self.assertEqual(self.invoke(["connect", SSID, "OWE-TM", "no", "", BSSID])[0], 1)
        self.assertEqual(self.invoke(["connect", SSID, "OWE", "yes", UUID, BSSID],
                                     nmcli(profile(), SSID + "\n"), owe_ap, nmcli(key_mgmt(), "none\n"))[0], 1)

    def test_invalid_bssid_does_not_activate_another_access_point(self):
        code, response = self.invoke(["connect", SSID, "WPA2", "yes", UUID, "not a bssid"])
        self.assertEqual(code, 1)
        self.assertFalse(response["success"])

    def test_status_and_disconnect_use_actual_ssid_and_device_without_rescanning(self):
        active = nmcli(ap_list("SSID,IN-USE,DEVICE"), row(SSID, "*", "wlp2s0"))
        self.assertEqual(self.invoke(["status"], nmcli(["radio", "wifi"], "enabled\n"), active),
                         (0, {"radio": True, "connected_ssid": SSID}))
        self.assertEqual(self.invoke(["disconnect", SSID], active,
                                     nmcli(["device", "disconnect", "wlp2s0"]))[0], 0)

    def test_forget_revalidates_profile_and_deletes_only_the_matching_uuid(self):
        args = ["forget", SSID, UUID]
        self.assertEqual(self.invoke(args, nmcli(profile(), "Different SSID\n"))[0], 1)
        self.assertEqual(self.invoke(args, nmcli(profile(), SSID + "\n"),
                                     nmcli(["connection", "delete", "uuid", UUID]))[0], 0)


FAKE_NMCLI = r'''
import json, os, re, sys, time

args = sys.argv[1:]
mode = os.environ["WIFI_TEST_MODE"]
security = os.environ["WIFI_TEST_SECURITY"]
assert not any(PASSWORD in value for value in args + list(os.environ.values()))
assert os.environ["LC_ALL"] == "C.UTF-8"
log = os.environ["WIFI_TEST_LOG"]
with open(log, encoding="utf-8") as f:
    activated = any(json.loads(line)[0] == "activated" for line in f)


def record(*event):
    with open(log, "a", encoding="utf-8") as f:
        print(json.dumps(event), file=f)


def leak():
    # Deliberately misbehaving nmcli: nothing it prints may reach the result.
    os.write(1, SECRET + b"\n")
    os.write(2, SECRET + b"\n")


def chunks(data, fd=1):
    for part in (data[:-15], data[-15:-1], data[-1:]):
        os.write(fd, part)
        time.sleep(0.01)


record("args", args)
if args == PROFILE:
    if mode == "profile-error":
        leak()
        sys.exit(3)
    print(SSID)
    sys.exit(0)
if args == KEY_MGMT:
    print({"enterprise-profile": "wpa-eap", "sae-profile": "sae"}.get(mode, "wpa-psk"))
    sys.exit(0)
if args == AP_LIST:
    if activated and mode == "verification-error":
        leak()
        sys.exit(3)
    entry = [SSID, BSSID.upper(), security, "*" if activated else ""]
    if mode == "stale-auth" or (activated and mode == "wrong-auth"):
        entry[2] = "WPA2 802.1X"
    if activated and mode == "wrong-bssid":
        entry[1] = "aa:aa:aa:aa:aa:aa"
    if activated and mode == "wrong-ssid":
        entry[0] = "Other"
    if activated and mode == "inactive":
        entry[3] = ""
    print(":".join(field.replace("\\", "\\\\").replace(":", "\\:") for field in entry))
    sys.exit(0)

record("child", os.getpid())
if args[:len(UP)] == UP:
    assert len(args) == len(UP) + 2 and args[-2] == "passwd-file"
    fd = int(re.fullmatch(r"/proc/self/fd/(\d+)", args[-1])[1])
    assert os.get_inheritable(fd)
    assert os.readlink(args[-1]) == "/memfd:mewline-wifi-password (deleted)"
    with open(args[-1], "rb") as f:
        assert f.read() == ENTRY
    assert sys.stdin.buffer.read() == b""
    record("received-via-fd")
else:
    assert args == ASK
    assert os.environ["TERM"] == "dumb" and os.environ["INPUTRC"] == "/dev/null"
    if mode in ("no-prompt", "exited-prompt"):
        if mode == "exited-prompt":
            os.write(1, FRAME)
        sys.exit(0)
    if mode == "stderr-prompt":
        chunks(FRAME, 2)
        time.sleep(30)
    if mode == "polkit":
        chunks(b"System policy prevents activation\n(action_id: org.freedesktop.NetworkManager)\npassword (some-user): ")
    elif mode == "foreign-prompt":
        chunks(FRAME.replace(b"802-11-wireless-security.psk", b"802-1x.password"))
    elif mode == "spoofed-prompt":
        chunks(b"SSID: " + FRAME)
    elif mode == "bare-prompt":
        chunks(FRAME.split(b"\n")[1])
    elif mode == "different-ssid":
        chunks(FRAME.replace(SSID.encode(), b"Different SSID"))
    elif mode == "prompt-with-suffix":
        chunks(FRAME)
        os.write(1, b"(not a prompt)")
    elif mode == "prequeued-repeat":
        chunks(FRAME + b"\n" + FRAME)
    else:
        chunks(WPS_FRAME if mode == "wps" else FRAME)

    assert sys.stdin.buffer.read() == SECRET + b"\n"  # Also wait for EOF; no second line.
    record("received-via-stdin")
    if mode == "repeat":
        chunks(b"\n" + FRAME)
    if mode == "activation-timeout":
        time.sleep(30)
    if mode == "too-much-output":
        os.write(1, b"X" * 5000)
leak()
if mode == "bad-password":
    sys.exit(4)
record("activated")
'''


class PasswordTest(IsolatedWifiTest):
    def setUp(self):
        super().setUp()
        self.log = self.private / "events"
        prompt = b"Password (802-11-wireless-security.psk): "
        banner = f"Passwords or encryption keys are required to access the wireless network '{SSID}'.\n"
        wps_banner = f"Push of the WPS button on the router or a password is required to access the wireless network '{SSID}'.\n"
        entry = b"802-11-wireless-security.psk:\\040\\040:" + "Кот".encode() + b'\\\\x " hall:\\040\\040\n'
        constants = dict(PASSWORD=PASSWORD, SECRET=PASSWORD_BYTES, SSID=SSID, BSSID=BSSID, ENTRY=entry,
                         FRAME=banner.encode() + prompt, WPS_FRAME=wps_banner.encode() + prompt,
                         AP_LIST=ap_list(AP_FIELDS), PROFILE=profile(), KEY_MGMT=key_mgmt(), UP=UP, ASK=ASK)
        fake = self.bin / "nmcli"
        fake.write_text(f"#!{sys.executable} -I\n"
                        + "".join(f"{key} = {value!r}\n" for key, value in constants.items())
                        + FAKE_NMCLI, encoding="utf-8")
        fake.chmod(0o700)
        self.enterContext(patch.object(wifi, "PROMPT_TIMEOUT", 0.75))
        self.enterContext(patch.object(wifi, "ACTIVATION_TIMEOUT", 1.2))
        self.enterContext(patch.object(wifi, "PASSWORD_INPUT_TIMEOUT", 0.1))

    def args(self, *, saved=False, security="WPA2", uuid=UUID):
        return ["connect-password", SSID, security, "yes" if saved else "no", uuid if saved else "", BSSID]

    def prepare(self, mode, args):
        self.log.write_text("")
        os.environ.update(WIFI_TEST_MODE=mode, WIFI_TEST_LOG=str(self.log), WIFI_TEST_SECURITY=args[2])

    def invoke(self, mode, *, args=None, data=PASSWORD_JSON, keep_open=False):
        args = self.args() if args is None else args
        self.prepare(mode, args)
        stdout = io.StringIO()
        reader, writer = os.pipe()
        with os.fdopen(reader, "rb", buffering=0) as source, os.fdopen(writer, "wb", buffering=0) as sink:
            sink.write(data)
            if not keep_open:
                sink.close()
            with (patch.object(wifi.sys, "argv", [str(SCRIPT), *args]), patch.object(wifi.sys, "stdin", source),
                  patch.object(wifi.os, "write", wraps=os.write) as writes, contextlib.redirect_stdout(stdout)):
                code = wifi.main()
        self.assertNotIn(PASSWORD, stdout.getvalue())
        self.assertNotIn(json.dumps(PASSWORD)[1:-1], stdout.getvalue())
        events = [json.loads(line) for line in self.log.read_text().splitlines()]
        for kind, *values in events:
            if kind == "child":
                with self.assertRaises(ProcessLookupError):
                    os.kill(values[0], 0)
        return code, json.loads(stdout.getvalue()), events, [c.args for c in writes.call_args_list]

    def test_cli_preserves_utf8_and_hides_both_child_streams(self):
        for mode, saved, code, message in (
            ("success", False, 0, ""),
            ("bad-password", True, 1, "Wi-Fi activation failed. Check the password and try again."),
        ):
            with self.subTest(saved=saved):
                args = self.args(saved=saved)
                self.prepare(mode, args)
                result = subprocess.run([sys.executable, "-IB", str(SCRIPT), *args], input=PASSWORD_JSON + b"\n",
                                        capture_output=True, timeout=4)
                self.assertEqual((result.returncode, json.loads(result.stdout), result.stderr),
                                 (code, {"success": code == 0, "output": message}, b""))
                self.assertIn('"received-via-fd"' if saved else '"received-via-stdin"', self.log.read_text())
                self.assertNotIn(PASSWORD, self.log.read_text())

    def test_new_sae_accepts_exact_wps_agent_message(self):
        code, response, events, writes = self.invoke("wps", args=self.args(security="WPA3"))
        self.assertEqual((code, response), (0, {"success": True, "output": ""}))
        self.assertIn(["received-via-stdin"], events)
        self.assertEqual([data for _, data in writes], [PASSWORD_BYTES + b"\n"])

    def test_refuses_non_authentic_or_missing_prompts_without_writing(self):
        for mode in ("polkit", "foreign-prompt", "spoofed-prompt", "bare-prompt", "different-ssid",
                     "prompt-with-suffix", "prequeued-repeat", "stderr-prompt", "no-prompt", "exited-prompt"):
            with self.subTest(mode=mode):
                code, response, events, writes = self.invoke(mode)
                self.assertEqual(code, 1)
                self.assertFalse(response["success"])
                self.assertEqual(writes, [])
                self.assertNotIn(["received-via-stdin"], events)

    def test_one_write_only_on_repeat_timeout_and_activation_failure(self):
        for mode in ("repeat", "activation-timeout", "too-much-output", "bad-password"):
            with self.subTest(mode=mode):
                code, response, events, writes = self.invoke(mode)
                self.assertEqual(code, 1)
                self.assertFalse(response["success"])
                self.assertEqual([data for _, data in writes], [PASSWORD_BYTES + b"\n"])
                self.assertIn(["received-via-stdin"], events)
                self.assertNotIn(PASSWORD_BYTES, response["output"].encode())

    def test_success_requires_selected_ssid_bssid_security_and_in_use(self):
        for mode in ("wrong-bssid", "wrong-ssid", "wrong-auth", "inactive", "verification-error"):
            with self.subTest(mode=mode):
                code, response, events, _ = self.invoke(mode)
                self.assertEqual(code, 1)
                self.assertIn("did not activate the selected", response["output"])
                self.assertIn(["activated"], events)

    def test_saved_password_uses_only_passwd_file_and_closes_memfd(self):
        for mode, expected in (("success", 0), ("sae-profile", 0), ("wrong-bssid", 1), ("bad-password", 1)):
            with self.subTest(mode=mode):
                code, response, events, writes = self.invoke(mode, args=self.args(saved=True))
                self.assertEqual(code, expected)
                self.assertEqual(response["success"], expected == 0)
                self.assertIn(["received-via-fd"], events)
                self.assertEqual(len(writes), 1)
                with self.assertRaises(OSError):
                    os.fstat(writes[0][0])

    def test_no_secret_for_enterprise_open_or_changed_ap_or_profile(self):
        cases = (("success", self.args(security="WPA2 802.1X")), ("success", self.args(security="OWE")),
                 ("stale-auth", self.args()), ("enterprise-profile", self.args(saved=True)),
                 ("profile-error", self.args(saved=True)), ("success", self.args(saved=True, uuid="")))
        for mode, args in cases:
            with self.subTest(mode=mode, args=args):
                code, response, events, writes = self.invoke(mode, args=args)
                self.assertEqual(code, 1)
                self.assertFalse(response["success"])
                self.assertEqual(writes, [])
                self.assertFalse(any(event[0] == "child" for event in events))

    def test_invalid_password_inputs_do_not_start_nmcli(self):
        for data in (b"", b'""', b"42", b'"\xff"', b'"\\ud800"', b'"line\\nfeed"', b'"tab\\tcontrol"',
                     b'"embedded\\u0000null"', b'"too short" "second"', PASSWORD_JSON + b'\n"second"',
                     b'"short"', b'"' + b"x" * 64 + b'"', b'"' + b"x" * 4096 + b'"'):
            with self.subTest(data=data[:40]):
                code, response, events, writes = self.invoke("success", data=data)
                self.assertEqual(code, 1)
                self.assertFalse(response["success"])
                self.assertEqual((events, writes), ([], []))

    def test_input_deadline_if_caller_does_not_close_stdin(self):
        code, response, events, writes = self.invoke("success", keep_open=True)
        self.assertEqual(code, 1)
        self.assertIn("waiting for the Wi-Fi password input to close", response["output"])
        self.assertEqual((events, writes), ([], []))


if __name__ == "__main__":
    unittest.main()
