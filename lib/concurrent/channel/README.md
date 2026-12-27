# Channels

<!-- Area: Concurrency -->

Channels between the fibers of a program: one on which two fibers meet
(`Channel`), one with room for so many values (`Buffer`), one with all the room
that is wanted (`Mailbox`), and the choice between several channels and times
(`Event`).

A program that has a fiber make values and another use them takes a `Buffer`:
its room keeps the first from running ahead, and most values pass without either
having to wait. A `Channel` tells who sends that the value was received. A
`Mailbox` never holds back who sends, and so is for few values, or for those that
must not wait.

`Event` is Concurrent ML's choice: `Event.select` waits for whichever of several
things comes first, a value from one channel, a value taken at another, a time,
and does that one alone. It works on `Channel`s, whose two sides it can both
offer.

Those who wait at one of these are served in the order in which they came. An
interrupt (`Fiber.interrupt`) ends a wait, with nothing sent or received, and
whoever comes later is not matched with a fiber that has gone.

The fiber that catches the user's interrupt (`Runtime.catchInterrupt`) may have
one at any call, one that comes just after a value was sent or received
included. A value that is not to be lost to that is received and used with the
interrupt masked (`Runtime.maskInterrupt`), and then none ends the wait either.

What they cost, in machine instructions on x86-64 with the code that `runevm`
compiles, on one worker, lock and mask included, beside the same written in C in
the runtime; the second column is of a C that switches fibers as cheaply as
compiled code does, which was not measured but worked out:

                                                    instructions   over C   over that C
    Channel: a value there and one back                    1,788     1.36           2.4
    Channel: a value round a ring, a fiber on                888     1.38           2.5
    Buffer of 16: a value, one fiber on each side            383     0.93           1.0
    Buffer of 16: a value, four on each side                 517     1.11           1.4
    Event: a value by a choice of 2                        1,516     2.04           3.3
    Event: a value by a choice of 8                        1,869     2.19           3.3

Interpreted (`runevm --jit=off`) they take about nine to ten times what the C does, a
choice fifteen to seventeen.
