import posixpath
from typing import ClassVar

from .base import TreeSitterAdapter, text


class RubyAdapter(TreeSitterAdapter):
    language_id = "ruby"
    extensions = (".rb",)
    separator = "::"
    definitions: ClassVar[dict[str, str]] = {"class": "class", "module": "module", "method": "method",
                   "singleton_method": "method"}

    def symbol(self, node, parent, namespace):
        definition = super().symbol(node, parent, namespace)
        if definition and parent and node.type in {"method", "singleton_method"}:
            kind, name, _ = definition
            separator = "#" if node.type == "method" else "."
            return kind, name, f"{parent['qualified_name']}{separator}{name}"
        return definition

    def references(self, node, source_uid, path, namespace):
        if node.type == "class":
            superclass = node.child_by_field_name("superclass")
            if superclass and superclass.named_child_count == 1:
                name = text(superclass.named_child(0))
                if name:
                    return [self.reference(node, source_uid, "inherits", name, name.removeprefix("::"))]
        if node.type == "call" and node.child_by_field_name("receiver") is None:
            method = text(node.child_by_field_name("method"))
            arguments = node.child_by_field_name("arguments")
            if method in {"require", "require_relative"} and arguments and arguments.named_child_count == 1:
                literal = arguments.named_child(0)
                if literal.type == "string" and literal.named_child_count == 1:
                    child = literal.named_child(0)
                    if child.type == "string_content":
                        name = text(child)
                        target = self.relative_target(path, name) if method == "require_relative" else None
                        return [self.reference(node, source_uid, "imports", name, target_path=target)]
        return []

    @staticmethod
    def relative_target(path, name):
        if name.startswith("/") or "\\" in name or ":" in name:
            return None
        target = posixpath.normpath(posixpath.join(posixpath.dirname(path), name))
        if target == ".." or target.startswith("../"):
            return None
        return target if target.endswith(".rb") else f"{target}.rb"
