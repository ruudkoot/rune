# Locks and lines of waiting fibers

<!-- Area: Concurrency -->

What the libraries for concurrency are written with: a lock of a few
instructions that masks the interrupt while it is held (`Lock`), and the line of
the fibers that wait for something such a lock guards (`Line`).

A program that uses channels, tasks or mutexes needs neither. They are for who
writes a structure of that kind, over `Fiber` and `Atomic`, that has to hold
where a fiber may lose its turn between any two instructions, where several run
at once, and where an interrupt may come. `Channel`, `Event`, `Mutex` and the
rest are examples of all that is in them.

The rules that they keep, and that a structure built on them has to:

- What is more than one word has one lock, held while the words are read and
  written, and never while its holder waits.
- The interrupt is masked before the lock is taken, and the mask given back, as
  it was, after everything is done: serving a fiber that was taken out of a line
  is part of it.
- A fiber that waits gets in line under the lock with a wait of its own, and
  whoever takes it out gives that wait what it waits for. A wait that refuses is
  of a fiber that has gone, and the next is served.
- Nothing that may raise an exception is done with the lock held: no function of
  the program, and no array whose size the program chooses, for which the heap
  may have no room.
- In a function that foreign code has called back nothing that waits can: it
  raises `Fail`, and taking a lock may be such a wait; with several workers for
  up to 200 milliseconds, since whoever has the lock may go on at another, and so
  in every operation of these libraries that takes one. Whatever is held is let go
  then, the fiber leaves the lines that it is in, and the mask is as it was.
- A cell that one fiber writes and another reads without the lock is an
  `Atomic.t`.
- A lock keeps no line: who finds it taken gives its turn away and looks again.
  A loop that takes the lock whenever something wakes it, and that may be woken
  at every turn it has, gives a turn away without the lock each time round. Its
  turns might all end while it has the lock otherwise, and nobody else would
  ever get it.
