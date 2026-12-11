from typing import ClassVar

from .base import TreeSitterAdapter, text


class CSharpAdapter(TreeSitterAdapter):
    language_id = "csharp"
    extensions = (".cs",)
    definitions: ClassVar[dict[str, str]] = {
        "namespace_declaration": "namespace", "file_scoped_namespace_declaration": "namespace",
        "class_declaration": "class", "record_declaration": "class",
        "struct_declaration": "struct", "interface_declaration": "interface",
        "enum_declaration": "enum", "method_declaration": "method", "constructor_declaration": "method",
        "local_function_statement": "function",
    }

    def namespace(self, root):
        for child in root.named_children:
            if child.type == "file_scoped_namespace_declaration":
                return text(child.child_by_field_name("name"))
        return ""

    def symbol(self, node, parent, namespace):
        if node.type == "file_scoped_namespace_declaration":
            namespace = ""
        return super().symbol(node, parent, namespace)

    def references(self, node, source_uid, path, namespace):
        if node.type == "using_directive":
            raw = text(node).removesuffix(";").removeprefix("using").strip()
            target = text(node.named_child(0)) if node.named_child_count == 1 else None
            if raw:
                return [self.reference(node, source_uid, "imports", raw,
                                       target.removeprefix("global::") if raw == target else None)]

        bases = next((child for child in node.named_children if child.type == "base_list"), None)
        if bases:
            scope = containing_namespace(node, namespace)
            return [
                self.inheritance(node, source_uid, base, scope)
                for base in bases.named_children
                if base.type in {"identifier", "qualified_name", "generic_name", "alias_qualified_name"}
            ]
        return []

    def inheritance(self, node, source_uid, base, scope):
        raw = text(base)
        name = text(base.named_child(0)) if base.type == "generic_name" else raw
        if scope and not any(separator in name for separator in (".", "::")):
            name = f"{scope}.{name}"
        return self.reference(node, source_uid, "inherits", raw, name.removeprefix("global::"))


def containing_namespace(node, file_namespace):
    names = []
    parent = node.parent
    while parent:
        if parent.type == "namespace_declaration":
            names.append(text(parent.child_by_field_name("name")))
        parent = parent.parent
    return ".".join(part for part in (file_namespace, *reversed(names)) if part)
