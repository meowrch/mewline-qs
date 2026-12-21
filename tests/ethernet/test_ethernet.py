import contextlib
import importlib.util
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = (
    Path(__file__).resolve().parents[2]
    / "config/quickshell/Modules/ControlCenter/scripts/ethernet.py"
)
spec = importlib.util.spec_from_file_location("ethernet", SCRIPT)
ethernet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ethernet)

SHOW_FIELDS = (
    "GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,"
    "GENERAL.CON-UUID,GENERAL.HWADDR,GENERAL.NM-MANAGED,GENERAL.IS-SOFTWARE,"
    "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS"
)


def block(device, kind="ethernet", state="100 (connected)", connection="",
          uuid="", managed="yes", software="no", addresses=(), gateway="",
          dns=()):
    lines = [
        f"GENERAL.DEVICE:{device}",
        f"GENERAL.TYPE:{kind}",
        f"GENERAL.STATE:{state}",
        f"GENERAL.CONNECTION:{connection}",
        f"GENERAL.CON-UUID:{uuid}",
        "GENERAL.HWADDR:AA:BB:CC:DD:EE:FF",
        f"GENERAL.NM-MANAGED:{managed}",
    ]
    if software is not None:
        lines.append(f"GENERAL.IS-SOFTWARE:{software}")

    for index, address in enumerate(addresses, 1):
        lines.append(f"IP4.ADDRESS[{index}]:{address}")

    if gateway:
        lines.append(f"IP4.GATEWAY:{gateway}")

    for index, server in enumerate(dns, 1):
        lines.append(f"IP4.DNS[{index}]:{server}")

    return "\n".join(lines) + "\n\n"


def nmcli(args, out="", err="", code=0):
    return subprocess.CompletedProcess(["nmcli", *args], code, out, err)


