import posixpath


def relative_path(path: str, requested: str) -> str | None:
    if not requested or requested.startswith("/") or "\\" in requested or ":" in requested:
        return None
    target = posixpath.normpath(posixpath.join(posixpath.dirname(path), requested))
    if target in {".", ".."} or target.startswith("../"):
        return None
    if any(ord(char) < 32 or ord(char) == 127 for char in target):
        return None
    return target
