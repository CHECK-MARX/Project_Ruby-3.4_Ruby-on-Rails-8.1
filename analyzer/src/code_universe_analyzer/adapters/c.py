from typing import ClassVar

from .base import TreeSitterAdapter, text
from .paths import relative_path


class CAdapter(TreeSitterAdapter):
    language_id = "c"
    extensions = (".c", ".h")
    definitions: ClassVar[dict[str, str]] = {
        "struct_specifier": "struct", "union_specifier": "type", "enum_specifier": "enum",
    }

    def symbol(self, node, parent, namespace):
        if node.type == "function_definition":
            name = function_name(node)
            if name:
                kind = "method" if parent and parent["kind"] in {"class", "struct"} else "function"
                scope = parent["qualified_name"] if parent else namespace
                qualified = self.separator.join(part for part in (scope, name) if part)
                return kind, name, qualified

        if (node.type in self.definitions and node.type.endswith("_specifier")
                and node.child_by_field_name("body") is None):
            return None
        return super().symbol(node, parent, namespace)

    def references(self, node, source_uid, path, namespace):
        if node.type != "preproc_include":
            return []
        target_node = node.child_by_field_name("path")
        raw = text(target_node)
        if not raw:
            return []
        target = None
        if target_node.type == "string_literal" and target_node.named_child_count == 1:
            argument = target_node.named_child(0)
            if argument.type == "string_content":
                target = relative_path(path, text(argument))
        return [self.reference(node, source_uid, "imports", raw, target_path=target)]


def function_name(definition):
    node = definition.child_by_field_name("declarator")
    found_function = False
    while node:
        found_function = found_function or node.type == "function_declarator"
        if node.type in {"identifier", "field_identifier", "qualified_identifier",
                         "operator_name", "destructor_name"}:
            return text(node) if found_function else ""
        next_node = node.child_by_field_name("declarator")
        if next_node is None and node.type == "parenthesized_declarator":
            next_node = node.named_child(0)
        node = next_node
    return ""
