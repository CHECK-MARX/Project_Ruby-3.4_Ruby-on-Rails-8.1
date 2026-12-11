from collections import Counter
from dataclasses import dataclass, field
from typing import ClassVar, Protocol

from tree_sitter import Node, Parser

from code_universe_analyzer.protocol import file_key, stable_key


@dataclass
class ParseResult:
    symbols: list[dict] = field(default_factory=list)
    references: list[dict] = field(default_factory=list)
    diagnostics: list[dict] = field(default_factory=list)


class LanguageAdapter(Protocol):
    language_id: str
    extensions: tuple[str, ...]

    def parse(self, source: bytes, relative_path: str) -> ParseResult: ...


def text(node: Node | None) -> str:
    return node.text.decode("utf-8") if node is not None else ""


class TreeSitterAdapter:
    language_id = ""
    extensions: tuple[str, ...] = ()
    separator = "."
    definitions: ClassVar[dict[str, str]] = {}

    def __init__(self, parser: Parser):
        self.parser = parser

    def namespace(self, root: Node) -> str:
        return ""

    def symbol(self, node: Node, parent: dict | None, namespace: str) -> tuple | None:
        kind = self.definitions.get(node.type)
        if not kind:
            return None
        name = text(node.child_by_field_name("name"))
        if not name:
            return None
        scope = parent["qualified_name"] if parent else namespace
        qualified_name = self.separator.join(part for part in (scope, name) if part)
        return kind, name, qualified_name

    def references(self, node: Node, source_uid: str, path: str, namespace: str) -> list[dict]:
        return []

    def parse(self, source: bytes, relative_path: str) -> ParseResult:
        root = self.parser.parse(source).root_node
        namespace = self.namespace(root)
        result = ParseResult()
        counters: Counter = Counter()
        stack = [(root, None)]
        while stack:
            node, parent = stack.pop()
            if (node.is_error or node.is_missing) and len(result.diagnostics) < 100:
                result.diagnostics.append({
                    "code": "PARSER_ERROR", "level": "error",
                    "message": "構文エラーまたは欠落した構文要素があります。",
                    "line": node.start_point.row + 1,
                    "byte_column": node.start_point.column,
                })

            definition = self.symbol(node, parent, namespace)
            if definition:
                kind, name, qualified_name = definition
                if len(name.encode()) <= 1024 and len(qualified_name.encode()) <= 4096:
                    key = (kind, qualified_name)
                    counters[key] += 1
                    record = self.symbol_record(
                        node, relative_path, kind, name, qualified_name, counters[key], parent,
                    )
                    result.symbols.append(record)
                    parent = record

            uid = parent["uid"] if parent else file_key(relative_path)
            result.references.extend(self.references(node, uid, relative_path, namespace))
            stack.extend((child, parent) for child in reversed(node.named_children))

        return result

    def symbol_record(self, node, path, kind, name, qualified_name, ordinal, parent) -> dict:
        start = node.start_point.row + 1
        end = max(start, node.end_point.row + (node.end_point.column > 0))
        return {
            "uid": stable_key("symbol", self.language_id, path, kind, qualified_name, str(ordinal)),
            "path": path,
            "language": self.language_id,
            "kind": kind,
            "name": name,
            "qualified_name": qualified_name,
            "parent_uid": parent["uid"] if parent else None,
            "start_line": start,
            "end_line": end,
            "start_column": node.start_point.column,
            "end_column": node.end_point.column,
            "ordinal": ordinal,
        }

    @staticmethod
    def reference(node, source_uid, kind, raw_target, target_name=None, target_path=None) -> dict:
        return {
            "source_uid": source_uid,
            "kind": kind,
            "raw_target": raw_target[:1024],
            "target_name": target_name,
            "target_path": target_path,
            "line": node.start_point.row + 1,
        }
