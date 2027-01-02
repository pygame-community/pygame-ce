# Migrating to pygame-ce 3.0

This document provides information on what you might expect to see differently
between pygame-ce 2.x.x and pygame-ce 3.x.x. Unless otherwise noted in
documentation, none of these adjustments will apply to 2.x.x versions.

## Support Prompt

The pygame-ce support prompt, as well as the environment variable to disable it,
will be removed in 3.x.x pygame-ce versions. It's been a long-time default
printout of the library, but it is archaic and provides far less useful
information than `pygame.print_debug_info()` does, and so it's about time that
it gets removed.

So, users will have to say goodbye to their old companion

`pygame-ce 3.0.0.dev1 (SDL 3.4.0, Python 3.13.3)`

and the `PYGAME_HIDE_SUPPORT_PROMPT` environment variable.

## Build System

The legacy setup.py-based buildconfig has been removed; the meson-python
build backend has been the only supported build system for some time.

## Miscellaneous Function Changes

### print_debug_info
Removed the `filename` argument and added `get_debug_info` to get the raw string.

## `Rect`

### `__contains__` (`value in rect`)
Removed the undocumented `__contains__` functionality to check if one rect is completely inside another rect. Use the `contains()` method instead. (The original behavior of checking if the value is a coordinate or dimension is preserved.)

## `Surface`

### Constructor errors
The `Surface()` constructor now raises `TypeError` instead of `ValueError` when an
argument has the wrong type or shape:

- `size` is not a sequence of two numbers;
- `depth` is not a number (or is a `Surface`) when `masks` is given;
- `masks` is not a sequence of length four.

Other errors are unchanged. For example, an unsupported bit depth, a `depth` too
large to fit in an integer, or a `masks` sequence of length four with invalid items
still raise `ValueError`, and negative sizes still raise `pygame.error`.

## `transform`

### Legacy smoothscale backends
The legacy `"MMX"` and `"SSE"` backends for `transform.smoothscale` have
been removed. `"GENERIC"`, `"SSE2"`, and `"NEON"` remain. No code changes
will be needed unless `transform.set_smoothscale_backend` is called with
one of the removed backends.

## Constants

### `KSCAN_NONUSHASH`
Removed, because SDL3 deprecates the underlying scancode. SDL reports this key as `KSCAN_BACKSLASH` instead.
