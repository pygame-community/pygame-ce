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

## `transform`

### Legacy smoothscale backends
The legacy `"MMX"` and `"SSE"` backends for `transform.smoothscale` have
been removed. `"GENERIC"`, `"SSE2"`, and `"NEON"` remain. No code changes
will be needed unless `transform.set_smoothscale_backend` is called with
one of the removed backends.

## `Surface`

### Constructor exceptions
`pygame.Surface()` now raises `TypeError` instead of `ValueError` when an
argument has the wrong type:

- `size` that is not a sequence of two items, or has an item that cannot be
  converted to an integer (e.g. a string)
- a `Surface` passed as `depth` together with `masks`
- a `depth` that cannot be converted to an integer (e.g. a string), when
  `masks` is given. Numbers such as `32.0` are still accepted.
- `masks` that is not a sequence, or is a sequence that does not have exactly
  four items

Code that catches `ValueError` around these calls should catch `TypeError`
(or both) instead. Invalid values of the right type still raise `ValueError`:
for example an unsupported bit depth, an integer `size` or `depth` too large
to convert, or an invalid item inside a four-item `masks` sequence.
