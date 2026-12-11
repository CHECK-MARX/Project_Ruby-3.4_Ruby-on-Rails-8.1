from code_universe_analyzer.adapters import get_adapter


def test_rust_references_identify_local_trait_implementation_and_explicit_import():
    result = get_adapter("rust").parse(
        b"use self::Point as Alias; struct Point; trait Draw {} impl Draw for Point {}",
        "src/lib.rs",
    )
    point = next(symbol for symbol in result.symbols if symbol["name"] == "Point")
    imported, implementation = result.references
    assert imported["target_name"] == "Point" and imported["target_path"] == "src/lib.rs"
    assert implementation["kind"] == "inherits"
    assert implementation["source_uid"] == point["uid"]
    assert implementation["target_name"] == "Draw" and implementation["target_path"] == "src/lib.rs"


def test_rust_references_do_not_guess_unverified_paths_or_external_types():
    result = get_adapter("rust").parse(
        b'mod worker; #[path = "elsewhere.rs"] mod adjusted; use other::Item; '
        b'impl missing::Trait for ExternalType {}',
        "src/lib.rs",
    )
    worker, adjusted, imported, implementation = result.references
    assert worker["target_path"] == "src/worker"
    assert all(reference["target_path"] is None and reference["target_name"] is None
               for reference in (adjusted, imported, implementation))
