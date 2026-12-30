"""Exercise a disposable, signed YallaNotch development bundle."""
import argparse
import datetime
import json
import os
from pathlib import Path
import plistlib
import select
import subprocess
import sys
import tempfile
import time
from unittest.mock import patch

DEV_ID = "com.mostafaghonem.yallanotch.dev"


def require(condition):
    if not condition:
        raise ValueError("check failed")


def temporary_root():
    return Path(subprocess.check_output(
        ["/usr/bin/getconf", "DARWIN_USER_TEMP_DIR"], text=True, timeout=10,
    ).rstrip("\n")).resolve(strict=True)


def verified_executable(app):
    app = app.absolute()
    require(not app.is_symlink())
    app = app.resolve(strict=True)
    require(temporary_root() in app.parents and app.name == "YallaNotch.app")
    plist = app / "Contents/Info.plist"
    executable = app / "Contents/MacOS/YallaNotch"
    require(plist.resolve(strict=True) == plist and executable.resolve(strict=True) == executable)
    with plist.open("rb") as stream:
        info = plistlib.load(stream)
    require(info["CFBundleIdentifier"] == DEV_ID and info["CFBundleExecutable"] == executable.name)

    check = subprocess.run(
        ["/usr/bin/codesign", "--verify", "--deep", "--strict", "-R",
         f'=identifier "{DEV_ID}"', str(app)],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10,
    )
    require(check.returncode == 0)
    return executable


def launch(app):
    executable = verified_executable(app)
    return subprocess.Popen(
        [str(executable), "--mcp"], stdin=subprocess.PIPE,
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0,
    )


def check_rejection(identifier, signature_status, symlink=False):
    with tempfile.TemporaryDirectory(dir=temporary_root()) as directory:
        app = Path(directory) / "YallaNotch.app"
        executable = app / "Contents/MacOS/YallaNotch"
        executable.parent.mkdir(parents=True)
        executable.touch(mode=0o755)
        with (app / "Contents/Info.plist").open("wb") as stream:
            plistlib.dump({"CFBundleIdentifier": identifier,
                           "CFBundleExecutable": "YallaNotch"}, stream)
        if symlink:
            link = Path(directory) / "link" / app.name
            link.parent.mkdir()
            link.symlink_to(app)
            app = link
        root = temporary_root()
        with patch.object(sys.modules[__name__], "temporary_root", return_value=root), \
                patch("subprocess.run") as verify, patch("subprocess.Popen") as start:
            verify.return_value.returncode = signature_status
            try:
                launch(app)
            except ValueError:
                pass
            else:
                raise AssertionError("bundle accepted")
            start.assert_not_called()
            require(verify.called == (identifier == DEV_ID and not symlink))


def test_rejects_symlink():
    check_rejection(DEV_ID, 0, symlink=True)


def test_rejects_production_bundle():
    check_rejection("com.mostafaghonem.yallanotch", 0)


def test_rejects_invalid_signature():
    check_rejection(DEV_ID, 1)


def run_case(case, *args):
    try:
        case(*args)
    except Exception:
        print(case.__name__, "FAIL", flush=True)
        return False
    print(case.__name__, "PASS", flush=True)
    return True


LEGACY = "2025-11-25"
MODERN = "2026-07-28"
TOOLS = ["get_day", "add_tasks", "set_task_done", "start_focus", "stop_focus", "show_alert"]


def unique_object(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs))
    return obj


def reject_constant(value):
    raise ValueError("invalid JSON constant")


def parse_reply(line, request_id):
    require(line.endswith(b"\n") and line.count(b"\n") == 1)
    reply = json.loads(line.decode("utf-8"), object_pairs_hook=unique_object,
                       parse_constant=reject_constant)
    require(isinstance(reply, dict))
    require(set(reply) == {"jsonrpc", "id", "result"} and reply["jsonrpc"] == "2.0")
    require(type(reply["id"]) is int and reply["id"] == request_id)
    require(isinstance(reply["result"], dict))
    return reply["result"]


def test_parser():
    valid = b'{"jsonrpc":"2.0","id":1,"result":{}}\n'
    require(parse_reply(valid, 1) == {})
    for line in (valid[:-1], valid.replace(b":1", b":true"), valid.replace(b":1", b":2"),
                 valid.replace(b":1", b':1,"id":1'), valid.replace(b"{}", b'{"x":NaN}'),
                 b"debug\n", b"\xff\n", valid + valid, valid.replace(b"result", b"error")):
        try:
            parse_reply(line, 1)
        except ValueError:
            continue
        raise AssertionError("invalid reply accepted")


