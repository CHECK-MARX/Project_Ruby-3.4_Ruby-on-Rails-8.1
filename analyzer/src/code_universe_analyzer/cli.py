import argparse
import hashlib
import json
import sys
from pathlib import Path

from . import PROTOCOL_VERSION, VERSION
from .adapters import ADAPTERS, get_adapter
from .adapters.base import ParseResult
from .discovery import classify, discover
from .protocol import emit


def arguments():
    parser = argparse.ArgumentParser(description="Emit Code Universe JSONL protocol version 1")
    parser.add_argument("root", type=Path)
    parser.add_argument("--file-limit", type=int, default=20_000)
    parser.add_argument("--single-file-limit", type=int, default=2 * 1024 * 1024)
    parser.add_argument("--total-source-limit", type=int, default=500 * 1024 * 1024)
    parser.add_argument("--overrides", type=json.loads, default={})
    return parser.parse_args()


def emit_file(path, data, language, result, status):
    sha256 = hashlib.sha256(data).hexdigest()
    lines = data.count(b"\n") + int(bool(data) and not data.endswith(b"\n"))
    loc = sum(1 for line in data.split(b"\n") if line.strip())
    emit("file", path=path, language=language, sha256=sha256,
         bytes=len(data), lines=lines, loc=loc, status=status)
    for symbol in result.symbols:
        emit("symbol", **symbol)
    for reference in result.references:
        emit("reference", **reference)
    for diagnostic in result.diagnostics:
        emit("diagnostic", path=path, **diagnostic)
    return sha256


def parse(data, path, language):
    try:
        data.decode("utf-8")
        if b"\0" in data:
            raise ValueError
    except (UnicodeError, ValueError):
        diagnostic = {
            "code": "INVALID_SOURCE_ENCODING", "level": "error", "line": 1,
            "message": "UTF-8 のテキストとして解析できませんでした。",
        }
        return ParseResult(diagnostics=[diagnostic]), "parse_error"

    result = get_adapter(language, Path(path).suffix.lower()).parse(data, path)
    return result, "parse_error" if result.diagnostics else "parsed"


def main():
    args = arguments()
    emit("meta", protocol_version=PROTOCOL_VERSION, analyzer_version=VERSION)
    files = discover(args.root)
    supported = [
        (path, local, size, language)
        for path, local, size in files
        if (language := classify(path, args.overrides)) in ADAPTERS
    ]
    if len(supported) > args.file_limit or sum(item[2] for item in supported) > args.total_source_limit:
        raise ValueError("source quota exceeded")

    totals = {"file_count": 0, "symbol_count": 0, "reference_count": 0, "diagnostic_count": 0}
    digest = hashlib.sha256()
    for index, (path, local, size, language) in enumerate(supported, start=1):
        print(json.dumps({"files_scanned": index - 1, "files_total": len(supported), "current_file": path}),
              file=sys.stderr, flush=True)
        if size > args.single_file_limit:
            raise ValueError("file size quota exceeded")
        with local.open("rb") as source:
            data = source.read(args.single_file_limit + 1)
        if len(data) != size:
            raise ValueError("source size changed")
        result, status = parse(data, path, language)
        sha256 = emit_file(path, data, language, result, status)
        digest.update(f"{path}\0{sha256}\0".encode())
        totals["file_count"] += 1
        totals["symbol_count"] += len(result.symbols)
        totals["reference_count"] += len(result.references)
        totals["diagnostic_count"] += len(result.diagnostics)

    unsupported = [path for path, _, _ in files if classify(path, args.overrides) not in ADAPTERS]
    emit("summary", **totals, source_digest=digest.hexdigest(),
         unsupported_count=len(unsupported), unsupported_paths=unsupported[:100])


if __name__ == "__main__":
    main()
