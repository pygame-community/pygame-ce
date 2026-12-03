import unittest

import pygame
import pygame._sdl2.controller
from pygame.tests.test_utils import prompt, question


class JoystickTypeTest(unittest.TestCase):
    def todo_test_Joystick(self):
        # __doc__ (as of 2008-08-02) for pygame.joystick.Joystick:

        # pygame.joystick.Joystick(id): return Joystick
        # create a new Joystick object
        #
        # Create a new joystick to access a physical device. The id argument
        # must be a value from 0 to pygame.joystick.get_count()-1.
        #
        # To access most of the Joystick methods, you'll need to init() the
        # Joystick. This is separate from making sure the joystick module is
        # initialized. When multiple Joysticks objects are created for the
        # same physical joystick device (i.e., they have the same ID number),
        # the state and values for those Joystick objects will be shared.
        #
        # The Joystick object allows you to get information about the types of
        # controls on a joystick device. Once the device is initialized the
        # Pygame event queue will start receiving events about its input.
        #
        # You can call the Joystick.get_name() and Joystick.get_id() functions
        # without initializing the Joystick object.
        #

        self.fail()

    def test_Joystick_alias(self):
        """Check if pygame.Joystick is present and the correct type."""
        self.assertIs(pygame.Joystick, pygame.joystick.Joystick)

    def test_send_effect(self):
        """send_effect() takes a bytes-like object and returns a bool."""
        self.assertTrue(hasattr(pygame.joystick.JoystickType, "send_effect"))
        pygame.joystick.init()
        try:
            if pygame.joystick.get_count() == 0:
                self.skipTest("No joystick connected")
            joy = pygame.joystick.Joystick(0)
            # most joysticks do not support custom effects: only check the type
            self.assertIsInstance(joy.send_effect(b""), bool)
            self.assertIsInstance(joy.send_effect(bytearray(4)), bool)
            self.assertIsInstance(joy.send_effect([5, 0, 255]), bool)
            with self.assertRaises(TypeError):
                joy.send_effect("not bytes")
            with self.assertRaises(TypeError):
                joy.send_effect(42)
            with self.assertRaises(ValueError):
                joy.send_effect([0, 256])
        finally:
            pygame.joystick.quit()


class JoystickModuleTest(unittest.TestCase):
    def test_get_init(self):
        # Check that get_init() matches what is actually happening
        def error_check_get_init():
            try:
                pygame.joystick.get_count()
            except pygame.error:
                return False
            return True

        # Start uninitialised
        self.assertEqual(pygame.joystick.get_init(), False)

        pygame.joystick.init()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # True
        pygame.joystick.quit()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # False

        pygame.joystick.init()
        pygame.joystick.init()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # True
        pygame.joystick.quit()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # False

        pygame.joystick.quit()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # False

        for i in range(100):
            pygame.joystick.init()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # True
        pygame.joystick.quit()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # False

        for i in range(100):
            pygame.joystick.quit()
        self.assertEqual(pygame.joystick.get_init(), error_check_get_init())  # False

    def test_init(self):
        """
        This unit test is for joystick.init()
        It was written to help reduce maintenance costs
        and to help test against changes to the code or
        different platforms.
        """
        pygame.quit()
        # test that pygame.init automatically calls joystick.init
        pygame.init()
        self.assertEqual(pygame.joystick.get_init(), True)

        # Controller module interferes with the joystick module.
        pygame._sdl2.controller.quit()

        # test that get_count doesn't work w/o joystick init
        # this is done before and after an init to test
        # that init activates the joystick functions
        pygame.joystick.quit()
        with self.assertRaises(pygame.error):
            pygame.joystick.get_count()

        # test explicit call(s) to joystick.init.
        # Also test that get_count works once init is called
        iterations = 20
        for i in range(iterations):
            pygame.joystick.init()
        self.assertEqual(pygame.joystick.get_init(), True)
        self.assertIsNotNone(pygame.joystick.get_count())

    def test_quit(self):
        """Test if joystick.quit works."""

        pygame.joystick.init()

        self.assertIsNotNone(pygame.joystick.get_count())  # Is not None before quit

        pygame.joystick.quit()

        with self.assertRaises(pygame.error):  # Raises error if quit worked
            pygame.joystick.get_count()

    def test_get_count(self):
        # Test that get_count correctly returns a non-negative number of joysticks
        pygame.joystick.init()

        try:
            count = pygame.joystick.get_count()
            self.assertGreaterEqual(
                count, 0, ("joystick.get_count() must return a value >= 0")
            )
        finally:
            pygame.joystick.quit()


class JoystickInteractiveTest(unittest.TestCase):
    __tags__ = ["interactive"]

    def test_get_count_interactive(self):
        # Test get_count correctly identifies number of connected joysticks
        prompt(
            "Please connect any joysticks/controllers now before starting the "
            "joystick.get_count() test."
        )

        pygame.joystick.init()
        # pygame.joystick.get_count(): return count
        # number of joysticks on the system, 0 means no joysticks connected
        count = pygame.joystick.get_count()

        response = question(
            "NOTE: Having Steam open may add an extra virtual controller for "
            "each joystick/controller physically plugged in.\n"
            f"joystick.get_count() thinks there is [{count}] joystick(s)/controller(s)"
            "connected to this system. Is this correct?"
        )

        self.assertTrue(response)

        # When you create Joystick objects using Joystick(id), you pass an
        # integer that must be lower than this count.
        # Test Joystick(id) for each connected joystick
        if count != 0:
            for x in range(count):
                pygame.joystick.Joystick(x)
            with self.assertRaises(pygame.error):
                pygame.joystick.Joystick(count)

        pygame.joystick.quit()

    def test_send_effect_dualsense_interactive(self):
        # Adaptive trigger effects of the PS5 DualSense, with the same packet
        # layout used by SDL's test program (testcontroller.c): 47 bytes,
        # right trigger effect at offset 10, left trigger effect at offset 21.
        prompt(
            "Please connect a PlayStation 5 DualSense controller (USB or "
            "Bluetooth) before the joystick.send_effect() test."
        )
        pygame.joystick.init()
        try:
            joy = None
            for i in range(pygame.joystick.get_count()):
                candidate = pygame.joystick.Joystick(i)
                if "dualsense" in candidate.get_name().lower():
                    joy = candidate
                    break
            if joy is None:
                self.skipTest("No DualSense controller connected")

            def trigger_effect(effect):
                data = [0] * 47
                data[0] = 0x04 | 0x08  # modify right and left trigger effects
                data[10 : 10 + len(effect)] = effect
                data[21 : 21 + len(effect)] = effect
                return data

            resistance = [0x01, 0, 110]
            clear = [0x05]

            self.assertTrue(joy.send_effect(trigger_effect(resistance)))
            response = question(
                "Press L2 and R2: do the triggers now resist being pulled?"
            )
            self.assertTrue(joy.send_effect(trigger_effect(clear)))
            self.assertTrue(response)
            self.assertTrue(
                question("Press L2 and R2 again: are the triggers back to normal?")
            )
        finally:
            pygame.joystick.quit()


################################################################################

if __name__ == "__main__":
    unittest.main()
