# The runtime

`runevm` is the program a compiled Rune program runs on: it loads a `.rbc`
file, checks it, and runs it, a function interpreted at first and compiled to
machine code once it has run often (`runtime/`, in C). A native executable of
`rune --native` has the same runtime in it; `runevm-stack` runs the stack
bytecode on what of it needs neither a compiler nor fibers. This page is about
what a running program can count on -- how a value is laid out, when the
collector moves it, how much memory and how many objects a program may have,
how it does several things at once, what makes a run reproducible, and where
the platform shows through.

| To read about | Go to |
|---|---|
| values and what they cost | [Values and objects](#values-and-objects), [Numbers](#numbers), [IntInf arithmetic](#intinf-arithmetic) |
| memory: when it is collected, how to watch that and what C may hold of it | [The heap](#the-heap), [The garbage collector](#the-garbage-collector) |
| calls and exceptions, how a run ends, what a program may have | [Stacks, calls and exceptions](#stacks-calls-and-exceptions), [What a program may have](#what-a-program-may-have), [Limits a program catches](#limits-a-program-catches) |
| several things at once | [Fibers, workers and waiting](#fibers-workers-and-waiting) first, which is one screen and says what of the rest to read |
| Ctrl-C | [Interrupts](#interrupts) |
| files, sockets, processes, terminals, the machine | [The system layer](#the-system-layer), [The files](#the-files), [The terminal](#the-terminal), [Owned pseudo-terminals](#owned-pseudo-terminals), [The machine](#the-machine) |
| the same run again, and what a program can ask of its own | [The same run twice](#the-same-run-twice), [Asking from inside](#asking-from-inside), [The debugger](#the-debugger) |
| how a program is loaded, and grows; native code | [Loading a program](#loading-a-program), [Native code made ahead of time](#native-code-made-ahead-of-time) |
| what a change to the runtime itself has to know | [The process's state](#the-processs-state), [Operations that wait](#operations-that-wait), [The scheduler's queues](#the-schedulers-queues) |

Three words stand everywhere below. A *fiber* is a thread of the program's: it
has a stack of its own, and a program that spawns none has one. A *worker* is a
thread of the system's that runs fibers; there is one, unless `runevm
--workers=N` says otherwise. A *poll* is where code that runs looks whether
anything is asked of it: at a call and at a jump back, the end of a loop's
body. A section that says nothing of fibers or workers is about a program of one
fiber, and what several change is said under those heads.

Two neighbouring pages: [bytecode.md](bytecode.md) is the file format, the
instruction set, the primitives and the command line;
[architecture.md](architecture.md) is which file of `runtime/` does what.
[building.md](building.md) covers building the VM, including for Windows.

## Values and objects

A `Value` is one 64-bit word, on every machine. Its low bit says what it
is: set, the word is an *immediate*; clear, it is a pointer to an object in
the heap. That is so whatever the machine's pointer width, which is why
`Int`, `Word`, `Real` and the positions of files are the same on a 32-bit
VM as on a 64-bit one.

These are immediates, and cost nothing to make:

* `unit`, an `int`, a `word`, a `char` and a constructor with no argument
  (`nil`, `true`, `NONE`, and every other nullary one, which is its tag as
  a number): the number *n* as the word 2*n* + 1. That leaves 63 bits, which
  is the width of `int` and `word` ([Numbers](#numbers)).
* a `real` whose exponent is in the middle half of a double's, a number
  from 2^-511 up to 2^513: its bits with 2^61 added, rotated left by two,
  which sets the low bit for exactly those.

Which of them an immediate is, the word does not say and the program's
types do: an `int` and a `char` of the same number are the same word.

What does not fit a word is a *box*, an object of 16 bytes that holds 8
raw bytes: a real outside that range -- zero, the subnormals, the
infinities and NaN among them -- and an `Int64.int` or a `Word64.word`
that needs its 64th bit. The VM keeps one box each of `+0.0`, `-0.0`, the
two infinities and the quiet NaN from its start, so the ones a program
meets everywhere are never allocated.

Everything else is an object in the heap: an 8-byte header -- kind, a
constructor tag and a length -- and a payload of 8-byte fields, or of
bytes rounded up to a multiple of 8, at least 8. The kind is the header's
first byte, whose high four bits are zero in every object, and the second is
the collector's (*What is in place for the collector*). The smallest object is
therefore 16 bytes, and a tuple of *n* fields is 8 + 8*n* bytes. The kinds
are a tuple (also a record and a vector), a constructor with an argument,
a closure, a string, a `ref`, an array, an exception, an exception
constructor, a suspension of a lazy language and what it becomes once it is
evaluated, which is the kind of a fiber's name too (*Fibers*), the two boxes,
and two arrays whose elements are not values:
an array of bytes (`Word8Array`, `CharArray`: a byte an element, where an
array of values takes eight) and an array of reals (`RealArray`,
`RealVector`: the doubles themselves, read and written without the word a
real has elsewhere). Both are laid out as C has them, and the collector
copies them without looking inside.

A constructor whose argument is a tuple is one object of the tuple's
fields, its tag in the header (`CONN`; `lib/compiler/backend/rep.sml`); one of any
other argument is an object of one field around it, 16 bytes. So a list
cell, `::` of head and tail, is one object of 24 bytes. `runevm --stats`
and `--count` report what a program really allocates; `--count` leaves
the boxes out, so that its bytes and objects are the program's own and
the same on every engine, and `--stats` gives them a line of their own.

Two switches of the build, for measurements and not for use
([plans/heap-layout.md](plans/heap-layout.md), D2 and D3): `-DRUNE_INT64`
makes a VM whose `int` and `word` keep 64 bits, with a box past 63, for
bytecode compiled with `rune --int-bits=64`; `-DRUNE_REAL_BOXED` one that
boxes every real.

An exception constructor is an object, and its identity is its address: that
is what makes two exceptions declared by the same code in two calls different
values, and it survives a collection and a `fork` ([The system
layer](#the-system-layer)).

## Numbers

`Int` and `Word` are 63 bits on every VM, whatever the pointer width -- a
word of the VM less the bit that tells a number from a pointer -- and `Int`
arithmetic raises `Overflow` where `Word` wraps. `Int64` (which is also
`FixedInt`) and `Word64` (which is also `LargeWord`) are 64 bits on every
VM: a number of theirs is an immediate where it fits 63 bits and a box
where it does not, and tier 2 of the JIT keeps the 64 bits in a register.
`Real` is an IEEE double.

`IEEEReal.setRoundingMode` sets the hardware's rounding mode, and a child
made by `fork` inherits it, emulated `fork` included. Reading a numeral
rounds in that mode on every C library, because the VM does that rounding
itself: not every `strtod` obeys the mode.

Where a result may differ between two VMs of the same program, it is the
last bit of a transcendental function or of a conversion, and only on the
32-bit Windows VM:

* it is built with `-msse2 -mfpmath=sse`, so the arithmetic is SSE2 as on
  x86-64, but a `double` still comes back from a function in an x87 register,
  which can turn a signalling NaN into a quiet one;
* the 32-bit maths library is not the 64-bit one, and the two can differ in
  the last bit of `ln`, `exp` and their like.

The Basis Library suite records such a difference as a `WIDTH` line of
`tests/basis/deviations.txt` with its reason, rather than chasing it.

## IntInf arithmetic

`--intinf=auto|gmp|sml` selects arithmetic in the current VM. The default
`auto` uses a supported GMP build when present, otherwise the independent
implementation. An explicit unavailable `gmp` request fails at startup.
`RUNEVM_INTINF` supplies a default for wrappers; the command-line option wins.
The stack VM and native output use the independent implementation. The same
register bytecode works in both builds; images contain canonical Rune values,
never GMP pointers.

An `IntInf.int` is an immediate where its number fits 63 bits, and otherwise
a pair of its sign and its canonical magnitude (haskell98 M31). Its
arithmetic and comparisons are primitives, `intinf_add` and the rest
([bytecode.md](bytecode.md), *Primitives*): two immediates are worked on in
line, and anything else by `runtime/intinf.c`, whose independent
implementation is its own arithmetic in 32-bit digits, and which multiplies
and divides a large operand with GMP where it is selected. The other
operations of `IntInf` -- the bit operations, shifts, powers, text -- are
SML over a number's sign and magnitude, with GMP's primitives below where it
is selected.

`--intinf-max-bits N` sets the finite magnitude budget (default 134217728;
range 64 through 1073741822). This is an operational limit, not a mathematical
precision bound. An operation that would make a number past it -- `+`, `*`,
`pow`, `<<`, `fromString` and the rest -- raises `Size` before it makes
anything, as does one that computes with a number past it (one an image saved
under a larger budget brings back); a comparison reads a number's form alone,
so the budget does not stop it. The optimiser takes the budget to be the same
for as long as the program runs: from `-O1` on, an operation done before an
image was saved may stand for the same one on the same numbers after it, so
that a program restored under a smaller budget goes on with that result where
`-O0` works it out again and raises `Size`. The check comes before GMP is asked for a
product, a shift or a power, and otherwise on the digits worked out in C
memory before the heap is touched (`runtime/intinf.c`;
`docs/plans/lifting-limits.md`, D9). The minimum keeps machine integers within the budget; the
upper bound keeps binary formatting (including its sign) within a Rune
string and geometric scanner scratch growth below Array.maxLen.
Very low limits can reject Basis initialization itself: Word64 constructs
2^64, which needs 65 magnitude bits. `--intinf-gmp-memory N` separately caps
tracked live GMP allocations (default 268435456 bytes). Neither option is a
total-process memory guarantee: Rune's managed heap, GMP's stack temporaries,
allocator metadata, and system overhead are separate. Both limits remain
finite, and restoration preserves the stricter saved/invocation value.

SML handles parsing, exception rules and dispatch for the operations that
are SML; the primitives of `IntInf.int` normalize, raise `Div` and dispatch
in C. The C bindings use documented `mpz` import/export with one-byte words in
little-endian order (32-bit native words, least significant first, for the
digits of `IntInf.int`'s primitives), floor division for `div`/`mod`, and
truncation for `quot`/`rem`. Zero divisors are rejected before entering GMP. Each returning
primitive clears all its GMP objects, a refusal with `Size` included; allocation hooks enforce
`--intinf-gmp-memory` and terminate through the runtime-limit path (status 2) on its exhaustion
or an allocation failure, since a hook cannot unwind GMP. They never return NULL or unwind through `longjmp`. The hooks are
the process's, installed once, before any arithmetic object and before a
second thread runs a VM (`vm_intinf_prepare`); GMP hands them no argument of
the caller's, so the VM they charge is a variable each thread has of its own
(*The process's state*), and VMs on several threads compute at once.
Embedding with other users of GMP needs a protocol of who owns its
allocator.

Decimal conversion uses the selected arithmetic backend too: GMP supplies
unsigned decimal digits and SML supplies the sign. The independent SML
formatter reuses a private quotient array. Formatting large values checks
the magnitude budget, including after an image is restored with a stricter
limit, with `Size`; GMP conversion buffers count against the tracked allocation limit.

`--intinf-stats` reports selection, limits, GMP calls (including decimal conversion), cumulative requested
bytes, peak live requested bytes, and live bytes at exit. `--version` reports
both header and linked-library versions plus target and build provenance.
The same packed encoding is used on 32-bit, 64-bit, little-endian and big-endian
VMs. Each GMP-enabled ABI uses its own checked header and library; deployment
and relinking records are described in [building.md](building.md#gmp-dependency).
An image carries both arithmetic limits and the fork policy. Emulated
fork inherits the requested mode and reporting flag; it does not reapply an
inherited environment default. A saved world's backend selection comes from
the restoring VM. Availability and native arithmetic objects are not
serialized. GMP counters restart when an image is read. Native programs accept
the same policy options through `RUNEVM_OPTIONS` (an explicit `gmp` request fails there).

## The heap

Everything a program allocates is in one heap: tuples, constructors,
closures, strings, refs, arrays, exceptions, and the boxes of the numbers
that have no immediate (*Values and objects*). It is made of chunks of 2
MiB, each aligned to its size, with the objects side by side after the
chunk's header and tables (the barrier's cards, below); a large object of
more than half a chunk has a huge chunk of its own, as large as it needs, so
that the rest of a chunk is not left unused (`runtime/gc/`).

An object's header stays within the first 2 MiB of its mapping, so masking
its address finds the chunk header. A huge chunk keeps nothing in front of
its object that grows with it, so that this holds at any size: a page of 4
KiB holds its header, and its object follows; after the object come its
cards and dirty bytes, at offsets the chunk's header holds, which the
barrier reads in C and in compiled code alike -- for an array, a vector or a
record alone: a string, a byte array or a real array has no tables, since
no store into it is a pointer.

An object's header holds its length in 32 bits. A length of 2^32 - 1 or more
-- only ever a huge chunk's one object -- takes the escape: the header holds
0xFFFFFFFF, a bound below the length, which is all a check of an index needs,
and the length itself is in the huge chunk's header (`runtime/value.h`,
`LEN_ESCAPE`, `obj_length`; the lifting-limits roadmap's D3 B). What uses a
length as a size reads the escape: the primitives, the collector where a huge
chunk's object can be met, structural equality, the inline lengths of the JIT
and of native code, which go to the primitive at 0xFFFFFFFF, and the JIT's inline
string equality, which leaves lengths of 2^31 or more to C (one test of the
sign, the empty strings' test as it was). `bin/runevm-escape`
and `bin/runevm-stack-escape` take the escape at 2^21 instead, and run
`tests/lang` on every engine and collector (`make test-heap`), so that it is
tested at 2 MiB.

It has three spaces:

* **The nursery,** 4 to 8 MiB as the heap's room allows, where every
  object but a large one is made.
  Allocation is a bump of a pointer in it, in the VM's C and in line in
  compiled code. It is one range of addresses, so that whether an object is
  young is one compare in every engine, and it is a pool of pieces: a worker
  bumps in one, and draws another where that is full, so that a collection
  is due where no piece is left and not where one worker's is full
  (`runtime/gc/nursery.c`). One worker's nursery is one piece.
* **The old space,** the chunks that what survives the nursery is copied
  into, laid out by the collector a run chooses (*The garbage collector*).
* **The large-object space,** where an object of 8 KiB or more is made,
  in pages of 4 KiB of its chunks, and stays where it is.

Nothing is ever freed one object at a time. The heap's *size* is how many bytes
of objects the three may hold together before a full collection; `--stats`
calls it the semispace's, which it was while the heap was two. The fibers'
stacks with their frames and handlers, and the program's code, are not in the
heap.

* The heap's first size is 4 MiB, and `runevm --heap-size N` sets it (at
  least 4096 bytes).
* `runevm --nursery N` sets the nursery's first size and its least, for each
  worker (at least 4096 bytes, 4 MiB by default: with the heap's room for it and
  the full collections below, at tier 2 MLton's benchmarks ran in 0.969
  of the instructions of 1 MiB, the default before, none of them more
  than 1% slower, nofib's in 0.869, and the compiler compiling itself in
  1.012, a full collection more where the heap's growth fell otherwise;
  the ir-and-optimization roadmap's M10, D40 B), and `--nursery-max
  N` its most (8 MiB by default): after every full collection the nursery is half of the
  room the heap has left, within the two, so that a program whose
  short-lived data is large has a nursery large enough not to promote it
  (`--nursery-max 0` keeps it at its first size, as `--gc low-pause` does
  with one worker unless `--nursery-max` is given, at 1 MiB unless
  `--nursery` is: a
  minor collection's pause is in proportion to the nursery). Its size follows the
  heap's, so the same run makes the same nurseries. A nursery smaller than
  32 KiB takes objects of a quarter of its size and more to the
  large-object space. `--nursery 0`
  makes none: every object is made in the old space's last chunk, the next
  chunk is taken where it is full, and every collection is a full one, which
  copies all that is live: below, *the copier*. `--gc` chooses the collector
  (*The garbage collector*).
* After a full collection the heap grows until the live data and the
  request are at most half of it. `runevm --heap-fill P` makes that *P*
  percent instead (1 to 100): a quarter makes about half the collections
  for twice the memory. The throughput collector's heap, and the low-pause
  collector's of a program of several workers, also holds, beside them,
  twice the nursery's least: room for the nursery, which its size
  counts, and as much again for what the nursery promotes before the next
  full collection. Without it, a heap twice the live data had no room for
  the 4 MiB nursery while that was small, and every nursery filled was a
  full collection: MLton's model-elimination at tier 2 made 9,316 full
  collections and 513 minor ones, in 1.45 times the instructions of the
  1 MiB nursery before (the ir-and-optimization roadmap's M10). The two
  collectors, which collect the old space
  where it lies, grow it to that size by steps of 1 MiB; the copier
  (`--old-space copy`, `--nursery 0`), which copies the heap into a new
  one, grows it by doubling. A heap stops growing at three quarters of
  what a `size_t` counts, and where the system will give no more chunks a
  run ends with `runevm: out of memory`.
* A stack is not in the heap, but a full collection takes it all
  (*The roots*): a run a million frames deep pays for its frames' roots at
  every full collection, however little its heap holds, and the throughput
  collector counts them where it chooses between a full collection and a
  minor one (*The garbage collector*). `runevm
  --heap-stack M` counts the stack as live data beside the heap's where the
  heap's size is worked out (not where `--heap-limit` is held to): `roots`,
  the slots the last full collection took as roots, a word each; `all`,
  every slot of the stack; `off`, nothing, the default. Every collector
  sizes so -- the two, the copier, and the low-pause collector at the end
  of its cycle -- and a native program takes it from `RUNEVM_OPTIONS`. A
  deep stack then makes fewer full collections in a larger heap: a
  recursion 10^6 deep at whose bottom two lists of 24 MB at a time are
  live, forty made in all, makes 14 full collections in a heap of 139 MB,
  12 in 158 MB with `roots`, and 5 in 277 MB with `all`. It is a run's
  setting, which an image does not keep.
* It never shrinks. With the copier the memory a run takes moves in
  doubling steps: the compiler compiling itself keeps 42 MB at most and
  runs in a heap of 134 MB, from the 64 MiB `bin/rune` starts it with
  (`RUNE_HEAP` in the Makefile; from the default 4 MiB it makes 18
  collections and copies 383 MB; both with `--nursery 0`).
* A chunk a full collection leaves empty goes to a pool, which the next
  chunk is taken from first, so that its pages are not made again: as
  many chunks as the heap's size takes for the copier, which copies what
  is live into chunks of its own (so that the process holds up to twice
  the heap's size `--stats` prints, as it held two semispaces), and four
  for the two collectors, which hold the old space once; the rest goes
  back to the system, as does a large object's mapping when it dies.
* The chunks of 2 MiB and the nursery lie in ranges of addresses that the
  heap reserves, the first of 1 GiB and each after it twice the one before:
  a reservation is no memory, and a chunk is committed as it is taken and
  decommitted as it goes back, its address staying the heap's
  (`runtime/gc/nursery.c`, `sys_range_reserve`). A nursery has a place it
  can grow in to its most, and one made smaller gives back what it had
  beyond 8 MiB more than it needs. Where the system gives no range -- an
  address space of 32 bits, a limit on it -- each chunk is a mapping of its
  own, as a large object's huge chunk always is. `runevm --huge-pages` asks
  Linux for its huge pages wherever the heap's memory is taken
  (`madvise`), which an allocating program may gain by and which takes 2 MiB
  at a page's first touch; without it the system's own setting stands, and
  elsewhere it is without effect.
* `runevm --heap-limit N` caps the heap's size (at least 4096 bytes; no cap
  by default). At the cap the heap may be fuller than `--heap-fill` asks.
  What is live and one more object a primitive asks for not fitting -- an
  array, a string, a vector, the bytes a read got -- raises `Size` from that
  primitive (*What a program may have*); what is live and one more of the
  objects no primitive asks for -- a tuple, a list's cell, a closure, the
  pieces an operation makes as it goes -- not fitting ends the run with
  `runevm: heap limit exceeded`, a trace and status 2.

## The garbage collector

The collector is generational, one for every engine (`runtime/gc/`), and
a run chooses between two (`runevm --gc G`;
[plans/garbage-collector-v2.md](plans/garbage-collector-v2.md), D3):

* **`--gc throughput`, the default,** for the least memory and time: its
  full collections stop the program while they mark the whole old space.
  Its old space is mark-region (`immix.c`).
* **`--gc low-pause`,** for short pauses: its old space is segregated fits
  (`segfit.c`), whose objects never move once old, and it marks it
  incrementally, a slice at a time between the program's allocations
  (below), so that no pause marks the whole of it.

Which to choose: the throughput collector for a program whose answer
matters more than its latency -- a compiler, a batch job, a test -- and
the low-pause collector for one that must answer while it works -- an
editor, a server, anything with a person or a deadline at the other end.
Over the evaluation set, against the copier of `--nursery 0`, the
throughput collector takes the same time (1.00) in 0.57 of the memory,
and the low-pause collector 6% more time (1.07) in 0.54 of it; the
throughput collector's full collection is a pause in proportion to the
objects live (42 ms on the compiler compiling itself, 140-170 ms at 0.9 GB
of messages of a kilobyte, two to three seconds at Rune compiling MLton's
gigabytes), the low-pause collector's longest a few
milliseconds up to a gigabyte (3 ms on the compiler compiling itself, 1-5
ms at 100 MB and 0.9 GB, more where the heap is still growing and its
pages are new) and about 20 ms in a heap of 5 GB, where the end of a cycle
sorts every block. Where a program allocates much that lives a little while, both cost
more than the copier: up to twice its time on the evaluation set
([plans/garbage-collector-v2.md](plans/garbage-collector-v2.md), *M5 to
M7*).

Both have the same nursery, barrier and large-object space, and:

* **A minor collection,** when the nursery is full, copies what of it is
  reached into the old space, and empties it (`minor.c`). Promotion is at
  the first survival: an object a minor collection reaches is old from then
  on.
* **A full collection,** when what the heap holds would pass its size,
  marks what is live from the roots, promoting what of the nursery is
  reached, and frees the rest: the old space's lines or cells that hold
  nothing marked, and the large objects it did not reach (`mark.c`,
  `los.c`). The throughput collector also moves the objects of its
  sparsest blocks into free ones, as many as the nursery holds (below).
  It makes one in place of a minor collection too, where that costs less
  (below).

**A full collection in place of a minor one.** The throughput collector
collects a full nursery by a full collection while the last minor one
promoted more bytes than the last full one left live and took of the
stack, a word for each of its roots (`heap.c`, `full_cheaper`). A lazy
program's thunks, promoted and then updated, make a minor collection
promote what of the nursery they point to, dead or not: nofib's
imaginary_exp3_8 at tier 2 promoted 1.6 MB a minor collection where a full
one left 88 KB live, in 2.1 times the instructions of full collections
alone. A byte promoted and a byte marked cost the same (about 8
instructions, in cells of 24 bytes). A full collection also takes every
root of the stack, at what 2 bytes marked cost where it is an int and 11
where it is a pointer; a minor one takes only those above the watermark
(*The roots*). So a program that passes cells through a short queue at the
bottom of a recursion 10^6 deep, which leaves 57 KB live and promotes
263 KB a minor collection, is collected by minor ones: by full ones it
took 2.5 times the instructions.

Of several workers (*A minor collection by several*, *A full collection by
several*) the bytes do not say it all: a full collection also clears marks and
looks at every block, however little it marks, and every worker stops for it.
So there it is chosen only where it is the cheaper by more than 131,072 bytes.
The figure was tried and not derived: over ten programs at 2, 4 and 8 workers
it took 4 to 12% off the time that they were stopped. Never to choose one, or
to count three quarters of what was promoted, came within some 3% of that: that
a margin helps is certain, and which is the best one is not.

What a minor collection would promote now is not known without making one,
so the choice is not kept for ever: once the full collections chosen since
the last minor one have cost as much as marking eight nurseries of live
data, a minor one is tried again. A program that made a list of 3.6 MB,
kept 2.9 MB of it and then made only garbage marked the list at every
nursery before this, in 2.7 times the instructions it takes now (the
ir-and-optimization roadmap's M10).

The low-pause collector makes a full collection only where it must. Where
the old space has filled half of the room the last collection left, a
minor collection begins a *cycle* of incremental marking (`cycle.c`): it
marks what the roots -- the whole stack, the globals and the rest --
reach at that moment, and from then on, every 128 KiB the program
allocates, a *slice*, a pause of its own, marks a little more, as many
bytes as keep the marking ahead of what promotion fills of the heap's
room (more often, where a slice cannot do its bytes in the work it is
allowed). What was reachable when the cycle began is reached: while it
marks, a store into an old object first marks the value it overwrites
(the barrier, below), and what is promoted or made as a large object is
marked where it is placed. When nothing is left to mark, a minor
collection ends the cycle: what was not marked is free, the blocks are
sorted by what they hold, and the chunks left empty go back to the system
a few at each pause after. Where the heap reaches its size before a cycle
ends, the collection that comes ends it at once, and is a full one only
where that leaves too little room; `Runtime.collect ()` ends a cycle and
then makes a full collection. Slices fall where the bytes allocated put
them, so the same run makes the same slices.

A program of several workers has that cycle too, begun and ended in stops as
one worker's is in minor collections, and marked between them by the workers
themselves, beside the fibers that run ([A cycle among
several](#a-cycle-among-several)). There are no slices then. A cycle begins
there where the old space has filled half of the room beside the nursery, which
is as large as under the other collector. A full collection, where one has to be
made, the workers make together while the program stands still
([Workers](#workers)), as they make the minor ones.

Each chunk of the old space has a bit for every 8 bytes
(`mark.c`), set
where an object is placed -- promoted, or read from an image -- so that the
bits are at once the objects' starts, what a walk of the space visits, and
a full collection's marks: it clears them, sets them again for every object
it reaches from the roots, promoting the young ones as it goes. Promotion
places into the holes that a full collection left. A card of the space is scanned from
its bits; an image is written and read over them. `runevm --old-space
mark` makes an old space of the frame alone: its placement bumps through a
chunk and takes a chunk again only when nothing in it was reached, so that
it reuses little; it is there to test the frame.

`--old-space immix|segfit|mark|copy` chooses the old space beneath
`--gc`, to test one: `--old-space immix` is a mark-region old space of blocks of
32 KiB and lines of 64 bytes, whose free lines promotion fills, an object
of more than a line that its hole does not take going to an overflow
block; a full collection marks the lines its objects cover and evacuates,
into free blocks, the blocks with the most free lines, as many as hold
live data up to the nursery's size (`immix.c`). `--old-space segfit` is a
segregated old space of blocks of 32 KiB, each of the cells of one size
class -- the multiples of 8 bytes to 128, then each an eighth larger -- a
cell free where its bit is clear, found by promotion as it walks a block;
a full collection gives an empty block back to any class (`segfit.c`).

`--old-space compact` is a mark-compact old space (`compact.c`), measured
beside the two collectors: promotion bumps at its end, and every full
collection, after marking, slides what is live down in the chunks' order,
every pointer made the new place of its object from a table of the places
of the first object in every 128 bytes, and gives back the chunks left
empty. The same slide is the two collectors' compaction at the limit:
where `--heap-limit` is set and the old space's chunks pass it, a full
collection compacts the old space, the throughput collector's lines and
blocks made again after it, and the low-pause collector's objects left in
blocks of no class, which empty as their objects die (`runevm --gc-compact`
compacts at every full collection, to test it). `--old-space copy` is the
copier's old space, which a full collection copies, as M3's did; with
`--nursery 0` the old space is the copier's, whatever `--gc` or
`--old-space` says, which is what the census VM runs.

What it is and is not:

* **Precise.** Every slot of the stack and every field of an object is a
  word whose low bit tells an immediate from a pointer, so nothing is ever
  taken for a pointer that is not one, and nothing is scanned
  conservatively.
* **Stop-the-world, in pieces.** The program does not run during a
  collection; where it has several workers those that stand still for one help
  to make it ([A minor collection by several](#a-minor-collection-by-several)).
  A minor collection copies
  what of the nursery is live; the throughput collector's full collection
  marks all that is live, the data that has been live since the program
  started with it, in one pause; the low-pause collector's marking is cut
  into slices, so that its pauses are a minor collection, a slice, and a
  cycle's beginning (the stack) and end, each of them short (of several workers
  [A cycle among several](#a-cycle-among-several) says how it is). The compiler
  compiling itself from the 64 MiB `bin/rune` gives it allocates 887 MB:
  the throughput collector makes 318 minor and 4 full collections, its
  longest pause a full collection's 42 ms and 99 in 100 under 25 ms; the
  low-pause collector 849 minor collections and 5 cycles of marking in
  1,972 slices, its longest pause 3 ms and 99 in 100 under 1.4 ms; with
  `--nursery 0`, 10 collections, which copy 306 MB in 0.4 s and the
  longest of which is 57-67 ms
  ([plans/garbage-collector-v2.md](plans/garbage-collector-v2.md), *M5 to
  M7*, has these and the rest of the evaluation set). A program whose
  short-lived data lives past a minor collection and dies soon after
  promotes most of it: such programs run slower than with `--nursery 0`,
  up to twice as slow.
* **Moving.** A minor collection moves what it promotes, the throughput
  collector's full collection the objects of the blocks it evacuates, and
  the copier's every object but a large one; the low-pause collector's
  cycles and full collections move nothing. Nothing of that is visible to an SML
  program: equality on `ref` and `array` is the identity the collector
  maintains, not the address of the moment.
* **Only at an allocation.** A collection happens when an allocation does
  not fit, when the program asks (`Runtime.collect ()`), at a spawn where the
  fibers' stacks have come to hold much ([Fibers](#fibers)), and before every
  *N*th allocation under `--gc-stress N`; the low-pause collector's slices
  at the allocation that passes the next 128 KiB of the nursery while a
  cycle marks. No timer begins one, so a program of one worker that does not
  allocate is never collected, and of several workers what one allocates may
  stop the others, at their next poll ([The stop](#the-stop)). The same program
  on the same input with the same options collects at the same allocations in
  every run, as long as its fibers take the same turns (*The same run twice*).
* **A barrier on every store into an object that exists** -- `:=`,
  `Array.update` and their like, and the closing of a recursive closure
  (`SETENV`) -- in C and in compiled code. Where the value is a pointer
  into the nursery and the object is not in it, the barrier marks the card
  the field is in, 512 bytes of the object's chunk, and the card's block of
  32 KiB, in the chunk's tables, and a byte of the chunk's header that says
  some card is marked; a minor collection passes over a chunk where that
  byte is clear, whatever its size, takes the fields of the marked cards as
  roots and clears them, visiting the blocks marked alone, and finds the
  objects of a card by a crossing map of each old chunk.
  While the low-pause collector's cycle marks, the barrier marks the value
  the store overwrites, where the object is old, before the store (the
  snapshot's barrier, D7): C tests a flag of the VM, and compiled code the
  same flag before its store, taking the store to C while it is set. A
  large object is filled without the barrier, so one made since the last
  minor collection is a root of the next one whole -- but an array that
  `Array.array` fills with a value that is not young holds no young
  pointer, and is not.
* **No finalisers, no weak references, no pinning.** An object cannot ask to
  be told when it dies or to stay where it is; a file is closed by the
  program or when the process ends, not by the collector.

### The roots

The roots are the value stack of the fiber that runs (of the others [Fibers](#fibers)
says when theirs are taken), the globals, the constants of the program,
the closure of each frame, the built-in exceptions, those that an interrupt or
a limit is to raise, the values that C holds by a handle (*What C can hold*),
the register VM's return area (`VM.rets`, a worker's; [bytecode.md](bytecode.md), *Calls*) and the
VM's boxes of zero, the infinities and NaN (`runtime/gc/gc.h` lists them
once, for the collector and for an image whose heap moved). From those the
whole live graph is copied, so anything unreachable disappears without
being visited. A minor collection's roots are those, the fields of the
cards the barrier marked and the large objects made since the last one,
and of the stack only what is above its watermark: the lowest frame that
has run since the last minor collection, which every return and every
raise lowers to the frame it goes on in (`vm_frame_pop`; in `runevm`, a
return barrier at the watermark's frame, whose return alone goes below
it: docs/plans/native-frames.md, M5). The frames below
it have not run since that collection left nothing young in them, so a
deep recursion is not scanned again at every minor collection. A full
collection, and the start of the low-pause collector's cycle, take the whole
stack; on the register VM they decode again only the frames that ran since
the last collection, and for the frames below them take the slots that the
last walk -- a full collection's, or, once the run has made one, a minor
collection's -- found roots, which it keeps a bit a slot (the stack's
summary, `runtime/gc/copy.c`): those frames have not run, returned or been
returned into since, so their roots are the same slots. For a program with
suspensions a minor collection keeps each frame's function and place as
well, and the next full collection makes of those that are still there the
closures' bits and the tables of where they wait (*CAF tables* below), most
of a minor collection's frames being gone by then. So a deep recursion
is not decoded again at every full collection either, where each used to
walk every frame -- its header, its return word, its live registers -- which
in rhc's programs that consume a lazy list recursively, a million frames
deep, was 58-79% of a full collection's time and up to half of a run's (the
haskell98 roadmap, M25). `--gc-verify` decodes those frames again and checks
the summary against them. (`runevm-stack` keeps its frames in records and
takes every slot of its stack as a root: it has nothing to decode.)

Of the globals, a minor collection takes only those written since the last
one, and of the constants only those made since (`MINOR_ROOTS`): every
engine's `SETGLOBAL` stores 1 in the global's byte of `global_set`, which
`GLOBAL` holds non-zero to say the global is set, and the collection marks
2 each one it takes, whose value is old once it is over; a constant is never
written, so a mark of how many the last minor collection took is enough,
each constant being counted in as it is made. A program -- a session of the
REPL above all -- may have a hundred thousand globals and constants, and a
minor collection does not look at the values of those it took before: with
100,000 globals it takes 14 roots besides the stack where it took 100,230,
and costs a quarter of the time (incremental roadmap, M1 and M4). An image
read back marks every global that is set as written, so the first minor
collection after it takes them all.

On the register VM, at every tier, the stack is a root by what is live
where that is known. A register of a frame that waits for a call is a
root only if the frame needs it when the call returns; a dead one that
holds a pointer is not copied and is made unit. So a list whose last use
is before a call does not survive the collections the callee makes,
however long the callee runs. The liveness is the one the JIT keeps its
registers by (`runtime/register/live.c`), and of the registers past a
function's 64th, which the JIT leaves in the frame, one of their own
there, both worked out from a function's code the first time a
collection finds a frame of it waiting (native code made ahead of time
has its slots' with it); nothing is added to the bytecode, to an image,
or to the code that runs.

**CAF tables.** In a program with suspensions -- one some function of which
says `UPDATE` or `BLACKHOLE`: rhc's, and lazy ML's -- a full collection
takes a global only where code that may still run reads it, as GHC's
static reference tables have it (the haskell98 roadmap's D19;
`runtime/gc/caf.c`). A top-level lazy list that nothing reads once it is
walked, a CAF, is then let go where it would be kept for the whole run.
What each function's code reaches is worked out from the bytecode at the
first such collection: the globals its code reads and, through every
function it calls by name or makes a closure of, theirs, one table to a
strongly connected group of the call graph (about a millisecond for rhc's
programs). A collection takes the table of each frame from where it waits
(the running frame's whole, and that of a frame of native code, whose pc says
no more than the position it waits at), of each closure and suspension not yet
evaluated it marks, and of what the units loaded export; the frames' own
closures come last, so that one only the frames hold does not keep all its
function reaches; and it makes unit every global none of those reached. Of a
fiber that waits (*Fibers*, below) the stack is taken the same way where the
collection takes the stack, its top frame from where it waits too; of one
that another worker runs the top frame's table is taken whole, as that of the
fiber that runs here is, for a stop may find it past a call that it is about
to make (`tests/fibers/globals.sml`). The
full collection, the copier and the low-pause collector's cycle take them,
on both VMs and in native code. The cycle keeps the globals as they were
when it began, beside what they are, for its snapshot; and a suspension
not yet evaluated that goes under evaluation (`BLACKHOLE`) or is updated
(`UPDATE`) while it marks has its code's table taken then, as marking it
would have (`gc_barrier_code`, `runtime/vm.h`): its code goes on in a frame
the snapshot never saw, and the cycle's end would otherwise make unit a
global that code still reads. A program of SML has
no suspensions, builds no table and keeps its globals as roots, as before;
`runevm --caf-tables off` keeps them roots in any program, and
`--caf-tables on` takes the tables in any (a test of them). Minor
collections take the globals written since the last, as above. `--stats`
says what the tables did: the CAFs (globals that held a suspension), those
let go, and the globals let go in all.

### What is kept that the program no longer needs

Where the collector does not know what is live it keeps what is there,
which is always safe and sometimes more than a reader of the source
expects:

* **The frame that runs keeps every register.** What the function on top
  is doing when a collection comes is not known to the collector, so a
  value it has let go of is kept until its register is written again, or
  until the function calls another and waits. `Runtime.collect ()` is a
  primitive, done in the frame of the function that calls it: it does not
  drop what that function still has in a dead register (the one explained
  check of the Basis suite on the register VM,
  `Runtime.collect/drops-what-is-unreachable`). Where the frame runs in the
  JIT's code it is told: compiled code says which registers are live where
  it calls into C (`VM.top_live`), and the collector takes the frame as one
  that waits -- since docs/plans/performance.md's M6, which leaves a
  frame's registers as an earlier frame wrote them rather than filling them
  with unit, a register not written yet may hold what is long dead.
* **The frame that runs in the JIT's code keeps the registers past its
  function's 64th.** What compiled code tells is a word (`VM.top_live`).
  Few functions have more registers, but the top level of a program is one
  function and usually does (the compiler's has 1,081). A frame that waits
  keeps of all of them only what is live there (`Function.live_more`), and
  one of native code made ahead of time where it runs too. Until the
  ir-and-optimization roadmap's M18 every slot past the 64th was a root
  everywhere: the compiler, whose driver waits in a frame of 93 slots
  natively while the program's stages run, held 529 MB live at its most
  where it holds 454, and a temporary of the top level was kept until the
  program ended.
* **What a handler needs is kept at every call in its scope,** whether the
  callee raises or not. On the register VM it is kept there alone: a call
  outside every handler of its function keeps what its return needs, and one
  inside several what the innermost needs, with what the outer ones need as
  far as the innermost may raise again (`runtime/register/live.c`,
  `inner_handlers`; of code that `lib/native` made, `NativeAlloc.innermost`).
  Until the ir-and-optimization roadmap's M8 every call of a function kept
  what any handler of the function needed: at `-O2`, which inlines the basis
  library's functions with their handlers into their callers, a program that
  read a file in pieces held all it had read, by a register that a handler
  popped long before had used for another value; and the compiler as `-O2`
  compiles it held 468 MB live at its most where it holds 387, and ran 4% more
  instructions, marking them.
* **A global is a root for the whole run** in a program without
  suspensions (all of SML's but lazy ML's). What is bound at the top level
  and used by a function is a global, whether or not anything will use it
  again; a program with suspensions keeps one only while live code may
  read it (*CAF tables*, above).
* **The stack bytecode keeps every slot.** On `runevm-stack` every slot of
  the stack is a root. A slot there is reused by the next value of any kind, which
  drops some of what is dead by accident and none by design.
* **A value in an object is live while the object is.** A closure keeps
  what it captured and a record its fields, used again or not.

None of these changes what a program computes or what `--count` reports;
they change how much a collection copies, how large the heap grows, and
what `Runtime.stats` says is live.

### Watching it

* `runevm --stats` prints, at exit, the number of collections, the bytes
  allocated, the heap's size (`semispace`), the bytes in use (`live`: live data and the
  garbage since the last collection), the bytes every collection copied in
  all, the most a collection kept, the collector's processor time in
  microseconds and that of the longest single collection; with a nursery, its
  size, the minor and the full collections, the bytes promoted, and the large
  objects made, their bytes and the bytes of those still live; with CAF tables
  what those did; the cycles of the low-pause collector and their slices; the
  boxes the program made, which `--count` leaves out; and in a program of
  fibers what serves the operations that they wait for, and with several
  workers what those did ([What is counted, and the
  events](#what-is-counted-and-the-events)).
* `Runtime.stats ()` gives the collections -- the minor ones, those of the
  whole heap (full collections and the low-pause collector's cycles), and
  the bytes the minor ones promoted -- the bytes in use (boxes left out)
  and the heap's size to the program, counts all, and no
  time ([Asking from inside](#asking-from-inside)). The bytes in use are an
  upper bound of what is live, and right after `Runtime.collect ()` they
  are what the collector kept, with the list above.
* The processor time of the collector is measured around every collection,
  user and system apart, so a program can tell its own time from the
  collector's: `Timer.checkCPUTimes` gives both, `Timer.checkGCTime` the
  user part as the Basis says, and `--stats` the two together. It is the
  process's, so that of several workers it has what all of them spent on the
  collection, and may have some of what they ran just before it, for which the
  system had not accounted yet. How long the program stood still is another
  figure: `pause_ns` in the collector's log, and with several workers the
  line about the stops.
* `runevm --nursery-piece N` cuts the nursery into pieces of N bytes (at
  least 4096), which one worker then draws one after another: every piece
  but the last is left with a little room at its end, and the walks over the
  young objects, the count of the heap's bytes and the young test meet what
  several workers make of a nursery. An object of a quarter of a piece is a
  large one. The low-pause collector's nursery stays whole with one worker.
* `runevm --gc-stress N` collects before every *N*th allocation, a minor
  collection where there is a nursery, and among several workers each *N*th
  time that a worker goes into C ([In C](#in-c)); with `--gc-stress-cycles` too, under
  the low-pause collector, every such collection begins a cycle where none
  marks, and every slice marks a few hundred bytes, a slice coming every 64
  bytes allocated, or with several workers in every such collection, so that `make test-gc` and `make test-stress` run every
  store of the suites while a cycle marks; with `--gc-stress-full`, every
  such collection is a full one. Among several workers who is to stop the world
  for one sees those that waited for the end of the last stop inside first, or
  waits a millisecond for them: a thread is on its way from there for longer
  than the few allocations between two stops take, and would run nothing. Each leaves an error of its own in C's `errno`, as
  what a collection asks of the system may: an allocation puts back what was there,
  since a primitive that failed answers with an object first and is asked for its
  reason then. With `--nursery 0` every such
  allocation moves everything, which is how `make test-stress` (every 101st
  allocation: the interpreters with `--nursery 0`, the JIT with a nursery
  of 4 KiB) finds a primitive that keeps a heap pointer in a C variable
  across an allocation, and a register the liveness wrongly takes for dead.
* `runevm --gc-verify` checks the heap before and after every collection:
  that each of its spaces parses, object by object, to the bytes in use,
  that every header names a kind, that every pointer in an object, on the
  stack or among the other roots is to the start of an object in it, and
  that every field of an old object that holds a pointer into the nursery
  is in a card the barrier marked, and that no slot of the stack below its
  watermark holds one (and in `runevm` that the return barrier is at the
  watermark); a failure is a message naming the
  collection and status 2. It walks the whole heap each time, a minor
  collection's too, so a run takes the longer the smaller the nursery is
  beside the heap: most under `--gc low-pause`, whose nursery stays as it
  is. `make test-heap` runs the language's tests so,
  with a heap of 64 KiB and a nursery of 8 KiB. Under it, as in the
  sanitiser builds, a primitive of rhc's raw-address family that would
  read or write the heap's chunks, the value stack or the frames is a
  fatal error naming them ([raw addresses](ffi/addresses.md)).
* An image (`Runtime.save`) carries the heap as it lies, the garbage since
  the last collection with it; a `Runtime.collect ()` before it leaves that
  out.
* `runevm --gc-log FILE` writes a line about every collection into FILE
  (*The collector's log* below), and `RUNE_MEMSTAT=1` beside `--stats` adds
  a line to what it prints: `runevm: memstat: VmPeak N kB, VmHWM N kB, gc N
  ns, longest N ns` -- the most address space and the most resident memory
  the process had (on Windows its peak commit and peak working set), and
  the collector's time on the monotonic clock, in all and the longest
  collection.

Since a collection may move any object but a large one, C code inside the VM
reads its arguments from the value stack rather than holding them in variables;
the pattern is in [architecture.md](architecture.md).

### The collector's log

`runevm --gc-log FILE` (a native program's `RUNEVM_OPTIONS` too) writes a
line into FILE for every pass of the collector -- a minor collection is
one, and a full collection that grows the heap two, one into a space of
the same size and one into a larger -- and some lines at exit. The run is the same with it, `--count`
included (`gc-log/*` of `tests/runner/tools.sml`). The first line names the format
and the heap's settings (`# rune-gc-log 1 nursery=N heap=H fill=P limit=L`)
and the second the columns, by which a script reads them (`bin/rune-measure mmu`,
`bin/rune-measure gc-eval`; [testing.md](testing.md), *Measuring a collector*):

| Column | What |
|---|---|
| `seq` | the pass, from 1 |
| `kind` | `minor` or `full`; the low-pause collector's cycle's: `mark-begin` (its roots marked, in a minor collection's pause), `mark` (a slice), `mark-end` (its end, in a minor collection's) and `mark-all` (the end of one the heap's size reached first) |
| `vmgc` | the collection the pass is part of: two passes of one collection have the same |
| `bytes`, `objects`, `instrs` | what the program had allocated and executed when the pass began, as `--count` counts it: the same in every run with the same options |
| `boxes`, `box_bytes` | the representation's boxes so far (`--stats`) |
| `used_before` | the bytes in use when the pass began |
| `copied`, `copied_objs` | the bytes and the objects it copied (a pass of a cycle: that it marked) |
| `promoted` | a minor pass's copy, the bytes it moved out of the nursery; 0 for a full one |
| `slots`, `live_slots` | the slots of the value stack it looked at (a minor pass: above the watermark), and of them those that were roots (the others were dead registers of frames waiting for a call, and the words of frames' headers but their closures) |
| `frames` | the waiting frames whose live registers it asked for (a full pass: those that ran since the last collection; the stack's summary has the others, *The roots*) |
| `other_roots` | the globals, constants, frames' closures, built-in exceptions, boxed reals and handles it visited |
| `cards_dirty`, `cards_scanned`, `remembered` | a minor pass's: the cards it found marked, the cards of the blocks marked dirty, and the large objects made since the last that it scanned whole |
| `live_after`, `heap_size` | the bytes in use after it and the heap's size |
| `pause_ns`, `cpu_ns` | its time on the monotonic clock and on the thread's processor time |
| `rss_bytes` | the resident memory right after it (Linux and Windows; 0 elsewhere) |
| `t_ns` | when it began, on the monotonic clock from the log's opening |
| `cards_young`, `fields_scanned` | a minor pass's: the marked cards that held a pointer into the nursery, and the fields of old objects it looked at |

The columns of the remembered set are 0 for a full pass and without a
nursery.

Of several workers there is one log and a line for each pass still, which the
one that stopped the world writes. Its counts are those of all: what every
worker had allocated and executed, and what every collector copied, marked and
visited. `pause_ns` begins once all the others stand, and does not have the
time until they did (`--stats` and `--events` have it); `cpu_ns` is of the one
thread, and leaves out what the others did to help. The nursery of the first
line is that of all together. `slots`, `live_slots` and `frames` are of the
stacks of every fiber that the pass took, with one worker too.

At exit, `# end bytes B objects O
instrs I boxes X box_bytes Y collections C gc_ns T vmpeak_kb P vmhwm_kb W`
gives `--count`'s numbers, the passes and their time in all, and the
process's peaks of address space and resident memory, and `# wall_ns N` the
time from the log's opening to its closing. A program that ends by a fatal
error leaves the log without them. The child of a fork does not write to its
parent's log.

### What is in place for the collector

These hold for whatever touches the heap, in C and in compiled code, and are
tested, so that a change of the collector is a change to the collector and not
to all of that.

* **The header's second byte is the collector's** (`pad`,
  `runtime/value.h`): of an object that exists the program writes the kind
  and the `contag`, the collector `pad` and the forwarding of an object it
  has copied. Two of its bits are in use, for a closure that the frames
  alone hold so far in a full collection (`PAD_CAF_ONLY`) and for an
  indirection that a frame runs (`PAD_RUNNING`). Four are for a collector
  to come: two for an age or a colour, one for "in the remembered set", one
  for "not to be moved". They are zero in every object. `bin/runevm-gcbits`
  is a VM whose collector sets them on every object it copies and whose
  readers of the header's first four bytes at once leave them out, and
  `make test-heap` runs the language's tests on it: what a collector that
  uses them would turn on. An image does not hold them. The first byte is
  the kind, read whole, in C and in compiled code; its high four bits are
  zero and are kept for a count of an object's raw fields.
* **A store into an object that exists goes through one operation,**
  `obj_set_field` in C and `ms_set_field` (`ms_set_element` for an
  array's element) in compiled code (and native code's `setField` and
  `setElement`, made from them), whose barrier is the nursery's (`gc_barrier`
  in `runtime/vm.h`, `barrier` in `runtime/register/jit/masm.c`). It sees the
  VM, the object, the field's address and the value. The stores are `:=`,
  `Array.update` and their like, and the closing of a recursive closure
  (`SETENV`); a fill of a fresh object (`obj_fill_field`, `ms_store_field`)
  has none. `bin/runevm-cards` is a VM whose barrier also marks a card of a
  table of the process's, to measure a barrier by itself: on a loop of
  `:=` it ran 4.7% more instructions, on the compiler compiling itself 0.3%.
* **Young and old are told apart by address** (`heap_is_young`): the
  nursery's range, whichever part of it an object was made in. With
  `--nursery 0` nothing is young.
* **An object can become an indirection in place** (`obj_become_ind`), its
  first field the value, and the collector follows that field alone: a
  lazy language's update of a suspension. No program of SML does it. A
  minor collection that meets a young indirection, and a full collection
  any, gives the field that pointed to it what it holds (along a chain of
  at most 16), so that the indirection dies; the copier of `--nursery 0`
  and the low-pause collector's cycle keep it as it is.
* **A selector is reduced** (Wadler's rule; the haskell98 roadmap's D17):
  a suspension `thunk_selector` marked, of field i of a tuple (or of a value
  of any data type of one constructor, a constructor of tag 0 too), is given up
  by a minor collection (where young), a full one and the copier of
  `--nursery 0`, the field that pointed to it given field i of the tuple
  once the tuple is evaluated, along a chain of selectors as far as it
  goes, a cycle stopped by Brent's method (`gc_shortcut_walk`,
  `runtime/gc/gc.h`). Each collector tests a field's kind first, one
  comparison, and walks out of line only from a suspension or an
  indirection: a program of SML, which makes neither, pays that comparison,
  about 2% of its collections' instructions and 0.01% of a run's (the
  compiler compiling itself 0.16%). Where the program reruns (lazy ML's),
  the walk keeps the indirection's guard and gives no field a component
  that is a suspension or an indirection, nor one of a tuple that the
  selector still reaches through an indirection: a suspension that runs may
  have written that, forced from inside, and write it again. The selector's
  own field is given the tuple where the indirection may be shortcut, and
  its component is taken from then on; `FORCE` enters it till then. A unit
  may bring the first such suspension while the program runs: what was
  reduced before that is right, since nothing wrote an indirection twice
  until then. The low-pause collector's cycle
  reduces none. `FORCE` applies the same rule where the program meets a
  selector (`vm_selected`, `runtime/heap.c`; every engine: the two loops,
  the JIT's tiers): one whose tuple is evaluated is
  given its field before it would be entered, so that a selector's code
  runs only where its tuple is not evaluated, which no collection can have
  reduced either. A program's `--count` is then the same wherever its
  collections fall, which differs between the engines (tier 2 boxes reals
  otherwise, and fills its nursery otherwise) and with `--nursery`
  (`hs/selectors`; D17's count); of a program that reruns it may differ.
* **The collector's state is the program's** (`GcState`, and `GcRun`, what
  one collection remembers from its beginning to its end, in `VMShared`),
  where the next object goes is a worker's (`AllocState`), and what the
  collector remembers of a stack is its fiber's (`StackSeen`; *The state,
  in three*): no variable of the collector is the process's, so two VMs of
  a process collect each by itself.

### What C can hold

Nothing but a large object stays where it is under the collector, so C
keeps no pointer into the heap across anything that may allocate. What it has instead
(`runtime/vm.h`; the optional foreign-call bridge copies bytes into
separate native storage and uses these roots when building its results):

* **A handle** (`vm_handle_new`, `vm_handle_get`, `vm_handle_free`): a
  number for a value, in a table that is a root. The value is found again
  through it after a collection moved the object. An image has no handles.
* **A copy that stays** (`vm_pin`, `vm_unpin`): the bytes of an array of
  bytes or of reals for C to keep a pointer to while the program runs on.
  One in the large-object space (8 KiB or more) never moves, so C is given
  the object's own bytes; any other is copied out, and copied back into
  the object, wherever it is by then.
* **The arrays C can read as they are:** an array of bytes and an array of
  reals have C's layout behind the header, so a primitive passes a pointer
  to their first element for the length of a call that does not allocate.

### Sharing

`Runtime.share ()` (`runtime/gc/share.c`) makes the equal immutable objects
of the heap one, as Poly/ML's `PolyML.shareCommonData` does before it saves
a heap. After a full collection every object is given a number bottom-up,
the same number where the kind, the tag, the length and the fields are the
same -- a field that points by the number of what it points at -- so that
two lists of equal elements built apart, and every equal part of them, get
one; every field and root is then pointed at the first object of its
number, and a second collection frees the rest. Tuples, records, vectors,
constructed values, strings, boxed reals and words and exception values are
shared; a `ref`, an `array`, the arrays of bytes and of reals, a closure
and an exception constructor keep their identity. Nothing writes into an
object of the first kinds after it is made -- a closure's environment is
the one thing filled in afterwards -- so an object the stack points at is
shared as any other. What the nursery still holds is left as it is, since
an old object pointed at it would want the write barrier.

It is for a program about to save itself (`Runtime.save`): HOL's heaps
(`docs/plans/hol4.md`), whose terms and types repeat, and the REPL's boot
image, which it makes 8.5 MB rather than 13.4. It needs a table of every
object, about 24 bytes each, beside the heap, and does nothing where it
cannot have one. `same` may afterwards answer true of two equal values that
were built apart.

## Stacks, calls and exceptions

The value stack, the frames and the handlers are three arrays that start at
1024 values, 256 frames and 64 handlers and double when they are full, so
recursion is bounded by memory rather than by the C stack: the interpreter
loop does not call itself. Every [fiber](#fibers) has its own, and one that is
spawned begins smaller, with room for 64 values. `runevm`'s frames are in the
value stack itself,
three words of each below its registers (docs/plans/native-frames.md, M4),
so there it is two arrays. `--stack-size N` (1 GiB by default; native
programs take it too) bounds the bytes of one fiber's three together, so that a
runaway recursion of `runevm-stack`, whose frames are 40 bytes beside the
values, holds no more than N: past it the run ends with `runevm: stack
overflow: the stack would exceed N bytes (--stack-size N raises the limit)`
and status 2 (`tests/lang/rt.stack_limit`), unless the program caught the
limit, which then raises its exception instead (*Limits a program
catches*). Beside the values, native code that keeps reals across calls has
an area of as many words, outside that bound (`VM.raw`;
[runtime/register/README.md](../runtime/register/README.md), *Native code
made ahead of time*). Where the system refuses the memory for an array
below that, the run ends with `runevm: out of memory (stack)` (or
`(frames)`, `(handlers)`).

Tail calls do not grow the frame stack, so a tail-recursive loop runs in
constant space -- except in the body of a `handle`, where the handler has to
stay ([language.md](language.md), `rt.tailcall`).

`print` writes to the VM's file 1 and flushes it, as a stream of `TextIO` on the
standard output does, and `print_err` writes to file 2 (*The files*), so that what a program
writes through either stays in order, and what owns the file owns everything
the program writes there (docs/plans/repl.md, D18 and M10).

A `raise` unwinds to the innermost handler, which is an entry recording the
code position, the stack height and the frame. With no handler left, in whichever
fiber, the VM
writes what waits for the standard output, prints `runevm: uncaught exception
Name payload` and the trace on standard error, writes what the streams hold,
as far as it waits for them (*The files*, *The end of a run*), and exits with
status 1. The actions of `OS.Process.atExit` do
not run.

A REPL catches what the code it runs raises, and by then the frames are
gone. So it marks a handler of its own (`rt_raise_mark`, the REPL's
`RuneRuntime.raiseMark`): a raise whose handler is the marked one -- one that
left the code the REPL ran -- records the frames it unwinds, at most 64,
innermost first, by function and position, before it unwinds them
(`vm_raise`), and `rt_raise_trace` gives them as `rt_trace` gives the stack's
(the REPL's `:bt`; docs/plans/repl.md, D22's first stage). A raise that a
handler of the program takes is not recorded and costs a comparison; with
no mark, nothing. An image keeps no mark.

The exit statuses of the VM itself:

| Status | When |
|---|---|
| 0 | the program ran to its end, or called `OS.Process.exit 0` |
| 1 | an uncaught exception, `Size` from a request the heap could not hold or from an `IntInf.int` past `--intinf-max-bits` among them |
| 2 | a bad command line, a `.rbc` the loader refuses, a limit passed where no handler can run (below), a deadlock of the program's fibers, or a fatal error of the VM |
| SIGABRT (134 from a shell) | the JIT's emitter found its own mistake (`runevm: jit: internal error`, `runtime/register/jit/masm.c`), or GMP allocated outside an IntInf primitive (`runtime/intinf.c`): a VM bug, never the program's |
| the program's own | `OS.Process.exit n` and `Posix.Process.exit n` |

A limit passed where no handler can run -- the stack past `--stack-size`,
the heap past `--heap-limit` by an object no primitive asked for, the
memory the system will not give the collector's tables, the JIT's or a
primitive's small buffer, the equality budget, GMP's memory budget
(`--intinf-gmp-memory`, met inside GMP) -- prints the
limit and a trace (`runevm: heap limit exceeded`, `runevm: out of memory`,
...) and exits with 2. A request a primitive can refuse before it acts
raises `Size` instead (*What a program may have*).

`OS.Process.exit` flushes the streams and runs what `OS.Process.atExit`
registered; `Posix.Process.exit` ends the process at once and flushes
nothing, as POSIX's `_exit` does. The actions run once and in one fiber,
the one that called `exit` or the first where it returned: another that
exits meanwhile waits for the end of the process, whatever interrupts it,
unless it is in a callback, which no fiber may leave, and ends it at once
(`lib/basis/runeexit.sml`). A fatal error of the VM -- a stack
underflow, a bad opcode, an argument of the wrong kind -- prints
`runevm: fatal error at pc N in FUNC: ...` and exits with 2, where FUNC is
what the source called the function, qualified by the structures it is in.
It means the bytecode or the VM is wrong, never the program's input, nor a
limit: those print what they are, without `fatal error`. One is the program's
own: `deadlock: no fiber can run`, where every fiber waits for another
([Fibers](#fibers)).

## What a program may have

| Limit | Value | Where |
|---|---|---|
| A string, an array of bytes | 70,368,744,177,656 bytes (2^46 less the header); on a 32-bit VM 2,147,418,104 | `String.maxSize`, `Word8Array.maxLen`, `CharArray.maxLen`; longer raises `Size`. The heap's longest (`runtime/gc/gc.h`, `LONGEST`), which the primitives check and the Basis reads when it is loaded (the primitive `rt_max_length`), so that the two agree |
| An object | 2^46 bytes with its header; on a 32-bit VM 0x7fff0000 | a huge chunk of its own holds it, as the address space and `--heap-limit` allow (`runtime/gc/chunk.c`, `chunk_size_for`); a larger request raises `Size`. A length of 2^32 - 1 or more takes the escape: the header's 32 bits hold 0xFFFFFFFF and the length is in the huge chunk's header (`runtime/value.h`, `LEN_ESCAPE`, `obj_length`). An image holds no such object: `Runtime.save` (and a fork) raises `OS.SysErr` (`EOVERFLOW`) before anything is written |
| An array, a vector, an array of reals | 8,796,093,022,207 elements; on a 32-bit VM 268,427,263 | `Array.maxLen`, `Vector.maxLen`, `RealArray.maxLen` and the other monomorphic ones, from the same primitive |
| A file position | 64 bits | on every platform, including 32-bit Windows |
| Live data, 64-bit VM | the machine's memory | a collection holds the heap's chunks and its own at once |
| Live data, 32-bit VM | about 3 GiB; 1 to 1.25 GiB under a 2 GiB limit | `bin/runevm32.exe` is linked large-address-aware, which gives it 4 GiB of address space; without that it would be about half. Measured by `bin/rune-measure gc-probe32` on Linux: under either collector the most live data a full collection completed with was 3079 MiB of small objects with the whole address space, and 1023 MiB of small objects and 1278 MiB of arrays of 1 MiB under a 2 GiB limit |

The two collectors hold the old space once and need no block larger than
2 MiB, so a 32-bit VM's live data reaches most of its address space; the
copier (`--nursery 0`) holds the heap's chunks and the chunks it copies
into at once, and stops at about 512 MiB, as the semispaces did
([plans/garbage-collector-v2.md](plans/garbage-collector-v2.md), M5).
Running out is a clean `runevm: out of memory`, not a hang.

A primitive that makes an object of the size its arguments ask for -- an
array, a vector, a string, a byte or real array, the result of
concatenation -- refuses it before it does anything else and raises
`Size`, the Basis's exception for "an aggregate whose size is too large",
where the heap cannot hold it: past the largest object, past
`--heap-limit` once a collection has made what room it could, or where the
system refuses the mapping. The raise allocates nothing (the built-in
exceptions are made once as a program begins) and comes from the
primitive's `PRIM`, where every engine can raise, so a handler sees what
the program had made before the request. Everything else -- a tuple, a
closure, a list's cells -- has no such point to raise at, and the heap's
limit passed by it ends the run (*Stacks, calls and exceptions*, the exit
statuses).

A read is not such a request. Its count -- of `inputN`, a reader's
`readVec`, `Posix.IO.readVec`, a socket's `recvVec` -- is the most the
caller will take, and a short file gives what it has whatever the count,
under `--heap-limit` or not. A read raises `Size` before it reads only
for a count past `String.maxSize`, or where a file tells how many bytes it
has left and those (no more than the count) cannot be held. Otherwise it
reads into a buffer outside the heap, grown as the bytes come where it
can read again, and raises `Size` only where what came cannot be held: a
line or a file's rest longer than a string may be, past `--heap-limit`
after a collection, or a mapping the system refuses. That is after the
read. A file, or a descriptor, that can seek is put back where it was
before the read, so nothing of it is consumed; what came from a pipe, a
terminal or a socket cannot be given back and is lost with the raise. A
buffer the system will not give ends the read short, as any read may be.

There is no default `--heap-limit` (the lifting-limits roadmap's D8). Without
one, on Linux, the heap's chunks are mapped without reserving the memory
(`MAP_NORESERVE`), so a request larger than the machine is not refused: the
kernel's out-of-memory killer ends the process while it fills the memory --
and, on a machine shared with other work, may end another process instead.
`Size` for a request the machine cannot hold needs `--heap-limit`, or an
address-space limit (`ulimit -v`) under which the system refuses the
mapping.

## Limits a program catches

A program may ask that two of the run's limits raise an exception of its
own rather than end it (the lifting-limits roadmap's D6 C and M7). It asks
by its own call, never by an option or the environment, so that a program
that does not ask -- every program rhc makes among them, which keeps
ruling 58 (`tests/hs/readings.md`) -- is as before:

* `Runtime.catchStackLimit e`: the next time the stack passes its limit
  (`--stack-size`, *Stacks, calls and exceptions*), `e` is raised;
* `Runtime.catchHeapLimit (n, e)`: the next time a full collection leaves
  more than `n` bytes live, `e` is raised. `n` is the program's own number
  -- there is no default heap limit (D8) -- and must be below
  `--heap-limit` where one is given; the call is false, and nothing armed,
  where it is not, or where `n` is not positive.

Each is true where the limit is caught, and:

* **once**: the call arms the limit and passing it disarms it; a program
  that wants the next calls again, in its handler, say;
* **at a call**: the exception is raised at the next call, once the room
  for the callee's frame is claimed and before the callee runs, as a
  `raise` at the call would raise it -- the handlers, the frames and
  `Runtime.trace` are that `raise`'s -- and never at a jump back. The
  interpreters raise one that waits at a call's poll, and one that the
  call's own claim of room passed right after the claim (`ROOM`,
  `LIMIT_AT_CALL`); the code the JIT makes raises both at its call's room
  check, whose slow path claims the room and then polls
  (`jit_h_call_interrupt`), and claims a frame's own need there, as the
  interpreter does (`ms_room_compared`), so that the stack grows, and
  passes its limit, at the same call compiled and interpreted. A run counts
  the same instructions under every engine (the JIT's oracle);
* **with room for the handler**: a stack that passes its limit while it
  is caught may take a reserve past it, an eighth of the limit and at least
  256 KiB, in which what passed the limit finishes and the handler runs;
  the reserve is given back -- the stack's three arrays shrunk to what is
  in use -- where the raise lands below the limit, and at the call that
  arms the limit again. A stack that passes the reserve too, or passes the
  limit while it is not caught, ends the run with `stack overflow` and
  status 2. While the soft heap limit is armed and what lives fits under
  it, the heap's size is the soft limit -- grown to it and no further, or
  brought back to it from a size it took past it before -- so that a full
  collection comes as the live data reaches it; where what lives fits and
  what is being made does not, the heap takes that and an eighth of the
  limit more, no further, so that the next full collection comes soon after
  the live data passes the limit (the copier of `--nursery 0` would double
  its heap there, and the live data could reach `--heap-limit` before a
  full collection saw it); once it is passed the heap grows as it would, to
  `--heap-limit`, which is the handler's room where it is given;
* **masked** as the user's interrupt is: under `Runtime.maskInterrupt
  true` the exception waits, and `maskInterrupt false` raises it, before
  an interrupt that waits too;
* **kept by an image**: which limits are armed and which pending, the
  stack's reserve, the soft limit and the two exceptions are in the image,
  and the world started from it catches what its program caught;
* **the program's**: a limit is armed for the whole program, whichever fiber
  armed it, and raised in the one that passes it. The stack's is of each fiber's own stack; the heap's is raised
  in the one whose allocation, or whose `Runtime.collect`, made the collection.

Without the call nothing changes: a stack past its limit
ends the run with `stack overflow`, a heap past `--heap-limit` with
`heap limit exceeded`, status 2 both. `tests/lang`'s `rt.limit_stack`
catches the stack's limit ten times, the last through a handler of `Div`
at every level; `rt.limit_stack-once` ends with status 2 at a second
overflow it did not arm the limit for; `rt.limit_heap` catches a soft heap
limit seven times, once under the mask, and goes past it where it is not
armed.

## Fibers, workers and waiting

A program does several things at once by *fibers*. `Fiber.spawn f` begins one
that does `f ()`, and the program goes on. Fibers share all values. They wait
for each other by a wait of `Fiber`, or by what is made of that under
`lib/concurrent`: channels, mutexes, tasks, scopes, transactions. What two of them
read and write at once is kept in a cell of `Atomic`, or in a `ref` behind a lock.

**What a program sees**

* *A fiber that waits leaves the machine to the others*, whether it waits for a
  channel, a socket, a pipe, a time, a child or the look-up of a name. The calls
  are those of a program with one thread, `TextIO.inputLine`, `Socket.recvVec`,
  `OS.Process.sleep`: so a server has a fiber for each connection, written as if
  there were no other. Two things still hold up more than their fiber: a call of
  foreign code that is not declared to wait (`RuneForeign.blocking`), and what
  takes a disk its time ([What fibers wait for
  outside](#what-fibers-wait-for-outside) has the list).
* *A fiber that computes gives way by itself*, at a call or at the end of a loop's
  body, once it has run for 10 ms. Which fiber runs when is therefore another
  matter in every run; under `runevm --slice=N` it is the same one.
* *One worker, the default, runs one fiber at a time. `runevm --workers=N` runs N
  at the same moment*, each on a processor if there are as many, and that alone
  makes a computation shorter. No program has to be written for it, but one that
  was right by luck is found out: `r := !r + 1` in two fibers loses one of the two
  far more often.
* *The program ends when its first fiber does*, or by `OS.Process.exit` or an
  exception that a fiber does not handle, whatever the others are at. Where all of
  them wait for each other it ends too, with the error `deadlock: no fiber can
  run`. A fiber that waits for what nobody can give it any more is taken back with
  its memory, and none of its handlers runs.
* *An interrupt ends a wait.* `Fiber.interrupt` raises `SML90.Interrupt` in another
  fiber where that waits, and Ctrl-C raises it in the one that asked for it.
* *Without a spawn nothing of this is there*: no thread is started, no lock taken,
  and a call that waits is the system's.

**What the runtime does**

* A fiber is a stack that begins with 512 bytes, 200 more beside it, and an object
  of 16 that names it. To change to another is to put a few fields away and to take
  the other's. The runtime does that at a wait, at a yield and at a poll.
* What a fiber waits for outside the program is an *operation*, which its worker
  gives to the system by its *context*, a ring or `epoll` on Linux and a completion
  port on Windows. The worker goes on with the next fiber, and sleeps in the context
  where none is ready. A call for which the system has nothing of the kind, as the
  look-up of a name, is made by a *helper*, a thread that runs no fiber.
* A worker is a thread of the system's with a `VM` of its own. All have one heap, one
  table of files and one body of compiled code. Each has queues of the fibers that
  are ready, and one with nothing to do takes from another's. A collection *stops*
  them all, each at its next poll or allocation, and those that stand still make it
  together. What `--gc low-pause` does between its stops the workers do beside
  the fibers that run.

**Where to read on**

| | |
|---|---|
| what a fiber is, how it begins, waits, ends, forks and is saved | [Fibers](#fibers) |
| when one loses its turn, and how to have the same turns again | [Turns](#turns) |
| which calls wait for their fiber alone, and which hold up its worker | [What fibers wait for outside](#what-fibers-wait-for-outside) |
| what several workers change, how the world is stopped, what is shared and what guards it | [Workers](#workers) |
| foreign code that waits, or that wants one thread | [The watchdog](#the-watchdog), [A fiber of one thread](#a-fiber-of-one-thread), [ffi/contracts.md](ffi/contracts.md) |
| what `--stats` and `--events` say of all this | [What is counted, and the events](#what-is-counted-and-the-events) |
| Ctrl-C, `Fiber.interrupt` and alarms among fibers | [Interrupts and fibers](#interrupts-and-fibers) |
| `print`, streams and files that several fibers use | [The files](#the-files), [The library's locks](#the-librarys-locks) |
| how the runtime asks the system, and how a worker finds its next fiber | [Operations that wait](#operations-that-wait), [The scheduler's queues](#the-schedulers-queues) |
| to write such a program | [FIBER](lib/basis/sig/FIBER.md), [ATOMIC](lib/basis/sig/ATOMIC.md), the libraries of [lib/concurrent](lib/README.md) and the programs of `examples/concurrent` |

The times and the counts of several workers in these sections are of one machine,
where nothing else is said: an Intel Xeon E5-1680 v3, 8 cores with two hardware
threads each, under Linux in a virtual machine of Windows'. No run has had more
than its sixteen hardware threads, so how any of this goes on a machine with more,
or with several sockets, is not known.

## Fibers

This section is a fiber by itself: `runtime/fiber.h`, `runtime/fiber.c` and
`runtime/gc/fibers.c`. Fibers are the register VM's, in its loop, in both tiers of
its JIT and in native code ([native.md](native.md), *Fibers*). A program has them
by the structure `Fiber` of the Basis Library
([FIBER](lib/basis/sig/FIBER.md)), which is little more than the primitives
`fiber_*` ([bytecode.md](bytecode.md)) with types.

* **A fiber is a struct of the C heap** (`Fiber`, `runtime/vm.h`; 200 bytes)
  that owns a value stack and handlers of its own, **and an object of the
  program's heap that names it**: a suspension's kind in a state of its own
  (`THUNK_FIBER`, `runtime/value.h`), whose one field is no pointer to the
  collector. The program's own top level is a fiber too, the first, whose
  struct is the VM's. A stack begins with 64 values and doubles as any does,
  so a fiber that waits in a shallow call holds 712 bytes and no handler, and
  1,224 where compiled code runs it, which asks for more room past its frame.
* **`fiber_spawn (f, e)`** makes one that will run `f ()`, puts it at the end
  of the run queue and gives its name, a `unit ref` to a program's types,
  equal to itself alone. It begins with its parent's rounding mode of reals,
  which is each fiber's own from then on.
* **A fiber runs until it gives the worker away**: `fiber_yield`, which goes
  behind those that are ready; `fiber_wait_park`, which waits for a value; the
  force of a suspension that another fiber is evaluating, which waits for its
  value (*Suspensions* of [ir.md](ir.md)); a primitive that has to wait for
  something outside the program ([below](#what-fibers-wait-for-outside)); the
  poll after a primitive `print` that left its file far behind ([The files](#the-files));
  or its end. What is ready runs first in, first out, on one worker; several have
  queues ([Which fiber runs](#which-fiber-runs-and-how-the-program-ends)). And the runtime takes the
  worker from a fiber that computes for long, at a call or a jump back
  ([Turns](#turns)); nothing else switches, no allocation and no return.
* **A fiber waits at a wait**, which is for one value and has the type of it:
  a fiber's name says nothing of the value its next park is to have, so
  nothing is given to a name. `fiber_wait ()` makes one, an object of 16
  bytes of the same kind and state as the fiber's own that names the fiber
  too, and is the fiber's present wait (`Fiber.wait`) until it is over.
  `fiber_wait_park (w, (e, e'))` is the value given to `w`, now or later, and
  raises `e` where `w` is not the running fiber's present wait.
  `fiber_wait_unpark (w, v)` ends `w` and gives it `v`: a fiber parked at it
  is made ready, and for one that is yet to park the value is kept, and its
  park does not wait. So a fiber that says where it waits and then parks loses
  nothing by an unpark between the two. It is `false` where `w` is over: it
  was given a value, its fiber began another, or its fiber ended.
  Whatever ends a wait does it by one function, `fiber_wait_close`, which
  writes `FIBER_GONE` where the fiber's word was and says whether it was the
  one that did. The value goes on the stack of a fiber that is parked, and is
  kept beside one that is not until it parks (of several workers it is kept in
  either case: [What the workers share](#what-the-workers-share)). `FIBER_PARKED` says that a value
  has its place at the end of the stack, so it is the state of a fiber in a
  park and of no other: a fiber may begin a wait, hand it on and then be kept
  from running by something else, which has a state of its own for that. That
  a wait is an object and no number is the collector's doing: what a parked
  fiber lives by is that something names it (below), and what waits for a
  value is to be found by its wait alone.
* **The end.** What a fiber's function returns is dropped. The first fiber's
  return is the program's, whatever the others are doing; an exception that
  a fiber does not handle ends the program as one of the first does, its
  trace ending `in <fiber start>`, the function every fiber begins in, which
  the loader adds to a program that spawns, but to one of `rune --native`, into
  which the compiler puts it. And where the running fiber
  parks or ends, none is ready and nothing outside the program is waited
  for, nothing could ever make one so: the run
  ends with `runevm: fatal error at pc N in FUNC: deadlock: no fiber can
  run`, the first fiber's trace and status 2. The user is outside the
  program: where the fiber that catches the interrupt waits and does not
  mask it, the worker waits for Ctrl-C and there is no deadlock.
* **An interrupt for a fiber**, `fiber_interrupt (f, e)`
  (`Fiber.interrupt`), ends the wait that `f` is in or next comes to, by a
  raise ([Interrupts](#interrupts)).
* **A callback's C frames are the worker's**, and a fiber that left it there
  could not come back to them. So inside a foreign callback `fiber_yield`,
  and a `fiber_wait_park` that would wait, raise the exception they are given
  for it (as `fiber_spawn` raises its own where there are no fibers);
  `fiber_spawn` and `fiber_wait_unpark` do what they do anywhere.
* **Where there are none** -- the stack VM, a VM of 32 bits or of the other
  byte order -- the program has the first fiber alone:
  `fiber_spawn` raises the exception it is given, `fiber_yield` returns,
  `fiber_wait_park` returns the value that was given before it or is a deadlock,
  and `fiber_workers` is 1.
* **An image** is of one fiber: `Runtime.save` and `Runtime.restore` are
  refused, `EBUSY`, while the program has another. One that has ended is
  none, nor is one that nothing can wake: where another seems to live, a
  full collection says first whether it does (`fiber_others`). Which fiber
  is left does not matter. The image holds its stack and what is its own:
  its name, its local values, its wait with what that was given, its mask,
  what waits to interrupt it, and whether the user's interrupt is for it.
* **A child of `fork`** has one fiber as well, the one that called it, as a
  child of POSIX's has one thread. In the child the others are gone as if
  they had ended (`alone`): their waits are over, so that `unpark` is
  `false`, their stacks are freed, and what they were evaluating is
  under evaluation by nobody, so that a force of that raises `Loop`; but one
  that was claimed and whose code had not begun is as it was before, and a
  force runs it (`tests/fibers/unbegun.sml`). What
  they held -- a lock of the program's own, which is only a cell -- stays
  held, but for the library's own locks, which are free where another had
  them. The child ends when that fiber does, by an exit with status 0
  where it was not the program's first: `posix_fork` takes the function
  that does this, since the frames of the top level are not on its stack.

**The switch.** A primitive that switches is called by `PRIMPUSH`, so what it
returns is taken from the stack by the `RESULT` after it. It leaves the value
there (`fiber_wait_unpark` puts a parked fiber's on that fiber's stack; of
several workers the fiber does as it comes back), copies
the fields of `FIBER_RUNNING` from the `VM` into the fiber's struct and the
next one's back, and answers `PRIM_SWITCHED`, at which the loop takes its
state from the `VM` again and goes on at the other fiber's `RESULT`. The
order is a rule: no fiber is made ready before its context is saved
(`tests/concurrency/models/Suspend.pml`). Compiled code of a program with one
worker does the same of `fiber_yield` and `fiber_wait_park` in line and jumps to where the other
fiber left in compiled code; what is seldom so -- a value given before the
park, a wait to refuse, a rounding mode or a poll to see to, a fiber that
left in the interpreter -- goes through the primitive and the driver
(`runtime/register/README.md`, *A switch of fibers*). With several workers it calls
the C for the switch, and jumps from there. The room for the
stack's clean part, the polls' word where the interrupt or a limit waits, and
the machine's rounding mode where the two differ are made again
(`fiber_run`), and nothing else.

**Suspensions** (`runtime/fiber.c`), of rhc's programs and lazy ML's. One that is
under evaluation has its evaluator's name in its first field, a word no collector follows,
from the first spawn on, and from the beginning of a program that has several workers (`thunk_owned`, `runtime/value.h`): `BLACKHOLE`
writes it, and so costs a program that has spawned a fiber one call into C
for each suspension it evaluates, or a few instructions more in compiled
code, and one that has not a test of a word (`View.thunks`), as it does
`UPDATE`. A fiber that waits for one has the
suspension and that first field's word on its own stack, and puts its own
name in the field with a bit that says it waits; the next to come does the
same, so that those that wait are a chain, the last that came first, with
no list beside it (`fiber_waits_word`, `Fiber.queue`). `UPDATE` finds the
bit, gives each of them the value and makes them ready in the order they
came; a raise looks at the frames it leaves (`vm_thunks_left`) and sends
those that wait back to the start of their `ENTER`, which raises `Loop`.
Before a fiber waits it follows who evaluates the suspension, what that one
waits for, who evaluates that, and so on, and raises `Loop` where this leads
back to itself (`circle`): a load or two a step, and no step at all for a
fiber that nobody has waited for (`Fiber.awaited`), through which no ring can
close.
Lazy ML's suspensions are not claimed; a fiber of such a program that
gives way walks its frames and marks the ones they run (`THUNK_HELD`), and
only a force that meets the mark asks whose it is, of every stack. Several
workers do this as [What the workers share](#what-the-workers-share) says.

**The collector.** No table keeps a fiber alive. The roots of a full
collection and of a cycle are the running fiber, those that are ready, those
that wait for something outside the program and the first; the stack of one
that is parked is taken where its object is reached, and a parked fiber that
nothing reaches is one that nothing can wake: it is freed, its stack with it,
no handler run. So a program that drops a thousand fibers waiting on a channel
that is gone has their memory back. A suspension that is reached reaches the
fiber that evaluates it and those that wait for it, and one of those the one
before it, so that what names a fiber never outlives it; and where nothing
reaches the suspension, all of them go with it. Since stacks are not the
heap's, a spawn that no kept struct is left for asks for a full collection
where the fibers hold twice what those did that the last one left, and at least
16 MiB. Of several workers under `--gc low-pause` it asks for a cycle ([A cycle
among several](#a-cycle-among-several)), whose end frees them as well; where
they come to hold half as much again before that, the workers end the cycle in
one stop, all of them. Structs and short stacks of fibers that ended are kept
for the next spawns, as many as were made since the last full collection, and
do not count as what that one left; nor do the fibers that were made while a
cycle marked, which it has not looked at. A minor collection takes the stacks
of the fibers that ran, were made or were given a value since the last one, a
list the switch keeps (`Fibers.touched`; of several workers each has its own,
and the collection goes through all), each from its watermark up, and does not
look at the others: they hold nothing young. A cycle of the low-pause collector
takes the ready fibers' stacks as it begins and a parked one's as it marks its
object, or before `fiber_wait_unpark` writes there; that of several workers
takes both beside the fibers that run ([A cycle among
several](#a-cycle-among-several)); and the summary of a stack (*The roots*,
above) is made for one of 512 values and more.

**What a program may count on in C.** A C function that changes the
machine's rounding mode is not seen by the switch, which compares what
`IEEEReal.setRoundingMode` set; it is to put it back before it returns.

`fiber_stat k` tells the tests and the measurements how many fibers there
are, ready, made, ended and collected, the switches, and the bytes of the C
heap they hold. `tests/fibers` (`bin/rune-test run 'fibers/*'`) holds the
above in every engine and mode of the JIT under every collector's stress, and
at slices from two instructions to 100,000, so that what holds between two
instructions is tried with another fiber's turn between them.

### Turns

A fiber's turn may end where it did not say so at a *poll* alone
([Interrupts](#interrupts)): a call, the `ENTER` of a suspension or a jump
back, before the instruction does anything (`fiber_turn`,
`runtime/fiber.c`). The fiber goes behind those that are ready and begins that
instruction again, counted once, when it is its turn. Where no other is ready
it goes on, and so does one in a foreign callback, whose C frames cannot be
left. There is no poll between the `RET` of a function of several results and
its caller's reads of them, which is what lets those results travel in cells
that all fibers share (`tests/fibers/results.sml`), and none between a
suspension's entry and its `BLACKHOLE`.

**The monitor.** A thread of the runtime's (`runtime/monitor.c`), started at
the program's first spawn, asks each worker for a turn every 10 ms, the
*quantum*; `runevm --quantum=N` makes it N microseconds, and 0 does without.
It writes a bit of `VM.interrupt` and makes `VM.stack_room` 0
(`vm_ask_turn`), which is what the polls look at as they are, so that nothing
is added to the code that runs, and the interpreter's poll takes the request
and then makes the turn. Compiled code leaves to it for that. One request
stands for any number: a primitive that runs for a second, which never polls,
is followed by one turn. The monitor runs no code of the program's and reads
nothing of the VM; while every worker sleeps for what comes from outside, it
sleeps too. It is a clock's schedule, another one in every run, and a program
with one fiber has none. A turn that finds nobody ready looks at once at what
comes from outside, so a fiber that computes keeps one that waits for a time
or a pipe from running for a quantum at most.

**A wait at a poll.** One primitive leaves its wait to the fiber's next poll:
`print`, which the programs of the other languages use (the `print` of
Standard ML is `file_write` and `file_flush`), which answers nothing and to which nothing is to be added
([The files](#the-files)). It sets a bit of `Fiber.pending`
(`fiber_waits_soon`), and the poll that finds it, whichever is the next, takes
its instruction back as a turn does and has the fiber wait (`waits_behind`),
whether another is ready or not; the instruction begins again once the wait
is over. No mask holds the bit, it goes with the fiber where that leaves the
worker before it polls, and it is seen at the same instruction by every
engine and at every slice (`tests/fibers/behind.sml`). An interrupt ends the
wait and is raised there, and one that waited in the fiber already is raised
in its place. What a poll leaves the worker for is decided in `fiber_asked`:
the wait first, then the monitor's request, which waits for the next poll
where the fiber did.

**The deterministic schedule.** `runevm --slice=N` does without the monitor
and ends a turn at the first
poll at which the fiber has run N instructions since it got the worker, or
since a slice of its ended with nobody else ready. N is at least 2, since
after one instruction a fiber would give way at the very poll it came back
to, or 0, with which no turn ends so: fibers give way where they say so and
nowhere else. The count begins at the program's first spawn. A file is not
from outside here: it is read in place, whatever the page cache has of it
(*What the page cache lacks*, below). So a program that hears nothing from
outside makes the same switches in every run and on every engine, and
`--count` says how many, on a line of its own:

    runevm: fibers: 56 made, 2992 switches, 2206 at the end of a slice

What is tested with it is a schedule that can be had again, and a run that goes
wrong at a slice goes wrong there each time. The register loop has a copy of
its own for it (`runtime/register/slice_loop.c`), which compares the count
with `VM.slice_end` where it polls. Compiled code compares as such an
instruction begins, its count being the loop's there, and leaves the
instruction to that loop where the slice is over (`SLOW_SLICE`,
`runtime/register/jit/compile.c`). A run without the option has neither.

A run with native code made ahead of time counts no instructions, so there a
slice is N *polls*: the request for a turn stands again after each, so that
every poll of the program's first spawn and after goes to `fiber_asked`, which
ends the turn at the Nth of a fiber's since it got the worker (`Fibers.polls`,
`Fibers.polled`). The same run has the same schedule, whatever the collector
does, and it is not the schedule of the same N without native code.

### What fibers wait for outside

Once a program has spawned a fiber, a primitive that would have to wait for
the system makes its fiber wait and the others run. Each tries first,
without waiting, and where that gives an answer it is as quick as it is
anywhere. Only where there is nothing yet does it hand an operation to the
worker's context (`VM.io`; [Operations that wait](#operations-that-wait)).

| The primitive | what is tried first | what its fiber then waits for |
|---|---|---|
| `time_sleep` | | a time |
| `posix_pause` | whether an interrupt waits for the fiber | an interrupt of its own: the user's, where that is this fiber's, an alarm that it set, or a `fiber_interrupt` |
| `posix_openf`, `file_open` (`Posix.FileSys.openf`, `TextIO.openIn` and the others) | the open, of a file, a directory, a device of the memory's (`/dev/null`) and of what is not there | the open, which a helper's thread makes: of a pipe that has a name, which waits until somebody opens its other end, and of a device |
| `posix_lock` (`Posix.IO.setlkw`) | the lock | the lock that another process holds, which a helper's thread waits for |
| `posix_tcop` for all but a flush, `posix_tcsetattr` but for `TCSANOW` (`Posix.TTY.TC`), `term_enter`, `term_leave` ([The terminal](#the-terminal)) | whether it is a terminal that this process may change | that what was written to it is out, which a helper's thread waits for |
| `term_read` | the keys that are there | that there are some, that the window has another size, or the time, and then the call again. A console of Windows is looked at every 50 ms |
| `fiber_wait_until` (`Fiber.parkUntil`) | whether the value is there | a value or a time |
| `posix_read`, `posix_write` | the call, without waiting, whatever the descriptor's mode | the operation, a write until all has gone. A file is written in place, and read there where the page cache has the bytes, or no ring fetches them (*What the page cache lacks*) |
| `posix_fsync` | | that what was written to the file is on the disk: the ring waits for it, or a helper's thread. Under `--slice` it is waited for in place |
| `posix_waitpid`, `proc_wait`, `win_wait` | with `WNOHANG` | the end of the one child it names. Of any child of several, and of one that stops, the system tells nobody: it is asked every 10 ms |
| `net_connect`, `net_accept` | | the operation |
| `net_recv`, `net_recv_vec`, `net_send`, `net_send_bytes` | the call, with `NET_MSG_DONTWAIT` where the system has it | the operation, a send of a stream until all has gone |
| `net_recvfrom`, `net_recvfrom_vec`, `net_recvmsg`, `net_recvmmsg`, `net_sendv`, `net_sendto`, `net_sendto_bytes`, `net_sendmsg`, `net_sendmmsg` | the call, as above | that the socket is ready, and then the call again |
| `net_sendfile` | a part of the file, a megabyte at most, to the socket, which the interface has set not to wait | that the socket has room, and then the next part, until all has gone. An interrupt or a failure after the first gives what has |
| `net_wait` | with a time of 0 | the event or the time |
| `os_poll`, `net_poller_wait` | with a time of 0 | the first of its descriptors that is ready, or the time, and then the call again |
| `os_system`, `netdb_host_byname`, `netdb_host_byaddr`, `net_resolve`, `net_nameinfo`, `net_icmp_echo` | | the call, which a helper's thread makes |
| `win_shell_execute` | | the same: Windows may ask the user first |
| `posix_getpw`, `posix_getgr`, `posix_getlogin`, `netdb_proto_byname`, `netdb_proto_bynumber`, `netdb_serv_byname`, `netdb_serv_byport` | | the same: what a user or a service is may be a server's to say |
| `os_system`, `posix_spawn`, `proc_spawn` | | first, what the standard output and error had not written ([The files](#the-files)) |
| `posix_fork`, `posix_exec`, `posix_exece` | | first, what every file had taken and not written |
| `foreign_blocking` (`RuneForeign.blocking`) | | the call, which a helper's thread makes |
| `file_read_vec`, and for a line or a whole file `input_line`, `input_all`, `file_read_line`, `file_read_all` | what was read ahead, then the read, without waiting | the file's next read, and for a line or a file one after another until it is there ([The files](#the-files)) |
| `file_wait`, which the library calls after a write, a flush or a close that says the bytes are under way | the write, without waiting | until what it gave the file has gone ([The files](#the-files)) |

`posix_alarm` sets a timer that interrupts the fiber that set it. Every other
primitive waits in place, the worker with it, as all of them do where fibers
may not wait: in a program that has spawned none, in a foreign callback, and
where there is one fiber alone. A descriptor that the program itself has set
not to wait answers `EAGAIN` as it does without fibers, though the interface
may have changed the mode of a socket for its own use (`io_waits`, `io_mode`).
A descriptor that an operation has used is closed by the interface
(`io_close_now`), by `posix_close`, `net_close` and `posix_dup2`: a fiber
that waits there comes back with `EBADF`, and does not try its call again: the
number may be another file's by then. So does one whose descriptor was ready,
and was closed before the fiber had its turn (`io_gone`). That question and the
call after it are two steps: where another worker closes the descriptor just
between them, that is the race of a program that closes what it is about to
read, as it is at a first try.

*What the page cache lacks.* A read of a file is tried first, as any other
(`preadv2`, `RWF_NOWAIT`), and that gives what the system has cached. Where it
lacks some of the bytes and the backend is a ring, the fiber gives the ring a
read of the same place, of a megabyte at the most, and waits for it
(`fiber_fetch`): for `posix_read`, for the reads of `TextIO` and `BinIO`, and for
those that else wait for nothing (`posix_try_read`, `file_try_read`), to which a
file is always ready.
What that reads nobody looks at. The bytes are cached then, which is what it
was for, and the fiber reads them where the descriptor stands, by the call that
it makes in place too; and fetches the next, if it was asked for more. Bytes
that are not cached even then, for the system had no room for them or caches
none of that file, are read in place. So a fiber that is interrupted meanwhile
has taken nothing, or says how much it had before; of two that read by one
descriptor each gets bytes of its own, in one piece; and `posix_read` gives all
the bytes there are, up to as many as it was asked for, as it does in place. It
gives fewer only where another fiber reads by the same descriptor before the
rest is there. No other worker's fiber comes between a try and the question
where it has ended, since a primitive that reads has the scheduler's lock
except while it waits (`runtime/register/many_loop.c`, `prim_needs`). With
`epoll` the read is made in place, its worker with it: a helper would leave the
worker free too, for two
switches of threads and a wake more to each read. On Windows it is made in
place, since that system does not say what it has cached. And under
`--slice=N` every file is read in place, with every backend, since the turns
of a program would hang on what is cached.

*What is left* waits in place, and its worker with it; where there are several
the others go on with that one's fibers (*The watchdog*):

* a call of foreign code that is not declared to wait
  (`RuneForeign.blocking`), and the opening of a library, in which that
  library's own code begins;
* what a disk, or who serves one, takes: the writes of a file, its reads where
  no ring fetches what the page cache lacks, and the calls that name a file or
  a directory;
* the last close of a socket that the program told to linger (`SO_LINGER`),
  for the time that it said, and of a serial line, until what was written to it
  is out;
* a write to C's `stdout`, through which the standard output goes in a program
  that may run C of its own. Where nobody reads it, it waits within C's
  library, which keeps the stream from every other thread for as long;
* the primitives `socket_*`, which none of the libraries here calls;
* the making of `fork`'s child, and `Runtime.save` and `Runtime.restore`, for
  which every worker stops: of a path that is a named pipe, until somebody
  opens its other end;
* on Windows a conversation by DDE (`Windows.DDE`), for the program's delay
  times its retries. It is of the thread that began it, so where there are
  several workers only a fiber with a thread of its own (`Fiber.bound`) can
  have one.

And two hold up the other workers too, wherever those need the scheduler's
lock, which a primitive that reads has except while it waits: a `posix_read` of
what is cached, for as long as the bytes are copied, and the bytes that it
reads in place after a fetch in vain, a megabyte at the most at a time.
Measured on two workers, the median of 41 reads: beside a read of 1 MB a fiber
of the other worker that only yields has no turn for 0.04 ms at the longest, as
beside none, and beside one of 64 MB for 5 to 15 ms; one that needs the lock in
every turn waits as long as the read takes, 1 to 2 ms and 135 ms.

*Calls on a path.* A call that names a file or a directory (`stat`, `unlink`,
`rmdir`, `mkdir`, `rename`, `link`, `symlink`, `chmod`, reading a directory and
the like) is made in place on every backend, by the owner's decision of
2026-12-29 (D30 of the concurrent runtime's roadmap has all of it). On a name
that is cached a `stat` takes 3.3 us of processor in place, 41 by the ring, which
gives it to a thread of the kernel's, and 93 by a helper; an `unlink` 16, 58 and
129 (measured on a loaded machine: their order is what counts). The price is a
call whose answer is not in memory: its worker waits for the disk or the file
server, and with one worker every fiber does.

To have it otherwise, for all or as an option of `runevm`: the kinds are there
(`IO_STAT` to `IO_SYMLINK`, `runtime/io_ops.h`), every backend does them and
`tests/runtime/io_test.c` holds them to it, but no primitive asks for one other
than `IO_OPEN`. A primitive that is to (`PATH_INT` and its neighbours, `p_posix_stat`,
`runtime/prims.c`) makes the operation and waits as `p_posix_fsync` does, in
place where `fiber_may_wait` says no or under `--slice`, and is given the
effect `Switches` in `src/isa/prims.sml`; what the ring has no operation for is an
`IO_CALL`. An option would be a word of the VM that they look at first.

*Coming back.* The fiber leaves the primitive's arguments and the operation's
record on its stack, in the state `FIBER_ASKS`. When the operation is over it
is made ready, and as its turn comes the same primitive is called again, on
the same arguments, with the record at hand (`fiber_answer`): what it makes
of the answer, its errors and its raises are then the ones of a call that did
not wait, in the fiber's own context. One that has to wait again does
(`PRIM_WAITS`), and the next fiber has its turn, in one loop however many do
(`comes_back`). `FIBER_ASKS` is no `FIBER_PARKED`: a value that is given to a
wait the fiber began before is kept beside it until it parks there.

*What a write keeps.* The bytes that did not go at once are copied to the
record, since a collection may move the string. A large object ([What C can hold](#what-c-can-hold))
is not copied: it never moves, so the system reads it, or a receive writes
it, where it lies, and the record holds it (`vm_hold`, `IoOp.pin`) by a handle
that keeps it alive, once for each operation, until that is over or its
cancellation is. While one is held `Runtime.share` leaves the object as it
is; no image is written while another fiber waits so. An array that is sent
so is sent as it is when the system takes it: what another fiber writes there
while the first waits may be what goes.

*What a read keeps* is its record, some 400 bytes, and nothing for the bytes
to come, however many it asks for: ten thousand connections that wait for a
message hold no buffers. The system puts the bytes into a buffer that is the
context's (a ring's), or says that they are there, and then the primitive reads
them itself (`IO_OR_READY`). `net_recv_vec`, `net_recvfrom_vec`, `posix_read`
and `file_read_vec` read into a block of C's stack or a buffer of malloc's, and
make their string of what came; `net_recv` reads into the program's array. So a
receive that waits holds a buffer only where the program made one, as
`recvArr`'s caller did, where all of a count is waited for (`NET_MSG_WAITALL`),
where the system writes as it waits, and that is Windows' pipes and consoles,
and with the backend `place`.

*Waiting for one of several.* `os_poll` asks for as many operations as it has
descriptors (`fiber_waits_any`). They are a group, one record that is never
submitted itself: the first that is over has the others cancelled, and once
none is under way the fiber is made ready. What is so of the descriptors by
then it asks the system once more, since another fiber may have taken what
there was, and waits again if there is nothing, until the time it was given
first. A poller of `NetSys` is a descriptor of the system's on Linux and waits
as one; elsewhere it is a list of sockets and waits as `os_poll` does. Where
the list changes, or a poller of either sort is closed, whoever waits for it
is sent to ask again (`fiber_asks_again`): it waits for the sockets that there
are now, or hears `EBADF`, though the poller's number is another's by then.

*What a helper does.* A name is looked up and a command run by a call that
may take long and tells nobody of its end, so a helper's thread makes it
([Helpers](#helpers)), on copies of its arguments. A fiber that is
interrupted leaves it there: the command runs on, and the answer is dropped
as it comes. An open and a lock are ended by the interrupt, or by a close of the
lock's descriptor, and the fiber hears how: where the open file or the lock was there
first it is the program's, and the interrupt is raised at the next poll; else nobody
has opened anything, and no lock comes later. On a system without the signal
for that ([Helpers](#helpers)) the call is left to its helper too, which closes the
file as it opens and gives the lock back as it comes, and that takes with it whatever
the program had locked of the same range before. An open first looks what is of the name, which costs a
program with fibers three calls of the system more, and one without them none.

*How many of them.* Of the calls that end by themselves -- a name, a ping -- helpers make 16
at once, and of those that may wait for what another is to do -- opens, locks, commands,
calls declared `RuneForeign.blocking` -- 256. The 257th waits in a line until one of
those is over. Where they all wait for something that only it would bring, a
program so made stands still, as it would with 256 threads. Where the system
gives no thread for one more while every helper is in such a call, that one
fails with `ENOMEM`, since nothing says that any of those ends; one that ends
by itself is made in place then. `system` waits for its child in the helper,
so a `waitpid` of any child, in another fiber, may take that child's status
from it, as it may from a thread of a C program; and while a command runs the
process ignores the user's interrupt, as `system` has it.

*Standing in a line.* What a fiber waits for is not always an operation of
its own: the reads and writes of a file are the file's, and several fibers
wait for one of them. Such a fiber stands in a line (`FiberLine`, `fiber_waits_in`),
each with a mark that says how much it waits for, and whoever hears that so
much is done sends it on (`fiber_line_over`), its error in the fiber's
`io_errno`. It is in the state `FIBER_ASKS` like the others and its
primitive is called again, without a record. An interrupt takes it out of
the line, and of what it waited for nothing is undone.

*Hearing of it.* Where no fiber is ready the worker sleeps in the context
until something is over, a time has come or somebody wakes it. While fibers
are ready it looks there once in 61 turns (`FIBER_LOOK`), which compiled code
counts as it switches by itself, each turn once, so that every engine looks at
the same ones, and at the end of each quantum, whether another fiber is ready
or not; and never where nothing is waited for, unless there are several workers,
each of which looks for the user's interrupt then too ([Interrupts and
fibers](#interrupts-and-fibers)). Where no turn ends by itself
(`--quantum=0`, `--slice=0`) a fiber that runs on looks at nothing: the
operations go on, but nobody hears of their ends before it yields, parks, waits
or ends.

*An interrupt* that comes while every fiber waits, or that no poll has taken
when the last of them begins to, goes to the fiber that asked for it: its wait
is over, its operation cancelled, and `Interrupt` raised where it waited, also where a
deadlock would be told otherwise. What the operation did before that is not
lost: a read that has its bytes gives them, a write of which some has gone
says how much, and the interrupt is raised at the next poll. What `print`
or an output of a stream gave its file before it waited is the file's, and is
written though the fiber is interrupted ([The files](#the-files)). An alarm goes to
its fiber the same way, whether that runs, is ready or waits.

*In a child of `fork`* there is the fiber that called it, which waits for
nothing, and none of the operations, which the parent has. An alarm is not
inherited, as POSIX has it. The monitor, and the other workers, are there again from the
child's first spawn or alarm on (`begins`): an alarm of its one fiber interrupts that though it
computes (`tests/fibers/childalarm.sml`). Where no turn ends by itself (`--quantum=0`,
`--slice=0`) a fiber that computes hears of its alarm where it next waits or gives way.

*Which backend.* The first that the system gives of `runtime/io_ops.h`'s
list, or the one that `runevm --io=NAME` or, where that is not said, the
variable `RUNEVM_IO` names: `uring` and `epoll` on Linux, `port` on Windows,
`place` where a system has no other. A native executable takes the option in
`RUNEVM_OPTIONS`. A backend that is named is made as the program starts, and
where it is not to be had the program does not run: `runevm: --io=uring: not
to be had here:` with the system's reason, or, of a name the system does not
have, those it has; exit status 2. Without a name the context is made when
the first fiber waits, and what one backend is refused the next serves.
`runevm --stats` says which it was, on a line `runevm: operations that wait:`,
as `_prim "rt_io_backend"` does a test.

## Workers

`runevm --workers=N` runs the fibers of a program on N *workers*, threads of
the system that each have a `VM` of their own over the one `VMShared`
(`runtime/world.h`, `runtime/world.c`).
They have one heap and one table of files, and each has queues of its own for
the fibers that are ready ([The scheduler's queues](#the-schedulers-queues)). `--workers=processors` is
as many as `Runtime.processors` says ([The machine](#the-machine)), and at
most 256; with `--processors=cores` beside it, one for each core. Without the option,
or with 1, there is one worker and none of what follows: no thread is started,
no lock is taken, and the loops are others (below). One is the default, since a
program without fibers mostly loses by more: with sixteen, on a machine of eight
cores, it takes 7% more time at the median where it is strict and 28% where it is
lazy, and some tens of MB more, while fibers that compute beside each other end
three to nine times as soon. The threads begin at the
program's first spawn, or before it at the first collection that is large
enough for them to help with ([A minor collection by
several](#a-minor-collection-by-several)).

The system puts a worker's thread where it likes and moves it. `--bind=KIND`
holds each to one group of the machine's instead, of a kind that
`bin/rune-topology` names ([The topology](#the-topology)): `pu` for a hardware
thread, `core`, `l3`, `node` and so on. Worker after worker has the group of
the next hardware thread, the first usable one of every core before any core's
second, so that 8 workers on 8 cores of two threads have a core each, by `pu`
and by `core`. A group is what of it the program may use. Held so are the
workers' threads alone: the runtime's others, the thread that a fiber has for
its own ([A fiber of one thread](#a-fiber-of-one-thread)), the child of a fork
until it spawns, and every program that is started have all that the program
was given. A system that holds no thread so, a kind that this machine is not
divided by and a program of one worker are refused at the start, in words and
with status 2. The setting is there to be measured with: nothing has shown yet
where it helps, and a worker that is held to a core waits there for whoever
else has it.

**What a program sees.** `Fiber.workers ()` is N. Two fibers may run at the
same time, so that everything two fibers do to one cell holds as the
[Atomic](lib/basis/sig/ATOMIC.md) structure says, and nothing else: `r := !r + 1` in two
fibers may lose one of the two, which one worker shows only at a turn between
them. A load and a store of a cell are of a whole value, and what an object
held when its address was stored is there for whoever loads that address. Which fiber runs when is
different in every run.

**What runs so.** Every engine of `runevm`: the interpreter, the JIT with all
its options ([Compiled code](#compiled-code)) and native code made ahead of
time. Refused at the start, by a line that names it and status 2, are
`--slice`, `--trace`, `--copies`, `--nursery 0` and
`--resume`; and the VMs that have no fibers. It is x86-64's. The debugger of the
REPL is not to be had, as in a run with native code: its loop is one worker's.

### The stop

A collection, and whatever else needs the whole program to stand still,
*stops the world*: `world_stop`, and `world_go` when it is done. A worker is
*outside* where the others may do what they like with the heap and with its
`VM`, and says so in a word of its own (`Worker.outside`): at a poll where it
was asked, asleep with no fiber to run, waiting for a lock of the runtime's,
[in C](#in-c). Everywhere else it is inside,
and a stop waits for it. Three places take a worker out where a stop is asked for:

* **a poll** ([Turns](#turns)), whose word the request is a bit of
  (`INTERRUPT_STOP`), so that no loop has a test more. The worker goes on at the
  same instruction and has the same fiber: a stop is no turn, and raises
  nothing;
* **an allocation**, where the worker's piece of the nursery has no room left.
  No fiber gives way there and no interrupt is raised, but objects move: what
  C holds of the heap across an allocation is on the stack or a root, as ever,
  whether the collection is this worker's or another's;
* **the entry of a primitive that touches more than the heap**, which takes
  the runtime's lock (below) and is outside while it waits for it.

The request and the word are Dekker's: each side writes its own, then reads the other's, with a
full barrier between. That and four rules more are what keeps a worker from
running in a stopped world, and a stop from waiting for ever; each was left
out of a model once and found (`tests/concurrency/models/Stop.tla`), stands in
a comment of `world.c` where it is kept, and has a test that forces the
schedule the model found (`tests/runtime/stop_test.c`,
`concurrency/directed/stop`) and a mutant that must fail it
(`concurrency/mutants/stop-*`). Who asks for a stop while another holds the
world waits outside, and then looks again whether it still needs one: two workers whose
nurseries are full make one collection.

What a stop does for the others while they stand -- each one's context saved in its
fiber's struct, so that the collector finds every stack where it finds those
of the fibers that wait; that context loaded again, which may have moved; the copies in
its `View` and its room to allocate made again -- is done before the request
is taken back.
Who stopped the world goes on as it lets it go and is not outside in
between: what it made under its stop, a large object with no header yet, is
its own until its next poll.

### A minor collection by several

A stop costs every worker what the collection in it lasts, so that a worker
that stands there copies too (`runtime/gc/minor_many.c`; what a collector is
and how the others are asked for, `runtime/gc/collectors.c`). Who stopped the
world begins alone, on its own stack, the globals, the constants and the
handles, and lets others in once they are worth their waking: when it has
copied `--gc-share` bytes, 131,072 unless it is told otherwise, or at once
where the last minor collection copied as many. Let in are the workers that
wait for the stop's end, `--gc-workers` at most with the one that began; the
thread sleeps there, but for the first 50 microseconds, since a thread that
has to be woken comes some 50 to 150 microseconds later, in which one alone
copies 100 KB or so. Who comes when nothing is left goes back to sleep, and is
not waited for. Nobody is let in who is in C; nor the thread that a fiber has
for its own ([A fiber of one thread](#a-fiber-of-one-thread)); nor anybody once
the program has ended.

A worker that sleeps in its context for want of work does not come to the
gate, and to wake it costs the one that does it a call of the system for each.
It is let in as well where there is eight times as much to do (`WAKES_FROM`),
1 MiB unless `--gc-share` says otherwise: its context is asked for its thread
(`io_ask`), which copies as the others do and sleeps on, until the time it
slept to before (`world_rests`). The scheduler has it among those who sleep
all the while and hears nothing of it, and what is sent to it meanwhile, or
becomes ready for it, it finds as it comes back from the collection. Where
nobody else could come at all the one that began stays alone until then. So
the small collections of one fiber that works while all the others wait are
its own worker's, as in a program of one, and its large ones are everybody's.

A program that has spawned nothing has large collections too, a compiler's for
one. The first of them begins the threads of the workers that it may let in,
which wait for the next such collection, or for the first spawn, after which
they are workers as they would have been. Until then they hold every signal
back, so that the program's own thread hears what is sent to the process; and
what the program sets of a thread before its first spawn, the rounding of
reals, they take over then. Where the system gives no thread the collection
does without, and none is asked for again before the first spawn, which needs
them.

The rest of the roots are cut into pieces that each collector takes one of
after another: the stacks of the fibers that ran since the last minor
collection, a chunk's dirty cards, 4,096 fields of a large object that was
made since. What a collector copies it scans itself, the last first, and when
some other has nothing left it gives it the older half of what it has still to
scan, 256 objects at most. An object that two of them reach is copied by both
and is the copy of the one that is first to swap its address into the object's
header; the other's room is used for its next copy. Each places its copies in
blocks of its own, so that a program's memory has a hole and an overflow block
more for each worker that ever helped, 64 KiB at most; blocks and large
objects are had under the heap's lock. What of this one collector does and
another reads, and how it is ordered, is in `runtime/gc/together.h`, which
GenMC is asked about as it stands ([testing.md](testing.md), *GenMC*).

A collector that finds no memory ends the program with the message that one
alone gives, in the thread of who stopped the world, once the others have left
off. In the old space of `--gc low-pause`, which has no holes, each has a block of
32 KiB of every size class it copies to; at the end those who were let in give
theirs back to the class, or a program would keep that many blocks half empty
for each worker that ever helped. A collection of any other old space
(`--old-space`) is one worker's. With `--gc-share=0` others are asked
to every collection, and those that wait already are awaited before it
goes on, as under `--gc-stress`: for tests, since where there is little to
copy one has done it all before another is there.

### A full collection by several

A full collection is done by the same collectors in the same way
(`runtime/gc/mark_many.c`), inside the stop: what is reached of the nursery is
copied as in a minor one, and what is old is marked where it is, but for the
objects of the sparsest blocks, which are copied too, each into a block of its
collector's, and by the same swap of their first word. A mark is a bit of a
word that has the bits of 64, and an object is the collector's whose atomic or
set it, which then scans it; a large object, a global, the table of a
function's globals and the stack of a fiber are the one's who first exchanged
the number that says that they have been seen. Beside objects a collector may
have to scan the stack of a fiber, and a part of a long object, of 4,096 fields
at most where others are there: both are given away as an object is.

An atomic or takes the time of some twenty other instructions, about a quarter
of what marking an object takes in all, so one that is alone sets the bits by
plain stores. It is alone until it asks for the others, which it does before it
marks anything where the last full collection left `--gc-share` bytes or more,
or where they are asked for in any case, and otherwise as soon as it has marked
and copied so many itself; and of those who sleep for want of work from eight
times as many on, as in a minor collection. From then on every mark is an atomic one, whether
anybody came or not. A program of one worker has a marking loop of its own
(`runtime/gc/mark.c`), with nothing of this in it.

Where the globals are kept by the CAF tables ([The roots](#the-roots)) the
closures that the frames hold come last, after everything else. So the marking
has rounds: in the first every collector sets the closures that it finds in
frames aside, and once nothing is left, and all who joined have come to the
end, the first of them takes those whose function's table nothing else has
taken and begins another round from them, until a round brings no more. Who
joins late waits for the next round, or for the end. The one table that the
collectors make together, of where in a function's code a frame waits, is under
a lock of its own (`World.tables`), which nobody holds while it marks.

One worker does the rest: it chooses the blocks that are to be empty and clears
the marks before, and afterwards it sweeps the lines and the large objects, and
lets go of the fibers that nothing names.

### A cycle among several

A cycle of `--gc low-pause` has to know what stores take out of old objects
while it marks. Every worker writes just that into a log of its own (`VM.log`,
256 words), whether a cycle marks or not, so that compiled code has one form of
the store. What a worker writes down for the cycle between two stops is:

* **What it stores over.** Before a minor collection copies, all logs are read,
  and what they name of the old space is marked as if it had been reached; what
  they name of the nursery is newer than the snapshot. A log that is full before
  the next stop is put by in the worker's own memory (`Worker.handed`); without
  a cycle it begins again.
* **The stack of a fiber that it is to run**, or that it is to write to, and
  that nobody has walked for the cycle yet: every slot goes into the log, as if
  the worker had stored over all of them, and where the globals are kept by the
  CAF tables the number of each frame's function, whose table is then taken
  whole.
* **The name of a fiber that it makes ready** (`Worker.named`), or whose name it
  writes over in a suspension. The next stop puts these with what is to be
  marked. A cycle that ended before the fiber runs would find it neither parked
  nor marked.
* **The code of a suspension that goes**, where the globals are kept by the CAF
  tables: the number of its function, which no pointer can be taken for. Such a
  store compiled code leaves to C while a cycle marks, as with one worker.

What several collectors promote while a cycle marks gets the cycle's mark as it
is copied, each block's by the one collector that fills it. With `--gc-verify`
all that the marked objects reach as the cycle begins is written down, and each
of these must have its mark as it ends; not in a program with suspensions, where
a collection need not follow a pointer that it takes a shortcut past.

The marking is done between the stops (`runtime/gc/beside.c`). A cycle begins in
the stop of a minor collection, which marks what the roots reach at once, and
what is still to be scanned lies in one pool, under the heap's lock, and so do
the fibers whose stacks are to be walked. A worker that marks takes 256 objects
of it, or 16 fibers, scans them and what they lead to, gives the older half of
what it has back once that is more than 1,024, and gives back all that is left
when it leaves off, which it does as soon as a stop is asked for: it looks
between two objects, and between two parts of a long one, of 512 fields. So in
every stop all that is left is in the pool, and that is how the end is found: no
worker has to find out, while others run, whether all of them are done. The next
stop reads the logs, marks what they name and, where 256 objects or fewer are
left, what those lead to, up to 64 KiB, and ends the cycle where that was all.

Two kinds of worker mark:

* **One that has nothing to do**, before it goes to sleep, 64 KiB at a time, and
  between two times it looks whether something has come for it. One that sleeps
  already is woken where a stop leaves something in the pool (`cycle_wakes`),
  one for every 256 objects.
* **One that runs fibers**, each time its piece of the nursery is full: as many
  bytes as the cycle's pace asks for those that it has allocated, the pace that
  a slice has in a program of one worker, and those that it has not got to
  before. So where no worker is ever idle the marking still stays ahead of what
  promotion fills. It is the fiber's own time, a few milliseconds at most
  (`CYCLE_PAYS`), and no other worker waits for it.

What is marked meanwhile does not move and is not freed, but fibers write to it:
a cell, an element of an array, a suspension that is evaluated. A marker reads a
field once. It finds what was there as the cycle began, or something newer, and
then what was there is in the log of the worker that wrote over it. Of a
suspension the first field is a function's index, a fiber's name or the value,
as its header says: a marker takes it for one of them only where the header,
read again after it, is the same. While the evaluator asks whether anybody waits
the header says that the value is about to come; where somebody does wait, the
field is his name all the same, and the marker takes it, since the evaluator may
come by the scheduler's lock, with which it wakes him, only after the cycle's
end. What is newer than the snapshot is young, and passed by, or was marked
where it was placed. A mark is set as in a full collection by several, by an
atomic or and by who is first.

The stack of a fiber that does not run is as it was when the cycle began, and it
is walked between the stops too, by whoever marks and comes to the fiber's name:
a stop is not the longer for a hundred thousand fibers that wait. The begin's
stop walks the stacks of the fibers that run, one for each worker, and only
names those that are ready or wait for a time. A walk has to be over before the
fiber runs or is given anything on its stack, so it is claimed, by a
compare-and-swap of the number that says which cycle has the stack
(`Fiber.epoch`): one more than the cycle's own while somebody walks it, and the
cycle's own after. Who marks leaves a stack that another has claimed; the worker
that is to run the fiber claims it as well, and puts it into its log, or waits
for the one who walks it, which is as long as that stack takes. A walk is made
in a VM of its own (`Worker.looks`), for the worker's may be in the middle of an
instruction of its own fiber's, and it does not end where a stop is asked for,
so that in a stop nobody is at one.

Where a cycle has to end at once, since the heap has reached its size or the
program asks for a full collection, those who wait for the stop's end mark what
it has left with the one that began it, until the pool is empty and nobody has
anything in hand. No full collection follows because the heap was full: what was
promoted since the cycle began is counted as live, however much of it is garbage
by then, and the heap is made as large as that asks for. Where the marking is
late every time the heap comes to four times what is live, and not to twice as
much; in so large a heap it is not late. A full collection follows where
`--heap-limit` leaves no room for that, or a limit is armed that the program is
to be told of (*Limits a program catches*).

Under `--gc-stress-cycles` a stop marks a few objects as well, and a worker as
few at a time, so that a cycle lies across many stops. `--stats` says how many
bytes were marked beside the fibers, and in how many parts; the collector's log
has only what a stop did.

### What a cycle among several costs

A cycle takes marking out of the stops and has it done beside the fibers, on
the time of the workers. Seven programs with `--workers=4 --gc low-pause`, each
48 times in turn with the VMs compared, on a machine of 16 hardware threads that
did nothing else (2026-12-30, medians, in milliseconds). *Stop* is the VM that
makes a full collection in a stop of all workers instead (fc08819893), *cycle*
the one that marks beside them, and *one* the cycle of `--workers=1`:

| Program | Longest pause: stop | cycle | one | Stood in all: stop | cycle | Wall: stop | cycle | Cycle over stop |
|---|---|---|---|---|---|---|---|---|
| 17 MB live, replaced by 8 fibers | 4.6 | 4.6 | 1.6 | 141 | 57 | 345 | 295 | 0.86 |
| 67 MB live, the same | 13.9 | 8.7 | 2.0 | 337 | 245 | 745 | 822 | 1.10 |
| 8 windows of 64,000 cells | 2.8 | 2.9 | 1.6 | 75 | 65 | 154 | 155 | 1.01 |
| `task-mapreduce` | 15.2 | 10.6 | 1.9 | 37 | 30 | 106 | 132 | 1.25 |
| `msort-list` | 12.5 | 12.3 | 1.8 | 113 | 84 | 204 | 209 | 1.02 |
| a pipeline of 16 stages | 5.4 | 4.7 | 1.3 | 77 | 63 | 137 | 148 | 1.08 |
| the first, beside 100,000 fibers that wait | 48.5 | 28.4 | 9.1 | 145 | 98 | 1331 | 1265 | 0.95 |

So the programs stand still for less time, by 13 to 60 percent, and no longest
pause is longer by more than its noise. (The first two programs are
`tests/fibers/replaced.sml`, but for what the nodes hold.) What is left of the
longest pause is a minor collection's, whose nursery is 16 MiB where one
worker's is 1 MiB, or that of the program's first collection, which is a full
one: of the longest one of each run the cycle had less than 0.1 ms in the
median, but with the 100,000 fibers, each of which its end has to look at, 8 of
the 28 ms.

The price is wall time. What the workers mark they mark on the time of the
fibers that they would run, and where the stops do not get shorter by as much
the program takes longer: up to a tenth here, but `task-mapreduce` a quarter. It
makes its data before its first spawn, when no other worker has begun, so the
one that runs marks 33 MB nearly alone, and at once, for its heap has little
room left. Against the low-pause collector from before its full collections were
made faster too (0c63e0bc8d) the wall time is, in the table's order, 0.86, 1.10,
1.00, 0.88, 0.97, 1.11 and 0.97. `--gc throughput`, the default, has no cycles
and pays none of this.

### In C

A stop does not wait for a worker that is *in C*: in a call of the system's that
may wait for the disk or longer, or in long arithmetic on numbers that were
copied out of the heap. A primitive says so round the call alone, and touches no value and
nothing of the `VM` in it; as it comes back it waits for the end of a stop
that stands. The stop may have been a collection's: an address of the heap that
was taken before is not used in the call, nor after it, by the primitive or by
any C between the primitive and the call. A string that is written is copied
first, or, where it is a large object, held where it lies (`keep`,
`runtime/files.c`; `vm_hold`); every other primitive has copied what it gives
to C, and asks for its arguments again where it goes on with them.

That rule is held by `--gc-stress N`: a worker that goes into C, that waits for
what another's context may bring, that asks for the scheduler's lock, or that
stops the world makes a collection itself each *N*th time, whatever the other
workers do just then, and the bytes that a minor collection leaves behind are
overwritten. A primitive that keeps an address across is wrong then every time
that the address was a young object's, as one that keeps it across an allocation
is.

* `IN_C` keeps the locks that the worker has: a product or a quotient of
  `IntInf` numbers from some ten microseconds on, the next name of a directory,
  whose place the scheduler's lock covers, a call of foreign code, which has a lock of its own.
* `IN_C_LONG` gives the scheduler's back for the time: a path that is opened or asked
  after, a descriptor that is read or written, a command's end that is waited for. What
  such a call waits for may be another fiber's doing -- a FIFO opened at one end waits for the other's opener
  -- and that fiber needs the lock.
* `IN_FILE` (`runtime/files.c`) gives it back too, for a file of the VM's table. The file is
  the worker's until it is back (`OpenFile.busy`), and who comes to it meanwhile waits
  for that before he looks at anything of it. So what a primitive does to
  a file is one thing for whoever else uses it, though it take several calls. The
  program may end meanwhile, by another worker: then what this one was to do with the file is done to its
  end before it retires, and who ends the program waits for that where the file is no pipe, so that
  what was given to a file is there, and once.

A program of one worker is never in C, and these cost it a question.

### Compiled code

There is one JIT for the program: one region of code, one table of what each
function's code is, and code that is any worker's (`runtime/register/jit.h`;
runtime/register/README.md, *Several workers*). What of it several may come to
at once is little.

* **A compile** is one worker's, by a lock that nobody waits for
  (`JitProgram.compiling`): who comes to a function's threshold while another
  compiles, that function or any, goes on in the interpreter, and asks again
  at the next call. So a function is compiled once, however many come to its
  threshold together. A compile has no place at which its worker may be stopped: in a stop
  nobody has that lock, and every table is whole. It is the last of the locks, and who has it
  takes no other, but where the code's pages are mapped once
  (`--jit-region=once`, and Windows where it gives no second view): there who compiles
  stops the world first, since the pages it writes are not executable meanwhile.
* **What is read while a compile writes it** is written before it is counted
  or named: the code before its entry, a place in a table before the number of
  places. A table that is full is copied, and the old one kept until the
  program's end, for who still reads it.
* **The counters** by which a function comes to its threshold are plain words:
  two workers that count at the same moment may count one.
* **Code that is taken away** (`--jit-stress`, a unit that brings the first
  suspensions) is taken away in a stop: every frame that returns into it
  returns to the interpreter from then on, on every stack. A worker that was stopped in the
  middle of it goes on in it, and in the code that it jumps to, until it returns to such a frame. So
  the code itself stays, with what the collector asks of it, until the program's end.
* **In a stop** a worker in compiled code is at a poll, at an allocation or in
  a primitive, as an interpreted one, and what of its frame is live is what the code
  said last (`VM.top_live`).

The child of a fork has the code, which is its parent's until it writes some
(`jit-fork-copy`), its tables and the lock, free: the world stands as a process forks, so that nobody
compiles (`tests/fibers/forkers.sml`).

### What needs the world still

Beside a collection, each of these stops the world, does its work and lets it
go, or does not come back:

* **the end of the program** ([its end](#which-fiber-runs-and-how-the-program-ends));
* `Runtime.collect` and `Runtime.share`;
* **a fork.** The other workers are asked out of their contexts too, asleep or
  at work there, since a fork copies those as they are (`world_quiet`). In the
  child of a system's fork the worker that called it is the program's first;
  the others have no fiber and no context, and are outside, though one of them
  said otherwise as the fork was made: who comes back from C says that it is
  inside before it looks whether a stop stands. Their threads begin again with
  the child's next spawn, as many as the parent had. The JIT's tables are whole
  there and its lock is free ([Compiled code](#compiled-code)). The child of a fork by
  image (`--emulate-fork`) is another process, and has one worker;
* **a program executed in place of this one** (`Posix.Process.exec`), whose
  system would else end the other threads in the middle of a write;
* **an image written** (`Runtime.save`), which has the fiber that asks for it,
  as from one worker, and nothing of the workers: it is started again on as
  many as `runevm --restore FILE --workers=N` says;
* **an image taken** (`Runtime.restore`), whose world has the workers of the
  one it replaces;
* **a unit loaded** (`Runtime.load`, `rt_link`), which makes the program's code, its
  constants and its globals longer and may move the last two: each worker's copies of
  where they lie are made again. The code has a range of addresses of its own and
  stays where it is, since a worker in the middle of an instruction, where it made
  an object, reads on in it. The unit's top level then runs in its fiber,
  beside the others;
* **a module loaded again** (`Dynamic.reload`): its slots are set while no
  other fiber runs (`rt_alone`), so that who reads two of them sees those of
  one module.

### What the workers share

* **The nursery** is one range for all, N times what one worker has
  (`--nursery`, `--nursery-max`), drawn in pieces: a sixteenth of a worker's share each,
  at least 32 KiB (`--nursery-piece`). A worker takes its next piece without a
  lock, and a minor collection is due when there is none left. `heap_is_young`
  asks of the whole range, since a pointer into another's piece is young too.
* **The heap's lock** (`heap_take`) covers what is taken from the old space
  while the program runs: the large objects and the count of what they hold.
* **The scheduler's lock** (`world_take`) covers the rest: the
  operations and the times under way, the files. A worker takes it
  for every primitive of the class *System* ([bytecode.md](bytecode.md)) but
  those that ask only the worker, its fiber or the system, and holds it to
  the primitive's end, but for the calls in C that give it back (above). So two workers write to
  the standard output one after the other, and two `print`s are never mixed. What a program does most
  often goes without it: what follows here is what does.
* **The waits** need no lock (`runtime/parking.h`). Three may end a fiber's
  wait -- who gives it a value, who interrupts it, the time until which it waits --
  and a fourth, the fiber, may leave it for another. Whoever takes the fiber's
  name out of the wait's object, by one exchange, has ended it, and the
  others find it over. Whether the fiber is to be made ready is said in a second word,
  `Fiber.permit`, by one exchange each: the fiber says that it parks, who gives a value
  that it is there, and who comes second sees the first. So a value that comes before the park
  costs no switch, and who gives one never waits. An interrupt is left in the
  fiber (`Fiber.pending`), and then who left it looks whether the fiber is parked, as the fiber,
  once it has said that it parks, looks whether one is pending: not both can miss the other.
  A fiber's stack is its own: what it is given, or that it was cut, is left beside
  it, and it takes that as it comes back (`waited`, `runtime/fiber.c`), when it takes
  back its time too. A yield is the same without a wait. GenMC runs every order
  of these steps ([testing.md](testing.md)).
* **Suspensions** (`runtime/fiber.c`, *Suspensions among several workers*;
  `runtime/value.h`). The state of one is the low byte of its header's second half, and what is
  beside it the high one. Who enters a suspension claims it, by one compare-and-swap
  that puts `THUNK_HELD` beside its state, after everything that may have the
  `ENTER` begin again; who fails begins it again. The index of its function, in
  the first field, is read before that, and is one only if the claim is had: until
  then it may have become a name or the value. Its `BLACKHOLE` writes the
  evaluator's name into the first field, and then the state, held no more. A
  fiber that finds it so takes the scheduler's lock, puts `THUNK_WAITED` beside the
  state, has every other thread of the process do a fence (`world_fence`: `membarrier` on
  Linux, `FlushProcessWriteBuffers` on Windows, else a stop), and looks at the state again before it waits. `UPDATE`,
  and a raise that leaves the code, write another state (`THUNK_UPDATED`) and
  then look at the high byte: one of the two sees what the other wrote. So an
  evaluation that nobody waits for costs one locked instruction, its claim's, and takes no lock; and
  who waits, seldom, pays a system call. `UPDATE` then writes the value, and
  only then the kind that says it is there; one that has to take the lock writes
  that other state first as well, since who marks beside it would take the value for the
  evaluator's name ([A cycle among several](#a-cycle-among-several)). The chain of those that wait, the
  search for a ring and an interrupt that ends such a wait are the lock's.
  Compiled code does in line all that needs no lock and no wait, for a suspension of the
  nursery and for an old one, whose captures its `BLACKHOLE` puts in the worker's log
  before it writes the state behind which no collection follows them
  (`ms_log_captures`, [the register VM](../runtime/register/README.md), *Several workers*).
  A fiber that is in a callback of foreign code cannot give its worker away:
  it begins its `ENTER` again until the value is there, and that worker's processor is
  busy for as long. On one worker, where nobody else could evaluate it, that raises `Loop`;
  and so it does on several where the evaluator comes to call C, since it waits for the
  call that the callback is in (`world_calls`); where every other worker sleeps and nothing
  is to come from outside, so that only this fiber could give the evaluator what it waits for
  (`left_to_itself`); and where an interrupt is held back until the callback has returned.
  An evaluator that runs on for ever, for a ref that this fiber is to write, is waited
  for until then: Ctrl-C ends it.
  Lazy ML's suspensions, which have no `BLACKHOLE`, stay held from the claim to the
  `UPDATE`, which takes the lock; whose one is, is asked of the stacks in a
  stop, and in a callback it is run again. A program with such suspensions may have others
  that say `BLACKHOLE`, under the lock too: one that is about to (`Fiber.goes_under`), or whose code
  has not begun, since its call came to compile it (`at_start`), is
  not run again, but asked for again. A model has every order of these
  steps (`tests/concurrency/models/Claim.tla`), and each rule a mutant
  (`concurrency/mutants/claim-swap` and those beside it).
* **Foreign code** is called by one worker at a time, under a lock of its own
  (`world_foreign_take`), whose thread is the owner of the foreign context for as long
  ([ffi/callbacks.md](ffi/callbacks.md)): a library that was written for one thread
  has one at a time in it. A callback runs on the worker that made the call,
  and that lock is kept until the call has returned, but not the scheduler's: the other
  workers run on, whatever the call takes, until they want to call foreign code
  too. Who has the scheduler's lock and waits for this one gives that back
  meanwhile. A program that wants several calls at once declares them
  `RuneForeign.blocking`. Calls of one fiber may be
  made by different threads, one after another: a library that asks for one
  and the same thread is called by a fiber that is bound to one
  ([A fiber of one thread](#a-fiber-of-one-thread)). A blocking call is
  made by a helper's thread, one for each, and holds nobody up.
* **The fibers.** A spawn, a switch and an end touch nothing that all workers
  have, and take no lock, but for the program's first spawn and for the end of the
  fiber that the user's interrupt is for or that set the alarm. Another may interrupt a
  fiber by its name at the moment that it ends, when its place is soon the next
  one's: so who interrupts it holds the name for a few instructions, and the end
  waits for that (`runtime/parking.h`). Each worker counts the fibers it makes,
  ends and runs and what they wait for (`FiberCounts`,
  summed where somebody asks, `fibers_counted`), and has a few structs of fibers that ended
  for its next spawns, a list of the stacks that ran on it, and 64 numbers for fibers at a time.
  Structs go to and from the list that is all workers' 32 at a time, under a lock of
  their own for as long as that takes (`World.lists`), which covers the list of all
  fibers for who adds to it too, and the handles of objects that C keeps.
* **The contexts of what waits** ([Operations that wait](#operations-that-wait)): each
  worker has its own, and only its owner touches it, or, where that is in C for long, another in its
  place with the world stopped ([The watchdog](#the-watchdog)). Who wants something of an operation in
  another's -- a wait cut short, a descriptor closed -- asks that worker, by a poll or by waking it.
* **The limits a program catches** are armed for the program, once: of two
  fibers whose stacks pass the limit at the same time one is given the
  exception, and the other ends the program, as the second of two does on one worker.
* **The room of the heap** may be taken by another worker's fiber at any time. A
  read of a file that the heap cannot hold raises `Size` before it reads, or, where
  the room was there and is gone once it has read, after it, with the file put back
  where it was: a program sees the same.
* **The accesses.** A field, an element of an array and a cell are read and
  written through `value.h`'s functions, a word at a time, which make each a
  load or a store that the C compiler may not split, repeat or move over
  another. The three loops of a program of one worker (`interp.c`,
  `slice_loop.c`, `debug_loop.c`) are compiled with plain ones
  (`RUNE_ONE_WORKER`), so that one worker pays nothing; the loop of several is
  an instance of its own (`runtime/register/many_loop.c`).

### Which fiber runs, and how the program ends

**Which fiber runs** is said by [the scheduler's queues](#the-schedulers-queues). What the fiber that
runs makes ready is the worker's next; what the worker's context brings, and
a fiber that gave up its turn, go behind those that are ready; and at the end
of a quantum what has waited longest comes first. A fiber that waits is let go
of in one place, once its context is saved and its worker has none
(`next_among`, `runtime/fiber.c`): who wakes it before that puts it in no queue.
A worker with no fiber to run sleeps in its context, which it has before it
is told to: a message is kept there, and ends a sleep that begins later.

Where the quantum is over while the fiber has its mask on
([Interrupts](#interrupts)), as whoever has a lock of a library's does for a few
instructions, its turn ends as the mask goes, or, where it does not, a quantum later:
others may wait for that fiber, and run meanwhile on other workers. One worker ends the turn at once,
as its schedule is the same at every run (`--slice`).

A turn takes no lock but the queues' own. A look at the context, one for so many turns and at each
quantum's end, takes the scheduler's only where something is over there.

**A deadlock** is where all the workers sleep, no fiber is ready, nothing is
waited for outside, and the user's interrupt would wake none. The last to go to
sleep asks for it, and stops the world to be sure, since one that has heard
the last thing that was to come may not have made its fiber ready yet.

The monitor ([Turns](#turns)) asks every worker for a turn, rests while all
of them sleep, and sees to one that takes none ([The watchdog](#the-watchdog)).

**The end.** Whoever ends the program -- the first fiber by its return, or any by an exit or an
exception -- stops the world once more and takes it for itself: the others run no fiber
any more, and serve their contexts until the process is gone, so that what
was written still reaches its file. The fiber that such a worker ran is left in the middle of
what it did, and is a root to the last (`Worker.left`): a collection while the files are
written goes through its stack as through any (`tests/fibers/leftover.sml`).

### The watchdog

A worker that calls foreign code is in C until the call returns, and so is one
that waits for its turn to call it: neither runs a fiber, nor hears of
what the fibers wait for that ran on it before, nor gives those a turn that are
ready there. The runtime cannot know beforehand how long that is, so the monitor finds
it: it asks each worker for a turn each quantum, and one that has left two requests standing
and is outside, but not in its context, is *away*. Then another worker does for it what it
cannot (`world_watch`, `world_watched`, `runtime/world.c`), the first that comes by, or
one that sleeps, which is woken for it:

* what waits in its queues is everybody's (`sched_frees`);
* with the world stopped, so that it does not come back meanwhile, the other looks in its context
  (`io_look_for`): what is over there makes fibers ready, as the times do that
  have come; what others want ended there is given up, and a descriptor that is being
  closed let go of.

The first time that is done whatever there is to find; from then on, until the
worker is back, only where the monitor finds that its context has something (`io_comes`, which reads a word or
two that the kernel writes) or that the first of its times has come. So a worker that is away
costs a look each quantum, and a stop where something came. On Windows nothing can be read so
without taking what came, and it costs a stop each quantum.

io_uring brings what is over only in the thread that owns the ring, and takes what
is asked only from there. So where it has something the monitor sends that thread the
signal `SIGURG`, whose handler makes the one call of the kernel's that does both (`io_alerted`,
`sys_alert`): it touches nothing else, and nobody else is at the ring then but, it may be, who reads
what lies in it. With epoll and on Windows any thread may look, and no signal is
sent for this. `SIGURG` does nothing where nobody has asked for it, and is sent by the
kernel only for a socket's urgent data, to a process that asked for that. A program that has set it for itself
(`signal`, from foreign code) keeps it, and gets no such signal from here on: then what
comes for the fibers of a worker that is away waits, with io_uring, until it is back.
The runtime's own waits that every signal ends, where a fiber makes one in place -- `pause`, a key of
a terminal, what a line still has to send -- go on after this one (`poll_on`, `runtime/sys/sys_posix.c`),
unless it was sent for the user's interrupt (*Interrupts and fibers*).
The runtime has one more signal for itself, by which a helper hears that its
call is to end ([Helpers](#helpers)).

What a program sees of all this: a call that waits in foreign code and is not declared
`RuneForeign.blocking` leaves its processor idle for as long as it waits,
and the other workers go on with that worker's fibers, from two or three quanta (20 to 30 ms)
after it went. What comes for them after that is a quantum late, or two. And a call that a signal ends
may return early ([ffi/contracts.md](ffi/contracts.md)). A call declared so has none of
that. Where every worker is away nobody is left to look. `--quantum=0` starts no
monitor, and so no watchdog; and before the program's first spawn there is no other fiber.

`--stats` says how often one worker heard for another, how much that brought, and how many signals
were sent.

### A fiber of one thread

A fiber goes on wherever there is a worker for it, so foreign code that it calls before a
wait and after may run on two threads. Some code cannot bear that: a library that keeps
something for each thread, as OpenGL its current context, and one that has to be called on the
process's first thread, as those of windows and events on some systems. For it a fiber asks to
be *bound* (`Fiber.bound`, `fiber_bind`; `Fiber.bound` in `runtime/vm.h`), until the function that it gives is
done:

* **to the first thread** (`Main`), worker 0's. Other fibers run there too while the bound one
  waits, and those that wait in the worker's queues are stolen as ever.
* **to a thread of its own** (`Own`), where no other fiber comes. It is a worker's,
  with a `VM`, a context and a piece of the nursery, that stops and is stopped as all are, but
  the scheduler's queues do not know it (`world_lone`, `runtime/world.c`), and `Fiber.workers ()`
  does not count it. It begins with the binding and ends with it, once what the fiber left in its context is over; its
  `VM` is kept for the next. There are 256 at once at most.

A bound fiber that is ready is in none of the scheduler's queues, from which anybody might take it,
but in a list of its worker's (`Worker.bound`): whoever makes it ready puts it there by one
exchange, and tells the worker, which wakes if it sleeps and ends its turn if it runs another
fiber. Worker 0 looks there each time that it goes from one fiber to the next, before it asks the
queues, or after them where the one that it had was bound too: so neither kind keeps the other
waiting.

What a program sees: each switch to such a fiber and from it is the wake of another thread, some
tens of microseconds where a switch on a worker is a fraction of one. No fiber is bound that has not
asked, the program's first neither. Its calls of foreign code are made one at a time with all others,
but one that is declared `blocking` is made on its own thread, not a helper's, and beside the others'
([ffi/contracts.md](ffi/contracts.md)). A fiber that it spawns is bound to nothing; one that nobody can wake any more is
collected as any is, and its thread ends. The child of a fork has the thread that made it, which is its first and what its
fiber is bound to, whichever it was. An image keeps no binding, and `Runtime.restore` is refused inside one.

With one worker there is one thread, and a fiber that is bound is run as any other: `Main` is where it is
anyway, and `Own` keeps no other fiber away. A `blocking` call of such a fiber is made in line there, and all wait for it.

### What is counted, and the events

Each worker counts what it does; `--count`, `Runtime.stats` and the figures of
GMP and of the general path of calls are the sums, taken while the world
stands or once it has ended. `--stats` says beside them, for the stops of all
the workers and of each: how many it made, how long it waited until all the
others were outside, in all and at most, and how long the world stood; and how
often and how long the others waited for it; and what [the
queues](#the-schedulers-queues) did. A worker that was outside when it was
asked is not one that was waited for. Of [the minor
collections](#a-minor-collection-by-several), and in a line of its own of the full ones, it says to how many of them
others were asked, to how many any came and how many in all, how many came too
late, how many workers slept for want of work as others were asked, and how
many of them were woken for it, the threads among them that wait for the first
spawn; after what time the first came, in the mean and at most; how much of what was copied in
those, or marked, the others did; and how often one gave another work, and copied or
came to mark an object that another had copied or marked before.

`runevm --events FILE` writes what happens in each worker, and when, into a
buffer of the worker's own, without a lock (`runtime/events.h`), and all of
them into FILE in the order of time as the program ends: the first
16,777,216 of each worker, and how many came after. Without the option an event costs a look at
one word, and with it a program of one worker counts what it counts without.
Its times are the clock's and so another in every run. A program that is
replaced (`Posix.Process.exec`) writes nothing, nor does the child of a fork.
The first line has the format's number, how many workers there were, that of
each fiber with a thread of its own among them, and how many events were left
out; the second names the events and what each is about.

    # rune-events 1 workers=4 dropped=0
    # ns worker event: stop-asks, stop-answers, stop-sees worker, ...
    33124900 2 stop-asks
    33125100 0 stop-answers
    33125300 2 stop-sees 0

A line is the time in nanoseconds since the file was opened, the worker, the
event, and what it is about. A fiber goes by its number, 0 the program's first
and the others in the order in which they were spawned, where one worker spawned them:
of several, each has 64 numbers at a time. Lines of one time, which
a clock with steps of 100 ns gives to what several workers do one after the
other, are in the order of the workers and not of what came first.

| Event | What has happened |
|---|---|
| `stop-asks` | the worker is to stop the world: from here on the others are asked |
| `stop-answers` | a worker that was inside has found that, and is outside next |
| `stop-sees K` | who asked has seen that worker K is outside. The time from `stop-asks` is the time to stop of that worker |
| `stop-stands`, `stop-ends` | all are outside; they go on |
| `collects`, `collected PASS BYTES` | a pass of the collector (`minor`, `full`, or a `mark`ing slice), and the bytes in the heap after it. It is written by the worker that stopped the world, and who helped by nobody |
| `spawns F`, `ends F` | a fiber is made, and is over |
| `ready F` | it may run: it was made, or what it waited for is there, or its turn is over |
| `steals F K` | the worker had none, and takes F out of the queues of worker K, and with it perhaps half of what waits there |
| `runs F`, `leaves F STATE` | the worker runs it, and does no more: it is `ready` again, `yields`, is `parked` in a wait, `waits` for a suspension, `asks` for something outside the program or `pauses` until an interrupt |
| `sleeps`, `wakes` | the worker has no fiber to run |
| `hears K N` | it has looked in the context of worker K, which is in C for long, and N things were over there ([The watchdog](#the-watchdog)) |
| `submits OP`, `completes OP` | an operation is given to the system, and is over (`read`, `accept`, ...; `runtime/io_ops.h`). A time that a fiber waits for is none: it shows as `leaves F asks` and `ready F` |

A program of one worker has the same events but those of a stop, `steals` and
`hears`. While they are written compiled code of one worker switches fibers in C
and not in line, or it would say nothing of it.

## Interrupts

The user's interrupt -- Ctrl-C at a terminal, `SIGINT`, Ctrl-C or
Ctrl-Break at a Windows console -- ends a program, as the system does with
any process, until the program calls `Runtime.catchInterrupt ()`. From then
on it raises `SML90.Interrupt` in the fiber that called that last ([Interrupts
and fibers](#interrupts-and-fibers)):

* the system layer's handler (`sys_interrupt_catch`, behind
  `runtime/sys/sys.h`) sets a flag of the VM, `VM.interrupt`, the first
  worker's where there are several, and wakes a
  worker that sleeps in its context (`fiber_interrupted`, `io_wake`; [What
  fibers wait for outside](#what-fibers-wait-for-outside)), and does
  nothing else; on Windows it runs on a thread of its own;
* the VM looks at the flag -- *polls* -- at a jump back, the end of a
  loop's body, and at a call, before either does anything: in the register
  loop and the stack loop (`POLL`, in the bodies of `src/isa/regs.sml` and
  `src/isa/stack.sml`), and in the code the JIT makes, a compare and a
  branch to a slow path (`SLOW_INTERRUPT`, `runtime/register/jit/compile.c`);
  in the code `rune --native` makes (`lib/native`), a call's room check and
  an allocation's limit, both of which the flag's setter makes 0
  (`VM.stack_room`, `VM.alloc_limit`), and the same compare at a jump back -- a self
  tail call's too -- that a run could take again and again without a call
  or an allocation (`nat_h_poll`, `runtime/register/jit/aot.c`;
  `runtime/register/README.md`, *Native code made ahead of time*); but in a
  program made for fibers ([native.md](native.md), *Fibers*) an allocation is
  no poll, and a jump back is one unless a call comes before it.
  Every run that does not end does one of these without end, so every one
  is interrupted;
* a poll that finds the flag set clears it and raises the exception at that
  instruction, as `RAISE` raises one (`vm_interrupt`): the handlers, the
  frames and `Runtime.trace` are what they would be, and the code of a
  handler finds what it needs where `RAISE` leaves it -- a jump back is a
  point where the innermost handler of its function installed there may be
  entered, as a call is (`runtime/register/live.c`);
* a read from a terminal that the interrupt cuts short -- the REPL's
  prompt -- raises it too, in the primitive: a terminal is read through
  `poll` first, which a signal ends whatever `SA_RESTART` says, and the
  read is begun again where the interrupt is masked. `OS.IO.poll` ended by
  it raises it the same way, so that a program that waits for several
  descriptors can be interrupted, and so do the waits of `NetSys` (`wait`,
  `Poller.wait`); masked, they wait on for the time that is left. Windows,
  where no signal ends `WSAPoll`, waits in slices of 50 ms while the
  interrupt is caught. Every other call into the system is begun again,
  as before, and the interrupt waits for the next poll, but where a fiber waits
  for it (below); a primitive that is
  running finishes first, but `=`, whose walk is one primitive and may be long:
  it reads the flag every 2^16 steps and, finding it set and not masked, gives
  up, and the primitive raises it (`values_equal`, [bytecode.md](bytecode.md));
* `Runtime.maskInterrupt true` defers it in the fiber that says so: the flag
  stays set and its polls
  leave it, until `Runtime.maskInterrupt false`, which raises it as it
  returns. A section that an interrupt must not cut in two -- what HOL4's
  `Thread_Attributes.uninterruptible` asks for -- masks it;
* `TextIO`, `BinIO` and the other streams pass it on as it is, not as the
  cause of `IO.Io` as they do what a reader raises, since it is the
  program's and not the reader's (`rt_interrupt_is`,
  `lib/basis/streamio_fn.sml`);
* an image keeps the exception and the mask, and the world started from it
  catches the interrupt again, at the flag of the VM that runs it, where the
  image's fiber is the one it was for;
* on Windows, where one process has no signal to send another, a program
  that catches the interrupt also watches, on a thread, the events that
  the variables `RUNE_INTERRUPT_EVENT` and `JPY_INTERRUPT_EVENT` name by
  their handles' numbers: one set is the user's interrupt, as Ctrl-C is.
  A number that is no handle of the process -- a variable a parent passed
  on without the handle -- is passed over. The REPL's fronts give their
  engine one (`RuneRuntime.interruptEvent`, `setInterrupt`;
  `src/front/engine.sml`), and Jupyter gives its kernel one, which the
  kernel keeps from its engine.

Uncaught, it ends the program as any exception does:
`runevm: uncaught exception Interrupt`, status 1. A process started with
the interrupt ignored, as a shell without job control starts one in the
background, catches it all the same, since the program asked.

The REPL catches it ([repl.md](repl.md), *Interrupts*). `tests/lang`'s
`rt.interrupt_self` and `rt.save_interrupt` interrupt themselves with
`Posix.Process.kill`, which on Windows sets the flag where the program
catches the interrupt, as Ctrl-C does; `tests/repl/interrupt.in` sends the
REPL `SIGINT` while a declaration loops.

The flag has five bits: 1 the user's interrupt, which the system layer's
handler writes and the reads of a terminal look at; 2 the debugger's
(*The debugger*), which only makes compiled code leave for the interpreter
at its next poll; 4, that something waits in the running fiber for a poll of
its -- a limit the program catches (*Limits a program catches*), an
interrupt that was given to it, or a wait that a primitive `print` left to it --, which
makes the polls go to their slow paths; 8, the monitor's, that the fiber's turn
is over ([Turns](#turns)), and 16, another worker's, that it stops the world or
has put an interrupt into the fiber that runs here ([The stop](#the-stop)),
neither of which a mask holds.
Handlers and other threads write the flag too, so it is changed a bit at a time
(`vm_interrupt_bits`), and whoever takes a request clears its bit before doing
what it asks. A 0 in `VM.stack_room` or `VM.alloc_limit` may be overwritten by
the worker, which therefore reads the flag again after each write of its own
(`clean_written`, `vm_alloc_limit`); one that is left is an early look and no
more.

### Interrupts and fibers

The user's interrupt is one fiber's: the one that called
`Runtime.catchInterrupt` last (`Fibers.catches`). What finds the flag set
while another runs -- that one's poll, a wait in place that the signal cut
short, or a worker with nobody to run -- clears it and gives it to the
fiber it is for (`fiber_interrupt_given`), and the one that found it goes on.
It is a root of the collector, since the user may wake it. Once it has ended the interrupt is the system's
again and ends the program, one that it left waiting too.

The flag is the first worker's, which finds it at its next poll and is woken where it
sleeps. While that one is in C for long another of the workers finds it: at its first poll after
the monitor has asked it for a turn, which is a quantum later at the most; and
sooner where it goes to sleep, wakes, or takes a fiber from anywhere but its own slot,
before each of which it looks. Fibers that hand to and fro in
that slot are looked past for 61 turns at the most (`next_at_once`, `runtime/fiber.c`),
which is the bound where no turn ends by itself (`--quantum=0`): what they take for
those turns, then (`tests/fibers/handing.sml`).

From when a fiber ends the program, by `OS.Process.exit` or as the first at its
last declaration, the user's interrupt is that one's, whoever asked for it
(`fiber_ends_program`), and no interrupt takes the fiber out of the end that it
has begun, with nobody left who would bring it about. So `exit` raises nothing
and does not return, and the status is the one that it was given. The fiber
masks itself (`RuneExit.run`), but in the actions of `OS.Process.atExit` and in
the flush of a writer of the program's own, which are the program's code: they
have the mask that the program had, and an interrupt that is raised there ends
that one alone. Its last wait, for what the files were given (`files_end`), is
ended by the user's and by an alarm of the program's, though the program had
masked it, since nothing else may ever end it. A `fiber_interrupt` comes too
late for that wait and is dropped, so another fiber cannot take from what is
written (`tests/fibers/endcut.sml`).

The end is the last unit's, `epilogue.sml`, which every compiler links behind all
else: rscheme, rlisp and rprolog, which have it with the rest of the library
compiled before, too ([units.md](units.md), *Linking*).
A program goes on behind such an end where it has loaded the units of another
(`Runtime.load`), whose last is that one's epilogue. `RuneExit.ended` therefore
gives back the mask that was there before the end and has the next end begin as
the first did, with the actions registered since and an exit that waits for
nobody (`tests/fibers/behind_end.sml`).

`fiber_interrupt (f, e)` is an interrupt of the program's own, for any fiber.
What waits in a fiber are bits of `Fiber.pending`, one for each kind, so that
several of a kind are one: the user's; one for the next poll, which an alarm
sets, and a `fiber_interrupt` of the fiber that catches the user's; and one
for the next wait, which a `fiber_interrupt` of any other sets. A fiber that
computes is cut by the first two, at its next call or jump back; the third
waits until it waits, so that code that was not written for an exception at
any point of its has none but where it gives the worker away.

Of several workers any may interrupt a fiber that another runs, or is about to.
It puts the kind into the fiber and only then looks who runs it, and tells that worker to
look there at its next poll (`world_looks`); a worker that takes a fiber up says
first that it runs it and then looks what is pending in it. So
one of the two sees the other, and an interrupt goes where its fiber goes
(`tests/fibers/moves.sml`). The user's is given and raised with the scheduler's lock:
what a fiber raises, having seen the flag itself, another worker that finds the flag
at that moment would else leave waiting for it as well, to end the program as the fiber
ends (`tests/fibers/onceonly.sml`, and `tests/runtime/stop_test.c`, which holds the
other worker at that moment). And the system gives its signal to the process's first
thread, so a wait in place that it ends there, for a key of a terminal (`term_read`) or in
a `pause` in a function that C has called, is ended on another worker's by the signal of
*The watchdog* (`fiber_rests`, `tests/fibers/paused.sml`).

`fiber_cut` ends the wait of a fiber that does not mask it (`Fiber.state`):

| `f` is | what is done |
|---|---|
| in a park, with a time or without | its wait is over: an `unpark` that comes later is `false` |
| behind the others from its own yield | |
| in an operation of the system's, a sleep, or a child's wait | the operation is called off; it is heard of when that is over, and what it had brought by then is the program's: the primitive returns that, and the interrupt waits |
| in line for a file, a lock of the library's, or at a poll for a primitive `print` | it leaves the line; the read that a file has under way is called off where nobody else waits for it |
| waiting for a suspension that another fiber evaluates | it leaves the chain of those that wait, which stays as it is |
| ready, for its wait is over or its turn was ended | nothing: the interrupt waits |
| in `Posix.Process.pause` | the pause returns, and the interrupt is raised after it |

It comes back at the instruction it left at, where the exception is raised as
`RAISE` raises it. What it was evaluating is then under evaluation by nobody,
as after any raise, and a later force of that raises `Loop`. An
interrupt that waits in the fiber already is raised in place of the wait it
comes to, before anything is begun, and one raise is the end of all that
wait in it; but a write of which a part went without a wait says how much, and
the interrupt waits for the next.

C's `errno` is each fiber's too: where a poll ends a turn it is kept with the
fiber (`Fiber.kept_errno`), since the primitive that asks for it may come
after that poll, and as it was before the turn looked at what comes from
outside, whose calls fail for reasons of their own; and it is put back where
nobody is ready and the fiber goes on. At a wait there is nothing to keep, as a primitive that
waited says itself how it ended.

## The system layer

Everything the VM needs from the operating system is behind `runtime/sys/sys.h`: time,
files, directories, descriptors, processes, sockets and the `Posix`
structure. `runtime/sys/sys_posix.c` implements it for POSIX systems, `runtime/sys/sys_win.c`
for Windows ([building.md](building.md)), and `runtime/sys/sys_none.c` fails every
call with `ENOSYS`, which keeps the rest of the VM ISO C with no platform
code in it (`make SYS=none`).

Windows filesystem paths have their native drive or UNC syntax and backslash
separators. `OS.Path` uses the
host syntax; `OS.FileSys.getDir` and `fullPath` include the volume and
canonicalize path syntax while retaining native case. Windows can host
case-sensitive directories, so lowercasing can change the named object.
Temporary names and link targets retain their native spelling. WTF-8 preserves
lone UTF-16 surrogates at every Windows boundary.
A restored image refreshes `OS.Path` for the restoring operating system.

The networking calls of `NetSys` (sys.h, *Networking*; the primitives
`net_*`, [bytecode.md](bytecode.md)) keep to stricter rules than the rest of
the layer, so that a concurrent runtime can make them from several threads
(docs/plans/lib/net.md, D2 and R5): each answers `r >= 0` or a negated error
(`EWOULDBLOCK` given as `EAGAIN`) and reads and sets neither `sys_errno` nor
a buffer of the layer's, an address crosses the boundary in one encoding
of the layer's (a family byte, then big-endian fields) rather than as a
`sockaddr`, an option by NetSys's number, and the cold calls -- the
resolver, the interfaces -- answer in a buffer the caller frees. A socket
is made close-on-exec (on Windows non-inheritable) always, and
non-blocking where asked. Readiness is epoll on Linux, `poll` on other
POSIX systems and `WSAPoll` on Windows, in a poller the program keeps
(`NetSys.Poller`); a poller made before a fork answers `EBADF` in the child.
A `write` of the POSIX layer to a socket whose peer has gone fails with
`EPIPE`: `SIGPIPE` is held off around it and taken back where the
descriptor is a socket, so that a pipe keeps its signal. The databases of
hosts, protocols and services answer in malloc'd buffers too.

A call the platform cannot make answers `ENOSYS`, which the library turns
into `OS.SysErr`. Which those are is listed per platform in
[basis-compat.md](basis-compat.md) and, for Windows, in the `WINDOWS` lines
of `tests/basis/deviations.txt`.

`fork` is the one place where a platform lacks something the library cannot
do without. Windows has none, so `Posix.Process.fork` starts a second VM and
hands it this one's whole state -- the heap, the stack of the fiber that
forks, the program, the open files, sockets and directory streams -- and the
child carries on from the `fork` as a copied process would, with that fiber
alone (`runtime/image.c`; [Fibers](#fibers)). `runevm --emulate-fork`
takes that path on a POSIX system too, which is how `make check` tests it.

The same image is what `Runtime.save` writes to a file and
`runevm --restore` carries on, in another process and on another machine:
nothing in the format is of a particular width or byte order, and a pointer
into the heap is written as its distance from the start of it, so an image
written by `bin/runevm` is restored by `bin/runevm32.exe`. What the system
layer holds is handed to a fork's child and cannot go into a file, so a
restored world has no sockets, directory streams or pipes; the files the
program opened are opened again by name, where they were left.

It also carries the next unused foreign resource identity. Live
native resources prevent save, restore and fork. The scalar allocator
floor ensures expired callback arguments or aliases left in the SML heap
cannot become live again when a fresh process allocates foreign resources.
The floor only advances after successful validation; identity exhaustion
rejects allocation without wrapping.

An image has a format, 19 now, and names the instruction set of the program in
it. A VM reads the format that it writes and its own instruction set, and refuses
any other in words that say which it is: such an image is to be saved again.

### The files

`TextIO`, `BinIO` and Haskell's I/O name a file by a handle, an index of the
program's table (`OpenFile`, `runtime/files.c`): 0, 1 and 2 are the standard
streams, and `file_open` gives the others, never one twice. A file is a
descriptor of the system, read and written by the calls of the layer; no `FILE`
of C's is behind it. What waits to be written to it is in one of two places:

* **in the runtime**, 4,096 bytes a file, what goes through a handle: `print`,
  the streams on the standard output and error, and `file_write`. So `print`
  and a stream on the standard output keep their order and share a cost, a copy
  into the buffer, to which `print` adds a write of the system's each time;
* **in the heap**, what a stream of `TextIO` or `BinIO` on a file it opened has
  not written: a byte array of the stream's, of the same size, with a `ref` of
  how much of it waits, so that `output` calls no C until the array is full.
  The VM knows both (`file_buffer`) and writes them itself.

The standard output is written where its buffer is full or a stream flushes
it, on a terminal at every newline, and on a Windows console at once. It is
written too before a read of handle 0 that has to wait, by whichever stream
or primitive reads it, so that a program which prints a question and reads
the answer has shown the question, on a terminal and through a pipe. A read
that finds bytes, or the end, does not write it: the runtime tries the read
without waiting first (`sys_try_fd`), and only where something waits to be
written. A regular file has no such wait, and `Posix.IO`'s reads of
descriptor 0 are the system's call and nothing more, as its writes of
descriptor 1 pass what waits there. The
standard error is written at once, and what waits for the standard output
before it. A write that fails, on a full device, leaves in the buffer what was
not taken, for the next flush to try again and to tell of.

The end of a run writes what waits in every file, however it comes: the
program's last declaration, `OS.Process.exit`, an uncaught exception, a limit,
a fatal error; but not all of it where other fibers are left and a file has no
room (*The end of a run*, below). A run that ends because C had no memory loses what waits in the
heap, since it may end in the midst of a collection, and so does
`Posix.Process.exit`, which writes nothing. A fork by image, `Runtime.save` and
`Runtime.restore` write every file first; a `fork` of the system's writes the
standard streams, and what waits in another file is then in both processes, to
be written by each that ends in order, as with C's streams. A stream over a
writer that the program made is out of the VM's reach, so the library gives it
a function that flushes them (`rt_uncaught`), which it runs at an uncaught
exception on an empty stack; at an end in order the program's epilogue does
that.

C's stdio has buffers of its own for the same descriptors. A program that
never opens a library runs no C but the VM's, and the VM uses them for
nothing. From just before the first library, or the program's own namespace, is
opened (`files_share`; its initialisers may print) the two share them:

* the standard output goes through C's `stdout`, first what waited in the
  runtime's buffer. So what a foreign function prints with `printf` and what
  the program prints come in the order they were printed in, a callback's
  output in the middle of the function's, though neither flushes; a flush of
  the standard output writes what C printed as well, so that a flush and then
  `Posix.Process.exit` lose nothing; and what waits is written before the
  standard error, before the VM starts a process and at the end. The price is
  a call of `fwrite` a write, and none for a foreign call;
* the standard input is still read from its descriptor, but where it is a file
  C's `stdin` first gives back what it read ahead (`sys_stdin_back`), so that
  the program reads on from where C stopped. What C read ahead of a pipe or a
  terminal stays in C's buffer, and the program does not see it.

A stream of the program's keeps the block it read (4,096 bytes), so C reads on
after that block, not after the line the program took of it.

A read takes what the descriptor has, at most what is asked, so that a line
typed or what has come through a pipe is there at once. Only the primitives
that read a line or all of a file read ahead, and give back what they read
too much, where the file seeks, before another process reads on or the file
is written.

**A write that would have to wait**, in a program that has spawned a fiber,
stops the fiber that makes it and no other. A file whose descriptor has no
room -- a full pipe, a terminal that is stopped, a socket -- takes the bytes
all the same, and from then on they are the file's and not the fiber's
(`struct FileOps`): an operation of the worker's context writes them, those
of a later write wait behind it in a queue, and what the file's buffer holds
goes behind them all. So

* the bytes go in the order of the calls, whoever makes them, each piece
  whole: a `print` of a second fiber, while the first waits in a full pipe,
  comes after all that the first gave and not in the middle of it;
* nothing is written twice or lost where a fiber is interrupted, since it
  has given its bytes and only waited for room;
* the bytes lie in the record or in the file's buffer, both outside the
  heap, or in a large object that the record holds where it is, and never at
  an address that a collection may change.

**Before another program writes to them too**, or the process has a child or
becomes another program, what the program has given its files is written
(`files_first`): of the standard output and error for a command, a spawn and
its like, of every file for a `fork` and an `exec`. The fiber that asks for it
waits, and no other, for one file after the other, each until what it had been
given by then has gone. For a `fork` and a command that is all: what others
give a file meanwhile stays the file's, which the parent goes on to write and
of which the child knows nothing, so that a fiber that writes without end
keeps nobody from a `fork`. An `exec` leaves nobody to go on, and waits until
nothing is under way.

The write's primitive does not wait itself. `file_write`, `file_flush` and
`file_close` say false with an error number of 0 where the bytes are under
way, and the library then calls `file_wait`, which stands in the file's line
until all that was given up to then has gone. So a write that has room, which
is nearly every one, costs what it does without fibers. The primitive `print` answers
nothing, so nobody could wait for it there: where the file is more than a
buffer behind after it, its fiber waits at its next poll until that is so no
more ([Turns](#turns)). A program that prints faster than its reader reads has
no more than that waiting in memory, beside what it printed last. A write that fails leaves what did not go at the
front of the queue, for the next to try again and to tell of, and whoever
waits hears of it. Every file has a queue of its own, but that the standard
error comes after what is under way to the standard output.

Where a fiber may not wait -- in a foreign callback, whether it writes there,
forks or runs a command, in a program of one fiber, and before an image --
the thread waits until what is under way has gone and then writes in place, so
that the order is the same there. No fiber runs meanwhile, so what waits for
another fiber of the same program to read it, in a pipe that the program has
both ends of, waits for ever. A regular file is written in place always:
it waits for the disk alone.

**The end of a run** that has other fibers left is of one of two kinds
(`files_last`):

* *in order*: the program's last declaration, or `OS.Process.exit`. The fiber
  that ends the program waits, as before a `fork`, until what every file had
  been given when it came to that has gone (`files_end`, which `RuneExit.run`
  calls last), and the others go on meanwhile, one of which may be who reads
  it. What they give a file after that is written where it goes without a
  wait, and else dropped, on the standard output too. So a fiber that writes
  without end keeps no program from ending; but one that ends with a pipe of
  its own that holds more than it has room for, and that nobody reads any
  more, waits until the user interrupts it ([Interrupts and
  fibers](#interrupts-and-fibers)), and then ends as any other does;
* *any other*: an uncaught exception, a deadlock, a limit, a fatal error, and
  `OS.Process.exit` in a foreign callback. No fiber runs any more. The thread
  waits for the standard output and error alone, whose reader is nearly
  always another process, and a message cut short is worse than a slow one;
  of what waits for another pipe, a terminal or a socket goes as much as goes
  without a wait (`sys_last_fd`), and the rest is dropped, since its reader
  may be a fiber. So such an end hangs only where the standard output itself
  is a pipe that the program was to read. The user's interrupt, which nothing
  would raise any more, ends the process from then on.

A regular file is written whole either way. Where no other fiber is left, as
in every program that never spawned one, no fiber can be the reader: the thread
waits for every file, however the run ends.

**A read** that finds nothing is an operation of the file's too, and there is
one of them at a time. A second fiber that reads the file meanwhile stands in
line behind the first, so that no read is left waiting at the descriptor for
what another has already brought. What it brings is read ahead, and whoever
waits looks there again, the first of them first; what came of a line, or of
a file that is read to its end, stays there until it is whole, so two fibers
that read lines of one file each get whole lines. An interrupt takes a fiber
out of the line, and the read back where nobody else waits for it, so that
none is left at the terminal; bytes that it had brought by then are the next
reader's.

**What does not wait** is asked apart: whether a file is ready (`file_ready`:
what was read ahead is, and what another fiber waits for is not), and a read
or a write of as much as goes at once (`file_try_read`, `file_try_write`; of a
descriptor `posix_try_read` and `posix_try_write`). They are the entries of
`PRIM_IO` whose names end in `NB`, with `canInput`, `canOutput` and `block`, of
the readers and writers that the library makes. None of them changes the mode
of a descriptor, which other processes may share: the system has a call that
does not wait (`sys_try_fd`), or is asked first (`sys_poll`). It cannot say of
the writing end of a pipe on Windows, and nothing on a system that is C's
alone (`sys_fd_tells`), and there the entries are `NONE`. Only as the run ends
is a pipe on Windows asked, by its end's mode (`PIPE_NOWAIT`), which another
process may share, or, while it holds something and refuses that, for the room
it has (`sys_last_fd`). The mode of the standard descriptors is never changed:
they are asked for the room alone, and Windows says that there is none where
the reader waits for as much as the pipe holds. That touches only what other
fibers write to the standard output after an end in order.

### The library's locks

What the Basis Library keeps in cells of its own is kept whole where several
fibers use it (`lib/basis/runelock.sml`).

* **A stream has a lock at which a fiber waits alone.** One fiber fills in the
  next segment of an input stream, and the others find it filled in; one
  changes the buffer of an output stream and writes it, so that each output is
  whole. The lock is held while its fiber waits for the file, and who comes
  meanwhile waits for the lock, first come first. The standard output and
  error have none: each of their outputs is one primitive, which puts it into
  the VM's buffer whole. An imperative input stream has none either: it is a
  cell that holds what is left, which is changed by a compare and swap, and
  who finds it changed begins again from what is left then. While there is one
  fiber, what `input1` leaves is a place in the chunk that it read, which the
  next `input1` moves on without a word to anyone; every other operation, and
  every one once there are fibers, takes that place for the stream that begins
  there and puts a stream of its own in the cell.
* **What is closed is closed once.** A stream, a directory, a region of shared
  memory and a terminal are marked closed by a compare and swap, and who
  makes the mark closes the descriptor: a second close would be of what
  another fiber has opened since. The table of the processes that `Unix` and
  `Windows` have started has a lock, under which a child is waited for by one fiber.
* **The lists that the library keeps** -- what runs at the exit, the streams to
  flush then, the printers, the dynamic modules that are loaded, the handles
  of foreign code -- are cells that are changed so too.

A program that has spawned no fiber takes no lock and compares nothing: it
looks at `RuneLock.fibers`, which `Fiber.spawn` sets, once an operation, and
where it can not even that. An output of a stream on a file looks at one
number, how much room the stream's array has (`room`), and the VM makes that
-1 for every open stream at the first spawn (`files_shared`), so that each
output then goes the way that takes the lock.

A lock is a ref whose word is 0, or names the fiber that has it, or the line
of those that wait for it (`lock_try`, `lock_take`, `lock_give`;
`runtime/fiber.c`). It is handed on to the first in the line and never free
while one waits. A fiber that is interrupted while it has the lock gives it
up as the exception passes, and one that is interrupted while it waits leaves
the line: what takes the lock and what notes that it was taken are primitives
with no call between them, and so no poll. A fiber that wants a lock that it
has, by a reader or a writer that uses its own stream, is told so by an
exception, as is one that would have to wait in a function that foreign code
called back.

A fiber that nothing can wake any more goes with a collection (*Fibers*), and
the lock that it had stays held. What the lock guards was left half done, as a
stream is in the middle of a read; and without the collection the fiber would
have waited for good, with the lock, so nothing depends on when one comes. Who
wants the lock waits, and can be interrupted; where nobody else can go on, the
program says that no fiber can run.

Among several workers the word is changed by one compare-and-swap, which is all
that a lock costs where nobody waits for it. A line is made, joined and left with the scheduler's
lock ([What the workers share](#what-the-workers-share)), and while there is one
nobody changes the word without that.

## The terminal

A program that edits what is typed at it -- the REPL's line editor,
`lib/terminal` -- needs more of the terminal than `Posix.TTY` gives, and
some of it only the runtime can do (`Terminal`; docs/plans/repl.md, D4
and D5). Five calls of the system layer (`runtime/sys/sys.h`), behind the
primitives `term_size`, `term_resizes`, `term_enter`, `term_leave` and
`term_read`:

* **Raw mode.** `term_enter` saves what the terminal was, where it is not
  one that it holds already, and makes it raw: on POSIX the settings of `cfmakeraw` with `OPOST` kept, so that
  a newline written is still a carriage return and a newline; on Windows
  the console's input with VT input on, the window's size records, and no
  line, echo or processed input, so that Ctrl-C is the byte 3 there as it
  is on a terminal of Unix. A console that refuses VT input (before
  Windows 10 1511, the legacy console) is refused, `ENOTSUP`, and the
  editor keeps to its basic mode.
* **Quiet mode.** `term_enter`'s last argument asks for quiet mode in
  place of raw: on POSIX the saved settings without `ECHO`, `ECHONL`,
  `ICANON` and the translations of carriage returns and newlines on
  input, `ISIG` kept, so that keys wait as they were typed for the raw
  mode that reads them next; on Windows raw mode with processed input on.
  Nothing typed is echoed or edited, keys typed ahead wait for the next
  read, and Ctrl-C is still the user's interrupt. The REPL holds the
  terminal quiet while the code it compiled runs (`Terminal.quiet`;
  docs/plans/repl.md, D18), and quiet mode is put back in every way raw
  mode is.
* **Put back whatever happens.** The program gives `term_enter` the bytes
  that undo what it turned on with escapes (bracketed paste, a hidden
  cursor). The terminal is put back and those bytes written by
  `term_leave`, at exit (`atexit`: an uncaught exception, a fatal error
  and a stack overflow all end in `exit`), by `Posix.Process.exit`, and
  on POSIX in the handlers of `SIGTERM`, `SIGHUP` and `SIGQUIT`, which then
  end the process by the signal's own action. They are installed only
  where the signal's action was the default, and use `tcsetattr` and
  `write` alone, which a signal handler may, and without waiting for a
  terminal that is stopped. `SIGTSTP` puts the terminal
  back and stops; `SIGCONT` makes it raw again and counts a resize, since
  the screen may have changed meanwhile.
* **Its output comes first.** To enter and to leave, and `tcsetattr` with
  `TCSADRAIN` or `TCSAFLUSH`, wait until what was written to the terminal is
  out, and for another process that is in the middle of a write to it: as
  long as it is stopped, or as nobody reads its other side. A fiber has a
  helper wait for that (`sys_tcop`), and then sets the terminal, for
  `TCSAFLUSH` with the input discarded first, in the order that Linux has.
  These are two steps: what another fiber writes between them comes before the
  change and may be shown after it, and that is the program's race. An
  interrupt ends the wait, and nothing was set; but one of `term_leave` puts
  the terminal back at once, and writes the program's bytes if there is room
  for them. A program without fibers waits in the one call of the system's.
* **The window's size and its changes.** `term_size` is `TIOCGWINSZ`, and
  on Windows the window (`srWindow`, not the buffer) of
  `GetConsoleScreenBufferInfo`. `term_resizes` counts `SIGWINCH`, from its
  first call; the handler is installed with `SA_RESTART`, so that no other
  call is cut short. It also writes to a nonblocking pipe, polled beside
  the terminal, so a resize delivered while the editor draws still wakes
  its next read. The pipe is private to each process, including after a
  fork, and closed on exec. On Windows a
  size record that `term_read` reads is counted when the window's size has
  changed (the console sends them for its buffer too).
* **Reading.** `term_read` waits at most the time given -- in `poll`, or as
  a fiber, for the terminal and for that pipe -- then reads what is there;
  nothing in the time, a resize and the user's interrupt end it with nothing
  (the interrupt is then raised, as in a read of `TextIO`). On Windows it
  reads the console's records (`ReadConsoleInputW`): the character of a
  key-down, repeated as the record says (32 times at most), the character of
  an Alt key-up, which is how a character typed on the numeric keypad or
  pasted from outside the keyboard's layout comes, and a surrogate pair as one
  code point, given out as UTF-8.

At the start of every program on Windows the VM turns on VT processing
for each of the standard output and error that is a console, and the
UTF-8 output code page, and puts both back at exit, so that escapes and
UTF-8 display as on a terminal of Unix without the program asking. Where
the console refuses, the VM sets `TERM=dumb` for itself if `TERM` was
not set, which turns colour off ([diagnostics.md](diagnostics.md)). The
console wait of `OS.IO.poll` wakes on a key that gives a character in
UTF-16, which in VT input mode is every key, arrows included.

`sys_none.c` fails them with `ENOSYS`. `tests/terminal`'s `term-keys`,
`term-resize` and `term-restore` drive the probe `tests/terminal/keys.sml`
on a terminal, the first two on Linux and on Windows alike.

## Owned pseudo-terminals

Pty (signature PTY, lib/basis/pty_sig.sml) starts a child on a fresh terminal
with an initial size, explicit arguments, environment and working directory.
Its abstract session owns borrowed numeric input/output descriptors; convert
these with Posix.FileSys.wordToFD o SysWord.fromInt for ordinary I/O and polling.
The child remains a Subprocess.pid and its caller waits or polls for it.
Resize changes the terminal dimensions and notifies its foreground program.
Close is idempotent, disconnects the terminal and discards unread output; the
caller still reaps the child. Closed descriptors cannot be borrowed again.
Dimensions outside 1..32767 raise Domain. Sessions are external resources:
close them explicitly and do not carry them across saved-image restoration.

POSIX uses a master/slave terminal and gives the child a controlling session.
Windows resolves ConPTY dynamically, so older Windows and sys_none report
ENOSYS rather than making the VM itself unavailable. Its binary communication
pipes integrate with ordinary descriptor I/O. The terminal controller uses
nonblocking input/output and finite deadlines; a full nonblocking Windows pipe
reports EAGAIN, including the zero-byte-success form of PIPE_NOWAIT.

The Windows backend sets STARTF_USESTDHANDLES with null standard handles for
ConPTY children. Without this, a redirected parent can pass its streams into
the child despite attaching it to a new console. The native probe and regression
follow the [Windows console maintainers' explanation](https://github.com/microsoft/terminal/discussions/15814).
The backend closes its output reader before pseudoconsole teardown, which
permits discarding final updates without a synchronous close deadlock; see
[Microsoft's ConPTY lifecycle documentation](https://learn.microsoft.com/en-us/windows/console/creating-a-pseudoconsole-session).

## The machine

`Runtime.processors` answers how many processors the program may use at
once. That is less than what the machine has wherever a mask, a cpuset or a
quota holds the program to a part of it, and a program that starts a worker
for each processor of the machine there runs slower for it.

The answer is the number of hardware threads the process may run on, and no
more than its quota of time, rounded up to a whole processor; at least 1. On
Linux the threads are those that are online, in the cpuset of the process's
control group and in its affinity mask, and the quota is the tightest one of
that group and of every group around it that can be seen, by `cpu.max` or,
where the hierarchy is version 1's, by `cpu.cfs_quota_us`. On Windows they
are those of the process's affinity mask and of the CPU sets it was given,
and the quota is the hard cap of its job (or the most of a pair of rates).
A system layer that knows neither says 1, and one that knows only a number of
processors that number.

`runevm --processors=N` says another number, and `--processors=cores` counts
the cores that have a usable hardware thread instead of the threads;
`--processors=threads` is the default. The environment variable
`RUNEVM_PROCESSORS` takes the same three, for a program that is started
some other way, and the option goes before it. A quota limits cores as it
does threads; a number is taken as it is.

The machine is read when the program first asks, and the VM keeps the answer:
a program whose affinity changes while it runs goes on with the first one,
and one that never asks opens no file and pays nothing. Asking costs a
handful of files on Linux, those of the control groups around the process,
whatever number of processors the machine has.

### The topology

Behind the number is a reader of the whole machine (`runtime/topology.h`),
which the runtime runs only when it is asked. What it knows is a set of
hardware threads for each core, cache, cluster, die, memory node, package,
book and drawer, and for each group of memory nodes within one distance of
each other. Of those sets it makes

* the *tree*: every distinct set once, inside the smallest set that holds
  it, with the kinds that name it. No order of the kinds is assumed, since
  machines differ in it: an L3 cache lies inside a memory node on one, holds
  two of them on another, and is the same set as a die on a third;
* the *order*: the hardware threads as the tree has them from left to
  right, so that every set of it is a range of numbers. The system's own
  numbers have no such property -- on a machine with two threads to a core
  they often number the first threads of all cores before the second ones;
* the chain of *levels*: the kinds that cut the machine into the same sets
  are one level under all their names, from the hardware thread to the
  machine. A kind some of whose sets cross another's, or that lies inside
  another on one side of the machine and around it on the other, is left
  out of the chain but not out of the tree;
* the table of *memory nodes*, with the distances the firmware gives. A node
  of memory alone, which has no hardware thread, is in the table and in no
  level, with the nearest node that has threads.

On Linux all of it is read from `/sys/devices/system` and the control
groups' files. Each hardware thread has files of its own there, so that the
whole costs 275 files on a machine of 16 threads and 3,373 on one of 256. On
Windows it is `GetLogicalProcessorInformationEx` and the CPU sets, which say
it in two calls. A machine that contradicts itself is read all the same: the
reader leaves out what cannot be and says what it found odd.

`bin/rune-topology` (`make bin/rune-topology`, `tools/topology`) prints what
the reader makes of the machine it runs on:

```
$ bin/rune-topology
threads    16: 0-15
usable     16: 0-15
quota      none
processors 16, by cores 8
levels     pu=16 core+l1d+l1i+l2+cluster=8 l3+die+node+package+machine=1
cache      l1d: 8 of 32 KB, line 64, for 2
cache      l1i: 8 of 32 KB, line 64, for 2
cache      l2: 8 of 256 KB, line 64, for 2
cache      l3: 1 of 20480 KB, line 64, for 16
node       0: 0-15, 32045 MB
asked      275 files
l3+die+node+package+machine 0-15
  core+l1d+l1i+l2+cluster 0-1
  core+l1d+l1i+l2+cluster 2-3
  ...
```

`--root DIR` reads the copy of another machine's files beneath DIR in the
place of `/`, `--record` writes what the reader asked and what it was
answered as one file of text, and `--from FILE` reads such a recording, on
any system. `--sets` prints the sets for a program to compare. The machines
of `tests/topology` are such recordings, most of them made from hwloc's
tests and its collection of machines, each with what hwloc makes of the same
files; `bin/rune-test run topology` holds the reader to them, and
`tests/topology/differences.txt` lists where the two differ and why.

## The same run twice

`runevm --count` prints, at exit, the instructions executed and the bytes and
objects allocated. Those numbers depend on the program and its input alone:
not on the machine, the pointer width, the heap size or the collector's
schedule. They are therefore performance budgets (`make perf-check`), and
they are how the Windows runner checks that a value and an object have the
same layout on all three VMs -- the counts of `bin/runevm`, `runevm.exe` and
`runevm32.exe` must agree to the byte.

What is *not* reproducible: the addresses of objects, the number of
collections (it follows the heap size), and anything the system answers --
the clock, the environment, the file system -- and, by default, where a program
with several fibers switches, which a clock decides, and of several workers
which fiber is first. The counts are then those of what the fibers did, all
together: the same in every run where they do the same whoever comes first, and
not where, say, one that finds a value there goes on and one that does not
waits for it. A program with several fibers is
as reproducible as one with one under `runevm --slice=N`
([Turns](#turns)), its schedule being a matter of the count then; with several
workers there is no such option.

## Asking from inside

Most of this page is visible to a program through `Runtime`, which is Rune's
own and not in the specification: `Runtime.stats` gives the counters of *The
same run twice* and of *The garbage collector*, `Runtime.profile` the difference of two of
them across a call (both are the program's, whichever fiber asks: what `profile f`
says has in it what other fibers did while `f` ran or waited, and there is no
count of one fiber alone), `Runtime.collect` a collection on demand, `Runtime.share`
the sharing of *Sharing*, `Runtime.trace`
the frames of *Stacks, calls and exceptions* as data, `Runtime.save` the image
this page describes under *The system layer*, `Runtime.same` the identity
the collector maintains, and `Runtime.catchInterrupt` and
`Runtime.maskInterrupt` the interrupt of *Interrupts*. The page of the signature is
[lib/basis/sig/RUNTIME.md](lib/basis/sig/RUNTIME.md), and
[../examples/runtime](../examples/runtime) has a program for each part of it.

## The debugger

The REPL's debugger stops the program at a breakpoint, a step, a pause or
a raise, and asks the user what to do on the frames it stopped in, in the
same process and on the same stack ([repl.md](repl.md), *The debugger*;
docs/plans/repl.md, D22 and M12; `runtime/debug.c`). Nothing of it costs a
program that is not being debugged: the polls are the interrupt's, and the
debug loop is a loop of its own.

* **The hook.** The REPL gives the VM an SML function, the hook
  (`rt_debug_hook`), and the VM makes a function of its own, `<debug>`:
  it calls the hook with the event, then `rt_debug_return`. A stop pushes a
  frame of `<debug>` above the frame that stopped -- its return the
  instruction it stopped at -- and goes on in it, in the same loop: the VM
  does not call SML from C, it makes a call as `CALL` would. The hook runs
  the REPL's own loop on top of the stopped frames, and returns when the
  user says how to go on; `rt_debug_return` then takes the frame off and
  goes on at the instruction, or raises the exception the stop was for.
  Nothing stops while the hook runs.
* **Debug mode.** While anything can stop the program, the driver runs the
  debug loop: a copy of the register loop of its own, interpreted throughout --
  it enters no compiled code, and a frame that compiled code was waiting in
  returns into the interpreter, as a frame of an image does -- which looks
  at each instruction first: the key of its line, `(file + 1) << 20 |
  line`, from a table made per function the first time it runs there, set
  against the key last seen in the same frame. Turning debug mode on sets
  the debugger's bit of the interrupt's flag, so compiled code leaves at
  its next poll; the interpreter's other loops leave at theirs, the
  instruction begun again in the debug loop. In debug mode every register
  of every frame is a root of the collector, so that a variable that is
  dead where its frame waits keeps its value for the debugger.
* **Stops.** A breakpoint is a key: the debug loop stops where a frame comes
  to its line from another. A step stops at the next new line of the user's
  files (`rt_debug_user`: those after the files the program had when the
  REPL started), of any frame, of the frame or one below it, or once the
  frame is left, as `rt_debug_step` says; a step that returns into the
  library's code goes on as if it had begun there. The user's interrupt
  pauses rather than raises where the mode says so (8): a poll, in any
  loop or in compiled code, leaves for the debug loop, which stops at the
  instruction. Where one waited for the code the REPL runs -- masked while
  it compiled it -- the REPL takes it and asks for a pause (16), which
  stops at the first instruction of a line of the user's files that runs
  from there, and withdraws it at the end of the entry where none did. A
  raise stops in `vm_raise`, before anything unwinds,
  where the mode says so -- every raise (2), or one the REPL's handler takes
  (4) -- in the debug loop only. A stop is only ever in the user's code: a
  frame above the one the REPL's handler is in (`rt_raise_mark`).
* **What the hook reads.** `rt_debug_frames` is the stop's frames, as
  `rt_trace` gives them; `rt_debug_where` a frame's function and where it
  is in it, which the REPL finds the variables of; `rt_debug_live` what a
  register holds -- nothing where it is dead, an immediate, a pointer -- and
  `rt_debug_local` and `rt_debug_env` a register of the frame and a slot of
  its closure, at any type, which the REPL reads at the type the compiler
  gave the variable. `rt_debug_exn` is the exception of a stop at a raise.
* **Not with native code, nor with several workers.** A run with native code
  made ahead of time (`runevm --native`, a native executable) has no
  debugger: debug mode has every frame return into the interpreter, which
  cannot take up that code's. Nor has one with `--workers=N`, whose workers
  run a loop of their own.
* **Not in an image.** The debugger is a process's: an image keeps none of
  it, and `runevm-stack`, which has no debug loop, refuses the hook.
* **Fibers.** While the hook runs the others are stopped: it neither waits
  nor loses its turn (`Fiber.slice`). A step is of the fiber it was asked
  in (`Debugger.step_of`): the others go on where that one gives the worker
  away, and a step does not stop in them. A breakpoint, a pause and a raise
  stop whichever fiber comes there.
* **Callbacks.** A callback from C, which has an interpreter of its own
  ([ffi/callbacks.md](ffi/callbacks.md)), runs in the debug loop while debug
  mode is on: what stops elsewhere stops in it, and a step out of it stops in
  what called C. No unit is loaded there, so that the REPL says no variable
  and evaluates nothing at such a stop (`vm-files/callback`).

`tests/repl/debug.in` stops a program at every mode of the JIT and wants the
same frames and values; `tests/terminal/repl-debug.script` pauses a loop
running in compiled code.

## Loading a program

`runevm` treats a `.rbc` file as untrusted input (a native executable the
bytecode in itself not: [native.md](native.md), *Executables*): every offset, length and
index is checked before anything runs, and so are the balance of the stack
and of the handlers and the number of arguments that a closure takes; a file that does not pass is
refused with a message and status 2 ([bytecode.md](bytecode.md), *What is
checked*). What the types of its values are is trusted, and it does what a
program may: the VM is no sandbox (*What is trusted*, there). `vm-files/bytecode`
and `low-level/basic/vm-refusals` are suites of crafted files and command
lines that must all be refused so. A file
of another bytecode version is refused as well.

A running program may grow: `Runtime.link` (the primitive `rt_link`)
appends a *unit* -- the file of one file of a program compiled a file at a
time, `.rbu` ([bytecode.md](bytecode.md), *Units*; [units.md](units.md)) --
and `Runtime.load` the unit a file holds. The unit is untrusted input as a
`.rbc` is (`load_unit_mem`, `runtime/loader.c`):

* it is read whole first, and what it names of other units -- a function or
  a global, by the compile it came from and the stamp it had there -- is
  found among what the units loaded before it exported, or the load fails
  with the program unchanged;
* its functions, constants, globals, code, files, positions and
  representations go after the program's, and every operand of its code
  that names one of them is renumbered by the kind its instruction set
  gives it (`relocate_code`, in `runtime/stack/isa_stack.c` and
  `runtime/register/isa_regs.c`); its constants are made last, once the
  table the collector reads them from has room for them;
* its code is checked as a file's is, from its first function on
  (`validate_program_from`); code that fails takes the unit out again;
* what it exports joins the table later units are found in, and a unit
  loaded twice is two units, whose second is the one found;
* its top level, which in a program linked whole goes on to the next unit's,
  goes to a function that returns, made once.

`Runtime.link` gives the closure of the unit's top level, which the program
calls: the loop runs it as any other call, so no engine calls another. The
program has grown under the JIT, whose tables are indexed by function, so
the primitive says so (`PRIM_NEW_WORLD`, which `PRIMPUSH` and compiled code
already answer for `Runtime.restore`) and the driver asks the JIT for its
view of the program again. The program being the same one grown (its
`prog_epoch`), the JIT grows its tables and keeps everything it compiled
(`jit_grow`): compiled code reads where the tables of functions, code
objects and fills are, and how many functions there are, when it runs,
and hands a primitive's helper where its operands are in the code rather
than their address, so the tables and the code may move. A program that
became another (`Runtime.restore`) has its view made again, every function
compiled for the one before invalidated first. An image carries the units loaded -- they are part of
the program -- and the table of their exports, so that a session saved after
loading goes on loading. A native executable loads units as `runevm` does, and runs them without native code.

`runevm --help` lists the whole command line, and [bytecode.md](bytecode.md), *Tools*,
describes it.

## Native code made ahead of time

`rune --native` writes beside a whole program's `.rbc` machine code of its
functions, x86-64's or AArch64's (`P.nat`, `lib/native`; [native.md](native.md)), and `runevm --native` runs it: an engine
beside the interpreter and the JIT's two tiers, at tier 3, on the same
runtime -- the heap, the collector, the value stack, the frames and their
header, the handlers, the primitives -- so that everything on this page
holds of it as it holds of tier 2, which it calls and is called by as tier
2 calls itself. A function the image lacks stays with the JIT. What
differs: native code keeps no count of instructions (`--count` and
`Runtime.stats` count the interpreted ones alone; D31 B), so its counts are
not the other engines'; an image of the run (`Runtime.save`, the emulated
fork) is refused with `EBUSY`, since its frames are not the bytecode's; and
the image belongs to one build of the VM and one program, and is refused
for another (`runtime/register/README.md`, *Native code made ahead of
time*, which says how it calls, returns, polls and is checked).

`rune --native -o PROG`, where `PROG` is not a `P.rbc`, makes of the two an
executable instead, the register VM linked into it with
the program and its native code (`runtime/register/README.md`, *Native
executables*): for the machine and the system the compiler runs on, or for
`--native=TARGET`, one of `x86_64-linux`, `x86_64-windows` and
`aarch64-linux`. It runs as `runevm --native PROG.rbc` would, but for its
command line: every argument is the program's, the VM's options come from
the environment variable `RUNEVM_OPTIONS` and `CommandLine.name ()` from
`RUNEVM_NAME` (else the command's name), and both are taken out of the environment the program sees.

Such an executable carries its symbols, its line table as DWARF and call
frame information (`runtime/register/README.md`, *What a debugger, a
profiler and an unwinder read*): gdb and lldb stop at a line of an SML
source (`break queens.sml:5`) or at a function by its name and its number
(`break List.go#13`, which gdb completes), and their backtraces show every
SML function that waits, by name and line, with the runtime's C above and
below ([native.md](native.md), *Debug information*); `perf`, `addr2line` and
`nm` name SML functions so too, `perf` the innermost alone, whose callers are
in the VM's value stack.
An executable for Windows has the same symbols and DWARF, which gdb and lldb
read there too, and the unwind entries by which Windows itself, and a
debugger of its own, walks from the runtime's C through SML code to `main`;
it has no CodeView, so that Visual Studio names nothing in it.

## The process's state

A process may hold several VMs, each run by a thread of its own. So what a
VM knows is in its `VM`, passed to whatever needs it, and a variable of the
process is one of a few that are the process's by nature:

* what the system keeps for the process and not for a VM: who catches the
  user's interrupt, how many commands of `OS.Process.system` run (while one
  does, the interrupt is ignored), the terminal and the state it is put back
  to, the alarm, the children that may be waited for, and on Windows what
  POSIX has a process keep (the umask, the locks of files, the flags of a
  descriptor);
* the tables behind the numbers the system layer gives out for what is a
  pointer inside it (directory streams, pseudo-terminals, pollers, Windows'
  sockets and keys), so that a number means one thing in the process;
* what is found out once and is the same whoever finds it (whether GMP can
  be used, a function of a library of the system's);
* the identities of foreign resources, never given twice in a process, and
  the callbacks that outlive their VM ([ffi/callbacks.md](ffi/callbacks.md)).

Each is an atomic, or behind a lock of its file, or written before the
process has a second thread. A lock is held for a look at a table or a
change of it and across no call that waits; a signal's handler, which may
stop the thread that holds one, shares nothing with the program but words it
reads and writes atomically and what one lock guards whose holder holds the
signals back (`signals_hold`, `sys_posix.c`). A thread's own variable is no
place for a VM's state, which is passed: a lookup costs an instruction or
two on Linux and a call on Windows, whose compiler emulates such variables.
There are two, where C that is not the runtime's calls back and passes
nothing: GMP's allocation hooks (`active`, `intinf.c`), and the entry of a
foreign callback (`thread_marker`, `foreign.c`). Four more say what the thread
itself is about, to a signal's handler or to a call of the system layer that
is passed no more than its caller's arguments: the worker that it is (`here`,
`world.c`), whether the runtime's own signal called it out of its wait
(`called`, `sys_posix.c`), the call that it makes as a helper (`my_job`,
`io.c`), and what it was started with (`me`, `threads_posix.c`).

`tests/runtime/state.tsv` lists every one of them with why it may be the
process's, and `tests/runtime/state.sml` holds the list to what was built:
the variables in the symbol tables of `runevm`, `runevm-stack`, the runtime
of native executables and the VMs for Windows and for other machines
(`bin/rune-test run 'vm-state/census*'`). A new variable fails until it is
moved into the VM or reviewed. The instrumented VMs, the census's and the
coverage guard's, keep their counts in variables and run one VM a process.

The end of a run is the VM's as well. `vm_exit` and `vm_stop`, the only
places of the VM that end the process, tell the VM's *host* instead where it
has one (`VMHost`), a program's `Posix.Process.exit` apart, which ends the
process as it says.

`runevm --copies N` holds all of this to what it claims, and is no way to run
a program: `--help` leaves it out, and its options come first.

    runevm --copies N [--copies-in FILE] [--copies-out PREFIX] [options] file.rbc [args ...]

runs the command line after its own options N times at once, in N VMs of one
process, a thread each (`runtime/copies.c`), which wait for each other before
the first instruction. Each reads FILE as its standard input (nothing without
the option) and writes its standard output to PREFIX.0, PREFIX.1, ... (the
process's without it, in whatever order they come). It ends with the copies'
status where they are alike -- status, instructions, bytes, objects and
collections -- and says so on standard error, and with status 2 and a line
for each where they are not. A program has no way to see that it runs so but
for what is the process's: its descriptors, directory, environment and
children are shared, so a program that changes one of them, or forks, is none
to run so. An option that names one file or one world for all of them
(`--gc-log`, `--jit-dump`, `--jit-perf-map`, `--disasm`, `--restore`) is
refused. The tests `vm-state/copies*` run programs of
`examples/benchmarks` in this way under both collectors with the heap
checked, interpreted and compiled, on both VMs, and
`concurrency/tsan/vms` runs them under the thread sanitizer.

### The state, in three

What the runtime keeps of one program is in three structs, by who owns it
(`runtime/vm.h`, whose comments give each field's owner):

* **`VM`, a worker's:** what one thread that runs the program's code changes
  at every instruction -- where its next object goes, the count of
  instructions and of what it allocated, the word its polls read, the
  scratch of its calls into C and of compiled code, the return area, and
  what its run writes of the JIT's (`JitOwn`: where it enters native code
  next, the return words it looked up last, its counts for `--jit-stats`).
  Every
  function of the runtime is given it, and compiled code has it in its
  pinned register; the other two are reached from it. A worker among several
  has a second struct beside it (`Worker`, `runtime/world.h`), what the others
  ask it and what they may read of it.
* **`Fiber`, a line of control's:** its stack and where it stands in it, its
  handlers, the watermark and the return barrier, the interrupt's mask and
  the limit it passed, and the collector's summary of its stack. All of them
  are on a list (`VMShared.fibers`), for what has to see every stack: the
  JIT, whose code's addresses are return words there
  (runtime/register/README.md, *Every stack*).
* **`VMShared`, the program's:** its code, constants and globals, the roots
  C holds by value and the handles, the heap and the collector's state, the
  JIT's state and tables, the options, the open files.

A program has one worker, which runs its fibers in turn (*Fibers*), or as
many as `runevm --workers=N` says ([Workers](#workers)). Two things a worker
holds are not its own:

* **The running fiber's fields that the loops and compiled code read at
  every instruction** are in the `VM` while the fiber runs, so that they
  cost what they did, and in the `Fiber` while it waits. `FIBER_RUNNING`
  lists them, with the type the `Fiber` keeps each in: a switch moves these,
  makes `stack_room` and `raw_delta` again, sets the rounding mode where the
  two fibers differ, and does nothing else (`fiber_run`, `runtime/fiber.c`).
* **Copies of what is the program's** (`View`): the addresses of the
  globals, the constants, the functions and the table of calls, the
  nursery's range, whether a cycle of the low-pause collector marks, and a
  few more words, which the program's code would else read through a second
  load. They change only where no worker runs the program's code -- a
  program or a unit loaded, an image read, a collection, the JIT's region
  made -- and whoever changes one ends with `vm_view`, which makes every
  worker's copies again. `--gc-verify` finds a copy that is not what it
  copies. None is a root: what the collector moves has one home.

What is each worker's and yet for everyone to see is taken through the list
of the workers (`FOR_WORKERS`): a collection takes the return area of each
for roots, empties the room each allocates in, and makes the copies of each
again; `--count`, `--stats`, `Runtime.stats` and an image have the sum of
their counts (`vm_totals`). `Runtime.stats` reads its numbers one after
another, and another worker may allocate or collect between two of them.
An open file stays where it is from the first
use of its handle on, so that a worker may use one while another opens the
next (`vm_file`).

What compiled code reads of the other two apart from these costs it a load
more: the constructors of the built-in exceptions, when it raises one.

## Operations that wait

A read of a socket, a connection, the end of a child or a call that blocks
takes the thread that makes it. `runtime/io_ops.h` has them asked for and
answered later, so that the thread runs something else meanwhile. It is what
the workers of the concurrent runtime stand on
([plans/concurrent-runtime/concurrent-runtime.md](plans/concurrent-runtime/concurrent-runtime.md),
M11 to M14), and what the primitives that make a fiber wait ask
([What fibers wait for outside](#what-fibers-wait-for-outside)).
The interface is one, shaped as *completions* -- say what is to be done, and
hear when it is done -- since that is what Linux' ring and Windows'
completion port give and what readiness (`epoll`) can be made into, and not
the other way round. What a system does with it is a *backend* behind it
(`runtime/io_backend.h`); this section says what each call is on each.

* **A record** (`IoOp`, made by `io_op`) says what is asked: a kind
  (`IO_RECV`, `IO_ACCEPT`, `IO_CHILD`, ...), a descriptor, how many bytes, an
  absolute deadline. It owns the buffer the system reads or writes, which is
  the runtime's memory and never the heap's, so a collection may move what
  it likes.
* **A context** (`Io`, `io_new`) is one thread's, a worker's: its records in
  flight, those that are over, its timers and its part of the system (an
  epoll set, a ring, a port). It is passed to every call, there may be many
  in a process, and none knows a `VM`. Its owner alone calls with it, but
  for `io_wake`.
* **The hub** (`IoHub`, `io_hub_new`) is what the contexts of a process
  share: the helper threads, and which context has used which descriptor.
  Records may go from one context to another between two submissions.

### Asking, waiting and ending

`io_submit` gives a record to the interface. Its answer is 1 where the
operation is over already -- a socket that had data, a file, a mistake --
and the record is the caller's again, with nothing more to come: the usual
case on a busy connection costs no wait and no wake. It is 0 where the
operation is in flight; then record and buffer are the interface's until
`io_take` gives the record back, once.

`io_wait` is where a thread with nothing to do sleeps. It returns when there
is something to say, and says it in one word: a record is over (`IO_OVER`),
a timer is due (`IO_DUE`), another thread called `io_wake` (`IO_WOKEN`), the
time given has come (`IO_ELAPSED`), a signal ended the sleep (`IO_SIGNAL`).
It looks at the system each time, also with a time of 0, which only looks.

An operation ends once, in one of four ways (`op->ended`), and `op->result`
is what the system's call would have given, or `-errno`:

| | |
|---|---|
| `IO_RAN` | the system's answer, a failure too. Also what a cancel, a deadline or a close came too late for |
| `IO_TIMED_OUT` | `op->deadline` came first, `-ETIMEDOUT`. A deadline that has passed when the record is submitted ends it untried |
| `IO_CANCELLED` | `io_cancel` came first, `-ECANCELED` |
| `IO_CLOSED` | the descriptor was closed under it, or was being closed when it was asked, `-EBADF` |

`op->moved` counts the bytes that went, whichever of the four it is: a
receive for all of 100 bytes (`IO_ALL`) that its deadline ends after 40 has
those 40, and they are lost only to a caller that does not look. A deadline
is an entry in the context's heap of timers (`runtime/timer.c`, a binary
heap that its owner alone touches) that cancels the operation as `io_cancel`
does; a timer of the caller's (`io_timer_set`, `io_due`) is an entry in the
same heap, and so is a sleep.

*A cancel is a request.* A system may have the operation done, or half done,
when it hears of it, so who cancels waits on for the record, which comes in
a bounded time and says how it ended. Who does not want to wait calls
`io_abandon`: the record is then nobody's, stays where it is with its buffer
until the system has let go of it, and is freed with what it brought -- an
accepted socket and an opened file are closed, a call's result is given to
its `drop`. Nothing that was in flight can write into memory that was freed,
nor leak.

A few more things a record can say (`op->how`): that its caller has just
tried and it would have waited (`IO_TRIED`), that it holds no buffer until
there is something to put into it (`IO_LAZY`: ten thousand idle connections
hold records alone), that its caller has a place for the bytes and needs no
buffer for them (`IO_OR_READY`, with `IO_LAZY`: where the system has none of its
own the operation is over once there is something to take, `io_only_ready` says
so of the record, and the caller takes it by a call that does not wait), that it
will be submitted again as it is (`IO_REPEATS`, which a ring makes one multishot
operation of).

A context keeps up to 32 records that it was given back (`io_op_keep`) and
clears one of them for the next `io_op`, since a server makes a record for each
message. What a record had beside it, a buffer or a held object, is freed as it
is given back, and one with an address is not kept.

### Closing

`IO_CLOSE` is an operation as the others are, and the only right way to
close a descriptor that another operation was asked on: a number that is
closed is given again at once, and whatever still waited on it would wait on
a stranger's. So a close first bars the number: an operation on it is over at
once as `IO_CLOSED`, in the context that closes it and in any that had not
used it. Then every context that had used it is told, ends what it has in
flight there and forgets it, and the last of them closes it. While the system
does that, and may be giving the number to another thread's new descriptor,
who submits an operation on that number waits until it is done, and has it on
whatever the number then is. A close is over, then, once each of those
contexts has looked at what it was sent, in `io_wait`; one whose caller need
not know is submitted and abandoned. It has no deadline and cannot be
cancelled. An operation a helper is in the middle of is waited for, a call
that says which descriptor it is about included, and one that can be cut short
is ended by it.

An operation that only said that its descriptor is ready is over by then, and
its caller may come to the descriptor after a close, when the number is
another's. It asks first (`io_gone`): the hub counts the closes, so that the
question is one comparison unless something was closed in between, and has a
number of its own for each descriptor that it knows, which no later one of the
same number has.

### Waking

`io_wake` may be called by any thread and by a signal's handler: it takes no
lock and allocates nothing. It is never lost: called before the owner's
`io_wait`, it ends the next one at once. The owner says that it is about to
sleep and then looks at what it was sent; a sender writes and then looks
whether the owner sleeps; the orders are sequentially consistent, so one of
the two sees the other. A wake costs a call of the system only where the
owner sleeps, and one for all who find it asleep. What helpers and other
contexts have for a context goes the same way, into a list it empties with
one exchange (its *inbox*).

### Helpers

What the system has no other way for blocks a thread of the hub's pool
instead: an `IO_CALL`, which is any C function on the record's buffer (a
name lookup, a foreign call), an open (`IO_OPEN`), and a file's operation that
is said to take long (`IO_SLOW`). A helper touches no VM. Without helpers, and
where no thread can be had, the calls are made in place.

*How many.* The threads are started as they are needed, and the calls are of
two sorts (`IoHubOptions`). Those that end by themselves, after some time or
with a disk, are made 16 at once. Those that may wait for what another of them
is to do -- the open of a pipe for whoever opens its other end, a lock for who
holds it -- are said to be so (`IO_LONG`) and are made 256 at once: were there 16 for them,
16 readers of pipes would keep out the 16 writers that they wait for, for good.
Each sort has its queue, in order. The threads beyond 16 end as they find
nothing to do. Where the system gives no thread and every helper there is has
a call of the second sort to make, one more of those is over at once with
`-ENOMEM`, and one of the first is made in place.

*How one ends.* A call that has begun goes on until it has its answer, and
who cancelled it waits for that, but for two sorts. One that says so (`IO_MAY_LEAVE`) is
over for its caller at the cancel or the deadline while the helper goes on;
its buffer is then the helper's, and its answer is given to its `drop`. One
that can be cut short (`IO_CUT`, and each open) is told to end. It has a word of
its own for that (`io_cut`), which it asks before each call of the system's
and after each that a signal ended; and the call that it is in is ended by a
signal, `SIGRTMAX - 2`, whose handler does nothing and is installed without
`SA_RESTART`. The record is over once the call is, some hundredths of a
millisecond later: cancelled where it had nothing, and with its own answer
where that came first, so that a caller knows whether it has the lock or the
descriptor. The word and the signal are both needed. A signal
that comes before the call has begun ends nothing, so it is sent again after a
millisecond, after two more, four, and so on up to a tenth of a second, until the
call is over; and one that comes late, when the helper is in its next call, finds
that one's word unset, and it is made again.

`SIGRTMAX - 2` is sent by the interface alone and to its helpers alone. From the
first open or lock that a helper makes it does nothing, where it ended the
process before. It is taken only where nobody has it: a program that has a
handler for it, by foreign code, or that was begun with it ignored, keeps that
and gets none from here, and its calls are left to the helpers as those of
`IO_MAY_LEAVE` are. What such a program sees is that an interrupt is raised at
once where a fiber waits for an open or a lock, and that the call goes on: a file
that is open after that is closed again, so that who has the other end of the
pipe finds this one open for a moment, and a lock that comes after it is given
back. What a program executes finds the signal as it was. On Windows
`CancelSynchronousIo` does the same. Where the system has neither the calls are left.

### What each system does

| The interface | Linux, `epoll` | Linux, the ring (`uring`) | Windows, `port` | in place, `place` |
|---|---|---|---|---|
| a context | an epoll set and an eventfd in it | a ring of 256 entries (one issuer, completions run when it waits), and an eventfd that the ring polls | a completion port, a timer that posts to it, and handles of AFD's, the driver under Winsock | a bell (an eventfd, a pipe, an event) |
| which it is | wherever there is Linux and no ring | the first on the list: `open` makes the ring and asks for what it needs ([The ring](#the-ring)); where anything of that is refused, the hub asks the next, `epoll` | wherever there is Windows of 64 bits | what every other system, a VM without threads and one for Windows of 32 bits have |
| `io_submit` of a socket's kind | a call that does not wait; if it would have, the descriptor is armed for one event and the call is made again when it comes | an entry of the queue, handed over by the next `io_wait` or `io_flush`; its `user_data` is the record. Nothing is tried first, so a record is over at once only for a mistake. Of two that take from one stream, or write to it, the second is handed over when the first is over: the kernel would begin both | a receive into a buffer: overlapped, on a socket tied to this port. All else as `epoll` has it: a call that does not wait, and where it would, AFD's poll and the call again | the call, which waits as long as it does, to the deadline or the user's interrupt; always over at once |
| `IO_READ`, `IO_WRITE` of a file | the call, in place: a file is always ready, and what the page cache has is quicker read than handed over; `IO_SLOW` goes to a helper | at an offset: `READ`, `WRITE`, `IO_SLOW` or not: what the page cache has the kernel reads as it is handed the entry, for the rest it has threads of its own. Where the descriptor stands: as with `epoll` | two reads in place, then overlapped, by a second handle of the context's; a write in place, `IO_SLOW` by a helper | the call |
| of a pipe, a terminal | as a socket, by a call that does not wait whatever the descriptor's mode (`sys_try_fd`) | a pipe: `READ`, `WRITE`. A terminal or a device: `POLL_ADD`, and then the call as with `epoll`, since a thread of the kernel's would wait in it | an end that this process keeps (`sys_pipe_kept`): overlapped. Any other, and a console: a thread of the system's pool | the call |
| `IO_OPEN` | a helper, since it waits for the other end of a pipe, and is cut short as [Helpers](#helpers) says | a helper: the ring's own `OPENAT` does not wait for the other end where it is made at once, and has a few threads of the kernel's for all that do | a helper | a helper, or here where there is none |
| files' and paths' other kinds (`IO_STAT`, ...; no primitive asks for one that names a path: *Calls on a path*) | as a file's read | `STATX`, `UNLINKAT`, `MKDIRAT`, `RENAMEAT`, `LINKAT`, `SYMLINKAT`, `FSYNC`, and `FTRUNCATE` where the kernel has it. A stat of a descriptor is made in place: it waits for nothing | a helper | the call |
| `IO_POLL` | the event | `POLL_ADD` | a socket's: AFD's poll. A pipe or a console is looked at every 10 ms | `sys_net_wait`, `sys_poll` |
| `IO_CHILD` | the process' descriptor in the set; before Linux 5.3 it is asked every 5 ms | `WAITID`, which leaves the child to be waited for; before Linux 6.7 a `POLL_ADD` of the process' descriptor, or as with `epoll` | a wait on its handle by a thread of the system's pool (`RegisterWaitForSingleObject`), which posts to the port | the wait |
| `IO_CALL` | a helper | a helper | a helper | a helper, or here where there is none |
| `io_cancel`, but of what a helper is in ([Helpers](#helpers)) | the record is over at once: nothing of it is in the kernel | `ASYNC_CANCEL`, handed over as the others are; the record comes with its completion. One that was not handed over yet is over at once | `CancelIoEx`, for a thread `CancelSynchronousIo`; the same | nothing is in flight but what a helper has |
| `io_wait` | `epoll_pwait2` (`epoll_wait` before Linux 5.11, in milliseconds) | one `io_uring_enter` that hands over what was gathered and waits, with the time as its argument; none where something is over already and nothing is to be handed over | `GetQueuedCompletionStatusEx`; a time is a timer of high resolution | the bell |
| `io_wake` | a write to the eventfd | `MSG_RING`, a completion put into the other ring, where the caller has a ring too (`from`); else, or where that fails, a write to the eventfd | `PostQueuedCompletionStatus` | the bell |
| `IO_LAZY` | a buffer is made for a try, and given back if there was nothing | a buffer of the ring's own, which the kernel chooses as the bytes come (`BUFFER_SELECT`; 256 of 16 KiB, made when a context first asks for one), given back when the record is submitted again or freed (`release`), by whichever thread. Where all are out, or more is wanted than one holds: `POLL_ADD`, then a buffer and the call | as `epoll` | a buffer |
| `IO_OR_READY` | the event, and no try | a buffer of the ring's own; where that cannot be, `POLL_ADD` and no call after it | a receive: a call that does not wait, and then AFD's poll and none. Of `IO_READ` nothing, since the system has no read that does not wait | nothing |
| `IO_REPEATS` | nothing: the descriptor stays in the set in any case | with `IO_LAZY`, a receive on a stream: one multishot `RECV` for the descriptor, which goes on for as long as somebody takes what it brings. An `ACCEPT` stays an operation each time, since a multishot one does not say who connected | nothing | nothing |
| `IO_CLOSE` | the system takes it out of the set | the core cancels each. A multishot receive is given up, and the kernel called for it, before the descriptor is closed (`forget`): what the kernel receives from stays open | the same as `CancelIoEx` for each | the call; it waits for a call another thread is in |
| the end of a context (`io_free`), which waits a tenth of a second for the calls that it cuts short and leaves what is not over then to its helper | what is in flight ends at once | waits until the kernel has let go of every record | the same | nothing to do |

A context may be refused what the first one of the hub was given. Then it
has the next backend on the list, and the contexts work together all the
same: they share descriptors through the hub, not through their backends.
Who wants them all alike looks at `io_backend` and makes
the hub anew by the name of the one that all can have.

### The ring

`runtime/sys/io_uring.c` makes the three calls of the system itself, with no
library, and what it uses of the kernel's interface is written down there, so
that the runtime builds where `linux/io_uring.h` is old or missing. Whether
there is a ring is found out by making one, for each context. This is what it
must have, all of it in Linux 6.1:

| | |
|---|---|
| to be made with (`io_uring_setup`) | `SINGLE_ISSUER` and `DEFER_TASKRUN`, `TASKRUN_FLAG`, `SUBMIT_ALL` |
| features | `SINGLE_MMAP`, `NODROP`, `SUBMIT_STABLE`, `RW_CUR_POS`, `FAST_POLL`, `POLL_32BITS`, `EXT_ARG`, `NATIVE_WORKERS`, `CQE_SKIP` |
| operations (`REGISTER_PROBE`) | `RECV`, `SEND`, `RECVMSG`, `SENDMSG`, `ACCEPT`, `CONNECT`, `READ`, `WRITE`, `POLL_ADD`, `ASYNC_CANCEL`, `STATX`, `FSYNC`, `UNLINKAT`, `MKDIRAT`, `RENAMEAT`, `LINKAT`, `SYMLINKAT`, `MSG_RING` |
| to be entered | the first `io_uring_enter` hands over the poll of the context's eventfd |
| used where it is there | `WAITID` (Linux 6.7), `FTRUNCATE` (6.9); a number of the thread's for the ring (`REGISTER_RING_FDS`), which saves each call a look-up and of which a thread has 16; buffers to choose from (`REGISTER_PBUF_RING`), when they are first wanted |

Whatever is refused, and by whatever -- an older kernel, a filter that
answers `ENOSYS`, `EPERM` or `EACCES` to any of the three calls,
`kernel.io_uring_disabled`, no memory -- the context has `epoll`, nothing is
said, and `io_backend` tells which it is. Some kernels count a ring's memory
against its user's limit on locked memory (`RLIMIT_MEMLOCK`), and that of a
ring that is gone for a while longer, and refuse with `ENOMEM`; Linux 6.18.58
gives a ring under a limit of 0.

What a caller can tell from `epoll`:

* A record is in flight when it was submitted, also where the socket had
  data. Who wants it at once tries first, by the calls that do not wait, and
  says so (`IO_TRIED`).
* An operation on a path that opens nothing, and one at an offset of a file
  whose bytes are not in memory, is made by a thread of the kernel's: the owner does not wait for
  a disk. Where a file's descriptor stands it is read and written by the calls
  of those names, in place or by a helper (`IO_SLOW`): they move that place
  under a lock, which a ring does not take, so that two contexts would read
  the same bytes and write over each other's.
* Two operations that do not take from one stream or write to one have no
  order between them, be they on one file or on one path.
* A descriptor that was closed past the interface (`sys_close_fd`) stays open
  in the kernel while something is in flight on it, and what is asked of the
  number afterwards, in the same direction, waits behind that. `epoll` finds
  such a close out, the ring does not.
* What a multishot receive brings while its record is not submitted waits in
  the context, in a few buffers, after which the kernel is told to stop until
  somebody asks again. Whoever receives from the descriptor by this context
  has that first, in order. But it is out of the socket: nothing else sees it
  -- not an `IO_POLL`, a peek or an `IO_RECVMSG`, not a call past the
  interface, and not another context. So a record that says `IO_REPEATS` and
  `IO_LAZY` keeps the receiving on its descriptor to one context.

What the two cost, counted on Linux 6.18.58 on x86-64 by `build/io_test
--count` ([testing.md](testing.md), *Operations that wait*), in calls of the
system and in instructions of the process itself; the kernel's own are not
in them:

| | the ring | `epoll` |
|---|---|---|
| a server echoes a message of 64 bytes, 1 connection | 2.00 calls, 2630 instructions | 2.1 to 2.9 calls, 1100 instructions; 4.00, 1520 where its receives say `IO_TRIED` |
| the same, 100 connections | 0.03 calls, 1500 instructions | 2.1 to 2.8 calls, 1180 instructions |
| the same, 1000 connections | 0.00 to 0.03 calls, 1490 instructions | 2.2 to 3.0 calls, 1190 instructions |
| its receives say `IO_LAZY` and `IO_REPEATS`, 1000 connections | 0.00 to 0.02 calls, 1550 instructions | 2.2 to 2.4 calls, 1550 instructions |
| a block at an offset of a file that is in memory | 1.00 calls, 1340 instructions | 1.00 calls, 340 instructions |
| two contexts wake each other, a wake and the wait for it | 1.2 calls, 330 instructions | 1.6 calls, 280 instructions |

So the ring is for many at once. Where a context waits for one thing at a
time it saves a call or none, and costs twice the instructions and more: the
operation goes through the list, the queue and a completion where `epoll`'s
is one call that succeeds. A caller that expects its bytes to be there tries
first (`IO_TRIED`), and reads a file that is in memory by the call itself.

What a backend of completions needs of the core is there: `start` may leave
an operation in flight whose completion says how many bytes went (`io_finish`,
which starts the rest of an `IO_ALL`); a completion of -`ECANCELED` that was
asked for says who asked; a completion that arrives at another context
(`IoDesc.first` is who used the descriptor first) is handed to its owner by
`io_finish` too; and
`sys_net_addr_system` and `sys_net_addr_encoded` are the addresses in the
form the kernel wants.

### Windows' port

A packet of the port can say that a socket was read, and not that it could
be. What is asked of the port itself, and what goes another way
(`runtime/sys/io_win.c`), is as it is for these reasons; the figures are of
Windows 11 (22000) on a busy machine, so they compare and no more.

* *A receive is overlapped, a send is not.* A round of a byte there and back
  on a Unix socket is 18,500 cycles where the receive is overlapped, 21,500
  by AFD's poll and a call after it, and 10,900 where nothing is waited for.
  A send that is overlapped and called off says that it sent nothing, and all
  of its bytes arrive, so `op->moved` could not be told: it is made by a call
  that does not wait. An accept and a connection bring no bytes, and by
  readiness cost what `AcceptEx` and `ConnectEx` do (736,000 cycles and
  758,000).
* *A handle has one port for good*, so a socket is received from by overlapped
  calls in the context that did so first (`tie`). In any other -- a listener
  that all workers share, a connection that moved -- it is asked about by
  AFD's poll, which is no handle's of the socket's port.
* *AFD's poll* is what `select` and `WSAPoll` are made of; it is not
  documented, and libuv, mio and wepoll ask it as this does. Of two polls
  that a thread has under way on one handle the system tells the first of what
  either asked for, and the second of nothing, ever. So a context has one on a
  socket, for all that wait there, and calls it back when one more comes that
  wants something else; and a context beside the socket's first asks by a copy
  of the handle, since a thread may have had both. 32 polls share a handle of
  AFD's: to call one off, the system looks through all of the handle's
  (76 us each with 4,000 on one, 5 us with 32).
* *A file is read by a second handle*, since one that is overlapped has no
  position and the calls that a program makes now want one. The descriptor
  stays what it was: the C library's, inherited, copied, locked as before. A
  context's own handle on the same file (`ReOpenFile`) is overlapped and tied
  to its port. Its reads take the descriptor's position, move it past what
  they ask for, and give back what did not come, so reads of both sorts, in
  any context, take turns. The handle costs as much as opening the file
  (300,000 cycles, a cached read of 4 KiB 20,000 in place and 31,000 by the
  port), and most files are read by one read and one that finds the end:
  those are made in place. Where Windows refuses the handle, or a lock of the
  process's own keeps it out, so are the rest. A write is a copy into the
  cache, or, where the file grows, done before Windows returns from it however
  it is asked: in place.
* *A pipe* that `_pipe` makes, or that was inherited, cannot be overlapped, and
  a thread in a read of it holds up every other call on that end, also one
  that asks whether there is something, and its closing. So a thread of the
  system's pool reads it for the context, and `IO_CLOSE` calls the thread off
  first; who closes it past the interface waits for a byte. `sys_pipe_kept`
  makes a pipe whose ends that this process keeps are overlapped, and the other
  one as a child expects it.
* *One thread has such an end at a time* (`End`, `sys_win.c`), whichever
  context's, and whoever asks has it too, for as long as that takes: between a
  look at whether it is free and the question another might begin a read, and
  the question would wait for the read's end, on a worker. Who finds it taken
  comes again after 10 ms, and `sys_poll` takes it for not ready. The end is
  what Windows has one lock for: the descriptors that are duplicates are one,
  so are the standard output and the standard error that go to one pipe, and so
  are both ways of a pipe that is open for both.
* *A pipe that is read and written by one descriptor* could never be written
  while a thread waits in a read of it. No thread does: the end is looked into
  every 10 ms, and a write comes in between. A write that waits for room keeps
  the reads away until it is over: where both sides write more than the pipe
  holds before they read, they wait for each other. A standard input that is
  open for both, as some programs start their children, is read by a thread
  that waits, where the standard output and error are not the same end, until
  the program writes to it as well.
* *A console* is read by a thread too, by a handle of the context's own, that
  goes when a read is given up: the console goes on with that read, and gives
  it the next line. What was typed of a line that nobody has ended goes with
  it.
* *A write to a pipe that is given up* does not say how much of it was read
  meanwhile. It is asked for in parts of 64 KiB, so `op->moved` may be short
  by the last of them; everywhere else it is exact.
* *A time* given to the port's wait is rounded up to the system's tick: a
  sleep of 1 ms ends 14 ms late. A timer of high resolution for which a packet
  waits (`NtAssociateWaitCompletionPacket`) ends it 0.8 ms late, and changes
  no setting of the system, as `timeBeginPeriod` would. The timer is set again
  only where the time is another one.

Without the wait packets (before Windows 8) `port` does not open, and the
calls are made in place.

### What is settled by it

Four things that a thread that waited by `sys_poll`, `sys_read_fd` and the
rest had wrong or open, and that a context has not:

* *A signal does not wake a wait on another thread.* The system runs the
  handler on whichever thread it likes. So the handler calls `io_wake` for
  the context that is to hear of it; that is why it may. Where the signal
  does meet the waiting thread, `io_wait` says `IO_SIGNAL`. A wait of the old
  calls is as it was ([Interrupts](#interrupts)).
* *A descriptor closed while another thread uses it* was its caller's fault,
  and what waited could end up on a stranger's. By `IO_CLOSE` it is an end
  like the others. A descriptor closed past the interface (`sys_close_fd`)
  is still the caller's fault: `epoll` finds it out only when the number is
  used again, and then ends what waited with `-EBADF`; `port` does so then at
  the latest; the ring does not.
* *Two threads on one socket disturb each other on Windows*, where a call
  that is not to wait (`NET_MSG_DONTWAIT`) switches the mode of the socket
  and back. A context never does that: the hub makes a socket non-blocking
  once for the process (`io_nonblocking`), or the call is overlapped.
  `sys_net_dontwait` says which systems have the flag.
* *A wait for nothing but a time could not be ended on Windows* (`sys_poll`
  of no descriptors sleeps). `io_wait` waits at its port or its bell,
  whatever is in flight.

What it does not settle: a context whose owner runs on without looking. It
hears of a wake, a completion and a close only when it next calls
`io_wait`, so an owner that computes for a second holds up a close of a
socket it used. Another thread may look in its place only while the owner is
known to stay away (`io_look_for`), and with the ring only what the owner's thread itself has the
kernel bring (`io_alerted`): that is how the VM's watchdog serves a worker that is in C for long
([The watchdog](#the-watchdog)).

### Fork

The child of a fork has the thread that called it alone. `io_fork_begin`
takes the hub's lock, so that no other thread is in the middle of something
there; `io_fork_parent` gives it back. A context's own lists have no lock, so
where there are other owners they are stopped, outside the interface, while
the fork is made. In the child `io_fork_child` gives up
every context without a word to the system, since the epoll set, the ring and
the descriptors are the parent's too, and begins the caller's again, empty:
what was in flight is in flight in the parent alone, its records are freed
here, and the caller's timers stay.

### Its tests

`tests/runtime/io_test.c` asks all of this of the interface alone -- each
kind, a cancel before, during and after, a completion against its deadline
again and again, a wake at every moment of a sleep, a hundred connections, a
full pool, a descriptor closed under operations of several threads -- and
says nothing of a backend but its name (`--backend`), so that the ring and
the port are held to the same file. `io/*` runs it on each backend, on an old
Linux (`--old`, whose filter takes the newer calls away), without threads,
under the sanitizers, and on Windows, where a console is a pseudo-console
with the test itself at its other end; `tests/runtime/timer_test.c` holds the
heap of timers to a plain list. `--late NS N` is no test: it reports how late
N sleeps end; nor is `--ringless COMMAND`, which runs a command under a
filter that refuses it the ring. What fibers make of it is `tests/fibers`'
(`sleeps`, `asks`, `pipes`, `children`, `sockets`, `interrupts`, and
`fibers/io` for the names of the backends).

What epoll never does and those two do, the core is held to under the
sanitizers too, by a backend of the tests (`late`, `tests/runtime/io_late.c`): nothing
is over as it is submitted, a completion comes some looks after its
operation, that of a cancelled one too, the system touches the buffer until
then, some completions come to another context than their operation's, and the
buffer of a lazy record is the backend's.

## The scheduler's queues

Which task a worker runs next where several workers share the work, how one
that has none finds some, and how it sleeps and is woken, is a module of its
own, `runtime/scheduler.c` (`runtime/scheduler.h`), which knows nothing of a
VM, a heap or a value: a task is a `SchedTask` in something of the caller's,
a worker is a number, and a sleep and a message are two functions of the
caller's: for the workers of a program the context of their operations
(`sleeps` and `wakes`, `runtime/fiber.c`; [Workers](#workers)). A program with one
worker does not come here, and keeps the plain queue of
`runtime/fiber.c`, with its order and its counts.

**Where a task waits its turn.** A worker has a *slot* for the task that was
made ready last, which runs next, since what it needs is in the caches; a
*deque* of 256 places for what the slot held before, of which its owner takes
the newest and others the oldest (Chase and Lev's); and a queue *behind*, first
in, first out, for a task that gave up its turn and for what the worker heard
of from outside. One *injection queue* for all, under a lock, takes what no
worker made ready. All of them can be taken from by every worker, the slot
too: whatever lies behind a task that computes for ever is somebody else's to
run. After three tasks from the slot the other queues have a turn, and every
61 tasks the queue behind and the injection queue come first once each. (A worker
that is awake asks for what is in its slot alone first, `sched_slot`, which is an
exchange and few steps more; it gives none where another queue has its turn and
anything in it, or where the worker has others to tell of what it heard, and
`sched_next` says then what runs. Both count the same turns.) The
oldest task of the deque comes first only when a task's time is over, which
the caller says (`sched_other`), in turn with the oldest of the other two, and
not by the count of tasks: a program that forks and joins has few tasks ready
at once because the newest are finished first, and one of the oldest begun in
between adds a whole branch. When it was one in 61 as well, a tree of small
tasks on one worker had 14,383 ready at once, and 20 without.

A queue of a worker's that is full gives its older half to the injection queue
and does not grow: a growing array would ask for memory where a task is made
ready, which cannot fail, and the old one would have to be kept until no thief
reads it, while a worker with 256 tasks waiting has enough for all. The half is
told of (below) as soon as it is there.

**Finding work.** A worker with nothing of its own looks at every other worker
once, in an order drawn anew, and at the injection queue, and takes one task;
from a deque with more than 32 it takes half. Workers that sleep are passed
over by a word of bits, without a look at their memory. At most half of the
workers that are awake search at once. Nobody looks around in a loop for work
to come: after one round the worker goes to sleep.

**Sleeping and waking.** Whoever puts a task in a queue then sees to it that
a worker comes by: if one searches, that is enough; if none does and one
sleeps, it is sent a message, and counts as a searcher from that moment on.
So a hundred tasks made ready at once wake one worker, and the last searcher
to find a task wakes the next, if there is a task for that one: it says that it
searches no more, and then looks. A worker that is to sleep registers first and
then looks at every queue once more, every worker and not the last searcher
alone, since one that was not allowed to search may be the only one to see a
task that was put down meanwhile. Between the two there is a fence, as there
is one between a task put down and the look for a sleeper, so that not both
miss the other. The look is a fence and a plain read of one word: with nobody
asleep, making a task ready writes nothing that another worker reads.

**One of those that sleep watches.** Two fibers that wait for each other keep
one worker busy: each makes the other ready and waits, and its worker runs that
one from its slot in less time than another takes to wake. When each such task
woke somebody, a program that passes a value round a ring of fibers sent 32,538
messages on two workers, of which 32,079 brought one that found nothing, and
took more than three times as long as on one. So as long as another worker is
awake one of those that sleep *watches*: it sleeps for 50 microseconds at most,
and then searches as if it had been sent a message. While there is one, a task
that is put in an empty slot is told to nobody. What is put anywhere else -- in
a deque, since the slot was full, in the queue behind, in the injection queue --
wakes a worker at once: that is work for another.

A watch that finds nothing is followed by one of twice the length, up to 400
microseconds, and one that finds a task by one of 50 again. After ten
searches at which no other worker had made anything ready the worker gives up
and sleeps until it is sent a message; and as nobody watches then, the next task
in a slot sends one. Who goes to sleep last does not watch, and one that does as
all others go to sleep finds nothing once more and sleeps as they do. So a
program that waits, or whose fibers all sleep, has no worker that wakes by
itself.

How long a task that is ready may wait beside a worker that sleeps has a bound,
therefore: in a slot the longest watch, a search, and what the system adds to a
timed sleep; anywhere else what a message takes. On the machine that the
numbers were measured on, a virtual one with Linux, a sleep of 50 microseconds
took 77 at the median and 151 in 99 of 100, and one of 400 took 481 and 568:
some half a millisecond. Where the workers wait by `epoll` it is 50 more, by
which Linux puts such a sleep off. Windows ends any sleep as short as these
half a millisecond late, and up to 1.3: there it is two. The three numbers are
settings, since another machine may want others: `runevm --watch=N` and
`--watch-most=N` in microseconds, and `--watch-looks=N`. With `--watch=0`
nobody watches, and a task in a slot wakes a worker as any other does.

A worker sleeps in the context of its operations
([Operations that wait](#operations-that-wait)), so what wakes it may be a
completion or a time of its own, and not a message; `sched_next` then gives
`NULL`, and the caller hears its context, says what became ready
(`sched_behind`) and asks again before it runs anything. What another thread
leaves for a worker, a timer it is to wait for or an operation to start, it
announces by `sched_tell`: a worker asleep until a later time gets a message,
and one that is awake hears its context once more before it sleeps.

**A task that waits is in one place.** Who takes a task may run it at once. So
a task that waits is first made known to who will wake it and then put away,
its context saved and its worker off its stack, and only then does the worker
let go of it (`sched_leaves`). One that is woken before that is put in no queue
by who wakes it: each of the two writes the task's word by one exchange, and
the second puts it in a queue. Where nobody can have been told of it yet the
worker lets go of it before that (`sched_lets`), as it does with a fiber that
parks (`parks_at_once`, `runtime/fiber.c`): who wakes it finds it let go of,
and neither exchange is made. From where the fiber has said that it parks it is
another's then, and its last worker reads nothing of it. The task that a
program begins with came from no queue, and is said to be its worker's
(`sched_holds`). A task that is made ready twice ends the process, since two
then believe that it is theirs.

**The rest of the caller's.** While all workers stand still `sched_each`
gives every task that is ready, for the roots of a collection; `sched_over`
ends the whole for good; `sched_alone` begins again with one worker in the
child of a fork.

**How many there are.** A program that may have sixteen workers has one until it
spawns, and one again in the child of a fork. So a scheduler begins with one,
and that one says how many there are before it starts the others
(`sched_lives`): else the only worker of a program that waits for ever would
wait for fifteen that do not exist, and never be told that it is alone.
`alone`, which a sleep is given, was so at one moment, and is a reason to look
for a deadlock and no proof of one.

A thread that watches the workers has nothing to do while they all sleep. It
says that it rests and then asks `sched_asleep`; a worker looks at what was said
each time it comes out of `sched_next`, in which alone it sleeps, and wakes it. It has to look there and not
as its sleep ends, since it is counted as asleep a little longer than it
sleeps, and one whose last look finds a task was counted and never slept.

`sched_counts` says what was done: tasks, steals, looks at
other workers, sleeps, messages, and messages for nothing (`runevm --stats`,
[What is counted](#what-is-counted-and-the-events)).

**What it is held to.** The rule by which workers sleep and are woken is
`allcheck` of `tests/concurrency/models/Park.tla`, and what a context of
operations adds to it `Ring.tla`; `tests/runtime/scheduler_test.c` forces
each counterexample of those models on the C, runs thousands of tasks on 2 to
16 threads and counts each once; and GenMC tries every execution that the
memory model of C allows in a few steps of the file as it stands
([testing.md](testing.md), *The scheduler's queues*).
