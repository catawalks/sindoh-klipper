# Moonraker component [dp200_storage]: room for G-code on a small flash.
#
# Moonraker takes an upload of any size into /tmp first (on the DP200 a RAM
# disk of 64 MB) and moves it into the G-code folder afterwards, without
# asking whether it fits. This component
#  - refuses an upload that would leave less than reserve_mb free on the file
#    system that holds the G-code, and says why;
#  - collects uploads next to the G-code folder, on the same file system: the
#    size of /tmp is no limit any more, and the last step is a rename;
#  - answers a write error (a card that was pulled) with its reason, where
#    Moonraker breaks the connection off and leaves the partial file;
#  - answers GET /server/dp200_storage/status (where the G-code is, the free
#    space, the files that were not used for the longest time).
# It never deletes a G-code file.
#
# It is a file of its own in moonraker/components/ and changes none of
# Moonraker's (make_payload.sh and tools/payload_repack.py put it there).
# If it cannot load, Moonraker warns and uploads work as they always did.
#
# This file may be distributed under the terms of the GNU GPLv3 license.
from __future__ import annotations
import asyncio
import errno
import itertools
import logging
import os
import tornado.web
from .application import FileUploadHandler
from ..common import RequestType

MB = 1024 * 1024
# Uploads up to here may use the reserve: that is what it is for (saving
# printer.cfg in the web editor is an upload too)
SMALL = MB
# How often a running upload looks at the free space
CHECK_EVERY = MB
# UBIFS compresses what it stores and counts free space as if it did not.
# G-code shrinks to about a third there, so only a file that would not fit
# at a quarter of its size is refused before it is sent; for the rest, the
# check while it is written decides.
UBIFS_SHRINK = 4
TMP_NAME = ".upload_tmp"


def fs_type(path, mountinfo="/proc/self/mountinfo"):
    """File system type of path, or "". By device number: inside the stock
    kernel's chroot the mount points are listed with the outer paths."""
    try:
        dev = os.stat(path).st_dev
        want = "%d:%d" % (os.major(dev), os.minor(dev))
        with open(mountinfo) as f:
            for line in f:
                left, _, right = line.partition(" - ")
                if left.split()[2] == want:
                    return right.split()[0]
    except (OSError, IndexError):
        pass
    return ""


