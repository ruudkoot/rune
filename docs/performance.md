# Performance

What it costs to run a program with Rune and to compile one: now, against Rune
as it was before the work of December 2026 on its optimisations and its native
code, and against MLton, Poly/ML, SML/NJ and MLKit, and GHC for Haskell. The
plan and the record of that work is
[plans/performance/ir-and-optimization.md](plans/performance/ir-and-optimization.md).

Measured on 2026-12-24. *Now* is the commit `7e1589d2bb` for native code and
`a6f1537eec` for the rest: between the two only the making of native code
changed, and both compile every program of the three sets below to the same
bytecode, byte for byte. Where a native figure is of `a6f1537eec` too, its
section says so. *Before* is `d7adf87ad3`: master at `74e5f1bd76`, where the
work began, with one crash mended.

Two changes came after, and the tables do not have them: native code takes a
table for a match wherever the JIT does, and both compare one after the other
where the cases are two to four. In executed instructions they move MLton's
programs by 0.02% natively and by -0.06% on the JIT, where `logic` gains 1.8%,
and `tests/perf` by -0.75% natively.

In short, in executed machine instructions, by geometric mean:

* **Running a program** by Rune's JIT takes 0.834 of what it took, over MLton's
  49 benchmark programs at the default level, and as native code, which Rune
  makes by itself now, 0.573.
* **Against MLton's code** for the same programs, that is 3.75 times the
  instructions by the JIT and 2.58 natively, where it was 4.50.
* **Compiling a program** takes 0.967 of the VM's instructions that it took, and
  1.070 of the machine's: the compiler has grown, and the JIT has more of it to
  compile.
* **Rune's compiler compiling itself** runs 2.5% fewer instructions than before,
  and 19.1% fewer as native code; the kernel of the theorem prover HOL4 at work,
  31.5% fewer.
* **Haskell**, by rhc, runs in 0.40 of the instructions it took at the default
  level, which is 4.8 times those of GHC's `-O1`.

Which programs run more than before, what is still behind the others and why,
and what each optimisation is worth are below, with how to measure all of it
again.

## The configurations

Rune compiles a program to bytecode, which its virtual machine, the VM, runs.
The VM interprets it and compiles what is hot to machine code with a JIT of two
tiers, the second of which keeps values in registers. Or Rune makes an
executable of machine code, without the JIT.

| Name | What runs |
|---|---|
| tier 2 | the register bytecode of `bin/rune` on `bin/runevm --jit=all --jit-tier=2`: every function compiled by the JIT's second tier when the program is loaded |
| as shipped | the same on `bin/runevm` without options, which compiles a function when it is hot (`--jit=opt`) |
| native | the executable `rune --native -o PROG` makes ([native.md](native.md)) |
| `-O1`, `-O2` | the compiler's level of optimisation: `-O1`, the default, has the passes that are cheap for what they gain, `-O2` more for the run ([ir.md](ir.md), *The optimisation levels*) |

`bin/rune-measure perf-cycles` and `make perf` name more: `rune:stack` is the
stack bytecode on `runevm-stack` ([bytecode.md](bytecode.md)), `rune:native` the
executable, `native:HOST` the program compiled by a host on its own Basis
Library, `xc1:HOST` the same on Rune's ([basis-compat.md](basis-compat.md)), and
`jit-MODE` the JIT's levels:

| Level | Options | What is compiled |
|---|---|---|
| `off` | `--jit=off` | nothing: the interpreter alone |
| `baseline` | `--jit=baseline` | a function at tier 1, when its counters say it is hot |
| `opt` | `--jit=opt` (the default) | a function at tier 2, which gives registers homes, when the same counters say so |
| `all` | `--jit=all` | every function at tier 1, when the program is loaded |
| `all+t2` | `--jit=all --jit-tier=2` | every function at tier 2, when the program is loaded |

## How to read the tables

**Instructions, not time.** The figures are executed machine instructions in
user mode (`perf stat -e instructions:u`), but where a table says otherwise. The
machine was shared while they were taken, which moves cycles and seconds by a
quarter and instructions by less than one in ten thousand. Fewer instructions
are mostly less time, but not in proportion: a program whose time goes to
waiting for memory gains less than its count says, and a division takes as long
as dozens of other instructions. The times of 2026-11-23 are at the end
(*Measured on 2026-11-23*).

**Three axes.** A figure about a compiler is of a compiler program, of what
built it, and of what it compiles or runs. A ratio changes one of the three:

* the same compiler and input, built by two compilers: the quality of the
  builders' code;
* two compilers built by the same one, on the same input: the work the compilers
  do;
* the same program compiled by two compilers and run: the quality of their code
  for that program.

**Means.** A ratio over a set is the geometric mean of the programs' ratios,
below 1 where the first of the two runs fewer. *Better* and *worse* count the
programs that move by over 1%.

**The machine.** A Xeon E5-1680 v3 (8 cores, 16 threads, 31 GiB) under WSL2,
with GMP 6.3.0. The hosts are MLton 20241230, Poly/ML 5.9.2, SML/NJ 110.99.9 (64
bits) and MLKit 4.7.25 (`make hosts HOSTS=all`), each at its defaults; GHC is
9.4.7.

## Running programs

The compiler is Rune now or Rune before, each built by itself at `-O1`. What it
compiles and runs are three sets: MLton's 49 benchmark programs, at the sizes of
`tests/perf/mlton-bench.txt`; the 16 programs of `tests/perf` with an expected
output, each run as often as its budget says; and a sample of 40 of the
[benchmark suite](../examples/benchmarks/README.md)'s programs, from SML/NJ,
MLKit, nofib and Sandmark. Every output is the expected one, or MLton's.

### Rune now against Rune before

In parentheses the programs that are better and worse by over 1%:

| Rune now against before | MLton's programs (49) | `tests/perf` (16) | the sample (40) |
|---|---:|---:|---:|
| Tier 2, `-O1` | 0.834 (44, 0) | 0.936 (7, 0) | 0.826 (32, 2) |
| Tier 2, `-O2` | 0.812 (44, 1) | 0.933 (8, 0) | 0.819 (31, 2) |
| Tier 2, `-O0` | 0.852 (39, 1) | 0.446 (16, 0) | 0.890 (34, 0) |
| As shipped, `-O1` | 0.836 (43, 0) | 0.930 (5, 0) | 0.824 (32, 2) |
| As shipped, `-O2` | 0.808 (45, 0) | 0.928 (5, 0) | 0.814 (31, 2) |
| Native, `-O1`, against tier 2 before at `-O1` | 0.573 (49, 0) | 0.667 (16, 0) | 0.609 (39, 0) |
| Native, `-O2`, against tier 2 before at `-O2` | 0.555 (49, 0) | 0.666 (16, 0) | 0.599 (39, 0) |

What that costs and saves besides:

| Now against before | MLton's programs | `tests/perf` | the sample |
|---|---:|---:|---:|
| VM instructions of the run, `-O1` | 0.909 | 0.991 | 0.946 |
| VM instructions of the run, `-O2` | 0.853 | 0.987 | 0.909 |
| Bytes allocated, `-O1` | 0.693 | 0.920 | 0.846 |
| Bytes allocated, `-O2` | 0.427 | 0.918 | 0.782 |
| Bytecode file, `-O1` | 0.964 | 0.983 | 0.977 |
| Bytecode file, `-O2` | 1.011 | 0.986 | 1.103 |
| Tier 2's machine code, `-O1` | 0.953 | 0.992 | 0.965 |
| Tier 2's machine code, `-O2` | 1.013 | 0.996 | 1.087 |
| The compile, VM instructions, `-O1` | 0.967 | 0.972 | 0.962 |
| The compile, VM instructions, `-O2` | 1.031 | 1.000 | 1.057 |
| The compile, machine instructions, `-O1` | 1.070 | 1.102 | 1.040 |
| The compile, machine instructions, `-O2` | 1.107 | 1.118 | 1.090 |

And within Rune now, the levels and the two engines:

| Rune now | MLton's programs | `tests/perf` | the sample |
|---|---:|---:|---:|
| The run, `-O2` against `-O1`, tier 2 | 0.961 | 0.997 | 0.980 |
| The run, `-O2` against `-O1`, native | 0.955 | 0.999 | 0.971 |
| The run, native against tier 2, `-O1` | 0.688 | 0.713 | 0.738 |
| The run, native against tier 2, `-O2` | 0.683 | 0.714 | 0.731 |
| The run, `-O0` against `-O1`, tier 2 | 2.384 | 2.089 | 2.228 |
| The run, `-O0` against `-O1`, native | 2.395 | 2.013 | 2.295 |
| The compile, VM instructions, `-O2` against `-O1` | 1.067 | 1.029 | 1.099 |
| The compile, VM instructions, `-O0` against `-O1` | 0.899 | 0.932 | 0.904 |
| The bytecode, `-O2` against `-O1` | 1.053 | 1.003 | 1.133 |
| The bytecode, `-O0` against `-O1` | 2.446 | 3.290 | 2.649 |
| The compile, VM instructions, to an executable against to bytecode, `-O1` | 2.692 | 2.746 | 1.696 |

### Who runs more than before

Programs that run over 1% more instructions than before:

* tier 2 at `-O1`: MLton's: none; `tests/perf`: none; the sample:
  `last-piece-strict` +5.0%, `black-scholes@large` +1.5%.
* tier 2 at `-O2`: MLton's: `pidigits` +3.7%; `tests/perf`: none; the sample:
  `black-scholes@large` +3.7%, `last-piece-strict` +2.3%.
* native code against tier 2 now, at `-O1`: MLton's: none; `tests/perf`: none;
  the sample: none.
* `-O2` against `-O1` now, on tier 2: MLton's: `pidigits` +12.7%,
  `raytrace-realarray` +9.5%, `raytrace` +8.8%, `barnes-hut` +3.5%, `nucleic`
  +3.3%, `fxp` +1.8%; `tests/perf`: none; the sample: `map_add@large` +6.6%,
  `map_add_duplicate` +5.5%, `mlyacc-smlnj` +2.9%, `black-scholes@large` +1.9%.

Why, from the counts:

* **`last-piece-strict`**: when its full collections fall. In a heap of 3 GB it
  runs 1% fewer instructions than before at `-O1` and 6% fewer at `-O2`.
* **`black-scholes`**: by the JIT's code, in any heap. Tier 2 gives a real a
  machine register by the conversions that saves, less those it costs, a rule
  that gains elsewhere (`nucleic` 13%); by the rule before it `black-scholes`
  runs as many instructions as before. As native code it does not lose.
* **`pidigits`** is half the JIT's compile of a run of 45 million instructions,
  and has more code to compile.
* **`-O2` against `-O1`**: `raytrace`, `barnes-hut`, `nucleic` and `fxp` lose by
  `reworkers`, which passes the fields of a tuple in its place, and without
  which they run 2 to 6% fewer instructions at `-O2`. The others were not looked
  at.
* **Natively** no program runs over 1% more instructions than on tier 2, at
  `-O1` or at `-O2`.
* **In cycles**, which instructions do not show, the seven programs of
  `tests/perf` that divide most take 0.73 to 0.95 of tier 2's natively.
  `dispatch_sparse`, whose `case` names 200 constructors, every fifth of 1,000,
  is the one that took 1.7 times tier 2's on `7e1589d2bb`: native code compared
  in halves there, which the processor cannot foresee, where the JIT has a
  table. It takes the table too since, and 0.79. (`cycles:u`, the least of 15 to
  21 runs, pinned, with other work on the machine; the other 98 programs were
  not measured so, but in none does native code make over 0.13 divisions more
  than tier 2 for 1,000 instructions.)

### Program by program

Instructions against before's at tier 2 and `-O1`, whose count is in the second
column. The last two columns are bytes allocated, now against before at `-O1`.

MLton's programs:

| Program | Before, tier 2 `-O1` | before `-O2` | now, tier 2 `-O1` | now `-O2` | native `-O1` | native `-O2` | bytes `-O1` | bytes `-O2` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `life` | 106G | 0.647 | 0.232 | 0.197 | 0.123 | 0.098 | 1.160 | 0.607 |
| `output1` | 614G | 0.993 | 0.458 | 0.458 | 0.345 | 0.345 | 0.000 | 0.000 |
| `zebra` | 24.8G | 1.000 | 0.578 | 0.548 | 0.424 | 0.413 | 0.516 | 0.455 |
| `md5` | 373G | 1.000 | 0.582 | 0.545 | 0.379 | 0.370 | 0.669 | 0.370 |
| `checksum` | 1.11G | 1.000 | 0.618 | 0.618 | 0.498 | 0.498 | 1.000 | 1.000 |
| `psdes-random` | 328G | 1.000 | 0.640 | 0.592 | 0.396 | 0.365 | 1.000 | 0.000 |
| `boyer` | 1.87G | 0.867 | 0.710 | 0.689 | 0.570 | 0.552 | 0.885 | 0.885 |
| `hamlet` | 4.61G | 1.001 | 0.714 | 0.710 | 0.440 | 0.427 | 0.852 | 0.818 |
| `wc-scanStream` | 1.54G | 1.000 | 0.729 | 0.733 | 0.540 | 0.540 | 0.633 | 0.633 |
| `ray` | 1.20G | 1.000 | 0.735 | 0.560 | 0.521 | 0.363 | 0.786 | 0.457 |
| `wc-input1` | 1.66G | 1.000 | 0.748 | 0.751 | 0.562 | 0.562 | 0.633 | 0.633 |
| `vector32-concat` | 27.8G | 1.000 | 0.776 | 0.776 | 0.474 | 0.474 | 1.000 | 1.000 |
| `DLXSimulator` | 115G | 1.000 | 0.818 | 0.780 | 0.715 | 0.674 | 1.000 | 1.000 |
| `even-odd` | 19.6G | 1.000 | 0.825 | 0.825 | 0.452 | 0.452 | 0.945 | 0.945 |
| `fft` | 25.0G | 1.000 | 0.831 | 0.831 | 0.620 | 0.620 | 1.000 | 1.000 |
| `barnes-hut` | 697M | 1.001 | 0.834 | 0.863 | 0.635 | 0.594 | 1.186 | 0.740 |
| `model-elimination` | 124G | 0.975 | 0.856 | 0.763 | 0.738 | 0.665 | 0.826 | 0.592 |
| `simple` | 884M | 1.000 | 0.859 | 0.851 | 0.517 | 0.513 | 1.001 | 0.910 |
| `fft-realarray` | 18.2G | 1.000 | 0.859 | 0.859 | 0.615 | 0.615 | 1.000 | 1.000 |
| `merge` | 2.31G | 1.000 | 0.870 | 0.870 | 0.764 | 0.764 | 1.000 | 1.000 |
| `raytrace-realarray` | 8.68G | 1.000 | 0.882 | 0.966 | 0.582 | 0.677 | 0.990 | 0.748 |
| `raytrace` | 9.29G | 1.000 | 0.890 | 0.968 | 0.597 | 0.685 | 0.990 | 0.748 |
| `tyan` | 975M | 1.000 | 0.894 | 0.847 | 0.592 | 0.551 | 0.986 | 0.828 |
| `vector-rev` | 47.6G | 1.000 | 0.898 | 0.436 | 0.545 | 0.301 | 0.500 | 0.500 |
| `pidigits` | 43.2M | 1.000 | 0.921 | 1.037 | 0.480 | 0.482 | 1.002 | 0.978 |
| `mlyacc` | 1.69G | 0.964 | 0.924 | 0.918 | 0.628 | 0.620 | 0.989 | 0.952 |
| `tensor` | 177M | 1.001 | 0.929 | 0.880 | 0.527 | 0.473 | 0.850 | 0.368 |
| `imp-for` | 1.95G | 1.000 | 0.931 | 0.931 | 0.550 | 0.550 | 1.000 | 1.000 |
| `knuth-bendix` | 352M | 0.999 | 0.932 | 0.799 | 0.655 | 0.534 | 0.917 | 0.405 |
| `ratio-regions` | 779M | 1.000 | 0.936 | 0.928 | 0.770 | 0.760 | 1.000 | 1.000 |
| `nucleic` | 1.77G | 1.000 | 0.940 | 0.970 | 0.612 | 0.649 | 0.989 | 0.930 |
| `fxp` | 2.37G | 1.000 | 0.942 | 0.959 | 0.473 | 0.472 | 1.013 | 0.949 |
| `vliw` | 743M | 1.000 | 0.948 | 0.912 | 0.628 | 0.588 | 0.900 | 0.900 |
| `logic` | 1.40G | 1.000 | 0.949 | 0.863 | 0.732 | 0.657 | 0.990 | 0.645 |
| `matrix-multiply` | 27.5G | 1.000 | 0.950 | 0.894 | 0.567 | 0.516 | 1.000 | 0.399 |
| `mandelbrot` | 114G | 1.000 | 0.953 | 0.953 | 0.565 | 0.565 | 1.027 | 1.006 |
| `smith-normal-form` | 580M | 1.000 | 0.958 | 0.946 | 0.795 | 0.789 | 1.000 | 0.757 |
| `tsp` | 37.2G | 1.000 | 0.961 | 0.959 | 0.674 | 0.673 | 1.000 | 1.000 |
| `fib` | 31.9G | 1.000 | 0.966 | 0.966 | 0.660 | 0.660 | 1.000 | 1.000 |
| `lexgen` | 1.70G | 1.000 | 0.968 | 0.972 | 0.806 | 0.805 | 1.000 | 1.000 |
| `tailmerge` | 1.51G | 1.000 | 0.977 | 0.977 | 0.921 | 0.921 | 1.000 | 1.000 |
| `count-graphs` | 60.2G | 1.000 | 0.982 | 0.921 | 0.725 | 0.687 | 0.990 | 0.859 |
| `zern` | 220M | 1.000 | 0.988 | 0.984 | 0.691 | 0.691 | 1.000 | 1.000 |
| `vector64-concat` | 20.2G | 1.000 | 0.989 | 0.989 | 0.653 | 0.653 | 1.000 | 1.000 |
| `peek` | 9.37G | 1.000 | 0.991 | 0.796 | 0.519 | 0.405 | 0.986 | 0.986 |
| `mpuz` | 7.20G | 1.000 | 0.994 | 0.994 | 0.740 | 0.740 | 1.000 | 1.000 |
| `string-concat` | 1.83G | 1.000 | 1.000 | 1.000 | 0.734 | 0.734 | 1.000 | 1.000 |
| `tak` | 20.7G | 1.000 | 1.000 | 1.000 | 0.646 | 0.646 | 1.000 | 1.000 |
| `tailfib` | 19.3G | 1.000 | 1.001 | 1.001 | 0.746 | 0.746 | 1.000 | 1.000 |

