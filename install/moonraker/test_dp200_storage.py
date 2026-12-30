#!/usr/bin/env python3
"""PC test of dp200_storage.py inside the real Moonraker: a server with the
shipped configuration's section, real uploads over HTTP. Linux or WSL.

    python3 test_dp200_storage.py MOONRAKER_DIR [SITE_PACKAGES] [--stock]

MOONRAKER_DIR   home/klipper/moonraker of a payload or a checkout
SITE_PACKAGES   the payload's moonraker-env/lib/python3.*/site-packages, when
                this Python has no tornado etc. of its own. Its ARM modules do
                not load on a PC: delete the .so files in a copy (tornado and
                markupsafe have Python versions of theirs; the multipart
                parser is replaced by a small one below)
--stock         without our component: what Moonraker does by itself

The size of the file system is simulated (os.statvfs reports a fixed size
minus what is in the data folder; writes past it fail with ENOSPC). Nothing
here has seen UBIFS."""
import asyncio, enum, errno, json, logging, os, pathlib, shutil, sys, tempfile, types

HERE = pathlib.Path(__file__).resolve().parent
CONF = HERE.parent / "rootfs/home/klipper/printer_data/config"
ARGS = [a for a in sys.argv[1:] if a != "--stock"]
STOCK = "--stock" in sys.argv
sys.path[:0] = ARGS
MB = 1024 * 1024


class SmallParser:
    """Stand-in for streaming_form_data's compiled parser (well-formed
    bodies only)."""
    unexpected_part_name = ""

    def __init__(self, delimiter, ender, strict):
        self.mark, self.targets = delimiter[:-2], {}
        self.buf, self.cur, self.state = b"\r\n", [], "head"

    def register(self, name, target, matches=None):
        self.targets.setdefault(name, []).append(target)

    def data_received(self, data):
        self.buf += data
        while True:
            if self.state == "head":
                end = self.buf.find(b"\r\n\r\n", 2)
                if end < 0:
                    return 0
                head, self.buf = self.buf[:end].decode(), self.buf[end + 4:]
                part = dict(p.strip().split("=", 1) for p in head.split(
                    "Content-Disposition: form-data;")[1].splitlines()[0].split(";"))
                part = {k: v.strip('"') for k, v in part.items()}
                self.cur = self.targets.get(part["name"], [])
                for t in self.cur:
                    if "filename" in part:
                        t.set_multipart_filename(part["filename"])
                    t.start()
                self.state = "body"
            pos = self.buf.find(self.mark)
            keep = len(self.mark) + 2
            if pos < 0:
                data, self.buf = self.buf[:-keep], self.buf[-keep:]
                for t in self.cur:
                    t.data_received(data)
                return 0
            if len(self.buf) < pos + keep:
                return 0
            for t in self.cur:
                t.data_received(self.buf[:pos])
                t.finish()
            last = self.buf[pos + keep - 2:pos + keep] == b"--"
            self.buf = self.buf[pos:]
            self.state = "done" if last else "head"
            if last:
                return 0


try:
    import streaming_form_data
except ModuleNotFoundError:
    sys.modules.pop("streaming_form_data", None)
    stub = types.ModuleType("streaming_form_data._parser")
    stub._Parser = SmallParser
    stub.ErrorGroup = enum.IntEnum("ErrorGroup", {
        "Internal": 100, "Delimiting": 200, "PartHeaders": 300, "UnexpectedPart": 400})
    sys.modules["streaming_form_data._parser"] = stub
import streaming_form_data.targets as targets
import moonraker.components
import moonraker.components.http_client as http_client
import moonraker.server as server_mod
from moonraker.eventloop import EventLoop
moonraker.components.__path__.append(str(HERE))


async def offline(*args, **kwargs):
    raise OSError("the test stays off the network")

http_client.HttpClient.request = offline
failed = 0


def check(what, ok, detail=""):
    global failed
    failed += not ok
    print("%s  %s%s" % ("ok  " if ok else "FAIL", what, "" if ok else "  <- %s" % (detail,)))


