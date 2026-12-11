import hashlib
import json
import sys

MAX_LINE = 256 * 1024


def stable_key(*parts: str) -> str:
    return hashlib.sha256("\0".join(parts).encode("utf-8")).hexdigest()


def file_key(path: str) -> str:
    return stable_key("file", path)


def emit(record_type: str, /, **fields) -> None:
    line = json.dumps({"type": record_type, **fields}, ensure_ascii=False, separators=(",", ":"))
    encoded = line.encode("utf-8")
    if len(encoded) + 1 > MAX_LINE:
        raise ValueError("protocol line exceeds limit")
    sys.stdout.buffer.write(encoded + b"\n")