class Client:
    def __init__(self, process):
        self.process = process
        self.request_id = 0

    def send(self, message):
        data = json.dumps({"jsonrpc": "2.0", **message}).encode() + b"\n"
        require(self.process.stdin.write(data) == len(data))

    def request(self, method, params):
        self.request_id += 1
        deadline = time.monotonic() + 10
        self.send(dict(method=method, params=params, id=self.request_id))
        line = bytearray()
        while not line.endswith(b"\n"):
            remaining = deadline - time.monotonic()
            require(remaining > 0 and select.select([self.process.stdout], [], [], remaining)[0])
            chunk = os.read(self.process.stdout.fileno(), 65536)
            require(chunk)
            line.extend(chunk)
            require(len(line) <= 1024 * 1024 + 1 and line.count(b"\n") <= 1)
        return parse_reply(line, self.request_id)

    def names(self, params=None):
        result = self.request("tools/list", params or {})
        if params:
            require(result["resultType"] == "complete")
        require(isinstance(result["tools"], list))
        return [tool["name"] for tool in result["tools"]]

    def initialize(self, expected):
        result = self.request("initialize", dict(
            protocolVersion=LEGACY, capabilities={}, clientInfo=dict(name="check-mcp", version="1"),
        ))
        require(result["protocolVersion"] == LEGACY and "tools" in result["capabilities"])
        self.send(dict(method="notifications/initialized"))
        params = {"_meta": {
            "io.modelcontextprotocol/protocolVersion": MODERN,
            "io.modelcontextprotocol/clientCapabilities": {},
        }}
        discovery = self.request("server/discover", params)
        require(discovery["supportedVersions"] == [MODERN, LEGACY])
        require(discovery["resultType"] == "complete" and "tools" in discovery["capabilities"])
        require(self.names(params) == expected)

    def text(self, name, args, error):
        result = self.request("tools/call", dict(name=name, arguments=args))
        require(result.get("isError", False) is error)
        block = result["content"][0]
        require(block["type"] == "text" and isinstance(block["text"], str))
        return block["text"]

    def call(self, name, args):
        return json.loads(self.text(name, args, False))

    def failure(self, name, args):
        return self.text(name, args, True).split(":", 1)[0]


def test_off(client):
    require(client.names() == [])
    require(client.failure("get_day", {}) == "unavailable")


def test_on(client, row):
    require(client.names() == TOOLS)
    require(client.call("get_day", {})["busy"] is None)
    task_id, = client.call("add_tasks", {"tasks": [row]})["added"]
    require(client.call("set_task_done", {"id": task_id, "done": True})["done"] is True)
    tasks = client.call("get_day", {"date": row["date"]})["tasks"]
    require(any(task["id"] == task_id and task["done"] is True for task in tasks))
    require(client.call("start_focus", {"minutes": 25})["minutes"] == 25)
    require(client.call("stop_focus", {})["stopped"] is True)
    require(client.call("show_alert", {"text": "Build finished"})["accepted"] is True)


def test_revocation(client, row):
    print("test_revocation WAIT", flush=True)
    input()
    require(client.names() == [])
    require(client.failure("add_tasks", {"tasks": [row]}) == "unavailable")
    require(client.names() == [])


def test_early_return():
    with patch("builtins.input"), patch("builtins.print"), patch.object(Client, "request") as request:
        request.return_value = {"tools": [{"name": name} for name in TOOLS]}
        try:
            test_revocation(Client(None), {})
        except ValueError:
            pass
        else:
            raise AssertionError("revocation check accepted enabled connection")
        request.assert_called_once_with("tools/list", {})


def run(app, mode):
    process = launch(app)
    try:
        client = Client(process)
        client.initialize(TOOLS if mode == "on" else [])
        if mode == "off":
            success = run_case(test_off, client)
        else:
            tomorrow = (datetime.date.today() + datetime.timedelta(days=1)).isoformat()
            row = dict(title="MCP تجربة", date=tomorrow, start="10:00", end="10:30")
            success = run_case(test_on, client, row) and run_case(test_revocation, client, row)
        process.stdin.close()
        require(process.wait(timeout=10) == 0)
        require(select.select([process.stdout], [], [], 1)[0] and process.stdout.read(1) == b"")
        return success
    finally:
        if process.poll() is None:
            process.kill()
        process.wait()
        process.stdin.close()
        process.stdout.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--app", type=Path)
    parser.add_argument("--mode", choices=["off", "on"],
                        help="on writes a task once. At WAIT, disable MCP and press Return.")
    options = parser.parse_args()
    if options.self_test and options.app is None and options.mode is None:
        cases = [test_rejects_production_bundle, test_rejects_invalid_signature,
                 test_rejects_symlink, test_parser, test_early_return]
        raise SystemExit(not all([run_case(case) for case in cases]))
    if options.self_test or options.app is None or options.mode is None:
        parser.error("use --self-test or --app PATH --mode off|on")
    try:
        success = run(options.app, options.mode)
    except (Exception, KeyboardInterrupt):
        print("test_transport FAIL")
        success = False
    raise SystemExit(not success)
