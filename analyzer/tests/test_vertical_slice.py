from pathlib import Path

from code_universe_analyzer.adapters import get_adapter

FIXTURES = Path(__file__).parent / "fixtures"


def test_ruby_class_method_hierarchy():
    path = "models/user.rb"
    result = get_adapter("ruby").parse((FIXTURES / path).read_bytes(), path)

    assert [(s["kind"], s["qualified_name"], s["start_line"], s["end_line"])
            for s in result.symbols] == [
        ("module", "Accounts", 1, 7),
        ("class", "Accounts::User", 2, 6),
        ("method", "Accounts::User#active?", 3, 5),
    ]
    assert result.symbols[2]["parent_uid"] == result.symbols[1]["uid"]
    assert result.references[0]["raw_target"] == "BaseUser"
    assert not result.diagnostics


def test_java_package_and_references():
    path = "services/UserService.java"
    result = get_adapter("java").parse((FIXTURES / path).read_bytes(), path)
    assert [(s["kind"], s["qualified_name"], s["start_line"])
            for s in result.symbols] == [
        ("class", "services.UserService", 5),
        ("method", "services.UserService.find", 6),
    ]
    assert [(r["kind"], r["target_name"]) for r in result.references] == [
        ("imports", "models.User"),
        ("inherits", "services.BaseService"),
    ]
