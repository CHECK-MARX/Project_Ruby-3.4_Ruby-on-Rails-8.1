from typing import ClassVar

from .base import TreeSitterAdapter, text
from .paths import relative_path


class JavaScriptAdapter(TreeSitterAdapter):
    language_id = "javascript"
    extensions = (".js", ".jsx", ".mjs", ".cjs")
    definitions: ClassVar[dict[str, str]] = {
        "class_declaration": "class",
        "function_declaration": "function", "generator_function_declaration": "function",
        "method_definition": "method",
    }

    def symbol(self, node, parent, namespace):
        if node.type == "variable_declarator":
            value = node.child_by_field_name("value")
            name = node.child_by_field_name("name")
            if value and name and name.type == "identifier" and value.type in {
                "arrow_function", "function_expression", "generator_function",
            }:
                name = text(name)
                scope = parent["qualified_name"] if parent else namespace
                return "function", name, ".".join(part for part in (scope, name) if part)
        return super().symbol(node, parent, namespace)

    def references(self, node, source_uid, path, namespace):
        if node.type in {"import_statement", "export_statement"}:
            source = node.child_by_field_name("source")
            if source and source.type == "string" and source.named_child_count == 1:
                fragment = source.named_child(0)
                if fragment.type == "string_fragment":
                    raw = text(fragment)
                    target = relative_path(path, raw) if raw.startswith(("./", "../")) else None
                    return [self.reference(node, source_uid, "imports", raw, target_path=target)]

        if node.type in {"class_heritage", "extends_type_clause"}:
            references = []
            for base in self.heritage(node):
                name = text(base)
                if name:
                    local = base.type in {"identifier", "type_identifier"}
                    references.append(self.reference(node, source_uid, "inherits", name,
                                                      name if local else None, path if local else None))
            return references
        return []

    @staticmethod
    def heritage(node):
        for child in node.named_children:
            if child.type == "extends_clause":
                target = child.child_by_field_name("value")
                if target:
                    yield target
            elif child.type == "implements_clause":
                yield from child.named_children
            else:
                yield child
