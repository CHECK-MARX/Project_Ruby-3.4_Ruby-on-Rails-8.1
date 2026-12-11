from typing import ClassVar

from .base import TreeSitterAdapter, text


class JavaAdapter(TreeSitterAdapter):
    language_id = "java"
    extensions = (".java",)
    definitions: ClassVar[dict[str, str]] = {
        "class_declaration": "class", "interface_declaration": "interface",
        "enum_declaration": "enum", "record_declaration": "class",
        "method_declaration": "method", "constructor_declaration": "method",
    }

    def namespace(self, root):
        for child in root.named_children:
            if child.type == "package_declaration":
                return text(child.named_child(0))
        return ""

    def references(self, node, source_uid, path, namespace):
        if node.type == "import_declaration":
            target = text(node.named_child(0))
            raw = text(node).removeprefix("import").strip().removesuffix(";").rstrip()
            exact = target if raw == target else None
            if raw:
                return [self.reference(node, source_uid, "imports", raw, exact)]

        if node.type in {"class_declaration", "interface_declaration", "record_declaration", "enum_declaration"}:
            parents = []
            for clause in node.named_children:
                if clause.type == "superclass":
                    parents.extend(clause.named_children)
                if clause.type in {"super_interfaces", "extends_interfaces"} and clause.named_child_count:
                    parents.extend(clause.named_child(0).named_children)
            return [self.inheritance(node, source_uid, parent, namespace) for parent in parents]
        return []

    def inheritance(self, node, source_uid, parent, namespace):
        if parent.type == "generic_type":
            parent = parent.named_child(0)
        name = text(parent)
        target = f"{namespace}.{name}" if namespace and "." not in name else name
        return self.reference(node, source_uid, "inherits", name, target)