`tests/perf`:

| Program | Before, tier 2 `-O1` | before `-O2` | now, tier 2 `-O1` | now `-O2` | native `-O1` | native `-O2` | bytes `-O1` | bytes `-O2` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `list_ops` | 257M | 1.000 | 0.538 | 0.538 | 0.436 | 0.436 | 1.000 | 1.000 |
| `string_ops` | 775M | 1.000 | 0.789 | 0.771 | 0.718 | 0.709 | 0.885 | 0.885 |
| `word_bits` | 178M | 1.000 | 0.948 | 0.948 | 0.466 | 0.466 | 0.806 | 0.806 |
| `net_echo` | 295M | 1.000 | 0.951 | 0.938 | 0.763 | 0.762 | 0.999 | 0.999 |
| `intinf_fact` | 19.5M | 1.000 | 0.966 | 0.966 | 0.665 | 0.665 | 0.999 | 0.999 |
| `array_sieve` | 125M | 1.000 | 0.982 | 0.982 | 0.688 | 0.688 | 1.000 | 1.000 |
| `dispatch_sparse` | 213M | 1.000 | 0.988 | 0.988 | 0.754 | 0.754 | 1.000 | 1.000 |
| `tak` | 63.5M | 1.000 | 0.993 | 0.993 | 0.842 | 0.842 | 1.000 | 1.000 |
| `dispatch_wide` | 160M | 1.000 | 0.995 | 0.982 | 0.882 | 0.881 | 0.961 | 0.917 |
| `dispatch_word` | 201M | 1.000 | 0.996 | 0.996 | 0.628 | 0.628 | 1.000 | 1.000 |
| `dispatch_ofint` | 176M | 1.000 | 0.996 | 0.996 | 0.693 | 0.693 | 1.000 | 1.000 |
| `dispatch_negint` | 179M | 1.000 | 0.996 | 0.996 | 0.671 | 0.671 | 1.000 | 1.000 |
| `dispatch_ofchar` | 178M | 1.000 | 0.997 | 0.997 | 0.661 | 0.661 | 0.507 | 0.507 |
| `hash_mod` | 563M | 1.000 | 0.997 | 0.998 | 0.916 | 0.916 | 1.000 | 1.000 |
| `real_nbody` | 176M | 1.000 | 0.998 | 0.998 | 0.441 | 0.441 | 0.763 | 0.763 |
| `fib` | 198M | 1.000 | 0.998 | 0.998 | 0.689 | 0.689 | 1.000 | 1.000 |

