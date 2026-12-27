# Rune

**Rune** compiles five languages to one bytecode:

* **Standard ML '97**, as defined by
  [*The Definition of Standard ML (Revised)*](https://smlfamily.github.io/sml97-defn.pdf),
  with the [Standard ML Basis Library](https://smlfamily.github.io/Basis/);
* **Haskell 2010** and **Haskell 98**, as defined by
  [*Haskell 2010 Language Report*](https://www.haskell.org/onlinereport/haskell2010/) and
  [*Haskell 98 Language and Libraries: The Revised Report*](https://www.haskell.org/onlinereport/),
  with **rhc**;
* **ISO Prolog** (ISO/IEC 13211-1..4, with opt-in SWI-Prolog extensions), with **rprolog**;
* **Scheme** (R7RS-small, R6RS, R5RS, R4RS and IEEE Std 1178-1990, with opt-in SRFIs), with **rscheme**;
* **ANSI Common Lisp** (ANSI INCITS 226-1994 / CLHS, with opt-in modern extensions), with **rlisp**.

A sixth program, **rtt**, is to check proofs of Lean 4 and Rocq with kernels of its own and to compile
their programs; it is at its beginning ([rtt](docs/rtt.md)).

All five compilers are written in Standard ML. Rune builds unchanged with **MLton** and **Poly/ML**, and compiles itself; SML/NJ and MLKit no longer build it. The bytecode runs on a virtual
machine in C, which compiles the code that gets hot to machine code as the
program runs. Its generational garbage collector comes in two kinds, chosen
per run: a throughput collector, the default, and a low-pause collector that
marks incrementally and keeps pauses to a few milliseconds
([the runtime](docs/runtime.md#the-garbage-collector)).

## Building

```
make doctor   # what the machine lacks, and the command that installs it
make hosts    # once: the Rune release stage 0 starts from, under ~/.local/rune-hosts
make          # the compiler bin/rune and the VM bin/runevm
make repl     # the REPL, bin/rune-repl
make rhc      # the Haskell compiler, bin/rhc (Haskell 2010; 98 by --language=haskell98)
make rprolog  # the ISO Prolog compiler and REPL, bin/rprolog
make rscheme  # the Scheme compiler and REPL, bin/rscheme (R7RS-small; --language=r6rs|r5rs|r4rs|ieee)
make rlisp    # the ANSI Common Lisp compiler and REPL, bin/rlisp
make rtt      # the checker of Lean's and Rocq's proofs, bin/rtt (at its beginning)
make check    # the tests of a milestone, with no other host
make hosts HOSTS=all && make check-hosts   # the SML hosts, and the tests that compare with them
```

Prerequisites, every `make` target, Windows, installing and the distribution
archives are in the [build guide](docs/building.md).

## Hello world

Standard ML, compiled and run:

```
$ bin/rune examples/hello.sml -o hello.rbc
$ bin/runevm hello.rbc
Hello, world!
```

In the REPL, with editing, completion, history, commands such as `:type`,
`:doc` and `:search`, reload, and a debugger ([REPL manual](docs/repl.md)):

```
$ bin/rune-repl
- print "Hello, world!\n";
Hello, world!
val it = () : unit
```

Haskell 2010, rhc's default (`--language=haskell98` for Haskell 98), run on rhc's interpreter or compiled to the same
bytecode:

```
$ bin/rhc examples/hello.hs
Hello, world!
$ bin/rhc examples/hello.hs -o hello.rbc
$ bin/runevm hello.rbc
Hello, world!
```

ISO Prolog (strict ISO by default; `--extensions=swi` for SWI-Prolog extensions),
run on rprolog's interpreter (or its interactive REPL, `bin/rprolog`) or compiled
to the same bytecode:

```
$ bin/rprolog examples/hello.pl -g main
Hello, world!
true.
$ bin/rprolog examples/hello.pl -g main -o hello.rbc
$ bin/runevm hello.rbc
Hello, world!
true.
```

Scheme (R7RS-small by default; `--language=r6rs|r5rs|r4rs|ieee` for other
standards), run on rscheme's interpreter (or its interactive REPL, `bin/rscheme`)
or compiled to the same bytecode:

```
$ bin/rscheme examples/hello.scm
Hello, world!
$ bin/rscheme examples/hello.scm -o hello.rbc
$ bin/runevm hello.rbc
Hello, world!
```

ANSI Common Lisp (strict ANSI by default; `--extensions=modern` for AMOP, Gray
streams, package-local nicknames, extensible sequences and OS utilities), run on
rlisp's interpreter (or its interactive REPL, `bin/rlisp`) or compiled to the
same bytecode:

```
$ bin/rlisp examples/hello.lisp
Hello, world!
$ bin/rlisp examples/hello.lisp -o hello.rbc
$ bin/runevm hello.rbc
Hello, world!
```

## Repository layout

| Path | Contents |
|---|---|
| `src/` | the programs built on it: `rune`, the REPL, `rhc`, `rprolog`, `rscheme` and `rlisp`'s drivers (and the built-in REPLs of `rprolog`, `rscheme` and `rlisp`), `rtt`, `runedoc`, `runeffi`, the language server, the Jupyter kernel and the debug adapter; `src/isa/` describes the instruction sets and the primitives |
| `lib/` | the Basis Library (`lib/basis/`) and the other libraries, among them the language front ends (`lib/language/haskell/`, `prolog/`, `scheme/`, `lisp/`) and what rtt is made of (`cic/`, `lean/`, `rocq/`, `box/`) |
| `lib/compiler/` | the compiler as a library: front end, elaboration, the intermediate representations and their passes, the back ends, units and builds |
| `runtime/` | the VM in C: the shared runtime and its collector (`gc/`), the register VM and its JIT (`register/`), the stack VM (`stack/`), and what native programs link (`native/`) |
| `share/` | man pages, shell completions, and the language libraries: rhc's Haskell 2010 and Haskell 98 Reports' Prelude, libraries, runtime layer and `Foreign` C profiles (`share/rhc/`), rprolog's ISO and SWI libraries (`share/rprolog/`), rscheme's standard and SRFI libraries (`share/rscheme/`), and rlisp's ANSI and extension libraries (`share/rlisp/`) |
| `tests/` | the suites, run by `bin/rune-test`: `lang/` and `errors/` the language, `basis/` the Basis Library, `hs/` rhc (its third-party corpus under its own licences, `hs/corpus/README.md`), `pl/` rprolog, `scm/` rscheme, `cl/` rlisp, `perf/` benchmarks with budgets |
| `examples/` | small programs, and `benchmarks/`, the benchmark catalogue |
| `ffi/` | original C headers, target ABI profiles and binding policy for Runeffi |
| `editors/vscode/` | the VS Code extension of the language server |
| `corpus/` | large outside programs built with Rune: HOL4 and MLton |
| `tools/`, `scripts/` | generators, measurements and the build's scripts |
| `docs/` | the documentation; `docs/lib/` is generated from `lib/`, `docs/plans/` holds the roadmaps |
| `*.build`, `*.plan` | what each program is built from, and the host build lists generated from them |

## Documentation

**Using Rune**

* [The Standard ML that Rune accepts](docs/language.md), feature by feature
* [The libraries](docs/lib/README.md), and the [Basis Library](docs/lib/basis/README.md), a page per signature
* [Rune's Basis Library on the other SML systems](docs/basis-compat.md)
* [Unicode and wide text](docs/unicode.md)
* [The REPL manual](docs/repl.md)
* [Build files: programs and libraries in several files](docs/build.md)
* [Compiling in units, the cache and incremental builds](docs/units.md)
* [Error messages and colours](docs/diagnostics.md)
* [The runtime: what a running program can count on](docs/runtime.md)
* [Native executables with `rune --native`](docs/native.md)
* [Calling C: generating foreign bindings](docs/ffi/generation.md), and [installing Runeffi](docs/ffi/release.md)
* [Performance against the other SML systems](docs/performance.md)
* [rhc, the Haskell 2010 and Haskell 98 compiler](docs/rhc.md)
* [rprolog, the ISO Prolog compiler and REPL](docs/rprolog.md)
* [rscheme, the multi-standard Scheme compiler and REPL](docs/rscheme.md)
* [rlisp, the ANSI Common Lisp compiler and REPL](docs/rlisp.md)
* [rtt, which checks proofs of Lean and Rocq](docs/rtt.md)

**Editors and other front ends**

* [The language server](docs/language-server.md) and [its protocol](docs/lsp-protocol.md)
* [The debug adapter for editors](docs/dap.md)
* [The Jupyter kernel](docs/kernel.md)
* [The REPL engine's protocol](docs/repl-protocol.md)
* [Static analysis through the compiler library](docs/compiler-analysis.md)

**Working on Rune**

* [Building: prerequisites, every make target, installing](docs/building.md)
* [Testing: the suites, the runner and the oracles](docs/testing.md)
* [How the compiler is organised](docs/architecture.md)
* [The intermediate representations and the passes](docs/ir.md)
* [The bytecode, the instruction sets and the file format](docs/bytecode.md)
* [The register VM and its JIT](runtime/register/README.md)
* [The census VM: an instrumented build for heap studies](docs/census.md)
* [Writing doc comments](docs/doc-comments.md)
* [Checking a machine with envcheck](docs/envcheck.md)
* [Rules for contributors and coding agents](AGENTS.md)
* [Roadmaps and design plans](docs/plans)
