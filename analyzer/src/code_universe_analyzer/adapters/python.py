import posixpath
from typing import ClassVar

from .base import TreeSitterAdapter, text
from .paths import relative_path


class PythonAdapter(TreeSitterAdapter):
    language_id = "python"
    extensions = (".py",)
    definitions: ClassVar[dict[str, str]] = {
        "class_definition": "class", "function_definition": "function",
    }

    def symbol(self, node, parent, namespace):
        definition = super().symbol(node, parent, namespace)
        if definition and definition[0] == "function" and parent and parent["kind"] == "class":
            return "method", *definition[1:]
        return definition

    def references(self, node, source_uid, path, namespace):
        if node.type == "import_statement":
            entries = []
            for child in node.named_children:
                module = child.child_by_field_name("name") if child.type == "aliased_import" else child
                name = text(module)
                if name:
                    entries.append(self.reference(
                        node, source_uid, "imports", name, target_path=name.replace(".", "/"),
                    ))
            return entries

        if node.type == "import_from_statement":
            module = text(node.child_by_field_name("module_name"))
            if module:
                return [self.reference(node, source_uid, "imports", module,
                                       target_path=module_path(path, module))]

        if node.type == "class_definition":
            bases = node.child_by_field_name("superclasses")
            if bases:
                return [
                    self.reference(node, source_uid, "inherits", text(base), text(base), path)
                    for base in bases.named_children
                    if base.type == "identifier"
                ]
        return []


def module_path(path, module):
    name = module.lstrip(".")
    dots = len(module) - len(name)
    target = name.replace(".", "/")
    if dots:
        target = relative_path(path, "../" * (dots - 1) + (target or "./__init__.py"))
    if target and not target.startswith("/") and posixpath.normpath(target) == target:
        return target
    return None
