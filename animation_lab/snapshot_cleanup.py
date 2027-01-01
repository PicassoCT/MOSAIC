"""Reclaim only copies made by the current CLI run, after its engine exits."""
from pathlib import Path
import os
import re
import stat
import zipfile

from runner import LabError, digest_file, write_json

# Keep scripts, run-specific instrumentation, scenarios and unknown file types.
MEDIA = {".ogg", ".dae", ".dds", ".png", ".pdf", ".tga", ".wav", ".s3o",
         ".jpg", ".bmp", ".psd", ".otf", ".ttf", ".psp", ".webp", ".db"}


def _stamp(path):
    s = path.lstat()
    if not stat.S_ISREG(s.st_mode) or s.st_nlink != 1:
        raise LabError(f"Unexpected file in snapshot: {path}")
    return s.st_dev, s.st_ino, s.st_size, s.st_mtime_ns, s.st_ctime_ns


def _scan(root):
    if root.resolve(strict=True) != root:
        raise LabError(f"Snapshot path was redirected: {root}")
    files = {}
    def fail(error):
        raise error
    for parent, dirs, names in os.walk(root, onerror=fail):
        for name in dirs:
            child = Path(parent) / name
            if child.is_symlink() or child.is_mount():
                raise LabError(f"Unexpected directory in snapshot: {child}")
        for name in names:
            path = Path(parent) / name
            files[path] = _stamp(path)
    return files


class TemporarySnapshot:
    """Hold ownership information in memory, never take deletion paths from a saved run."""

    def __init__(self, output, prepared):
        self.output = output.expanduser().resolve()
        self.run_id = prepared["run_id"]
        if not re.fullmatch(r"[0-9]{8}T[0-9]{6}-[a-f0-9]{8}", self.run_id):
            raise LabError("Invalid snapshot ID")
        data = self.output / "engine-data"
        self.root = data / "games" / f"animlab-{self.run_id}.sdd"
        source = Path(prepared["source"]["path"])
        if self.root != Path(prepared["staged_game"]) or self.output in source.parents or source in self.output.parents:
            raise LabError("Snapshot and game paths must be isolated")
        self.files = _scan(self.root)
        self.media = {}
        for path, stamp in self.files.items():
            if path.suffix.lower() not in MEDIA:
                continue
            original = source / path.relative_to(self.root)
            if original.is_file() and not original.is_symlink():
                s = original.stat()
                if (s.st_size, s.st_mtime_ns) == stamp[2:4] and s.st_ctime_ns <= stamp[4]:
                    self.media[original] = (path, s.st_ctime_ns)
        self.map = None
        archive = prepared["map"].get("archive")
        if archive:
            original = Path(archive["source_path"])
            self.map = data / "maps" / original.name
            self.map_original = original
            self.map_hash = archive["sha256"]

    def _check(self):
        if _scan(self.root) != self.files:
            raise LabError("Snapshot changed since preparation")
        for original, (_, ctime) in self.media.items():
            if original.stat().st_ctime_ns != ctime:
                raise LabError(f"Source asset changed: {original}")
        if self.map:
            if (self.map.resolve(strict=True) != self.map or self.map.samefile(self.map_original)
                    or digest_file(self.map) != self.map_hash or digest_file(self.map_original) != self.map_hash):
                raise LabError("Map copy or original changed")

    def finish(self, result):
        if result["run_id"] != self.run_id or result["status"] not in {"captured", "timed_out", "capture_failed"}:
            raise LabError("No matching finished run")
        self._check()
        target = self.output / "snapshot-scripts.zip"
        copies = {path for path, _ in self.media.values()}
        saved = {path.relative_to(self.root).as_posix(): path for path in self.files if path not in copies}
        with zipfile.ZipFile(target, "x", zipfile.ZIP_DEFLATED, strict_timestamps=False) as archive:
            for name, path in saved.items():
                archive.write(path, name)
        with zipfile.ZipFile(target) as archive:
            if set(archive.namelist()) != saved.keys() or archive.testzip() is not None:
                raise LabError("Script archive failed verification")
        self._check()
        # Never recursively remove a tree that might have gained new files.
        for path, stamp in self.files.items():
            if _stamp(path) != stamp:
                raise LabError(f"Snapshot changed during cleanup: {path}")
            path.unlink()
        for parent, _, _ in os.walk(self.root, topdown=False):
            Path(parent).rmdir()
        if self.map:
            self.map.unlink()
        write_json(self.output / "retention.json", {"run_id": self.run_id, "archive": target.name,
                   "sha256": digest_file(target), "saved_files": len(saved), "map_copy_removed": bool(self.map)})
