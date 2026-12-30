# Mutexes, conditions and cells

<!-- Area: Concurrency -->

What fibers share something with, where a channel does not fit: a mutex that one
of them holds at a time (`Mutex`), a condition at which they wait for what it
guards to change (`Condition`), and a cell that is full or empty (`MVar`).

`Mutex.protect` and `MVar.modify` are the forms to use. They give back what
they took whatever exception comes, an interrupt at any moment included. The
mutex and the cell are handed on in the order in which fibers came for them.

`Mutex` here is not Poly/ML's of that name, which `concurrent/polyml` has as
`Thread.Mutex`: a program may use both.

An interrupt of `Fiber.interrupt` ends a wait at any of these, but for the wait
for the mutex with which `Condition.wait` ends, and it comes at no other moment.
The fiber that catches the user's interrupt (`Runtime.catchInterrupt`) may have
one at any call, one that comes just after `MVar.take` has the value included:
what must not be lost to that is taken and used with the interrupt masked, or in
`modify`.

What they cost, in machine instructions on x86-64 with the code that `runevm`
compiles, on one worker, everything included:

                                                                  instructions
    Mutex.lock and Mutex.unlock, nobody else there                         148
    Mutex.protect, nobody else there                                       211
    Mutex.lock and Mutex.unlock, four fibers that yield inside           1,460
    MVar.take and MVar.put, nobody else there                              302
    MVar.modify, nobody else there                                         354
    MVar.put in one fiber and MVar.take in another                         843
    a value through a place for one, a mutex and two conditions          2,784

A mutex that is free is taken and left in one atomic step each. Where fibers
hand values to each other a `Buffer` of `concurrent/channel` does with 400 what
the monitor of the last row does.
