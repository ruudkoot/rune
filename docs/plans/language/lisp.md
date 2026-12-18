# Roadmap: `rlisp`, an ANSI Common Lisp Compiler (with Full CLOS + AMOP, Opt-In Modern Extensions, and Interactive Condition/Restart REPL) on Rune's Back End

**The owner decided this roadmap during the 2026-12-10 design review. `rlisp` is a fourth second-class language front end built in the style of `rhc`, `rprolog`, and `rscheme` (no integration with Rune's LSP or SML REPL), with its compiler library and runtime under `lib/language/lisp`, its CLI driver and interactive REPL/condition debugger under `src/rlisp`, and all Common Lisp standard/extension library code under `share/rlisp` (`D1`). By default (`--language=ansi`), `rlisp` enforces strict ANSI Common Lisp (ANSI INCITS 226-1994 / CLHS: all 26 chapters, 25 special operators, and 978 standardized symbols, including full Chapter 7 CLOS, `DEFSTRUCT`, Conditions & Restarts, `SETF`, extended `LOOP`, Pathnames, all 7 ANSI stream types, Waters XP Pretty Printer, and full `FORMAT`), while explicit `--ext=...` flags (and `--extensions=modern`) unlock five high-value modern CL ecosystem extensions with zero leakage in strict mode: full AMOP (`--ext=mop`, `closer-mop`-compatible introspection and intercession), Gray Streams (`--ext=gray-streams`), Package-Local Nicknames (`--ext=pln`), Extensible Sequences (`--ext=extensible-sequences`), and OS/Process helpers (`--ext=os`) (`D2`, `D8`, `D14`). Critically—and unlike `rscheme`'s CPS pipeline—`rlisp` compiles `ClCore` 100% direct-style to unchanged `Mid` (`lib/compiler/mid.build`), leveraging `Mid.Join` for local `BLOCK`/`TAGBODY`, `Mid.Handle`/`Mid.Raise` for escaping exits/`CATCH`/`UNWIND-PROTECT`, and Rune's native value stack for non-unwinding `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` (`D3`, `D4`). To avoid `rscheme` `E7`'s monolithic lowering RSS cliff across 978 symbols, `rlisp` precompiles both its split frozen SML runtime layers (`bin/rlisp.support.layer` always linked + `bin/rlisp.eval.layer` on demand) and its per-unit `.rbu` Lisp standard library layer (`bin/rlisp.stdlib.layer`) via `Link.unitCode` (`D7`, `D11`). Zero changes are made to `Mid`, `Low`, the bytecodes, the VM, or any existing `lib/` library (only a 1-line `friends` entry in `lib/compiler/library.build`).**

- **Naming (`rlisp`, `lib/language/lisp`, `src/rlisp`, `share/rlisp`, `tests/cl/`) (`D1`):** Corrects the draft's `rlist` typo and reserves `--language=ansi` as the sole initial dialect, leaving room for future `--language=` modes (e.g., CLtL1/CLtL2 or ISLISP) if ever desired.
- **100% Direct-Style `ClCore` → unchanged `Mid`—NO CPS overhead (`D3`, `D4`):** `rscheme` `E5` empirically proved that CPS on unchanged `Mid` costs **4.53x wall time** and **6.48x heap allocation** vs. direct style. Because ANSI Common Lisp has no `call/cc` and no universal TCO mandate, `rlisp` lowers `ClCore` 100% direct-style to unchanged `Mid`: local `BLOCK`/`RETURN-FROM` and `TAGBODY`/`GO` compile to `Mid.Join`/`Mid.Jump` (or a small local CFG state loop), escaping lexical exits/`CATCH`/`THROW`/`UNWIND-PROTECT` lower directly onto `Mid.Handle`/`Mid.Raise` with dynamic-stack unwinding, and `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` run directly on Rune's native value stack—so every `defun`, `flet`, `labels`, `funcall`, `apply`, generic function, `LOOP`, and numeric loop runs at native Tier 2 JIT speed.
- **Per-unit `.rbu` precompiled Lisp stdlib (`bin/rlisp.stdlib.layer`) solving `rscheme` `E7`'s RSS cliff (`D7`, `D11`):** `rscheme` `E7` showed monolithic lowering of R6RS libraries peaking at 858–957 MiB RSS. With 978 ANSI CL symbols (CLOS + AMOP, `LOOP`, `FORMAT`, XP pretty printer, Conditions, Pathnames, Sequences), `rlisp` precompiles both its frozen SML runtime (`bin/rlisp.support.layer` + on-demand `bin/rlisp.eval.layer` for `EVAL`/`LOAD`/`COMPILE`/`COMPILE-FILE`) **and** every `share/rlisp/*.lisp` stdlib module into individual `.rbu` units in `bin/rlisp.stdlib.layer` linked via `Link.unitCode`, so compiling user `.lisp` files lowers *only* user code into `Mid` (< 300 MiB RSS!).
- **Metaobject-first CLOS + Full AMOP (`D8`):** Rather than retrofitting AMOP onto a hardcoded CLOS, Chapter 7 CLOS (`M17`–`M18`) is architected metaobject-first from Day 1 (Closette/PCL/SICL style: `standard-class`, `funcallable-standard-class`, `built-in-class`, `structure-class`, `standard-generic-function`, `standard-method`, direct/effective slot definitions, `eql-specializer`, fast-path bypass when standard metaclasses are unsubclassed), exposing full AMOP introspection and intercession (`RLISP-MOP` / `closer-mop`-compatible) cleanly behind `--ext=mop` (`M19`).
- **Two distinct IEEE float types (`D9`) + full numeric tower over existing `lib/`:** Matches SBCL's exact float lattice: `SHORT-FLOAT = SINGLE-FLOAT` (IEEE-754 binary32 via existing `lib/binary` `BinaryFloat`) and `DOUBLE-FLOAT = LONG-FLOAT` (Rune's native binary64 `real`), alongside 63-bit immediate fixnums, GMP `IntInf` bignums, `lib/rational` (`Rational.rationalizeExact`), and `lib/math` `Complex` with CLHS §12.1.5.3 branch cuts.
- **Zero new `lib/` or VM upgrades required (`D18`):** Reuses Rune's existing `lib/unicode` (`CodePoint` + `CaseFold` + `Normalize` + `Utf8`), `lib/rational`, `lib/math`, `lib/binary` (`BinaryFloat`), `lib/collections` (`OrdMap`, `HashTable`, `InternTable`, `DynArray`, `CharBuf`, `Graph` topological sort for CLOS CPL), `lib/bdd` (boolean type normalization in Baker's `SUBTYPEP`!), `lib/random`, `lib/terminal`, and `lib/pretty` untouched.
- **Strict ANSI default + 5 opt-in modern CL extensions (`D2`, `D14`):** Zero leakage in default `--language=ansi`. Opt-in `--ext=mop`, `--ext=gray-streams`, `--ext=pln`, `--ext=extensible-sequences`, and `--ext=os` (umbrella `--extensions=modern`). `bordeaux-threads` and `trivial-garbage` weak references are explicitly deferred until Rune's concurrent-runtime and GC weak-pointer roadmaps land.
- **Interactive REPL & Restart-Driven Condition Debugger (`D13`, `D15`):** Built into `src/rlisp/repl/` over live `ClInterp` + `lib/terminal`: standard CL REPL variables (`*`, `**`, `***`, `+`, `++`, `+++`, `/`, `//`, `///`, `-`), active-package prompts (`CL-USER> `, `[1] Debug> `), non-colliding `,commands` (SLIME/Sly convention, never colliding with CL `:keywords`), numbered active restarts (`0: [ABORT]`, `1: [CONTINUE]`, ...), frame/local inspection, eval-in-frame, `trace`/`untrace`, `step`, and `Ctrl-C` break menu.
- **Differential oracles & `ansi-test` (`D16`, `D17`):** Required installed oracles **SBCL 2.2.9** and **GNU CLISP 2.49.93** (`-ansi`), plus optional **ECL** (`ecl`) gated via `Test.requires`; `bin/rune-external clconf` runs **Paul Dietz's `ansi-test`** (~21,700 tests, cleanly skipped via `Test.requires` when `--dir` is absent) and the **Gabriel Common Lisp benchmarks**.

This roadmap plans eleven tracks across nine hard gates (`G0`–`G8`):

- **T — Tests, Conformance & Oracles:** 26-chapter / 978-symbol clause table (`tests/cl/conformance.tsv`), `ClInterp` vs. VM/JIT/AOT equivalence, differential runners against `sbcl`, `clisp`, and optional `ecl`, plus `bin/rune-external clconf` (`ansi-test` + Gabriel benchmarks).
- **F — Packages, Reader & Printer (`lib/language/lisp/{pkg,syntax}`):** Symbols (`NIL` duality, Lisp-2 slots), full CL Packages, programmable Readtables, full reader (`#S`, `#A`, `#P`, `#C`, `#=`, `##`, `#.`, `#+`/`#-`), and base printer.
- **M — Macroexpander & Evaluation (`lib/language/lisp/expand`):** `defmacro`, `macrolet`, `symbol-macrolet`, `eval-when`, `define-compiler-macro`, all 10 CLHS §3.4 lambda-list kinds, declarations (`special`, `inline`, `ftype`, `ignore`, `optimize`).
- **B — Direct-Style Core IR, Optimizer & `Mid` Back End (`lib/language/lisp/{core,lower}`, `src/rlisp`):** `ClCore`, `ClCoreText`, `ClCoreLint`, direct-style `ClInterp` oracle, `ClOpt` (local `BLOCK`/`TAGBODY` → `Mid.Join`, MV fusion, known calls), 100% direct-style `ClToMid`, split frozen SML support layers (`bin/rlisp.support.layer`, `bin/rlisp.eval.layer`), per-unit `.rbu` `bin/rlisp.stdlib.layer`, and CLI driver.
- **R — Core Runtime (`lib/language/lisp/runtime`):** `ClVal`, 2-format IEEE float + exact numeric tower, shallow dynamic `SPECIAL` binding stack, multi-value side-buffer protocol, multi-dimensional/adjustable/displaced/fill-pointer arrays & bit-vectors, GC-safe hash tables, streams, pathnames, conditions/restarts runtime.
- **L — ANSI Standard Libraries (`share/rlisp/ansi/`):** Control & `SETF` (Ch 5), Baker/BDD `SUBTYPEP` type engine (Ch 4), extended `LOOP` (Ch 6), Numbers/Chars/Strings/Conses/Sequences (Ch 12–18), `DEFSTRUCT` (Ch 8), Pathnames & Streams (Ch 19–21), Waters XP Pretty Printer & full `FORMAT` (Ch 22), Compilation & Environment (Ch 24–25).
- **O — Metaobject-First CLOS, AMOP & Conditions (`share/rlisp/{ansi/clos,ext/mop}`):** ANSI Ch 7 CLOS (`M17`–`M18`), full AMOP introspection & intercession (`M19`), and Ch 9 Condition hierarchy & interactive Restarts (`M20`).
- **S — Separate Compilation, `.rlf` FASL & Snapshots:** Portable `.rlf` FASL (`COMPILE-FILE`/`LOAD`), per-unit `.rbu` `bin/rlisp.stdlib.layer`, `UnitStore` `ClIface`/`ClStore`, `bin/rlisp.layer` snapshot, `--whole` byte-identity & < 300 MiB RSS bound.
- **E — Opt-In Modern Extensions (`share/rlisp/ext/`):** `--ext=mop`, `--ext=gray-streams`, `--ext=pln`, `--ext=extensible-sequences`, `--ext=os` (`--extensions=modern`).
- **I — Interactive REPL & Restart-Driven Condition Debugger (`src/rlisp/repl/`):** Live `ClInterp` + `lib/terminal`, standard CL REPL variables, package prompts, `,commands`, numbered restart debugger, frame/local inspection, `trace`/`step`, `Ctrl-C`, `Emulator`/PTY suites.
- **P — Experiments, Benchmarks & Retirement:** Experiments `E1`–`E7`, Gabriel Lisp benchmarks vs. SBCL & CLISP, `ir-and-optimization.md` CL wishlist, `docs/rlisp.md`, `make dist`/`make install`, final `make check`.

What this roadmap rests on:

