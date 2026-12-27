# Poly/ML's threads

<!-- Area: Concurrency -->

The structure `Thread` of Poly/ML, with its `Thread.Thread`, `Thread.Mutex` and
`Thread.ConditionVar`, over Rune's fibers, and the `Universal` that a thread's own
store is tagged with. It is for programs that were written for Poly/ML, HOL4's
futures and its limits of time among them.

What is not here: an interrupt is raised where its thread waits and not while it
computes, whatever the interrupt state, and there is no `kill`. A thread that
computes for long asks with `testInterrupt`.

`Thread.Mutex` is Poly/ML's, and a structure called `Mutex` at the top of a program
is that of `concurrent/sync`. A program may use both; this library brings no
`Mutex` of its own to the top, and a program for Poly/ML that names one there,
opened from `Thread`, does as it did.

What they cost, in machine instructions on x86-64 with the code that `runevm`
compiles, on one worker:

                                                                     instructions
    Mutex.lock and Mutex.unlock, nobody else there                            128
    a thread forked, and waited for with a mutex and a condition            3,366
    a thread forked, and interrupted where it waits at a condition          4,755
