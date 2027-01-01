"""Exercise source link routing through real Sphinx and AutoAPI HTML builds."""

import io
import os
import re
import tempfile
import unittest
from pathlib import Path

from sphinx.application import Sphinx


class EditOnGitHubTest(unittest.TestCase):
    def test_source_routing(self):
        extensions_dir = Path(__file__).resolve().parents[1] / "reST"
        with tempfile.TemporaryDirectory() as tempdir:
            repo = Path(tempdir)
            source = repo / "docs" / "reST"
            ref = source / "ref"
            ref.mkdir(parents=True)
            templates = source / "_templates"
            templates.mkdir()
            stubs = repo / "buildconfig" / "stubs" / "pygame"
            stubs.mkdir(parents=True)

            (stubs / "__init__.pyi").write_text(
                '"""Synthetic package docs only in __init__.pyi."""\n'
                "from .rect import Rect as Rect\n",
                encoding="utf-8",
            )
            (stubs / "draw.pyi").write_text(
                '"""Synthetic module documentation."""\n'
                'def same_source_marker() -> None:\n'
                '    """Synthetic function documentation."""\n'
                '    ...\n',
                encoding="utf-8",
            )
            (stubs / "rect.pyi").write_text(
                '"""Synthetic rect module docs only in rect.pyi."""\n'
                'class Rect:\n    """Synthetic Rect class docs only in rect.pyi."""\n'
                'def helper() -> None:\n    """Synthetic helper docs only in rect.pyi."""\n'
                "    ...\n",
                encoding="utf-8",
            )
            (stubs / "color.pyi").write_text(
                'class Color:\n    """Synthetic Color documentation."""\n',
                encoding="utf-8",
            )
            (stubs / "outer.pyi").write_text(
                '"""Synthetic outer module docs only in outer.pyi."""\n'
                "from .rect import helper as helper\n",
                encoding="utf-8",
            )

            (source / "conf.py").write_text(
                f"""import sys
sys.path.insert(0, {str(extensions_dir)!r})
extensions = ["autoapi.extension", "ext.documenters", "ext.edit_on_github"]
autoapi_dirs = [{str(stubs)!r}]
autoapi_generate_api_docs = False
autodoc_typehints = "none"
html_theme = "alabaster"
templates_path = ["_templates"]
edit_on_github_project = "example/project"
""",
                encoding="utf-8",
            )
            (templates / "page.html").write_text(
                '{% extends "!page.html" %}\n'
                '{% block body %}{{ super() }}\n'
                '<a href="{{ edit_on_github_url }}">Edit</a>\n'
                '<a href="{{ show_on_github_url }}">Show</a>\n'
                "{% endblock %}",
                encoding="utf-8",
            )
            (source / "common.txt").write_text(
                ".. role:: sl\n\n.. role:: sg\n", encoding="utf-8"
            )
            (ref / "common.txt").write_text(
                ".. include:: ../common.txt\n", encoding="utf-8"
            )
            (ref / "fragment.txt").write_text(
                ".. py:function:: included_marker()\n\n"
                "   This is hand-written API documentation.\n",
                encoding="utf-8",
            )

            # Sphinx resolves nested includes in the actual document context.
            fragments = source / "fragments"
            fragments.mkdir()
            (fragments / "outer.txt").write_text(
                ".. include:: nested_fragment.txt\n", encoding="utf-8"
            )
            (fragments / "nested_fragment.txt").write_text(
                "This decoy is not the actual included API.\n", encoding="utf-8"
            )
            (ref / "nested_fragment.txt").write_text(
                ".. py:function:: nested_relative_marker()\n\n"
                "   Hand-written API documentation.\n",
                encoding="utf-8",
            )
            if os.name != "nt":
                # This include is only shown in a literal example. The file
                # must not be resolved or opened by the source-link resolver.
                (ref / "loop.txt").symlink_to("loop.txt")

            module = ".. autopgmodule:: pygame.draw\n   :no-index:\n\n"
            cases = {
                "migrated": module,
                "same_source": module
                + ".. autopgfunction:: same_source_marker\n   :no-index:\n",
                "nested": module
                + ".. note::\n\n   .. py:function:: nested_marker()\n\n"
                "      Hand-written API documentation.\n",
                "whitespace": module + "..  py:function:: whitespace_marker()\n\n"
                "   Hand-written API documentation.\n",
                "included": module + ".. include:: fragment.txt\n",
                "nested_relative": module + ".. include:: ../fragments/outer.txt\n",
                "continuation": module + ".. include::\n   fragment.txt\n",
                "uppercase_include": module + ".. INCLUDE:: fragment.txt\n",
                "uppercase_manual": module
                + ".. py:FUNCTION:: uppercase_manual_marker()\n\n"
                "   Hand-written API documentation.\n",
                "literal_example_only": ".. code-block:: rst\n\n"
                "   .. autopgmodule:: pygame.draw\n",
                "comment_example_only": ".. Example directive in a comment.\n"
                "   .. autopgmodule:: pygame.draw\n",
                "literal_loop": module + ".. code-block:: rst\n\n"
                "   .. include:: loop.txt\n",
                "classmethod": module
                + ".. py:classmethod:: Fixture.classmethod_marker()\n\n"
                "   Hand-written API documentation.\n",
                "staticmethod": module
                + ".. py:staticmethod:: Fixture.staticmethod_marker()\n\n"
                "   Hand-written API documentation.\n",
                "decoratormethod": module
                + ".. py:decoratormethod:: Fixture.decoratormethod_marker\n\n"
                "   Hand-written API documentation.\n",
                "multiple": ".. autopgclass:: pygame.rect.Rect\n   :no-index:\n\n"
                ".. autopgclass:: pygame.color.Color\n   :no-index:\n",
                "package_reexport": ".. autopgmodule:: pygame\n   :no-index:\n\n"
                ".. autopgclass:: pygame.Rect\n   :no-index:\n",
                "function_reexport": ".. autopgmodule:: pygame.outer\n   :no-index:\n\n"
                ".. autopgfunction:: pygame.outer.helper\n   :no-index:\n",
                "class_same_source": ".. autopgmodule:: pygame.rect\n   :no-index:\n\n"
                ".. autopgclass:: pygame.rect.Rect\n   :no-index:\n",
            }
            for name, content in cases.items():
                (ref / f"{name}.rst").write_text(
                    f".. include:: common.txt\n\n{name}\n{'=' * len(name)}\n\n"
                    + content,
                    encoding="utf-8",
                )
            (source / "index.rst").write_text(
                "Index\n=====\n\n.. toctree::\n\n"
                + "".join(f"   ref/{name}\n" for name in cases),
                encoding="utf-8",
            )

            output = repo / "html"
            status = io.StringIO()
            warnings = io.StringIO()
            app = Sphinx(
                source,
                source,
                output,
                repo / "doctrees",
                "html",
                status=status,
                warning=warnings,
                freshenv=True,
            )
            app.build(force_all=True)
            self.assertEqual(app.statuscode, 0, status.getvalue() + warnings.getvalue())

            for name in cases:
                with self.subTest(page=name):
                    html = (output / "ref" / f"{name}.html").read_text(encoding="utf-8")
                    target = (
                        "buildconfig/stubs/pygame/draw.pyi"
                        if name in ("migrated", "same_source", "literal_loop")
                        else f"docs/reST/ref/{name}.rst"
                    )
                    if name == "class_same_source":
                        target = "buildconfig/stubs/pygame/rect.pyi"
                    marker = {
                        "included": "included_marker",
                        "continuation": "included_marker",
                        "uppercase_include": "included_marker",
                        "nested": "nested_marker",
                        "whitespace": "whitespace_marker",
                        "nested_relative": "nested_relative_marker",
                        "uppercase_manual": "uppercase_manual_marker",
                        "classmethod": "classmethod_marker",
                        "staticmethod": "staticmethod_marker",
                        "decoratormethod": "decoratormethod_marker",
                    }.get(name)
                    if marker:
                        self.assertRegex(html, rf'id="[^"]*{marker}"')
                    elif name == "same_source":
                        self.assertIn("same_source_marker", html)
                    elif name == "multiple":
                        self.assertIn("Rect", html)
                        self.assertIn("Color", html)
                    elif name == "literal_loop":
                        self.assertIn("loop.txt", html)
                    elif name == "package_reexport":
                        self.assertIn(
                            "Synthetic package docs only in __init__.pyi.", html
                        )
                        self.assertIn(
                            "Synthetic Rect class docs only in rect.pyi.", html
                        )
                    elif name == "function_reexport":
                        self.assertIn(
                            "Synthetic outer module docs only in outer.pyi.", html
                        )
                        self.assertIn("Synthetic helper docs only in rect.pyi.", html)
                    elif name == "class_same_source":
                        self.assertIn(
                            "Synthetic rect module docs only in rect.pyi.", html
                        )
                        self.assertIn(
                            "Synthetic Rect class docs only in rect.pyi.", html
                        )
                    links = dict(
                        (label, url)
                        for url, label in re.findall(
                            r'<a href="([^"]+)">(Edit|Show)</a>', html
                        )
                    )
                    self.assertEqual(
                        links,
                        {
                            "Edit": f"https://github.com/example/project/edit/main/{target}",
                            "Show": f"https://github.com/example/project/blob/main/{target}",
                        },
                    )


if __name__ == "__main__":
    unittest.main()
