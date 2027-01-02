"""Run the pygame test suite in the iOS or Android testbed app.

This is used as cibuildwheel's test command on iOS and Android (see
pyproject.toml). The test suite is installed with pygame (as pygame.tests);
this module only configures the environment and runs it.

The testbed apps are plain CPython apps, not SDL apps: there is no SDL-managed
window or audio device. So the tests run against SDL's dummy video and disk
audio drivers, as they do on desktop CI.
"""

import os
import sys
import tempfile
import unittest

# test-environment isn't passed to the Android testbed, so set these here.
os.environ.setdefault("SDL_VIDEODRIVER", "dummy")
os.environ.setdefault("SDL_AUDIODRIVER", "disk")
# The app bundle is read-only; SDL's disk audio driver writes to the cwd by
# default.
os.environ.setdefault(
    "SDL_DISKAUDIOFILE", os.path.join(tempfile.gettempdir(), "sdlaudio.raw")
)

# The same tags that are excluded by desktop CI (see [tool.cibuildwheel] in
# pyproject.toml).
EXCLUDE = "opengl,music,timing"

# On Android, SDL's audio, joystick, game controller, power, locale and pref
# path support is implemented by calling into SDL's Java code (SDLActivity),
# through a JavaVM that SDL gets from JNI_OnLoad. The CPython testbed app
# doesn't include SDLActivity, so pygame raises pygame.error for those
# features (see PG_ANDROID_JNI_CHECK), and pygame.init() reports the mixer and
# joystick modules as failing to initialize. Apps that use these features on
# Android need to be built with SDL's Java code.
#
# These tests are skipped, rather than excluded, so they appear in the output.
ANDROID_NEEDS_SDL_JAVA = {
    # module: test classes, or "Class.test" names; None means the whole module.
    "mixer_test": None,
    "mixer_music_test": None,
    "controller_test": None,
    "joystick_test": ["JoystickModuleTest"],
    "system_test": [
        "SystemModuleTest.test_get_power_state",
        "SystemModuleTest.test_get_pref_locales",
        "SystemModuleTest.test_get_pref_path",
    ],
    # These expect all modules (including the mixer) to initialize.
    "base_test": [
        "BaseModuleTest.test_init",
        "BaseModuleTest.test_quit__and_init",
    ],
}
ANDROID_SKIP_REASON = (
    "needs SDL's Java code (SDLActivity), which the Android testbed doesn't have"
)


def install_android_skips():
    from pygame.tests.test_utils import test_machinery

    loader_class = test_machinery.PygameTestLoader
    get_names = loader_class.getTestCaseNames

    def should_skip(test_class, name):
        module = test_class.__module__.rpartition(".")[2]
        if module not in ANDROID_NEEDS_SDL_JAVA:
            return False
        targets = ANDROID_NEEDS_SDL_JAVA[module]
        if targets is None:
            return True
        cls = test_class.__name__
        return cls in targets or f"{cls}.{name}" in targets

    def class_skipped(test_class):
        module = test_class.__module__.rpartition(".")[2]
        targets = ANDROID_NEEDS_SDL_JAVA.get(module, ())
        return targets is None or test_class.__name__ in targets

    def getTestCaseNames(self, test_class):
        names = get_names(self, test_class)
        if class_skipped(test_class):
            # Skip the whole class, so setUpClass (which may call
            # pygame.init()) isn't run either.
            test_class.__unittest_skip__ = True
            test_class.__unittest_skip_why__ = ANDROID_SKIP_REASON
            return names
        for name in names:
            if should_skip(test_class, name):
                method = getattr(test_class, name)
                setattr(test_class, name, unittest.skip(ANDROID_SKIP_REASON)(method))
        return names

    loader_class.getTestCaseNames = getTestCaseNames


if __name__ == "__main__":
    if sys.platform == "android":
        install_android_skips()

    sys.argv[1:] = ["-v", "--exclude", EXCLUDE, *sys.argv[1:]]

    import runpy

    runpy.run_module("pygame.tests", run_name="__main__", alter_sys=True)
