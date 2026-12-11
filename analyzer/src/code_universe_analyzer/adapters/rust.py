from collections import defaultdict
from pathlib import PurePosixPath
from typing import ClassVar

from .base import TreeSitterAdapter, text

FUNCTIONS = {"function_item", "function_signature_item"}
ROOT_LAYOUTS = {"lib.rs", "main.rs", "mod.rs"}


def identifier(node):
    return text(node).removeprefix("r#")


def local_type_name(node):
    if node is not None and node.type == "generic_type":
        node = node.child_by_field_name("type")
    return identifier(node) if node is not None and node.type == "type_identifier" else ""


def scoped_name(parts, name):
    return "::".join((*parts, name))


def attributes(item):
    sibling = item.prev_named_sibling
    while sibling and sibling.type in {"attribute_item", "line_comment", "block_comment"}:
        if sibling.type == "attribute_item":
            return True
        sibling = sibling.prev_named_sibling
    return False


def module_context(node):
    names = []
    parent = node.parent
    while parent and parent.type == "declaration_list" and parent.parent.type == "mod_item":
        module = parent.parent
        name = identifier(module.child_by_field_name("name"))
        if not name or attributes(module):
            return None
        names.append(name)
        parent = module.parent
    return tuple(reversed(names)) if parent and parent.type == "source_file" else None


class RustAdapter(TreeSitterAdapter):
    language_id = "rust"
    extensions = (".rs",)
    separator = "::"
    definitions: ClassVar[dict[str, str]] = {
        "mod_item": "module",
        "struct_item": "struct",
        "union_item": "type",
        "enum_item": "enum",
        "trait_item": "interface",
        "type_item": "type",
        "associated_type": "type",
        "function_item": "function",
        "function_signature_item": "function",
    }

    def symbol(self, node, parent, namespace):
        kind = self.definitions.get(node.type)
        name = identifier(node.child_by_field_name("name"))
        if not kind or not name:
            return None

        scope = parent["qualified_name"] if parent else namespace
        if node.type in FUNCTIONS and node.parent and node.parent.type == "declaration_list":
            owner = node.parent.parent
            if owner.type == "impl_item":
                implementing_type = text(owner.child_by_field_name("type"))
                trait = text(owner.child_by_field_name("trait"))
                implementation = f"<{implementing_type} as {trait}>" if trait else implementing_type
                scope = "::".join(filter(None, (scope, implementation)))
                kind = "method"
            elif owner.type == "trait_item":
                kind = "method"

        return kind, name, "::".join(filter(None, (scope, name)))

    def references(self, node, source_uid, path, namespace):
        if node.type == "mod_item" and node.child_by_field_name("body") is None:
            name = identifier(node.child_by_field_name("name"))
            if name:
                source = PurePosixPath(path)
                scope = module_context(node)
                candidate = None
                if scope is not None and source.name in ROOT_LAYOUTS and not attributes(node):
                    inferred = source.parent.joinpath(*scope, name).as_posix()
                    if len(inferred.encode()) <= 1024:
                        candidate = inferred
                return [self.reference(node, source_uid, "imports", f"mod {name}", target_path=candidate)]

        if node.type == "use_declaration":
            argument = node.child_by_field_name("argument")
            if argument:
                target = argument.child_by_field_name("path") if argument.type == "use_as_clause" else argument
                candidate = self.local_import(node, target)
                return [self.reference(node, source_uid, "imports", text(argument), candidate,
                                       path if candidate else None)]

        if node.type == "impl_item" and (trait := node.child_by_field_name("trait")):
            reference = self.reference(node, source_uid, "inherits", text(trait))
            scope = module_context(node)
            owner_name = local_type_name(node.child_by_field_name("type"))
            trait_name = local_type_name(trait)
            if scope is not None and not attributes(node) and owner_name and trait_name:
                reference["_implementation"] = (scoped_name(scope, owner_name), scoped_name(scope, trait_name))
            return [reference]
        return []

    @staticmethod
    def local_import(node, target):
        scope = module_context(node)
        if scope is None or attributes(node) or target is None or target.type != "scoped_identifier":
            return None
        parts = [part.strip().removeprefix("r#") for part in text(target).split("::")]
        if len(parts) > 1 and parts[0] == "self" and all(part.isidentifier() for part in parts[1:]):
            candidate = "::".join((*scope, *parts[1:]))
            if len(candidate.encode()) <= 4096:
                return candidate
        return None

    def parse(self, source, relative_path):
        result = super().parse(source, relative_path)
        named = defaultdict(list)
        for symbol in result.symbols:
            named[symbol["qualified_name"]].append(symbol)

        for reference in result.references:
            implementation = reference.pop("_implementation", None)
            if implementation:
                owner_name, trait_name = implementation
                owners = named[owner_name]
                traits = named[trait_name]
                if (len(owners) == 1 and owners[0]["kind"] in {"struct", "enum", "type"}
                        and len(traits) == 1 and traits[0]["kind"] == "interface"):
                    reference.update(source_uid=owners[0]["uid"], target_name=trait_name, target_path=relative_path)
        return result
