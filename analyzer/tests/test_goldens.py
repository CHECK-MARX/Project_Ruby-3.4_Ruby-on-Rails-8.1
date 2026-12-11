import json
import sys
from pathlib import Path

import pytest

from code_universe_analyzer.adapters import get_adapter
from code_universe_analyzer.cli import main
from code_universe_analyzer.discovery import classify

HERE = Path(__file__).resolve().parent
GOLDENS = json.loads((HERE / "golden_symbols.json").read_text(encoding="utf-8"))


@pytest.mark.parametrize("path, expected", GOLDENS.items())
def test_symbols_and_static_references(path, expected):
    source = (HERE / "fixtures" / path).read_bytes()
    adapter = get_adapter(classify(path, {}), Path(path).suffix)
    result = adapter.parse(source, path)
    assert [[symbol["kind"], symbol["qualified_name"], symbol["start_line"]]
            for symbol in result.symbols] == expected
    assert result.references
    assert all(reference["kind"] in {"imports", "inherits"}
               and reference["line"] > 0 for reference in result.references)
    assert not result.diagnostics


@pytest.mark.parametrize("path", GOLDENS)
def test_syntax_error_has_diagnostic(path):
    adapter = get_adapter(classify(path, {}), Path(path).suffix)
    result = adapter.parse(b"((((<?", path)
    assert any(diagnostic["code"] == "PARSER_ERROR" for diagnostic in result.diagnostics)


def test_repeated_jsonl_retains_order_keys_and_digest(monkeypatch, capsysbinary):
    monkeypatch.setattr(sys, "argv", ["code-universe-analyzer", str(HERE / "fixtures")])
    main()
    first = capsysbinary.readouterr().out
    main()
    assert capsysbinary.readouterr().out == first
    rows = [json.loads(line) for line in first.splitlines()]
    assert rows[0]["type"] == "meta"
    assert rows[-1]["file_count"] == len(GOLDENS)
    assert len(rows[-1]["source_digest"]) == 64
    paths = [record["path"] for record in rows if record["type"] == "file"]
    assert paths == sorted(GOLDENS)


def test_ignore_rules_and_header_overrides(tmp_path, monkeypatch, capsysbinary):
    (tmp_path / ".codeuniverseignore").write_text("ignored*\n!ignored_keep.rb\n", encoding="utf-8")
    (tmp_path / "ignored.rb").write_text("def hidden; end\n", encoding="utf-8")
    (tmp_path / "ignored_keep.rb").write_text("def retained; end\n", encoding="utf-8")
    (tmp_path / "header.h").write_text("namespace Demo { class A {}; }\n", encoding="utf-8")
    (tmp_path / "README.md").write_text("# Fixture\n", encoding="utf-8")
    monkeypatch.setattr(sys, "argv", ["analyzer", str(tmp_path), "--overrides", '{".h":"cpp"}'])
    main()

    rows = [json.loads(line) for line in capsysbinary.readouterr().out.splitlines()]
    files = {record["path"]: record["language"] for record in rows if record["type"] == "file"}
    assert files == {"header.h": "cpp", "ignored_keep.rb": "ruby"}
    assert rows[-1]["unsupported_count"] == 1
