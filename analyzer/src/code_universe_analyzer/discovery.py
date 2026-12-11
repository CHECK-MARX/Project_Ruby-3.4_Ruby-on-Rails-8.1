import os
import stat
import unicodedata
from pathlib import Path

from pathspec import GitIgnoreSpec

from .adapters import ADAPTERS

EXTENSIONS = {
    suffix: language
    for language, (adapter, _) in ADAPTERS.items()
    for suffix in adapter.extensions
}

EXCLUDED_DIRECTORIES = {".git", "node_modules", "vendor", "dist", "build", "__pycache__", ".venv"}
SECRET_SUFFIXES = {".pem", ".p12", ".pfx", ".key", ".jks", ".keystore"}
SECRET_NAMES = {"id_rsa", "id_ed25519", "credentials.yml", ".netrc"}


def validate_path(path: str) -> bool:
    return (
        0 < len(path.encode("utf-8")) <= 1024
        and not any(ord(char) < 32 or ord(char) == 127 or char in "\\:" for char in path)
        and all(segment and segment not in {".", ".."} for segment in path.split("/"))
    )


def is_excluded(path: str) -> bool:
    parts = path.split("/")
    name = parts[-1].lower()
    return (
        any(part.lower() in EXCLUDED_DIRECTORIES for part in parts[:-1])
        or name.startswith(".env")
        or name in SECRET_NAMES
        or Path(name).suffix in SECRET_SUFFIXES
    )


def ignore_rules(root: Path):
    rules = root / ".codeuniverseignore"
    if not rules.is_file() or rules.is_symlink():
        return GitIgnoreSpec.from_lines([])
    with rules.open("rb") as stream:
        data = stream.read(256 * 1024 + 1)
    if len(data) > 256 * 1024:
        raise ValueError("ignore file exceeds limit")
    return GitIgnoreSpec.from_lines(data.decode("utf-8").splitlines())


def discover(root: Path):
    ignored = ignore_rules(root)
    seen = set()
    entries = []
    for directory, dirs, names in os.walk(root, followlinks=False):
        base = Path(directory)
        dirs[:] = [name for name in dirs if name.lower() not in EXCLUDED_DIRECTORIES
                   and not (base / name).is_symlink()]
        for name in names:
            local = base / name
            path = unicodedata.normalize("NFC", local.relative_to(root).as_posix())
            if path in seen or not validate_path(path):
                raise ValueError("invalid or duplicate source path")
            seen.add(path)
            entry = local.lstat()
            if not stat.S_ISREG(entry.st_mode) or entry.st_nlink != 1:
                continue
            if path != ".codeuniverseignore" and not is_excluded(path) and not ignored.match_file(path):
                entries.append((path, local, entry.st_size))
    return sorted(entries)


def classify(path: str, overrides: dict) -> str | None:
    suffix = Path(path).suffix.lower()
    return overrides.get(suffix, EXTENSIONS.get(suffix))
