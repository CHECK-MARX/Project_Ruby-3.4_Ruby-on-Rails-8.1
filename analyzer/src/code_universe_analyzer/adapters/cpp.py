from typing import ClassVar

from .base import text
from .c import CAdapter


class CppAdapter(CAdapter):
    language_id = "cpp"
    extensions = (".cpp", ".cc", ".cxx", ".hpp", ".hh", ".hxx")
    separator = "::"
    definitions: ClassVar[dict[str, str]] = {
        **CAdapter.definitions, "namespace_definition": "namespace", "class_specifier": "class",
    }

    def references(self, node, source_uid, path, namespace):
        if node.type not in {"class_specifier", "struct_specifier"}:
            return super().references(node, source_uid, path, namespace)

        entries = []
        for clause in node.named_children:
            if clause.type != "base_class_clause":
                continue
            for base in clause.named_children:
                if base.type in {"access_specifier", "virtual"}:
                    continue
                raw = text(base)
                target = text(base.child_by_field_name("name")) if base.type == "template_type" else raw
                if not target:
                    continue
                scope = containing_namespace(node)
                if scope and "::" not in target:
                    target = f"{scope}::{target}"
                entries.append(self.reference(node, source_uid, "inherits", raw, target.removeprefix("::")))
        return entries


def containing_namespace(node):
    names = []
    ancestor = node.parent
    while ancestor:
        if ancestor.type == "namespace_definition":
            names.append(text(ancestor.child_by_field_name("name")))
        ancestor = ancestor.parent
    return "::".join(reversed([name for name in names if name]))
