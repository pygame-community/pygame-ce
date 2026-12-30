import autoapi
import autoapi.documenters
from autoapi._objects import PythonClass
import re

def _enclosing_class_name(object):
    parts = object.qual_name.split(".")[:-1]
    return parts[-1] if parts else None

def build_signatures(object):
    name = object.short_name

    if isinstance(object, PythonClass):
        if object.constructor is not None:
            object = object.constructor
            object.obj["return_annotation"] = name
            object.obj["overloads"] = [
                (arg, name) for arg, _ in object.obj["overloads"]
            ]

        else:
            for child in object.children:
                if child.short_name == "__new__":
                    object = child
                    break

    if object is None or object.obj.get("args", None) is None:
        return

    enclosing_class = _enclosing_class_name(object)

    sigs = [(object.obj["args"], object.obj["return_annotation"])]
    sigs.extend(object.obj["overloads"])

    for args, ret in sigs:
        if enclosing_class is not None:
            ret = re.sub(r"\bSelf\b", enclosing_class, ret)
        arg_string = ""
        for modifier, arg_name, _, default in args:
            modifier = modifier or ""
            arg_name = arg_name or ""
            default = default or ""

            if default:
                default = "=" + default
            arg_string += f", {modifier}{arg_name}{default}"

        if arg_string:
            arg_string = arg_string[2:]

        if object.obj["type"] == "property":
            arg_string = ""
        else:
            arg_string = f"({arg_string})"

        if ret.count("[") > 2 or ret.count(",") > 3:
            ret = ret.split("[")[0]
            if ret in ("Optional", "Union"):
                ret = "..."

        # Shorten "pygame.module.X" types to "X"
        ret = re.sub(r"pygame(.[a-zA-Z0-9_]+)+", lambda x: x.group(1)[1:], ret)
        ret = ret.replace("Ellipsis", "...")

        yield f"| :sg:`{name}{arg_string} -> {ret}`"


def get_doc(env, obj):
    if obj.docstring:
        return obj.docstring

    # If we don't already have docs, check if a python implementation exists of this
    # module and return its docstring if it does
    python_object = env.autoapi_all_objects.get(
        obj.id.replace("pygame", "src_py"), None
    )
    if python_object is not None:
        return python_object.docstring

    return ""


class AutopgDocumenter(autoapi.documenters.AutoapiDocumenter):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        stub_path = self.env.srcdir.parent.parent / "buildconfig" / "stubs" / "pygame"
        stub_file = stub_path / f"{self.env.docname.removeprefix('ref/')}.pyi"
        if stub_file.exists():
            self.env.note_dependency(stub_file.as_posix())

        src_path = self.env.srcdir.parent.parent / "src_py"
        src_file = src_path / f"{self.env.docname.removeprefix('ref/')}.py"
        if src_file.exists():
            self.env.note_dependency(src_file.as_posix())

    def format_signature(self, **kwargs):
        return ""

    def get_doc(self, encoding=None, ignore=1):
        if self.env.docname == "ref/rect" and self.object.short_name == "Rect":
            print("DEBUG_RECT Rect:", type(self.object).__name__, "id=", self.object.id, "qual_name=", getattr(self.object, "qual_name", None))
            print("DEBUG_RECT imported=", getattr(self.object, "imported", None), "bases=", getattr(self.object, "bases", None))
            print("DEBUG_RECT doc_len=", len(self.object.docstring or ""), "children=", [c.short_name for c in getattr(self.object, "children", ())])
            print("DEBUG_RECT keys=", sorted(k for k in self.env.autoapi_all_objects if k.endswith(("Rect", "_GenericRect"))))
            for k in ("pygame.rect._GenericRect", "pygame.rect.Rect", "pygame.Rect"):
                o = self.env.autoapi_all_objects.get(k)
                if o is not None:
                    print("DEBUG_RECT map", k, type(o).__name__, "doc_len=", len(o.docstring or ""), "children=", len(getattr(o, "children", ())), "bases=", getattr(o, "bases", None))
        return [get_doc(self.env, self.object).splitlines()]

    def add_directive_header(self, sig: str) -> None:
        super().add_directive_header(sig)
        if "module" in self.objtype:
            sourcename = self.get_sourcename()
            self.add_line(f"   :synopsis: {self.get_doc()[0][0]}", sourcename)

    def get_object_members(self, want_all):
        members_check_module, members = super().get_object_members(want_all)
        if self.env.docname == "ref/rect" and self.object.short_name == "Rect":
            raw = list(members)
            print(
                "DEBUG_RECT super members:",
                [
                    (m.object.id, getattr(m.object, "imported", None), len(get_doc(self.env, m.object)))
                    for m in raw
                ],
            )
            members = raw
        members = (
            member
            for member in members
            if not member.object.imported and get_doc(self.env, member.object) != ""
        )

        return members_check_module, members

    def process_doc(self, docstrings):
        for docstring in docstrings:
            if not docstring:
                continue

            yield f"| :sl:`{docstring[0]}`"

            if "args" in self.object.obj or hasattr(self.object, "constructor"):
                yield from build_signatures(self.object)
            else:
                annotation = self.object.obj.get("annotation", None)
                if annotation is not None:
                    if annotation.count("[") > 2 or annotation.count(",") > 3:
                        annotation = "..."
                    yield f"| :sg:`{self.object.short_name} -> {annotation}`"

            yield from docstring[1:]

        yield ""


def setup(app):
    names = [
        "function",
        "property",
        "decorator",
        "class",
        "method",
        "data",
        "attribute",
        "module",
        "exception",
    ]

    for name in names:
        capitalized = name.capitalize()
        app.add_autodocumenter(
            type(
                f"Autopg{capitalized}Documenter",
                (
                    AutopgDocumenter,
                    getattr(autoapi.documenters, f"Autoapi{capitalized}Documenter"),
                ),
                {"objtype": f"pg{name}"},
            )
        )