- **The codebase:** Direct audit of `lib/compiler/mid.build`, `lib/compiler/library.build`, `lib/compiler/core/mid.sml`, `src/isa/prims.sml`, `lib/unicode/`, `lib/rational/`, `lib/math/`, `lib/binary/binary_float_sig.sml`, `lib/collections/`, `lib/bdd/`, `lib/random/`, `lib/terminal/`, `lib/pretty/`, `rscheme.build`, `lib/language/scheme/library.build`, `docs/architecture.md`, `docs/plans/language/{scheme,prolog,prolog-repl}.md`, and `docs/plans/performance/ir-and-optimization.md`.
- **Empirical lessons from `rscheme` (2026-12-10):** `rscheme` `E5` (direct-style 4.53x faster and 6.48x less allocation than CPS on `Mid`) and `rscheme` `E7` (monolithic R6RS lowering peaking at 858–957 MiB RSS, motivating per-unit `.rbu` stdlib precompilation).
- **Live oracle verification (2026-12-10):** Probed installed **SBCL 2.2.9** (`SINGLE-FLOAT` / `DOUBLE-FLOAT`, native x86-64 compiler) and **GNU CLISP 2.49.93** (`-ansi`, `SHORT-FLOAT` / `DOUBLE-FLOAT`, bytecode VM).
- **The specifications:** ANSI INCITS 226-1994 (Common Lisp HyperSpec / CLHS, 26 chapters, 978 symbols), Kiczales, des Rivières & Bobrow (1991, *The Art of the Metaobject Protocol* Ch 5–6 / `closer-mop`), Gray (1988, *Stream Definition by User Programs*), Rhodes (2007, *User-Extensible Sequences in Common Lisp*), and Package-Local Nicknames specification (SBCL/ECL/CCL/ABCL).
- **The literature:** Steele (1990, *CLtL2*), Gabriel (1985, *Performance and Evaluation of Lisp Systems*), Waters (1990, *XP: A Common Lisp Pretty Printing System*), Kiczales & Rodriguez (1990, *Efficient Method Dispatch in PCL*), Baker (1992, *A Decision Procedure for Common Lisp's SUBTYPEP Predicate*), Queinnec (1996, *Lisp in Small Pieces*), Pitman (2001, *Condition Handling in the Lisp Language Family*), Strandh (2014–2024, *SICL / Cleavir* metaobject & compiler architecture), and Dietz (2002–present, *GCL/SBCL `ansi-test`*).

---

## Status

| Milestone | Track | Size | Depends on | Gate | Status |
|---|---|---|---|---|---|
| M0. Design review & full roadmap (`docs/plans/language/lisp.md`) | — | M | — | G0 | **done 2026-12-10** |
| M1. Conformance scaffold (`tests/cl/conformance.tsv`, 26 chapters / 978 symbols + extensions), `deviations.tsv`, `readings.md` & oracle harness (`sbcl`, `clisp`, optional `ecl`) | T | M | M0 | G1 | **done 2026-12-10** |
| M2. Direct-style `Mid` microbenchmark experiments `E1`–`E4` (settling `D19`–`D22`: local `BLOCK`/`TAGBODY`, `ClVal` layout, MV return protocol, `SPECIAL` cells & CLOS dispatch cache) | P | M | M0 | G1 | **done 2026-12-10** |
| M3. Symbols (`NIL` duality, Lisp-2 value/function/plist/package slots) & full ANSI Packages (`CL`, `CL-USER`, `KEYWORD`, `DEFPACKAGE`, conflicts/restarts) (`pkg.build`) | F | L | M0 | — | **done 2026-12-10** |
| M4. Programmable Reader, Readtables (`#S`, `#A`, `#P`, `#C`, `#=`, `##`, `#.`, `#+`/`#-`, readtable-case) & base Printer (`syntax.build`) | F | L | M3 | — | **done 2026-12-10** |
| M5. Common Lisp Macroexpander (`defmacro`, `macrolet`, `symbol-macrolet`, `eval-when`, `define-compiler-macro`, all 10 lambda-list kinds, declarations) (`expand.build`) | M | L | M4, M6 | — | **done 2026-12-10** |
| M6. Direct-style `ClCore` IR (25 special forms → ~14 core nodes), `ClCoreText`, `ClCoreLint` & direct-style `ClInterp` reference oracle (`core.build`) | B | L | M0 | — | **done 2026-12-10** |
| M7. Core Runtime (`ClVal`, 2-format IEEE float + exact numeric tower, shallow `SPECIAL` stack, MV buffer, arrays/bit-vectors, hash tables, conditions/restarts runtime) & `bin/rlisp.support.layer` + ABI test | R, B | L | M2, M3, M6 | — | **done 2026-12-10** |
| M8. `ClOpt` & 100% Direct-Style `ClToMid` (local `BLOCK`/`TAGBODY` → `Mid.Join`, escaping exits/`CATCH`/`UNWIND-PROTECT` → `Mid.Handle`/`Mid.Raise`, MV fusion) + per-unit `.rbu` lowering pipeline | B | L | M2, M6, M7 | G2 | **done 2026-12-10** |
| M9. `rlisp` CLI driver (`src/rlisp`, `rlisp.build`, `rlisp.plan` in `RUNE_ONLY_PLANS`, 1-line `friends` edit in `lib/compiler/library.build`, `Makefile` & `bin/rlisp`) | B | M | M3–M8 | G2 | **done 2026-12-10** |
| M10. On-demand eval/compile layer (`bin/rlisp.eval.layer`: reader + packages + expander + `ClCore` + `ClInterp` + `.rlf` FASL) for runtime `EVAL`/`LOAD`/`COMPILE`/`COMPILE-FILE` | B, R | M | M5, M7, M9 | G2 | **done 2026-12-10** |
| M11. Ch 5 Data & Control Flow: generalized `SETF` places (`defsetf`, `define-setf-expander`, `define-modify-macro`, `shiftf`, `rotatef`, `psetf`, `(defun (setf f) ...)`), `destructuring-bind`, control macros | L | L | M9 | — | **done 2026-12-10** |
| M12. Ch 4 Full Type Specifier Engine (`typep`, Baker/BDD-backed `subtypep`, `type-of`, `coerce`, `deftype`, compound/values/function/array/numeric types) | L, R | L | M7, M11 | — | **done 2026-12-10** |
| M13. Ch 6 Full Extended `LOOP` Macro (all `for`/`as` drivers, destructuring, `of-type`, accumulations, `into`, conditionals, `initially`/`finally`/`named`) | L | L | M11, M12 | — | **done 2026-12-10** |
| M14. Ch 12–14 & 16 Numbers (2-format IEEE floats, exact ratios, complex branch cuts, `ldb`/`dpb`/`boole`, 2-value division, `random`), Unicode Chars & Strings (`lib/unicode`), Conses & Sets | L, R | L | M11, M12 | — | **done 2026-12-10** |
| M15. Ch 15, 17 & 18 Multi-dimensional/Adjustable/Displaced/Fill-Pointer Arrays, packed Bit-Vectors, Generic Sequences (all keyword options), GC-safe `eq`/`eql`/`equal`/`equalp` Hash Tables | L, R | L | M12, M14 | G3 | **done 2026-12-10** |
| M16. Ch 8 `DEFSTRUCT` (`:include`, BOA constructors, `:type list/vector`, `:initial-offset`, `:named`, `:print-function`/`:print-object`, `#S(...)`, CLOS class integration) | L, O | M | M11, M12, M15 | — | **done 2026-12-10** |
| M17. Ch 7 CLOS Part 1 (Metaobject-first bootstrap): `defclass`, multiple inheritance, CL topological CPL (`lib/collections` `Graph`), slot allocation (`:instance`/`:class`), `make-instance`, `initialize-instance`/`shared-initialize`, `with-slots`/`with-accessors`, `funcallable-standard-object` | O | L | M12, M16 | — | **done 2026-12-11** |
| M18. Ch 7 CLOS Part 2: `defgeneric`, `defmethod`, multi-method dispatch + polymorphic inline cache, `eql` specializers, standard & user `define-method-combination` (short & long), `:before`/`:after`/`:around`/`call-next-method`/`next-method-p`, `change-class`, `update-instance-for-redefined-class`/`different-class`, `make-instances-obsolete` | O | L | M17 | — | **done 2026-12-11** |
| M19. Full AMOP (`--ext=mop`, `RLISP-MOP` / `closer-mop` parity): introspection (`class-*`, `slot-definition-*`, `generic-function-*`, `method-*`, `specializer-*`) & intercession (`validate-superclass`, `finalize-inheritance`, `compute-slots`, `slot-value-using-class`, `compute-discriminating-function`, `compute-applicable-methods-using-classes`, `compute-effective-method`, `make-method-lambda`, `ensure-class`/`generic-function-using-class`, dependent protocol) | O, E | L | M18 | — | **done 2026-12-11** |
| M20. Ch 9 Full Conditions & Interactive Restarts: all ~50 standard condition classes, `define-condition`, `signal`/`error`/`cerror`/`warn`, `handler-bind`/`case`, `restart-bind`/`case`, `with-condition-restarts`, `compute-restarts`/`find-restart`/`invoke-restart`, `assert`/`check-type`/`ecase`/`ccase`/`etypecase`/`ctypecase`, `invoke-debugger`/`*debugger-hook*` | O, L | L | M17, M18 | G4 | **done 2026-12-11** |
| M21. Ch 19 & 20 Pathnames, Logical Pathnames (`logical-pathname-translations`, `translate-logical-pathname`, wildcard matching) & Filesystem ops (`open`, `probe-file`, `truename`, `directory`, `ensure-directories-exist`, `rename-file`, `delete-file`, `file-write-date`) | L, R | L | M15, M20 | — | **done 2026-12-11** |
| M22. Ch 21 All 7 ANSI Stream Classes (file char/binary, string, synonym, broadcast, concatenated, two-way, echo) + `with-open-file`/`with-open-stream`/`with-input-from-string`/`with-output-to-string` | L, R | L | M17, M20, M21 | — | **done 2026-12-11** |
| M23. Ch 22.1–22.2 Printer Control Variables (`*print-circle*`, `*print-level*`, `*print-length*`, `*print-readably*`, etc.), `print-object`, `print-unreadable-object` & full Waters XP Pretty Printer (`pprint-logical-block`, `pprint-newline`/`indent`/`tab`, `*print-pprint-dispatch*`) | L | L | M18, M22 | — | **done 2026-12-11** |
| M24. Ch 22.3 Full ANSI `FORMAT` (all ~30 directives, `:`/`@` modifiers, `v`/`#` params, `~R`, `~F`/`~E`/`~G`/`~$`, `~{`, `~[`, `~<...~>` justification & logical blocks, `~/fn/`, `~?`, `~^`, `formatter` macro) | L | L | M14, M23 | G5 | **done 2026-12-11** |
| M25. Ch 24 & 25 System Construction & Environment (`compile-file` `.rlf`, `load-time-value`, `*compile-file-pathname*`, `describe`/`describe-object`, `documentation`, `disassemble`, `dribble`, `room`, `ed`, universal/decoded/internal time, `sleep`, `*features*`) | L | M | M10, M18, M21, M24 | — | **done 2026-12-11** |
| M26. Per-unit `.rbu` `bin/rlisp.stdlib.layer`, `UnitStore` separate compilation (`ClIface`/`ClStore`), `bin/rlisp.layer` snapshot, `--whole` byte-identity & < 300 MiB compile RSS verification | S | L | M8, M25 | — | **done 2026-12-15** |
| M27. Opt-in Modern CL Extensions (`share/rlisp/ext/`, zero strict-mode leakage): `--ext=gray-streams` (`RLISP-GRAY`), `--ext=pln` (Package-Local Nicknames), `--ext=extensible-sequences` (Rhodes protocol), `--ext=os` (`RLISP-EXT`), plus `--extensions=modern` umbrella (combining with `M19` `--ext=mop`) | E | L | M19, M22, M26 | — | **done 2026-12-11** |
| M28. Full 26-chapter / 978-symbol ANSI Conformance Sweep (`tests/cl/conformance.tsv`, differential suites vs. `sbcl 2.2.9`, `clisp 2.49.93`, optional `ecl`, and Paul Dietz `ansi-test` verification) | T | L | M1, M25–M27 | G6 | **done 2026-12-15** |
| M29. Interactive REPL Shell (`src/rlisp/repl/`: live `ClInterp`, `lib/terminal`, `*`/`**`/`***`/`+`/`/` vars, active-package prompt & Tab completion, highlighting, `,commands`, XDG init/history) | I | L | M9, M23, M25 | — | **done 2026-12-11** |
| M30. Interactive Restart-Driven Condition Debugger (numbered restart selection, stack frame & lexical/special local inspection, eval-in-frame, `trace`/`untrace`, `step`, `Ctrl-C` break menu) | I | L | M20, M29 | — | **done 2026-12-11** |
| M31. REPL & Condition Debugger Test Suites (headless `Emulator`, scripted transcript & PTY tests in `tests/cl/repl/`, incl. interactive restart invocation, `Ctrl-C`, `trace`, `step`) | I, T | M | M29, M30 | G7 | **done 2026-12-15** |
| M32. Experiments `E5`–`E7`, Gabriel Common Lisp Benchmarks vs. SBCL 2.2.9 & CLISP 2.49.93, and Common Lisp `ir-and-optimization.md` wishlist update | P | M | M26, M28 | — | **done 2026-12-15** |
| M33. External runner `bin/rune-external clconf` (`ansi-test` + Gabriel), `docs/rlisp.md`, `docs/{architecture,testing,units,lib/README}.md`, `AGENTS.md`, `make install`/`make dist` wiring & final `make check` / `make test-rlisp` gate | P, T | M | M28, M31, M32 | G8 | **done 2026-12-16** |

**Parallelism in the DAG:**

- From day one (after `M0`), four streams have zero mutual dependencies: `M1` (conformance/oracle scaffold), `M2` (`E1`–`E4` direct-style experiments), `M3` (symbols & packages), and `M6` (`ClCore` + `ClInterp`).
- Once `G2` (`M9`–`M10`) lands, Core Language tracks (`M11` `SETF`, `M12` `SUBTYPEP`, `M13` `LOOP`, `M14` numbers/chars/strings/conses, `M15` arrays/sequences/hashtables) proceed rapidly in sequence/parallel.
- Once `M18` (CLOS Part 2) lands, **AMOP (`M19`)**, **Conditions & Restarts (`M20`)**, **Pathnames/Streams/XP/`FORMAT` (`M21`–`M24`)**, and **REPL shell (`M29` after `M23`/`M25`)** fan out cleanly across independent tracks.

---

## The request, critical objections, and owner decisions

### The owner's draft brief (verbatim)

> - this is a draft roadmap to add a list frontend (rlist) to rune in the style of rscheme
>   - read critically and object where you disagree
> - we only support one language dialect initially:
>   - ansi common lisp (--language=ansi)
> - otherwise the same as the schem roadmap (repl, differential testing against other implementations, etc.)

### Critical objections raised and resolved during review (2026-12-10)

1. **Naming typo (`rlist` → `rlisp`):** Line 1 said `list frontend (rlist)` and line 3 said `schem`. **Resolution:** Name the compiler **`rlisp`** (`lib/language/lisp`, `src/rlisp`, `share/rlisp`, `rlisp.build`, `rlisp.plan`, `tests/cl/`) (`D1`).
2. **Do NOT copy `rscheme`'s CPS pipeline—compile ANSI CL 100% Direct-Style to `Mid`:** `rscheme` needed CPS solely for Scheme's mandatory multi-shot `call/cc` and universal TCO, and `rscheme` `E5` empirically measured CPS at **4.53x slower** wall time and **6.48x more heap bytes** than direct-style `Mid`. ANSI CL has **no `call/cc`** and no universal TCO mandate; its control forms are single-shot lexical exits (`BLOCK`/`RETURN-FROM`, `TAGBODY`/`GO`), dynamic exits (`CATCH`/`THROW`), `UNWIND-PROTECT`, dynamic `SPECIAL` bindings, and **non-unwinding** `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL`. **Resolution:** Compile `ClCore` **100% direct-style to unchanged `Mid`**, lowering local `BLOCK`/`TAGBODY` to `Mid.Join`/`Mid.Jump`, escaping exits/`CATCH`/`UNWIND-PROTECT` to `Mid.Handle`/`Mid.Raise`, and `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` directly onto Rune's native value stack (`D3`, `D4`).
3. **Avoid `rscheme` `E7`'s monolithic lowering RSS cliff across 978 CL symbols:** `rscheme` `E7` peaked at **858–957 MiB RSS** and **16–31 s** when monolithically lowering R6RS libraries into one `Mid` program. Re-lowering 978 ANSI CL symbols (CLOS + AMOP, `LOOP`, `FORMAT`, XP pretty printer, Conditions, Pathnames, Sequences) on every user compile would exceed 1–2 GB RSS. **Resolution:** Precompile every `share/rlisp/` standard library unit into individual `.rbu` units in **`bin/rlisp.stdlib.layer`** (alongside `bin/rlisp.support.layer` and on-demand `bin/rlisp.eval.layer`), linked via `Link.unitCode`, so compiling user `.lisp` files lowers *only* user code into `Mid` (`D7`, `D11`).
4. **Honest extension boundaries under unchanged VM/GC:** Including full AMOP, Gray Streams, Package-Local Nicknames, Extensible Sequences, and OS helpers requires zero VM/GC changes and fits cleanly behind `--ext=...`. By contrast, `bordeaux-threads` requires multithreading (Rune's VM is currently single-threaded) and `trivial-garbage` weak hash-tables/finalizers require weak GC references. **Resolution:** Ship the 5 VM-clean modern CL extensions behind `--ext=...` (`--extensions=modern`), keep `--language=ansi` strictly clean by default, and explicitly defer threads and weak references until Rune's concurrent-runtime / GC roadmaps land (`D2`, `D8`, `D14`).

### Owner decisions recorded on 2026-12-10

- **`D1` (Naming & layout):** `rlisp`, `lib/language/lisp`, `src/rlisp`, `share/rlisp`, `rlisp.build`, `rlisp.plan`, `tests/cl/`.
- **`D2`, `D14` (Standard & opt-in extensions):** Strict ANSI INCITS 226-1994 default (`--language=ansi`, zero leakage), plus opt-in modern extensions behind `--ext=...` / `--extensions=modern`: `--ext=mop`, `--ext=gray-streams`, `--ext=pln`, `--ext=extensible-sequences`, `--ext=os`.
- **`D8` (CLOS + AMOP):** Metaobject-first ANSI Chapter 7 CLOS **plus** full AMOP introspection and intercession (`RLISP-MOP` / `closer-mop`-compatible) in this roadmap.
- **`D9` (Float formats):** **2 distinct IEEE float types** matching SBCL: `SHORT-FLOAT = SINGLE-FLOAT` (IEEE-754 binary32 via `lib/binary` `BinaryFloat`) and `DOUBLE-FLOAT = LONG-FLOAT` (Rune's native binary64 `real`).
- **`D16`, `D17` (Oracles & `ansi-test`):** Required installed **SBCL 2.2.9** & **GNU CLISP 2.49.93** (`-ansi`), plus optional **ECL** (`ecl`) gated via `Test.requires`; `bin/rune-external clconf` running **Paul Dietz's `ansi-test`** (~21,700 tests, cleanly skipped via `Test.requires` when `--dir` is absent) and the **Gabriel Common Lisp benchmarks**.

---

## Where we are

Rune already provides **every single compiler, VM, and library foundation** `rlisp` needs—requiring **zero changes** to `Mid`, `Low`, the bytecodes, the VM, or any existing `lib/` library:

- **Front-end-free `Mid` layer (`lib/compiler/mid.build`):** Proven across `rhc`, `rprolog`, and `rscheme`. Exposes `Types`, `Ty`, `Mid` (including `Mid.Handle`, `Mid.Raise`, `Mid.Join`, `Mid.Jump`, `Mid.Case`), `MidLint`, `MidText`, `MidPipeline`, `Lower`, `Regs`, `Stack`, `Emit`, `Link` (`Link.unitCode` / `Link.link`), `UnitFile`, and `UnitStore`. Only a 1-line `friends` entry (`../../rlisp.build` and `../../tests/cl/abi/support_abi.build`) in `lib/compiler/library.build` is needed.
- **Proven multi-layer runtime & packaging blueprint (`rscheme` & `rprolog`):**
  - `RUNE_ONLY_PLANS` in `Makefile` (`rhc.plan rprolog.plan rscheme.plan`) excludes Rune-only front ends from other SML host builds.
  - `bin/rscheme.support.layer` + delta-filtered on-demand `bin/rscheme.eval.layer` (`Makefile`, `ScmSupportAbi`) establish the exact `Link.unitCode` ABI bridge.
  - `rscheme` `E7` also provides the exact engineering lesson motivating **`bin/rlisp.stdlib.layer`** (per-unit `.rbu` precompilation of `share/rlisp/*.lisp`).
- **Verified existing `lib/` libraries (all ready with zero modifications):**
  - **`lib/unicode`:** Unicode 18.0.0 `CodePoint` (30 general categories, simple case mappings), `CaseFold` (`CaseFolding.txt` C+S+F + `SpecialCasing.txt` + `Final_Sigma`), `Normalize`, `Utf8`, `DisplayWidth`.
  - **`lib/rational`:** Arbitrary-precision canonical `IntInf` rationals + exact `Rational.rationalizeExact` + `fromRealExact` + `toReal`.
  - **`lib/binary`:** Pure-SML round-to-nearest-even IEEE-754 **binary32** & **binary64** (`BinaryFloat.encodeF32`/`getF32` for exact `SINGLE-FLOAT` rounding and binary stream I/O!).
  - **`lib/math`:** Overflow-safe rectangular `Complex` + principal `exp`/`ln`/`sqrt`/`pow`/`sin`/`cos`/`tan`/`asin`/`acos`/`atan`/`sinh`/`cosh`/`tanh` (plus `asinh`/`acosh`/`atanh` derived cleanly per CLHS §12.1.5.3 branch cuts).
  - **`lib/collections`:** `OrdMap`, `OrdSet`, `HashTable`, `InternTable`, `DynArray`, `CharBuf`, `Queue`, `ListSort`/`ArraySort`/`VectorSort`, `BinarySearch`, and iterative `Graph` (Tarjan SCC & Kahn topological sort—directly powering CLOS Class Precedence List computation!).
  - **`lib/bdd`:** Canonical ROBDD manager—directly reusable to normalize complex boolean combinations (`AND`/`OR`/`NOT`) inside Baker's `SUBTYPEP` decision procedure!
  - **`lib/random`**, **`lib/terminal`** (`LineEdit` with `readKey`, `TerminalSession`, `History`, `Emulator`), **`lib/pretty`**, and **`lib/compiler/util/color.sml`**.
- **Verified VM primitives (`src/isa/prims.sml`):**
  - 63-bit immediate `int` (`MOST-POSITIVE-FIXNUM = 2^62 - 1`, `MOST-NEGATIVE-FIXNUM = -2^62` across all VMs!), GMP-accelerated `IntInf` (arithmetic + bitwise `intinf_binary` + `intinf_shift` + `intinf_power` + `intinf_decimal`), IEEE-754 binary64 `real` (`real_shortest`, `real_frexp_*`, `real_ldexp`, `real_sign_bit`, `real_copy_sign`, `real_to_bits`/`from_bits`), packed `bytes_*` (for `(UNSIGNED-BYTE 8)` and packed `BIT-VECTOR` arrays), packed `reals_*` (for `DOUBLE-FLOAT` specialized arrays), `array_*`, `ref_*`, `ptr_eq`, `file_*`, `os_*`, `proc_*`, `time_now`, `rt_clock_ns`, `rt_random_bytes`, `rt_interrupt_catch/mask`.
- **Installed differential oracles (verified 2026-12-10):**
  - **SBCL 2.2.9** (`/usr/bin/sbcl --noinform --non-interactive`): strict ANSI native compiler with `SINGLE-FLOAT` + `DOUBLE-FLOAT` float hierarchy, full CLOS + `SB-MOP`, Gray streams, package-local nicknames, extensible sequences.
  - **GNU CLISP 2.49.93** (`/usr/bin/clisp -ansi -q -norc`): independent strict ANSI bytecode VM catching SBCL-specific idioms.
  - **Optional (`Test.requires`):** **ECL** (`ecl`) as a third independent C-compiled ANSI CL oracle, and **Paul Dietz's `ansi-test`** directory for `bin/rune-external clconf --dir DIR`.

---

## What the standards and specifications say

### 1. ANSI INCITS 226-1994 (CLHS) — All 26 Chapters, 25 Special Operators, 978 Standardized Symbols

Every normative section and all **978 exported symbols** of package `COMMON-LISP` become tracked rows in `tests/cl/conformance.tsv`:

- **The 25 Special Operators (CLHS §3.1.2.1.2.1):**
  `block`, `catch`, `eval-when`, `flet`, `function`, `go`, `if`, `labels`, `let`, `let*`, `load-time-value`, `locally`, `macrolet`, `multiple-value-call`, `multiple-value-prog1`, `progn`, `progv`, `quote`, `return-from`, `setq`, `symbol-macrolet`, `tagbody`, `the`, `throw`, `unwind-protect`.
- **Chapter-by-chapter conformance coverage:**
  - **Ch 2 & 23 — Syntax & Reader:** Programmable readtables (`copy-readtable`, `make-dispatch-macro-character`, `set-macro-character`, `get-macro-character`, `set-dispatch-macro-character`, `get-dispatch-macro-character`, `set-syntax-from-char`, `readtable-case`: `:upcase` default, `:downcase`, `:preserve`, `:invert`), single/multiple escapes `\` and `|...|`, package markers `pkg:sym`/`pkg::sym`/`:kw`, sharp dispatching macros (`#'`, `#(`, `#*`, `#:`, `#.`, `#B`/`#O`/`#X`/`#R`, `#C`, `#A`, `#S`, `#P`, `#=`, `##`, `#+`, `#-`, `#|...|#`, `#\Char`), `read`, `read-preserving-whitespace`, `read-delimited-list`, `read-from-string`, `*read-eval*`, `*read-suppress*`, `*read-base*`, `*read-default-float-format*`.
  - **Ch 3 — Evaluation & Compilation:** Lisp-2 lexical & dynamic environments, `eval`, `compile`, `macroexpand`/`macroexpand-1`, `macro-function`, `define-symbol-macro`, `define-compiler-macro`, `compiler-macro-function`, `constantp`, `special-operator-p`, `proclaim`/`declaim`/`declare` (`special`, `type`, `ftype`, `inline`, `notinline`, `ignore`, `ignorable`, `dynamic-extent`, `optimize`, `declaration`), all 10 CLHS §3.4 lambda-list types (`ordinary`, `generic-function`, `specialized`, `macro`, `destructuring`, `boa`, `defsetf`, `deftype`, `define-modify-macro`, `define-method-combination`).
  - **Ch 4 — Types & Classes:** Full ANSI type specifier language (`and`, `or`, `not`, `member`, `eql`, `satisfies`, `integer`, `rational`, `real`, `float`, `short-float`/`single-float`/`double-float`/`long-float`, `complex`, `cons`, `array`/`simple-array`/`vector`/`simple-vector`/`bit-vector`/`string`/`base-string`, `values`, `function`, `mod`, `signed-byte`, `unsigned-byte`, `boolean`, `keyword`, `compiled-function`, `atom`, `list`, `null`, `sequence`, `t`, `nil`), `typep`, `subtypep` (exact 2-value `(subtype-p, certain-p)`), `type-of`, `coerce`, `deftype`, `upgraded-array-element-type`, `upgraded-complex-part-type`.
  - **Ch 5 — Data & Control Flow:** Generalized references (`setf`, `psetf`, `shiftf`, `rotatef`, `incf`, `decf`, `push`, `pushnew`, `pop`, `remf`, `get-setf-expansion`, `defsetf` short & long, `define-setf-expander`, `define-modify-macro`, `(defun (setf name) ...)`), `apply`, `funcall`, `fdefinition`, `fboundp`, `fmakunbound`, `complement`, `constantly`, `identity`, `values`, `values-list`, `multiple-value-bind`/`list`/`setq`, `nth-value`, `destructuring-bind`, `cond`/`when`/`unless`/`and`/`or`/`case`/`ecase`/`ccase`/`typecase`/`etypecase`/`ctypecase`, `prog`/`prog*`/`prog1`/`prog2`, `do`/`do*`/`dotimes`/`dolist`, `eq`/`eql`/`equal`/`equalp`.
  - **Ch 6 — Iteration:** Full ANSI Chapter 6 extended `LOOP` (`for`/`as` over arithmetic, `in`/`on`, `across`, `being the hash-keys/hash-values of`, `being the symbols/present-symbols/external-symbols of`, `=`/`then`, destructuring `for (a . b)`, `with`, `repeat`, `while`/`until`/`always`/`never`/`thereis`, `collect`/`append`/`nconc`/`count`/`sum`/`maximize`/`minimize` with `into`, `if`/`when`/`unless`/`else`/`end`, `initially`/`finally`, `named`/`return`, `do`/`doing`, `of-type`) + simple `LOOP`.
  - **Ch 7 — Objects (CLOS):** `defclass`, `defgeneric`, `defmethod`, `make-instance`, `allocate-instance`, `initialize-instance`, `reinitialize-instance`, `shared-initialize`, `slot-value`, `(setf slot-value)`, `slot-boundp`, `slot-makunbound`, `slot-exists-p`, `slot-unbound`, `slot-missing`, `with-slots`, `with-accessors`, `class-of`, `find-class`, `class-name`, `ensure-generic-function`, `find-method`, `add-method`, `remove-method`, `compute-applicable-methods`, `no-applicable-method`, `no-next-method`, `call-next-method`, `next-method-p`, `method-qualifiers`, `function-keywords`, `define-method-combination` (short & long forms; all 10 built-in combinations `standard`, `+`, `and`, `append`, `list`, `max`, `min`, `nconc`, `or`, `progn`), `call-method`, `make-method`, `change-class`, `update-instance-for-different-class`, `make-instances-obsolete`, `update-instance-for-redefined-class`, `unbound-slot-instance`.
  - **Ch 8 — Structures (`DEFSTRUCT`):** Named & unnamed structures, `:include` single inheritance with slot overrides, `:conc-name`, `:constructor` (standard & arbitrary BOA lambda lists), `:copier`, `:predicate`, `:print-function`/`:print-object`, `:type list`/`vector`/`(vector eltype)`, `:named`, `:initial-offset`, `:read-only`, `copy-structure`, `#S(...)` syntax, full `structure-class` / `structure-object` CLOS integration.
  - **Ch 9 — Conditions & Restarts:** Full ~50-class condition hierarchy (`condition`, `warning`, `style-warning`, `serious-condition`, `error`, `cell-error`, `unbound-variable`, `undefined-function`, `unbound-slot`, `arithmetic-error`, `division-by-zero`, `floating-point-*`, `control-error`, `file-error`, `package-error`, `parse-error`, `print-not-readable`, `program-error`, `reader-error`, `storage-condition`, `stream-error`, `end-of-file`, `type-error`, `simple-*`), `define-condition`, `make-condition`, `signal`, `error`, `cerror`, `warn`, `handler-bind`, `handler-case`, `ignore-errors`, `restart-bind`, `restart-case`, `with-simple-restart`, `with-condition-restarts`, `compute-restarts`, `find-restart`, `invoke-restart`, `invoke-restart-interactively`, `restart-name`, `abort`/`continue`/`muffle-warning`/`store-value`/`use-value`, `check-type`, `assert`, `break`, `invoke-debugger`, `*debugger-hook*`, `*break-on-signals*`.
  - **Ch 10 & 11 — Symbols & Packages:** `NIL` duality (`(symbolp nil) => T`, `(listp nil) => T`, `(null nil) => T`, `(car nil) => NIL`, `(cdr nil) => NIL`, `(symbol-value nil) => NIL`, `(symbol-package nil) => #<PACKAGE "COMMON-LISP">`, `(class-of nil) => #<BUILT-IN-CLASS NULL>`), `make-symbol`, `copy-symbol`, `gensym`, `gentemp`, `symbol-name`/`value`/`function`/`plist`/`package`, `boundp`, `makunbound`, `get`, `remprop`, `set`; full packages (`CL`, `CL-USER`, `KEYWORD`, `defpackage`, `in-package`, `make-package`, `delete-package`, `rename-package`, `find-package`, `list-all-packages`, `package-name`/`nicknames`/`use-list`/`used-by-list`/`shadowing-symbols`, `intern`, `unintern`, `find-symbol`, `find-all-symbols`, `export`, `unexport`, `import`, `shadow`, `shadowing-import`, `use-package`, `unuse-package`, `do-symbols`, `do-external-symbols`, `do-all-symbols`, `with-package-iterator`, exact `package-error` name-conflict restarts).
  - **Ch 12 — Numbers:** Full numeric tower: 63-bit fixnums, GMP `IntInf` bignums, `lib/rational` ratios, **2 distinct IEEE float types** (`SHORT-FLOAT = SINGLE-FLOAT` binary32 via `lib/binary` `BinaryFloat`, `DOUBLE-FLOAT = LONG-FLOAT` binary64), canonical complex numbers (`(complex 1 0) => 1`, `(complex 1.0 0.0) => #C(1.0 0.0)`), full transcendental & hyperbolic functions with CLHS §12.1.5.3 branch cuts, `floor`/`ceiling`/`truncate`/`round`/`ffloor`/`fceiling`/`ftruncate`/`fround` (all returning 2 values!), `mod`/`rem`, `gcd`/`lcm`, `isqrt`, `rational`/`rationalize`, `decode-float`/`integer-decode-float`/`scale-float`/`float-radix`/`float-sign`/`float-digits`/`float-precision`, `boole`, `logand*`/`logior`/`logxor`/`logeqv`/`lognand`/`lognor`/`lognot`/`logtest`/`logbitp`/`logcount`/`integer-length`/`ash`, `byte`/`byte-size`/`byte-position`/`ldb`/`ldb-test`/`mask-field`/`dpb`/`deposit-field`, `random`/`make-random-state`/`random-state-p`.
  - **Ch 13, 14, 16 — Characters, Conses & Strings:** Full Unicode characters (`char-code-limit = #x110000`, `lib/unicode` `CodePoint` + `CaseFold`), `char-name`/`name-char`, `standard-char-p`/`graphic-char-p`/`alpha-char-p`/`alphanumericp`/`digit-char-p`/`upper-case-p`/`lower-case-p`/`both-case-p`; full cons/list/tree/alist/plist/set ops (`adjoin`, `union`, `intersection`, `set-difference`, `set-exclusive-or`, `subsetp`, `subst*`, `sublis`, `nsublis`, `assoc*`, `rassoc*`, `member*`, `tree-equal`, `ldiff`, `tailp`, `copy-tree`, `getf`, `get-properties`, `mapc`/`mapcar`/`mapcan`/`mapl`/`maplist`/`mapcon`, `c[ad]{1,4}r`); adjustable & fill-pointer strings, `string-upcase`/`downcase`/`capitalize`/`nstring-*`/`string-trim`/`left-trim`/`right-trim`, `string=`..`string-greaterp`.
  - **Ch 15, 17, 18 — Arrays, Sequences & Hash Tables:** Multi-dimensional arrays (`array-rank-limit`, `array-dimension-limit`, `array-total-size-limit`), `make-array`, `adjust-array`, `adjustable-array-p`, `array-displacement`, `fill-pointer`, `array-has-fill-pointer-p`, `vector-push`, `vector-push-extend`, `vector-pop`, `aref`, `svref`, `row-major-aref`, `bit`/`sbit`, packed bit-vectors + all 16 `bit-*` boolean ops; all generic sequence functions (`elt`, `subseq`, `copy-seq`, `length`, `reverse`, `nreverse`, `make-sequence`, `concatenate`, `map`, `map-into`, `reduce`, `count*`, `find*`, `position*`, `search`, `mismatch`, `replace`, `substitute*`, `nsubstitute*`, `remove*`, `delete*`, `remove-duplicates`, `delete-duplicates`, `sort`, `stable-sort`, `merge`, `fill`, `every`/`some`/`notevery`/`notany`) with full keyword support (`:from-end`, `:test`, `:test-not`, `:start`, `:end`, `:key`, `:count`); `eq`/`eql`/`equal`/`equalp` hash tables with GC-safe `obj_id` hashing (`make-hash-table`, `gethash`, `remhash`, `maphash`, `clrhash`, `with-hash-table-iterator`, `sxhash`).
  - **Ch 19, 20, 21 — Pathnames, Files & Streams:** Structured pathnames (`host`, `device`, `directory`, `name`, `type`, `version`), `make-pathname`, `merge-pathnames`, `parse-namestring`, `namestring`/`file-namestring`/`directory-namestring`/`host-namestring`/`enough-namestring`, `wild-pathname-p`, `pathname-match-p`, `translate-pathname`, full **logical pathnames** (`logical-pathname`, `logical-pathname-translations`, `translate-logical-pathname`, `load-logical-pathname-translations`), `truename`, `probe-file`, `directory`, `ensure-directories-exist`, `rename-file`, `delete-file`, `file-author`, `file-write-date`, `file-length`, `file-position`, `file-string-length`, `open`, `close`, `with-open-file`, `with-open-stream`; all **7 ANSI stream types** (`file-stream` text & binary `(unsigned-byte N)`/`(signed-byte N)`, `string-stream`, `synonym-stream`, `broadcast-stream`, `concatenated-stream`, `two-way-stream`, `echo-stream`), `read-char`/`unread-char`/`peek-char`/`read-char-no-hang`/`read-line`/`listen`/`clear-input`, `write-char`/`write-string`/`write-line`/`terpri`/`fresh-line`/`finish-output`/`force-output`/`clear-output`, `read-byte`/`write-byte`/`read-sequence`/`write-sequence`.
  - **Ch 22 — Printer, XP Pretty Printer & `FORMAT`:** All printer variables (`*print-array*`, `*print-base*`, `*print-case*`, `*print-circle*`, `*print-escape*`, `*print-gensym*`, `*print-length*`, `*print-level*`, `*print-lines*`, `*print-miser-width*`, `*print-pprint-dispatch*`, `*print-pretty*`, `*print-radix*`, `*print-readably*`, `*print-right-margin*`), `write`/`prin1`/`princ`/`print`/`pprint`/`write-to-string`/`prin1-to-string`/`princ-to-string`, `print-object`, `print-unreadable-object`, `with-standard-io-syntax`; full **Waters XP Pretty Printer** (`pprint-logical-block`, `pprint-newline`, `pprint-indent`, `pprint-tab`, `pprint-fill`, `pprint-linear`, `pprint-tabular`, `pprint-pop`, `pprint-exit-if-list-exhausted`, `copy-pprint-dispatch`, `pprint-dispatch`, `set-pprint-dispatch`); full **ANSI `FORMAT`** (`format`, `formatter`, all ~30 directives: `~C`, `~%`, `~&`, `~|`, `~~`, `~R` cardinal/ordinal/Roman/radix, `~D`/`~B`/`~O`/`~X`, `~F`/`~E`/`~G`/`~$`, `~A`/`~S`/`~W`, `~_`, `~<...~>` justification and logical blocks `~<...~:>`, `~I`, `~/fn/`, `~T`, `~*`, `~[...~;...~]`, `~{...~}`, `~?`, `~(...~)`, `~P`, `~^`, `~<newline>`).
  - **Ch 24 & 25 — System Construction & Environment:** `compile-file`, `compile-file-pathname`, `load`, `with-compilation-unit`, `*compile-file-pathname*`/`*compile-file-truename*`, `*load-pathname*`/`*load-truename*`, `*compile-verbose*`/`*compile-print*`/`*load-verbose*`/`*load-print*`, `provide`/`require`, `*modules*`, `describe`, `describe-object`, `inspect`, `documentation`, `disassemble`, `ed`, `room`, `dribble`, `trace`/`untrace`, `step`, `time`, `get-universal-time`, `get-decoded-time`, `encode-universal-time`, `decode-universal-time`, `get-internal-real-time`, `get-internal-run-time`, `internal-time-units-per-second`, `sleep`, `lisp-implementation-type`/`version`, `machine-*`, `software-*`, `short-site-name`/`long-site-name`, `user-homedir-pathname`, `*features*`, `+`/`++`/`+++`/`*`/`**`/`***`/`/`/`//`/`///`/`-`.

### 2. Opt-In Modern CL Extensions (`--ext=...` / `--extensions=modern`)

All extensions are strictly disabled under default `--language=ansi` (zero symbols in `CL`, zero extra `*features*` entries). Enabled via granular `--ext=LIST` or umbrella `--extensions=modern`:

| Flag (`--ext=...`) | Package / Feature | Surface & Standard Reference |
|---|---|---|
| `mop` | `RLISP-MOP` (nicknamed `MOP`, `CLOSER-MOP`-compatible) / `:rlisp-mop` | Full **AMOP** (Kiczales, des Rivières & Bobrow Ch 5–6): introspection (`class-direct-superclasses`/`subclasses`/`slots`/`default-initargs`, `class-precedence-list`, `class-slots`, `class-default-initargs`, `class-finalized-p`, `class-prototype`, `slot-definition-*`, `generic-function-*`, `method-*`, `eql-specializer`, `intern-eql-specializer`, `specializer-direct-*`, `funcallable-standard-object`/`class`, `set-funcallable-instance-function`) and intercession (`validate-superclass`, `finalize-inheritance`, `compute-class-precedence-list`, `compute-slots`, `compute-effective-slot-definition`, `direct-slot-definition-class`, `effective-slot-definition-class`, `compute-default-initargs`, `slot-value-using-class`, `(setf slot-value-using-class)`, `slot-boundp-using-class`, `slot-makunbound-using-class`, `ensure-class`/`ensure-class-using-class`, `ensure-generic-function`/`ensure-generic-function-using-class`, `compute-discriminating-function`, `compute-applicable-methods-using-classes`, `compute-effective-method`, `make-method-lambda`, `add-dependent`/`remove-dependent`/`map-dependents`/`update-dependent`) |
| `gray-streams` | `RLISP-GRAY` / `:gray-streams` | David Gray (1988) Fundamental Streams protocol (`fundamental-stream`, `fundamental-input-stream`, `fundamental-output-stream`, `fundamental-character-stream`, `fundamental-binary-stream`, `stream-read-char`, `stream-unread-char`, `stream-read-char-no-hang`, `stream-peek-char`, `stream-listen`, `stream-read-line`, `stream-clear-input`, `stream-write-char`, `stream-line-column`, `stream-start-line-p`, `stream-write-string`, `stream-terpri`, `stream-fresh-line`, `stream-finish-output`, `stream-force-output`, `stream-clear-output`, `stream-advance-to-column`, `stream-read-byte`, `stream-write-byte`, `stream-read-sequence`, `stream-write-sequence`), accepted seamlessly by all Ch 21 ANSI stream operations & XP pretty printer |
| `pln` | `:package-local-nicknames` | Package-Local Nicknames (SBCL/ECL/CCL/ABCL): `:local-nicknames` clause in `defpackage`, `package-local-nicknames`, `package-locally-nicknamed-by-list`, `add-package-local-nickname`, `remove-package-local-nickname` |
| `extensible-sequences` | `RLISP-SEQUENCE` / `:extensible-sequences` | Christophe Rhodes (2007) User-Extensible Sequences protocol (`make-sequence-like`, `adjust-sequence`, `make-sequence-iterator`, `make-simple-sequence-iterator`, `iterator-step`, `iterator-endp`, `iterator-element`, `(setf iterator-element)`, `iterator-index`, `iterator-copy`, `dosequence`), accepted seamlessly by all Ch 17 generic sequence functions |
| `os` | `RLISP-EXT` / `:rlisp-os` | Practical OS/CLI/Process utilities backed directly by Rune's `os_*`/`proc_*` primitives: `exit`/`quit`, `command-line-arguments`, `getenv`, `getcwd`, `chdir`, `run-program` |

**Explicitly deferred (not blocked on design, blocked on future Rune VM/runtime roadmaps):**
- **`bordeaux-threads`:** Requires multithreading in Rune's VM (deferred to `docs/plans/concurrent-runtime/`).
- **`trivial-garbage` weak hash-tables / finalizers:** Requires weak-reference GC support in `runtime/gc/`.

---

## What the literature and implementations do

- **Direct-Style Common Lisp Compilation (SBCL/CMUCL Python, CCL, ECL, Strandh's SICL/Cleavir):**
  - Unlike Scheme compilers that convert to CPS for `call/cc`, mainstream Common Lisp compilers compile directly to an SSA/CFG direct-style IR. Non-local lexical exits (`BLOCK`/`RETURN-FROM`, `TAGBODY`/`GO`) are classified by escape analysis: local (intra-function) exits compile directly to `Mid.Join`/`Mid.Jump` (or a small local CFG state loop), while escaping exits (`RETURN-FROM`/`GO` captured in a closure), dynamic `CATCH`/`THROW`, and `UNWIND-PROTECT` use stack-unwinding exception handlers (`Mid.Handle`/`Mid.Raise`) with live-extent validation (signaling `CONTROL-ERROR` on exit to an expired frame).
- **Non-Unwinding Condition Handling & Interactive Restarts (`Pitman 2001`):**
  - Common Lisp's signature control abstraction splits **signaling** (`HANDLER-BIND` runs handlers on the live stack without unwinding, allowing `INVOKE-DEBUGGER` or restarts to inspect the exact failure context) from **unwinding** (`INVOKE-RESTART` executes a restart closure that typically performs a `RETURN-FROM` or `THROW` through `UNWIND-PROTECT`). Running `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` in direct style on Rune's native value stack gives exact ANSI semantics with zero CPS overhead.
- **Baker's `SUBTYPEP` Decision Procedure (`Baker 1992`) + BDD Boolean Normalization:**
  - ANSI CL's compound type specifiers (`AND`, `OR`, `NOT`, `MEMBER`, `EQL`, `SATISFIES`, numeric intervals, array dimension/element-type lattices, CLOS classes) make ad-hoc `SUBTYPEP` notoriously buggy. Partitioning disjoint atomic type domains (intervals on `INTEGER`/`RATIO`/`SINGLE-FLOAT`/`DOUBLE-FLOAT`, `CONS`, `ARRAY`, `CLOS` classes, finite `MEMBER`/`EQL` atoms) and normalizing boolean `AND`/`OR`/`NOT` combinations over Rune's existing **`lib/bdd`** (or canonical DNF/BDDs) yields an exact, complete, fast `SUBTYPEP` passing Paul Dietz's notoriously demanding `ansi-test` type-lattice suite!
- **Metaobject-First CLOS + Fast Method Dispatch (`Kiczales, des Rivières & Bobrow 1991`; `Kiczales & Rodriguez 1990`, PCL; `Strandh` SICL):**
  - Representing every standard object as `{wrapper : class_wrapper ref, slots : cl_val array}` enables $O(1)$ class-redefinition detection (`wrapper.obsolete` flag triggers lazy `update-instance-for-redefined-class` on next slot access or `change-class`), $O(1)$ fixed-offset slot reads when `slot-value-using-class` is not specialized, and fast discriminating functions with a polymorphic class-wrapper dispatch cache—while seamlessly falling back to the full AMOP protocol whenever a user subclasses `standard-class`, `standard-generic-function`, or `standard-method`.
- **Waters XP Pretty Printer (`Waters 1990`, *XP: A Common Lisp Pretty Printing System*):**
  - Uses a bounded circular output queue holding queued tokens, logical-block push/pop markers, indentation, tabs, and conditional newlines (`:linear`, `:fill`, `:miser`, `:mandatory`) so line-breaking decisions look ahead at most one line width (`*print-right-margin*`) in $O(n)$ time and $O(\text{line width})$ space—the exact algorithm standardized in CLHS §22.2 and shared by `~<...~:>` in `FORMAT`.
- **Shallow-Bound Dynamic `SPECIAL` Variables:**
  - Storing each symbol's current dynamic value directly in `sym.value : cl_val ref` and saving `(sym, old_val)` on a dynamic binding trail (unwound via `UNWIND-PROTECT` / `Mid.Handle`) gives $O(1)$ special-variable reads and writes (matching SBCL/CCL/CLISP on single-threaded VMs!), compared to $O(d)$ deep-binding alist scans.

---

## Architecture and public interfaces

### End-to-end pipeline

```text
FILE.lisp ──► ClReader ──► ClExpand ──► ClCore ──► ClOpt ──► ClToMid ──► Mid ──► MidPipeline ──► Lower ──► Regs / Stack ──► Link ──► .rbc
              (Readtable,  (defmacro,   (14 core   (local     (100%       (MidLint, (Shake, Lift,            (bin/runevm,    ▲   ▲   ▲
               Packages,    macrolet,    nodes,     BLOCK/     Direct-     MidText)  Workers, Simplify,      runevm-stack,  │   │   │
               #S/#A/#P,    symbol-mac,  ClCoreText, TAGBODY   Style +               Refs, Uncurry)           runeopt)      │   │   │
               #=/##, #.)   eval-when,   ClCoreLint, -> Join,  Mid.Handle/                                                  │   │   │
                            lambda-list) ClInterp)   MV fuse)  Mid.Raise)                                                   │   │   │
                                             │                                                                              │   │   │
                        REPL & Debugger ◄────┘                          bin/rlisp.support.layer (always, SML runtime) ──────┘   │   │
                        (src/rlisp/repl/ + lib/terminal)                bin/rlisp.stdlib.layer (per-unit .rbu CL stdlib) ───────┘   │
                                                                        bin/rlisp.eval.layer (on demand: eval/compile/load) ────────┘
```

### Repository layout and build rules

| Directory / File | Build Rule | Role |
|---|---|---|
| `lib/language/lisp/` | Rune-only (`rhc` D42 / `rprolog` D17 / `rscheme` D17 exception in `AGENTS.md`) | Reusable Common Lisp compiler library (`pkg.build`, `syntax.build`, `expand.build`, `core.build`, `runtime.build`, `eval_runtime.build`, `lower.build`) |
| `src/rlisp/` | Rune-only (`rlisp.build`, `rlisp.plan` in `RUNE_ONLY_PLANS`) | `rlisp` CLI driver (`ClOptions`, `ClIface`, `ClStore`, `ClUnits`, `ClDriver`, `Config`, `Main`) + interactive REPL & restart-driven Condition Debugger (`src/rlisp/repl/`) |
| `share/rlisp/` | Common Lisp source code (never in `lib/` or `src/`) | `ansi/` (boot, control, `setf`, types, `loop`, numbers, chars, strings, conses, arrays, sequences, hashtables, `defstruct`, `clos`, conditions, pathnames, streams, `xp-pprint`, `format`, env) + `ext/` (`mop`, `gray-streams`, `pln`, `extensible-sequences`, `os`) |
| `tests/cl/` | `make test-rlisp` (part of `make check`) | `conformance.tsv`, `deviations.tsv`, `readings.md`, `unit/`, `abi/`, `ansi/`, `clos/`, `mop/`, `ext/`, `repl/`, `experiments/` |

### Runtime value representation (`ClVal`)

Shared identically between `lib/language/lisp/runtime` (compiled into `bin/rlisp.support.layer`) and `ClToMid` (via `Ty.bindDatatypeDirect`, validated by `Link` and `tests/cl/abi/support_abi.sml`):

```sml
(* Two distinct IEEE float formats matching SBCL (D9), plus exact numeric tower. *)
datatype cl_real =
    Fix of int                           (* 63-bit immediate fixnum: -2^62 .. 2^62 - 1 *)
  | Big of IntInf.int                    (* GMP-accelerated bignum strictly outside 63-bit signed range *)
  | Ratio of Rational.t                  (* canonical exact rational from lib/rational, den > 1 *)
  | SingleFloat of real                  (* IEEE-754 binary32 rounded via lib/binary BinaryFloat; = SHORT-FLOAT *)
  | DoubleFloat of real                  (* IEEE-754 binary64 native real; = LONG-FLOAT *)

datatype cl_val =
    Nil                                  (* CL:NIL — canonical symbol + empty list + false + NULL class *)
  | Unbound                              (* internal sentinel for unbound symbol-value / CLOS slot (never user-visible) *)
  | Fixnum of int                        (* flat hot-path fixnum directly on cl_val (settled in E2) *)
  | Bignum of IntInf.int                 (* GMP-backed arbitrary-precision integer *)
  | Rat of Rational.t                    (* canonical ratio (den > 1) *)
  | SFloat of real                       (* SINGLE-FLOAT (= SHORT-FLOAT), binary32-rounded *)
  | DFloat of real                       (* DOUBLE-FLOAT (= LONG-FLOAT), binary64 *)
  | Complex of cl_real * cl_real         (* CLHS §12.1.5.3 canonical complex; rational imag 0 collapses to real *)
  | Char of int                          (* Unicode scalar value 0..0x10FFFF (CHAR-CODE-LIMIT = #x110000) *)
  | Cons of int * cl_val ref * cl_val ref (* obj_id, car, cdr — mutable cons cell *)
  | Sym of sym_cell                      (* Lisp-2 symbol: id, name, pkg ref, val ref (shallow dynamic!), fn ref, plist ref, flags *)
  | Pkg of pkg_cell                      (* CL package: name, nicknames, exports, internals, use-list, shadows, local-nicknames *)
  | Fun of fun_val                       (* compiled or interpreted function, closure, or funcallable-standard-object *)
  | Arr of array_hdr                     (* unified ANSI array: dims, rank, eltype, fill_ptr, adjustable, displaced, backing store *)
  | HashTab of hashtab_cell              (* EQ/EQL/EQUAL/EQUALP hash table using GC-safe obj_id *)
  | Struct of int * struct_desc * cl_val array (* DEFSTRUCT instance integrated with STRUCTURE-CLASS *)
  | Clos of int * class_wrapper ref * cl_val array ref (* metaobject-first CLOS instance; obsolete wrapper triggers lazy update *)
  | Stream of stream_cell                (* 7 ANSI stream types + optional Gray stream delegation *)
  | Pathname of pathname_rec             (* host, device, directory, name, type, version, logical? *)
  | Readtable of readtable_cell          (* dispatch + macro char tables, readtable-case *)
  | RandomState of Word64.word array     (* ANSI *RANDOM-STATE* backed by lib/random *)
  | Restart of restart_rec               (* first-class RESTART object: name, fn, interactive, report, test, conditions *)
```

Key representation invariants:
1. **`NIL` duality with zero overhead:** `Nil` is tag 0, tested in one immediate comparison for truthiness and end-of-list, while symbol operations (`symbol-name`, `symbol-value`, `symbol-function`, `symbol-plist`, `symbol-package`, `class-of`) map `Nil` directly to the singleton canonical `CL:NIL` descriptor (whose value is `Nil`, package is `CL`, and class is `NULL`).
2. **Shallow-bound dynamic `SPECIAL` variables (`E4`):** Each symbol holds `val : cl_val ref` (initialized to `Unbound`, except constants `NIL`, `T`, and `:keywords`). `(let ((*x* v)) ...)` saves `(sym, !(#val sym))` on a dynamic binding trail, sets `#val sym := v`, and restores in `UNWIND-PROTECT` / `Mid.Handle`—delivering $O(1)$ dynamic variable access.
3. **Copying-GC-safe identity (`obj_id`):** Every mutable object (`Cons`, `Sym`, `Arr`, `HashTab`, `Struct`, `Clos`, `Fun`, `Stream`, `Pkg`) has a deterministic monotonic integer `obj_id` (or lazy ID cell tuned in `E2`) so `EQ`/`EQL` hash tables, `EQUAL`/`EQUALP` cycle safety, and `*PRINT-CIRCLE*` `#n=`/`##` printing NEVER hash raw heap pointers and remain 100% deterministic across GCs and 32-bit/big-endian VMs.
4. **Specialized backing arrays (`Arr`):** `array_backing` stores packed `Word8Array.array` for `BIT` (bit-packed!) and `(UNSIGNED-BYTE 8)`, `int array` for `CHARACTER` strings (O(1) `char`/`schar`), `RealArray.array` for `DOUBLE-FLOAT`, and `cl_val array` for general `T` arrays, while supporting multi-dimensional indexing, `adjust-array`, `fill-pointer`, and `:displaced-to` chains cleanly through `array_hdr`.

### Direct-style `ClCore` IR & `ClToMid` lowering (`D3`, `D4`)

`ClCore` (`lib/language/lisp/core/cl_core.sml`) reduces ANSI CL's 25 special operators (after `DEFMACRO`/`MACROLET`/`SYMBOL-MACROLET`/`COMPILER-MACRO`/`EVAL-WHEN` expansion) into 14 direct-style core nodes:

```sml
datatype cl_exp =
    Lit of cl_val                                      (* QUOTE / self-evaluating literal *)
  | LexRef of int                                      (* lexical variable stamp *)
  | LexSet of int * cl_exp                             (* lexical SETQ (boxed only if mutated!) *)
  | SpecRef of sym_id                                  (* dynamic SPECIAL variable read *)
  | SpecSet of sym_id * cl_exp                         (* dynamic SPECIAL variable SETQ *)
  | SpecBind of (sym_id * cl_exp) list * cl_exp        (* dynamic SPECIAL LET/LET* binding *)
  | Progv of cl_exp * cl_exp * cl_exp                  (* PROGV dynamic symbol-list binding *)
  | FunRef of fun_name                                 (* #'foo or #'(setf foo) global lookup *)
  | Lam of {id : int, name : string option, spec : lambda_spec, body : cl_exp, span : Source.span}
  | App of cl_exp * cl_exp list * Source.span          (* direct-style function call *)
  | MVCall of cl_exp * cl_exp list * Source.span       (* MULTIPLE-VALUE-CALL *)
  | MVProg1 of cl_exp * cl_exp list                    (* MULTIPLE-VALUE-PROG1 *)
  | Values of cl_exp list                              (* VALUES *)
  | If of cl_exp * cl_exp * cl_exp                     (* IF (only NIL is false) *)
  | Progn of cl_exp list                               (* PROGN *)
  | Let of (int * cl_exp) list * cl_exp                (* lexical LET *)
  | Labels of (int * lam_def) list * cl_exp            (* lexical FLET / LABELS *)
  | Block of {id : int, escapes : bool, body : cl_exp} (* BLOCK (escapes computed by ClOpt!) *)
  | ReturnFrom of {id : int, escapes : bool, value : cl_exp}
  | Tagbody of {id : int, escapes : bool, init : cl_exp list, segments : (int * cl_exp list) list}
  | Go of {id : int, tag : int, escapes : bool}
  | Catch of cl_exp * cl_exp                           (* CATCH *)
  | Throw of cl_exp * cl_exp                           (* THROW *)
  | UnwindProtect of cl_exp * cl_exp                   (* UNWIND-PROTECT *)
  | LoadTimeValue of cl_exp * bool                     (* LOAD-TIME-VALUE *)
  | PrimOp of string * cl_exp list * Source.span       (* inlined known CL primitives *)
```

**How `ClToMid` lowers `ClCore` 100% direct-style to unchanged `Mid`:**
1. **Functions & Calls (`App`, `Lam`, `Labels`):** Every `Lam` compiles to a direct-style `Mid.Fun` returning primary `cl_val`! Multiple values (`Values`, `MVCall`, `MVProg1`, `multiple-value-bind`) use a fast primary return value plus a runtime side-buffer `(mv_count : int ref, mv_buf : cl_val array)` (tuned against alternative conventions in `E3`): single-value calls ignore `mv_count` (zero overhead!), `Values [v]` sets `mv_count := 1` and returns `v`, `Values []` sets `mv_count := 0` and returns `Nil`, and `Values (v0::vs)` stores `vs` into `mv_buf` and returns `v0`. Known `multiple-value-bind` over `Values`/`floor`/`gethash` fuses directly without touching `mv_buf`!
2. **Local vs. Escaping `BLOCK`/`RETURN-FROM` and `TAGBODY`/`GO`:**
   - **`escapes = false` (common case — `LOOP`, `DO`, `DOLIST`, `DOTIMES`, `PROG`, `DEFUN` implicit block):** Local `BLOCK` compiles directly to a `Mid.Join` exit label (`RETURN-FROM` becomes `Mid.Jump` — ZERO `Mid.Handle`, ZERO allocation!). Local `TAGBODY` compiles to a local tail-recursive `Mid.Fun` dispatch loop over segment IDs (zero `Mid.Handle`, zero heap exits!).
   - **`escapes = true` (closure captures `RETURN-FROM` or `GO`):** Allocates a live extent cell `alive = ref true` and fresh `exit_token : int`, wraps the body in `Mid.Handle` catching `ClExit (tok, val)` (with `alive := false` on exit so calling a stale closed-over `RETURN-FROM`/`GO` signals `CONTROL-ERROR`!), and `RETURN-FROM`/`GO` raises `Mid.Raise (ClExit (tok, val))`!
3. **`CATCH`/`THROW` and `UNWIND-PROTECT`:**
   - `CATCH` pushes `(tag, catch_token)` on a dynamic catch stack and wraps body in `Mid.Handle`; `THROW` scans the catch stack top-down for `EQ` tag match (signaling `CONTROL-ERROR` if absent) and raises `Mid.Raise (ClThrow (catch_token, primary_val))` preserving `mv_buf`!
   - `UNWIND-PROTECT` wraps the protected form in `Mid.Handle`: on normal return, preserves `mv_buf`, runs cleanup forms, restores `mv_buf`, and returns; on any `ClExit`/`ClThrow`, runs cleanup forms and re-raises (unless cleanup itself performs a new non-local transfer, matching CLHS §5.2!).
4. **`HANDLER-BIND`, `RESTART-BIND`, and `SIGNAL` (Non-Unwinding Direct Style!):**
   - `HANDLER-BIND` pushes a cluster of `(type_spec, handler_fn)` onto `handler_stack : handler_frame list ref` inside an `UNWIND-PROTECT` (popping on exit).
   - `RESTART-BIND` pushes active `Restart` descriptors onto `restart_stack : restart_frame list ref` inside an `UNWIND-PROTECT`.
   - `SIGNAL (cond)` walks `!handler_stack` **directly on the live call stack** (binding `handler_stack` to the outer frames while invoking each matching handler so handlers don't recursively catch their own signals!). If a handler returns normally, `SIGNAL` declines and continues to outer handlers. If a handler invokes `(invoke-restart r args...)`, `r`'s function runs its captured `RETURN-FROM`/`THROW`, unwinding through every intervening `UNWIND-PROTECT` (cleaning up `SPECIAL` bindings, handlers, and restarts cleanly!).

### Three-layer compiled packaging (`bin/rlisp.{support,stdlib,eval}.layer`)

To keep user `.lisp` compiles fast and under **300 MiB RSS** (directly fixing `rscheme` `E7`'s 957 MiB monolithic-lowering ceiling):

1. **`bin/rlisp.support.layer` (always linked, SML runtime):** Precompiled by `bin/rune --units` (`registers/` + `stack/`) from `lib/language/lisp/runtime/support_entry.sml` (pulling in `lib/{unicode,rational,math,binary,collections,bdd,random}`). Emits deterministic `support.abi`.
2. **`bin/rlisp.stdlib.layer` (precompiled per-unit `.rbu` Lisp stdlib!):** Each module under `share/rlisp/ansi/` (`setf.lisp`, `types.lisp`, `loop.lisp`, `sequences.lisp`, `defstruct.lisp`, `clos.lisp`, `conditions.lisp`, `pathnames.lisp`, `streams.lisp`, `xp-pprint.lisp`, `format.lisp`, etc.) and `share/rlisp/ext/` is compiled **individually** to its own `.rbu` unit (`registers/` + `stack/`) with a `ClIface` export table (`symbol/fun/macro/type/class` metadata) via `Mid` + `Link.unitCode`. Compiling a user `.lisp` file lowers **only** the user file to `.rbu` and links it against the precompiled `.rbu` units in `bin/rlisp.support.layer` + `bin/rlisp.stdlib.layer`!
3. **`bin/rlisp.eval.layer` (linked on demand):** Delta-filtered frozen SML layer bundling `ClReader`, `ClPackage`, `ClExpand`, `ClCore` compiler, `.rlf` FASL loader, and `ClInterp`. Linked into a compiled `.rbc` executable ONLY when `EVAL`, `LOAD`, `COMPILE`, `COMPILE-FILE`, or runtime `READ` with `#.` is reachable. Zero `Mid` or append-only `rt_link` is ever bundled into user `.rbc` executables!

### Public SML signatures (`lib/language/lisp/`)

- **`pkg/pkg.build` (`CL_SYM`, `CL_PACKAGE`):** Canonical `CL:NIL` / `CL:T` / `KEYWORD` / `CL` / `CL-USER` packages, `intern`/`unintern`/`find-symbol`/`export`/`import`/`shadow`/`shadowing-import`/`use-package`, conflict detection with restart callbacks, and optional `--ext=pln` local nicknames.
- **`syntax/syntax.build` (`CL_READTABLE`, `CL_READER`, `CL_PRINT`):** Programmable readtables, `readtable-case`, full sharp-dispatch table (`#S`, `#A`, `#P`, `#C`, `#=`, `##`, `#.`, `#+`/`#-`), exact numeric literal parser (supporting `s`/`f`/`d`/`l`/`e` exponent markers & `*read-default-float-format*`), and base `*print-circle*`-aware printer.
- **`expand/expand.build` (`CL_LAMBDA_LIST`, `CL_EXPAND`, `CL_EXPAND_LINT`):** All 10 CLHS §3.4 lambda-list parsers/destructurers, `defmacro`/`macrolet`/`symbol-macrolet`/`compiler-macro` expander, `eval-when` mode tracker (`:compile-toplevel`/`:load-toplevel`/`:execute`), declaration analyzer, and `ClExpandLint`.
- **`core/core.build` (`CL_CORE`, `CL_CORE_TEXT`, `CL_CORE_LINT`, `CL_INTERP`, `CL_FASL`):** Direct-style `ClCore` IR, S-expression codec, static validator, direct-style `ClInterp` reference oracle (with live REPL/Condition Debugger hooks, `trace`, and `step`), and portable `.rlf` FASL serializer/loader.
- **`runtime/runtime.build` & `runtime/eval_runtime.build`:** `ClVal`, `ClNum` (2-format IEEE floats + exact tower), `ClArray`, `ClHash`, `ClSpecial`, `ClCond`, `ClStream`, `ClPathname`, `ClClosRt`, `ClPrims`, `ClSupport`, and on-demand `ClEvalBridge`.
- **`lower/lower.build` (`CL_OPT`, `CL_TO_MID`, `CL_SUPPORT_ABI`):** Escape analysis for `BLOCK`/`TAGBODY`, assignment conversion, MV fusion, known-call / primitive inlining, direct-style `Mid.program` builder, and per-unit `.rbu` ABI linker bridge.

### Interactive REPL & Restart-Driven Condition Debugger (`src/rlisp/repl/`)

Mirrors `rscheme`'s and `rprolog`'s REPL design over live `ClInterp` + `lib/terminal` (`LineEdit` with `readKey`, `TerminalSession`, `History`, `Emulator`) + `lib/pretty` + `Color`, with zero coupling to `src/repl/`:

```text
src/rlisp/repl/
  repl_session.sml    # live ClInterp session, *package*, */**/*** +/++/+++ //// - vars,
                      # loaded files/packages, active --language/--ext, restart/handler stack
  repl_front.sml      # lib/terminal LineEdit + TerminalSession + Color + XDG init/history
  repl_scan.sml       # readtable-aware multi-line S-expr completeness scanner over ClReader
  repl_highlight.sml  # Common Lisp syntax highlighter (special ops, macros, :keywords, strings, comments, delims)
  repl_complete.sml   # package-aware Tab completion (pkg:sym, :kw, files, ,commands) & faint inline hints
  repl_print.sml      # XP pretty-printer / *print-circle* multi-value printer (all values printed per CLHS!)
  repl_commands.sml   # non-colliding ,commands (,help ,load ,compile-file ,in-package ,macroexpand ,macroexpand1
                      # ,core ,ext ,time ,stats ,trace ,untrace ,step ,describe ,inspect ,bt ,keys ,color ,clear ,quit)
  repl_debug.sml      # Restart-Driven Condition Debugger: prints condition + numbered active restarts (0: [ABORT], ...),
                      # restart invocation (:0 / ,restart N / ,abort / ,continue), ,bt, ,up/,down/,frame, ,locals,
                      # ,eval EXPR (in selected frame!), Ctrl-C break menu via LineEdit.readKey
  repl_loop.sml       # top-level loop, nested [N] Debug> break loops, Ctrl-C handler
```

- **Why comma `,commands` (not `:commands`):** In Common Lisp, `:foo` is a valid keyword literal! Leading `,` at top level is always a reader error (comma outside backquote), so `,commands` (matching SLIME/Sly and `rscheme`) never collide with valid CL expressions.
- **XDG paths (separate from Rune, `rprolog`, and `rscheme`):** `$XDG_CONFIG_HOME/rlisp/init.lisp` (`~/.config/rlisp/init.lisp`, skipped with `--no-init`) and `$XDG_STATE_HOME/rlisp/history` (`~/.local/state/rlisp/history`, limit 1000 via `History.load`).

### CLI options (`bin/rlisp`)

| Option | Behavior |
|---|---|
| *(no files, no `-e`/`-o`/`--check-only`)* | Auto-enter interactive REPL (`CL-USER> `, strict `--language=ansi`) |
| `FILE.lisp...` | Load & execute Common Lisp files on `ClInterp` |
| `-i`, `--repl` | Enter interactive REPL after loading files / running `-e EXPR` |
| `-e EXPR`, `--eval EXPR` | Evaluate `EXPR` (repeatable; with `-o`, bake as program entry) |
| `-o FILE.rbc` | Compile to Rune bytecode through direct-style `Mid`, linking `bin/rlisp.{support,stdlib}.layer` (+ `bin/rlisp.eval.layer` if needed) |
| `--compile-file FILE` | Compile `FILE.lisp` to a portable `.rlf` FASL (and cached `.rbu` in `--store`) |
| `--language=ansi` | Select dialect: strict ANSI INCITS 226-1994 (default; sole initial dialect) |
| `--ext=LIST` | Enable opt-in extensions (`mop`, `gray-streams`, `pln`, `extensible-sequences`, `os`); none enabled by default |
| `--extensions=modern` | Enable all 5 opt-in modern CL extensions |
| `--check-only`, `--parse-only`, `--expand-only` | Stop after reading / macroexpansion / `ClCoreLint` |
| `--dump-tokens`, `--dump-ast`, `--dump-expanded`, `--dump-core`, `--print` | Front-end, macroexpansion, and `ClCore` inspection tools |
| `--read-core FILE` | Read `ClCoreText` and execute on `ClInterp` or compile with `-o` |
| `--dump-after=STAGE`, `--pass-stats`, `--lint[=0..3]`, `--fuel=N`, `-O0\|-O1\|-O2`, `--target=registers\|stack` | Standard Rune `MidPipeline` options |
| `--store DIR`, `--no-store`, `--layer DIR`, `--snapshot DIR`, `--whole`, `--verify-store`, `--show-units`, `--prune-store DIR` | Separate compilation and snapshot controls |
| `-q`, `--quiet`, `--basic`, `--color=auto\|always\|never`, `--no-init`, `--history=FILE`, `--no-history`, `--keys=emacs\|vi` | Interactive REPL terminal options |

---

## Changes to Rune — minimal now, and the wishlist for `ir-and-optimization.md`

### Touches inside the Rune repository in this roadmap

- **`lib/compiler/library.build`:** Add `../../rlisp.build` and `../../tests/cl/abi/support_abi.build` to `friends` (1 line).
- **Build, test, install & docs wiring:** `Makefile` (`rlisp`, `rlisp.plan` in `RUNE_ONLY_PLANS`, `bin/rlisp.support.layer`, `bin/rlisp.eval.layer`, `bin/rlisp.stdlib.layer`, `bin/rlisp.layer`, `test-rlisp`, `dist`), `scripts/install.sh`, `scripts/dist-*`, `tools/builder/dist.sml`, `tests/runner/` (`cl*.sml`), `AGENTS.md` (documenting the Rune-only exception for `lib/language/lisp` and `src/rlisp`), `docs/architecture.md`, `docs/testing.md`, `docs/units.md`, `docs/lib/README.md`, and `docs/rlisp.md`.
- **Completely untouched:** `lib/compiler/core/mid.sml`, `lib/compiler/backend/low.sml`, `Lower`, `Regs`, `Stack`, `src/isa/`, `runtime/`, `lib/basis/`, `lib/unicode/`, `lib/rational/`, `lib/math/`, `lib/binary/`, `lib/collections/`, `lib/bdd/`, `lib/terminal/`, and all existing `.plan` files (`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`, `rhc.plan`, `rprolog.plan`, `rscheme.plan`, `runeffi.plan`).

### Recorded Common Lisp wishlist for `docs/plans/performance/ir-and-optimization.md` (not done here)

1. **Immediate sub-tagging & unboxed `Fixnum`/`Char`/`SingleFloat`/`DoubleFloat`/`Nil` (`Rep`, `Lower`, `LowShapes`, `masm.c`):** Eliminates heap boxing for CL fixnums, characters, and floats in tight numeric & `LOOP` kernels (`frpoly`, `fft`, `tak`, `puzzle`, `traverse`). *(Very high payoff for CL + Scheme + Prolog + SML.)*
2. **Recursive join points (`JoinRec`) & loop back-edge register allocation (`Mid`, `Regs`, `Stack`):** Turns ANSI CL `TAGBODY`/`GO` and `LOOP` blocks into zero-call register loops in Tier 2 JIT instead of local tail-recursive `Mid.Fun` dispatch loops. *(Very high payoff for CL + Scheme + Prolog + SML.)*
3. **Unboxed multi-value register returns across units (`Mid`, `Lower`, `Link`):** Returns `(primary, mv_count, v1, ...)` directly in VM registers without writing to the runtime `mv_buf` side-buffer for `VALUES`, `FLOOR`, `GETHASH`, and `SUBTYPEP`. *(High payoff for CL + Scheme + Prolog + `rhc`.)*
4. **Native IEEE-754 binary32 (`Real32`) VM primitives & JIT emitters (`src/isa/prims.sml`, `masm.c`):** Replaces pure-SML `BinaryFloat` rounding on `SINGLE-FLOAT` arithmetic with hardware `addss`/`mulss`/`divss` instructions (also fixing the existing `Real32` note in Rune's roadmap!). *(High payoff for CL `SINGLE-FLOAT` + Rune `Real32`.)*
5. **Polymorphic inline caches / hoisted immutable-wrapper loads & alias/effect annotations (`Mid`, `Lower`):** Lets `Mid` hoist CLOS `class_wrapper` obsolete checks and fixed-offset `slot-value` array loads out of loops, and hoist array/vector element-type dispatch out of `LOOP` / generic sequence loops. *(High payoff for CLOS/AMOP + SML + Scheme.)*
6. **Binary `Pickle` unit codecs + first-class multi-unit incremental linking (`UnitStore`, `MidCodec`):** Accelerates `COMPILE-FILE` and incremental `rlisp` project builds cleanly alongside `rscheme`, `rhc`, and `rprolog`.
7. **Future VM / GC tiers (for deferred CL extensions):** Multithreading in `docs/plans/concurrent-runtime/` (unlocking `bordeaux-threads`) and weak-reference / ephemeron GC support in `runtime/gc/` (unlocking `trivial-garbage` weak hash-tables & finalizers).

---

## Decisions

| Decision | Summary | Status |
|---|---|---|
| D1. Naming & directory layout | **`rlisp`** (`lib/language/lisp`, `src/rlisp`, `share/rlisp`, `rlisp.build`, `rlisp.plan`, `tests/cl/`); corrects draft's `rlist` typo | **Decided 2026-12-10** |
| D2. Dialect & strictness | Strict **ANSI Common Lisp** (ANSI INCITS 226-1994 / CLHS: all 26 chapters & 978 symbols) via `--language=ansi` (default & sole initial dialect), zero extension leakage when `--ext` is omitted | **Decided 2026-12-10** |
| D3. Target IR & Lisp Core IR | Dedicated direct-style **`ClCore`** IR (`ClCoreText`, `ClCoreLint`, direct-style `ClInterp` oracle) compiling to unchanged `Mid` (`lib/compiler/mid.build`, 1-line `friends` entry) | **Decided 2026-12-10** |
| D4. Control lowering to `Mid` | **100% Direct-Style `Mid`** (NO CPS!): local `BLOCK`/`TAGBODY` → `Mid.Join`/CFG; escaping `BLOCK`/`TAGBODY`/`CATCH`/`UNWIND-PROTECT` → `Mid.Handle`/`Mid.Raise`; non-unwinding `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` on native value stack | **Decided 2026-12-10** |
| D5. Packages, Symbols & `NIL` | Lisp-2 symbol cells with canonical `CL:NIL` duality (symbol + empty list + false + `NULL` class), shallow-bound dynamic `SPECIAL` value slots + unwind trail, full Ch 11 Packages with conflict restarts | **Decided 2026-12-10** |
| D6. Macroexpander & Readtables | Full programmable Readtables (`#S`, `#A`, `#P`, `#C`, `#=`, `##`, `#.`, `#+`/`#-`), `defmacro`/`macrolet`/`symbol-macrolet`/`compiler-macro`/`eval-when`, and all 10 CLHS §3.4 lambda-list kinds | **Decided 2026-12-10** |
| D7. Runtime `eval`/`compile` & split support layers | Split frozen SML layers (`bin/rlisp.support.layer` always linked + on-demand `bin/rlisp.eval.layer` for `EVAL`/`LOAD`/`COMPILE`/`COMPILE-FILE` + portable `.rlf` FASL); zero `Mid` or `rt_link` bundled in user `.rbc` | **Decided 2026-12-10** |
| D8. CLOS & AMOP depth | **Metaobject-first ANSI Chapter 7 CLOS PLUS full AMOP** (`RLISP-MOP` / `closer-mop`-compatible introspection & intercession behind `--ext=mop`), with standard-metaclass fast-path bypass | **Decided 2026-12-10** |
| D9. IEEE Float formats | **2 distinct IEEE float types** matching SBCL: `SHORT-FLOAT = SINGLE-FLOAT` (binary32 via `lib/binary` `BinaryFloat`) and `DOUBLE-FLOAT = LONG-FLOAT` (native binary64 `real`) | **Decided 2026-12-10** |
| D10. Type lattice (`SUBTYPEP`) | Baker's `SUBTYPEP` decision procedure with boolean `AND`/`OR`/`NOT` normalization backed by existing `lib/bdd`, exact 2-value `(subtype-p, certain-p)` | **Decided 2026-12-10** |
| D11. Per-unit `.rbu` stdlib & snapshots | Precompile `share/rlisp/` stdlib into individual `.rbu` units (**`bin/rlisp.stdlib.layer`**) + `UnitStore` `ClIface`/`ClStore` + `bin/rlisp.layer` snapshot, solving `rscheme` `E7`'s RSS cliff (< 300 MiB compile RSS) and verified byte-identical to `--whole` | **Decided 2026-12-10** |
| D12. Pretty printer & `FORMAT` | Full Waters XP Pretty Printer (Ch 22.2) + full ANSI `FORMAT` (Ch 22.3, all ~30 directives + `formatter` compiler macro) | **Decided 2026-12-10** |
| D13. Interactive REPL architecture | Built into `src/rlisp/repl/` (independent of Rune's SML REPL) over live `ClInterp` + `lib/terminal`, standard `*`/`**`/`***`/`+`/`/` vars, active-package prompt, non-colliding `,commands`, XDG paths (`~/.config/rlisp/init.lisp`, `~/.local/state/rlisp/history`) | **Decided 2026-12-10** |
| D14. Opt-in CL ecosystem extensions | Strictly behind `--ext=...` / `--extensions=modern`: `mop` (`RLISP-MOP`), `gray-streams` (`RLISP-GRAY`), `pln` (Package-Local Nicknames), `extensible-sequences` (`RLISP-SEQUENCE`), `os` (`RLISP-EXT`); `bordeaux-threads` & `trivial-garbage` weak refs explicitly deferred | **Decided 2026-12-10** |
| D15. Interactive Condition Debugger | Included in this roadmap: restart-driven debugger printing condition + numbered active restarts (`0: [ABORT]`, ...), frame/local inspection, eval-in-frame, `trace`/`untrace`, `step`, and `Ctrl-C` break menu | **Decided 2026-12-10** |
| D16. Differential oracles | Required installed: **`sbcl 2.2.9`** & **`clisp 2.49.93`** (`-ansi`); optional/recommended **`ecl`** gated via `Test.requires` | **Decided 2026-12-10** |
| D17. External conformance & benchmarks | `bin/rune-external clconf` running **Paul Dietz's `ansi-test`** (~21,700 tests, cleanly skipped via `Test.requires` when `--dir` is absent) and **Gabriel Common Lisp benchmarks** | **Decided 2026-12-10** |
| D18. Non-modification & host build rule | Zero edits to `Mid`, `Low`, `Lower`, `Regs`, `Stack`, `src/isa/`, `runtime/`, `lib/basis/`, existing `lib/*`, or existing `.plan` files; `lib/language/lisp` and `src/rlisp` are Rune-only (`rlisp.plan` in `RUNE_ONLY_PLANS`) | **Decided 2026-12-10** |
| D19. Local `BLOCK`/`TAGBODY` lowering | Hybrid direct-style: local `BLOCK`/`RETURN-FROM` → `Mid.Join`/`Mid.Jump`; local `TAGBODY`/`GO` → per-tag tail-recursive local `Mid.Fun` loop; escaping exits/`CATCH`/`UNWIND-PROTECT` → `Mid.Handle`/`Mid.Raise`; non-unwinding `HANDLER-BIND`/`SIGNAL` on native stack | **Settled 2026-12-10 (`E1`)** |
| D20. `ClVal` hot-path layout (`Fixnum`/`Cons`/`obj_id`) | Flat `Fixnum`/`SFloat`/`DFloat` directly on `cl_val`; `Cons` as 2-ref `(cl_val ref * cl_val ref)`; lazy `obj_id` side-table; `SINGLE-FLOAT` rounding via `real_to_single` (`Real32.fromLarge`), `BinaryFloat` for binary32 stream I/O | **Settled 2026-12-10 (`E2`)** |
| D21. Multiple-values return protocol | Primary `cl_val` return + global `(mv_count, mv_buf)` side-buffer (zero single-value overhead) paired with `ClOpt` MV fusion for known `multiple-value-bind`/`nth-value` sites | **Settled 2026-12-10 (`E3`)** |
| D22. `SPECIAL` binding & CLOS dispatch cache | Shallow-bound `sym.val ref` dynamic unwind trail for `SPECIAL` variables + 4-entry polymorphic class-wrapper inline cache (`PIC4`) with method-table fallback for CLOS generic functions | **Settled 2026-12-10 (`E4`)** |

---

## Experiments (`E1`–`E7`)

All experiments run on Linux x86-64 under `--heap-limit 536870912`, recording `--count` VM instructions, allocated bytes, object counts, GCs, peak RSS, and median wall times across `ClInterp`, `runevm` (Tiers 0/1/2), `runevm-stack`, `runeopt`, `sbcl 2.2.9`, and `clisp 2.49.93`:

- **`E1` (Direct-Style `BLOCK`/`TAGBODY` vs. `Mid.Handle` — settled `D19`, `tests/cl/experiments/results_e1_e4.txt`):**
  - Workload (`checksum=37507200000`, `-O2 == -O0 == stack == runeopt == sbcl == clisp`): `loop(20k)x50`, 4-deep nested `block` `x200k`, escaping `return-from` `x50k`, `unwind-protect` + `handler-bind`/`signal` `x50k`.
  - `e1_join_fun` (hybrid `Mid.Join`/`Mid.Jump` + per-tag `Mid.Fun` + `Mid.Handle` only for escape/unwind): **16.18 ms** Tier 2, **26.52M** ins, **13.60 MB**, **12 GCs** (`runevm-stack` 194.28 ms, `runeopt` 49.62 ms, `sbcl` 75.24 ms, `clisp` 73,614.62 ms).
  - `e1_fun_loop` (state-id `Mid.Fun` dispatch + `Mid.Fun` block continuations): 21.42 ms Tier 2, 41.68M ins (2.24x more loop ins than per-tag `Mid.Fun`s).
  - `e1_handle_all` (`Mid.Handle`/`Mid.Raise` for local blocks): 24.65 ms Tier 2, 39.68M ins, 26.40 MB, 25 GCs (nested `block` kernel **6.18x slower** and **3.58x more ins** than `Mid.Join`/`Mid.Jump`).
- **`E2` (`ClVal` Representation & Binary32 Rounding — settled `D20`, `tests/cl/experiments/results_e1_e4.txt`):**
  - Workload (`checksum=10007062312`, `-O2 == -O0 == stack == runeopt == sbcl == clisp`): `fib(30)`, `sumdf(100k)`, `sumsf(100k)`, `nrev(30)x1000`, `deriv x10000`, `eq-id 200k` (`sbcl` 190.79 ms, `clisp` 6,367.58 ms).
  - `e2_flat_lazy_ref` (flat `Fixnum`/`SFloat`/`DFloat`, 2-ref `Cons`, lazy `obj_id`, `real_to_single`): **54.64 ms** Tier 2, **76.33M** ins, **144.27 MB**, **137 GCs** (`runeopt` 154.58 ms).
  - `e2_flat_eager_ref`: 54.58 ms Tier 2, 86.04M ins (+12.7%), 155.19 MB (+10.92 MB, 147 GCs).
  - `e2_flat_eager_arr` (2-slot array `Cons`): 76.90 ms Tier 2, 92.50M ins (1.83x slower on `deriv` due to array allocation & bounds checks).
  - `e2_flat_bf32` (pure-SML `BinaryFloat` binary32 rounding): 74.43 ms Tier 2, 86.18M ins (`sumsf` takes **15.85 ms / 11.35M ins** vs. **7.37 ms / 1.50M ins** with `real_to_single` — settling `real_to_single` via `Real32.fromLarge` for arithmetic and `BinaryFloat` for binary32 I/O).
  - `e2_nested` (nested `Num(cl_real)` + 2-slot array): 136.30 ms Tier 2 (**2.49x slower**), 107.97M ins (+41.5%), 201.17 MB (+39.4%), 191 GCs.
- **`E3` (Multiple-Values Protocol — settled `D21`, `tests/cl/experiments/results_e1_e4.txt`):**
  - Workload (`checksum=107874357148`, `-O2 == -O0 == stack == runeopt == sbcl == clisp`): single-value `sum(200k)x5`, 2-value `floor x200k`, 2-value `gethash x200k`, 4-value `values4 x50k` (`sbcl` 118.57 ms, `clisp` 3,701.35 ms).
  - `e3_mv_carrier` (`MultiVal` vector): 31.29 ms Tier 2, 24.20M ins, 37.60 MB, 35 GCs.
  - `e3_mv_sidebuf` (primary `cl_val` + `(mv_count, mv_buf)`): **15.25 ms** Tier 2 (**2.05x faster**), 26.60M ins, **8.00 MB** (**-78.7% bytes**), **7 GCs**, 0 MV overhead on `sum1`.
  - `e3_mv_fused` (side-buffer + `ClOpt` MV fusion): **10.34 ms** Tier 2 (**3.03x faster**), **15.15M** ins, **1,712 B**, **0 GCs** (`runeopt` 28.24 ms).
- **`E4` (Dynamic `SPECIAL` & CLOS Dispatch Cache — settled `D22`, `tests/cl/experiments/results_e1_e4.txt`):**
  - Workload (`checksum=9500070`, `-O2 == -O0 == stack == runeopt == sbcl == clisp`): Gabriel `stak(18,12,6)x10` + CLOS 2-arg `collide` mono `x200k` + poly4 `x200k` (`sbcl` 162.98 ms, `clisp` 16,634.20 ms).
  - `e4_deep_mono1` (deep alist + 1-entry IC): 116.40 ms Tier 2, 293.59M ins, 70.67 MB, 67 GCs (`stak` 121.53 ms / 273.39M ins).
  - `e4_shallow_mono1` (shallow `sym.val ref` trail + 1-entry IC): 20.90 ms Tier 2, 35.94M ins, 9.60 MB, 9 GCs (`stak` **9.85 ms / 15.74M ins**, **17.4x fewer ins** & 0 `stak` alloc!).
  - `e4_shallow_pic4` (shallow trail + 4-entry PIC): **25.79 ms** Tier 2, **34.64M** ins, **9.60 MB**, **9 GCs** (`clos_poly4` ins **-15.9%** vs. 1-entry IC; `runevm-stack` 220.61 ms vs. 293.88 ms; `runeopt` **59.36 ms** vs. 87.51 ms).
- **`E5` (Three-Layer Packaging Footprint, Eval-Layer Gating & Startup Audit — `tests/cl/experiments/results_e5_e7.txt`):**
  - **Layer & artifact disk sizes (`bin/`):** `rlisp.rbc` **8.32 MB** (`8,320,093 B`); `rlisp.support.layer` **21.53 MB** (`registers` 12.84 MB / 229 units, `stack` 8.69 MB / 229 units); `rlisp.stdlib.layer` **128.52 MB** (`ifaces` 2.66 MB, `registers` 80.42 MB incl. `base.rbl` 24.55 MB & `base_eval.rbl` 27.33 MB, `stack` 45.44 MB incl. `base.rbl` 14.01 MB & `base_eval.rbl` 15.88 MB; 20 ANSI + 5 `ext` `.rbu` units); `rlisp.eval.layer` **3.84 MB** (`registers` 2.34 MB / 37 units, `stack` 1.50 MB / 37 units); warm `rlisp.layer` **279.56 MB**.
  - **Eval-layer gating (`--no-stdlib` bare runtime):** `e5_noeval` links `support.layer` only cleanly with `--eval-support` absent (**3.14 MB** reg `.rbc`, **1.93 MB** stack `.rbc`, **19.51 MB** `runeopt` ELF; **58.94 ms** Tier 2 startup, `839k` ins, `1.40 MB` alloc); `e5_eval` properly rejects missing `eval.layer` and links `support + eval` when present (**5.35 MB** reg `.rbc`, **97.60 ms** Tier 2, `3.32M` ins, `5.47 MB` alloc).
  - **Full ANSI & Modern stdlib startup (`support.layer + stdlib.layer`):** `e5_noeval_ansi` links `25.00 MB` reg `.rbc` (`14.12 MB` stack `.rbc`, `193.38 MB` `runeopt` ELF) in **11.89 s** (`204,172 KiB` = **199.4 MiB** compile RSS) and initializes all 20 ANSI stdlib modules in **3.32 s** Tier 2 (`1,037.17M` ins, `2.14 GB` alloc / `63.07M` objs; Tier 0 `13.06 s`, Stack `14.23 s`, `runeopt` `6.55 s`; `e5_eval_ansi` `2.79 s` Tier 2 / `3.54 s` `runeopt`); `e5_modern` (`--extensions=modern`) links `33.40 MB` reg `.rbc` in `32.46 s` (`430,788 KiB` RSS) with `7.73 s` Tier 2 startup (`1,854.02M` ins, `3.77 GB` alloc).
- **`E6` (Gabriel Common Lisp Benchmarks — 20 ANSI CL Kernels, `tests/cl/experiments/results_e5_e7.txt`):**
  - All 20 kernels under `tests/cl/experiments/gabriel/*.lisp` (`--language=ansi -O1`, `--heap-limit 536870912`) match `.expected` and agree identically across all 9 engines (`ClInterp`, `runevm` Tiers 2/1/0, `runevm-stack`, `runeopt` native, `sbcl 2.2.9`, `clisp 2.49.93 -ansi`, `ecl 21.2.1`):

  | Benchmark | Result | `ClInterp` (ms) | Tier 2 (ms) | Tier 1 (ms) | Tier 0 (ms) | Stack (ms) | `runeopt` (ms) | `sbcl` (ms) | `clisp` (ms) | `ecl` (ms) | Tier 2 Ins (B) | Tier 2 Alloc (GB) |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|
  | `boyer` | `947` | 98,928.46 | 2,402.24 | 3,545.52 | 10,595.05 | 11,687.00 | 4,589.28 | 40.42 | 388.25 | 337.19 | 1.660B | 3.43 GB |
  | `browse` | `960` | 11,362.24 | 2,360.15 | 3,241.77 | 9,877.18 | 11,099.05 | 4,556.44 | 35.36 | 95.43 | 124.85 | 1.590B | 3.29 GB |
  | `clos_dispatch` | `25375` | 17,522.64 | 2,327.24 | 3,004.22 | 9,676.22 | 11,554.89 | 4,781.07 | 55.96 | 97.42 | 103.49 | 1.594B | 3.30 GB |
  | `ctak` | `35` | 9,630.19 | 1,719.77 | 2,110.99 | 7,286.84 | 7,591.44 | 3,024.46 | 18.18 | 229.97 | 253.98 | 1.110B | 2.27 GB |
  | `dderiv` | `86000` | 10,400.37 | 1,792.30 | 2,565.37 | 7,730.34 | 9,238.53 | 3,293.43 | 26.88 | 107.35 | 133.09 | 1.192B | 2.48 GB |
  | `deriv` | `86000` | 10,737.80 | 1,689.64 | 2,399.98 | 8,608.18 | 8,233.43 | 3,143.01 | 21.28 | 102.74 | 130.72 | 1.190B | 2.48 GB |
  | `destructive` | `980` | 9,027.77 | 1,644.35 | 2,027.41 | 6,892.13 | 7,629.61 | 2,945.09 | 51.18 | 152.16 | 113.27 | 1.092B | 2.24 GB |
  | `div2` | `200000` | 9,636.67 | 1,587.04 | 2,033.93 | 7,080.05 | 7,698.08 | 3,008.40 | 22.48 | 180.06 | 137.27 | 1.088B | 2.22 GB |
  | `fft` | `4609` | 14,841.98 | 3,500.88 | 4,856.53 | 17,288.91 | 18,033.88 | 7,103.63 | 93.49 | 63.66 | 103.51 | 2.653B | 5.50 GB |
  | `format_bench` | `1430` | 13,135.82 | 2,642.30 | 3,593.57 | 11,721.80 | 12,943.02 | 4,803.51 | 20.30 | 47.72 | 96.52 | 1.908B | 3.88 GB |
  | `fprint` | `1` | 13,143.35 | 2,630.19 | 3,647.51 | 12,053.34 | 13,234.85 | 5,012.58 | 18.82 | 57.65 | 105.04 | 1.931B | 3.94 GB |
  | `fread` | `1194` | 30,508.07 | 7,840.45 | 12,034.69 | 41,213.17 | 49,584.03 | 16,554.18 | 19.52 | 58.40 | 101.17 | 6.828B | 13.70 GB |
  | `frpoly` | `286` | 8,852.24 | 1,595.17 | 2,357.71 | 6,676.13 | 7,439.42 | 2,966.80 | 30.54 | 82.00 | 111.84 | 1.062B | 2.19 GB |
  | `puzzle` | `57` | 10,527.30 | 2,309.61 | 3,214.15 | 10,602.14 | 14,249.55 | 4,531.59 | 35.16 | 57.64 | 122.34 | 1.818B | 3.77 GB |
  | `stak` | `70` | 11,042.34 | 1,914.90 | 2,518.36 | 8,866.59 | 9,947.49 | 3,959.43 | 21.69 | 365.38 | 189.25 | 1.440B | 2.72 GB |
  | `tak` | `140` | 10,766.34 | 1,635.58 | 2,317.82 | 7,915.68 | 9,584.22 | 3,149.65 | 21.94 | 556.25 | 579.15 | 1.227B | 2.45 GB |
  | `takl` | `35` | 12,112.16 | 1,735.64 | 2,401.72 | 8,452.06 | 9,524.40 | 3,571.69 | 30.81 | 1,315.24 | 737.77 | 1.409B | 2.73 GB |
  | `takr` | `70` | 16,707.55 | 1,823.38 | 2,490.29 | 7,293.13 | 8,114.53 | 3,160.23 | 142.21 | 438.29 | 343.99 | 1.133B | 2.30 GB |
  | `traverse` | `80` | 9,914.72 | 2,203.73 | 3,027.37 | 10,021.02 | 10,932.51 | 4,206.18 | 77.57 | 57.72 | 99.59 | 1.595B | 3.29 GB |
  | `triang` | `270` | 10,330.63 | 2,381.31 | 3,524.56 | 11,375.15 | 12,972.04 | 5,130.41 | 50.44 | 75.38 | 144.94 | 1.845B | 3.82 GB |

  - Note: ~`1.037B` instructions (`2.14 GB` alloc) of each run's total is full ANSI stdlib startup (`E5`); pure kernel instruction deltas range from `+25M` (`frpoly`) / `+51M` (`div2`) / `+190M` (`tak`) up to `+1.62B` (`fft`) and `+5.79B` (`fread`), isolating `*%array-meta*` `aref`/`svref` hash lookups (`307–509 µs/op` in `fft`/`puzzle`/`triang`/`traverse`) and Lisp-level reader/CLOS/`FORMAT` dispatch (`fread`, `clos_dispatch`, `format_bench`) as the top post-roadmap optimization targets.
- **`E7` (Per-Unit `.rbu` Stdlib, Separate Compilation & `< 300 MiB` Compile RSS — `tests/cl/experiments/results_e5_e7.txt`):**
  - **`E7A-ANSI` (`e7_proj` 5-file `DEFPACKAGE`/macro/CLOS/MV project, `--language=ansi`):**
    - `--whole`: `45.11 s`, **864,796 KiB** (`844.5 MiB` RSS), `15.00B` ins, `compiled=21 cached=0`, `.rbc = 25,179,349 B`.
    - `cold (no stdlib/snap)`: `47.90 s`, **935,420 KiB** (`913.5 MiB` RSS), `16.24B` ins, `compiled=21 cached=0`.
    - **`stdlib+snap+cold` (`bin/rlisp.stdlib.layer` + `bin/rlisp.layer`):** `17.53 s`, **219,088 KiB** (**214.0 MiB < 300 MiB PASS**, **4.27x lower RSS** than `cold`!), `7.82B` ins, `compiled=1 cached=20`.
    - **`warm` (all cached):** **4.74 s** (**9.5x faster** than `--whole`!), **202,724 KiB** (`198.0 MiB` RSS), `1.61B` ins, `compiled=0 cached=22`.
    - **Incremental single-file edit (`02_math.lisp`):** `16.27 s`, **217,396 KiB** (`212.3 MiB < 300 MiB PASS`), `compiled=1 cached=20` (only `main` re-expanded/linked); **exact `.rbc` byte-identity verified** across `--whole == cold == stdlib+snap == warm` and `incr == incr_whole` (`e7_proj=1296 -> 1426`).
  - **`E7B-MODERN` (`e7_modern`, `--extensions=modern` loading all 5 `ext` modules + `EVAL`):** `--whole` `109.74 s` / `1,180,460 KiB` (`1.15 GiB`), `cold` `84.07 s` / `1,215,432 KiB` (`1.19 GiB`) → `stdlib+snap+cold` `40.01 s` / `455,108 KiB` (`-62.6%` RSS, loading 5 `ext_*.rbu`/`.cli` tail units on top of ANSI `base.rbl`) → `warm` **5.46 s** (**20.1x faster** than `--whole`!) / **297,788 KiB** (`290.8 MiB`), with exact `.rbc` byte-identity (`33,422,275 B`, `e7_modern=1304 -> 2544`).
- **External Runner (`bin/rune-external clconf`, `M33`):**
  - `conformance-audit`: **PASS** (`1024` rows pinned to `tests/cl/` suites, `cl.sym=978`, `Supported=1024`, `Deferred=0`, `Planned=0`, `14` readings, `0` intentional standard deviations in `deviations.tsv`).
  - `bench-gabriel`: **PASS** (`20` benchmarks, `mode=compiled`, matching `.expected` and `sbcl`/`clisp` checksums).
  - Differential oracles (`mode=compiled`): **PASS** `oracle-ansi-diff` (`3` files vs `sbcl+clisp`), **PASS** `oracle-clos-diff` (`3` files vs `sbcl+clisp`), **PASS** `oracle-mop-diff` (`3` files vs `sbcl`), **PASS** `oracle-ext-diff` (`4` files vs `sbcl`), and **PASS** `oracle-ecl-diff` (`2` files vs `ecl`).
  - **Paul Dietz `ansi-test` (`corpus/ansi-test`, cloned from `https://gitlab.common-lisp.net/ansi-test/ansi-test.git`):** Exercised via sharded parallel `bin/rune-external clconf --only=ansi-test --dir corpus/ansi-test --mode compiled` (104 isolated shards across all 24 chapters, `--jobs 12`, `--heap-limit 536870912`, zero writes into `corpus/ansi-test`; pass `--dir ""` to skip during quick conformance/oracle/Gabriel checks). Completes in **14m38s** with **0 crashes/OOMs/timeouts**, **0 unexpected failures**, **21,934 passing** out of **21,945** loaded tests, and **11** verified reading exclusions (`tests/cl/readings.md` `R11`–`R13`: 8 `:NO-FLOATING-POINT-UNDERFLOW-BY-DEFAULT`, 2 `:MAKE-CONDITION-WITH-COMPOUND-NAME`, 1 expected failure `SUBTYPEP-COMPLEX.8`; all 56 `(ARRAY NIL)` / `:NIL-VECTORS-ARE-STRINGS` tests pass per `R14`).

---

## Milestones and gates

### Gate G0 — Design Sign-Off (`done 2026-12-10`)

- **M0:** Author `docs/plans/language/lisp.md` with all owner decisions (`D1`–`D18`), experimental tuning plan (`D19`–`D22`, `E1`–`E7`), 26-chapter / 978-symbol ANSI CL + AMOP + modern-extension map, 100% direct-style `Mid` lowering, per-unit `.rbu` stdlib architecture, restart-driven REPL/debugger design, `ir-and-optimization.md` wishlist, and `M1`–`M33`.

### Gate G1 — Conformance Scaffold, Oracle Harness & Direct-Style Experiments (`M1`–`M2`)

- **M1 (Conformance scaffold & oracle harness):** Seed `tests/cl/conformance.tsv` with all 26 ANSI CL chapters, all 978 `COMMON-LISP` symbols, and extension rows (`mop`, `gray-streams`, `pln`, `extensible-sequences`, `os`), plus `tests/cl/deviations.tsv` and `tests/cl/readings.md`. Build differential oracle runner against `sbcl 2.2.9`, `clisp 2.49.93 -ansi`, and `Test.requires`-gated `ecl`.
- **M2 (Direct-style `Mid` experiments `E1`–`E4` — `done 2026-12-10`):** Ran 14 hand-lowered `Mid` microbenchmarks in `tests/cl/experiments/` (`--lint=2`, `-O2 == -O0 == stack == runeopt == sbcl == clisp`), settling `D19`–`D22` (`tests/cl/experiments/results_e1_e4.txt`).

### Gate G2 — Vertical Direct-Style Compiler Slice (`M3`–`M10`)

- **M3 (Symbols & Packages — `pkg.build`):** Canonical `CL:NIL` duality, Lisp-2 symbol cells (shallow dynamic value slot, function slot, plist, package, constant/special flags), `CL`/`CL-USER`/`KEYWORD` packages, `DEFPACKAGE`, `IN-PACKAGE`, `INTERN`/`UNINTERN`/`FIND-SYMBOL`/`EXPORT`/`IMPORT`/`SHADOW`/`SHADOWING-IMPORT`/`USE-PACKAGE`, exact `PACKAGE-ERROR` conflict detection with restart hooks.
- **M4 (Programmable Reader, Readtables & Base Printer — `syntax.build`):** Full CLHS Ch 2/23 readtable engine (`:upcase`/`:downcase`/`:preserve`/`:invert`, macro & dispatch-macro chars, `\` and `|...|` escapes, `#S`, `#A`, `#P`, `#C`, `#=`, `##`, `#.`, `#+`/`#-`, `#|...|#`, exact numeric syntax with `s`/`f`/`d`/`l`/`e` markers), span-preserving reader AST, and `*print-circle*`-aware base printer.
- **M5 (Macroexpander — `expand.build`):** All 10 CLHS §3.4 lambda-list kinds, `defmacro`, `macrolet`, `symbol-macrolet`, `define-compiler-macro`, `eval-when` (`:compile-toplevel`/`:load-toplevel`/`:execute`), declaration tracking (`special`, `inline`, `notinline`, `ftype`, `ignore`, `optimize`), and `ClExpandLint`.
- **M6 (`ClCore` IR & `ClInterp` Reference Oracle — `core.build`):** Direct-style `ClCore` IR (14 core nodes covering all 25 ANSI special operators), `ClCoreText` round-trip codec, `ClCoreLint` (with fault-injection mutants), and direct-style `ClInterp` oracle supporting `BLOCK`/`RETURN-FROM`, `TAGBODY`/`GO`, `CATCH`/`THROW`, `UNWIND-PROTECT`, `SPECIAL`/`PROGV`, multiple values, non-unwinding `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL`, and expand-time `DEFMACRO` execution.
- **M7 (Core Runtime & `bin/rlisp.support.layer` — `runtime.build`):** `ClVal`, 2-format IEEE float + exact numeric tower (`Fixnum`, GMP `Bignum`, `lib/rational` `Rat`, binary32 `SFloat` via `lib/binary` `BinaryFloat`, binary64 `DFloat`, canonical `Complex` via `lib/math`), shallow dynamic `SPECIAL` trail, MV side-buffer, array/bit-vector/hashtable/condition/stream/pathname runtime structs, precompiled `bin/rlisp.support.layer` (`registers` + `stack`) with `support.abi` + `tests/cl/abi/support_abi.sml` cross-unit verifier.
- **M8 (`ClOpt`, Direct-Style `ClToMid` & Per-Unit `.rbu` Pipeline — `lower.build`):** Escape analysis on `BLOCK`/`TAGBODY`, assignment conversion, MV fusion, known-call / primitive inlining, direct-style `Mid.program` builder (`Mid.Join` local exits, `Mid.Handle`/`Mid.Raise` escaping exits/`CATCH`/`UNWIND-PROTECT`, native-stack `HANDLER-BIND`/`SIGNAL`), and per-unit `.rbu` emission via `Link.unitCode`. Gate check: `tak`, `stak`, escaping `return-from`/`go`, `catch`/`throw`, `unwind-protect`, `values`, and non-unwinding `handler-bind`/`restart-case` agree identically across `ClInterp`, `runevm` (Tiers 0/1/2, `--jit-stress`, `--deopt-stress`), `runevm-stack`, and `runeopt`.
- **M9 (`rlisp` CLI Driver):** `src/rlisp/`, `rlisp.build`, `rlisp.plan` (`RUNE_ONLY_PLANS`), 1-line `friends` edit in `lib/compiler/library.build`, `Makefile` `make rlisp` + `bin/rlisp` launcher, all CLI options.
- **M10 (On-Demand Eval/Compile Layer — `bin/rlisp.eval.layer`):** Precompile reader + packages + expander + `ClCore` + `.rlf` FASL + `ClInterp` into delta-filtered `bin/rlisp.eval.layer`, linked automatically only when `EVAL`/`LOAD`/`COMPILE`/`COMPILE-FILE`/`#.` is reachable; verify lean non-eval `.rbc` and seamless cross-boundary `funcall`/`handler-bind`/`unwind-protect` between compiled and `eval`'d/`compile`'d functions.

### Gate G3 — Core Data, Control, Types & Macros (`M11`–`M15`)

- **M11 (Ch 5 Data & Control Flow):** Full generalized `SETF` machinery (`setf`, `psetf`, `shiftf`, `rotatef`, `incf`, `decf`, `push`, `pushnew`, `pop`, `remf`, `get-setf-expansion`, `defsetf` short & long, `define-setf-expander`, `define-modify-macro`, `(defun (setf name) ...)`), `destructuring-bind`, `cond`/`case`/`do`/`do*`/`dotimes`/`dolist`/`prog`/`prog*`/`multiple-value-*`.
- **M12 (Ch 4 Full Type Specifier Engine):** Complete `TYPEP`, Baker's `SUBTYPEP` decision procedure normalized via `lib/bdd` (handling intervals, `MEMBER`/`EQL`/`SATISFIES`/`AND`/`OR`/`NOT`, arrays, `CONS`, `VALUES`, `FUNCTION`, and CLOS classes with exact `(subtype-p, certain-p)`), `TYPE-OF`, `COERCE`, `DEFTYPE`.
- **M13 (Ch 6 Full Extended `LOOP`):** Complete ANSI Chapter 6 `LOOP` compiler in `share/rlisp/ansi/loop.lisp` (all `for`/`as` iteration drivers, destructuring, `of-type`, accumulations + `into`, conditionals, `initially`/`finally`/`named`/`return`, `always`/`never`/`thereis`).
- **M14 (Ch 12–14 & 16 Numbers, Chars, Strings & Conses):** Complete ANSI numeric functions (2-format IEEE float contagion, `ldb`/`dpb`/`boole`, 2-value `floor`/`truncate`/`round`/`ceiling`, complex branch cuts, `random`), full Unicode characters & strings (`lib/unicode` `CodePoint` + `CaseFold`), all list/tree/set/alist/plist/mapping operations.
- **M15 (Ch 15, 17 & 18 Arrays, Sequences & Hash Tables):** Multi-dimensional adjustable/displaced/fill-pointer arrays, packed bit-vectors & all 16 `bit-*` ops, all generic sequence functions with full keyword semantics (`:from-end`, `:test`, `:test-not`, `:start`, `:end`, `:key`, `:count`), and GC-safe `eq`/`eql`/`equal`/`equalp` hash tables (`sxhash`, `with-hash-table-iterator`).

### Gate G4 — `DEFSTRUCT`, Metaobject-First CLOS + Full AMOP & Conditions (`M16`–`M20`)

- **M16 (Ch 8 `DEFSTRUCT`):** Full `defstruct` (`:include`, BOA constructors, `:type list`/`vector`, `:initial-offset`, `:named`, `:read-only`, `:print-function`/`:print-object`, `copy-structure`, `#S(...)` reader/printer, `structure-class` / `structure-object` integration).
- **M17 (Ch 7 CLOS Part 1 — Metaobject-First Bootstrap):** `standard-object`, `standard-class`, `built-in-class`, `structure-class`, `funcallable-standard-object`/`class`, `defclass`, multiple inheritance, CL topological CPL (`lib/collections` `Graph`), `:instance`/`:class` slots, default initargs, `make-instance`/`allocate-instance`/`initialize-instance`/`reinitialize-instance`/`shared-initialize`, `slot-value`/`slot-boundp`/`slot-makunbound`/`slot-exists-p`, `with-slots`/`with-accessors`, `class-of`/`find-class`.
- **M18 (Ch 7 CLOS Part 2 — Generic Functions, Method Combinations & Dynamic Redefinition):** `defgeneric`, `defmethod`, multi-method dispatch + polymorphic inline class-wrapper cache, `eql` specializers, standard & user `define-method-combination` (short & long; all 10 standard combinations), `:before`/`:after`/`:around`/`call-next-method`/`next-method-p`, `no-applicable-method`/`no-next-method`, `change-class` + `update-instance-for-different-class`, `make-instances-obsolete` + lazy wrapper-triggered `update-instance-for-redefined-class`.
- **M19 (Full AMOP — `--ext=mop`, `RLISP-MOP` / `closer-mop` Parity):** Expose the metaobject layer cleanly behind `--ext=mop` (zero strict-ANSI leakage): complete AMOP Ch 5–6 introspection (`class-*`, `slot-definition-*`, `generic-function-*`, `method-*`, `specializer-*`, `intern-eql-specializer`, `set-funcallable-instance-function`) and intercession (`validate-superclass`, `finalize-inheritance`, `compute-class-precedence-list`, `compute-slots`, `compute-effective-slot-definition`, `direct-slot-definition-class`, `effective-slot-definition-class`, `compute-default-initargs`, `slot-value-using-class` & friends, `ensure-class`/`generic-function-using-class`, `compute-discriminating-function`, `compute-applicable-methods-using-classes`, `compute-effective-method`, `make-method-lambda`, dependent protocol), verified with classic AMOP metaclass tests (counted/logged/abstract/singleton/persistent metaclasses) differentially against `sbcl` `SB-MOP`.
- **M20 (Ch 9 Conditions & Interactive Restarts):** Full ~50-class condition hierarchy (`define-condition`, multiple inheritance, `simple-condition` format control/args), `signal`/`error`/`cerror`/`warn`, non-unwinding `handler-bind`, `handler-case`, `ignore-errors`, `restart-bind`, `restart-case`, `with-simple-restart`, `with-condition-restarts`, `compute-restarts`/`find-restart`/`invoke-restart`/`invoke-restart-interactively`, `abort`/`continue`/`muffle-warning`/`store-value`/`use-value`, `assert`, `check-type`, `ecase`/`ccase`/`etypecase`/`ctypecase`, `break`, `invoke-debugger`, `*debugger-hook*`, `*break-on-signals*`.

### Gate G5 — Pathnames, Streams, XP Pretty Printer & `FORMAT` (`M21`–`M24`)

- **M21 (Ch 19 & 20 Pathnames, Logical Pathnames & Filesystem):** Structured pathnames, `parse-namestring`/`merge-pathnames`/`enough-namestring`, wildcard matching & `translate-pathname`, full logical pathnames (`logical-pathname-translations`, `translate-logical-pathname`), `probe-file`, `truename`, `directory`, `ensure-directories-exist`, `rename-file`, `delete-file`, `file-author`, `file-write-date`, `file-length`, `file-position`.
- **M22 (Ch 21 All 7 ANSI Stream Classes):** File streams (UTF-8 text & binary `(unsigned-byte N)`/`(signed-byte N)`), string streams, synonym streams, broadcast streams, concatenated streams, two-way streams, echo streams, plus all Ch 21 read/write/sequence/open/close operations.
- **M23 (Ch 22.1–22.2 Printer & Waters XP Pretty Printer):** All `*print-*` control variables, `print-object`, `print-unreadable-object`, `*print-circle*` `#n=`/`##`, `with-standard-io-syntax`, and full Waters XP Pretty Printer (`pprint-logical-block`, `pprint-newline`/`indent`/`tab`, `pprint-fill`/`linear`/`tabular`, `pprint-pop`/`exit-if-list-exhausted`, `*print-pprint-dispatch*`, `set-pprint-dispatch`).
- **M24 (Ch 22.3 Full ANSI `FORMAT`):** Every CLHS §22.3 directive (`~C`, `~%`, `~&`, `~|`, `~~`, `~R` cardinal/ordinal/Roman/radix, `~D`/`~B`/`~O`/`~X`, `~F`/`~E`/`~G`/`~$`, `~A`/`~S`/`~W`, `~_`, `~<...~>` justification and XP logical blocks, `~I`, `~/fn/`, `~T`, `~*`, `~[...~]`, `~{...~}`, `~?`, `~(...~)`, `~P`, `~^`, `~<newline>`) + `formatter` macro, differentially verified against SBCL and CLISP.

### Gate G6 — Environment, Per-Unit `.rbu` Stdlib, Modern Extensions & 978-Symbol Conformance Sweep (`M25`–`M28`)

- **M25 (Ch 24 & 25 System Construction & Environment):** `compile-file` (`.rlf` FASL + `load-time-value` + `*compile-file-pathname*`), `with-compilation-unit`, `provide`/`require`, `describe`/`describe-object`, `documentation`, `disassemble` (printing `ClCoreText`/`Mid`), `dribble`, `room`, `ed`, universal/decoded/internal time, `sleep`, `lisp-implementation-*`/`machine-*`/`software-*`, `user-homedir-pathname`.
- **M26 (Per-Unit `.rbu` `bin/rlisp.stdlib.layer`, `UnitStore` & `bin/rlisp.layer`):** Compile every `share/rlisp/` module into its own `.rbu` unit (`registers` + `stack`) in `bin/rlisp.stdlib.layer`, implement `ClIface`/`ClStore` over Rune's `UnitStore` and precompiled `bin/rlisp.layer` snapshot, verify `--verify-store`, cache-mutation tests, `--whole` byte-identity, and **peak user-compile RSS < 300 MiB**.
- **M27 (Opt-In Modern CL Extensions — `share/rlisp/ext/`):** Implement `--ext=gray-streams` (`RLISP-GRAY` integrated with all Ch 21 ops & XP pprint), `--ext=pln` (Package-Local Nicknames in `defpackage` + package API), `--ext=extensible-sequences` (`RLISP-SEQUENCE` integrated with all Ch 17 generic sequence ops), `--ext=os` (`RLISP-EXT`), and `--extensions=modern` umbrella (combining all 5 with `M19` `--ext=mop`). Verify zero leakage in strict `--language=ansi` mode and differential tests vs. `sbcl` (which natively supports all 5!).
- **M28 (Full 26-Chapter / 978-Symbol ANSI Conformance Sweep):** Drive every row of `tests/cl/conformance.tsv` (all 26 chapters, 978 `CL` symbols, AMOP, and opt-in extensions) to `Supported`; run full differential suites against `sbcl 2.2.9`, `clisp 2.49.93 -ansi`, and optional `ecl`, plus Paul Dietz's `ansi-test` harness.

### Gate G7 — Interactive REPL & Restart-Driven Condition Debugger (`M29`–`M31`)

- **M29 (Interactive REPL Shell — `src/rlisp/repl/`):** Build the full REPL over live `ClInterp` + `lib/terminal` (`LineEdit`, `TerminalSession`, `History`) + `lib/pretty` + `Color`: auto-entry & `-i`/`--repl`, separate XDG init/history, readtable-aware multi-line completeness scanner, CL syntax highlighting, package-aware Tab completion (`pkg:sym`, `:kw`, files, `,commands`) & inline hints, standard CL REPL variables (`*`/`**`/`***`, `+`/`++`/`+++`, `/`/`//`/`///`, `-`), XP/`*print-circle*` multi-value printing, and `,commands`.
- **M30 (Restart-Driven Condition Debugger):** Implement the interactive condition debugger triggered by `invoke-debugger` / `break` / `Ctrl-C`: prints condition report + numbered active restarts (`0: [ABORT]`, `1: [CONTINUE]`, ...), supports direct restart selection (`,restart N`, `,0`, `,abort`, `,continue`), stack inspection (`,bt`, `,up`, `,down`, `,frame`, `,locals`), `,eval EXPR` in the selected stack frame, `trace`/`untrace` with indented call/return logging, interactive `step`, and `Ctrl-C` break menu via `Runtime.catchInterrupt` + `LineEdit.readKey`.
- **M31 (REPL & Debugger Test Suites):** Add headless `Emulator` tests (`tests/cl/repl/repl_emulator.sml`), scripted transcript tests (`tests/cl/repl/repl_transcript.sml`), and PTY tests (`tests/cl/repl/repl_pty.sml`) covering multi-line editing, package-aware completion, `*`/`**`/`+`/`/` history, interactive restart recovery (e.g., `use-value` / `continue` inside `cerror` & `restart-case`), `trace`, `step`, and `Ctrl-C` menus.

### Gate G8 — Benchmarks, External Runner, Docs, Packaging & Retirement (`M32`–`M33`)

- **M32 (Experiments `E5`–`E7`, Gabriel Benchmarks & Wishlist):** Run `E5`–`E7` and the Gabriel Common Lisp benchmark suite vs. `sbcl 2.2.9` and `clisp 2.49.93`; record all measured tables in this roadmap and append the measured Common Lisp wishlist section to `docs/plans/performance/ir-and-optimization.md`.
- **M33 (External Runner, Docs, Packaging & Release Gate — `done 2026-12-16`):** Added `bin/rune-external clconf` (`tests/runner/clconf.sml`: Paul Dietz `ansi-test` runner + Gabriel benchmarks + differential oracle checks); wrote `docs/rlisp.md`, generated `docs/lib/language/lisp/*`, and updated `docs/{architecture,testing,units,lib/README}.md` and `AGENTS.md`; wired `bin/rlisp`, `share/rlisp`, and `bin/rlisp.{support,stdlib,eval,}.layer` into `Makefile`, `make install`, `make dist`, `installchecks.sml`, `distchecks.sml`, and `scenariojobs.sml`; verified `make plans`, `make check-docs`, `lib/language/lisp/*`, `make test-install`, `make test-dist`, and `make test-rlisp`.

---

## Testing, verification, conformance, and oracles

Five complementary verification tiers—mirroring `rhc`, `rprolog`, and `rscheme`:

1. **Tier 1 — In-tree SML unit & QuickCheck suites (`tests/cl/unit/`):**
   - Package conflict/resolution tests, programmable readtable & `#=`/`##` round-trips, all 10 lambda-list parser tests, `ClExpandLint` & `ClCoreLint` fault-injection mutants, Baker/BDD `SUBTYPEP` QuickCheck lattice laws (reflexivity, transitivity, De Morgan, interval consistency), 2-format IEEE float + numeric tower laws, `support_abi` cross-unit representation tests, and `ClStore` cache-mutation + RSS tests.
2. **Tier 2 — 26-chapter / 978-symbol ANSI conformance table (`tests/cl/conformance.tsv`):**
   - Tracks every normative clause and all 978 `COMMON-LISP` symbols plus AMOP & opt-in extension rows. Every `Supported` row names pinned tests; any departure requires a documented ground (`wrong`, `contradictory`, `ambiguous`) in `tests/cl/deviations.tsv` and analysis in `tests/cl/readings.md`.
3. **Tier 3 — Internal multi-engine, optimization & separate-compilation equivalence:**
   - For every test in `tests/cl/`: `ClInterp` output == compiled `runevm` (Tiers 0, 1, 2, `--jit-stress`, `--deopt-stress`) == `runevm-stack` == `runeopt`, `-O0` == `-O2`, and `--whole` == separate compilation against `bin/rlisp.stdlib.layer` + `bin/rlisp.layer` (byte-identical `.rbc`).
4. **Tier 4 — Live differential oracles:**
   - **Required installed:** **`sbcl 2.2.9`** (native ANSI CL + `SB-MOP` + Gray streams + PLN + extensible sequences) and **`clisp 2.49.93`** (`-ansi`, independent bytecode ANSI CL).
   - **Recommended optional (`Test.requires`):** **`ecl`** as a third independent ANSI CL oracle (cleanly skipped with install instructions if absent).
5. **Tier 5 — External conformance & benchmark corpora (`bin/rune-external clconf`) & REPL suites:**
   - **Paul Dietz's `ansi-test`** (~21,700 ANSI CL conformance tests via `--dir DIR`, cleanly skipped via `Test.requires` when absent), AMOP / `closer-mop` compatibility test suite, and the **Gabriel Common Lisp benchmark suite**; plus headless `Emulator`, transcript, and PTY suites in `tests/cl/repl/`.

---

## Risks and mitigations

| Risk | Severity | Mitigation |
|---|---|---|
| **978-symbol stdlib compile-time RSS / speed blowup (lesson from `rscheme` `E7`)** | High | Precompile every `share/rlisp/` module into individual `.rbu` units in `bin/rlisp.stdlib.layer` linked via `Link.unitCode` (`D11`, `M26`), enforcing `< 300 MiB` compile RSS on user `.lisp` builds in `E7`. |
| **CLOS + AMOP metaobject circularity during bootstrap & dispatch overhead** | High | Follow Closette/SICL bootstrap ordering (`M17`–`M19`) with standard-metaclass fast-path bypass (fixed-offset slot array + polymorphic class-wrapper dispatch cache, tuned in `E4`), falling back to `slot-value-using-class` / `compute-discriminating-function` only for custom metaclasses. |
| **Subtle `SUBTYPEP` lattice bugs caught by Dietz `ansi-test`** | High | Implement Baker's `SUBTYPEP` decision procedure over disjoint atomic domains + Rune's existing `lib/bdd` for boolean `AND`/`OR`/`NOT` normalization (`M12`), tested with QuickCheck lattice laws and differentially against SBCL & CLISP. |
| **Non-local exit (`RETURN-FROM`/`GO`/`THROW`) & `UNWIND-PROTECT` interaction with `SPECIAL` / `HANDLER-BIND` / `RESTART-BIND`** | High | Track dynamic `SPECIAL` trail marks, `handler_stack`, and `restart_stack` uniformly inside `UNWIND-PROTECT` / `Mid.Handle`, verify live extent on closed-over `RETURN-FROM`/`GO` (`CONTROL-ERROR`), and fuzz with randomized nested `unwind-protect` + `handler-bind` + `restart-case` tests across `ClInterp` and compiled `Mid`. |
| **`LOOP`, XP Pretty Printer & `FORMAT` specification corner cases** | Medium | Implement dedicated modular compilers (`loop.lisp`, `xp-pprint.lisp`, `format.lisp`) and run intensive differential suites against BOTH `sbcl 2.2.9` and `clisp 2.49.93 -ansi` plus the `ansi-test` `loop`/`printer`/`format` chapters. |
| **2-format IEEE float (`SINGLE-FLOAT` binary32) rounding overhead** | Medium | Measure `BinaryFloat` binary32 rounding overhead in `E2`, keep `DOUBLE-FLOAT` on native hardware binary64 `real`, and record native `Real32` VM ops in the `ir-and-optimization.md` wishlist. |
| **GC-moving invalidation of `EQ`/`EQL` hash tables & `*PRINT-CIRCLE*`** | Medium | Never hash raw heap addresses; use monotonic GC-safe `obj_id` (`D20`, `E2`) and verify under `make test-stress` and 32-bit/big-endian portability tests. |
| **`EVAL-WHEN` / `COMPILE-FILE` / `LOAD-TIME-VALUE` phase subtleties** | Medium | Implement exact CLHS §3.2.3.1 processing-mode matrix (`compile-time-too` vs. `not-compile-time`) in `ClExpand` (`M5`, `M25`) and verify multi-file macro-defining `compile-file` + `load` sequences differentially against SBCL and CLISP. |
