from importlib import import_module

import pytest
from tree_sitter import Language, Parser


@pytest.mark.parametrize(
    ("grammar", "entry_point", "source", "root_type", "declaration"),
    [
        (
            "ruby", "language", b"class Hello\n  def hi = 1\nend\n",
            "program", "class",
        ),
        (
            "java", "language", b"class Hello { int hi() { return 1; } }",
            "program", "class_declaration",
        ),
        (
            "c", "language", b"int hi(void) { return 1; }",
            "translation_unit", "function_definition",
        ),
        (
            "cpp", "language", b"class Hello {};",
            "translation_unit", "class_specifier",
        ),
        (
            "c_sharp", "language", b"class Hello { int Hi() => 1; }",
            "compilation_unit", "class_declaration",
        ),
        (
            "python", "language", b"def hi():\n    return 1\n",
            "module", "function_definition",
        ),
        (
            "javascript", "language", b"function Hi() { return <div />; }",
            "program", "function_declaration",
        ),
        (
            "typescript", "language_typescript", b"interface Hello { hi(): number }",
            "program", "interface_declaration",
        ),
        (
            "typescript", "language_tsx", b"function Hi(): JSX.Element { return <div />; }",
            "program", "function_declaration",
        ),
        (
            "rust", "language", b"struct Point { x: i32 }",
            "source_file", "struct_item",
        ),
    ],
    ids=["ruby", "java", "c", "cpp", "csharp", "python", "jsx", "typescript", "tsx", "rust"],
)
def test_grammar_parses_declaration(grammar, entry_point, source, root_type, declaration):
    module = import_module(f"tree_sitter_{grammar}")
    language = Language(getattr(module, entry_point)())
    root = Parser(language).parse(source).root_node
    assert root.type == root_type
    assert not root.has_error
    assert declaration in [child.type for child in root.named_children]