class EthernetTest(unittest.TestCase):
    def setUp(self):
        self.private = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.sysfs = self.private / "net"
        self.sysfs.mkdir()
        self.enterContext(patch.object(ethernet, "SYSFS_NET", self.sysfs))

    def add_device(self, name, physical=True, speed=1000, carrier="1"):
        net = self.sysfs / name
        net.mkdir()
        if physical:
            (net / "device").mkdir()

        if speed is not None:
            (net / "speed").write_text(f"{speed}\n")

        if carrier is not None:
            (net / "carrier").write_text(f"{carrier}\n")

    def invoke(self, args, *fixtures):
        stdout = io.StringIO()
        with (
            patch.object(ethernet.sys, "argv", [str(SCRIPT), *args]),
            patch.object(ethernet.subprocess, "run", side_effect=fixtures) as run,
            contextlib.redirect_stdout(stdout),
        ):
            code = ethernet.main()
        self.assertEqual([call.args[0] for call in run.call_args_list], [f.args for f in fixtures])
        return code, json.loads(stdout.getvalue())

    def show_args(self):
        return ["-t", "-f", SHOW_FIELDS, "device", "show"]

    def test_status_skips_virtual_and_unmanaged_adapters(self):
        self.add_device("enp4s0", speed=2500)
        self.add_device("veth1234", physical=False, speed=10000)
        self.add_device("eth1", speed=None, carrier="0")
        output = (
            block("enp4s0", connection="Wired", uuid="u-1", addresses=["192.168.1.10/24", "10.0.0.2/24"],
                  gateway="192.168.1.1", dns=["192.168.1.1", "1.1.1.1"])
            + block("veth1234", software="yes")
            + block("eth1", state="30 (disconnected)", managed="no", software=None)
        )
        code, status = self.invoke(["status"], nmcli(self.show_args(), output))
        self.assertEqual(code, 0)
        self.assertTrue(status["connected"])
        self.assertEqual(status["connected_device"], "enp4s0")
        self.assertEqual(len(status["devices"]), 2)
        self.assertEqual(status["devices"][0], {
            "device": "enp4s0",
            "state": "connected",
            "connected": True,
            "connection": "Wired",
            "uuid": "u-1",
            "mac": "AA:BB:CC:DD:EE:FF",
            "ip4": ["192.168.1.10/24", "10.0.0.2/24"],
            "gateway": "192.168.1.1",
            "dns": ["192.168.1.1", "1.1.1.1"],
            "speed": 2500,
            "carrier": True,
            "managed": True,
        })
        self.assertEqual(status["devices"][1]["device"], "eth1")
        self.assertFalse(status["devices"][1]["connected"])
        self.assertEqual(status["devices"][1]["carrier"], False)
        self.assertEqual(status["devices"][1]["managed"], False)

    def test_escaped_terse_fields_are_parsed(self):
        self.add_device("enp1s0", speed=1000)
        output = (
            "GENERAL.DEVICE:enp1s0\n"
            "GENERAL.TYPE:ethernet\n"
            "GENERAL.STATE:100 (connected)\n"
            "GENERAL.CONNECTION:Office \\: Lab\n"
            "GENERAL.NM-MANAGED:yes\n"
            "GENERAL.IS-SOFTWARE:no\n"
            "IP4.ADDRESS[1]:10.0.0.5/24\n\n"
        )
        code, status = self.invoke(["status"], nmcli(self.show_args(), output))
        self.assertEqual(code, 0)
        self.assertEqual(status["devices"][0]["connection"], "Office : Lab")

    def test_status_falls_back_when_software_field_is_unsupported(self):
        self.add_device("enp2s0", speed=1000)
        fallback_fields = (
            "GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,"
            "GENERAL.HWADDR,GENERAL.NM-MANAGED,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS"
        )
        output = (
            "GENERAL.DEVICE:enp2s0\n"
            "GENERAL.TYPE:ethernet\n"
            "GENERAL.STATE:100 (connected)\n"
            "GENERAL.CONNECTION:Wired\n"
            "GENERAL.HWADDR:AA:BB:CC:DD:EE:FF\n"
            "GENERAL.NM-MANAGED:yes\n\n"
        )
        code, status = self.invoke(
            ["status"],
            nmcli(self.show_args(), "", "invalid field GENERAL.IS-SOFTWARE", 2),
            nmcli(["-t", "-f", fallback_fields, "device", "show"], output),
        )
        self.assertEqual(code, 0)
        self.assertEqual(status["connected_device"], "enp2s0")

    def test_connect_and_disconnect_validate_device_names(self):
        for action in ("connect", "disconnect"):
            for name in ("", "enp4s0;rm", "../enp4s0", "a" * 33):
                with self.subTest(action=action, name=name):
                    code, response = self.invoke([action, name])
                    self.assertEqual(code, 1)
                    self.assertFalse(response["success"])

    def test_connect_and_disconnect_only_touch_known_adapters(self):
        self.add_device("enp4s0", speed=1000)
        self.add_device("eth0", speed=1000, carrier="0")
        disconnected = (
            block("enp4s0", state="30 (disconnected)", connection="Wired", uuid="u-1")
            + block("eth0", state="30 (disconnected)", software=None)
        )
        connected = block("enp4s0", connection="Wired", uuid="u-1") + block("eth0", state="30 (disconnected)")

        self.assertEqual(
            self.invoke(["connect", "enp4s0"], nmcli(self.show_args(), disconnected),
                        nmcli(["device", "connect", "enp4s0"], "Connection successfully activated\n")),
            (0, {"success": True, "output": "Connection successfully activated"}),
        )
        self.assertEqual(
            self.invoke(["connect", "enp4s0"], nmcli(self.show_args(), connected)),
            (0, {"success": True, "output": ""}),
        )
        self.assertEqual(
            self.invoke(["disconnect", "enp4s0"], nmcli(self.show_args(), connected),
                        nmcli(["device", "disconnect", "enp4s0"], "")),
            (0, {"success": True, "output": ""}),
        )
        code, response = self.invoke(["connect", "enp4s0"], nmcli(self.show_args(), disconnected),
                                     nmcli(["device", "connect", "enp4s0"], "", "not authorized", 4))
        self.assertEqual(code, 1)
        self.assertEqual(response, {"success": False, "output": "not authorized"})

    def test_status_is_safe_when_nmcli_is_unavailable(self):
        code, status = self.invoke(
            ["status"],
            nmcli(self.show_args(), "", "NetworkManager is not running", 8),
            nmcli(["-t", "-f", (
                "GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,"
                "GENERAL.HWADDR,GENERAL.NM-MANAGED,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS"
            ), "device", "show"], "", "NetworkManager is not running", 8),
        )
        self.assertEqual(code, 0)
        self.assertEqual(status, {"devices": [], "connected": False, "connected_device": ""})


if __name__ == "__main__":
    unittest.main()