The sample (`@large`: the suite's large input):

| Program | Before, tier 2 `-O1` | before `-O2` | now, tier 2 `-O1` | now `-O2` | native `-O1` | native `-O2` | bytes `-O1` | bytes `-O2` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `life-smlnj` | 55.4G | 0.616 | 0.221 | 0.194 | 0.114 | 0.094 | 1.245 | 0.638 |
| `binary-trees@large` | 92.8G | 1.000 | 0.254 | 0.254 | 0.183 | 0.183 | 0.026 | 0.026 |
| `vector-rev_smlnj@large` | 27.3G | 1.000 | 0.529 | 0.529 | 0.338 | 0.338 | 0.500 | 0.500 |
| `vector-rev-mlkit@large` | 48.4G | 1.000 | 0.606 | 0.606 | 0.469 | 0.469 | 0.667 | 0.667 |
| `kitreynolds3@large` | 2.93G | 1.000 | 0.641 | 0.643 | 0.462 | 0.462 | 0.500 | 0.500 |
| `kitreynolds3_no_basislib@large` | 692M | 1.000 | 0.654 | 0.661 | 0.452 | 0.453 | 0.500 | 0.500 |
| `kitqsort_no_basislib@large` | 687M | 1.000 | 0.666 | 0.514 | 0.524 | 0.375 | 1.000 | 0.510 |
| `clausify-strict` | 11.6G | 1.000 | 0.701 | 0.686 | 0.637 | 0.636 | 1.000 | 0.964 |
| `rec_seq_evenodd@large` | 19.6G | 1.000 | 0.825 | 0.825 | 0.452 | 0.452 | 0.983 | 0.964 |
| `gcd-strict@large` | 689M | 1.002 | 0.841 | 0.846 | 0.686 | 0.682 | 1.000 | 1.000 |
| `kitdangle3@large` | 556M | 1.000 | 0.855 | 0.864 | 0.600 | 0.600 | 1.000 | 0.999 |
| `nbody` | 6.28G | 1.000 | 0.870 | 0.871 | 0.653 | 0.653 | 1.000 | 1.000 |
| `professor_game-mlkit@large` | 1.64G | 1.000 | 0.882 | 0.884 | 0.697 | 0.698 | 0.833 | 0.833 |
| `tyan-mlkit` | 1.90G | 1.000 | 0.898 | 0.847 | 0.605 | 0.564 | 0.986 | 0.828 |
| `logic-smlnj` | 86.7G | 1.000 | 0.899 | 0.812 | 0.716 | 0.642 | 0.990 | 0.645 |
| `knuth-bendix-smlnj` | 1.02G | 0.998 | 0.908 | 0.764 | 0.683 | 0.562 | 0.917 | 0.406 |
| `kitsimple@large` | 2.77G | 1.000 | 0.910 | 0.917 | 0.593 | 0.590 | 0.953 | 0.949 |
| `simple-smlnj@large` | 69.6G | 1.000 | 0.916 | 0.840 | 0.669 | 0.626 | 0.947 | 0.955 |
| `happy-strict` | 28.4G | 1.000 | 0.916 | 0.893 | 0.738 | 0.720 | 0.977 | 0.931 |
| `primes-strict` | 1.05G | 1.000 | 0.920 | 0.925 | 0.766 | 0.766 | 1.000 | 1.000 |
| `map_add_duplicate` | 684M | 1.000 | 0.923 | 0.974 | 0.575 | 0.572 | 1.000 | 1.000 |
| `mlyacc-smlnj` | 474M | 0.985 | 0.933 | 0.961 | 0.353 | 0.340 | 0.989 | 0.952 |
| `lazy_primes` | 842M | 1.000 | 0.935 | 0.940 | 0.866 | 0.866 | 1.000 | 1.000 |
| `rewrite-strict` | 32.9G | 1.000 | 0.936 | 0.890 | 0.805 | 0.763 | 0.906 | 0.882 |
| `spellcheck-strict@large` | 4.05G | 1.000 | 0.940 | 0.890 | 0.743 | 0.719 | 1.000 | 1.000 |
| `map_add@large` | 5.58G | 1.000 | 0.942 | 1.004 | 0.640 | 0.635 | 1.000 | 1.000 |
| `bspt-strict` | 69.0G | 1.000 | 0.946 | 0.946 | 0.493 | 0.493 | 1.000 | 1.000 |
| `mandel2-strict` | 5.26G | 1.000 | 0.954 | 0.945 | 0.830 | 0.824 | 0.957 | 0.913 |
| `ratio-regions-smlnj@large` | 122G | 1.000 | 0.963 | 0.949 | 0.910 | 0.898 | 1.000 | 1.000 |
| `simple-nofib-strict` | 38.0G | 1.000 | 0.965 | 0.954 | 0.758 | 0.747 | 0.975 | 0.907 |
| `rec_seq_fib@large` | 39.4G | 1.000 | 0.966 | 0.966 | 0.659 | 0.659 | 0.984 | 0.968 |
| `zarith_fib-natint@large` | 11.1G | 1.000 | 0.985 | 0.985 | 0.700 | 0.700 | 0.986 | 0.956 |
| `vector-concat_smlnj@large` | 15.7G | 1.000 | 0.995 | 0.995 | 0.827 | 0.827 | 1.000 | 1.000 |
| `kronecker` | 938M | 1.000 | 0.998 | 1.007 | 0.690 | 0.690 | 1.000 | 1.000 |
| `pidigits-smlnj@large` | 33.6G | 1.000 | 0.999 | 0.999 | 0.997 | 0.997 | 1.000 | 1.000 |
| `string_compare@large` | 4.40G | 1.000 | 0.999 | 1.000 | 0.746 | 0.746 | 0.999 | 0.997 |
| `zarith_tak-natint@large` | 11.7G | 1.000 | 1.000 | 1.000 | 0.940 | 0.940 | 0.997 | 0.989 |
| `hashtbl_filter_map@large` | 28.3G | 1.000 | 1.004 | 1.004 | 0.855 | 0.855 | 1.000 | 0.955 |
| `black-scholes@large` | 70.7G | 0.998 | 1.015 | 1.035 | 0.720 | 0.720 | 0.939 | 0.955 |
| `last-piece-strict` | 2.78G | 1.000 | 1.050 | 1.023 | 0.864 | 0.861 | 0.965 | 0.929 |

### Against the other compilers

Rune's instructions over each host's, with the number of programs that both run
with the same output:

| Rune | Programs | MLton 20241230 | Poly/ML 5.9.2 | SML/NJ 110.99.9 | MLKit 4.7.25 |
|---|---|---:|---:|---:|---:|
| before, tier 2 `-O1` | MLton's programs | 4.50 (49) | 1.92 (44) | 0.98 (44) | 1.06 (48) |
| before, tier 2 `-O1` | `tests/perf` | 1.57 (15) | 1.05 (14) | 1.39 (14) | 0.84 (12) |
| before, tier 2 `-O1` | the sample | 2.98 (40) | 1.54 (40) | 0.69 (37) | 0.79 (39) |
| now, tier 2 `-O1` | MLton's programs | 3.75 (49) | 1.57 (44) | 0.81 (44) | 0.88 (48) |
| now, tier 2 `-O1` | `tests/perf` | 1.47 (15) | 0.97 (14) | 1.29 (14) | 0.77 (12) |
| now, tier 2 `-O1` | the sample | 2.46 (40) | 1.27 (40) | 0.56 (37) | 0.65 (39) |
| now, tier 2 `-O2` | MLton's programs | 3.60 (49) | 1.51 (44) | 0.77 (44) | 0.85 (48) |
| now, tier 2 `-O2` | `tests/perf` | 1.46 (15) | 0.97 (14) | 1.29 (14) | 0.77 (12) |
| now, tier 2 `-O2` | the sample | 2.41 (40) | 1.25 (40) | 0.55 (37) | 0.64 (39) |
| now, native `-O1` | MLton's programs | 2.58 (49) | 1.10 (44) | 0.56 (44) | 0.61 (48) |
| now, native `-O1` | `tests/perf` | 1.04 (15) | 0.68 (14) | 0.90 (14) | 0.54 (12) |
| now, native `-O1` | the sample | 1.81 (40) | 0.94 (40) | 0.42 (37) | 0.48 (39) |
| now, native `-O2` | MLton's programs | 2.46 (49) | 1.05 (44) | 0.53 (44) | 0.58 (48) |
| now, native `-O2` | `tests/perf` | 1.04 (15) | 0.68 (14) | 0.90 (14) | 0.54 (12) |
| now, native `-O2` | the sample | 1.76 (40) | 0.91 (40) | 0.40 (37) | 0.47 (39) |

MLton's default `int` has 32 bits and refuses the constants of `tests/perf`'s
six `dispatch_` programs, which it compiles with a 64-bit `int`; three of them
it then runs in ten times Rune's instructions, which is why that set's mean is
like no other. An SML/NJ program is a heap image, and its count holds the load
of it.

| Program | Rune now, tier 2 `-O1` | Rune now, native `-O2` | MLton 20241230 | Poly/ML 5.9.2 | SML/NJ 110.99.9 | MLKit 4.7.25 | native `-O2` / the least of them |
|---|---:|---:|---:|---:|---:|---:|---:|
| `smith-normal-form` | 556M | 458M | 20.4M | 37.4M | 132M | 985M | 22.43 |
| `pidigits` | 39.7M | 20.8M | 1.46M | 5.51M | 17.2M | 47.9M | 14.24 |
| `output1` | 281G | 212G | 26.0G | 114G | 81.2G | 157G | 8.15 |
| `tailmerge` | 1.48G | 1.39G | 222M | 2.45G | 1.88G | 884M | 6.28 |
| `checksum` | 685M | 552M | 100M | 410M | 718M | 1.04G | 5.51 |
| `merge` | 2.01G | 1.76G | 327M | 1.88G | 4.46G | 684M | 5.39 |
| `md5` | 217G | 138G | 26.3G | 55.0G | 246G | 135G | 5.26 |
| `matrix-multiply` | 26.1G | 14.2G | 3.02G | 27.8G | 25.6G | 40.0G | 4.70 |
| `psdes-random` | 210G | 119G | 41.6G | 26.7G | 104G | n/a | 4.47 |
| `vector64-concat` | 20.0G | 13.2G | 3.21G | n/a | 109G | 90.1G | 4.11 |
| `vector32-concat` | 21.6G | 13.2G | 3.21G | 10.1G | 137G | 90.1G | 4.11 |
| `tensor` | 164M | 83.6M | 21.5M | n/a | 158M | 273M | 3.89 |
| `tsp` | 35.7G | 25.0G | 6.60G | 90.0G | 109G | 20.5G | 3.79 |
| `DLXSimulator` | 94.0G | 77.5G | 24.4G | 20.5G | 124G | 27.9G | 3.78 |
| `zebra` | 14.3G | 10.2G | 2.77G | 3.42G | 46.4G | 13.2G | 3.69 |
| `ray` | 884M | 437M | 136M | 366M | 236M | 1.37G | 3.21 |
| `wc-input1` | 1.24G | 932M | 336M | 5.18G | 3.35G | 331M | 2.82 |
| `vector-rev` | 42.8G | 14.3G | 5.21G | 8.07G | 571G | 12.6G | 2.75 |
| `wc-scanStream` | 1.12G | 829M | 331M | 8.13G | 3.09G | 1.73G | 2.51 |
| `fft` | 20.7G | 15.5G | 6.34G | 157G | 1.03T | 72.4G | 2.44 |
| `string-concat` | 1.83G | 1.34G | 556M | 853M | 4.25G | 2.31G | 2.42 |
| `ratio-regions` | 729M | 592M | 245M | 401M | 1.11G | 823M | 2.42 |
| `barnes-hut` | 581M | 414M | 173M | 689M | n/a | 698M | 2.40 |
| `imp-for` | 1.82G | 1.07G | 455M | 851M | 2.76G | 1.86G | 2.36 |
| `count-graphs` | 59.1G | 41.3G | 18.0G | 32.0G | 41.5G | 47.7G | 2.30 |
| `raytrace` | 8.26G | 6.37G | 2.77G | 6.64G | 8.80G | 6.88G | 2.29 |
| `mpuz` | 7.16G | 5.33G | 2.38G | 4.01G | 9.62G | 6.25G | 2.24 |
| `raytrace-realarray` | 7.65G | 5.87G | 2.77G | 6.46G | 8.51G | 6.75G | 2.12 |
| `nucleic` | 1.66G | 1.15G | 570M | 1.04G | 704M | 1.03G | 2.01 |
| `model-elimination` | 106G | 82.5G | 51.5G | 43.4G | 139G | 239G | 1.90 |
| `life` | 24.5G | 10.3G | 6.66G | 5.66G | 10.1G | 21.8G | 1.82 |
| `lexgen` | 1.65G | 1.37G | 756M | 1.08G | n/a | 1.72G | 1.81 |
| `knuth-bendix` | 328M | 188M | 107M | 156M | 239M | 609M | 1.76 |
| `fft-realarray` | 15.6G | 11.2G | 6.34G | 158G | 13.0G | 583G | 1.76 |
| `boyer` | 1.33G | 1.03G | 588M | 1.10G | 1.66G | 2.18G | 1.76 |
| `vliw` | 704M | 437M | 249M | 257M | 482M | 715M | 1.75 |
| `zern` | 217M | 152M | 88.0M | n/a | 231M | 236M | 1.73 |
| `mandelbrot` | 108G | 64.2G | 39.5G | 71.3G | 85.1G | 75.0G | 1.63 |
| `mlyacc` | 1.56G | 1.05G | 689M | 970M | n/a | 1.32G | 1.52 |
| `tailfib` | 19.3G | 14.4G | 9.60G | 10.5G | 23.8G | 21.1G | 1.50 |
| `simple` | 759M | 453M | 314M | 935M | 867M | 722M | 1.44 |
| `peek` | 9.29G | 3.80G | 2.67G | n/a | 8.70G | 11.1G | 1.42 |
| `fxp` | 2.24G | 1.12G | 861M | n/a | n/a | 2.84G | 1.30 |
| `fib` | 30.8G | 21.0G | 21.0G | 17.6G | 33.4G | 24.8G | 1.20 |
| `tak` | 20.7G | 13.3G | 11.4G | 11.2G | 21.8G | 12.5G | 1.19 |
| `hamlet` | 3.29G | 1.97G | 1.68G | 1.86G | n/a | 6.60G | 1.17 |
| `logic` | 1.33G | 920M | 877M | 813M | 1.27G | 2.78G | 1.13 |
| `tyan` | 872M | 537M | 488M | 509M | 598M | 901M | 1.10 |
| `even-odd` | 16.1G | 8.86G | 18.0G | 10.0G | 11.0G | 18.0G | 0.89 |
| `intinf_fact` | 18.8M | 13.0M | 866k | 4.85M | 12.7M | 28.4M | 14.98 |
| `dispatch_wide` | 159M | 141M | 11.6M | n/a | n/a | n/a | 12.14 |
| `string_ops` | 611M | 549M | 232M | 234M | 435M | 394M | 2.37 |
| `hash_mod` | 561M | 516M | 234M | 341M | 480M | 811M | 2.21 |
| `dispatch_sparse` | 210M | 160M | 85.0M | 162M | 114M | 338M | 1.89 |
| `array_sieve` | 123M | 86.0M | 55.2M | 53.7M | 107M | 123M | 1.60 |
| `word_bits` | 168M | 82.7M | 53.4M | 96.0M | 92.7M | 145M | 1.55 |
| `real_nbody` | 176M | 77.6M | 54.5M | 320M | 88.2M | 1.16G | 1.42 |
| `dispatch_ofchar` | 177M | 118M | 92.3M | 178M | 104M | 318M | 1.27 |
| `fib` | 198M | 136M | 128M | 112M | 230M | 192M | 1.21 |
| `tak` | 63.1M | 53.5M | 44.8M | 47.4M | 94.5M | 49.4M | 1.19 |
| `dispatch_negint` | 178M | 120M | 2.41G | 2.48G | 108M | n/a | 1.11 |
| `dispatch_ofint` | 175M | 122M | 2.08G | 162M | 112M | n/a | 1.09 |
| `dispatch_word` | 200M | 126M | 2.26G | 2.33G | 120M | 297M | 1.05 |
| `list_ops` | 138M | 112M | 109M | 149M | 295M | 115M | 1.03 |
| `net_echo` | 280M | 224M | n/a | n/a | n/a | n/a | n/a |
| `pidigits-smlnj@large` | 33.5G | 33.5G | 581M | 533M | 95.2G | 699G | 62.78 |
| `hashtbl_filter_map@large` | 28.4G | 24.2G | 4.40G | 5.25G | 5.47G | 7.24G | 5.50 |
| `kitdangle3@large` | 476M | 334M | 60.8M | 20.9G | 617M | 1.12G | 5.49 |
| `lazy_primes` | 787M | 729M | 148M | 3.12G | 1.09G | 943M | 4.91 |
| `ratio-regions-smlnj@large` | 118G | 110G | 33.2G | 65.7G | 232G | 117G | 3.31 |
| `zarith_tak-natint@large` | 11.7G | 11.0G | 3.50G | 4.20G | 15.3G | 11.5G | 3.15 |
| `black-scholes@large` | 71.8G | 50.9G | 16.8G | 267G | n/a | 75.4G | 3.03 |
| `vector-rev-mlkit@large` | 29.3G | 22.7G | 8.52G | 9.49G | 131G | 87.7G | 2.66 |
| `last-piece-strict` | 2.92G | 2.40G | 1.07G | 7.43G | 5.75G | 5.05G | 2.25 |
| `rewrite-strict` | 30.8G | 25.1G | 17.7G | 11.3G | 34.1G | n/a | 2.21 |
| `professor_game-mlkit@large` | 1.45G | 1.15G | 906M | 528M | 5.13G | 1.28G | 2.17 |
| `mandel2-strict` | 5.02G | 4.34G | 2.02G | 4.14G | n/a | 4.05G | 2.15 |
| `nbody` | 5.46G | 4.10G | 2.03G | 5.15G | 2.01G | 12.4G | 2.04 |
| `knuth-bendix-smlnj` | 928M | 574M | 301M | 579M | 1.24G | 1.74G | 1.91 |
| `kronecker` | 936M | 647M | 357M | 441M | n/a | 1.11G | 1.81 |
| `life-smlnj` | 12.2G | 5.21G | 3.47G | 2.90G | 66.2G | 10.4G | 1.79 |
| `kitreynolds3@large` | 1.88G | 1.35G | 786M | 1.74G | 8.99G | 1.72G | 1.72 |
| `kitreynolds3_no_basislib@large` | 453M | 313M | 182M | 399M | 2.04G | 409M | 1.72 |
| `kitqsort_no_basislib@large` | 458M | 258M | 152M | 1.01G | 427M | 727M | 1.70 |
| `kitsimple@large` | 2.53G | 1.64G | 974M | 1.28G | 2.03G | 1.82G | 1.68 |
| `simple-nofib-strict` | 36.7G | 28.4G | 17.3G | 31.9G | 50.4G | 30.5G | 1.64 |
| `mlyacc-smlnj` | 442M | 161M | 102M | 142M | 332M | 257M | 1.58 |
| `spellcheck-strict@large` | 3.81G | 2.91G | 1.93G | 33.0G | 8.30G | 5.04G | 1.51 |
| `simple-smlnj@large` | 63.8G | 43.6G | 29.1G | 119G | 155G | 91.4G | 1.50 |
| `clausify-strict` | 8.14G | 7.38G | 5.07G | 6.38G | 37.1G | 7.08G | 1.46 |
| `logic-smlnj` | 78.0G | 55.7G | 61.3G | 38.7G | 75.9G | 221G | 1.44 |
| `vector-concat_smlnj@large` | 15.6G | 13.0G | 9.13G | 10.4G | 73.2G | 106G | 1.42 |
| `vector-rev_smlnj@large` | 14.5G | 9.24G | 6.51G | 6.80G | 83.8G | 74.8G | 1.42 |
| `bspt-strict` | 65.2G | 34.0G | 25.9G | 24.0G | 50.6G | 88.3G | 1.42 |
| `zarith_fib-natint@large` | 11.0G | 7.78G | 5.63G | 5.88G | 13.3G | 9.27G | 1.38 |
| `gcd-strict@large` | 579M | 470M | 356M | 1.63G | 4.49G | 8.76G | 1.32 |
| `map_add_duplicate` | 631M | 391M | 374M | 298M | 602M | 1.17G | 1.31 |
| `primes-strict` | 967M | 805M | 1.06G | 632M | 1.81G | 1.12G | 1.27 |
| `happy-strict` | 26.0G | 20.5G | 16.7G | 32.7G | 56.6G | 88.2G | 1.23 |
| `rec_seq_fib@large` | 38.1G | 26.0G | 26.0G | 21.7G | 41.3G | 30.6G | 1.20 |
| `string_compare@large` | 4.40G | 3.28G | 2.84G | 2.88G | 12.5G | 6.10G | 1.15 |
| `tyan-mlkit` | 1.71G | 1.07G | 974M | 1.23G | 1.19G | 1.77G | 1.10 |
| `map_add@large` | 5.25G | 3.54G | 3.34G | 4.61G | 5.35G | 11.1G | 1.06 |
| `rec_seq_evenodd@large` | 16.2G | 8.86G | 18.0G | 10.0G | 52.0G | 20.0G | 0.89 |
| `binary-trees@large` | 23.6G | 17.0G | 34.6G | 44.7G | 72.2G | 56.4G | 0.49 |

### What is left, by cause

Which programs still run over twice the instructions of the least of the four
others, natively at `-O2`, and what takes most of them. The cause is read from
counts: where the native run's instructions go, by function; how many of the
VM's instructions the program takes for one machine instruction of MLton's; the
bytes it allocates against MLton's; and the calls it makes through a closure.
The shares below are of profiles of `a6f1537eec`.

| What most of it is | Programs | Native `-O2` / the least | Before, tier 2 `-O1` / the least | Which |
|---|---:|---:|---:|---:|
| the back end: what an operation of the loop costs | 13 | 3.0 | 5.0 | `psdes-random` 4.5, `vector64-concat` 4.1, `vector32-concat` 4.1, `zebra` 3.7, `ratio-regions-smlnj@large` 3.3, `zarith_tak-natint@large` 3.1, `vector-rev` 2.8, `vector-rev-mlkit@large` 2.7, `string-concat` 2.4, `ratio-regions` 2.4, `imp-for` 2.4, `mpuz` 2.2, `hash_mod` 2.2 |
| the collector, and its walk of the stack's frames | 7 | 3.7 | 5.1 | `tailmerge` 6.3, `merge` 5.4, `lazy_primes` 4.9, `DLXSimulator` 3.8, `wc-input1` 2.8, `wc-scanStream` 2.5, `last-piece-strict` 2.2 |
| reals kept as words in records and arrays | 7 | 2.7 | 4.4 | `tensor` 3.9, `tsp` 3.8, `black-scholes@large` 3.0, `fft` 2.4, `barnes-hut` 2.4, `nbody` 2.0, `nucleic` 2.0 |
| a call of C for each character, word, comparison or rounding of a real | 6 | 5.2 | 10.3 | `dispatch_wide` 12.1, `output1` 8.1, `checksum` 5.5, `md5` 5.3, `ray` 3.2, `mandel2-strict` 2.1 |
| integers past 63 bits: GMP, and the conversion of a number to its limbs and back at every operation | 5 | 17.5 | 23.8 | `pidigits-smlnj@large` 62.8, `smith-normal-form` 22.4, `intinf_fact` 15.0, `pidigits` 14.2, `hashtbl_filter_map@large` 5.5 |
| a small function called for each element | 3 | 2.8 | 4.6 | `matrix-multiply` 4.7, `raytrace` 2.3, `raytrace-realarray` 2.1 |
| strings: made, compared and copied by the runtime | 3 | 2.2 | 3.1 | `string_ops` 2.4, `rewrite-strict` 2.2, `professor_game-mlkit@large` 2.2 |
| a function known only at run time, called through its closure | 1 | 2.3 | 3.3 | `count-graphs` 2.3 |
| data that MLton never makes | 1 | 5.5 | 9.1 | `kitdangle3@large` 5.5 |

* **Large integers are the widest gap**, and no optimisation of the compiler
  reaches them. An `IntInf` past 63 bits is a string of bytes, and every
  operation turns it into the limbs of GMP, the library that computes with it,
  and back. The two functions that do it and GMP's own import and export are 56%
  of what `pidigits` runs and 94% of `pidigits-smlnj`.
* **C for each element.** `output1` and `ray` call C for each character they
  write, `checksum` and `md5` for each word they read from a byte array,
  `dispatch_wide` for each comparison with a constant of a string type, and
  `mandel2-strict` five times for each real it makes an integer. Putting the
  VM's registers away and fetching them again round each call is 3 to 18% of
  these programs natively.
* **The collector.** `merge`, `tailmerge` and `lazy_primes` spend 71 to 81% of
  their instructions in it: long lists that live, a deep stack that every minor
  collection walks, and small heaps collected in full.
* **Reals** in records and arrays: *Reals and 64-bit numbers kept as words*,
  below, has what that is worth.
* **The back end** has what is left where MLton's loop and Rune's are the same:
  two to four instructions for one.

Some causes that were on this list before are gone. Equality at a type that is
not known made `life` run 15.8 times MLton's instructions, and it runs 1.5 times
now, natively at `-O2`; `output1` made a string of each character (23.6, now
8.1); each round of `psdes-random` allocated a pair (7.9, now 2.9); and
`vector-rev` called a function through its closure for each element (9.1, now
2.8). Of MLton's 49 programs, native code at `-O2` runs 20 in at most twice
MLton's instructions, 9 in at most one and a half times, and one, `even-odd`, in
half of them.

## What the levels and passes are worth

The compiler is one, Rune at `3417c92d8e` built by itself at `-O1`; what changes
is what it is told: a size, or a pass more or less than its level's. It compiles
the three sets, whose programs run on tier 2, and itself (`rune.build --whole`).
*Its run* is the compiler so made compiling itself, as shipped but in a heap of
3 GB in which no collection is full, since when the full ones fall differs from
build to build. *Compile* is counted in the VM's instructions, the compiler's of
the form that `make` runs, `--build rune.build --whole`: it compiles each unit
before it makes the whole program, so that a pass on the whole program is a
smaller part of it than of a compile from the list of files as one program
(*Both forms of the compiler's compile*, below). *Better, worse* are the
programs of all three sets that move by over 1%. [ir.md](ir.md) has the rules of
the levels.

What each pass does, in the order of the tables; [ir.md](ir.md) has them in
full:

| Pass | What it does |
|---|---|
| `once` | puts a function that is called once where it is called, whatever its size |
| `results` | returns a tuple's fields in places kept for them, not in a tuple |
| `resimplify` | runs the inliner and the simplifications once more, after the others |
| `reworkers` | passes the fields of a tuple in its place, loops' too, once more after inlining |
| `mono` | copies a polymorphic function that is given a function or tests equality, for the types it is used at |
| `fspec` | copies a function for the known function it is given |
| `equality` | compiles `=` at a known type into a function of its own |
| `cse`, `gvn` | compute once what two places need: `cse` on whole expressions, `gvn` on the instructions made of them |
| `refs` | keeps a `ref` that does not leave its function in a variable |
| `uncurry` | passes all the arguments of a curried call at once |
| `concat` | joins the strings of a chain of `^` in one go |
| `expand` | compiles a functor's body for each application |
| `valfun` | calls a function bound by a `val` as one declared by `fun` |
| `hoist` | reads a record's field before the loop that reads it each time round |

### What moved a level

At that commit `once` and `results` ran from `-O2` only. These figures moved
both to `-O1`:

| Added to `-O1` as it was | MLton's programs | `tests/perf` | the sample | better, worse | compile | bytecode | the compiler: its run | its compile | its bytecode |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `once` | 0.973 | 0.957 | 0.992 | 32, 6 | 1.024 | 0.920 | 0.995 | 1.052 | 1.012 |
| `results` | 0.997 | 1.000 | 0.999 | 12, 3 | 1.003 | 0.995 | 0.994 | 1.009 | 1.000 |
| both | 0.966 | 0.956 | 0.989 | 39, 5 | 1.027 | 0.916 | 0.989 | 1.060 | 1.011 |
| `resimplify` | 0.988 | 0.993 | 0.994 | 18, 3 | 1.044 | 1.034 | 0.997 | 1.096 | 1.009 |
| `reworkers` | 1.009 | 1.001 | 0.999 | 6, 17 | 1.010 | 1.007 | 1.013 | 1.028 | 1.040 |

`once` had been left to `-O2` because the compiler built with it ran 6.4% more
instructions. It runs 0.5% fewer now; between the two the collector stopped
keeping what popped handlers had needed, which is the likely reason. Without
`once`, `-O1` ran more than before on `count-graphs`, `peek`, `hash_mod` and
five of the six `dispatch_` programs. Of the six programs that lose by it,
`mlyacc`, `last-piece-strict` and `DLXSimulator` lose by when their full
collections fall: in a heap of 3 GB they run 1.2% and 6.6% fewer instructions
and 0.3% more. `tensor` lost 2.4% by its code, since `once` put a function at
its one call before `fspec` could copy it for the function it is given; `once`
has left such a function to `fspec` since.

`resimplify` and `reworkers` stay at `-O2`. The first costs too much of a
compile for `-O1`, and the second loses there.

### The passes, each taken from its level

The level without the pass, over the level as it is: above 1 where the pass
gains.

| Taken from `-O1` as it was | MLton's programs | `tests/perf` | the sample | better, worse | compile | bytecode | the compiler: its run | its compile | its bytecode |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `mono` | 1.027 | 1.000 | 1.040 | 0, 8 | 0.989 | 0.993 | 1.001 | 0.966 | 0.991 |
| `fspec` | 1.007 | 0.994 | 1.004 | 1, 9 | 0.998 | 0.989 | 1.005 | 0.991 | 0.974 |
| `equality` | 1.031 | 1.000 | 1.034 | 0, 6 | 1.000 | 0.996 | 1.004 | 0.995 | 0.989 |
| `cse` | 1.010 | 1.000 | 1.042 | 1, 16 | 0.992 | 1.006 | 1.007 | 1.007 | 1.019 |
| `gvn` | 1.009 | 1.004 | 1.010 | 1, 14 | 0.995 | 1.013 | 1.004 | 0.995 | 1.012 |
| `refs` | 1.006 | 1.000 | 1.000 | 0, 1 | 0.999 | 1.001 | 1.001 | 0.991 | 1.000 |
| `uncurry` | 1.004 | 1.000 | 1.006 | 1, 5 | 0.993 | 1.003 | 1.001 | 0.982 | 1.001 |
| `concat` | 1.001 | 1.000 | 1.003 | 0, 3 | 1.000 | 1.001 | 1.003 | 1.000 | 1.002 |
| `expand` | 1.261 | 1.056 | 1.178 | 1, 56 | 1.109 | 1.876 | 1.101 | 0.873 | 0.972 |

| Taken from `-O2` | MLton's programs | `tests/perf` | the sample | better, worse | compile | bytecode | the compiler: its run | its compile | its bytecode |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `once` | 1.032 | 1.040 | 1.009 | 7, 32 | 0.944 | 1.083 | 1.006 | 0.927 | 0.997 |
| `results` | 1.007 | 1.001 | 1.002 | 6, 15 | 0.999 | 1.005 | 1.006 | 0.994 | 1.001 |
| `valfun` | 1.003 | 1.000 | 1.001 | 0, 3 | 0.997 | 1.001 | 1.001 | 0.994 | 0.999 |
| `reworkers` | 1.009 | 1.000 | 1.016 | 8, 17 | 0.985 | 0.997 | 0.993 | 0.966 | 0.967 |
| `resimplify` | 1.024 | 1.001 | 1.021 | 5, 33 | 0.937 | 1.002 | 1.007 | 0.888 | 0.994 |

`mono`, `fspec` and `equality` are worth much to a few programs and nothing to
most: without `equality`, `life` runs 3.6 times the instructions, without `mono`
twice. `resimplify` is the dearest pass of `-O2`, 6% of a program's compile and
11% of the compiler's, for 2% of the run. `reworkers` gains on 17 programs and
loses on 8, and the compiler runs 0.7% more with it.

### The inline size

A function of the top level is inlined where it has at most so many nodes, 12 at
`-O1` and 16 from `-O2`, and one of up to twice as many where the call gives a
known local function to a parameter that it calls. The sizes about those were
measured at `beb7a2ed00`, which has that rule, and `once` and `results` at
`-O1`:

| `-O1`, against 12 | MLton's programs | `tests/perf` | the sample | better, worse | compile | bytecode | the compiler: its run | its compile | its bytecode |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 8 | 1.029 | 1.005 | 1.036 | 9, 27 | 0.986 | 0.963 | 1.015 | 0.938 | 0.890 |
| 10 | 1.017 | 0.998 | 1.030 | 5, 12 | 0.994 | 0.978 | 1.010 | 0.971 | 0.945 |
| 14 | 0.997 | 1.000 | 1.005 | 5, 5 | 1.015 | 1.067 | 0.998 | 1.022 | 1.032 |
| 16 | 0.997 | 0.999 | 1.006 | 8, 7 | 1.024 | 1.079 | 0.996 | 1.045 | 1.061 |

| `-O2`, against 16 | MLton's programs | `tests/perf` | the sample | better, worse | compile | bytecode | the compiler: its run | its compile | its bytecode |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 12 | 1.014 | 1.000 | 1.000 | 6, 10 | 0.969 | 0.958 | 1.003 | 0.946 | 0.940 |
| 14 | 1.010 | 1.001 | 1.003 | 1, 6 | 0.988 | 0.995 | 1.001 | 0.972 | 0.968 |
| 18 | 1.000 | 1.000 | 0.999 | 5, 2 | 1.011 | 1.011 | 1.001 | 1.036 | 1.051 |
| 20 | 1.000 | 1.000 | 1.006 | 6, 19 | 1.030 | 1.098 | 1.001 | 1.068 | 1.077 |
| 24 | 0.998 | 1.004 | 1.004 | 9, 23 | 1.057 | 1.144 | 0.999 | 1.112 | 1.111 |

* **`-O1`: 12, its nearest rival 14.** 14 gives `ray` 23% and four programs 2%,
  and takes 11% from `map_add`, 10% from `pidigits` and 3% from `tensor`: the
  mean of all 105 is 1.001, for more code. 10 loses `vector-rev_smlnj` 76%,
  `life` 36% and `mpuz` 27%.
* **`-O2`: 16, its nearest rival 18.** 18 gives `nucleic` 3% and `simple` 2%,
  and takes 6% from `hamlet` and 5% from `md5`. 14 loses `peek` 25%,
  `knuth-bendix` 15% and `tensor` 11%.
* **`-O3` is `-O2`.** A larger size would be its own if the sets gained by it as
  a whole, and none does.
* Before the rule for given functions, 18 did gain over 16, by `Vector.tabulate`
  alone, which has 17 nodes: `vector-rev` ran 52% fewer instructions, and
  without it the mean of MLton's set was 1.000. The rule gives that to 16.
* A large size is dear to compile where it makes one large function: `hamlet`
  takes 1.75G of the VM's instructions at 18 for 0.70G at 16.

### Both forms of the compiler's compile

The passes whose place in a level rests on what they cost the compiler, on
`a6f1537eec`: the VM's instructions of the compiler compiling itself, from its
list of files as one program and as `make` builds it, against the level as it
is.

| The level | from its files: compile | bytecode | as `make` builds it: compile | bytecode |
|---|---:|---:|---:|---:|
| `-O1` with `once` and `results`, against without | 1.080 | 1.011 | 1.050 | 1.011 |
| ... `once` | 1.061 | 1.011 | 1.040 | 1.011 |
| ... `results` | 1.016 | 0.999 | 1.008 | 0.999 |
| `-O1` with `resimplify` added | 1.090 | 0.999 | 1.090 | 0.999 |
| ... `reworkers` | 1.044 | 1.038 | 1.022 | 1.039 |
| ... `hoist` | 1.004 | 1.000 | 1.004 | 1.000 |
| `-O2` with `resimplify`, against without | 1.102 | 1.004 | 1.099 | 1.004 |
| ... `reworkers` | 1.047 | 1.032 | 1.024 | 1.032 |
| ... `hoist` added | 1.004 | 1.001 | 1.004 | 1.001 |

### Passes that no level runs

`hoist` is the only one of Mid's and Low's, and rhc has none of its own:

| Added | MLton's programs | `tests/perf` | the sample | better, worse | compile | bytecode | the compiler: its run | its compile | its bytecode |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `hoist`, at `-O1` | 0.999 | 0.999 | 1.000 | 4, 0 | 1.001 | 1.000 | 1.000 | 1.004 | 1.000 |
| `hoist`, at `-O2` | 1.000 | 0.999 | 1.000 | 2, 0 | 1.002 | 1.000 | 1.000 | 1.004 | 1.001 |

It is for programs whose time goes to loops over arrays and matrices kept in
records: at `-O1` `matrix-multiply` runs 3.8% fewer instructions with it,
`tensor` 3.2%, `net_echo` 1.6% and `professor_game-mlkit` 1.3%, at `-O2` the
last two alone. None of the 105 programs loses 1%. Whoever writes such a program
gives `--with-passes=hoist`; for any other it is a little of the compile for
nothing.

## Compiling

How much work the compiler does, and how good the code is that it runs on, since
Rune's compiler is a program that Rune compiles. In short:

* **Compiling itself**, as shipped, Rune's compiler takes 2.5% fewer
  instructions than before by the JIT, and as native code 19.1% fewer.
* **In units**, file by file, it takes 6.0% more by the JIT, since more is
  optimised across files, and 14.5% fewer natively.
* **It keeps less alive**: 303 MB at most before, 222 now.
* **Against MLton**: built by itself, the compiler takes 2.4 times the
  instructions by the JIT, and 2.0 times natively, that the same compiler takes
  built by MLton.

**What is compiled** is one of three programs, frozen so that every compiler
does the same work: Rune's compiler at `3417c92d8e`, with before's Basis
Library, which both can read (273 files, 95,183 lines); Rune's compiler at
`d7adf87ad3` (212 files, 70,978 lines); and MLton's compiler at `5fe943391` (606
files, 198,458 lines). Each is compiled to bytecode at `-O1`, with nothing taken
from a cache, in one of three ways:

* *from its files*: the whole program at once, its files on the command line;
* *in units*: each file compiled by itself, a unit, and the units linked
  ([units.md](units.md));
* *as `make` builds it*: each unit, and then the whole program from what the
  units kept of theirs, which is most of the work of both.

**The heap.** A compile keeps hundreds of megabytes alive. A *full* collection
goes over all of that; a *minor* one only over the *nursery*, the few megabytes
where new objects are made. In the heap as shipped, which starts at 64 MB, a
figure also moves with where its 7 to 16 full collections fall. So there is a
second table, in a heap that starts at 3 GB (10 GB for MLton's compiler), where
none is full: that is the one to compare code by. The nursery starts at 4 MB
there, and at 1 MB before.

### Rune compiling itself

The compiler is Rune's, now's or before's, each built by itself at `-O1`.
*Before* and *Now* run on the JIT; the last two columns are now's compiler as
native code, against *before* on the JIT too. (Native code was made by another
program then, `runeopt`, and took more instructions than the JIT here.) The
native figures of the rows on MLton's compiler, in this table and the next, are
`a6f1537eec`'s, whose native code runs about 1% more instructions than now's in
the other rows. As shipped:

| What is compiled | Before | Now | Change | Now, natively | Against before |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rune 3417c92d8e, from its files | 41.90G | 40.87G | -2.5% | 33.91G | -19.1% |
| Rune 3417c92d8e, as `make` builds it | 71.45G | 70.84G | -0.9% | 57.83G | -19.1% |
| Rune 3417c92d8e, in units | 44.60G | 47.29G | +6.0% | 38.15G | -14.5% |
| Rune d7adf87ad3, from its files | 30.51G | 29.98G | -1.7% | 24.53G | -19.6% |
| Rune d7adf87ad3, as `make` builds it | 52.54G | 51.42G | -2.1% | 41.60G | -20.8% |
| Rune d7adf87ad3, in units | 33.16G | 34.27G | +3.4% | 27.37G | -17.5% |
| MLton 5fe943391, from its files | 327.34G | 329.29G | +0.6% | 294.11G | -10.2% |
| MLton 5fe943391, in units | 424.00G | 412.64G | -2.7% | 345.42G | -18.5% |
| `hello`, one line | 1.10G | 1.15G | +4.1% | 0.53G | -52.1% |

In a heap of 3 GB, where no collection is full (for MLton's compiler 10 GB,
where one is when it is compiled in units, and every function compiled by tier
2):

| What is compiled | Before | Now | Change | Now, natively | Against before |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rune 3417c92d8e, from its files | 34.62G | 32.98G | -4.7% | 26.11G | -24.6% |
| Rune 3417c92d8e, as `make` builds it | 60.70G | 59.83G | -1.4% | 46.95G | -22.7% |
| Rune 3417c92d8e, in units | 38.09G | 38.96G | +2.3% | 29.90G | -21.5% |
| Rune d7adf87ad3, from its files | 25.38G | 24.38G | -4.0% | 18.99G | -25.2% |
| Rune d7adf87ad3, as `make` builds it | 43.57G | 43.46G | -0.3% | 33.71G | -22.6% |
| Rune d7adf87ad3, in units | 27.80G | 28.70G | +3.2% | 21.68G | -22.0% |
| MLton 5fe943391, from its files | 188.28G | 185.83G | -1.3% | 149.78G | -20.4% |
| MLton 5fe943391, in units | 347.52G | 338.26G | -2.7% | 270.95G | -22.0% |
| `hello`, one line | 1.10G | 1.15G | +4.1% | 0.53G | -52.1% |

The compilers built at `-O2` instead, in 3 GB; what they compile is still
compiled at `-O1`:

| What is compiled | Before | Now | Change | Now, natively | Against before |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rune 3417c92d8e, from its files | 34.57G | 32.94G | -4.7% | 25.96G | -24.9% |
| Rune 3417c92d8e, as `make` builds it | 60.49G | 59.98G | -0.8% | 46.93G | -22.4% |
| Rune 3417c92d8e, in units | 37.95G | 38.87G | +2.4% | 29.69G | -21.8% |
| Rune d7adf87ad3, from its files | 25.35G | 24.40G | -3.8% | 18.89G | -25.5% |
| Rune d7adf87ad3, as `make` builds it | 43.44G | 43.58G | +0.3% | 33.66G | -22.5% |
| Rune d7adf87ad3, in units | 27.72G | 28.73G | +3.7% | 21.58G | -22.1% |
| `hello`, one line | 1.11G | 1.23G | +10.6% | 0.53G | -51.8% |

### Work, memory and size

Two counts of instructions: the machine's, above, and here the VM's, of the
bytecode (`runevm --count`), which says how much the program asks for, however
well the JIT does it. The compilers are built by themselves at `-O1` and run on
the JIT as shipped.

| What is compiled | VM instructions, before | Now | Change | Allocated, before | Now | Alive at most (MB), before | Now | Change | Bytecode made (bytes), before | Now | Change |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Rune 3417c92d8e, from its files | 3.894G | 3.706G | -4.8% | 4.73GB | 4.06GB | 303 | 222 | -26.9% | 8,350,319 | 8,392,179 | +0.5% |
| Rune 3417c92d8e, as `make` builds it | 7.292G | 7.396G | +1.4% | 8.66GB | 7.97GB | 445 | 240 | -46.0% | 8,296,484 | 8,333,891 | +0.5% |
| Rune 3417c92d8e, in units | 4.425G | 4.726G | +6.8% | 5.31GB | 5.28GB | 285 | 213 | -25.1% | 9,823,415 | 9,856,983 | +0.3% |
| Rune d7adf87ad3, from its files | 2.832G | 2.698G | -4.7% | 3.46GB | 2.97GB | 219 | 171 | -22.2% | 6,037,168 | 6,123,434 | +1.4% |
| Rune d7adf87ad3, as `make` builds it | 5.186G | 5.290G | +2.0% | 6.27GB | 5.81GB | 317 | 191 | -39.8% | 5,981,141 | 6,065,589 | +1.4% |
| Rune d7adf87ad3, in units | 3.155G | 3.395G | +7.6% | 3.88GB | 3.89GB | 210 | 168 | -19.9% | 7,273,356 | 7,330,522 | +0.8% |
| MLton 5fe943391, from its files | 22.053G | 22.215G | +0.7% | 20.00GB | 19.39GB | 5116 (b) | 5116 (b) | -0.0% | 10,176,991 | 10,849,296 | +6.6% |
| MLton 5fe943391, in units | 47.083G | 47.875G | +1.7% | 41.97GB | 39.06GB | 2825 (b) | 2791 (b) | -1.2% | 12,635,678 | 12,046,258 | -4.7% |

*Alive at most* is what a full collection leaves, one made each time the heap
has grown by a tenth; for MLton's compiler (b) it is after one of the 12 to 24
full collections of the heap as shipped.

The same in MB for now's compiler as native code, which keeps what the JIT
keeps. In 3 GB nothing is fully collected, so that column says what survived the
nursery, dead or not:

| What is compiled | As shipped, JIT | Native | A full collection each tenth, JIT | Native | 3 GB, JIT | Native |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Rune 3417c92d8e, from its files, -O1 | 294 | 294 | 222 | 219 | 1221 | 1220 |
| Rune 3417c92d8e, as `make` builds it, -O1 | 415 | 415 | 240 | 240 | 2121 | 2120 |
| Rune 3417c92d8e, in units, -O1 | 313 | 311 | 213 | 213 | 1272 | 1270 |
| Rune 3417c92d8e, from its files, -O2 | 305 | 305 | 226 | 226 | 1218 | 1218 |
| Rune 3417c92d8e, as `make` builds it, -O2 | 394 | 394 | 247 | 247 | 2131 | 2130 |
| Rune 3417c92d8e, in units, -O2 | 323 | 328 | 211 | 211 | 1263 | 1262 |

### The builder and the program

Two things changed: the code that Rune makes, and the compiler, which is the
program it is made of. Here they are apart. Before's compiler program is built
by before and by now, and so is now's; all four compile the same source, on the
JIT, in 3 GB. *Better code* is what the builder gains for one program; *more
work* is what now's compiler does more than before's, by one builder.

| What is compiled | Before's compiler, built by before | by now | Better code | Now's compiler, built by before | by now | Better code | More work, by before | More work, by now |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Rune 3417c92d8e, from its files | 34.62G | 32.65G | -5.7% | 34.59G | 32.98G | -4.7% | -0.1% | +1.0% |
| Rune 3417c92d8e, as `make` builds it | 60.70G | 55.82G | -8.0% | 64.74G | 59.83G | -7.6% | +6.7% | +7.2% |
| Rune d7adf87ad3, from its files | 25.38G | 24.01G | -5.4% | 25.55G | 24.38G | -4.6% | +0.7% | +1.5% |
| Rune d7adf87ad3, as `make` builds it | 43.57G | 40.16G | -7.8% | 46.99G | 43.46G | -7.5% | +7.8% | +8.2% |
| Rune 3417c92d8e, from its files, a nursery of 8 MB in both | 35.15G | 34.26G | -2.5% | 36.43G | 35.71G | -2.0% | +3.6% | +4.2% |
| Rune 3417c92d8e, as `make` builds it, a nursery of 8 MB in both | 58.30G | 56.18G | -3.6% | 63.06G | 61.12G | -3.1% | +8.2% | +8.8% |
| Rune d7adf87ad3, from its files, a nursery of 8 MB in both | 26.37G | 25.78G | -2.2% | 27.78G | 27.25G | -1.9% | +5.4% | +5.7% |
| Rune d7adf87ad3, as `make` builds it, a nursery of 8 MB in both | 42.35G | 40.84G | -3.6% | 46.50G | 45.08G | -3.1% | +9.8% | +10.4% |

With a nursery of the same size in both, what is left is the code: most of the
rest of the gain is that now starts with a larger one. In those rows the JIT
also compiles every function, called or not, so that *more work* there includes
compiling a larger program: now's compiler has the native back end in it.

### The matrix

Two compiler programs, by what built them, on two inputs and at work in HOL4
(*HOL4*, below). Rune's compiler is now's unless it says before; MLton's is
`5fe943391` and stops at its assembly.

| The compiler | What built it | Heap | Compiling Rune 3417c92d8e | Compiling MLton 5fe943391 | HOL4 at work |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rune's | Rune, natively | as shipped | 33.91G | 294.11G | no image |
| Rune's | Rune, on the JIT | as shipped | 40.87G | 329.29G | 26.00G |
| Rune's | MLton 20241230 | MLton's own | 17.00G | 90.94G | no loop |
| Rune's | Rune, natively | nothing fully collected | 26.11G | 149.78G | no image |
| Rune's | Rune, on the JIT | nothing fully collected | 32.98G | 185.83G |  |
| Rune's | MLton 20241230 | nothing collected | 13.26G |  | no loop |
| Rune's, before | Rune, before, on the JIT | as shipped | 41.90G | 327.34G | 37.97G |
| Rune's, before | MLton 20241230 | nothing collected | 13.17G |  | no loop |
| MLton's | Rune, natively | 12 GB at most | 7063.00G | not run | cannot |
| MLton's | Rune, on the JIT | 12 GB at most | 8207.66G | not run | cannot |
| MLton's | Rune, before, on the JIT | 12 GB at most | 8925.74G | not run | cannot |
| MLton's | MLton 20241230 | 12 GB at most | 847.70G | 1108.05G | cannot |

No Rune but the one on the JIT runs HOL4: it works in an image, a running VM
saved to a file, which native code cannot save or start from yet, and a Rune
built by MLton has no interactive loop. MLton cannot run it at all. MLton's
compiler as Rune builds it was not run on its own sources, about an hour each.
The native figures on MLton's compiler, here and in the next table, are
`a6f1537eec`'s. A program that MLton built also moves with its own collector:
the row where nothing is collected has the program's work alone.

MLton's compiler, built by each, compiling HAMLET, an SML interpreter of 22,901
lines:

| What built it | On HAMLET | VM instructions | Allocated | Against MLton's build | Building it | Its size |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| MLton 20241230 | 45.97G | - | - | 1.00 | - | - |
| Rune before, JIT, `-O1` | 359.54G | 22.29G | 42.97G | 7.82 | 257.83G | 10,176,991 |
| Rune before, JIT, `-O2` | 332.16G | 24.04G | 43.02G | 7.23 | 257.82G | 10,207,428 |
| Rune now, JIT, `-O1` | 314.23G | 22.35G | 41.14G | 6.84 | 261.57G | 10,849,296 |
| Rune now, JIT, `-O2` | 297.31G | 20.47G | 34.06G | 6.47 | 274.43G | 13,017,852 |
| Rune now, natively, `-O1` | 266.33G | - | - | 5.79 | 335.92G | 46,335,616 |
| Rune now, natively, `-O2` | 251.34G | - | - | 5.47 | 358.98G | 54,829,408 |

### The cost by stage

The compiler is Rune's, now's and before's, each built by itself at `-O1`,
compiling Rune `3417c92d8e` from its files. Millions of the VM's instructions; a
stage that runs twice is summed. The stages up to `translate` read and
type-check the program. `mid` makes Mid, the form of it that most passes
rewrite, down to `uncurry`; `lower` makes Low, closer to the machine, from which
`registers` and `emit` make bytecode, and `native` machine code
([ir.md](ir.md)).

| Stage | -O0, before | now | -O1, before | now | -O2, before | now | -O1 --native, now | -O2 --native, now |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `index` | 89.9 | 86.2 | 89.9 | 86.2 | 89.9 | 86.2 | 86.2 | 86.2 |
| `lex` | 273.5 | 266.2 | 273.5 | 266.2 | 273.5 | 266.2 | 266.2 | 266.2 |
| `select` | 75.1 | 73.7 | 75.1 | 73.7 | 75.1 | 73.7 | 73.7 | 73.7 |
| `parse` | 167.2 | 155.3 | 167.2 | 155.3 | 167.2 | 155.3 | 155.3 | 155.3 |
| `elaborate` | 353.7 | 348.5 | 353.7 | 348.5 | 353.7 | 348.5 | 348.5 | 348.5 |
| `translate` | 246.1 | 271.5 | 273.8 | 271.5 | 273.8 | 271.5 | 271.5 | 271.5 |
| `mid` | 127.6 | 123.8 | 124.6 | 123.8 | 124.6 | 123.8 | 123.8 | 123.8 |
| `midcanon` | 95.5 | 89.0 | 92.1 | 89.0 | 92.1 | 89.0 | 89.0 | 89.0 |
| `expand` |  |  | 96.2 | 93.8 | 96.2 | 93.8 | 93.8 | 93.8 |
| `shake` |  | 24.6 | 88.8 | 42.3 | 89.2 | 42.8 | 42.3 | 42.8 |
| `lift` |  |  | 89.0 | 159.3 | 89.0 | 153.0 | 159.3 | 153.0 |
| `mono` |  |  |  | 46.2 |  | 46.2 | 46.2 | 46.2 |
| `workers` |  |  | 96.1 | 105.7 | 96.1 | 105.7 | 105.7 | 105.7 |
| `simplify` |  |  | 679.5 | 769.1 | 684.4 | 949.5 | 769.1 | 949.5 |
| `reworkers` |  |  |  |  |  | 81.2 |  | 81.2 |
| `valfun` |  |  |  |  |  | 16.8 |  | 16.8 |
| `resimplify` |  |  |  |  |  | 417.1 |  | 417.1 |
| `refs` |  |  | 52.1 | 39.6 | 52.2 | 59.1 | 39.6 | 59.1 |
| `uncurry` |  |  | 72.9 | 48.7 | 73.4 | 58.9 | 48.7 | 58.9 |
| `lower` | 396.9 | 328.0 | 453.6 | 468.6 | 457.6 | 514.8 | 468.6 | 514.8 |
| `gvn` |  |  |  | 66.9 |  | 78.7 | 66.9 | 78.7 |
| `registers` | 585.4 | 196.7 | 699.0 | 337.4 | 701.6 | 388.0 | 337.4 | 388.0 |
| `native` |  |  |  |  |  |  | 3023.4 | 3583.6 |
| `emit` | 92.0 | 71.1 | 110.2 | 107.2 | 111.0 | 119.4 | 107.2 | 119.4 |
| the checks | 13.3 | 11.2 | 22.5 | 23.7 | 22.7 | 24.4 | 23.7 | 24.4 |
| Total | 2541.4 | 2070.8 | 3955.7 | 3782.5 | 3969.5 | 4640.7 | 7009.9 | 8448.3 |

The same compile in units at `-O1`; only the stages that moved by 10 million or
more:

| Stage | Before | Now |
| --- | ---: | ---: |
| `index` | 334.6 | 320.3 |
| `parse` | 245.8 | 232.2 |
| `elaborate` | 399.4 | 380.1 |
| `expand` | 63.9 | 100.1 |
| `shake` |  | 31.4 |
| `lift` | 81.2 | 148.1 |
| `mono` |  | 64.2 |
| `workers` | 79.1 | 121.0 |
| `simplify` | 408.4 | 699.4 |
| `gvn` |  | 71.4 |
| `registers` | 637.2 | 327.1 |
| `unit-export` | 245.1 | 314.1 |
| `unit-undo` | 48.7 | 62.0 |
| `unit-load` | 44.0 | 69.0 |
| `link` | 239.0 | 223.7 |
| Total | 4483.2 | 4812.2 |

The machine code of a program costs this many instructions for each operation of
Low: the VM's where the compiler runs on it, and the machine's where the
compiler is native code itself. The compiler is that of `15237642c4` (*before*),
or the same with the back end as it is here (*now*), and compiles the sources of
`15237642c4`. The budget is 8,700 of the VM's at `-O1`:

| Machine | Level | Operations of Low | VM instructions, before | now | Machine instructions, before | now |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| x86-64 | -O0 | 364,837 | 9,720 | 6,532 | 49,954 | 28,773 |
| x86-64 | -O1 | 437,925 | 8,492 | 5,931 | 42,208 | 26,926 |
| x86-64 | -O2 | 487,887 | 8,936 | 6,149 | 43,960 | 27,935 |
| AArch64 | -O0 | 364,837 | 10,158 | 7,821 | 49,711 | 34,211 |
| AArch64 | -O1 | 437,925 | 8,001 | 6,410 | 38,760 | 28,652 |
| AArch64 | -O2 | 487,887 | 8,070 | 6,420 | 39,144 | 28,703 |

An operation costs the most at `-O0`, where more of them are of the dear kinds:
with nothing inlined the same sources have 43,000 calls of closures for 12,000
at `-O1`, and 63,000 allocations for 44,000, each of which has a slow path
beside its code. The whole compile, for x86-64, takes 0.76 of the machine
instructions that it took at `-O0`, and 0.85 at `-O1` and at `-O2`.

### Single changes, on the compiler

What each pass is worth is in *What the levels and passes are worth*. Two
changes are not there: `concat`, a part of the pass `simplify` that joins a
chain of `^` in one step, and one in the compiler's own source, whose hash
tables (`StampTable`) now make one object an entry for two. Rune's compiler at
`3417c92d8e`, built by itself with and without each, compiling itself as `make`
builds it, on tier 2 in 3 GB:

| Level | What is switched on | the compiler's run, tier 2 | its run, VM instructions | its compile, VM instructions | its code | run without, with |
|---|---|---:|---:|---:|---:|---:|
| -O1 | concat | -0.22% | -0.01% | -0.03% | -0.24% | 62.938G, 62.799G |
| -O1 | StampTable's buckets of one object | -1.98% | -1.21% | -0.09% | -0.09% | 64.069G, 62.799G |
| -O2 | concat | -0.21% | +0.00% | +0.04% | -0.19% | 62.600G, 62.466G |
| -O2 | StampTable's buckets of one object | -2.03% | -1.17% | -0.06% | -0.08% | 63.758G, 62.466G |

An earlier measure, in the heap as shipped and on an earlier tree, had `results`
at `-O1` cost the compiler 0.9%; here, in 3 GB, it saves 0.6%. It runs at `-O1`
now.

### The counts

`make perf-check` runs these workloads with `runevm --count` and checks the
results against the limits in `tests/perf/*.budget` and
`tests/perf/stack/*.budget`. The table gives the counters from the runs. For
workloads with a scaling check, the runner’s summary gives the counts for the
input listed here. The budget files record the inputs and parameters for each
workload.

A compile's count depends on whether it finds the library's index
([build.md](build.md), *A library's index*) or makes it, some 86 million
instructions. The budgets are of a compile that finds it: `budgets/indexes`, and
`bin/rune-budget` run by hand, makes the indexes they read before the first is
measured, whatever `lib/cache` holds.

A budget with a line `live` also holds the most bytes live after a full
collection of the workload's compile on the register VM, with a full collection
each time the heap has grown by a tenth (`--heap-fill 90`). The bootstrap, the
compiler compiling itself, has one: it fails where the compiler keeps a program,
or a table of a pass, longer than it reads it ([ir.md](ir.md), *What a compile
keeps*).

| Workload | Engine | Bytecode instructions | Bytes allocated | Objects |
|---|---|---:|---:|---:|
| Bootstrap | Register | 3,657,425,348 | 4,057,434,920 | 144,929,346 |
| Bootstrap | Stack | 7,286,709,126 | 4,031,236,096 | 144,728,306 |
| Compile hello | Register | 2,281,483 | 4,147,704 | 100,541 |
| Compile hello | Stack | 4,308,722 | 4,136,904 | 100,091 |
| Compile signatures | Register | 29,878,406 | 30,719,000 | 1,074,545 |
| Compile signatures | Stack | 56,058,904 | 30,691,632 | 1,073,688 |
| Sharing specifications (`share 200 16`) | Register | 22,050,087 | 17,808,464 | 483,772 |
| Nested sharing specifications (`sharenest 200 16`) | Register | 20,201,927 | 16,319,624 | 464,947 |
| Where-type chain (`where 1000 400`) | Register | 12,058,691 | 11,317,064 | 346,779 |
| Large signature (`sig 2000`) | Register | 14,509,008 | 16,528,568 | 507,430 |
| Functor applications (`funapp 40 80`) | Register | 42,040,963 | 54,735,944 | 1,767,410 |
| Nested functors (`funnest 8 2 8`) | Register | 121,113,420 | 141,660,816 | 4,453,376 |
| Exponential functor input (`expo 20`) | Register | 2,619,877 | 4,356,248 | 109,449 |

## HOL4

HOL4 is a theorem prover written in SML, which it compiles and runs as it goes.
Here `0c8554fe5`, with the [overloading
annotations](plans/hol4-overloading-declaration.patch), is built by each Rune
from a clean tree, `bin/build -j4`, on the JIT as shipped. The figures are of
all its processes together. Then its kernel is put to work
(`scripts/hol-kernel.sml`), and two theories are made again.

| HOL4 | Before | Now | Change |
| --- | ---: | ---: | ---: |
| Its tools, compiled (`configure.sh`) | 78.37G | 65.22G | -16.8% |
| The kernel, built to `bin/hol.state0` | 125.77G | 131.58G | +4.6% |
| The core theories, built to `bin/hol.state` | 1937.41G | 1931.96G | -0.3% |
| `mergesort` and what it needs | 115.48G | 101.52G | -12.1% |
| The theory `logroot`, made again | 37.08G | 35.13G | -5.3% |
| The theory `mergesort`, made again | 42.60G | 36.50G | -14.3% |
| The kernel at work, `hol-kernel` in `hol.state` | 37.97G | 26.00G | -31.5% |
| ... its VM instructions | 13.61G | 13.76G | +1.1% |
| ... its allocation | 25.69GB | 19.88GB | -22.6% |
| `hol.state0`, bytes | 54,299,042 | 63,553,838 | +17.0% |
| `hol.state`, bytes | 92,826,878 | 112,857,217 | +21.6% |

The gain at work is the code's, not the nursery's: at `3417c92d8e`, where it was
25.1%, it was 24.7% with a nursery of 8 MB in both.

HOL4 keeps its state in an image, a running VM saved to a file, with Rune's
compiler in it, for the SML still to come:

| `hol.state` (MB) | Before | Now |
| --- | ---: | ---: |
| The file | 92.8 | 112.9 |
| HOL's own data | 16.8 | 16.8 |
| The compiler's session, which the image carries | 41.9 | 53.9 |
| Bytecode | 14.9 | 17.6 |
| The line table and the inlined calls | 8.0 | 11.4 |
| The representations of the code's registers | 4.1 | 5.1 |
| The rest: names, constants, exports | 7.2 | 8.0 |

Of the 12 MB that the compiler's session grew by, 7 are the intermediate form of
functions that a later file may copy, with the types they name
([units.md](units.md)).

## Haskell

`rhc` is Rune's compiler of Haskell ([rhc.md](rhc.md)). It makes a program into
Core, a small typed lazy language, optimises that, and hands it to the middle
and back end of the SML compiler: the passes over Mid, the form of a program
that both languages share, then bytecode, and the VM or native code. The SML's
gains are therefore largely Haskell's too, and what is particular to Haskell is
laziness: an argument that is not needed yet is passed as a *suspension*, an
object that computes it when it is first asked for.

The programs are the 49 programs of GHC's nofib suite in the repository that
both compilers accept, the 7 of `tests/hs/perf`, and 24 more of nofib's that
stand beside their SML versions in the benchmark suite (the *lazy ports*). They
run as shipped, in a heap of at most 1 GiB, and print what they should. Bytes
are what `runevm --count` counts, and for GHC what its runtime reports.

### Haskell now against before

| Programs | `-O1`: instructions | bytes | `-O2`: instructions | bytes | native, `-O1` | native, `-O2` |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| nofib (49) | 0.40 | 0.41 | 0.81 | 0.89 | 0.39 | 0.80 |
| `tests/hs/perf` (7) | 0.48 | 0.63 | 0.76 | 0.96 | 0.42 | 0.66 |
| lazy ports (24) | 0.35 | 0.26 | 0.80 | 0.73 | 0.34 | 0.80 |

The native columns are against before as shipped, which had no native code of
Haskell. They are close to the JIT's, because a function that makes or forces a
suspension is still left to the JIT. Haskell's native figures, here and below,
are `a6f1537eec`'s: five programs of nofib that divide, compiled and run again
on `7e1589d2bb`, moved by less than 0.01%.

- **`-O1` optimises Core now**, which before only `-O2` did. Without that it
  would run 0.86 of before's instructions on nofib. `-O2` runs 0.89 of `-O1`'s,
  where before it ran 0.44.
- **At `-O2` the collector and list comprehensions gain most.** The nursery, the
  small space where objects are made and die, begins at 4 MiB instead of 1, so
  that fewer live long enough to be copied: with 1 MiB, nofib's 0.81 would be
  0.87. `exp3_8` runs 0.42 of its instructions for the same bytecode executed. A
  list comprehension no longer makes a list for each element that it draws from,
  which takes `paraffins` to 0.44.
- **Over 1% more instructions than before:** at `-O1` none; at `-O2` `lcss`
  (+6.5%, with -0.7% of the bytecode and -0.6% of the bytes). `lcss` makes
  fifteen full collections there for ten, and that hangs on the size of the
  heap: with five settings of the heap and the nursery it runs between 0.76 and
  1.07 of before's instructions, and most as shipped.
- **The programs that compute with large integers hardly move.** In 11 of the
  49, the arithmetic of `Integer` takes over 30% of the instructions, in GMP and
  in the conversions to and from its form; in `pidigits` it takes nearly all.
  Together they run 0.96 of before's instructions at `-O2`, the other 38 0.77.

Where the instructions go at `-O2`, by samples, in the 46 nofib programs that
run at least 100M of them when GHC compiles them without optimisation. The last
row compares the sums over the programs:

| | Compiled code | Collector | Large integers | The JIT itself | The rest |
| --- | ---: | ---: | ---: | ---: | ---: |
| before, mean share | 57.7% | 17.3% | 17.2% | 4.3% | 3.4% |
| now, mean share | 64.5% | 7.9% | 18.3% | 5.5% | 3.7% |
| now / before | 0.86 | 0.44 | 0.99 | 1.04 | 0.96 |

### Against GHC

Instructions over GHC's at its three levels, and bytes allocated over those of
`ghc -O1`:

| rhc | nofib: `ghc -O0` | `ghc -O1` | `ghc -O2` | bytes | lazy ports: `ghc -O1` | bytes |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| before, `-O1` | 6.76 | 12.19 | 12.60 | 3.61 | 22.10 | 10.43 |
| before, `-O2` | 2.95 | 5.31 | 5.49 | 1.47 | 8.26 | 2.73 |
| now, `-O1` | 2.69 | 4.84 | 5.00 | 1.49 | 7.63 | 2.68 |
| now, `-O2` | 2.38 | 4.28 | 4.43 | 1.31 | 6.64 | 2.01 |
| now, `-O1`, native | 2.65 | 4.77 | 4.94 | 1.49 | 7.58 | 2.68 |
| now, `-O2`, native | 2.34 | 4.22 | 4.37 | 1.31 | 6.59 | 2.01 |

At `-O1` rhc's programs run fewer instructions now than they did at `-O2`. On
the 38 programs of nofib that do not live on large integers, `-O2` runs 3.37
times the instructions of `ghc -O1`, where it ran 4.39; on the other 11, 9.8
times. The furthest behind are `pidigits` (77.6), `symalg` (42.5) and
`bernouilli` (13.1), all three on large integers, and the nearest `digits-of-e1`
(1.08), `exp3_8` (1.42) and `digits-of-e2` (1.54). Compiled at `-O2`, seven of
the 49 run fewer instructions than GHC without optimisation, where three did.

What is left of the difference is less in what rhc makes of a program than in
what a step costs. Outside the programs on large integers it executes 0.27
bytecode instructions for each machine instruction of `ghc -O1`, and each takes
12.6 of the machine's, the collector included.

### What the passes do for Haskell

The programs of nofib and `tests/hs/perf` at `-O2` with one pass left out,
against `-O2` whole. The passes are the SML compiler's, but for the last, which
is of rhc's optimiser of Core and evaluates at once what the next step asks for
anyway:

| Left out | Instructions | Bytes | The compile's instructions | Programs it does not change |
| --- | ---: | ---: | ---: | ---: |
| `results` | 1.011 | 1.027 | 0.997 | 0 of 56 |
| `reworkers` | 1.001 | 1.000 | 0.998 | 6 of 56 |
| `mono` | 1.000 | 1.000 | 0.996 | 56 of 56 |
| `fspec` | 1.000 | 1.000 | 1.000 | 56 of 56 |
| `valfun` | 1.000 | 1.000 | 0.998 | 56 of 56 |
| `resimplify` | 1.000 | 1.001 | 0.991 | 0 of 56 |
| `cse` | 1.001 | 1.000 | 0.992 | 0 of 56 |
| `gvn` | 1.000 | 1.000 | 0.994 | 0 of 56 |
| `once` | 1.003 | 1.000 | 0.998 | 0 of 56 |
| `core-let-case` | 1.012 | 1.020 | 1.001 | 0 of 56 |

`mono`, `fspec` and `valfun`, which make calls of unknown functions known,
change no Haskell program. They look for a function that is given another
function, and in Haskell that one is mostly given as a suspension; and `mono`
copies a function for the types at which it tests SML's polymorphic equality,
where Haskell's `==` is a method that the caller passes along.

`results`, which returns a tuple's parts without making the tuple, is worth 0.3%
on nofib. On two of the short programs of `tests/hs/perf` it is worth a fifth,
since they then allocate just less than one nursery and are never collected.

### What compiling Haskell costs

The 56 programs of nofib and `tests/hs/perf`, in instructions against the first
row:

| rhc | Compiled by | at `-O1` | at `-O2` |
| --- | --- | ---: | ---: |
| before | Rune before | 1 | 1 |
| before | Rune now | 0.91 | 0.92 |
| now | Rune now | 0.90 | 0.77 |

The second row is the same compiler as the first, compiled by Rune now, and what
it writes is the same byte for byte: it says what Rune's better code saves. The
work that rhc does of its own went to 1.00 of it at `-O1`, which has three
passes over Core more than before, and to 0.83 at `-O2`. Native code takes 1.26
times the compile to bytecode at `-O1`, and 1.24 at `-O2`.

## Prolog and Scheme

`rprolog` and `rscheme` compile Prolog and Scheme through Mid as well
([rprolog.md](rprolog.md), [rscheme.md](rscheme.md)). A compiled program is
linked with a *support layer*: unification, arithmetic, strings and the rest of
the language's library, written in SML and compiled beforehand, unit by unit.
`--native` makes native code of the program's own clauses and procedures. The
layer stays bytecode, which the JIT compiles.

The programs are small and well known: in Prolog the naive reversal of a list,
the queens' problem, Takeuchi's function, the zebra puzzle and symbolic
derivatives; in Scheme Fibonacci with the queens, and five of the R7RS
benchmarks. Each is compiled at its compiler's default level and run as shipped,
on `a6f1537eec`; on `7e1589d2bb` each moves by less than 0.01%.

| Program | Tier 2 | Native | Native / tier 2 | Bytecode still run by the VM |
| --- | ---: | ---: | ---: | ---: |
| Prolog, `nrev` | 20.60G | 20.47G | 0.99 | 82.6% |
| Prolog, `queens` | 5.76G | 5.49G | 0.95 | 85.8% |
| Prolog, `tak` | 8.89G | 8.61G | 0.97 | 81.9% |
| Prolog, `zebra` | 6.89G | 6.77G | 0.98 | 93.2% |
| Prolog, `deriv` | 16.35G | 15.98G | 0.98 | 86.1% |
| Scheme, `fibnq` | 1.46G | 0.93G | 0.64 | 0.2% |
| Scheme, `deriv` | 0.48G | 0.32G | 0.67 | 16.3% |
| Scheme, `earley` | 0.69G | 0.49G | 0.70 | 66.7% |
| Scheme, `nqueens` | 0.38G | 0.25G | 0.65 | 19.8% |
| Scheme, `gcbench` | 2.30G | 1.87G | 0.81 | 54.1% |
| Scheme, `fft` | 0.75G | 0.45G | 0.60 | 44.8% |

The last column says why the two languages differ. A Prolog clause does little
but call the layer, which keeps 82 to 93% of the bytecode, so native code of the
clauses gives 0.97 of tier 2's instructions. Scheme's arithmetic and lists are
mostly in the procedures' own code, of which the VM keeps 0.2 to 67%, and native
code gives 0.68.

### If the support layer were native too

The compiler keeps no native code of a unit compiled apart, so that a layer has
none. What it would bring was measured with an experimental compiler that
compiles the layer again with each program and makes native code of all of it:

| Program | Tier 2 | Native | Native, layer too | Executable | Layer too | Native code's making, VM instructions | Layer too |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Prolog, `nrev` | 20.60G | 20.47G (0.99) | 16.56G (0.80) | 15.9 MB | 22.8 MB | 0.87G | 2.32G |
| Prolog, `queens` | 5.76G | 5.49G (0.95) | 3.89G (0.68) | 16.0 MB | 22.9 MB | 0.87G | 2.33G |
| Scheme, `gcbench` | 2.30G | 1.87G (0.81) | 1.53G (0.67) | 28.8 MB | 32.9 MB | 1.98G | 3.09G |

With the layer native, nothing is left to the JIT: the VM executes one bytecode
instruction of each program. The three programs run 0.80, 0.68 and 0.67 of tier
2's instructions. The executables grow by 43%, 43% and 14%, and making the
native code costs 2.7, 2.7 and 1.6 times as much.

## Reals and 64-bit numbers kept as words

Every value of Rune's has the size of one machine word, whose lowest bit tells a
pointer from a number. A real or a 64-bit number is kept as it is, *raw*, while
it is in a register of its own. Where it is stored in a tuple, a constructor or
a `real array`, it is made into such a word and back, in 6 and 8 instructions,
and the few that fit no word get an object on the heap. Between functions the
JIT passes them as words too.

The table gives what these conversions take of all the instructions of ten
programs that compute with reals, at `-O1`, by where the real lies as a word.
The native shares are exact counts of the instructions of each executable, on
`a6f1537eec`; the JIT's, at tier 2, are those of
[plans/performance/jit.md](plans/performance/jit.md), counted conversions at a
weight. All are upper bounds of what storing the reals raw would save.

| Program | Records: native | tier 2 | Arrays, refs: native | tier 2 | Calls: native | tier 2 | Loops: native | Globals: native | Not attributed: tier 2 | All: native | tier 2 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `nucleic` | 35.6% | 20.9% | 0.0% | 0.0% | 7.1% | 4.8% | 0.5% | 0.0% | 16.2% | 43.2% | 41.9% |
| `ray` | 36.8% | 20.1% | 0.0% | 0.0% | 4.5% | 2.4% | 0.0% | 0.0% | 10.7% | 41.3% | 33.2% |
| `raytrace` | 10.3% | 13.5% | 15.4% | 11.2% | 15.0% | 7.7% | 0.0% | 0.0% | 2.0% | 40.8% | 34.4% |
| `tsp` | 21.6% | 15.5% | 0.0% | 0.0% | 10.7% | 6.4% | 0.0% | 0.1% | 4.4% | 32.4% | 26.3% |
| `barnes-hut` | 22.1% | 19.3% | 2.3% | 1.6% | 7.1% | 1.5% | 0.0% | 0.1% | 6.4% | 31.6% | 28.8% |
| `fft` | 0.0% | 0.0% | 22.8% | 15.5% | 1.8% | 1.1% | 0.0% | 0.0% | 2.4% | 24.5% | 19.0% |
| `simple` | 1.4% | 0.0% | 4.4% | 1.0% | 14.1% | 1.9% | 0.0% | 0.0% | 13.8% | 20.0% | 16.8% |
| `mandelbrot` | 0.0% | 0.0% | 0.0% | 0.0% | 0.0% | 0.0% | 0.0% | 13.4% | 7.9% | 13.4% | 7.9% |
| `matrix-multiply` | 0.0% | 0.0% | 0.0% | 0.0% | 12.9% | 3.8% | 0.0% | 0.0% | 10.5% | 12.9% | 14.3% |
| `tensor` | 8.8% | 1.5% | 0.0% | 0.0% | 0.5% | 0.8% | 0.0% | 0.0% | 2.9% | 9.3% | 5.2% |

- **Reals in tuples and constructors** cost most: 37% of `ray`, 36% of
  `nucleic`, 22% of `barnes-hut`, 22% of `tsp` and 10% of `raytrace` natively,
  and at tier 2 21% of `nucleic`, 20% of `ray`, 19% of `barnes-hut`, 16% of
  `tsp` and 14% of `raytrace`. Much of what the JIT's counter could not
  attribute is of these too, by what the native count says of the same
  operations.
- **Reals in a `real array`**: 23% of `fft` and 15% of `raytrace` natively. The
  reals of `matrix-multiply` come from an array as well, but through a function
  that returns them, so both the array and the result would have to hold them
  raw.
- **Reals passed and returned**: 15% of `raytrace`, 14% of `simple` and 13% of
  `matrix-multiply` natively. Where `results` returns the parts of a tuple one
  by one, its reals still go as words: a part of what `raytrace` paid for tuples
  it pays for results now. The JIT's shares are from before that pass ran at
  `-O1`.
- **Reals kept through a loop** stay raw natively. At tier 2 the sum that
  `matrix-multiply` converts each time round is 6.7% of it.
- **A global real** is a word too: `mandelbrot` reads one for each pixel, 13% of
  its native instructions.

## What is left to gain

Two measurements say what further work on the compiler could still remove, and
from which programs.

**What native instructions are for.** Every instruction that MLton's 49
programs, the 16 of `tests/perf` and the compiler itself execute when they are
compiled natively at `-O1`, by what it is for. The shares are means over the
programs of a set, so that each counts alike:

| Instructions for | MLton's programs | Most | `tests/perf` | The compiler |
| --- | ---: | --- | ---: | ---: |
| Calls and returns | 14.1% | 51% (`fib`) | 4.5% | 12.8% |
| Moving values between registers and the stack | 10.1% | 39% (`tailfib`) | 6.9% | 5.2% |
| Tests and jumps | 11.0% | 45% (`even-odd`) | 5.8% | 10.9% |
| Arithmetic on ints and words, with its overflow tests | 10.2% | 53% (`psdes-random`) | 27.8% | 4.5% |
| Elements of arrays, vectors, strings and refs, with their bounds tests | 9.9% | 46% (`tensor`) | 2.5% | 6.2% |
| Making reals and 64-bit numbers into words and back | 5.5% | 43% (`nucleic`) | 0.0% | 0.0% |
| Making tuples, constructors and closures | 5.1% | 22% (`logic`) | 1.1% | 5.1% |
| Reading their fields | 4.1% | 18% (`life`) | 0.3% | 3.6% |
| Arithmetic on reals | 2.2% | 20% (`mandelbrot`) | 1.2% | 0.0% |
| Installing handlers, raising | 1.1% | 19% (`knuth-bendix`) | 0.0% | 0.1% |
| Constants and globals | 1.6% | 22% (`mandelbrot`) | 4.1% | 1.4% |
| The collector, and allocation in C | 10.6% | 86% (`tailmerge`) | 3.8% | 42.4% |
| Large integers | 3.8% | 83% (`smith-normal-form`) | 5.3% | 1.7% |
| The runtime's other C, and calls into it | 10.6% | 84% (`checksum`) | 36.8% | 6.2% |

The first figure is the mean of MLton's programs, the second the compiler's:

- **Calls** (14%, 13%) shrink by better choices of what to inline, and by
  finding out which functions a function given as a value can be.
- **Moves, constants and globals** (12%, 7%) are the register allocator's: it
  keeps a value in one place for the whole of its life, where it could give the
  register away for the stretch that does not need it, or make a constant again.
- **Elements and int arithmetic** (20%, 11%) each contain a test, of the bounds
  or of overflow, that a loop whose index is known to stay in range does not
  need.
- **Words for reals, and making objects** (11%, 5%) shrink by storing reals raw
  and by returning and passing the parts of a small object without making it.
- **The collector** (11%, 42%) is the largest item of the compiler's. There 85%
  of it is collecting the nursery, copying out of it what still lives. Fewer
  objects, or a collector that does less for each, would shrink it. Of the bytes
  that the compiler allocates 30% live long enough to be copied. In the heap it
  is shipped with, which begins at 64 MiB, nine full collections come on top and
  make it run 30% more instructions than in one of 3 GB.
- **Large integers and the rest of the runtime** (14%, 8%) are no work of the
  compiler's.

Of MLton's programs, the 21 longest were counted over their first 2 to 13
billion instructions. The compiler ran whole, in a heap that begins at 1 GiB.
The counts are of `a6f1537eec`. Native code still divided by a constant with the
machine's division there, which was a part of the arithmetic of `tests/perf`:
those programs run 0.87 of its instructions now, and MLton's 0.999.

**What a perfect pass would save.** An *oracle* is a VM that watches every value
a program computes and counts what a pass that knew all of them could have
saved. No real pass gets there; a small figure says that a pass of that kind is
not worth writing. In percent of the bytecode executed, but where the row says
otherwise, for MLton's programs and for the compiler compiling itself; *then* is
`d736482f38` of 2026-12-17:

| Bound | MLton's, mean: then | now, `-O1` | now, `-O2` | Most, `-O1` | The compiler: then | now, `-O1` | What would take it |
| --- | ---: | ---: | ---: | --- | ---: | ---: | --- |
| Calls of functions of at most 20 instructions | 1.9 | 1.9 | 1.8 | 10.6 (`fib`) | 3.1 | 3.4 | inlining by what a call would gain |
| Bounds-checked accesses | 4.6 | 4.3 | 4.5 | 25.4 (`fft-realarray`) | 2.6 | 2.6 | working out ranges of loops' indices |
| What a loop computes again each time round | 4.4 | 3.7 | 4.7 | 29.4 (`mandelbrot`) | 0.9 | 0.9 | moving it before the loop |
| What is computed again elsewhere | 1.9 | 1.2 | 1.2 | 13.6 (`checksum`) | 2.2 | 1.0 | sharing across more of a function |
| Reads of a ref or array repeated with no write between | 0.5 | 0.1 | 0.1 | 1.7 (`ratio-regions`) | 0.8 | 0.0 | nothing more: `cse` and `gvn` have it |
| Constants made again | 2.6 | 1.7 | 1.9 | 15.3 (`md5`) | 1.0 | 0.7 | a register allocator that weighs it |
| Loops over arrays of raw reals or bytes | 7.2 | 5.8 | 5.8 | 100 (`zern`) | 0.0 | 0.0 | vector instructions |
| Calls through a closure, % of calls | 22.7 | 19.2 | 14.8 | 100 (`vector-rev`) | 18.8 | 18.6 | following functions through the whole program |
| Bytes that `map`, `@` and their like allocate, % of bytes | 5.9 | 5.7 | 7.0 | 100 (`vector-rev`) | 9.5 | 9.9 | joining them so that no list is made between |

`cse` and `gvn` were written for the fourth and the fifth row. They took the
compiler's 2.2% to 1.0% and MLton's 1.9% to 1.2%, and nearly all of the repeated
reads. Calls through a closure are 14.8% of the calls of MLton's programs at
`-O2`, where `mono`, `fspec` and `valfun` make functions known, for 19.2% at
`-O1`. The other rows moved by a point and a half at most. What is left in them
is mostly of few programs, and in the compiler only its calls and the lists it
makes in between stand out. A call of a small function counts here as one
instruction of bytecode, and costs many of the machine's, as the table before
says.

The oracle's figures are of `3417c92d8e`, half a day older than the tree of the
rest of this document, when `once` and `results` still ran from `-O2`. Ten of
the programs were measured again on this tree. The means of the rows in percent
of the bytecode are within half a percent of what they were on those ten; calls
of small functions moved most, from 3.1% to 2.8%.

## Measured on 2026-11-23

Times and cycles, which need a quiet machine and were not taken again. They are
of master at `9c0999f9c7`, before the roadmap, on this machine, pinned to one
core: history, but for how Rune stands to the others in time. The rest of that
day's tables -- cycles by engine, on MLton's programs, of the compiler's builds,
and the 258 rows of the benchmark suite -- are in this file as it stood at
`3417c92d8e`, and [performance-deepdive.md](performance-deepdive.md) follows
them.

### Wall-clock time (`make perf`)

Milliseconds for one execution of the test's body: the fastest of three rounds
in three passes. Parentheses give Rune's time divided by the configuration's.
`rune:opt` was the stack bytecode translated by `runeopt`, which `rune --native`
has replaced. The second table uses Rune's Basis Library built by each host. The
32-bit `xc1:smlnj32` lacks the timer the wrapper uses, and the `xc1` builds
leave out `intinf_fact`, whose constants the hosts type at their own IntInf
type.

| Program | rune | rune:stack | rune:opt | mlton | smlnj-legacy | smlnj32 | smlnj-dev | polyml | mlkit |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `array_sieve` | 0.89 | 9.64 (0.1) | 2.15 (0.4) | 0.53 (1.7) | 1.27 (0.7) | 0.93 (1.0) | 0.66 (1.3) | 0.57 (1.5) | 0.77 (1.2) |
| `fib` | 0.37 | 6.44 (0.1) | 1.76 (0.2) | 0.45 (0.8) | 0.48 (0.8) | 0.45 (0.8) | 0.43 (0.9) | 0.39 (0.9) | 1.56 (0.2) |
| `hash_mod` | 1.05 | 17.97 (0.1) | 5.95 (0.2) | 1.65 (0.6) | 3.68 (0.3) | 1.37 (0.8) | 1.10 (1.0) | 3.32 (0.3) | 5.40 (0.2) |
| `intinf_fact` | 0.49 | 0.63 (0.8) | 0.40 (1.2) | 0.03 (17.8) | 0.23 (2.1) | 0.43 (1.1) | 0.18 (2.7) | 0.08 (6.3) | 2.98 (0.2) |
| `list_ops` | 1.62 | 7.23 (0.2) | 3.49 (0.5) | 1.81 (0.9) | 1.94 (0.8) | 1.70 (1.0) | 1.23 (1.3) | 1.33 (1.2) | 1.47 (1.1) |
| `real_nbody` | 0.55 | 4.90 (0.1) | 1.42 (0.4) | 0.59 (0.9) | 0.50 (1.1) | 0.52 (1.1) | 0.50 (1.1) | 1.18 (0.5) | 1.87 (0.3) |
| `string_ops` | 6.16 | 13.77 (0.4) | 6.75 (0.9) | 1.91 (3.2) | 3.14 (2.0) | 2.82 (2.2) | 1.53 (4.0) | 2.23 (2.8) | 3.59 (1.7) |
| `tak` | 0.17 | 2.25 (0.1) | 0.71 (0.2) | 0.13 (1.3) | 0.25 (0.7) | 0.26 (0.6) | 0.23 (0.7) | 0.13 (1.2) | 0.49 (0.3) |
| `word_bits` | 0.29 | 5.12 (0.1) | 0.99 (0.3) | 0.10 (2.9) | 0.27 (1.1) | 0.26 (1.1) | 0.11 (2.6) | 0.17 (1.7) | 0.29 (1.0) |

| Program | rune | xc1:mlton | xc1:smlnj-legacy | xc1:smlnj32 | xc1:smlnj-dev | xc1:polyml | xc1:mlkit |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `array_sieve` | 0.89 | 0.54 (1.6) | 1.30 (0.7) | n/a | 0.63 (1.4) | 0.81 (1.1) | 0.83 (1.1) |
| `fib` | 0.37 | 0.41 (0.9) | 0.46 (0.8) | n/a | 0.40 (0.9) | 0.34 (1.1) | 1.68 (0.2) |
| `hash_mod` | 1.05 | 3.27 (0.3) | 3.74 (0.3) | n/a | 1.07 (1.0) | 3.62 (0.3) | 4.18 (0.3) |
| `intinf_fact` | 0.49 | n/a | n/a | n/a | n/a | n/a | n/a |
| `list_ops` | 1.62 | 1.24 (1.3) | 2.06 (0.8) | n/a | 1.41 (1.1) | 1.40 (1.2) | 1.84 (0.9) |
| `real_nbody` | 0.55 | 0.60 (0.9) | 0.50 (1.1) | n/a | 0.50 (1.1) | 1.21 (0.5) | 1.61 (0.3) |
| `string_ops` | 6.16 | 2.80 (2.2) | 4.53 (1.4) | n/a | 2.39 (2.6) | 3.40 (1.8) | 4.15 (1.5) |
| `tak` | 0.17 | 0.16 (1.1) | 0.25 (0.7) | n/a | 0.22 (0.8) | 0.14 (1.2) | 0.46 (0.4) |
| `word_bits` | 0.29 | 0.10 (3.0) | 0.30 (1.0) | n/a | 0.11 (2.7) | 0.16 (1.9) | 0.33 (0.9) |

### The benchmark suite

The [benchmark suite](../examples/benchmarks/README.md) at its normal inputs,
the median wall time of three fresh processes, start included; Rune at `-O2` as
shipped, the hosts at their defaults. The ratios are Rune's time over the
host's, of the programs that take at least 0.05 s on Rune and 0.02 s on the
host.

First 152 workloads

| Host | Paired programs | Geometric mean | Median |
| --- | ---: | ---: | ---: |
| MLton | 63 | 2.07 | 2.00 |
| SML/NJ 110.99.9 | 67 | 0.77 | 0.83 |
| Poly/ML | 68 | 1.06 | 1.04 |

First 258 workloads

| Host | Paired programs | Geometric mean | Median |
| --- | ---: | ---: | ---: |
| MLton | 113 | 2.01 | 1.86 |
| SML/NJ 110.99.9 | 121 | 0.70 | 0.70 |
| Poly/ML | 122 | 1.05 | 1.06 |

### HOL4 against Poly/ML

HOL4 `3d15b18a8` built by Rune with the [overloading
annotations](plans/hol4-overloading-declaration.patch), compared with HOL4
`bdc6917ee`. What this table called Poly/ML 5.9.2 was a HOL built by Poly/ML
5.7.1 without GMP, as was found later
([plans/performance/ir-and-optimization.md](plans/performance/ir-and-optimization.md),
*Measuring*). Theory rows are the fastest rebuild of three, the kernel the run
of five with the fewest cycles.

| Workload | Rune | Poly/ML | Ratio | Rune instructions | Poly/ML instructions | Ratio |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `logroot` theory | 6.30 s | 3.80 s | 1.66 | 35.12G | 14.03G | 2.50 |
| `mergesort` theory | 7.20 s | 4.30 s | 1.67 | 41.94G | 16.78G | 2.50 |
| Kernel work, cycles | 18.48G | 8.97G | 2.06 | 37.38G | 11.63G | 3.21 |

| Kernel workload | Rune processor time | Poly/ML processor time | Ratio |
| --- | ---: | ---: | ---: |
| `EVAL-FACT-60` | 0.359 s | 0.175 s | 2.05 |
| `EVAL-FACT-150` | 4.060 s | 1.982 s | 2.05 |
| `PROVE_TAC-x20` | 0.070 s | 0.009 s | 7.78 |
| `SIMP_CONV-arith-x200` | 0.231 s | 0.080 s | 2.89 |
| `DECIDE-x200` | 0.242 s | 0.099 s | 2.44 |
| `Arbnum-mul-x200000` | 0.102 s | 0.011 s | 9.27 |
| `type_of-term-x200000` | 0.003 s | 0.001 s | 3.00 |


## Measuring

A figure of this page is one of these commands on the program named, with a
release of `perf` that counts `instructions:u`:

    RUNE_CACHE= perf stat -e instructions:u bin/rune -O1 P.sml -o P.rbc              # the compile
    perf stat -e instructions:u bin/runevm --jit=all --jit-tier=2 P.rbc              # tier 2
    bin/rune --native -O2 -o P P.sml && perf stat -e instructions:u ./P              # native
    bin/runevm --jit=all --count --jit-stats P.rbc                                   # VM instructions, bytes, tier 2's code

* `RUNE_CACHE=` keeps the compile from the store; the library's index has to be
  there (`make`, which writes `lib/cache`).
* `--count` adds up to 0.6% to a program that allocates much: count and measure
  in two runs.
* One run is enough for instructions: two differ by less than one in ten
  thousand. But a full collection falls elsewhere as soon as the code differs,
  which can move a program that allocates by 5% to 7% either way. Where a small
  difference matters, run both in a heap where no collection is full
  (`--heap-size 3221225472`), and say so.
* `--jit=all` compiles every function of the program. For a large program of
  which a run uses a part, as the compiler is, measure as shipped too.
* The kernel takes few samples a second here
  (`/proc/sys/kernel/perf_event_max_sample_rate`), and drops the rest: a profile
  of a short run needs `valgrind --tool=callgrind`.

The tools of the repository, from its root after a fresh
`make boot vm runedoc repl`, with `bin/rune-measure`, `build/librunevm.a` and,
for the hosts, `make hosts host-builds HOSTS=all`:

| What | Command |
|---|---|
| `tests/perf`, wall-clock time | `make perf PERF_CONFIGS=rune,rune:stack,rune:native,hosts,xc1`, three passes |
| `tests/perf`, hardware counters | `bin/rune-measure perf-cycles --runs 5 --configs rune,mlton,polyml` |
| Rune's engines | `bin/rune-measure perf-cycles --runs 3 --configs rune,jit-baseline,jit-off,stack,native` |
| MLton's benchmark set | `bin/rune-measure perf-cycles --mlton-bench DIR NFILE --runs 3`, with MLton's `benchmark/tests` as DIR and `tests/perf/mlton-bench.txt` as NFILE; run it where the programs find their `DATA/` |
| The benchmark suite | `bin/rune-measure benchmarks time --profile normal --samples 3 --configs rune,native:mlton,native:smlnj-legacy,native:polyml --filter =NAME` |
| The compiler's builds | `bin/rune-measure perf-cycles --runs 5 --configs rune,jit-baseline,jit-off,stack,native,mlton,polyml WORKLOAD`, with `compile-hello`, `compile-sigs` or `bootstrap` |
| The compiler's stages | `bin/rune --pass-stats=count`, and `bin/rune-measure perf-units --runs 5 --configs tier2,mlton,polyml phases` |
| Rune compiling MLton | `bin/rune-build setup-mlton DIR` prepares the pinned source list |
| HOL4's theories and kernel | `bin/rune-measure hol-theory HOL THEORY --runs 3`; `perf stat -e instructions:u -- bin/rune-measure hol-kernel HOL` |
| Where the instructions go | `perf record -e instructions:u` of `bin/runevm --jit-perf-map P.rbc`, then `perf script -F period,ip,sym,dso` into `bin/rune-measure perf-groups` |
| The budgets | `make perf-check` |

Cycles and seconds need a quiet machine: pin a run to one core with
`taskset -c N`, take the least of five alternating rounds, and give the load
with them.

### The standing gate

    bin/rune-measure standing-gate BASE [CHANGE] [--set full]

says what a change to the runtime, to a primitive or to the Basis Library made
of a program of one thread. BASE and CHANGE are built trees, or records an
earlier run wrote; CHANGE is the tree the command is run from where it is not
given. The programs are those of `tests/perf/gate/programs.tsv`: 25 in the set
`quick` (the default, some minutes), 105 in the set `full`, and one in the set
`native` (below). Each side's own compiler compiles
the base's sources, and each program runs on the interpreter, on tier 1, on
tier 2 and as native code:

* once a side under `--count`. The instructions, the bytes and the objects must
  be the same, and so must the output: this holds the lazy programs and the
  Haskell ones too. A change that is to move a count says which programs with
  `--moves LABEL,...` (or `--moves all`), and the report lists them with both
  counts. (Native code counts no instructions, only what it allocates.)
* five times a side under `perf stat` (`--runs N`; 0 where the machine has no
  `perf`), base and change by turns on one processor. The user-mode
  instructions of a side are the median of its runs. The median ratio of the
  strict programs, and that of the compiler compiling itself, may be 1% above
  the base (`--budget PERCENT`); each program more than 1% above it is named.
* A program that suspends, and a Haskell one, is reported and not judged; its
  cycles are reported too, with whether the machine was still.
  The twelve of the group `lazy` suspend by `examples/benchmarks/shared/lazy.sml`,
  which is made of refs: none has a suspension of the runtime's, and what they
  show is the price of a store. That of a suspension's claim, its owner and its
  update shows in the group `haskell` alone.
* What a run costs whatever it does -- `hello` -- is a line of its own. It moves
  by up to 12,000 instructions with the number of names that the VM imports,
  since the dynamic loader's `strcmp` costs more or less with where `.dynstr`
  lies. Whether a difference is that or a change of Rune's, `perf stat -e
  instructions:u` of `--version` on the two VMs tells: it is there as well
  where it is the loader's.

It ends with `PASS` and 0, or with `FAIL`, the reasons and 1. The records of
both sides, each sample and each command are kept in the directory it names
(`tests/out/standing-gate/...`, or `--out DIR`). `--filter TEXT` keeps the
programs whose label has TEXT, `=LABEL` that one; `--engines tier2,native` keeps
engines.

Every tree's compiler compiles the same files with the same version string, and in
a directory of `/tmp` whose path is as long in every run, because the compiler's
counts follow the lengths of the paths above it; what it leaves is moved to the
run's own directory at the end. So a record holds for a run in another tree. Its
machine instructions hold for its processor and C compiler, and the report says
where those are others. A tree against itself gives ratios within a few parts in
10^5, but for a native program that ends within milliseconds.

`tests/perf/gate/base.tsv` is the record of the tree that the concurrent runtime
set out from, the full set with five runs a side. What a change costs is held
against it, and not against the change before, so that small costs add up in
view:

    bin/rune-measure standing-gate tests/perf/gate/base.tsv

`tests/perf/gate/native.tsv` is the record of the tree that the native code
generator's roadmap set out from ([plans/ir/codegen.md](plans/ir/codegen.md), D25), of one
program, which is the third set's, `native`: the compiler, as native code,
making its own. No compile with `--native` is to take more machine
instructions than it took there, whatever the back end learns to do:

    bin/rune-measure standing-gate tests/perf/gate/native.tsv --set native --engines native --runs 1 --budget 0 --moves all

which is the test `measurement/native-compile`, run where `perf` counts
instructions. The counts and the code are free to move.

### The Haskell base

The programs of the group `haskell` are the 26 of the nofib kept with rhc's
corpus, compiled as Haskell 98 at the level rhc has where none is named, `-O1`.
What a change to a suspension's life costs them -- a hole that waits, an update
that others may see -- goes with how many they make and force, which

    bin/rune-measure suspensions [TREE]

counts on the census VM (`make vm-census`, [census.md](census.md)): the
suspensions made, the forces and what share of them ran a suspension, beside the
instructions and objects of the run. On 2026-12-25, in the median of the 26, 61% of
the objects are suspensions; of 1000 bytecode instructions 49 make one and 121
force one, and 31% of all instructions make, force, enter, blacken or update
one.

### An operation's cost

    bin/rune-measure operations [TREE [TREE]]

says what one operation costs: a call, an assignment, a line written or read. Each
program of `tests/perf/operations/operations.tsv` runs on a small and on a large
argument, and the difference of the two runs is divided by the operations between
them, so that the start of a run and what it does once drop out. It gives bytecode
instructions, bytes and objects by `--count` and machine instructions by `perf`, on
each engine; with two trees, side by side. An operation has a limit in the table,
and the command fails where one costs more bytecode instructions, bytes or
objects than it may; the test `measurement/operations` holds this tree to them.

| Operation, 2026-12-30 | Bytecode | Interpreter | Tier 1 | Tier 2 | Native |
|---|---:|---:|---:|---:|---:|
| a call of the naive `fib` | 7.5 | 341 | 45 | 26 | 18 |
| `r := !r + 1` | 11 | 403 | 67 | 41 | 20 |
| `TextIO.output` of a line | 44 | 1,752 | 474 | 350 | 272 |
| `TextIO.output1` of a character | 37 | 1,312 | 380 | 285 | 220 |
| `print` of a line, which it writes at once | 74 | 3,431 | 1,036 | 819 | 718 |
| `TextIO.output` of a line to a file | 26.20 | 1,203 | 318 | 254 | 191 |
| `TextIO.output1` of a character to a file | 27.01 | 949 | 199 | 94 | 52 |
| `BinIO.output1` of a byte to a file | 27.01 | 949 | 199 | 94 | 52 |
| `TextIO.input1` of a file | 20.03 | 706 | 144 | 70 | 48 |
| `BinIO.input1` of a file | 24.03 | 849 | 163 | 80 | 50 |
| `TextIO.inputLine` of a line of 15 characters | 227 | 8,921 | 1,840 | 1,122 | 846 |
| `TextIO.inputAll`, of 4,000 characters | 117 | 7,208 | 3,899 | 3,792 | 2,371 |
| a read and a compare-and-swap (`Atomic`), `+ 1` | 17 | 684 | 97 | 73 | 38 |
| the same on an element of an array | 18 | 756 | 133 | 91 | 49 |
| `Atomic.fetchAdd` | 9 | 341 | 55 | 41 | 24 |
| `Atomic.exchange` | 8 | 317 | 50 | 35 | 18 |
| `r := !r + 1` in a lock, an exchange and a store | 20 | 871 | 120 | 81 | 45 |
| `Runtime.maskInterrupt`, set and put back | 16 | 441 | 86 | 64 | 48 |
| `Fiber.yield`, another fiber ready | 10 | 502 | 146 | 130 | 306 |
| a round trip over two waits (`Fiber`) | 28 | 2,071 | 967 | 957 | 1,295 |
| a round trip over two channels, each with a lock | 160 | 8,634 | 2,020 | 1,587 | 1,751 |
| the same over two mailboxes | 154 | 8,224 | 1,960 | 1,529 | 1,720 |
| a hop of a token round 100 fibers, over channels | 75 | 4,095 | 946 | 741 | 838 |
| an item through a buffer of 16 places | 192 | 8,986 | 1,443 | 847 | 679 |
| `r := !r + 1` in a mutex | 54 | 2,537 | 364 | 218 | 148 |
| a value of whichever of 2 channels has one | 141 | 7,159 | 1,748 | 1,381 | 1,362 |
| of whichever of 8 | 360 | 17,771 | 3,843 | 2,807 | 2,528 |
| a task forked and joined | 61 | 4,197 | 2,224 | 2,153 | 2,174 |
| one of 100 fibers made and waited for together | 44.4 | 2,863 | 1,724 | 1,641 | 1,515 |
| a round trip over two of `Channel` (`lib/concurrent`) | 245 | 12,734 | 2,726 | 2,036 | 2,060 |
| the same over two of `Mailbox` | 241 | 12,084 | 2,658 | 1,972 | 2,038 |
| a hop of a token round 100 fibers, a `Channel` between two | 113 | 5,928 | 1,260 | 938 | 977 |
| a value through a `Buffer` of 16, a fiber on each side | 90.1 | 4,080 | 682 | 406 | 399 |
| the same, four on each side | 97.8 | 4,531 | 791 | 495 | 497 |
| `Event.sync` of a choice of 2 channels | 238 | 11,481 | 2,285 | 1,609 | 1,472 |
| of a choice of 8 | 327 | 15,118 | 3,011 | 1,971 | 1,748 |
| `Task.fork` and `Task.join` | 65 | 4,931 | 2,304 | 2,220 | 2,241 |
| `Task.par` | 111 | 6,800 | 2,648 | 2,511 | 2,472 |
| `Promise.async` and `Promise.await` | 160 | 9,769 | 2,974 | 2,582 | 2,508 |
| `r := !r + 1` in `Mutex.lock` and `Mutex.unlock` | 35 | 1,425 | 217 | 134 | 88 |
| the same in `Mutex.protect` | 45 | 1,773 | 296 | 200 | 165 |
| a value through an `MVar` | 90 | 4,530 | 967 | 728 | 730 |
| a value through a place, a `Mutex` and two of `Condition` | 395 | 18,659 | 3,558 | 2,644 | 2,605 |
| `Scope.run` of four fibers | 764 | 45,316 | 12,637 | 11,070 | 9,876 |
| a message to an `Actor` and one back | 141 | 7,232 | 1,973 | 1,680 | 1,902 |
| `Stm.atomically` of two variables read and written | 276 | 13,663 | 2,191 | 1,362 | 992 |
| of one variable read | 76 | 4,319 | 593 | 409 | 296 |

The atomic operations are locked instructions, whose price in cycles their number
does not show; each figure is of its loop, as the assignment's is.

Until 2026-12-25 the streams were C's `FILE`s. With the buffer of a file's stream
in the heap and descriptors under it (docs/runtime.md, *The files*) a line written
to a file went from 45 bytecode instructions to 26 and from 445 machine
instructions of tier 2 to 252, a character from 36 to 27 and from 280 to 93; a
line printed kept its 9 and went from 246 to 136. No operation of the table became
dearer. Opening a file for output did: to open one, write a line and close it went
from 402 bytecode instructions to 424 and from 1,720 bytes to 5,912, since the
buffer of 4,096 bytes was allocated by C before, where `--count` does not see it.
Since 2026-12-31 `print` is `TextIO.print`, which writes its line at once: 74
instructions for 9, 819 for 137 at tier 2, and a call of the system's. A program
that prints much should use `TextIO.output` and flush once. The compile of a program
that prints takes some 355,000 bytecode instructions more for it, a fifth of hello's.

What the streams do for a program with several fibers (docs/runtime.md, *The
library's locks*) costs one without them a look at one word for each read of a
character: 2 bytecode instructions and 9 of the machine's at tier 2. Once a program
has spawned a fiber, a line printed takes 139, a line and a character written to the
standard output 330 and 267, as before; those written to a file, which take the
stream's lock, 676 and 445, and a character read 200 (2026-12-27).

Since 2026-12-31 what `TextIO.input1` leaves of a stream is a place in the piece
that was read, which the next one moves on, where each made a functional stream and
an option of its own, 33 bytes a character: a character read went from 34 bytecode
instructions to 20 and from 173 to 70 of the machine's at tier 2, and a line read
from 310 to 227 and from 2,951 to 1,122, since `inputLine` looks for the newline
where the piece lies and copies the line alone. A character written by `output1` to
a program's own writer, which took a vector of one, went from 572 to 284.

The first rows of fibers are of the forms that the programs of the benchmark suite have
between them (`examples/benchmarks/shared/fibers.sml`, `task-fibers.sml`). The rows
from `Channel` on are of the libraries of `lib/concurrent`, where every lock masks the
interrupt as well (`tests/perf/operations/concurrent.sml`). What the same
costs written in C in the runtime is on the pages of `concurrent/channel` and
`concurrent/task`. All of it is of one worker; on several a switch goes through C,
which takes some 310 instructions more. Native code calls C to switch on one worker
too, where the JIT does it in line, so that a yield and a wait cost it more, and what
is computed between them less.

A price in cycles or seconds is not among them: it takes a quiet machine and a
loop long enough to time.

### The ceiling

    bin/rune-measure ceiling [TREE] [--programs LABEL,...] [--copies 1,2,4,8,16]

says what several processors deliver for programs that share nothing: N copies of
one program of one thread, each a process, started together and each on a
processor of its own, a thread of every core first. The total is the sum over the
copies of one copy's best time alone over its time here, by user cycles, which
leave out what the system or a hypervisor gave to others, and by seconds. No
design that shares anything between its threads delivers more, so a figure
of scaling is divided by the total for the same program, number and
placement, never by N. The programs are named by their labels in
`tests/perf/gate/programs.tsv`; the collector is `throughput` with a nursery fixed at
1 MiB unless `--vm-options` says otherwise. Every copy's output is held to the
expected one, and each round is `QUIET` or `LOADED` (below).

### The rule of a quiet run

Instructions may be counted on a busy machine; cycles and seconds may not. A
timed run records how many threads were runnable beside it for ten seconds
before it and ten seconds after it (`tools/measure/quiet.sml`), and is `QUIET`
where both are at most 2 on average and `LOADED` otherwise. A figure in cycles
or seconds of more than one thread counts only when it is `QUIET`; a `LOADED`
one is an indication, and is written down as one.
