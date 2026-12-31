# Actors

<!-- Area: Concurrency -->

A fiber that others send messages to, and that does one after the other what
they say (`Actor`). What it keeps is its own, so that no mutex guards it, and
who wants an answer sends a function that is given it.

Messages come in the order in which one fiber sent them, all of them, and
nothing chooses among those that wait. There are no links between actors: one
that raises an exception it does not handle ends the program, as any fiber does.

What they cost, in machine instructions on x86-64 with the code that `runevm`
compiles, on one worker:

                                                                        instructions
    a message there and one back, each side waiting for it                     1,686
    a message sent before it is received                                         372
    the same where a hundred thousand wait, their collection included            838
