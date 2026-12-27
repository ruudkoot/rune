# Tasks

<!-- Area: Concurrency -->

Work done in fibers of its own: fork and join, and loops divided into tasks
(`Task`), and a value that is there later, for whoever waits for it (`Promise`).

`Task.par (f, g)` does two functions, the second in a fiber of its own, and
gives both their values. It keeps what it begins inside itself: it returns, or
raises an exception, once both are over (below). `Task.parFor` and
`Task.parReduce` divide a range of integers with it. `Task.fork` and `Task.join`
are the two parts of it, for a task that somebody else joins, or nobody.

A `Promise` is written once, by whoever has the value, and read by any number.

When one half of `Task.par (f, g)` raises an exception, the other is not stopped:
an exception of `f` arrives once `g` is over, and never where `g` never ends. In
each case:

                                    Task.par                      g
    both return                     gives both values             is over
    f raises, g returns             raises what f raised,         runs to its end
                                    once g is over
    f returns, g raises             raises what g raised,         is over
                                    once f is over
    both raise                      raises what f raised,         runs to its end
                                    once g is over; what g
                                    raised is lost
    an interrupt ends f, or comes   raises SML90.Interrupt,       is interrupted as well,
    while par waits for g           once g is over, whatever      and ends where it next
                                    the two raised                waits
    a second interrupt, while par   raises SML90.Interrupt        may run on
    waits for that                  at once
    both are done in the caller,    raises what f raised          is not begun
    and f raises

Both are done in the caller past `Task.limit`, and in a program that runs one
fiber alone. `Task.parFor` and `Task.parReduce` do with their pieces as `par` with
its halves. A scope (`Scope`, of `concurrent/scope`) is for work whose rest is to
be given up as soon as one part fails: it cancels what is left.

What they cost, in machine instructions on x86-64 with the code that `runevm`
compiles, on one worker, beside fork and join written in C in the runtime; the
second column is of a C that switches fibers as cheaply as compiled code does,
which was not measured but worked out:

                                                  instructions   over C   over that C
    Task.fork and Task.join                              1,984     1.02           1.2
    Task.par                                             2,357     1.21           1.4
    Promise.async and Promise.await                      2,588
    Task.par past the limit, both in the caller            204

A call of a small function is about 26 of them, so a task has to be worth a
thousand calls for its fiber to cost a tenth of it.
