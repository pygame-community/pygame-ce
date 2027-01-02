"""
from: https://gist.github.com/mgedmin/6052926
Sphinx extension to add ReadTheDocs-style "Edit on GitHub" links to the
sidebar.
Loosely based on https://github.com/astropy/astropy/pull/347
"""

import os
import warnings
from pathlib import Path

from docutils import nodes
from sphinx import addnodes


__license__ = "BSD (3 clause)"


def get_autoapi_source(objects, name, repository):
    obj = objects.get(name)
    if obj is None:
        return None

    # As in AutopgDocumenter, a stub without a docstring may use the Python
    # implementation's documentation (for example, pygame.cursors).
    if not obj.docstring:
        implementation = objects.get(obj.id.replace("pygame", "src_py"))
        if implementation is not None and implementation.docstring:
            obj = implementation

    # A re-export may belong to an enclosing class or module. Follow
    # AutoAPI's original paths while walking up to the containing file.
    name = obj.id
    visited = set()
    while name and name not in visited:
        visited.add(name)
        module = objects.get(name)
        if module is not None:
            original = module.obj.get("original_path")
            if original:
                name = original
                continue
            filename = module.obj.get("file_path")
        else:
            filename = None
        if filename:
            try:
                filename = Path(filename).resolve()
                if filename.is_relative_to(repository) and filename.is_file():
                    return filename.relative_to(repository).as_posix()
            except (OSError, RuntimeError):
                return None
            break
        name = name.rpartition(".")[0]
    return None


def get_source_path(app, path):
    """Return the repository-relative file containing the page's documentation."""
    path = Path(path)
    rst_path = (Path("docs/reST") / path).as_posix()
    if len(path.parts) != 2 or path.parts[0] != "ref" or path.suffix != ".rst":
        return rst_path

    env = app.builder.env
    try:
        doctree = env.get_doctree(path.with_suffix("").as_posix())
    except (OSError, KeyError):
        return rst_path

    # Use Sphinx's parsed nodes, not directive-looking text in the RST. This
    # distinguishes generated documentation from actual hand-written API
    # signatures, including those in included fragments.
    prefix = "docstring of "
    for signature in doctree.findall(addnodes.desc_signature):
        if signature.parent.get("domain") == "py" and not (
            isinstance(signature.source, str) and signature.source.startswith(prefix)
        ):
            return rst_path

    names = {
        node.source[len(prefix):]
        for node in doctree.findall()
        if isinstance(getattr(node, "source", None), str) and node.source.startswith(prefix)
    }
    # A hand-written module directive may have a target without a signature.
    for node in doctree.findall(nodes.Element):
        for refid in node.get("ids", ()):
            if refid.startswith("module-") and refid[len("module-"):] not in names:
                return rst_path

    # A qualified child can be a re-export from a different file, so check
    # the real source of every generated documentation object.
    objects = env.autoapi_all_objects
    repository = Path(app.builder.srcdir).resolve().parents[1]
    sources = set()
    has_primary = False
    for name in names:
        obj = objects.get(name)
        if obj is None:
            return rst_path
        if obj.obj.get("type") in ("module", "package", "class"):
            has_primary = True
        source = get_autoapi_source(objects, name, repository)
        if source is None:
            return rst_path
        sources.add(source)

    # Only link away from the RST when its parsed documentation has one
    # identifiable source file.
    if has_primary and len(sources) == 1:
        return sources.pop()
    return rst_path


def get_github_url(app, view, path):
    return "https://github.com/{project}/{view}/{branch}/{path}".format(
        project=app.config.edit_on_github_project,
        view=view,
        branch=app.config.edit_on_github_branch,
        path=get_source_path(app, path),
    )


def html_page_context(app, pagename, templatename, context, doctree):
    if templatename != "page.html":
        return

    if not app.config.edit_on_github_project:
        warnings.warn("edit_on_github_project not specified")
        return

    path = os.path.relpath(doctree.get("source"), app.builder.srcdir)
    show_url = get_github_url(app, "blob", path)
    edit_url = get_github_url(app, "edit", path)

    context["show_on_github_url"] = show_url
    context["edit_on_github_url"] = edit_url


def setup(app):
    app.add_config_value("edit_on_github_project", "", True)
    app.add_config_value("edit_on_github_branch", "main", True)
    app.connect("html-page-context", html_page_context)
