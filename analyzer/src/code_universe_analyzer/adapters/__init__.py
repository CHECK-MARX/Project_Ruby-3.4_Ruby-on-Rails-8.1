from functools import cache
from importlib import import_module

from tree_sitter import Language, Parser

from .c import CAdapter
from .cpp import CppAdapter
from .csharp import CSharpAdapter
from .java import JavaAdapter
from .javascript import JavaScriptAdapter
from .python import PythonAdapter
from .ruby import RubyAdapter
from .rust import RustAdapter
from .typescript import TypeScriptAdapter

ADAPTERS = {
    "ruby": (RubyAdapter, "ruby"),
    "rust": (RustAdapter, "rust"),
    "java": (JavaAdapter, "java"),
    "c": (CAdapter, "c"),
    "cpp": (CppAdapter, "cpp"),
    "csharp": (CSharpAdapter, "c_sharp"),
    "python": (PythonAdapter, "python"),
    "javascript": (JavaScriptAdapter, "javascript"),
    "typescript": (TypeScriptAdapter, "typescript"),
}


@cache
def get_adapter(language_id: str, suffix: str = ""):
    adapter_type, grammar = ADAPTERS[language_id]
    module = import_module(f"tree_sitter_{grammar}")
    if grammar == "typescript":
        capsule = module.language_tsx() if suffix == ".tsx" else module.language_typescript()
    else:
        capsule = module.language()
    return adapter_type(Parser(Language(capsule)))
