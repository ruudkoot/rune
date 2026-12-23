# What the JIT still pays for reals and 64-bit numbers

Claude, 2026-12-23, during the ir-and-optimization roadmap. The owner asked
whether the raw slots that native code had just been given would suit the
JIT too, and for the answer to be written down for a later roadmap. Nothing
here is planned or built.

## The short answer

They would work, for at most 3% of the instructions of the programs measured
(`nucleic`; under 1% of the others). The JIT keeps most of these numbers raw
already. What it pays for is elsewhere: reals stored as words in records and
arrays, loops that convert a real each time round, and reals passed as
arguments and results.

## What was measured

Rune's words are tagged. A real, or a number of 64 bits, is raw while it is in
a machine register of its own (its home, `runtime/register/README.md`) and is a
word, or a pointer to a box, everywhere else. Between the two lies a
conversion: about six instructions to encode, eight to decode, and thirty or
more where the number has no word and needs a box.

`bin/runevm-conv --jit-stats` counts the conversions that compiled code makes
as it runs. The table is of ten of MLton's benchmark programs at `-O1`, all of
their code at tier 2 (`--jit=all --jit-tier=2`), on the campaign's branch at
6996556d57. A share is the count at those weights over the program's machine
instructions (`perf stat -e instructions:u`). **So each is an estimate, and an
upper bound**: storing a number raw still takes a load or a store.

| Program | Kept across a call | Arguments and results | Fields of records | Arrays and refs | Other arithmetic | All |
|---|---:|---:|---:|---:|---:|---:|
| `nucleic` | 3.3% | 1.5% | 20.9% | 0 | 16.2% | 42% |
| `raytrace` | 0.2% | 7.5% | 13.5% | 11.2% | 2.0% | 34% |
| `ray` | 0.8% | 1.6% | 20.1% | 0 | 10.7% | 33% |
| `barnes-hut` | 0 | 1.5% | 19.3% | 1.6% | 6.4% | 29% |
| `tsp` | 0 | 6.4% | 15.5% | 0 | 4.4% | 26% |
| `fft` | 0 | 1.1% | 0 | 15.5% | 2.4% | 19% |
| `simple` | 0.4% | 1.5% | 0 | 1.0% | 13.8% | 17% |
| `matrix-multiply` | 0 | 3.8% | 0 | 0 | 10.5% | 14% |
| `mandelbrot` | 0 | 0 | 0 | 0 | 7.9% | 8% |
| `tensor` | 0 | 0.8% | 1.5% | 0 | 2.9% | 5% |

- *Kept across a call* is what raw slots would save.
- *Fields* counts reals read from tuples and constructors and written into
  them, and the few made words for other reasons (a `MOVE`, a constant).
- *Arrays and refs* is `Array.sub`, `Array.update` and their like on a
  `real array`, whose elements are words.
- *Other arithmetic* is an operand that arrives as a word, or a result that
  leaves as one. Which of them could stay raw was not looked into.
- Calls into C and allocations come to 0.1% at most.

These programs convert less than they did. `docs/plans/performance-64bit.md`
(*Experiments 1 and 5, run*) counted 1,883M conversions in `tsp` on 2026-10-04
and 499M in `raytrace`; now they are 1,229M and 378M.

## Why native code gained more

Native code (`rune --native`) kept such a number in its frame as a word, and
encoded or boxed it at each call. Raw slots took 17.7% of the instructions of
`nucleic` and 8.1% of `matrix-multiply` there, the smaller frames that came
with them included. In loops over 64-bit numbers it had boxed every operation,
where tier 2 had not. Instructions for each pass of a loop:

| Loop | Native, before | Native, now | Tier 2 |
|---|---:|---:|---:|
| FNV-1a over `Word64` | 277 | 21 | 27 |
| xorshift | 601 | 31 | 54 |
| a number past 63 bits kept across a call | 128 | 35 | 124 |

**The last row is the case for raw slots in the JIT.** A number past 63 bits
has no word, so tier 2 boxes it to keep it across the call. A program that
hashes or draws random numbers and calls a function in its loop pays that each
time round. None of the ten programs above does.

## What could be done

In the order of what the table says they are worth:

1. **Reals stored raw in records and arrays.** Up to 14 to 21% of five
   programs, and 11 to 16% of the two that use a `real array`. Native code
   reads the same objects, so it should gain as well (not measured). It is the
   largest piece of work: the collector has to know which fields are raw, and
   polymorphic code that reads a field has to ask. `performance-64bit.md` has
   the costs, as its remedies C and E, and an estimate with that test in it: 8
   to 12% of the instructions of `raytrace`, `ray` and `barnes-hut`. The owner
   deferred raw fields then (2026-10-04). They are option C of the
   ir-and-optimization roadmap's D16, which took B.
2. **Loops that keep their reals raw.** Up to 10.5% of `matrix-multiply`, 14%
   of `simple` and 8% of `mandelbrot`. `matrix-multiply` decodes both factors and
   the sum, and encodes the sum again, on every round. It is the JIT's work
   alone (`choose_homes` in `runtime/register/jit/compile.c`), and the first
   step is to find why those reals are words there.
3. **Reals passed raw between compiled functions.** Up to 7.5% of `raytrace`,
   6.4% of `tsp`, 3.8% of `matrix-multiply`. Tier 2 passes arguments in
   registers, but a function with one parameter whose home is raw gets none of
   its arguments so (`param_homes`, the same file), and a real is returned as a
   word.
4. **Raw slots for what is kept across a call.** Up to 3.3% of `nucleic`, and
   the boxes of numbers past 63 bits.

The last two are harder in the JIT than in native code. Compiled code may leave
for the interpreter after any instruction, and the interpreter, the debugger,
an image and the frames' walk read every slot as a word. A frame with raw slots
would need a record, for each call, of which registers are raw and where, and
something to make them words again when anyone but its own code looks.

## Measuring it again

`make bin/runevm-conv`, then `runevm-conv --jit=all --jit-tier=2 --jit-stats`.
As built, it books what is loaded after a call under the instruction that
follows, and a function's arguments under its first instruction, so that the
calls look cheaper than they are. The split above comes from a scratch copy
that counts those apart. Its patch, the raw counts and the script that makes
the table are in the campaign's drafts
(`~/.cache/claude-rune-drafts/ir-and-optimization/impl/jitconv/`).