def size_text(num):
    if num >= 1024 * MB:
        return "%.1f GB" % (num / (1024. * MB))
    return "%d MB" % round(num / MB) if num >= MB else "%d KB" % (num // 1024)


class NoRoom(Exception):
    pass


class DP200Storage:
    def __init__(self, config):
        self.server = config.get_server()
        self.reserve = config.getint("reserve_mb", 15, minval=1) * MB
        self.fm = self.server.lookup_component("file_manager")
        self.gcodes = self.fm.get_directory("gcodes")
        data = str(self.fm.datapath)
        # A card or stick is mounted over the G-code folder before Moonraker
        # starts (dp200-storage.sh); then the temporary folder is on it too
        self.external = os.stat(self.gcodes).st_dev != os.stat(data).st_dev
        self.data = data
        # Small files go through the internal flash in any case: printer.cfg
        # can still be saved when the card was pulled
        self.small_dir = os.path.join(data, TMP_NAME)
        self.tmp_dir = os.path.join(self.gcodes, TMP_NAME) if self.external else self.small_dir
        self.shrink = UBIFS_SHRINK if fs_type(self.gcodes) in ("ubifs", "") else 1
        self.count = itertools.count(1)
        self._setup_tmp_dir()
        self.server.register_endpoint(
            "/server/dp200_storage/status", RequestType.GET, self._handle_status)

    def _setup_tmp_dir(self):
        path = self.tmp_dir
        try:
            for path in {self.tmp_dir, self.small_dir}:
                os.makedirs(path, exist_ok=True)
                # what a power cut in an upload left behind
                for name in os.listdir(path):
                    if name.endswith(".mru"):
                        os.remove(os.path.join(path, name))
        except OSError as e:
            self.server.add_warning(
                "[dp200_storage]: cannot use %s (%s), uploads go through /tmp"
                % (path, e))
            self.small_dir = None
            return
        # reserved: the file manager neither watches nor lists what is in it
        self.fm.add_reserved_path("dp200_upload_tmp", self.tmp_dir, False)
        self.fm.add_reserved_path("dp200_upload_small", self.small_dir, False)
        self.fm.gen_temp_upload_path = self.gen_temp_upload_path

    def component_init(self):
        # All components are loaded now, so every upload address is there:
        # Moonraker's own and the OctoPrint one that slicers use
        router = self.server.lookup_component("application").mutable_router
        found = 0
        for pattern, rule in list(router.pattern_to_rule.items()):
            if rule.target is FileUploadHandler:
                router.add_handler(pattern, GuardedUploadHandler, rule.target_kwargs)
                found += 1
        if not found:
            raise self.server.error("no upload handler found, uploads are not checked")
        logging.info(
            "dp200_storage: G-code on %s, %s free, %s reserved, %d upload addresses"
            % (self.where(), size_text(self.free()), size_text(self.reserve), found))

    def gen_temp_upload_path(self, small=False):
        return os.path.join(self.small_dir if small else self.tmp_dir,
                            "%d-%d.mru" % (os.getpid(), next(self.count)))

    def where(self, internal=False):
        return "the card or stick" if self.external and not internal else "the internal storage"

    def free(self, path=None):
        v = os.statvfs(path or self.gcodes)
        return v.f_bavail * v.f_frsize

    def check_start(self, size):
        """Before anything is stored: raise if it cannot fit in any case."""
        if size > SMALL and self.free() - size // self.shrink < self.reserve:
            raise NoRoom()

    def check_running(self, path):
        """While it is stored: raise when the reserve is touched."""
        if self.free() >= self.reserve:
            return
        # UBIFS counts what is not yet on the flash at its full size
        try:
            fd = os.open(path, os.O_RDONLY)
        except OSError:
            raise NoRoom()
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
        if self.free() < self.reserve:
            raise NoRoom()

    def check_root(self, root, path):
        """Stored, not yet moved: a file for another folder than the G-code
        leaves the card for the internal flash. (Mainsail puts everything
        that is not G-code and is dropped on its window into config.)"""
        if self.external and root not in ("", "gcodes"):
            size = os.path.getsize(path)
            if size > SMALL and self.free(self.data) - size < self.reserve:
                raise NoRoom()

    def _files_in_use(self):
        used = set()
        stats = self.server.lookup_component("job_state").get_last_stats()
        if stats.get("state") in ("printing", "paused"):
            used.add(stats.get("filename", ""))
        queue = self.server.lookup_component("job_queue", None)
        for job in getattr(queue, "queued_jobs", {}).values():
            used.add(str(job))
        return used

    def oldest(self, count):
        """G-code files by last use (uploaded or printed), oldest first.
        A list to choose from: nothing here deletes a file."""
        used = self._files_in_use()
        found = []
        for name, info in self.fm.get_file_list("gcodes").items():
            if name in used:
                continue
            meta = self.fm.get_metadata_storage().get(name, None) or {}
            last = max(info.get("modified", 0), meta.get("print_start_time") or 0)
            found.append({"path": name, "size": info.get("size", 0), "last_used": last})
        found.sort(key=lambda f: f["last_used"])
        return found[:count]

    async def _handle_status(self, web_request):
        eventloop = self.server.get_event_loop()
        count = web_request.get_int("count", 10)
        v = os.statvfs(self.gcodes)
        return {
            "external": self.external,
            "free": v.f_bavail * v.f_frsize,
            "total": v.f_blocks * v.f_frsize,
            "reserve": self.reserve,
            "oldest_files": await eventloop.run_in_thread(self.oldest, count),
        }

    def failed(self, err, internal=False):
        """A write error that is not a full disk; returns the reason."""
        reason = "Upload failed: cannot write to %s (%s)" % (
            self.where(internal), err.strerror or type(err).__name__)
        self.server.send_event("server:gcode_response", "!! " + reason)
        return reason

    async def refuse(self, size, internal=False):
        """The reason for the HTTP answer. Mainsail only shows "Cannot upload
        file!" for that, so the text also goes out as a console error line,
        which Mainsail pops up on every page but the dashboard and the
        console (there it is in the console)."""
        reason = "Upload refused: no room for %s on %s (%s free, %s stay reserved)" % (
            size_text(size) if size else "it", self.where(internal),
            size_text(self.free(self.data if internal else None)), size_text(self.reserve))
        if internal and self.external:       # old G-code is on the card: no help
            self.server.send_event("server:gcode_response", "!! " + reason + ".")
            return reason
        text = "!! " + reason + ". Delete G-code files you no longer need."
        try:
            files = await self.server.get_event_loop().run_in_thread(self.oldest, 3)
            if files:
                text += " Not used for the longest time: " + ", ".join(
                    "%s (%s)" % (f["path"], size_text(f["size"])) for f in files) + "."
        except Exception:
            logging.exception("dp200_storage: no list of old files")
        self.server.send_event("server:gcode_response", text)
        return reason


@tornado.web.stream_request_body
class GuardedUploadHandler(FileUploadHandler):
    def initialize(self, *args, **kwargs):
        super().initialize(*args, **kwargs)
        self.guard = self.server.lookup_component("dp200_storage")
        # refused: drop the rest; error: why, when it is not for lack of room
        self.refused = self.complete = self.canceled = self.small = False
        self.error = None
        self.stored = self.next_check = 0
        self.size = 0

    async def prepare(self):
        await super().prepare()              # checks the login first
        if self.request.method != "POST":
            return
        self.next_check = SMALL
        try:
            self.size = int(self.request.headers.get("Content-Length", 0))
            self.guard.check_start(self.size)
        except (ValueError, OSError):        # no answer yet: writing will tell
            pass
        except NoRoom:
            self.refused = True
        if 0 < self.size <= SMALL and self.guard.small_dir:
            self.small = True
            self._file.filename = self.guard.gen_temp_upload_path(small=True)

    async def data_received(self, chunk):
        # A refused upload is read to its end and dropped: an answer in the
        # middle of it reaches a browser or nginx as a broken connection
        if self.refused:
            return
        self.stored += len(chunk)
        try:
            await super().data_received(chunk)
            if self.stored > self.next_check:
                self.next_check = self.stored + CHECK_EVERY
                await self.server.get_event_loop().run_in_thread(
                    self.guard.check_running, self._file.filename)
        except (NoRoom, OSError) as e:
            if isinstance(e, OSError) and e.errno not in (errno.ENOSPC, errno.EDQUOT):
                logging.exception("dp200_storage: upload not stored")
                self.error = e
            self.refused = True
            await self._drop_in_thread()

    async def post(self):
        if self.canceled:                    # nobody is left to answer
            return
        self.complete = True
        if self.error is not None:
            raise tornado.web.HTTPError(
                500, reason=self.guard.failed(self.error, self.small))
        internal = self.small
        if not self.refused and not self.parse_failed:
            root = self._targets["root"].value.decode(errors="replace").lower()
            try:
                self.guard.check_root(root, self._file.filename)
            except NoRoom:
                self.refused = internal = True
                await self._drop_in_thread()
            except OSError:                  # no file in the form: Moonraker answers
                pass
        if self.refused:
            reason = await self.guard.refuse(self.size, internal)
            raise tornado.web.HTTPError(507, reason=reason)
        await super().post()

    def on_connection_close(self):
        # an upload that was canceled: Moonraker leaves its file behind
        super().on_connection_close()
        if hasattr(self, "_file") and not self.complete:
            self.refused = self.canceled = True
            asyncio.ensure_future(self._drop_when_idle())

    async def _drop_when_idle(self):
        async with self.parse_lock:          # a chunk may still be written
            await self._drop_in_thread()

    async def _drop_in_thread(self):
        # Deleting a big file that is still being written out took 20 s on a
        # DP200's flash (2026-12-30); in the event loop that stops everything
        # Moonraker does, the screen's STOP button too
        await self.server.get_event_loop().run_in_thread(self._drop_file)

    def _drop_file(self):
        try:
            self._file.on_finish()           # closes it; flushing may fail again
        except OSError:
            pass
        self._remove_temp_file()


def load_component(config):
    return DP200Storage(config)