class Disk:
    """A file system of a fixed size: everything below one folder."""
    def __init__(self, root, size):
        self.root, self.size = str(root), size
        self.real, self.write = os.statvfs, targets.FileTarget.on_data_received
        os.statvfs = self.statvfs
        disk = self

        def on_data(target, chunk):
            target._fd.flush()
            if disk.free() < len(chunk):
                raise OSError(errno.ENOSPC, "No space left on device")
            disk.write(target, chunk)
        targets.FileTarget.on_data_received = on_data

    def free(self):
        used = 0
        for d, _, names in os.walk(self.root):
            for n in names:
                try:
                    used += os.stat(os.path.join(d, n)).st_size
                except OSError:
                    pass
        return max(self.size - used, 0)

    def statvfs(self, path):
        if not os.path.realpath(path).startswith(self.root):
            return self.real(path)
        blocks = self.free() // 4096
        return types.SimpleNamespace(
            f_bavail=blocks, f_bfree=blocks, f_frsize=4096, f_blocks=self.size // 4096)


def gcode(size, word="G1 X10.123 Y20.456 E0.0345\n"):
    return ("; test\n" + word * (size // len(word))).encode()


async def upload(*args, **kwargs):
    """post_file, with an end when no answer comes. (Under WSL1 a connection
    that the server broke off looks like that; on Windows, and by Tornado's
    code, the client gets a reset at once.)"""
    try:
        return await asyncio.wait_for(post_file(*args, **kwargs), 15)
    except asyncio.TimeoutError:
        return -1, {"error": "no answer"}


async def post_file(port, name, data, path="/server/files/upload", length=None, cut=None, **form):
    """POST a file; returns (HTTP status, JSON). cut: hang up after so many bytes."""
    b = "----dp200test"
    body = b"".join(b'--%s\r\nContent-Disposition: form-data; name="%s"\r\n\r\n%s\r\n'
                    % (b.encode(), k.encode(), v.encode()) for k, v in form.items())
    body += ('--%s\r\nContent-Disposition: form-data; name="file"; filename="%s"\r\n'
             'Content-Type: application/octet-stream\r\n\r\n' % (b, name)).encode()
    body += data + ("\r\n--%s--\r\n" % b).encode()
    r, w = await asyncio.open_connection("127.0.0.1", port)
    w.write(("POST %s HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nContent-Type: "
             "multipart/form-data; boundary=%s\r\nContent-Length: %d\r\n\r\n"
             % (path, b, length or len(body))).encode())
    try:
        if cut:
            w.write(body[:cut])
            await w.drain()
            await asyncio.sleep(.3)
            w.close()
            return 0, {}
        for i in range(0, len(body), 65536):
            w.write(body[i:i + 65536])
            await w.drain()
        answer = await r.read()
    except (ConnectionError, OSError) as e:
        return -1, {"error": repr(e)}
    finally:
        w.close()
    head, _, rest = answer.partition(b"\r\n\r\n")
    try:
        return int(head.split()[1]), json.loads(rest)
    except (IndexError, ValueError):
        return -1, {"answer": answer[:200].decode("latin1")}


async def get(port, path):
    r, w = await asyncio.open_connection("127.0.0.1", port)
    w.write(("GET %s HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n" % path).encode())
    answer = await r.read()
    w.close()
    return json.loads(answer.partition(b"\r\n\r\n")[2])


def our_section():
    text = (CONF / "dp200_moonraker.conf").read_text(encoding="utf-8")
    return "[dp200_storage]" + text.split("\n[dp200_storage]")[1].split("\n[")[0] + "\n"


def make_server(data, conf, port):
    (data / "config").mkdir(parents=True, exist_ok=True)
    (data / "logs").mkdir(exist_ok=True)
    (data / "config/moonraker.conf").write_text(conf)
    app_args = {
        "data_path": str(data), "is_default_data_path": False,
        "config_file": str(data / "config/moonraker.conf"), "startup_warnings": [],
        "verbose": False, "debug": False, "asyncio_debug": False,
        "is_backup_config": False, "is_python_package": False, "instance_uuid": "0" * 32,
        "unix_socket_path": str(data / "moonraker.sock"), "structured_logging": False,
        "software_version": "test", "python_version": sys.version, "msgspec_enabled": False,
        "uvloop_enabled": False}
    log = server_mod.LogManager(app_args, [])
    loop = EventLoop()
    # Moonraker's log goes to the file $MOONRAKER_LOG, not between our lines
    logging.getLogger().handlers[:] = [
        logging.FileHandler(os.environ.get("MOONRAKER_LOG", os.devnull))]
    server = server_mod.Server(app_args, log, loop)
    server.load_components()
    return server


async def with_server(data, extra, port, job):
    conf = "[server]\nhost: 127.0.0.1\nport: %d\n[machine]\nprovider: none\n" \
        "validate_service: False\nvalidate_config: False\n[octoprint_compat]\n" \
        "[authorization]\ntrusted_clients:\n    127.0.0.1\n[file_manager]\n" \
        "enable_object_processing: False\n%s" % (port, extra)
    server = make_server(data, conf, port)
    await server.server_init(start_server=False)
    await server.start_server(connect_to_klippy=False)
    lines = []
    server.register_event_handler("server:gcode_response", lines.append)
    try:
        return await job(server, port, lines)
    finally:
        await server.moonraker_app.close()
        for c in server.components.values():
            if hasattr(c, "close") and c is not server.moonraker_app:
                ret = c.close()
                if ret is not None:
                    await ret


async def emptied(folder):
    """Waits for a file to go away (a loaded PC takes a while)."""
    for _ in range(100):
        if not left(folder):
            return True
        await asyncio.sleep(.1)
    return False


def left(folder):
    return sorted(str(p.relative_to(folder)) for p in pathlib.Path(folder).rglob("*") if p.is_file())


async def stock_run(server, port, lines):
    print("Moonraker by itself (temporary folder and G-code on one full disk):")
    g = server.lookup_component("file_manager").get_directory()
    tmp = tempfile.gettempdir()
    print(" 10 MB  ->", (await upload(port, "ok.gcode", gcode(10 * MB)))[0], left(g))
    print(" 60 MB  ->", await upload(port, "big.gcode", gcode(60 * MB)), left(g), left(tmp))
    await asyncio.sleep(1.1)              # its temporary names count seconds
    print(" hang up after 5 MB ->", (await upload(
        port, "cut.gcode", gcode(10 * MB), cut=5 * MB))[0])
    await asyncio.sleep(.5)
    print(" left behind:", [(n, os.path.getsize(os.path.join(tmp, n))) for n in left(tmp)])


async def our_run(server, port, lines):
    comp = server.lookup_component("dp200_storage")
    fm = server.lookup_component("file_manager")
    g, tmp = comp.gcodes, comp.tmp_dir
    check("component loaded, no warnings", not server.get_warnings() and
          not server.failed_components, (server.get_warnings(), server.failed_components))
    check("a leftover of a power cut is gone", left(tmp) == [], left(tmp))
    comp.shrink = 1                        # as on a card; UBIFS further down

    st, js = await upload(port, "ok.gcode", gcode(10 * MB))
    check("10 MB fits: stored", st == 201 and left(g) == ["ok.gcode"], (st, js, left(g)))
    check("  content complete", os.path.getsize(g + "/ok.gcode") == len(gcode(10 * MB)))
    check("  metadata, file list", "ok.gcode" in fm.get_file_list("gcodes"))
    check("  nothing left in the temporary folder", left(tmp) == [], left(tmp))
    st, js = await upload(port, "sub.gcode", gcode(2 * MB), path="/api/files/local")
    check("the slicers' address (OctoPrint) works", st == 201, (st, js))
    os.utime(g + "/ok.gcode", (1000, 1000))

    st, js = await upload(port, "big.gcode", gcode(30 * MB))
    msg = js.get("error", {}).get("message", "")
    check("30 MB does not fit: 507", st == 507, (st, js))
    check("  the answer says why", "no room for 30 MB on the internal storage" in msg and
          "15 MB stay reserved" in msg, msg)
    await asyncio.sleep(.1)
    check("  and Mainsail's console line", len(lines) == 1 and lines[0].startswith("!! Upload refused")
          and lines[0].index("ok.gcode (10 MB)") < lines[0].index("sub.gcode"), lines)
    print("      " + "\n      ".join(lines))
    check("  no file, no rest", left(g) == ["ok.gcode", "sub.gcode"] and not left(tmp), (left(g), left(tmp)))
    lines.clear()
    st, js = await upload(port, "big2.gcode", gcode(30 * MB), path="/api/files/local")
    check("the same at the slicers' address", st == 507 and "no room" in js["error"]["message"], (st, js))

    comp.shrink = 4                        # UBIFS: only the running check can tell
    st, js = await upload(port, "ubi.gcode", gcode(30 * MB))
    check("UBIFS: stopped while it is stored: 507", st == 507 and "no room" in js["error"]["message"], (st, js))
    check("  no file, no rest", left(g) == ["ok.gcode", "sub.gcode"] and not left(tmp), (left(g), left(tmp)))
    fsync, seen = os.fsync, []
    free, os.fsync = comp.free, lambda fd: seen.append(fd)
    comp.free = lambda path=None: free() + (30 * MB if seen else 0)
    st, js = await upload(port, "late.gcode", gcode(24 * MB))
    check("UBIFS: room that shows only after a sync counts", st == 201 and seen, (st, js))
    comp.free, os.fsync = free, fsync
    os.remove(g + "/late.gcode")

    pathlib.Path(g + "/fill.bin").write_bytes(bytes(24 * MB))
    check("(now below the reserve: %s free)" % (comp.free() // MB), comp.free() < comp.reserve)
    st, js = await upload(port, "printer.cfg", b"[printer]\n", root="config")
    check("a config file may use the reserve", st == 201 and "printer.cfg" in left(fm.get_directory("config")), (st, js))
    pathlib.Path(g + "/fill2.bin").write_bytes(bytes(comp.free() - 100000))
    st, js = await upload(port, "a.cfg", b"#" * 300000, root="config")
    check("  until the disk is really full: 507, no rest", st == 507 and not left(tmp)
          and "a.cfg" not in left(fm.get_directory("config")), (st, js))
    os.remove(g + "/fill.bin"); os.remove(g + "/fill2.bin")

    await upload(port, "cut.gcode", gcode(10 * MB), cut=5 * MB)
    check("a canceled upload leaves nothing", await emptied(tmp) and "cut.gcode" not in left(g), left(tmp))
    lines.clear()
    for _ in range(3):                     # hang up when all is sent, before the answer
        await upload(port, "cut.gcode", gcode(2 * MB), cut=10 ** 9)
    check("  also at the very end, and nobody is told it was refused",
          await emptied(tmp) and not lines, (left(tmp), lines))
    if "cut.gcode" in left(g):
        os.remove(g + "/cut.gcode")
    st, js = await upload(port, "after.gcode", gcode(MB))
    check("and the next one works", st == 201, (st, js))

    os.remove(g + "/after.gcode")
    both = await asyncio.gather(*(upload(port, "two%d.gcode" % i, gcode(15 * MB)) for i in range(2)))
    check("two at once, room for one: at most one is stored, reserve kept", 507 in [b[0] for b in both]
          and comp.free() >= comp.reserve and await emptied(tmp), (both, comp.free() // MB))
    for n in left(g):
        if n.startswith("two"):
            os.remove(os.path.join(g, n))
    await upload(port, "after.gcode", gcode(MB))

    write = targets.FileTarget.on_data_received
    def broken(target, chunk):
        raise OSError(errno.EIO, "Input/output error")
    targets.FileTarget.on_data_received = broken
    lines.clear()
    st, js = await upload(port, "eio.gcode", gcode(3 * MB))
    targets.FileTarget.on_data_received = write
    await asyncio.sleep(.1)
    check("another write error: an answer with the reason", st == 500 and
          "internal storage (Input/output error)" in js["error"]["message"] and len(lines) == 1, (st, js, lines))
    check("  no file, no rest", "eio.gcode" not in left(g) and not left(tmp), (left(g), left(tmp)))

    js = (await get(port, "/server/dp200_storage/status?count=2"))["result"]
    check("status", js["external"] is False and js["reserve"] == 15 * MB and
          [f["path"] for f in js["oldest_files"]] == ["ok.gcode", "sub.gcode"], js)
    server.lookup_component("job_state").last_print_stats = {"state": "paused", "filename": "ok.gcode"}
    check("  the running print's file is not offered",
          [f["path"] for f in comp.oldest(9)] == ["sub.gcode", "after.gcode"], comp.oldest(9))
    js = (await get(port, "/server/files/directory?path=gcodes"))["result"]
    check("Mainsail's own free space line still works", js["disk_usage"]["free"] > 0, js.keys())


async def card_run(server, port, lines):
    comp = server.lookup_component("dp200_storage")
    check("card mounted over the folder: seen, temporary folder on it",
          comp.external and comp.tmp_dir.startswith(comp.gcodes), (comp.external, comp.tmp_dir))
    events = []
    server.register_event_handler("file_manager:filelist_changed", events.append)
    st, js = await upload(port, "ok.gcode", gcode(3 * MB))
    await asyncio.sleep(1.5)
    names = [(e["action"], e["item"]["path"]) for e in events
             if e["item"]["root"] == "gcodes" and e["action"] != "create_dir"]
    check("  upload stored, one notification", st == 201 and names == [("create_file", "ok.gcode")]
          and left(comp.gcodes) == ["ok.gcode"], (st, js, names, left(comp.gcodes)))
    free = comp.free
    comp.free = lambda path=None: 5 * MB if path is None else free(path)
    st, js = await upload(port, "no.gcode", gcode(3 * MB))
    check("  refusal names the card", st == 507 and "on the card or stick" in js["error"]["message"], (st, js))
    comp.free = free
    # Mainsail puts a dropped .stl or .3mf into config: from the card to the flash
    config = server.lookup_component("file_manager").get_directory("config")
    st, js = await upload(port, "ok.zip", gcode(3 * MB), root="config")
    check("  a file for config: stored on the flash", st == 201 and "ok.zip" in left(config), (st, js))
    comp.free = lambda path=None: 5 * MB if path == comp.data else free(path)
    lines.clear()
    st, js = await upload(port, "part.3mf", gcode(3 * MB), root="config")
    await asyncio.sleep(.1)
    check("  and refused when the flash has no room for it", st == 507 and "on the internal storage" in
          js["error"]["message"] and "part.3mf" not in left(config) and not left(comp.tmp_dir)
          and len(lines) == 1, (st, js, lines))
    comp.free = free
    # the card is pulled: its folder cannot be written to any more
    os.rmdir(comp.tmp_dir)
    st, js = await upload(port, "printer.cfg", b"[printer]\n", root="config")
    check("card pulled: printer.cfg can still be saved", st == 201 and "printer.cfg" in left(config), (st, js))
    st, js = await upload(port, "gone.gcode", gcode(3 * MB))
    check("  G-code: an answer that names the card", st == 500 and
          "cannot write to the card or stick" in js["error"]["message"], (st, js))


async def conf_run(data):
    """The shipped files as they are: does every section load? (no start:
    the updater would ask GitHub)"""
    (data / "config").mkdir(parents=True)
    shutil.copy(CONF / "dp200_moonraker.conf", data / "config")
    server = make_server(data, (CONF / "moonraker.conf").read_text(encoding="utf-8"), 0)
    check("shipped configuration loads", not server.failed_components and
          "dp200_storage" in server.components, (server.failed_components, server.get_warnings()))


def main():
    base = pathlib.Path(tempfile.mkdtemp(prefix="dp200_storage_test_"))
    other = pathlib.Path(tempfile.mkdtemp(prefix="dp200_storage_test_", dir="/dev/shm"))
    try:
        data = base / "printer_data"
        data.mkdir()
        tempfile.tempdir = str(base / "tmp")
        (base / "tmp").mkdir()
        disk = Disk(base, 48 * MB)
        if STOCK:
            asyncio.run(with_server(data, "", 17125, stock_run))
            return
        (data / ".upload_tmp").mkdir()
        (data / ".upload_tmp/1-1.mru").write_bytes(b"x")
        asyncio.run(with_server(data, our_section(), 17125, our_run))
        if os.stat(other).st_dev != os.stat(base).st_dev:
            data = base / "pd2"
            data.mkdir()
            (data / "gcodes").symlink_to(other)
            asyncio.run(with_server(data, our_section(), 17126, card_run))
        else:
            print("skip  card test: /dev/shm is no file system of its own here")
        asyncio.run(conf_run(base / "pd3"))
    finally:
        shutil.rmtree(base, ignore_errors=True)
        shutil.rmtree(other, ignore_errors=True)
    print("FAILED: %d" % failed if failed else "ALL OK")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
