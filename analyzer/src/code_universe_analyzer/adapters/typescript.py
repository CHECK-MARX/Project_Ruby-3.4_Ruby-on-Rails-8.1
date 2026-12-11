from typing import ClassVar

from .javascript import JavaScriptAdapter


class TypeScriptAdapter(JavaScriptAdapter):
    language_id = "typescript"
    extensions = (".ts", ".tsx")
    definitions: ClassVar[dict[str, str]] = {
        **JavaScriptAdapter.definitions, "abstract_class_declaration": "class",
        "interface_declaration": "interface", "type_alias_declaration": "type",
        "enum_declaration": "enum", "method_signature": "method",
        "abstract_method_signature": "method", "internal_module": "namespace",
    }
