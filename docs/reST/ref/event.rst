.. include:: common.txt

:mod:`pygame.event`
===================

.. autopgmodule:: pygame.event
   :members:

.. py:attribute:: Event.__dict__

  | :sl:`Event attribute dictionary.`
  | :sg:`__dict__ -> dict`

   This attribute is read-only, but its dictionary contents can be modified.
   It contains the event type-specific attributes. The ``dict`` attribute is
   an alias for backward compatibility.

   For example, a ``KEYDOWN`` event has ``unicode``, ``key``, and ``mod``
   attributes.
