import os
import re
import subprocess
import sys
import unittest
from pathlib import Path


class DocsIncludedTest(unittest.TestCase):
    def test_doc_import_works(self):
        from pygame.docs import PKG_DIR, has_local_docs

    @unittest.skipIf("CI" not in os.environ, "Docs not required for local builds")
    def test_docs_included(self):
        from pygame.docs import has_local_docs

        self.assertTrue(has_local_docs())

    def test_edit_on_github_links(self):
        # Both a source checkout and an installed package have docs/generated
        # next to their test package.
        docs_dir = Path(__file__).resolve().parents[1] / "docs" / "generated"
        if not docs_dir.is_dir() and "CI" not in os.environ:
            self.skipTest("Docs not required for local builds")

        sources = {
            "ref/rect": "buildconfig/stubs/pygame/rect.pyi",
            "ref/window": "buildconfig/stubs/pygame/window.pyi",
            "ref/draw": "buildconfig/stubs/pygame/draw.pyi",
            "ref/cursors": "src_py/cursors.py",
            "ref/font": "docs/reST/ref/font.rst",
            "ref/math": "docs/reST/ref/math.rst",
            "ref/scrap": "docs/reST/ref/scrap.rst",
            "ref/pygame": "docs/reST/ref/pygame.rst",
            "index": "docs/reST/index.rst",
        }
        prefix = "https://github.com/pygame-community/pygame-ce/edit/main/"
        for page, source in sources.items():
            with self.subTest(page=page):
                html = (docs_dir / f"{page}.html").read_text(encoding="utf-8")
                links = re.findall(r'href="(' + re.escape(prefix) + r'[^"]+)"', html)
                self.assertEqual(links, [prefix + source])

    @unittest.skipIf("CI" not in os.environ, "Docs not required for local builds")
    def test_docs_command(self):
        try:
            subprocess.run(
                [sys.executable, "-m", "pygame.docs"],
                timeout=5,
                # check ensures an exception is raised when the process fails
                check=True,
                # pipe stdout/stderr so that they don't clutter main stdout
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
        except subprocess.TimeoutExpired:
            # timeout errors are not an issue
            pass


if __name__ == "__main__":
    unittest.main()
