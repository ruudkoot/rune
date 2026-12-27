# Transactions

<!-- Area: Concurrency -->

Variables that fibers share, of which several are read and written as if in one
step (`Stm`). Where a mutex guards what the program says it does, and two of
them have to be taken in one order everywhere, a transaction names nothing but
the variables that it uses, and two put one after the other in one function are
one transaction again. It can wait for what it has read to change (`retry`), and
take the first of two ways that can go on (`orElse`).

A transaction runs without a lock and may find that another has changed what it
read, and is then done again: its function is to read and write variables and
do nothing else. Its writes are kept under one lock for all transactions, for as
long as it takes to store them.

An interrupt of `Fiber.interrupt` ends a wait of `retry` and comes at no other
moment. The fiber that catches the user's interrupt (`Runtime.catchInterrupt`)
may have one at any call: none or all of a transaction's writes are kept then,
all of them where it comes just after.

What they cost, in machine instructions on x86-64 with the code that `runevm`
compiles, on one worker, everything included:

                                                                                   instructions
    one variable read                                                                       392
    two variables read and written, no other transaction in the way                       1,351
    a value through a variable that is empty or full, each side waiting by retry          4,279

GHC's transactions take from 1,894 to 2,007 for the second row. Every write
allocates, and a transaction looks for a variable among those that it has
written one by one, so one that writes hundreds is slow; and all that wait for a
variable are woken by a write of it, to look again. Values that go from fiber to
fiber are better sent on a channel or put in a `Buffer` (`concurrent/channel`).
