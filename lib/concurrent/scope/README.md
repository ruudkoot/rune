# Scopes

<!-- Area: Concurrency -->

Fibers that a part of a program begins and that are over when it is (`Scope`).
`Scope.run` gives its function a scope to begin fibers in, and returns once they
have ended. Where one raises an exception the others are cancelled, and it is
raised where the scope was begun, as if the work had been done there.
`Scope.runUntil` cancels what is not done by a time, and `Scope.first` what is not
done once one of several has a value.

A cancelled fiber has `SML90.Interrupt` raised where it waits, at whatever that is:
the libraries for concurrency leave the line that the fiber was in, and give
back what it held. One that computes asks with `Scope.check`. What is handed to
`Scope.fork` runs up to its first wait in a cancelled scope too, so a function that
gives back what it was given does so whenever the scope was cancelled.

`Task.par` and a scope differ in what an exception does: `par` lets the other half
go on to its end, so that what it raises is the same however the two ran, and a
scope cancels what is left. The page of `concurrent/task` has a table of what
`par` does in each case.

What they cost, in machine instructions on x86-64 with the code that `runevm`
compiles, on one worker, everything included:

                                                   instructions
    Scope.run that begins nothing                         1,340
    Scope.run of four fibers                             11,183
    Scope.first of four, three of them cancelled         15,626
    Scope.runUntil that begins nothing                   13,135
