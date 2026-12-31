# Roadmap: `rscheme`, a Multi-Standard Scheme Compiler (IEEE 1178, R4RS, R5RS, R6RS, R7RS-small) and Interactive REPL/Debugger on Rune's Back End

**The owner decided this roadmap during the 2026-12-09 design interview. `rscheme` is a second-class Scheme compiler and interactive REPL/debugger built in the style of `rprolog` and `rhc` (no integration with Rune's LSP or SML REPL), with its front end, hygienic expander, Core IR, and runtime under `lib/language/scheme`, its CLI driver and interactive REPL/debugger under `src/rscheme`, and all Scheme standard libraries under `share/rscheme`. ANSI Common Lisp is explicitly deferred to its own separate future compiler and roadmap (`rcl`) rather than merged into `rscheme` (`D1`). `rscheme` supports five Scheme standards selectable via `--language=ieee|r4rs|r5rs|r6rs|r7rs-small` (defaulting to strict `r7rs-small`), covering full conformance for all five reports—including all 19 R6RS standard libraries and all 16 R7RS-small libraries—plus an opt-in 18-SRFI core bundle behind `--ext=...` (`D2`, `D12`). `rscheme` compiles through a dedicated `ScmCore` IR (with `ScmCoreText`, `ScmCoreLint`, and a CPS `ScmInterp` reference oracle) into Rune's unchanged `Mid` (`lib/compiler/mid.build`) via CPS conversion plus selective direct-style specialization for continuation-free procedures (`D3`, `D4`), linking compiled `.rbc` programs against split frozen Rune-only SML support layers (`bin/rscheme.support.layer`, plus `bin/rscheme.eval.layer` linked on demand when `eval`/`load` is used) over Rune's `Link.unitCode` machinery (`D7`). Full Unicode case folding and special casing are added directly to host-portable `lib/unicode`, and exact `rationalizeExact` is added to Rune-only `lib/rational` (`D8`, `D9`). Zero changes are made to `Mid`, `Low`, the bytecodes, or the VM; a full wishlist for `docs/plans/performance/ir-and-optimization.md` is recorded.**

- **Scheme-only (`rscheme`); ANSI Common Lisp deferred to its own roadmap (`D1`).** Scheme and ANSI Common Lisp diverge across nearly every compiler and runtime boundary—Lisp-1 vs. Lisp-2, distinct `#f`/`'()` vs. symbol/list/boolean `NIL`, mandatory TCO + multi-shot `call/cc` + `dynamic-wind` + `raise-continuable` vs. `block`/`tagbody`/`unwind-protect`/Conditions+Restarts, lexical hygienic macros & library modules vs. unhygienic `defmacro`/programmable readtables/reader-time packages, and CL's ~1,300-page / 978-symbol CLOS+LOOP+FORMAT specification. Keeping `rscheme` focused on the cohesive Scheme family avoids crippling either language's IR or runtime.
- **Full strict conformance across five standards + opt-in 18-SRFI bundle (`D2`, `D10`, `D12`).** `--language` selects `ieee` (IEEE Std 1178-1990), `r4rs`, `r5rs`, `r6rs` (Report + all 19 standard libraries), or `r7rs-small` (default; all 16 standard libraries). `#f` and `'()` are distinct in every mode (matching IEEE 1178 and R5RS–R7RS, and permitted by R4RS). R6RS `(rnrs ...)` and R7RS `(scheme ...)` namespaces are strictly segregated by `--language` (`D10`), sharing internal implementations under `share/rscheme/common/` without leaking across standards. An 18-SRFI core bundle (`1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151`) is available strictly behind `--ext=srfi` / `--ext=srfi-N` (`D12`).
- **`ScmCore` → CPS + selective direct-style twins → unchanged `Mid` (`D3`, `D4`).** `lib/compiler/mid.build` is already the verified second-language seam of `rhc` and `rprolog` (requiring only adding `../../rscheme.build` to `friends` in `lib/compiler/library.build`). Lowering general Scheme procedures to CPS `f(k, args...)` on `Mid` gives exact proper tail recursion (`TAILCALL`/`TAILCALLK`), first-class multi-shot `call/cc`, `dynamic-wind`, multiple return values, and non-unwinding `raise-continuable` with zero VM modifications—100% safe across Rune's copying GC, Tier 0/1/2 JIT, `runevm-stack`, and `runeopt`. Provably continuation-free / non-capturing procedures also receive direct-style twins on Rune's native value stack (`D4`), tuned by early microbenchmark experiments `E1`–`E4`.
- **Single Flatt sets-of-scopes hygienic expander + strict explicit R6RS phasing default (`D5`, `D6`).** One unified hygienic engine built on Flatt's sets-of-scopes (2016, with macro flip-scopes and use-site scopes) implements R5RS `syntax-rules`, R7RS `syntax-rules` (custom ellipsis, `_`, `syntax-error`), and full R6RS `syntax-case` (`quasisyntax`, `datum->syntax`, `bound-identifier=?`, `free-identifier=?`, `identifier-syntax`, `make-variable-transformer`), executing expand-time transformers in `ScmInterp`. In `--language=r6rs`, strict explicit phasing (`(for lib (meta N))`) is enforced by default (matching R6RS §7.2 and `plt-r6rs`), with `--phasing=implicit` opt-in for Chez/Guile-targeted libraries. Shipping a second permanent Dybvig `psyntax` expander (`--expander=flatt|dybvig`) was explicitly rejected because serializing two incompatible hygiene representations in `UnitStore`/`ScmIface`/`bin/rscheme.layer` doubles permanent compiler complexity for <0.5% underspecified edge-case divergence (`D5`).
- **Split frozen SML support layers for lean binaries and standards-compliant runtime `eval`/`load` (`D7`).** Every compiled Scheme `.rbc` links the lean core runtime (`bin/rscheme.support.layer`, precompiled from `lib/language/scheme/runtime` calling `lib/unicode`, `lib/rational`, `lib/math`, `lib/random`). Programs that import or reference `eval`, `load`, `environment`, or `interaction-environment` automatically link a second frozen layer (`bin/rscheme.eval.layer`: reader + Flatt expander + `ScmInterp`) sharing the exact same CPS calling convention, value layout, and dynamic winder/exception state—supporting full runtime macros and cross-boundary `call/cc` with zero `Mid` compiler or append-only `rt_link` bundled in user `.rbc` executables.
- **Reusable `lib/` upgrades (`D8`, `D9`).** Full Unicode 18.0.0 `CaseFolding.txt` (C+S+F) and `SpecialCasing.txt` (unconditional mappings + Greek `Final_Sigma`) are added as a host-portable `CaseFold` module in `lib/unicode` (generated by `bin/rune-generate unicode`, tested on all 6 SML hosts via `make test-lib-hosts` + `runedoc`), benefiting all of Rune. Exact `rationalizeExact : t * t -> t option` is added to Rune-only `lib/rational`. The Scheme full numeric tower (63-bit fixnums, GMP `IntInf` bignums, `lib/rational`, IEEE-754 binary64 flonums, and per-component exact/inexact rectangular complex over `lib/math`) lives in `lib/language/scheme/runtime`.
- **Full interactive REPL & Scheme debugger in `src/rscheme/repl/` (`D13`, `D14`).** Built directly into `rscheme` (independent of Rune's SML REPL) over a live `ScmInterp` session and Rune's `lib/terminal` (`LineEdit` with `readKey`, `TerminalSession`, `History`, `Emulator`) + `lib/pretty` + `Color`: auto-entry, `-i`/`--repl`, separate XDG config/history (`~/.config/rscheme/init.scm`, `~/.local/state/rscheme/history`), multi-line balanced-delimiter scanner, syntax highlighting, context-aware Tab completion, cyclic-datum pretty-printing, cross-prompt `call/cc`, non-colliding `,commands`, call/return `,trace`/`,untrace`, breakpoints, bounded tail-call trace ring buffer, `Ctrl-C` interrupt menu, and an exception/breakpoint debug sub-REPL (`,bt`, `,up`/`,down`, `,frame`, `,locals`, `,step`/`,next`/`,finish`/`,continue`, `,abort`).
- **Strong multi-implementation differential testing (`D15`, `D16`).** Required installed oracles: **Chez Scheme 9.5.8** (`chezscheme`, R6RS implicit phasing / `psyntax`), **Racket 8.10** (`plt-r5rs` + `plt-r6rs` explicit phasing / Flatt sets-of-scopes), and **GNU Guile 3.0.9** (`--r6rs` + `--r7rs`). **`chibi-scheme`** is wired via `Test.requires` as a recommended strict second R7RS-small oracle alongside Guile, and `bin/rune-external scmconf` runs Jaffer's `r4rstest`/`r5rstest`, the official PLT/Larceny R6RS test suite, Chibi's `r7rs-tests.scm`, and Clinger's `r7rs-benchmarks`.

This roadmap plans eleven tracks across eight hard gates (`G0`–`G7`):

- **U — Reusable `lib/` Upgrades:** Host-portable `lib/unicode` `CaseFold` (`CaseFolding.txt` + `SpecialCasing.txt`) and Rune-only `lib/rational` `rationalizeExact`.
- **T — Tests, Conformance & Oracles:** Five-standard clause table (`tests/scm/conformance.tsv`), `ScmInterp` vs. VM/JIT/AOT equivalence, live differential runners against `chezscheme`, `racket` (`plt-r5rs`/`plt-r6rs`), `guile`, and optional `chibi-scheme`, plus `bin/rune-external scmconf`.
- **F — Front End (`lib/language/scheme/syntax`):** Dialect-aware UTF-8 lexer, multi-standard datum reader (datum labels, `#!fold-case`, full numeric syntax, `#u8`/`#vu8`), span-preserving AST, and cycle-aware printer.
- **M — Hygienic Expander (`lib/language/scheme/expand`):** Flatt sets-of-scopes engine, R5RS/R7RS `syntax-rules`, full R6RS `syntax-case` + `quasisyntax` + `identifier-syntax`, phased binding tables (explicit default + `--phasing=implicit`), and `ScmExpandLint`.
- **B — Core IR, Optimizer & `Mid` Back End (`lib/language/scheme/{core,lower}`, `src/rscheme`):** `ScmCore`, assignment conversion, Waddell–Sarkar–Dybvig `letrec*` fixing, `ScmCoreText`, `ScmCoreLint`, `ScmInterp`, CPS + selective direct-style `ScmToMid`, split frozen support layers (`bin/rscheme.support.layer`, `bin/rscheme.eval.layer`), and CLI driver.
- **R — Core Runtime (`lib/language/scheme/runtime`):** `ScmVal` representation, full exact/inexact numeric tower, Adams–Dybvig cycle-safe `equal?`, `dynamic-wind` + exception-handler state, records, conditions, ports/transcoders, hash tables, enums, bytevectors.
- **L — Standard Libraries (`share/rscheme/{common,ieee,r4rs,r5rs,r7rs,r6rs}`):** Full IEEE 1178-1990, R4RS, R5RS, all 16 R7RS-small libraries, and all 19 R6RS standard libraries.
- **S — Separate Compilation & Snapshot:** `ScmIface` (incl. serialized Flatt syntax transformers & scope sets), `ScmStore` over `UnitStore`, `bin/rscheme.layer` snapshot, `--whole` byte-identity verification.
- **E — Opt-In 18-SRFI Bundle (`share/rscheme/srfi`):** SRFIs `1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151` strictly gated behind `--ext=...`.
- **I — Interactive REPL & Scheme Debugger (`src/rscheme/repl`):** Live `ScmInterp` REPL over `lib/terminal`, `,commands`, syntax highlighting, completion, `,trace`/breakpoints, bounded tail-call trace ring, `Ctrl-C` menu, debug sub-REPL, and `Emulator`/PTY test suites.
- **P — Experiments, Benchmarks & Retirement:** Experiments `E1`–`E7`, Clinger `r7rs-benchmarks` vs. Chez/Racket/Guile, `docs/rscheme.md`, `make dist`/`make install`, final `make check`.

What this roadmap rests on:

- **The codebase:** Direct audit of `lib/compiler/mid.build`, `lib/compiler/library.build`, `lib/compiler/core/mid.sml`, `src/isa/prims.sml`, `lib/unicode/{library.build,code_point_sig.sml}`, `tools/generate/{unicode.sml,fixtures.sml}`, `lib/rational/rational_sig.sml`, `lib/math/complex_sig.sml`, `lib/terminal/library.build`, `src/rhc/options.sml`, `src/rprolog/options.sml`, `Makefile`, `docs/architecture.md`, `docs/plans/language/{haskell98,haskell2010,prolog,prolog-repl}.md`, and `docs/plans/performance/ir-and-optimization.md`.
- **Live oracle verification (2026-12-09):** Probed installed `chezscheme 9.5.8`, `racket 8.10` (`plt-r5rs`, `plt-r6rs`; confirmed `r7rs` collection absent), and `guile 3.0.9` (`--r6rs`, `--r7rs`)—including live verification of explicit phasing in `plt-r6rs` vs. implicit phasing in Chez and Guile.
- **The specifications:** IEEE Std 1178-1990, Clinger & Rees R4RS (1991), Kelsey, Clinger & Rees R5RS (1998), Sperber et al. R6RS + R6RS Standard Libraries + R6RS Non-Normative Appendices (2007), Shinn, Cowan & Gleckler R7RS-small (2013), and SRFI specifications `1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151`.
- **The literature:** Steele (1978, *Rabbit*), Friedman & Haynes (1985, `dynamic-wind`), Clinger (1990, accurate float reading; 1998, proper tail recursion), Appel (1992, *Compiling with Continuations*), Dybvig, Hieb & Bruggeman (1993, syntactic abstraction), Burger & Dybvig (1996, accurate float printing), Fluet & Weeks (2001, contification), Waddell, Sarkar & Dybvig (2005, *Fixing Letrec Reloaded*), Kennedy (2007, *Compiling with Continuations, Continued*), Adams & Dybvig (2008, cycle-safe `equal?`), Adams (2015, hygiene), and Flatt (2016, *Binding as Sets of Scopes*, POPL '16).

---

## Status

| Milestone | Track | Size | Depends on | Gate | Status |
|---|---|---|---|---|---|
| M0. Design interview & full roadmap (`docs/plans/language/scheme.md`) | — | M | — | G0 | **done 2026-12-09** |
| M1. `lib/unicode` host-portable `CaseFold` (`CaseFolding.txt` C+S+F + `SpecialCasing.txt` + `Final_Sigma` via `bin/rune-generate unicode`) | U | M | M0 | G1 | **done 2026-12-10** |
| M2. `lib/rational` exact `rationalizeExact : t * t -> t option` + laws & `runedoc` | U | S | M0 | G1 | **done 2026-12-10** |
| M3. Conformance scaffold (`tests/scm/conformance.tsv`), oracle harness (`chez`/`racket`/`guile`/`chibi`) & experiments `E1`–`E4` | T, P | M | M0 | G1 | **done 2026-12-09** |
| M4. Multi-standard UTF-8 lexer, datum reader (datum labels, `#!fold-case`, full numbers, `#u8`/`#vu8`) & cycle-aware printer (`syntax.build`) | F | L | M1 | — | **done 2026-12-10** |
| M5. Flatt sets-of-scopes hygienic expander (`syntax-rules`, full R6RS `syntax-case`, explicit/implicit phasing, `ScmExpandLint`) (`expand.build`) | M | L | M4, M6 | — | **done 2026-12-10** |
| M6. `ScmCore` IR, assignment conversion, `letrec*` fixing, `ScmCoreText`, `ScmCoreLint`, and CPS `ScmInterp` reference oracle (`core.build`) | B | L | M0 | — | **done 2026-12-10** |
| M7. Core Runtime (`ScmVal`, full numeric tower, cycle-safe `equal?`, `dynamic-wind`/exceptions, records/ports/hashtables) & `bin/rscheme.support.layer` + ABI test | R, B | L | M1, M2, M6 | — | **done 2026-12-10** |
| M8. `ScmCore` optimizer & `ScmToMid` lowering (CPS + selective direct-style twins, `call-with-values` fusion, primitive fast paths) | B | L | M3, M6, M7 | G2 | **done 2026-12-10** |
| M9. `rscheme` CLI driver (`src/rscheme`, `rscheme.build`, `rscheme.plan` in `RUNE_ONLY_PLANS`, `Makefile` & `bin/rscheme`) | B | M | M4–M8 | G2 | **done 2026-12-10** |
| M10. On-demand eval support layer (`bin/rscheme.eval.layer`: reader + Flatt expander + `ScmInterp`) & cross-boundary `call/cc` tests | B, R | M | M5, M7, M9 | G2 | **done 2026-12-10** |
| M11. IEEE 1178-1990 & R4RS standard environments (`share/rscheme/{common,ieee,r4rs}/`, strict case-insensitivity, macro-free defaults) | L | M | M9 | — | **done 2026-12-10** |
| M12. R5RS standard environment (`share/rscheme/r5rs/`: `syntax-rules`, `values`, `dynamic-wind`, `eval`/`*environment`, `load`, `delay`/`force`) | L | M | M10, M11 | — | **done 2026-12-10** |
| M13. Legacy standards conformance sweep (IEEE 1178, R4RS, R5RS rows, Jaffer `r4rstest`/`r5rstest`, `plt-r5rs`/`guile`/`chez` diff) | T | M | M3, M11, M12 | G3 | **done 2026-12-10** |
| M14. R7RS-small library system (`define-library`, `cond-expand`, `include`/`include-ci`, `.sld` loader) & shared `ScmLibrary` IR | F, M | M | M5, M9 | — | **done 2026-12-10** |
| M15. R7RS-small Core Libraries: `(scheme base)`, `(scheme case-lambda)`, `(scheme char)`, `(scheme complex)`, `(scheme cxr)`, `(scheme inexact)` | L | L | M1, M2, M14 | — | **done 2026-12-10** |
| M16. R7RS-small Remaining Libraries: `(scheme eval)`, `(scheme file)`, `(scheme lazy)`, `(scheme load)`, `(scheme process-context)`, `(scheme r5rs)`, `(scheme read)`, `(scheme repl)`, `(scheme time)`, `(scheme write)` | L | M | M10, M15 | — | **done 2026-12-10** |
| M17. R7RS-small conformance sweep (all 16 libraries, Chibi `r7rs-tests.scm`, `guile --r7rs` + optional `chibi-scheme` diff) | T | L | M3, M15, M16 | G4 | **done 2026-12-10** |
| M18. R6RS library system & top-level programs (`(library ...)`, version matching, explicit/implicit phasing, `.sls` loader, `#!r6rs`) | F, M | L | M5, M14 | — | **done 2026-12-10** |
| M19. R6RS Core, Control, Exceptions, Compound Conditions, Procedural/Inspection/Syntactic Records & `(rnrs syntax-case)` | L | L | M18 | — | **done 2026-12-10** |
| M20. R6RS Unicode, Bytevectors (arbitrary endianness + IEEE floats + UTF-8/16/32) & Fixnum/Flonum/Bitwise Arithmetic | L, R | L | M1, M18 | — | **done 2026-12-10** |
| M21. R6RS I/O Ports (binary/textual/custom ports, transcoders, EOL & error modes), `(rnrs io simple)`, `(rnrs files)`, `(rnrs programs)` | L, R | L | M18, M20 | — | **done 2026-12-10** |
| M22. R6RS Lists, Sorting, Hash Tables, Enums, Eval, Mutable Pairs/Strings, `(rnrs r5rs)` & composite `(rnrs (6))` | L, R | M | M10, M18–M21 | — | **done 2026-12-10** |
| M23. R6RS conformance sweep (Report + all 19 stdlibs, PLT/Larceny R6RS test suite, 3-way diff vs. `chezscheme`, `plt-r6rs`, `guile --r6rs`) | T | L | M3, M19–M22 | G5 | **done 2026-12-10** |
| M24. Separate compilation (`ScmIface` incl. serialized Flatt macros, `ScmStore` over `UnitStore`, `bin/rscheme.layer` snapshot, `--whole` byte-identity) | S | L | M14, M18, M23 | G6 | **done 2026-12-10** |
| M25. Opt-in 18-SRFI core bundle (`share/rscheme/srfi/`: SRFIs `1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151`, gated behind `--ext=...`) | E | L | M17, M23, M24 | G6 | **done 2026-12-10** |
| M26. Interactive REPL shell (`src/rscheme/repl/`: live `ScmInterp`, `lib/terminal`, highlighting, completion, cyclic print, `,commands`, XDG init/history) | I | L | M9, M16, M22 | — | **done 2026-12-10** |
| M27. Interactive Scheme debugger (`,trace`/`,untrace`, breakpoints, bounded tail-call trace ring, `Ctrl-C` menu, debug sub-REPL `,bt`/`,frame`/`,locals`/`,step`) | I | L | M26 | — | **done 2026-12-10** |
| M28. REPL & debugger test suites (headless `Emulator`, PTY & transcript suites, cross-prompt `call/cc` & `Ctrl-C` tests) | I, T | M | M26, M27 | G7 | **done 2026-12-10** |
| M29. Benchmarks (`E5`–`E7`, Clinger `r7rs-benchmarks` vs. Chez/Racket/Guile), `bin/rune-external scmconf`, `docs/rscheme.md`, `dist`/`install`, retirement | P, T | M | M24, M25, M28 | G7 | **done 2026-12-10** |

**Parallelism in the DAG:**

- From day one (after `M0`), four tracks have zero mutual dependencies: `M1` (`lib/unicode` `CaseFold`), `M2` (`lib/rational` `rationalizeExact`), `M3` (conformance scaffold + `E1`–`E4`), and `M6` (`ScmCore` + `ScmInterp`).
- Once `G2` (`M9`–`M10`) passes, **Legacy Track** (`M11`–`M13`), **R7RS-small Track** (`M14`–`M17`), and **R6RS Track** (`M18`–`M23`, after `M14`'s shared `ScmLibrary` IR) can advance largely in parallel.
- Once `M16` and `M22` land, **Separate Compilation & SRFIs** (`M24`–`M25`) and **Interactive REPL & Debugger** (`M26`–`M28`) are completely independent and proceed in parallel.

---

## The request, critical objections, and owner decisions

### The owner's draft brief (verbatim)

> - this is a draft roadmap to add a scheme and piossibly list compiler to rune
>   - read critically and object where you disagree
> - we add rscheme in the same style as rprolog
>   - a driver under src with the compiler under lib/language/scheme and all scheme code under share
>   - a repl in rscheme independent of rune's repl (in the style of rprolog's repl)
>   - we compile to mid to leverage rune's pipeline. in the roadmap include and suggestions for changes to mid during the ir-and-optimizations.md roadmap, but we do not change mid now.
> - we want to support the following standard selectable by a --language option (in the stlye of rhc's --language)
>   - r4rs
>   - ieee scheme
>   - r5rs
>   - r6rs
>   - r7rs-small
>   - ansi common lisp
> - if it is determined ansi common lisp should be supported in the same compiler front-end as scheme then the name will be rlisp and library will live under lib/language/lisp instead
> - test against other scheme implementations. i have installed chez, racket, and guile. let me know if you need more

### Critical objections raised and resolved during review (2026-12-09)

1. **ANSI Common Lisp does not belong in the same compiler front end as Scheme (`rscheme` vs. `rlisp`):** Beyond S-expression surface syntax, Scheme and ANSI Common Lisp diverge across namespaces (Lisp-1 vs. Lisp-2 + `setf` places), truthiness (`#f` distinct from `'()` vs. `NIL` simultaneously boolean, empty list, symbol, and class), control flow (mandatory TCO + multi-shot `call/cc` + `dynamic-wind` + non-unwinding `raise-continuable` driving CPS lowering vs. lexical `block`/`tagbody`/`unwind-protect`, dynamic `special` variables, and Conditions+Restarts), macro/module architecture (hygienic `syntax-rules`/`syntax-case` + lexical libraries vs. unhygienic `defmacro` + programmable readtables + reader-time symbol packages), and sheer specification size (ANSI CL's ~1,300 pages / 978 symbols including CLOS, `LOOP`, `FORMAT`, adjustable/displaced multi-dimensional arrays, and pathnames). **Resolution:** Keep this roadmap Scheme-only (`rscheme`, `lib/language/scheme`, `share/rscheme`) and defer ANSI Common Lisp to its own dedicated future roadmap (`D1`).
2. **Why `--expander=flatt|dybvig` should NOT be shipped permanently:** During review, the owner asked whether supporting both Flatt's sets-of-scopes and Dybvig's `psyntax` behind `--expander=flatt|dybvig` makes sense. Analysis showed ~99.5% agreement across all five Scheme standards, while maintaining two incompatible hygiene representations across `ScmIface` serialization in `UnitStore`, `bin/rscheme.layer` snapshots, `eval`, and debugger source maps doubles permanent compiler complexity for <0.5% underspecified macro-generating-macro edge cases. **Resolution:** Commit to one clean Flatt sets-of-scopes expander (which serializes trivially as integer scope sets + flat binding table) and use both installed Flatt (`plt-r6rs`) and `psyntax` (`chezscheme`, `guile`) oracles to verify conformance (`D5`).
3. **R6RS phasing divergence across installed oracles:** Live testing confirmed `plt-r6rs` enforces strict explicit phasing (`(for (rnrs base) expand)` required inside transformers) while `chezscheme 9.5.8` and `guile 3.0.9` use implicit phasing. **Resolution:** Enforce strict explicit phasing by default under `--language=r6rs` (catching non-portable phase omissions per R6RS §7.2) and provide `--phasing=implicit` for Chez/Guile compatibility (`D6`).
4. **Runtime `eval`/`load` without bloating every `.rbc` or bundling `Mid`/`rt_link`:** R5RS, R6RS, and R7RS all require runtime `eval`/`load` with full hygienic macros and `call/cc` interoperability, yet most compiled Scheme programs never invoke `eval`. Bundling `Mid` + append-only `rt_link` into user executables leaks memory on repeated `eval` and breaks `runeopt`. **Resolution:** Split frozen Rune-only SML support layers—always link lean `bin/rscheme.support.layer`, and link `bin/rscheme.eval.layer` (reader + Flatt expander + `ScmInterp`) on demand only when `eval`/`load`/`environment`/`interaction-environment` is used (`D7`).
5. **Direct-style specialization soundness under `with-exception-handler` and `call/cc`:** In R6RS/R7RS, even primitive errors like `(/ 1 0)` invoke the current exception handler *in the dynamic extent of the call* before unwinding, and a handler can capture a continuation or raise another exception. **Resolution:** Restrict direct-style `Mid` twins (`D4`) to provably continuation-free procedures whose error paths return/bail out to the enclosing CPS exception handler rather than raising unchecked SML exceptions across direct frames.
6. **Gaps found in Rune's existing libraries (`lib/unicode`, `lib/rational`):** Auditing `lib/unicode/code_point_sig.sml` revealed that `lib/unicode` has general categories and normalization (NFD/NFKD/NFC/NFKC) but explicitly lacks Unicode `CaseFolding.txt` and `SpecialCasing.txt` (`ß → SS`, Greek `Final_Sigma`), both mandated by R6RS `(rnrs unicode)` and R7RS `(scheme char)`. Similarly, `lib/rational` has `rationalize : real * real -> t option`, whereas Scheme's `(rationalize 3/10 1/10)` requires exact rational inputs. **Resolution:** Extend host-portable `lib/unicode` with `CaseFold` (via `bin/rune-generate unicode`, verified across all 6 SML hosts) and add `rationalizeExact` to Rune-only `lib/rational` (`D8`, `D9`).
7. **R7RS-small oracle gap on host:** Live probing showed `racket -l r7rs` is not installed and Chez 9.5.8 lacks built-in R7RS, leaving only `guile --r7rs` (which has minor Guile-isms). **Resolution:** Keep `chezscheme`, `racket` (`plt-r5rs`/`plt-r6rs`), and `guile` as required installed oracles, and wire `chibi-scheme` (Alex Shinn's R7RS-small reference implementation) via `Test.requires` as a strongly recommended second R7RS-small oracle (`D15`).

### Owner decisions recorded on 2026-12-09

1. **Scope & naming (`D1`):** Scheme-only (`rscheme`, `lib/language/scheme`, `src/rscheme`, `share/rscheme`); defer ANSI Common Lisp to its own separate compiler and roadmap.
2. **Standards, default `--language` & SRFIs (`D2`, `D12`):** Full strict conformance for `ieee`, `r4rs`, `r5rs`, `r6rs` (Report + all 19 stdlibs), and `r7rs-small` (default; all 16 stdlibs), plus the 18-SRFI core bundle (`1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151`) strictly behind `--ext=...`. Defer R7RS-large and SRFI-18/115/125/128 to a follow-up.
3. **Compilation pipeline (`D3`, `D4`):** `ScmCore` IR (with `ScmInterp` reference oracle) → CPS conversion + selective direct-style twins → unchanged `Mid` (`lib/compiler/mid.build`), with frozen Rune-only SML support layers.
4. **Expander & R6RS phasing (`D5`, `D6`):** Single Flatt sets-of-scopes hygienic expander (no dual `--expander`); strict explicit phasing default in `--language=r6rs` with `--phasing=implicit` opt-in.
5. **Runtime `eval`/`load` (`D7`):** Split support layers—lean `bin/rscheme.support.layer` always linked, plus on-demand `bin/rscheme.eval.layer` (reader + Flatt expander + `ScmInterp`) linked only when `eval`/`load`/`environment`/`interaction-environment` is used.
6. **Reusable `lib/` libraries (`D8`, `D9`):** Add host-portable `CaseFold` (`CaseFolding.txt` + `SpecialCasing.txt`) directly to `lib/unicode`, add exact `rationalizeExact` to Rune-only `lib/rational`, reuse `lib/math` `Complex` and `lib/random`, and keep the Scheme numeric tower inside `lib/language/scheme/runtime`.
7. **Standard namespace isolation (`D10`, `D11`):** Strictly segregate R6RS `(rnrs ...)` and R7RS `(scheme ...)` by `--language` (no cross-importing), sharing internal implementation modules under `share/rscheme/common/`; separate compilation via `UnitStore` + precompiled `bin/rscheme.layer` snapshot verified byte-identical to `--whole`.
8. **REPL & debugger (`D13`, `D14`):** Include full interactive REPL + Scheme debugger directly in this roadmap (`src/rscheme/repl/`, live `ScmInterp` + `lib/terminal` + `,commands` + `,trace`/breakpoints + bounded tail-call trace ring + `Ctrl-C` menu + debug sub-REPL).
9. **Oracles & external suites (`D15`, `D16`):** Required installed oracles `chezscheme`, `racket` (`plt-r5rs` + `plt-r6rs`), `guile`; `chibi-scheme` gated via `Test.requires` (recommended install for strict R7RS-small); external conformance/benchmark runner `bin/rune-external scmconf`.

---

## Where we are

Everything `rscheme` needs from Rune's compiler, linker, runtime, terminal stack, and math/Unicode libraries already exists on `master`:

- **Front-end-free `Mid` layer (`lib/compiler/mid.build`):** Exposes `Types`, `Ty`, `Mid`, `MidLint`, `MidText`, `MidCodec`, `MidCanon`, `Shake`, `Lift`, `Workers`, `Simplify`, `Refs`, `Uncurry`, `Low`, `Lower`, `LowLint`, `LowShapes`, `Regs`, `Stack`, `RegVerify`, `Emit`, `Link`, `UnitFile`, `UnitStore`, `StorePolicy`, and `MidPipeline` with zero SML front-end modules. Adding `../../rscheme.build` (and `../../tests/scm/abi/support_abi.build`) to `friends` in `lib/compiler/library.build` is a one-line edit.
- **Proven second-language & REPL blueprints (`rhc`, `rprolog`, `prolog-repl`):**
  - `RUNE_ONLY_PLANS` in `Makefile:123` (`rhc.plan rprolog.plan`) excludes Rune-only front ends from other SML host builds (`rhc` D42, `rprolog` D17).
  - `scripts/gen-version.sh --config rscheme.plan src/rscheme/config.sml` gives `rscheme` an independent `UnitStore` identity.
  - `Makefile:836-866` establishes the exact build pattern for `bin/rscheme.rbc`, `bin/rscheme.support.layer` (both `registers/` and `stack/`), `bin/rscheme.layer` precompiled snapshot, and the `bin/rscheme` launcher wrapper.
  - `lib/terminal` (`library.build`) **already exports** `LineEdit` (with `readKey` sharing its `ahead` typeahead buffer, Emacs+Vi keymaps, multi-line `isComplete`, Tab `complete`, inline `hint`, byte-range `highlight`, Ctrl-R search, kitty keys, bracketed paste, basic fallback), `TerminalSession` (`wrapStdIn`/`shellLike`, OSC 133 marks, `PROMPT_SP`), `History`, `Style`, `Key`, `Device`, `PosixDevice`, and headless `Emulator`—so `rscheme`'s REPL needs **zero** `lib/terminal` refactoring!
- **Verified VM primitives (`src/isa/prims.sml`):**
  - **63-bit immediate `int` on every VM** (`int_add/sub/mul/div/mod/quot/rem/neg/abs/lt/le/gt/ge/order`): directly satisfies R6RS `fixnum-width = 63` (far above R6RS's 24-bit minimum) with inline JIT fast paths!
  - **GMP-accelerated unbounded `IntInf`** (`intinf_add/sub/mul/div/mod/quot/rem/neg/order/from_int/to_int/is_small/parts/make`, `intinf_binary` bitwise AND/OR/XOR, `intinf_shift`, `intinf_power`, `intinf_decimal`): powers Scheme bignums and R6RS `(rnrs arithmetic bitwise)` / SRFI-151 directly!
  - **IEEE-754 binary64 `real`** (`real_add/sub/mul/div/neg/abs/lt/le/gt/ge/eq`, `real_floor_r/ceil_r/trunc_r/round_r`, `real_sign_bit`, `real_copy_sign`, `real_frexp_man/exp`, `real_ldexp`, `real_rem`, `real_sqrt/exp/ln/sin/cos/tan/atan/atan2/pow/sinh/cosh/tanh/is_nan`, `real_shortest`, `real_to_bits`/`real_from_bits`): covers R6RS `(rnrs arithmetic flonums)`, signed zero `-0.0`, `±inf.0`, `+nan.0`, and shortest round-trip float printing (`number->string`)!
  - **Packed byte arrays, vectors, arrays, refs & identity:** `bytes_new/length/sub/update/blit/blit_string/extract` (backing Scheme bytevectors and binary ports directly with C-contiguous bytes!), `array_*`, `vector_*`, `ref_*`, `ptr_eq`, `imm_eq`, `string_eq`.
  - **UTF-8, I/O, OS, time, randomness & interrupts:** `utf8_decode`, `file_open/close/write/flush/read_vec/read_line/read_all/avail/tell/seek/error/errno`, `os_*`, `time_now`, `rt_clock_ns` (backing R7RS `current-jiffy`/`jiffies-per-second`), `rt_random_bytes` (backing SRFI-27), `rt_interrupt_catch/mask/is` (backing REPL `Ctrl-C`).
- **Existing Rune libraries ready to reuse:**
  - `lib/unicode` (`Utf8`, `CodePoint` Unicode 18.0.0 30 general categories + simple case mappings, `Normalize` NFD/NFKD/NFC/NFKC, `Grapheme`, `DisplayWidth`); generated by `bin/rune-generate unicode` (`tools/generate/unicode.sml`). Missing only full `CaseFolding.txt` + `SpecialCasing.txt` (`M1`).
  - `lib/rational` (`Rational`: arbitrary-precision canonical `IntInf` rationals, `fromRealExact`, `toReal`, rounding). Missing only exact `rationalizeExact` (`M2`).
  - `lib/math` (`Complex`: overflow-safe rectangular complex arithmetic + principal `exp`/`ln`/`sqrt`/`pow`/`sin`/`cos`/`tan`/`asin`/`acos`/`atan`).
  - `lib/random`, `lib/pretty`, `lib/terminal`, `lib/test/unit`, `lib/test/property`.
- **Installed differential oracles on this host (verified 2026-12-09):**
  - **Chez Scheme 9.5.8** (`/usr/bin/chezscheme`, `/usr/bin/scheme`, `/usr/bin/petite`): R6RS (`--program`, implicit phasing, `psyntax`) + `(rnrs r5rs)`.
  - **Racket 8.10** (`/usr/bin/racket`, `/usr/bin/plt-r5rs`, `/usr/bin/plt-r6rs`): strict R5RS (`plt-r5rs`) and strict explicit-phasing R6RS (`plt-r6rs`, Flatt sets-of-scopes). (`r7rs` collection is not installed.)
  - **GNU Guile 3.0.9** (`/usr/bin/guile`): R6RS (`--r6rs`) and R7RS-small (`--r7rs`) + R5RS.
  - **Recommended optional install:** **`chibi-scheme`** (strict R7RS-small reference implementation; gated via `Test.requires` in the test runner).

---

## What the standards and specifications say

### 1. Cross-Standard Feature & Behavioral Matrix (`--language=...`)

Every normative requirement across all five standards becomes a tracked row in `tests/scm/conformance.tsv` (mirroring `tests/hs/conformance.tsv` and `tests/pl/conformance.tsv`):

| Feature Area | `ieee` (IEEE 1178-1990) | `r4rs` (1991) | `r5rs` (1998) | `r6rs` (2007) | `r7rs-small` (2013, default) |
|---|---|---|---|---|---|
| **Identifier case** | Case-insensitive (folded to lower) | Case-insensitive | Case-insensitive | **Case-sensitive** (`#!fold-case` / `#!no-fold-case`) | **Case-sensitive** (`#!fold-case` / `#!no-fold-case`) |
| **`#f` vs. `'()`** | Strictly distinct | Strictly distinct (permitted by R4RS) | Strictly distinct | Strictly distinct | Strictly distinct |
| **Comments & reader** | `;` line comments | `;` line comments | `;` line comments | `;`, `#\|...\|#` nested, `#;` datum, `[...]`, `#!r6rs`, `#vu8(...)`, `\xHEX;` escapes | `;`, `#\|...\|#` nested, `#;` datum, `\|...\|` symbols, `#u8(...)`, `#n=`/`#n#` datum labels, `#true`/`#false`, `\xHEX;` |
| **Macros** | **None** | **None** by default (R4RS Appendix `syntax-rules` only via `--ext=r4rs-macros`) | Normative `syntax-rules` (`define-syntax`, `let-syntax`, `letrec-syntax`) | Full `syntax-case`, `syntax-rules`, `quasisyntax`, `datum->syntax`, `identifier-syntax`, `make-variable-transformer`, phased expansion | `syntax-rules` with custom ellipsis, `_` wildcard, `syntax-error` |
| **Modules / Libraries** | Flat top-level program | Flat top-level program | Flat top-level program | `(library (name ... (ver)) (export ...) (import ...) ...)` + top-level programs; explicit phasing default (`--phasing=implicit` opt-in) | `(define-library (name ...) (export ...) (import ...) (begin ...) (include ...) (cond-expand ...))` + top-level programs |
| **Control & Continuations** | TCO, `call/cc` | TCO, `call/cc` | TCO, `call/cc`, `dynamic-wind`, `values`, `call-with-values` | TCO, `call/cc`, `dynamic-wind`, `values`, `call-with-values`, `when`/`unless`, `case-lambda` | TCO, `call/cc`, `dynamic-wind`, `values`, `call-with-values`, `when`/`unless`, `case-lambda`, `make-parameter`/`parameterize` |
| **Exceptions & Conditions** | Unspecified error abort | Unspecified error abort | Unspecified error abort | `with-exception-handler`, `raise`, `raise-continuable`, `guard`, full compound condition hierarchy (`&condition`, `&violation`, `&serious`, `&error`, `&i/o`, etc.) | `with-exception-handler`, `raise`, `raise-continuable`, `guard`, `error`, `error-object?`, `error-object-message`, `error-object-irritants`, `read-error?`, `file-error?` |
| **Numeric Tower** | Full tower (fixnum, bignum, rat, flonum, complex) | Full tower | Full tower | Full tower + mandatory IEEE-754 `±inf.0`/`+nan.0`/`-0.0`, `div`/`mod`/`div0`/`mod0`, `(rnrs arithmetic fixnums/flonums/bitwise)` | Full tower + `±inf.0`/`+nan.0`/`-0.0`, `floor/`/`truncate/` division, `exact-integer-sqrt`, `square`, `exact`/`inexact` |
| **Pairs, Strings & Equality** | Mutable pairs & strings; `eq?`/`eqv?`/`equal?` | Mutable pairs & strings | Mutable pairs & strings | Pairs/strings immutable in `(rnrs base)`; mutable via `(rnrs mutable-pairs/strings)`; `equal?` terminates on cycles | Mutable pairs & strings (quoted literals immutable); **`equal?` mandated to terminate on cycles** |
| **Records** | None | None | None | Procedural + Inspection + Syntactic (`define-record-type` with single inheritance, sealed/opaque/nongenerative UIDs, protocols) | SRFI-9-style `define-record-type` in `(scheme base)` |
| **Ports & I/O** | Textual file/current ports (`read`, `write`, `display`, `call-with-input/output-file`) | IEEE + `char-ready?`, `load`, `transcript-on`/`off` | R4RS + `with-input-from-file`, `with-output-to-file` | Binary + Textual + Custom ports, Transcoders (UTF-8/UTF-16/Latin-1, 7 EOL styles, 3 error modes), buffering, bytevector/string ports, `port-position` | Binary + Textual + String + Bytevector ports, `u8-ready?`, `char-ready?`, `read-bytevector`, `write-shared`, `write-simple`, `eof-object` |
| **Lazy Evaluation** | None | `delay`/`force` | `delay`/`force` | `(rnrs r5rs)` `delay`/`force` | `(scheme lazy)`: `delay`, `delay-force` (iterative space-safe!), `force`, `make-promise`, `promise?` |
| **Runtime `eval` & `load`** | None | `load` | `eval`, `scheme-report-environment`, `null-environment`, `interaction-environment`, `load` | `(rnrs eval)`: `eval`, `environment` | `(scheme eval)`: `eval`, `environment`; `(scheme load)`: `load`; `(scheme repl)`: `interaction-environment` |
| **Unicode** | ASCII + UTF-8 chars | ASCII + UTF-8 chars | ASCII + UTF-8 chars | Full Unicode 18.0.0 (`(rnrs unicode)`: categories, `CaseFolding` + `SpecialCasing` + NFD/NFKD/NFC/NFKC) | Full Unicode 18.0.0 (`(scheme char)`: `digit-value`, `char-foldcase`, `string-upcase/downcase/foldcase`, `string-ci=?`) |

### 2. R6RS Standard Libraries (All 19 + Composite `(rnrs (6))`)

All 19 R6RS Standard Libraries (`r6rs-lib.pdf`) are implemented in full under `share/rscheme/r6rs/` backed by `lib/language/scheme/runtime`:

1. `(rnrs base (6))` — core syntax, numeric tower, `letrec*`, `div`/`mod`/`div0`/`mod0`, `assert`, `real-valued?`/`rational-valued?`/`integer-valued?`, `finite?`/`infinite?`/`nan?`, `boolean=?`, `symbol=?`, `vector-map`/`vector-for-each`, `string-for-each`
2. `(rnrs unicode (6))` — `char-upcase`/`downcase`/`titlecase`/`foldcase`, `char-ci=?`.., `char-alphabetic?`/`numeric?`/`whitespace?`/`upper-case?`/`lower-case?`/`title-case?`, `char-general-category`, `string-upcase`/`downcase`/`titlecase`/`foldcase`, `string-ci=?`.., `string-normalize-nfd/nfkd/nfc/nfkc`
3. `(rnrs bytevectors (6))` — `endianness`, `native-endianness`, `bytevector?`, `make-bytevector`, `bytevector-length`, `bytevector=?`, `bytevector-fill!`, `bytevector-copy!`, `bytevector-copy`, `u8`/`s8`, `u16`/`s16`/`u32`/`s32`/`u64`/`s64` (explicit & native endian), arbitrary-width `uint`/`sint` ref/set, `ieee-single`/`ieee-double` ref/set, `string->utf8`/`utf8->string`, `string->utf16`/`utf16->string`, `string->utf32`/`utf32->string`
4. `(rnrs lists (6))` — `find`, `for-all`, `exists`, `filter`, `partition`, `fold-left`, `fold-right`, `remp`/`remove`/`remv`/`remq`, `memp`, `assp`, `cons*`
5. `(rnrs sorting (6))` — `list-sort`, `vector-sort`, `vector-sort!` (stable $O(n \log n)$ merge sort)
6. `(rnrs control (6))` — `when`, `unless`, `do`, `case-lambda`
7. `(rnrs records procedural (6))`, `(rnrs records inspection (6))`, `(rnrs records syntactic (6))` — single inheritance, parent RTDs, nongenerative UIDs (verifying field/flags compatibility per §6.3), `sealed`, `opaque`, mutable/immutable fields, custom constructor protocols, `record-rtd`, `record-type-*`
8. `(rnrs exceptions (6))` & `(rnrs conditions (6))` — `with-exception-handler`, `guard`, `raise`, `raise-continuable`, compound `condition`, `simple-conditions`, `condition?`, `condition-predicate`, `condition-accessor`, `define-condition-type`, and all standard condition types (`&condition`, `&message`, `&warning`, `&serious`, `&error`, `&violation`, `&assertion`, `&irritants`, `&who`, `&non-continuable`, `&implementation-restriction`, `&lexical`, `&syntax`, `&undefined`, `&i/o*`, `&no-infinities`, `&no-nans`)
9. `(rnrs io ports (6))` & `(rnrs io simple (6))` — full port hierarchy, transcoders (`latin-1-codec`, `utf-8-codec`, `utf-16-codec`, 7 EOL styles `none`/`lf`/`cr`/`crlf`/`nel`/`crnel`/`ls`, 3 error modes `ignore`/`raise`/`replace`), `buffer-mode`, `file-options`, `open-file-input/output/input-output-port`, `open-bytevector-input/output-port`, `open-string-input/output-port`, `make-custom-binary/textual-input/output/input-output-port`, `transcoded-port`, `port-position`/`set-port-position!`, `get-*`/`put-*`/`lookahead-*`, plus simple I/O wrappers
10. `(rnrs files (6))` — `file-exists?`, `delete-file`
11. `(rnrs programs (6))` — `command-line`, `exit`
12. `(rnrs arithmetic fixnums (6))` — 63-bit fixnums (`fixnum-width = 63`), `fx=?`.., `fx+`/`fx-`/`fx*`/`fxdiv`/`fxmod`/`fxdiv0`/`fxmod0` (plus `*/carry`), `fxnot`/`fxand`/`fxior`/`fxxor`/`fxif`/`fxbit-count`/`fxlength`/`fxfirst-bit-set`/`fxbit-set?`/`fxcopy-bit`/`fxbit-field`/`fxarithmetic-shift*`/`fxrotate-bit-field`/`fxreverse-bit-field`
13. `(rnrs arithmetic flonums (6))` — IEEE-754 binary64 `fl=?`.., `fl+`/`fl-`/`fl*`/`fl/`/`fldiv`/`flmod`/`fldiv0`/`flmod0`, `flfloor`/`flceiling`/`fltruncate`/`flround`, `flexp`/`fllog`/`flsin`/`flcos`/`fltan`/`flasin`/`flacos`/`flatan`/`flsqrt`/`flexpt`, `fixnum->flonum`, `real->flonum`, `&no-infinities`, `&no-nans`
14. `(rnrs arithmetic bitwise (6))` — arbitrary-precision exact-integer `bitwise-not`/`and`/`ior`/`xor`/`if`/`bit-count`/`length`/`first-bit-set`/`bit-set?`/`copy-bit`/`bit-field`/`copy-bit-field`/`arithmetic-shift`/`rotate-bit-field`/`reverse-bit-field`
15. `(rnrs syntax-case (6))` — `make-variable-transformer`, `identifier?`, `bound-identifier=?`, `free-identifier=?`, `syntax-case`, `syntax`, `quasisyntax`, `unsyntax`, `unsyntax-splicing`, `with-syntax`, `datum->syntax`, `syntax->datum`, `generate-temporaries`, `syntax-violation`, `identifier-syntax`
16. `(rnrs hashtables (6))` — `make-eq-hashtable`, `make-eqv-hashtable`, `make-hashtable`, `hashtable-ref`/`set!`/`delete!`/`contains?`/`update!`/`copy`/`clear!`/`keys`/`entries`/`equivalence-function`/`hash-function`/`mutable?`, `equal-hash`, `string-hash`, `string-ci-hash`, `symbol-hash`
17. `(rnrs enums (6))` — `make-enumeration`, `enum-set-universe`/`indexer`/`constructor`/`->list`/`member?`/`subset?`/`=?`/`union`/`intersection`/`difference`/`complement`/`projection`, `define-enumeration`
18. `(rnrs eval (6))` — `eval`, `environment`
19. `(rnrs mutable-pairs (6))`, `(rnrs mutable-strings (6))`, `(rnrs r5rs (6))`, and composite `(rnrs (6))`

### 3. R7RS-small Standard Libraries (All 16)

All 16 R7RS-small libraries live under `share/rscheme/r7rs/`:
`(scheme base)`, `(scheme case-lambda)`, `(scheme char)`, `(scheme complex)`, `(scheme cxr)`, `(scheme eval)`, `(scheme file)`, `(scheme inexact)`, `(scheme lazy)`, `(scheme load)`, `(scheme process-context)`, `(scheme r5rs)`, `(scheme read)`, `(scheme repl)`, `(scheme time)`, `(scheme write)`.

Standard `cond-expand` features in strict `--language=r7rs-small`: `r7rs`, `exact-closed`, `exact-complex`, `ieee-float`, `full-unicode`, `ratios`, `posix` (on POSIX) / `windows` (on Windows), `little-endian` / `big-endian` (matching VM), `rscheme`, `rscheme-<version>`. (No `srfi-*` feature is advertised unless explicitly enabled via `--ext=...`!)

### 4. Opt-In 18-SRFI Core Bundle (`--ext=srfi` or `--ext=srfi-N,...`)

Strictly invisible in default strict modes (zero namespace or `cond-expand` leakage). When enabled, libraries are importable as `(srfi N)` (in R7RS and R6RS) and advertised in R7RS `cond-expand` as `srfi-N`:

| SRFI | Title | Implementation Backing |
|---|---|---|
| `srfi-1` | List Library | Portable Scheme in `share/rscheme/srfi/srfi-1.scm` |
| `srfi-2` | `AND-LET*`: an AND with local bindings | Hygienic `syntax-rules` macro |
| `srfi-6` | Basic String Ports | Thin facade over `(scheme base)` string ports |
| `srfi-8` | `receive`: Binding to multiple values | Hygienic `syntax-rules` over `call-with-values` |
| `srfi-9` | Defining Record Types | Thin facade over unified record engine |
| `srfi-11` | Syntax for receiving multiple values | Thin facade over `let-values`/`let*-values` |
| `srfi-13` | String Library | Scheme over Unicode-aware string runtime |
| `srfi-14` | Character-Set Library | Interval-set Unicode char-sets backed by `lib/unicode` `CodePoint` |
| `srfi-16` | Syntax for procedures of variable arity | Thin facade over `case-lambda` |
| `srfi-26` | Notation for Specializing Parameters (`cut`/`cute`) | Hygienic `syntax-rules` macro |
| `srfi-27` | Sources of Random Bits | Backed by `lib/random` + `rt_random_bytes` |
| `srfi-28` | Basic Format Strings | Portable Scheme formatter |
| `srfi-39` | Parameter Objects | Thin facade over `(scheme base)` parameters |
| `srfi-48` | Intermediate Format Strings | Portable Scheme formatter extending SRFI-28 |
| `srfi-69` | Basic Hash Tables | Thin facade over R6RS `(rnrs hashtables)` engine |
| `srfi-95` | Sorting and Merging | Thin facade over R6RS `(rnrs sorting)` engine |
| `srfi-111` | Boxes | Thin `ref` wrapper over `ScmVal.Box` |
| `srfi-151` | Bitwise Operations | Thin facade over R6RS `(rnrs arithmetic bitwise)` + GMP `IntInf` |

Explicitly deferred to a future R7RS-large / SRFI follow-up: SRFI-18 (multithreading—Rune's VM was single-threaded when this was written; it runs fibers since, docs/runtime.md, *Fibers*), SRFI-115 (Scheme regexes), SRFI-125/128 (modern hash tables & comparators), and R7RS-large Red/Tangerine editions.

---

## What the literature and implementations do

- **CPS Compilation & Selective Direct-Style (`Steele 1978`, `Appel 1992`, `Kennedy 2007`, `Fluet & Weeks 2001`):**
  - CPS conversion makes every call a tail call, giving exact R5RS/R6RS/R7RS proper tail recursion (`Clinger 1998`) and trivial multi-shot `call/cc` on any direct-style back end with tail calls (such as Rune's `Mid` + Tier 2 JIT).
  - Combining CPS with **selective direct-style specialization** for provably continuation-free procedures (as proven in `rprolog` D4) avoids continuation-closure allocation on numeric and structural hot loops, while preserving exact `with-exception-handler` semantics via checked error bailout rather than raw SML exceptions.
  - **Assignment conversion & `letrec*` fixing (`Waddell, Sarkar & Dybvig 2005`, *Fixing Letrec Reloaded*):** Partitioning `letrec`/`letrec*` bindings into `unreferenced`, `simple` (pure), `lambda` (mutually recursive functions—compiled directly to `Mid.Fun` with ZERO mutable boxes!), and `complex` (requiring single-slot boxes with R6RS letrec-violation checks) eliminates >90% of mutable cell allocations in idiomatic Scheme.
- **Hygienic Macro Expansion (`Flatt 2016`, *Binding as Sets of Scopes*, POPL '16; `Adams 2015`; `Dybvig, Hieb & Bruggeman 1993`):**
  - Representing lexical context on syntax objects as immutable sets of integer scopes (`ScopeSet.t`), flipping a fresh introduction scope on every macro expansion output, and attaching use-site scopes on internal definition contexts yields a compact, order-independent hygiene model that supports both `syntax-rules` and full R6RS `syntax-case` (`datum->syntax`, `bound-identifier=?`, `free-identifier=?`, `identifier-syntax`) AND serializes cleanly into separate-compilation interfaces (`UnitStore`).
- **Cycle-Safe Equality & Printing (`Adams & Dybvig 2008`, *Efficient Nondestructive Equality Checking for Trees and Graphs*):**
  - R7RS requires `(equal? a b)` to terminate on arbitrary cyclic graphs (such as `#0=(a . #0#)` and `#1=(a a . #1#)` being `equal?`!). A two-phase algorithm—bounded fast recursive descent (e.g., depth/work budget 64 for the 99.9% acyclic case with zero allocations!) falling back to Union-Find over seen `(pair/vector)` pointer IDs—delivers zero overhead on acyclic trees and guaranteed termination on arbitrary cyclic graphs.
- **Numeric Tower & Exact/Inexact Conversions (`Clinger 1990`; `Burger & Dybvig 1996`; R6RS §11.7):**
  - Accurate decimal-to-binary64 parsing (`Clinger 1990`, Algorithm `Bellerophon`/exact rational fallback via `lib/rational.toReal`) guarantees every decimal literal reads to the closest IEEE-754 double, while Rune's existing `real_shortest` primitive directly implements shortest round-trip float printing (`Burger & Dybvig 1996`). Complex transcendental branch cuts follow R6RS §11.7.4.3 / C99 Annex G with exact signed-zero preservation.
- **Dynamic Extent (`Friedman & Haynes 1985`; R6RS/R7RS `dynamic-wind` + `parameterize` + `raise-continuable`):**
  - Representing dynamic state as a persistent immutable chain of `(winder_id, before_thunk, after_thunk)` frames plus an immutable parameter map and exception-handler chain makes `call/cc` capture $O(1)$ and continuation invocation cleanly compute the lowest common ancestor of current and target winder chains, executing `after` thunks outward and `before` thunks inward in CPS (handling re-entrant `call/cc` inside `before`/`after` thunks!).
- **Interactive Scheme REPL & Debugger (Chez Scheme Inspector, GNU Guile REPL, `prolog-repl.md`):**
  - Maintaining a **bounded circular trace ring buffer** (e.g., last 64 tail calls) in `ScmInterp` preserves $O(1)$ proper tail recursion while still letting `,bt` show the recent tail-call chain leading up to an uncaught exception or breakpoint—matching Chez Scheme and Guile's interactive debugging ergonomics without breaking space complexity.

---

## Architecture and public interfaces

### End-to-end pipeline

```text
FILE.scm/.sls/.sld ──► ScmLexer ──► ScmReader ──► ScmLibrary ──► ScmExpand ──► ScmCore ──► ScmOpt ──► ScmToMid ──► Mid ──► MidPipeline ──► Lower ──► Regs / Stack ──► Link ──► .rbc
                       (UTF-8,      (datum AST,   (R6RS lib /    (Flatt sets-  (ScmCoreText, (letrec*,  (CPS +       (MidLint, (Shake, Lift,            (bin/runevm,    ▲   ▲
                        dialect      labels #n=,   R7RS define-   of-scopes,    ScmCoreLint,  assign     selective    MidText)  Workers, Simplify,      runevm-stack,  │   │
                        case/esc)    full nums)    library,       syntax-rules, ScmInterp)    conv,      direct)                Refs, Uncurry)           runeopt)      │   │
                                                   cond-expand)   syntax-case)     │          values,                                                                  │   │
                                                                                   │          known-call)                                                              │   │
                                                             REPL & Direct Run ◄───┘                                  bin/rscheme.support.layer (always) ──────────────┘   │
                                                             (src/rscheme/repl/ + lib/terminal)                       bin/rscheme.eval.layer (on demand: eval/load) ───────┘
                                                                                                                      bin/rscheme.layer (precompiled share/rscheme snapshot)
```

### Repository layout and build rules

| Directory / File | Build Rule | Role |
|---|---|---|
| `lib/unicode/case_fold*.sml` | **Host-portable** (`make test-lib` + `make test-lib-hosts` + `runedoc`) | Unicode 18.0.0 `CaseFold` (`CaseFolding.txt` C+S+F, `SpecialCasing.txt` incl. `Final_Sigma`), generated by `bin/rune-generate unicode` |
| `lib/rational/` | Standalone Rune-only (`make test-lib` + `runedoc`) | Add `rationalizeExact : t * t -> t option` alongside existing `Rational` API |
| `lib/language/scheme/` | Rune-only (`rhc` D42 / `rprolog` D17 exception in `AGENTS.md`) | Reusable Scheme front end & compiler library (`syntax.build`, `expand.build`, `core.build`, `lower.build`, `runtime.build`, `eval_runtime.build`) |
| `src/rscheme/` | Rune-only (`rscheme.build`, `rscheme.plan` in `RUNE_ONLY_PLANS`) | `rscheme` CLI driver (`ScmOptions`, `ScmIface`, `ScmStore`, `ScmUnits`, `ScmDriver`, `Config`, `Main`) + interactive REPL & debugger (`src/rscheme/repl/`) |
| `share/rscheme/` | Scheme source code (never in `lib/` or `src/`) | `common/`, `ieee/`, `r4rs/`, `r5rs/`, `r7rs/` (16 libs), `r6rs/` (19 libs + `(rnrs)`), `srfi/` (18 opt-in SRFIs) |
| `tests/lib/unicode/`, `tests/lib/rational/` | `make test-lib` (`unicode` also in `tests/runner/libhosts.sml`) | Unit + QuickCheck tests for `CaseFold` and `rationalizeExact` |
| `tests/scm/` | `make test-rscheme` (part of `make check`) | `conformance.tsv`, `deviations.tsv`, `readings.md`, `unit/`, `abi/`, `ieee/`, `r4rs/`, `r5rs/`, `r7rs/`, `r6rs/`, `srfi/`, `repl/`, `experiments/` |

### Runtime value representation (`ScmVal`)

Shared identically between `lib/language/scheme/runtime` (compiled into `bin/rscheme.support.layer`) and `ScmToMid` (via `Ty.bindDatatypeDirect`, validated by `Link` and `tests/scm/abi/support_abi.sml`):

```sml
(* Real component of a Scheme number (exact or inexact). *)
datatype real_num =
    Fix of int                           (* 63-bit immediate fixnum: fast path & R6RS fixnum-width = 63 *)
  | Big of IntInf.int                    (* GMP-accelerated bignum strictly outside 63-bit signed range *)
  | Rat of Rational.t                    (* canonical exact rational with den > 1 *)
  | Flo of real                          (* IEEE-754 binary64 flonum: -0.0, +/-inf.0, +nan.0 *)

datatype scm_num =
    Real of real_num
  | Comp of real_num * real_num          (* rectangular re + im*i; im <> exact 0; preserves per-component exactness *)

datatype scm_val =
    Nil                                  (* empty list '() — strictly distinct from Bool false *)
  | Bool of bool                         (* #t / #f *)
  | Void                                 (* unspecified return value *)
  | Eof                                  (* end-of-file object *)
  | Char of int                          (* Unicode scalar value 0..0x10FFFF excluding surrogates *)
  | Num of scm_num                       (* full exact/inexact numeric tower *)
  | Sym of int * string                  (* interned symbol: monotonic id (for O(1) eq? and hash) + UTF-8 name *)
  | Pair of scm_val ref * scm_val ref * bool   (* car, cdr, mutable? — false on quoted literal pairs *)
  | Str of int array * bool              (* UTF-32 code-point array (O(1) string-ref/set!), mutable? *)
  | Vec of scm_val array * bool          (* Scheme vector, mutable? *)
  | Bytevec of Word8Array.array * bool   (* C-contiguous byte array via bytes_* prims, mutable? *)
  | Box of scm_val ref                   (* SRFI-111 box & assignment-converted mutable lexical cell *)
  | Proc of proc_val                     (* CPS closure (plus optional direct-style entry & arity metadata) *)
  | Cont of cont_val                     (* reified first-class continuation: (k, winder_chain, param_env) *)
  | Record of rtd * scm_val array        (* unified R6RS RTD + R7RS SRFI-9 record *)
  | Cond of scm_val vector               (* R6RS compound condition (immutable vector of simple condition records) *)
  | Port of port_state                   (* binary/textual/custom port with transcoder, EOL/error mode, position *)
  | Promise of promise_state ref         (* R7RS iterative delay-force promise (Done | Eager | Lazy) *)
  | Param of int * scm_val ref * (scm_val -> scm_val) option  (* R7RS/SRFI-39 parameter object *)
  | Hashtab of hashtable_state           (* R6RS & SRFI-69 hash table *)
  | EnumSet of enum_universe * bool vector (* R6RS enumeration set *)
  | Env of env_handle                    (* R5RS/R6RS/R7RS immutable/mutable eval environment specifier *)
  | Syntax of syntax_obj                 (* R6RS syntax-case syntax object (datum + Flatt scope set + span) *)
  | MultiVal of scm_val vector           (* internal multi-value carrier (0 or >=2 values; never exposed as first-class) *)
```

Key representation invariants:
1. **Strict `#f` vs. `'()` distinction:** `Bool false` and `Nil` are separate constructors in every `--language` mode.
2. **Literal immutability safety:** Quoted pairs, strings, vectors, and bytevectors carry `mutable? = false`, so mutating a literal raises a clean Scheme error (R6RS `&assertion` / R7RS `error`) instead of silently corrupting program constants.
3. **O(1) Unicode string indexing:** Storing Scheme strings as `int array` of Unicode scalar values makes `string-length`, `string-ref`, and `string-set!` $O(1)$ while keeping UTF-8/UTF-16/UTF-32 conversion clean at port and bytevector boundaries.
4. **Canonical exact/inexact numeric normalization:** `Big` is always outside 63-bit signed range (auto-demoted to `Fix`), `Rat` always has `den > 1` (auto-demoted to `Fix`/`Big`), and `Comp (re, im)` collapses to `Real re` whenever `im` is exact `0` (preserving `Comp (re, Flo 0.0)` as inexact complex where R6RS requires it).
5. **GC-safe `eq?` and `equal?`:** `Sym` compares integer IDs; mutable heap objects (`Pair`, `Str`, `Vec`, `Bytevec`, `Box`, `Record`, `Port`, `Hashtab`, `Proc`, `Cont`) compare via `ptr_eq`; `equal?` uses Adams–Dybvig bounded fast path + Union-Find cycle tracking over pointer-identity hash buckets (with an `eq_id` counter or `ptr_eq` table — note: since Rune uses a copying GC, cycle-tracking in `equal?` and `write-shared` assigns/uses a GC-safe identity key or `ptr_eq` bucket scan, NEVER raw pointer addresses!).

> [!IMPORTANT]
> **Copying-GC invariant for `eq`-hashtables and cycle detection (`equal?`, `write-shared`):** Because Rune's generational collector moves objects on minor/major collections, `make-eq-hashtable`, `make-eqv-hashtable`, `equal?` cycle detection, and `write-shared` MUST NEVER hash memory addresses. Every mutable heap object (`Pair`, `Str`, `Vec`, `Bytevec`, `Record`, `Proc`, `Port`, etc.) can carry a deterministic monotonic `obj_id : int` (or lazy side-ID on `eq`-hashed objects, measured in `E2`) so `eq?`-hashing and Union-Find cycle maps are $O(1)$ and 100% invariant across GCs, VMs, and 32-bit/big-endian portability checks!

### Flatt sets-of-scopes hygienic expander (`lib/language/scheme/expand/`)

- **Syntax objects:** `Syntax {datum : syntax_datum, scopes : ScopeSet.t, span : Source.span}` where `ScopeSet.t` is a canonical sorted `int vector` (interned/hash-consed for $O(1)$ `bound-identifier=?` equality!).
- **Phase-indexed binding table:** Maps `(sym_id, phase : int)` to a list of `(ScopeSet.t, binding)` entries. `resolve (id, phase)` finds the unique binding whose scope set is a maximal subset of `id.scopes` (signaling an ambiguous-binding syntax violation if two incomparable maximal subsets exist, per Flatt 2016 §3.2).
- **Hygiene operations:**
  - `addScope (stx, sc)` / `flipScope (stx, sc)` (symmetric difference for macro introduction scopes so macro-generated recursive macros cancel cleanly).
  - `useSiteScope` attached to non-definition arguments in internal-definition / library-body contexts so macro-introduced definitions cannot accidentally capture user references (Flatt 2016 §4).
  - `bound-identifier=? (a, b)`: `sym a = sym b andalso ScopeSet.equal (scopes a, scopes b)`.
  - `free-identifier=? (a, b)` at phase $p$: compares `resolve (a, p)` vs. `resolve (b, p)` (or same symbol when both are unbound).
  - `datum->syntax (template_id, datum)`: wraps `datum` with `template_id.scopes` and source span.
- **R6RS Phasing (`D6`):**
  - Each `(library ...)` tracks per-phase import sets (`phase 0` = run, `phase 1` = expand, `phase k` = `(meta k)`, negative phases permitted per R6RS §7.2).
  - In default `--phasing=explicit` mode (`--language=r6rs`), resolving an imported binding at phase $p$ verifies that the library imported it for phase $p$, raising an exact R6RS syntax violation otherwise.
  - Under `--phasing=implicit`, `(for ...)` clauses are still syntax-checked, while references automatically instantiate the exporting library at the needed phase.
  - Expand-time transformers (`define-syntax`, `let-syntax`, `letrec-syntax`, `syntax-case` rhs expressions) are compiled to `ScmCore` and evaluated immediately in `ScmInterp` (with `call/cc` guarded from escaping across expansion boundaries per R6RS §12.3).
- **`UnitStore` serialization (`M24`):** Because Flatt scopes are plain integers and bindings are flat `(sym, phase, ScopeSet, target)` rows, serializing an exported macro library into `ScmIface` stores its exported binding table, its local scope-ID remapping base, and the `ScmCoreText` (or binary codec) of its transformer closures—with no cyclic lazy-wrap closures to pickle!

### `ScmCore` IR, `ScmInterp`, and `ScmToMid` lowering

`ScmCore` (`lib/language/scheme/core/core.sml`) is `rscheme`'s analog of `rhc`'s `Core` and `rprolog`'s `Wam`:

```sml
datatype arity = Fixed of int | AtLeast of int   (* (lambda (x y) ...) vs (lambda (x . rest) ...) *)

datatype core_exp =
    Lit of ScmVal.const_datum                    (* immutable literal datum *)
  | Var of int                                   (* lexically resolved stamp *)
  | Global of lib_ref * int                      (* cross-unit / top-level global slot *)
  | SetVar of int * core_exp                     (* eliminated by assignment conversion into Box set! *)
  | SetGlobal of lib_ref * int * core_exp
  | Lam of {id : int, name : string option, clauses : (arity * int list * core_exp) list, span : Source.span}
  | App of core_exp * core_exp list * Source.span
  | If of core_exp * core_exp * core_exp
  | Begin of core_exp list
  | Let of (int * core_exp) list * core_exp
  | LetrecStar of (int * core_exp) list * core_exp
  | PrimOp of string * core_exp list * Source.span  (* inlined known primitives: +, -, *, <, car, cdr, eq?, ... *)
  | CallCC of core_exp * Source.span
  | Values of core_exp list
  | CallWithValues of core_exp * core_exp * Source.span
```

**Optimization passes on `ScmCore` before `Mid`:**
1. **`LetrecFix` (Waddell–Sarkar–Dybvig 2005):** Splits `LetrecStar` into pure `Let`, pure recursive `Lam` groups (`Mid.Fun`—zero boxes!), and complex boxed bindings (with R6RS `<uninitialized>` checks where needed).
2. **`AssignConv`:** Boxes ONLY lexical variables that are targets of `SetVar` (`Box.new` / `Box.get` / `Box.set!`), leaving immutable lexical variables as pure SSA `Mid` variables.
3. **`CoreOpt`:** Known-call arity resolution (direct jump to the matching `case-lambda` clause!), `(call-with-values (lambda () body) consumer)` fusion (passing results directly to `consumer` without allocating `MultiVal`!), constant folding of pure exact/boolean/char/string ops, and primitive specialization (`+`, `-`, `*`, `=`, `<`, `car`, `cdr`, `cons`, `pair?`, `null?`, `eq?`, `vector-ref`, `bytevector-u8-ref`).
4. **`ContFree` analysis (`D4`):** Marks a procedure `cont_free = true` iff it transitively contains no `CallCC`, no `dynamic-wind`, no `raise-continuable`, and no unknown higher-order calls.

**Lowering `ScmToMid` to unchanged `Mid`:**
- **General CPS calling convention:** Every procedure `f` has a CPS entry `f_cps(k : scm_val -> unit, arg1, ..., argN) : unit` (for fixed arity $N \le 4$ or packed `scm_val vector` for variadic / high-arity procedures, tuned in `E4`), where `k` is a `Mid` closure taking a single `scm_val` (with `MultiVal` carrying 0 or $\ge 2$ values on the rare multi-value path—benchmarked against alternative conventions in `E3`).
- **Proper tail recursion (TCO):** Every Scheme tail call lowers to a `Mid` tail call `App (callee, k :: args)` (`TAILCALL`/`TAILCALLK` in `Regs`/`Stack`), guaranteeing $O(1)$ VM stack usage across arbitrary mutual recursion.
- **`call/cc` and `dynamic-wind`:**
  - Runtime dynamic state holds `winders : winder list ref`, `handlers : proc_val list ref`, and `params : param_map ref`.
  - `(call/cc proc)` reifies `Cont {k = k, winders = !winders, handlers = !handlers, params = !params}` and tail-calls `proc_cps(k, cont_val)`.
  - Invoking `cont_val` computes the lowest common ancestor of `!winders` and `target.winders`, runs outgoing `after` thunks and incoming `before` thunks in CPS, restores `handlers`/`params`, and tail-calls `target.k(arg)`.
- **`with-exception-handler`, `raise`, `raise-continuable`, `guard`:**
  - `with-exception-handler` dynamically binds `handlers := h :: !handlers` via a winder/state frame (never wrapping CPS tail calls in `Mid.Handle`!).
  - `raise-continuable(obj)` pops the top handler `h` for the duration of the call and calls `h(k_restore_and_continue, obj)`—so if `h` returns `v`, execution resumes at the continuation of `raise-continuable` with `v`!
  - `raise(obj)` calls `h(k_non_continuable_error, obj)`—if `h` returns normally, it raises a secondary `&non-continuable` exception per R6RS §7.1 / R7RS §6.11!
  - `guard` expands cleanly to `call/cc` + `with-exception-handler` + `dynamic-wind` per the exact R6RS/R7RS semantics.
- **Selective direct-style twins (`D4`):**
  - For `cont_free` procedures, `ScmToMid` emits a direct-style twin `f_direct(a1..an) : direct_res` running on Rune's value stack via `CALLK`/`TAILCALLK` with zero continuation-closure allocations.
  - **Soundness with `with-exception-handler`:** If a direct-style function is provably total (no possible runtime error, e.g., pure control/pair/symbol checks) it returns `scm_val` directly; if it can encounter a runtime error (e.g., division by zero or type mismatch on an untyped parameter), it returns a lightweight `Ok v | RaiseErr obj` (or checks a runtime error flag) so the CPS caller immediately dispatches to the active Scheme `with-exception-handler` in exact dynamic extent! (Evaluated and tuned in `E1`.)

### Split frozen SML support layers ABI (`D7`)

1. **`bin/rscheme.support.layer` (always linked):** Compiled by `bin/rune --units` (`registers/` + `stack/`) from `lib/language/scheme/runtime/support_entry.sml` (pulling in `lib/unicode`, `lib/rational`, `lib/math`, `lib/random`). Contains `ScmVal`, numeric tower, cycle-safe `equal?`, `dynamic-wind`/exceptions, records, conditions, ports/transcoders, bytevectors, hash tables, enums, and primitive ops. Emits deterministic `support.abi` manifest.
2. **`bin/rscheme.eval.layer` (linked on demand):** Compiled by `bin/rune --units` (`registers/` + `stack/`) on top of `bin/rscheme.support.layer` from `lib/language/scheme/runtime/eval_entry.sml`. Bundles `ScmLexer`, `ScmReader`, Flatt `ScmExpand`, `ScmCore` lowering, and `ScmInterp`. `ScmDriver` inspects the program's transitive import/free-variable graph: if `eval`, `load`, `environment`, or `interaction-environment` is reachable, `Link.link` appends `bin/rscheme.eval.layer`; otherwise only `bin/rscheme.support.layer` is linked.
3. **Seamless CPS interoperability:** Compiled `Mid` closures and `ScmInterp` closures both inhabit `ScmVal.Proc` with identical CPS entry signatures `val * cont -> unit`, so `eval`'d code can call compiled closures, pass lambdas back to compiled higher-order functions, and invoke `call/cc` across compiled/interpreted frames without restriction.

### Public SML signatures

#### 1. `lib/unicode` addition — `UNICODE_CASE_FOLD` (`lib/unicode/case_fold_sig.sml`, host-portable, `M1`)

```sml
(* Full Unicode case folding (CaseFolding.txt, C+S+F) and full string case
   mappings (SpecialCasing.txt unconditional rules plus Greek Final_Sigma),
   generated from Unicode 18.0.0 by `bin/rune-generate unicode`.

   Area: Unicode *)
signature UNICODE_CASE_FOLD =
sig
  val version : string

  (* Simple single-code-point case fold (CaseFolding.txt statuses C and S).
     Used by R6RS `char-foldcase` and R7RS `char-foldcase`. *)
  val foldCodePoint : int -> int

  (* Full multi-code-point case fold (CaseFolding.txt statuses C and F),
     e.g. U+00DF ("ß") -> [0x73, 0x73] ("ss"). *)
  val foldCodePointFull : int -> int list

  (* Full Unicode string case transformations on UTF-8 strings and on
     Unicode scalar value vectors (including SpecialCasing.txt multi-char
     mappings and context-sensitive Greek Final_Sigma). *)
  val foldString : string -> string
  val toUpperString : string -> string
  val toLowerString : string -> string
  val toTitleString : string -> string

  val foldCodes : int vector -> int vector
  val toUpperCodes : int vector -> int vector
  val toLowerCodes : int vector -> int vector
  val toTitleCodes : int vector -> int vector

  (* Case-insensitive Unicode comparison via full case folding (C+F). *)
  val compareCI : string * string -> order
  val equalCI : string * string -> bool
end
```

#### 2. `lib/rational` addition (`lib/rational/rational_sig.sml`, Rune-only, `M2`)

```sml
  (* `rationalizeExact (x, eps)` is the simplest exact rational in
     `[x - eps, x + eps]` minimizing denominator `q > 0` and then `|p|`, or
     `NONE` when `eps < 0`, computed via exact Stern-Brocot / continued-fraction
     bounds. Matches R4RS/R5RS/R6RS/R7RS `(rationalize x y)` on exact inputs
     (with Scheme taking `|y|` before calling).

     Example: `Option.map toString (rationalizeExact (make (IntInf.fromInt 3, IntInf.fromInt 10), make (IntInf.fromInt 1, IntInf.fromInt 10))) = SOME "1/3"` *)
  val rationalizeExact : t * t -> t option
```

#### 3. `lib/language/scheme` layered library boundaries

- **`syntax/syntax.build` (`SCM_LEXER`, `SCM_READER`, `SCM_DATUM`, `SCM_PRINT`):** Dialect-configured UTF-8 lexer (`ieee | r4rs | r5rs | r6rs | r7rs-small`, case-fold state, `#!fold-case`/`#!no-fold-case`), datum AST with `Source.span` and datum-label graph reconstruction (`#n=`/`#n#`), full Scheme numeric literal parser (Clinger 1990 accurate decimal float conversion), and cycle-aware printer (`Write`, `WriteShared`, `WriteSimple`, `Display`).
- **`expand/expand.build` (`SCM_SCOPES`, `SCM_SYNTAX_OBJ`, `SCM_EXPAND`, `SCM_EXPAND_LINT`):** Flatt sets-of-scopes kernel, syntax-object predicates, `syntax-rules` & `syntax-case` pattern/template compilers, phase-checked expander (explicit default + implicit mode), and `ScmExpandLint`.
- **`library/library.build` (`SCM_LIBRARY`):** Unified internal library IR shared by R6RS `(library ...)` (version matching + phase imports) and R7RS `(define-library ...)` (`cond-expand`, `include`, `include-ci`, `include-library-declarations`), with strict `--language` namespace isolation.
- **`core/core.build` (`SCM_CORE`, `SCM_LETREC`, `SCM_CORE_TEXT`, `SCM_CORE_LINT`, `SCM_INTERP`):** `ScmCore` IR, Waddell–Sarkar–Dybvig `letrec*` fixer, assignment conversion, round-trip S-expression text codec, static validator, and CPS reference interpreter (with live REPL/debugger hooks and bounded tail-call trace ring!).
- **`lower/lower.build` (`SCM_OPT`, `SCM_TO_MID`, `SCM_SUPPORT_ABI`):** `ScmCore` optimizer, continuation-freedom analyzer, CPS + selective direct-style `Mid.program` builder, and ABI manifest loader.
- **`runtime/runtime.build` & `runtime/eval_runtime.build`:** `ScmVal`, `ScmNum`, `ScmEqual`, `ScmControl`, `ScmRecords`, `ScmPorts`, `ScmBytevec`, `ScmHashtab`, `ScmEnums`, `ScmPrims`, and on-demand `ScmEvalBridge`.

### Interactive REPL & Scheme debugger architecture (`src/rscheme/repl/`)

Mirrors `prolog-repl.md` directly, reusing `lib/terminal` (`LineEdit`, `LineEdit.readKey`, `TerminalSession`, `History`, `Style`, `Key`, `Emulator`), `lib/pretty`, and Rune's `Color` palette with zero coupling to `src/repl/`:

```text
src/rscheme/repl/
  repl_session.sml    # live ScmInterp session, interaction-environment, loaded library table,
                      # $1/$2 result history, active --language/--ext/--phasing, cross-prompt call/cc
  repl_front.sml      # lib/terminal LineEdit + TerminalSession + Color + XDG init/history
  repl_scan.sml       # balanced S-expr multi-line completeness scanner over ScmLexer
  repl_highlight.sml  # token-level Scheme syntax highlighter (keywords, literals, comments, delim depth)
  repl_complete.sml   # context-aware Tab completion & inline hints (env bindings, libraries, files, ,cmds)
  repl_print.sml      # cycle-aware pretty printer (write/write-shared, multiple values, truncation depth)
  repl_commands.sml   # non-colliding ,commands (,help ,load ,import ,expand ,expand1 ,core ,language ,ext
                      # ,time ,stats ,trace ,untrace ,break ,unbreak ,bt ,keys ,color ,clear ,quit)
  repl_debug.sml      # debugger state & sub-REPL (bounded tail-call ring, breakpoints, ,bt/,up/,down/,frame,
                      # ,locals/,step/,next/,finish/,continue/,abort, Ctrl-C action menu via LineEdit.readKey)
  repl_loop.sml       # top-level loop, nested debug REPL levels, Ctrl-C interrupt handler
```

- **XDG paths (separate from Rune and `rprolog`):** `$XDG_CONFIG_HOME/rscheme/init.scm` (`~/.config/rscheme/init.scm`, skipped with `--no-init`) and `$XDG_STATE_HOME/rscheme/history` (`~/.local/state/rscheme/history`, limit 1000 via `History.load`).
- **Prompts:** `rscheme> ` (or `[r7rs] > `, `[r6rs] > `, `[r5rs] > `, `[debug 1] > ` inside nested exception/breakpoint debug levels).
- **Bounded tail-call trace ring:** `ScmInterp` maintains a fixed-size (default 64-entry) circular buffer of recent tail-call `(proc_name, span)` records with zero heap growth, so `,bt` displays both active continuation frames and the preceding tail-call trail while preserving exact $O(1)$ tail-call space!

### CLI options (`bin/rscheme`)

| Option | Behavior |
|---|---|
| *(no files, no `-e`/`-o`/`--check-only`)* | Auto-enter interactive REPL (default `--language=r7rs-small`) |
| `FILE...` | Execute Scheme program/script directly on `ScmInterp` |
| `-i`, `--repl` | Enter interactive REPL after loading `FILE...` / running `-e EXPR` |
| `-e EXPR`, `--eval EXPR` | Evaluate `EXPR` (with `-o`, bake `EXPR` as program entry) |
| `-o FILE.rbc` | Compile to Rune bytecode through `Mid`, linking `bin/rscheme.support.layer` (+ `bin/rscheme.eval.layer` if needed) & `bin/rscheme.layer` |
| `--language=LANG` | Select standard: `ieee`, `r4rs`, `r5rs`, `r6rs`, `r7rs-small` (default) |
| `--phasing=explicit\|implicit` | R6RS library phasing enforcement: `explicit` (default) or `implicit` |
| `--ext=LIST` | Enable opt-in extensions (`srfi`, `srfi-1`..`srfi-151`, `r4rs-macros`); none enabled by default |
| `-I DIR`, `--lib-dir DIR` | Prepend directory to R6RS/R7RS library search path |
| `--check-only`, `--parse-only`, `--expand-only` | Stop after parsing / hygienic expansion / `ScmCoreLint` without executing or emitting `.rbc` |
| `--dump-tokens`, `--dump-ast`, `--dump-expanded`, `--dump-core`, `--print` | Front-end, expanded-syntax, and `ScmCore` inspection tools |
| `--read-core FILE` | Read `ScmCoreText` and execute on `ScmInterp` or compile with `-o` |
| `--dump-after=STAGE`, `--pass-stats`, `--lint[=0..3]`, `--fuel=N`, `-O0\|-O1\|-O2`, `--target=registers\|stack` | Standard Rune `MidPipeline` diagnostic and codegen options |
| `--store DIR`, `--no-store`, `--layer DIR`, `--snapshot DIR`, `--whole`, `--verify-store`, `--show-units`, `--prune-store DIR` | Separate compilation and snapshot controls (matching `rhc` and `rprolog`) |
| `-q`, `--quiet`, `--basic`, `--color=auto\|always\|never`, `--no-init`, `--history=FILE`, `--no-history`, `--keys=emacs\|vi` | Interactive REPL terminal options (matching `rprolog`) |

---

## Changes to Rune — minimal now, and the wishlist for `ir-and-optimization.md`

### Touches inside the Rune repository in this roadmap

- **`lib/unicode/` & `tools/generate/unicode.sml` (`M1`):** Add host-portable `CaseFold` (`case_fold_data.sml`, `case_fold_sig.sml`, `case_fold.sml`), wire into `lib/unicode/library.build`, `tests/lib/unicode/`, and `tests/runner/libhosts.sml` (verified on all 6 SML host compilers + `runedoc`).
- **`lib/rational/` (`M2`):** Add `rationalizeExact : t * t -> t option` to Rune-only `lib/rational` (`make test-lib` + `runedoc`).
- **`lib/compiler/library.build`:** Add `../../rscheme.build` and `../../tests/scm/abi/support_abi.build` to `friends` (1 line).
- **Build, test, install & docs wiring:** `Makefile` (`rscheme`, `rscheme.plan` in `RUNE_ONLY_PLANS`, `bin/rscheme.support.layer`, `bin/rscheme.eval.layer`, `bin/rscheme.layer`, `test-rscheme`, `dist`), `scripts/install.sh`, `tests/runner/` (`scm*.sml`), `AGENTS.md` (documenting the Rune-only exception for `lib/language/scheme` and `src/rscheme`), `docs/architecture.md`, `docs/testing.md`, `docs/units.md`, `docs/lib/README.md`, and `docs/rscheme.md`.
- **Completely untouched:** `lib/compiler/core/mid.sml`, `lib/compiler/backend/low.sml`, `Lower`, `Regs`, `Stack`, `src/isa/`, `runtime/`, `lib/basis/`, `lib/terminal/`, `rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`, `rhc.plan`, and `rprolog.plan`.

### Recorded Mid / IR / VM wishlist for [`docs/plans/performance/ir-and-optimization.md`](../performance/ir-and-optimization.md) (not done here)

Every item below specifically accelerates compiled Scheme (`rscheme`) while also delivering major speedups to Rune/SML97, `rhc`, and/or `rprolog`:

1. **Contification in `Mid` (`Fluet & Weeks 2001` / MLton):** Converts known continuations called exclusively in tail position into zero-allocation `Mid.Join` points. For CPS-compiled Scheme (and CPS `rprolog`), this eliminates continuation-closure allocations across almost all non-escaping control flow without needing ad-hoc front-end direct-style heuristics. *(Very high payoff for Scheme + Prolog + CPS SML.)*
   *Answered by [mid-proposals](../ir/mid-proposals.md):* D3 gives Mid recursive join points (`JoinRec`, M4) and D4 makes them by loopification in Simplify (M5), which runs on whole programs only; contification by dominators and GHC's rule before Lift go to ir-and-optimization (D4, D11). rscheme compiles by units, so it makes its own: see item 2.
2. **Recursive join points (`JoinRec`) in `Mid` + loop back-edge live ranges in `Regs`/`Stack`:** Today `Mid.Join` jumps forward only, forcing Scheme named-`let` loops (`(let loop ((i 0) (acc 0)) ...)`) and tail-recursive list/vector/bytevector traversals into function calls that `Simplify` will not inline. `JoinRec` turns Scheme's core iteration idiom into tight Tier 2 register loops. *(Very high payoff for Scheme + Prolog + SML97.)*
   *Answered by mid-proposals:* `JoinRec` lands in Mid (D3, M4) with its parameters' representations from their types (D13, M3); a named `let` called once from outside by a tail call, whose every call in its own body is a saturated tail call, is to be made a `JoinRec` by ScmToMid (D10, M7), after M4, kept only if the r7rs kernels gain at tier 2. Not yet done. Loop liveness in Regs and Stack goes to ir-and-optimization (D11).
3. **Immediate sub-tagging & transparent single-field constructors (`Rep`, `Lower`, `LowShapes`, `masm.c`):** Allowing small tagged immediates (e.g., `Fixnum`, `Char`, `Bool`, `Nil`, `Eof`, `Void`, `Sym` IDs packed directly into 64-bit tagged words invisible to GC) and unboxing single-field constructors eliminates the extra `ScmVal.Num(Real(Fix n))` double-indirection on every Scheme integer and character operation. *(Very high payoff for Scheme + Prolog + dynamic/AST-heavy SML.)*
   *Answered by mid-proposals:* immediates and unboxed constructors go to ir-and-optimization (D7 A). What the brief measured was mostly rscheme's own: two flonums now take an inline fast path in `+`, `-`, `*` and the comparisons (D10, M7; E5: `sumfp` -90.58% of instructions, `mbrot` -87.14%).
4. **Multi-value unboxed register returns & known-arity varargs calling convention:** Returning `(val0, val1, ...)` or `(ok_tag, val)` directly in VM registers across units avoids heap-allocating `MultiVal` vectors for `values`/`call-with-values` and eliminates wrapper overhead on checked direct-style returns (`D4`). *(High payoff for Scheme + Prolog + `rhc` + SML.)*
   *Answered by mid-proposals:* no multi-value form in Mid (D6 E); results-in-globals, which runs on whole programs only, returns its values in the VM's own area (M6). rscheme's `MultiVal` and `errFlag` are fixed in its front end (D6, D10, M7): a local procedure every return of which gives the n values its consumer takes gets a direct twin that returns a tuple, so `call-with-values` and `let-values` fed by it allocate no `MultiVal`; the support layer is imported as known functions and the error flag is read from its cell, not through a call.
5. **Escape-analyzed stack/scalar replacement & effect/alias annotations in `Mid`:** Distinguishing read-only loads from heap writes and scalar-replacing non-escaping `Box` (`ref`) cells lets `Mid` unbox local `set!` variables and short-lived pairs/closures, and hoist repeated `car`/`cdr`/`vector-ref` checks across pure expressions. *(High payoff for all four languages.)*
   *Answered by mid-proposals:* effect summaries and a CSE of pure steps go to ir-and-optimization with E6's prototype (D8 A); hoisting a repeated tag test is largely built, since Simplify decides a second test of a variable it has tested.
6. **Binary `Pickle` codec for unit IRs + per-unit `.rbu` lowering:** As measured in `rprolog` `E7` and `rhc` Issue 38, deserializing cached text IRs on link misses dominates incremental compile time. A shared binary codec for `Mid`/front-end IRs plus per-unit `.rbu` lowering makes multi-library R6RS/R7RS incremental builds sub-second. *(High payoff for `rscheme`, `rhc`, and `rprolog`.)*
   *Answered by mid-proposals:* the drivers' work, not Mid's: routed to rscheme's and rprolog's own lists (D11).
7. **Optional future VM / ISA tier — native delimited/one-shot continuations (segmented stacks / OCaml 5-style fibers):** If a future concurrent-runtime roadmap adds native heap-allocated stack segments or delimited fibers to the VM, `rscheme` could run general Scheme in direct style while supporting both multi-shot `call/cc` (via segment copying) and SRFI-18 threads—making CPS conversion optional rather than mandatory. *(Future runtime roadmap; zero blocker today thanks to CPS.)*
   *Not in mid-proposals' brief:* a runtime's question, for a concurrent-runtime roadmap.

---

## Decisions

| Decision | Summary | Status |
|---|---|---|
| D1. Scheme vs. ANSI Common Lisp | **Scheme-only (`rscheme`, `lib/language/scheme`, `src/rscheme`, `share/rscheme`)**; defer ANSI Common Lisp to its own separate compiler & roadmap (`rcl`) | **Decided 2026-12-09** |
| D2. Standards & default `--language` | Full strict conformance for `ieee` (IEEE 1178-1990), `r4rs`, `r5rs`, `r6rs` (Report + all 19 stdlibs), and `r7rs-small` (**default**, all 16 stdlibs); `#f` distinct from `'()` everywhere | **Decided 2026-12-09** |
| D3. Target IR & Scheme Core IR | Dedicated `ScmCore` IR (`ScmCoreText`, `ScmCoreLint`, CPS `ScmInterp` oracle) compiling directly to unchanged `Mid` (`lib/compiler/mid.build`; 1-line `friends` entry) | **Decided 2026-12-09** |
| D4. Control lowering to `Mid` | CPS `f(k, args...)` (exact TCO, multi-shot `call/cc`, `dynamic-wind`, `raise-continuable`) **plus** selective direct-style twins for provably continuation-free procedures (preserving `with-exception-handler` soundness) | **Decided 2026-12-09** |
| D5. Hygienic macro expander | **Single Flatt sets-of-scopes expander** (flip-scopes + use-site scopes, powering R5RS/R7RS `syntax-rules` and full R6RS `syntax-case`); no dual `--expander=flatt\|dybvig` | **Decided 2026-12-09** |
| D6. R6RS phasing model | **Strict explicit phasing** by default under `--language=r6rs` (matching R6RS §7.2 & `plt-r6rs`), with `--phasing=implicit` flag for Chez/Guile compatibility | **Decided 2026-12-09** |
| D7. Runtime `eval`/`load` & support layers | **Split frozen Rune-only SML support layers:** lean `bin/rscheme.support.layer` always linked + `bin/rscheme.eval.layer` (reader + Flatt expander + `ScmInterp`) linked on demand only when `eval`/`load`/`environment`/`interaction-environment` is used (zero `Mid`/`rt_link` bundled) | **Decided 2026-12-09** |
| D8. Unicode full case folding | Add **host-portable `CaseFold`** (`CaseFolding.txt` C+S+F + `SpecialCasing.txt` + `Final_Sigma`) directly to `lib/unicode` via `bin/rune-generate unicode` (`make test-lib-hosts` + `runedoc`) | **Decided 2026-12-09** |
| D9. Numeric tower & `lib/rational` | Add exact **`rationalizeExact`** to Rune-only `lib/rational`; reuse `lib/math` `Complex` and `lib/random`; keep full Scheme numeric tower (63-bit fixnums, GMP `IntInf`, `lib/rational`, binary64 flonums, per-component exact/inexact complex) in `lib/language/scheme/runtime` | **Decided 2026-12-09** |
| D10. R6RS / R7RS namespace isolation | **Strictly segregated by `--language`** (no cross-importing between `(rnrs ...)` and `(scheme ...)`); shared internal implementation under `share/rscheme/common/` | **Decided 2026-12-09** |
| D11. Separate compilation & snapshots | Per-library units in Rune's `UnitStore` with `ScmIface` (serializing exported values, Flatt transformers & scope sets, versions, `ScmUsage`), precompiled `bin/rscheme.layer` snapshot verified byte-identical to `--whole` | **Decided 2026-12-09** |
| D12. Opt-in SRFI bundle | **18-SRFI core bundle** (`1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151`) strictly behind `--ext=srfi` / `--ext=srfi-N` (zero leakage in strict mode); R7RS-large & SRFI-18/115/125/128 deferred | **Decided 2026-12-09** |
| D13. Interactive REPL architecture | Built directly into `rscheme` (`src/rscheme/repl/`, independent of Rune's SML REPL) over live `ScmInterp` + `lib/terminal` (`LineEdit`/`TerminalSession`/`History`) + `,commands` + separate XDG paths (`~/.config/rscheme/init.scm`, `~/.local/state/rscheme/history`) | **Decided 2026-12-09** |
| D14. Interactive Scheme debugger | Included in this roadmap: call/return `,trace`/`,untrace`, breakpoints, bounded tail-call trace ring (preserving $O(1)$ TCO), `Ctrl-C` interrupt menu, and debug sub-REPL (`,bt`, `,up`/`,down`, `,frame`, `,locals`, `,step`/`,next`/`,finish`/`,continue`, `,abort`) | **Decided 2026-12-09** |
| D15. Differential oracles | Required installed: **`chezscheme 9.5.8`**, **`racket 8.10`** (`plt-r5rs`, `plt-r6rs`), **`guile 3.0.9`** (`--r6rs`, `--r7rs`); optional/recommended **`chibi-scheme`** gated via `Test.requires` as strict second R7RS-small oracle | **Decided 2026-12-09** |
| D16. External conformance & benchmarks | `bin/rune-external scmconf` running Jaffer `r4rstest`/`r5rstest`, PLT/Larceny R6RS suite, Chibi `r7rs-tests.scm`, and Clinger `r7rs-benchmarks` | **Decided 2026-12-09** |
| D17. Host build rule | `lib/language/scheme` and `src/rscheme` are Rune-only (`rscheme.plan` in `RUNE_ONLY_PLANS`, documented in `AGENTS.md`); `lib/unicode` additions remain 100% host-portable (`tests/runner/libhosts.sml`) | **Decided 2026-12-09** |
| D18. Mid / VM changes | **Zero** changes to `Mid`, `Low`, bytecodes, or VM in this roadmap; full wishlist recorded for `docs/plans/performance/ir-and-optimization.md` | **Decided 2026-12-09** |
| D19. Direct-style threshold & error-return encoding | **Selective direct-style twins with global error-flag bailout (`errFlag : bool ref` + `errVal : scm_val ref`) for fallible `cont_free` procedures and unchecked `scm_val` return for total `cont_free` leaves:** settled on `E1` (unchecked cuts Tier-2 ins 18.2% and bytes 49.7%; error-flag matches `41.01 ms` Tier-2 and `126.92 MB` vs. `185.09 MB` for `Ok`/`Err` wrappers while preserving exact `with-exception-handler` dynamic extent) | **Decided 2026-12-09** |
| D20. `ScmVal` hot-path layout (`Fixnum` / `Pair` / `obj_id`) | **Flat `Fix of int` and `Flo of real` directly on `scm_val` + `Pair of scm_val ref * scm_val ref * bool` + lazy `obj_id`:** settled on `E2` (flat `Fix`/`Flo` + 2-ref `Pair` cuts Tier-2 ins 33.5%, bytes 44.7%, objects 46.7%, and wall 42.1% vs. nested `Num(Real(...))` + 2-slot array; lazy `obj_id` saves 11.9% ins and 10.9 MB vs. eager `obj_id`) | **Decided 2026-12-09** |
| D21. Multiple-values continuation convention | **Single-arg `k : scm_val -> unit` with `MultiVal of scm_val vector` sentinel + `call-with-values` fusion in `ScmOpt`:** settled on `E3` (zero overhead on single-value loops; `call-with-values` fusion cuts Tier-2 wall 3.49x `32.20 ms → 9.23 ms`, bytes 62.3%, and objects 70.7% vs. unfused `MultiVal`, beating 2-arg `k` by 17.3% wall and 34.0% bytes) | **Decided 2026-12-09** |
| D22. Procedure / variadic / `case-lambda` entry layout | **Specialized fast-entry closures (`Proc0`..`Proc4` + `ProcN` + `CaseLam`):** settled on `E4` (`2.40x` faster overall in Tier-2 JIT `46.04 ms` vs. `110.32 ms`, `3.83x` faster on fixed calls, `3.88x` faster on `case-lambda`, `-24.0%` bytes, `-3.00M` objects vs. uniform `ProcVec`) | **Decided 2026-12-09** |

---

## Planned experiments (`E1`–`E7`)

All experiments run on Linux x86-64 under `--heap-limit 536870912`, recording `--count` VM instructions, allocated bytes, object counts, GCs, and wall times across `ScmInterp`, `runevm` (Tiers 0/1/2), `runevm-stack`, and `runeopt`, compared against `chezscheme 9.5.8`, `racket 8.10`, and `guile 3.0.9`:

- **`E1` (CPS vs. Selective Direct-Style & Exception-Safe Bailout — settled `D19`, `tests/scm/experiments/results_e1_e4.txt`):** Hand-lowered `Mid` kernels (`e1_cps`, `e1_direct_unchecked`, `e1_direct_okerr`, `e1_direct_flag`, all producing `checksum=5792180` across `-O2`, `-O0`, `runevm-stack`, `runeopt`, and `chezscheme`/`plt-r6rs`/`guile`) on `tak(18,12,6)x10 + fib(30) + nrev(30)x1000 + cpstak(18,12,6)x5 + ctak(18,12,6)x5`:
  - `e1_cps`: Tier-2 `55.63 ms` (`85,023,475` ins, `252.16 MB`, `10.26M` objs), Stack `585.55 ms`, `runeopt` `159.03 ms`.
  - `e1_direct_unchecked`: Tier-2 `43.23 ms` (`69,525,913` ins, `126.92 MB`, `6.63M` objs), Stack `600.60 ms`, `runeopt` `104.41 ms`.
  - `e1_direct_okerr`: Tier-2 `40.35 ms` (`80,432,735` ins, `185.09 MB`, `10.26M` objs), Stack `594.43 ms`, `runeopt` `126.22 ms`.
  - `e1_direct_flag`: Tier-2 `41.01 ms` (`80,432,734` ins, `126.92 MB`, `6.63M` objs), Stack `444.92 ms`, `runeopt` `132.48 ms`.
  - External R6RS oracles (`ref_scheme.scm`, incl. startup): `chezscheme 9.5.8` `103.58 ms`, `plt-r6rs` `951.38 ms`, `guile 3.0.9` `5461.39 ms`.
- **`E2` (`ScmVal` Layout — settled `D20`, `tests/scm/experiments/results_e1_e4.txt`):** `fib(30) + sumfp(100000) + nrev(30)x1000 + deriv x10000 + eq-id 200k` (`checksum=5007072040`):
  - `e2_flat_lazy` (flat `Fix`/`Flo` + 2-`ref` `Pair` + lazy `obj_id`): Tier-2 `49.18 ms` (`74,826,709` ins, `142.67 MB`, `8.23M` objs), Stack `553.36 ms`, `runeopt` `172.12 ms`.
  - `e2_flat_eager` (eager `obj_id`): Tier-2 `47.71 ms` (`83,737,011` ins, `153.59 MB`, `8.23M` objs), Stack `559.93 ms`, `runeopt` `159.03 ms`.
  - `e2_nested` (nested `Num(Real(Fix/Flo))` + 2-slot array `Pair`): Tier-2 `84.92 ms` (`112,484,777` ins, `258.07 MB`, `15.45M` objs), Stack `887.95 ms`, `runeopt` `245.19 ms`.
- **`E3` (Multiple-Values Convention — settled `D21`, `tests/scm/experiments/results_e1_e4.txt`):** `sum(200k)x5 + floor/ x200k + partition(30)x5k` (`checksum=102866232148`):
  - `e3_multival_sentinel` (1-arg `k` + `MultiVal`): Tier-2 `32.20 ms` (`21,415,441` ins, `35.64 MB`, `1.57M` objs), Stack `132.69 ms`, `runeopt` `40.24 ms`.
  - `e3_two_arg_k` (2-arg `k (v0, rest)`): Tier-2 `11.16 ms` (`17,240,441` ins, `20.36 MB`, `0.82M` objs), Stack `90.37 ms`, `runeopt` `26.47 ms`.
  - `e3_cwv_fusion` (1-arg `k` + `MultiVal` + `call-with-values` fusion): Tier-2 `9.23 ms` (`16,220,441` ins, `13.44 MB`, `0.46M` objs), Stack `88.81 ms`, `runeopt` `24.48 ms`.
- **`E4` (Procedure Arity & `case-lambda` Dispatch — settled `D22`, `tests/scm/experiments/results_e1_e4.txt`):** fixed 1..4-arg calls (200k) + variadic `sum_var` (100k) + `case-lambda` 0..2 args (200k) (`checksum=125008250000`):
  - `e4_specialized` (`Proc0`..`Proc4` + `ProcN` + `CaseLam`): Tier-2 `46.04 ms` (`64,600,140` ins, `192.00 MB`, `6.20M` objs), Stack `354.78 ms`, `runeopt` `89.66 ms`.
  - `e4_uniform_vec` (uniform `ProcVec`): Tier-2 `110.32 ms` (`76,900,133` ins, `252.80 MB`, `9.20M` objs), Stack `483.69 ms`, `runeopt` `161.46 ms`.
- **`E5` (Real Scheme Workloads: Direct-Style vs. Full-CPS, `ScmInterp`, `-O0`/`-O2`, Native `runeopt` & Host Baselines — `tests/scm/experiments/results_e5_e7.txt`):** Run 2026-12-10 sequentially on Linux x86-64 (`--heap-limit 536870912`, median of 3 runs) across six R7RS-small kernels (`e5_numeric`, `e5_numeric_cps`, `e5_hof`, `e5_alloc`, `e5_callcc`, `e5_io_str`), all verified to identical checksums across `ScmInterp`, `runevm` (Tiers 0/1/2, `-O0`/`-O2`), `runevm-stack`, `runeopt`, `chezscheme 9.5.8`, `plt-r6rs` (Racket 8.10), `guile 3.0.9`, and `chibi-scheme 0.9.1`:

  | Workload (`checksum`) | `ScmInterp` | Tier 2 `-O2` (RSS) | Tier 2 `-O2` Instrs / Alloc / Objs | Tier 2 `-O0` | Stack `-O2` | `runeopt` | `chez` 9.5.8 | `plt-r6rs` | `guile` 3.0.9 | `chibi` 0.9.1 |
  |---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
  | `e5_numeric`: `tak(18,12,6)x10 + fib(30)` (`832110`) | 3,022.89 ms | **134.32 ms** (28.7 MiB) | 145.83M / 167.39 MB / 10.43M | 148.41 ms | 889.06 ms | 348.36 ms | 100.63 ms | 902.27 ms | 798.07 ms | 538.48 ms |
  | `e5_numeric_cps`: identical, forced full-CPS (`832110`) | 21,884.47 ms | 608.58 ms (28.7 MiB) | 773.91M / 1,085.50 MB / 50.21M | 862.10 ms | 5,594.78 ms | 1,473.47 ms | 118.48 ms | 990.09 ms | 950.38 ms | 506.19 ms |
  | `e5_hof`: `deriv x5000 + cpstak(18,12,6)x5` (`605035`) | 1,939.94 ms | **150.54 ms** (30.9 MiB) | 58.21M / 90.68 MB / 4.32M | 270.01 ms | 562.03 ms | 272.58 ms | 117.74 ms | 1,052.13 ms | 540.40 ms | 469.73 ms |
  | `e5_alloc`: `nqueens(8)x5 + puzzle` (`4602005`) | 6,796.95 ms | **291.41 ms** (32.2 MiB) | 230.33M / 327.09 MB / 12.05M | 372.22 ms | 1,751.47 ms | 586.98 ms | 136.45 ms | 1,087.52 ms | 492.19 ms | 501.91 ms |
  | `e5_callcc`: `ctak x5 + yin-yang(200)` (`22255`) | 1,347.03 ms | **137.73 ms** (28.9 MiB) | 48.28M / 95.59 MB / 3.71M | 153.42 ms | 470.16 ms | 277.17 ms | 94.36 ms | 931.34 ms | 4,846.47 ms | 1,726.61 ms |
  | `e5_io_str`: string ports `wc` + `CaseFold` (`405232200`) | 1,969.80 ms | **295.52 ms** (36.3 MiB) | 99.05M / 139.84 MB / 5.84M | 326.98 ms | 966.63 ms | 392.47 ms | 89.12 ms | 907.72 ms | 89.07 ms | 508.96 ms |

  - **Key `E5` findings:** Selective direct-style (`e5_numeric` vs. forced-CPS `e5_numeric_cps`) cuts Tier-2 wall time **4.53x** (`134.32 ms` vs. `608.58 ms`), VM instructions **5.31x** (`145.83M` vs. `773.91M`), heap bytes **6.48x** (`167.39 MB` vs. `1,085.50 MB`), and heap objects **4.81x** (`10.43M` vs. `50.21M`). Tier 2 beats `ScmInterp` by **6.7x–23.3x** (and **36.0x** on `e5_numeric_cps`), beats `plt-r6rs` on all 6 workloads (**3.1x–7.0x**), beats `chibi-scheme` on all 5 core/control/I/O workloads (**1.72x–12.5x**), and beats `guile 3.0.9` on 4 of 6 (reaching **35.2x** faster on `e5_callcc`: `137.73 ms` vs. `4,846.47 ms`), while staying within **1.28x–3.32x** of `chezscheme 9.5.8` end-to-end.

- **`E6` (Split Support Layers Footprint, Startup, Link Time & RSS — `tests/scm/experiments/results_e5_e7.txt`):**
  - **Frozen layer disk footprints:** `bin/rscheme.rbc` = **6,764,128 B** (6.45 MiB); `bin/rscheme.support.layer` = **6,983,023 B** (6.66 MiB: `registers/` 4,149,776 B / 182 units, `stack/` 2,833,247 B / 182 units); `bin/rscheme.eval.layer` (delta-filtered) = **2,561,467 B** (2.44 MiB: `registers/` 1,569,618 B / 45 units, `stack/` 991,849 B / 45 units); `bin/rscheme.layer` = **140,052,053 B** (133.56 MiB).
  - **Static reachability gate:** Non-`eval` programs (`e6_noeval_r7`, `e6_noeval_r5`) compile cleanly with `--eval-support /nonexistent`, while `e6_eval_r7` and `e6_eval_r5` fail when `eval.layer` is absent and link it cleanly when present.

  | Program (`--language`) | Target | `.rbc` Size | Compile Wall (RSS) | Startup T2 (RSS) | Startup T0 | Startup Instrs / Alloc / Objs | `runeopt` Size / Wall (RSS) |
  |---|---|---:|---:|---:|---:|---:|---:|
  | `e6_noeval_r7` (`r7rs-small`) | `registers` | **7,150,255 B** | 5,236.58 ms (342.0 MiB) | **89.22 ms** (28.6 MiB) | 78.17 ms | 564k / 1.33 MB / 50.9k | 53.51 MB / 152.58 ms (39.1 MiB) |
  | `e6_eval_r7` (`r7rs-small`) | `registers` | 8,634,994 B | 6,021.75 ms (407.9 MiB) | 189.05 ms (34.0 MiB) | 165.09 ms | 1,348k / 2.73 MB / 97.2k | 62.99 MB / 412.00 ms (45.9 MiB) |
  | `e6_noeval_r7` (`r7rs-small`) | `stack` | **3,952,973 B** | 5,009.29 ms (280.5 MiB) | 165.93 ms (28.9 MiB) | — | — | — |
  | `e6_eval_r7` (`r7rs-small`) | `stack` | 4,890,911 B | 12,199.88 ms (360.3 MiB) | 379.48 ms (34.7 MiB) | — | — | — |
  | `e6_noeval_r5` (`r5rs`) | `registers` | **2,580,855 B** | 3,366.27 ms (124.8 MiB) | **72.04 ms** (12.5 MiB) | 59.88 ms | 134k / 0.25 MB / 9.1k | 16.92 MB / 97.41 ms (15.5 MiB) |
  | `e6_eval_r5` (`r5rs`) | `registers` | 4,065,042 B | 3,793.20 ms (184.4 MiB) | 113.45 ms (17.9 MiB) | 121.97 ms | 917k / 1.65 MB / 55.4k | 26.39 MB / 121.69 ms (23.0 MiB) |
  | `e6_noeval_r5` (`r5rs`) | `stack` | **1,524,813 B** | 2,417.53 ms (107.6 MiB) | 107.62 ms (11.8 MiB) | — | — | — |
  | `e6_eval_r5` (`r5rs`) | `stack` | 2,462,454 B | 3,384.33 ms (153.9 MiB) | 137.23 ms (17.9 MiB) | — | — | — |

  - **Key `E6` findings:** Omitting `bin/rscheme.eval.layer` saves **1.48 MB** on register `.rbc` files (**-17.2%** R7RS, **-36.5%** R5RS), **0.94 MB** on stack `.rbc` files (**-19.2%** R7RS, **-38.1%** R5RS), **9.48 MB** on `runeopt` native binaries, **16.0%–30.2%** startup RSS, and cuts startup wall time **1.57x–2.12x** (startup instructions **2.39x–6.86x**).

- **`E7` (Separate Compilation, Macro Serialization & Snapshot Speed — `tests/scm/experiments/results_e5_e7.txt`):** Multi-library R7RS (`tests/scm/experiments/e7_r7rs`: 4 user libraries + 5 stdlibs, `.rbc` = 7,239,343 B) and explicit-phasing macro-heavy R6RS (`tests/scm/experiments/e7_r6rs`: `syntax-case` / `quasisyntax` / `make-variable-transformer` across 4 user libraries + 14 `(rnrs ...)` stdlibs, `.rbc` = 18,929,111 B):

  | Project & Mode | Wall (ms) | Peak RSS (MiB) | `rscheme` VM Instrs | Compiled / Cached | Byte-Identity (`--whole`) |
  |---|---:|---:|---:|---|---|
  | **`E7A-R7RS` (`-O2 -o`)** `--whole` | 14,711.69 | 327.8 | 3,861.18M | 9 / 0 | baseline (7,239,343 B) |
  | `E7A-R7RS` cold (`--store`, no snapshot) | 14,893.46 | 374.9 | 4,063.55M | 9 / 0 | **PASS** |
  | `E7A-R7RS` snapshot + cold overlay | 12,051.15 | 342.3 | 3,888.17M | 5 / 4 | **PASS** |
  | `E7A-R7RS` **warm (all cached + link memo)** | **2,521.40** | **89.4** | **704.44M** (**5.48x** fewer) | **0 / 9** | **PASS** |
  | `E7A-R7RS` incr body edit (`e7/stats.sld`) | 13,639.19 | 371.6 | 3,835.91M | 2 (`e7 stats`+`link`) / 7 | **PASS** (`incr == --whole`) |
  | `E7A-R7RS` `--check-only` (`--whole` → `snap` → `warm`) | 3,371 → 1,970 → **1,878** | — | 702.7M → 540.0M → **411.1M** | 9 → 5 → 0 | — |
  | **`E7B-R6RS` (`-O2 -o`)** `--whole` | 40,414.82 | 886.5 | 10,487.78M | 18 / 0 | baseline (18,929,111 B) |
  | `E7B-R6RS` cold (`--store`, no snapshot) | 37,517.81 | 980.2 | 11,104.94M | 18 / 0 | **PASS** |
  | `E7B-R6RS` snapshot + cold overlay | 31,310.63 | 957.4 | 10,098.26M | 5 / 13 | **PASS** |
  | `E7B-R6RS` **warm (all cached + link memo)** | **4,004.55** | **203.2** | **3,535.84M** (**2.97x** fewer) | **0 / 18** | **PASS** |
  | `E7B-R6RS` incr body edit (`e7/ops.sls`) | 16,013.23 | 858.7 | 10,033.88M | 2 (`e7 ops`+`link`) / 16 | **PASS** (`incr == --whole`) |
  | `E7B-R6RS` `--check-only` (`--whole` → `snap` → `warm`) | 4,320 → 2,869 → 2,922 | — | 4,003.6M → 3,125.9M → **3,072.3M** | 18 → 5 → 0 | — |

  - **Key `E7` findings:** (1) Every cold, snapshot, warm, and incremental build matches `--whole` **byte for byte**; (2) interface-fingerprint cutoff preserves cached downstream macro importers (`(e7 meta)`, `(e7 syntax)`, `(e7 driver)`) on body edits; (3) warm link-memo builds cut compile wall time **5.83x–10.09x** and RSS **3.67x–4.36x**; and (4) on link misses (`incr` / `snapshot+cold`), lowering the entire linked `ScmCore` unit graph monolithically in `ScmToMid` + `Regs.alloc` peaks at **858.7–957.4 MiB RSS** (10.0B+ instructions) on R6RS—confirming per-unit `.rbu` lowering + binary `Pickle` IR codecs as top compiler-pipeline priorities in [`ir-and-optimization.md`](../performance/ir-and-optimization.md).

- **Clinger `r7rs-benchmarks` (20 R7RS-small kernels — `tests/scm/experiments/r7rs_benchmarks/`, `bin/rune-external scmconf --bench` PASS):** Every kernel verified to identical output across `ScmInterp`, `runevm` Tier 2, `runevm-stack`, `runeopt`, `chezscheme 9.5.8`, `plt-r6rs`, `guile 3.0.9`, and `chibi-scheme 0.9.1` (median wall ms across 3 sequential runs, `--heap-limit 536870912`):

  | Benchmark (`result`) | `ScmInterp` | `rscheme` Tier 2 | `runevm-stack` | `runeopt` | `chez` 9.5.8 | `plt-r6rs` | `guile` 3.0.9 | `chibi` 0.9.1 | Tier 2 Instrs / Alloc / Objs |
  |---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
  | `ack` (`5105`) | 4,486.72 | **137.62** | 1,047.74 | 319.67 | 88.76 | 942.44 | 985.46 | 443.78 | 160.18M / 251.21 MB / 15.67M |
  | `cpstak` (`35`) | 872.51 | **91.05** | 277.19 | 172.02 | 94.68 | 926.75 | 342.79 | 382.50 | 18.62M / 33.78 MB / 1.48M |
  | `ctak` (`35`) | 1,692.11 | **139.88** | 487.09 | 259.56 | 125.33 | 1,111.62 | 5,426.49 | 2,167.59 | 48.20M / 95.48 MB / 3.71M |
  | `deriv` (`605000`) | 999.55 | **122.99** | 415.97 | 216.68 | 91.86 | 919.52 | 251.83 | 426.94 | 40.16M / 58.23 MB / 2.89M |
  | `diviter` (`200000`) | 783.84 | **105.48** | 271.37 | 199.53 | 94.64 | 922.84 | 124.17 | 344.47 | 22.49M / 40.28 MB / 1.68M |
  | `divrec` (`200000`) | 703.09 | **113.38** | 288.55 | 202.00 | 90.13 | 1,016.05 | 124.56 | 348.28 | 22.69M / 43.48 MB / 1.88M |
  | `earley` (`1820`) | 933.96 | **231.75** | 612.22 | 264.92 | 98.43 | 938.64 | 100.75 | 390.26 | 52.41M / 77.48 MB / 3.01M |
  | `fft` (`23045`) | 1,282.28 | **315.20** | 1,014.73 | 404.02 | 96.29 | 918.98 | 114.07 | 352.23 | 89.06M / 140.68 MB / 6.09M |
  | `fib` (`832040`) | 2,089.25 | **135.83** | 772.28 | 351.49 | 106.45 | 903.45 | 681.76 | 425.82 | 123.08M / 152.12 MB / 9.48M |
  | `gcbench` (`17784`) | 7,113.67 | **551.69** | 3,051.60 | 1,187.41 | 100.20 | 1,279.77 | 306.84 | 886.17 | 356.57M / 533.77 MB / 21.53M |
  | `mbrot` (`86109`) | 791.25 | **541.10** | 2,521.76 | 953.03 | 107.07 | 944.49 | 182.59 | 383.04 | 267.22M / 432.25 MB / 21.44M |
  | `nboyer` (`18940`) | 66,424.60 | **3,640.79** | 26,033.73 | 8,071.03 | 192.59 | 1,140.58 | 4,575.22 | 4,490.45 | 3,624.52M / 1,631.78 MB / 59.79M |
  | `nqueens` (`460`) | 1,030.77 | **138.57** | 302.57 | 229.54 | 130.15 | 1,241.63 | 168.26 | 390.46 | 13.76M / 13.45 MB / 0.70M |
  | `peval` (`122000`) | 993.13 | **181.78** | 482.74 | 244.17 | 97.54 | 1,237.01 | 409.04 | 1,201.67 | 34.51M / 47.03 MB / 2.03M |
  | `primes` (`215360`) | 460.08 | **118.31** | 227.44 | 166.01 | 86.07 | 900.95 | 87.60 | 311.04 | 11.42M / 19.88 MB / 0.90M |
  | `puzzle` (`2005`) | 7,416.05 | **325.46** | 1,527.16 | 520.26 | 111.76 | 955.45 | 362.40 | 365.47 | 217.13M / 314.98 MB / 11.40M |
  | `sum` (`1000100000`) | 1,506.15 | **163.01** | 432.51 | 390.01 | 225.69 | 2,851.14 | 314.24 | 681.74 | 10.58M / 14.15 MB / 0.85M |
  | `sumfp` (`1000100000`) | 1,584.88 | **525.69** | 2,513.60 | 913.38 | 232.43 | 2,418.92 | 360.13 | 722.88 | 100.84M / 203.07 MB / 10.26M |
  | `tak` (`70`) | 3,790.84 | **264.45** | 599.15 | 367.98 | 293.47 | 2,402.14 | 639.93 | 858.72 | 23.31M / 16.60 MB / 1.01M |
  | `wc` (`(400 5200 27200)`) | 4,219.29 | **495.43** | 1,768.81 | 693.51 | 223.03 | 2,669.59 | 354.68 | 1,359.50 | 71.17M / 99.01 MB / 4.16M |

  - **Key `r7rs-benchmarks` findings for [`ir-and-optimization.md`](../performance/ir-and-optimization.md):** Tier 2 beats `ScmInterp` by **1.46x–32.6x**, `plt-r6rs` on **19/20**, `chibi-scheme` on **19/20**, `guile` on **12/20**, and `chezscheme` end-to-end on `cpstak`/`sum`/`tak`. The remaining compute/allocation hotspots (`sumfp` **203.1 MB** vs `sum` **14.2 MB**, `mbrot` **432.3 MB**, `nboyer` **1.63 GB / 3.62B ins**, `wc` **99.0 MB**) point directly to immediate sub-tagging & `Fix`/`Flo`/`Char` unboxing, `JoinRec` loops + contification, `Proc0..4` known-call unwrapping, and scalar replacement / tail-position primitive fusion.

---

## Milestones and gates

### Gate G0 — Design Sign-Off (`done 2026-12-09`)

- **M0:** Author `docs/plans/language/scheme.md` with all owner decisions (`D1`–`D18`), experimental tuning plan (`D19`–`D22`, `E1`–`E7`), SML signatures, 5-standard conformance matrix, Flatt expander + CPS `Mid` lowering design, REPL/debugger architecture, `ir-and-optimization.md` wishlist, and `M1`–`M29`.

### Gate G1 — Reusable Library Upgrades, Conformance Scaffold & Early Experiments (`M1`–`M3`)

- **M1 (`lib/unicode` host-portable `CaseFold`):** Extend `tools/generate/unicode.sml` (`bin/rune-generate unicode`) to emit `lib/unicode/case_fold_data.sml` from Unicode 18.0.0 `CaseFolding.txt` (C+S+F) and `SpecialCasing.txt` (unconditional mappings + `Final_Sigma` + `Cased`/`Case_Ignorable`). Implement `lib/unicode/case_fold_sig.sml` and `case_fold.sml`, add full `runedoc` comments & `Example:`/`Law:` checks, and pass `make test-lib`, `make test-lib-hosts` (all 6 SML hosts), and `make check-docs`.
- **M2 (`lib/rational` exact `rationalizeExact`):** Add `rationalizeExact : t * t -> t option` to `lib/rational` using exact Stern–Brocot / continued-fraction bounds (`NONE` for `eps < 0`, matching `Rational.rationalize`); add unit tests & QuickCheck laws (simplest denominator optimality, containment in `[x - eps, x + eps]`, agreement with `rationalize` on finite floats); pass `make test-lib` and `make check-docs`.
- **M3 (Conformance scaffold, oracle harness & `E1`–`E4`):** Seed `tests/scm/conformance.tsv` with all normative clauses of IEEE 1178-1990, R4RS, R5RS, R6RS (Report + 19 stdlibs), R7RS-small (16 stdlibs), and the 18 SRFIs, plus `tests/scm/deviations.tsv` and `tests/scm/readings.md`. Build the differential oracle harness (`chezscheme`, `plt-r5rs`, `plt-r6rs`, `guile`, optional `chibi-scheme` via `Test.requires`). Run `E1`–`E4` on hand-lowered `Mid` to settle `D19`–`D22`.

### Gate G2 — Vertical End-to-End Compiler Slice (`M4`–`M10`)

- **M4 (Syntax & Reader — `lib/language/scheme/syntax.build`):** Dialect-aware UTF-8 lexer and datum reader supporting all 5 standards' lexical rules (case-insensitivity vs. case-sensitivity, `#!fold-case`/`#!no-fold-case`/`#!r6rs`, `#|...|#` nested comments, `#;` datum comments, `|...|` escaped symbols, `\xHEX;` escapes, `[...]` R6RS brackets, `#u8(...)`/`#vu8(...)`, `#n=`/`#n#` datum labels with cycle resolution, full numeric syntax with `#e`/`#i`/`#b`/`#o`/`#d`/`#x`, polar `@`, rectangular `+i`/`-i`, `±inf.0`/`+nan.0`, accurate Clinger decimal-float parsing), plus cycle-aware datum printer (`write`, `write-shared`, `write-simple`, `display`) with parse-print-parse QuickCheck round-trip tests.
- **M5 (Flatt Sets-of-Scopes Hygienic Expander — `lib/language/scheme/expand.build`):** Implement `ScopeSet`, `SyntaxObj`, phase-indexed binding table, flip-scopes, use-site scopes, `syntax-rules` (R5RS + R7RS custom ellipsis/`_`/`syntax-error`), full R6RS `syntax-case` (`syntax`, `quasisyntax`, `unsyntax`, `unsyntax-splicing`, `with-syntax`, `datum->syntax`, `syntax->datum`, `bound-identifier=?`, `free-identifier=?`, `generate-temporaries`, `identifier-syntax`, `make-variable-transformer`), strict explicit phasing default + `--phasing=implicit`, internal definition splicing, and `ScmExpandLint`. Verify macro torture tests against both `plt-r6rs` (Flatt) and `chezscheme` (`psyntax`).
- **M6 (`ScmCore` IR & `ScmInterp` Reference Oracle — `lib/language/scheme/core.build`):** Implement `ScmCore`, Waddell–Sarkar–Dybvig `letrec*` fixing, assignment conversion, `ScmCoreText` round-trip codec, `ScmCoreLint` (with fault-injection tests), and CPS `ScmInterp` supporting proper tail recursion, multi-shot `call/cc`, `dynamic-wind`, multiple values, `raise-continuable`, step budgets, and expand-time transformer evaluation.
- **M7 (Core Runtime & `bin/rscheme.support.layer` — `lib/language/scheme/runtime.build`):** Implement `ScmVal`, full exact/inexact numeric tower (63-bit fixnums, GMP `IntInf` bignums, `lib/rational`, binary64 flonums, exact/inexact complex with exact R6RS/R7RS branch cuts), Adams–Dybvig cycle-safe `equal?` + GC-safe `eq`-identity, `dynamic-wind`/exception/parameter state, unified records, compound conditions, binary/textual/custom ports + transcoders, bytevectors, hash tables, enums, and precompile `bin/rscheme.support.layer` (`registers` + `stack`) with `support.abi` + `tests/scm/abi/support_abi.sml` cross-unit round-trip test.
- **M8 (`ScmCore` Optimizer & `ScmToMid` Lowering — `lib/language/scheme/lower.build`):** Implement known-call / `case-lambda` / `call-with-values` / primitive optimizations, continuation-freedom analysis, and direct `Mid.program` construction (`ScmToMid`) with CPS + exception-safe direct-style twins (per `D19`–`D22`). Gate check: `tak`, `fib`, `ctak`, `yin-yang`, `dynamic-wind` re-entry, `values`, and `raise-continuable` agree identically across `ScmInterp`, `runevm` (Tiers 0/1/2, `--jit-stress`, `--deopt-stress`), `runevm-stack`, and `runeopt`.
- **M9 (`rscheme` CLI Driver):** `src/rscheme/`, `rscheme.build`, `rscheme.plan` (`RUNE_ONLY_PLANS`), 1-line `friends` edit in `lib/compiler/library.build`, `Makefile` `make rscheme` + `bin/rscheme` launcher, all `--language`/`--phasing`/`--ext`/`--dump-*`/`--lint` flags.
- **M10 (On-Demand Eval Support Layer — `bin/rscheme.eval.layer`):** Precompile reader + Flatt expander + `ScmInterp` into `bin/rscheme.eval.layer` (`registers` + `stack`); wire reachability-based on-demand linking in `ScmDriver`; verify compiled `.rbc` programs without `eval`/`load` stay lean and programs with `eval`/`load` run hygienic macros and cross-boundary `call/cc` identically to `ScmInterp`.

### Gate G3 — Legacy Standards Conformance Exit: IEEE 1178-1990, R4RS & R5RS (`M11`–`M13`)

- **M11 (IEEE 1178-1990 & R4RS):** Implement `share/rscheme/common/`, `share/rscheme/ieee/`, and `share/rscheme/r4rs/`: strict case-insensitivity, distinct `#f`/`'()`, macro-free core (with R4RS Appendix `syntax-rules` gated strictly behind `--ext=r4rs-macros`), full IEEE/R4RS numeric tower, list/string/vector/char/port procedures, `call/cc`, and R4RS `load`/`char-ready?`/`transcript-on`/`off` (excluded in `ieee`).
- **M12 (R5RS):** Implement `share/rscheme/r5rs/`: normative `syntax-rules`, `values`/`call-with-values`, `dynamic-wind`, `eval`, `scheme-report-environment`, `null-environment`, `interaction-environment`, `load`, `delay`/`force`, `with-input-from-file`/`with-output-to-file`.
- **M13 (Legacy Standards Conformance Sweep):** Drive every IEEE 1178-1990, R4RS, and R5RS row of `tests/scm/conformance.tsv` to `Supported`; pass Aubrey Jaffer's `r4rstest.scm` and `r5rstest.scm` and differential runs against `plt-r5rs`, `guile`, and `chezscheme`.

### Gate G4 — R7RS-small Full Conformance Exit (`M14`–`M17`)

- **M14 (R7RS-small Library System & `ScmLibrary` IR):** Implement `(define-library ...)`, `export`/`rename`, `import` (`only`, `except`, `prefix`, `rename`), `include`/`include-ci`/`include-library-declarations`, `cond-expand` (with standard R7RS feature list and zero SRFI leakage unless `--ext` enables them), `.sld` file search (`-I`/`--lib-dir`), over unified internal `ScmLibrary` IR.
- **M15 (R7RS-small Core Libraries):** Implement `(scheme base)`, `(scheme case-lambda)`, `(scheme char)` (via `lib/unicode` `CaseFold`), `(scheme complex)`, `(scheme cxr)`, `(scheme inexact)` under `share/rscheme/r7rs/`, including `define-record-type`, `make-parameter`/`parameterize`, `guard`/`raise`/`raise-continuable`, `error`/`error-object*`, bytevectors, string/bytevector/binary/textual ports, `floor/`/`truncate/` division, `exact-integer-sqrt`, `syntax-rules` custom ellipsis & `syntax-error`, and `let-values`/`let*-values`.
- **M16 (R7RS-small Remaining Libraries):** Implement `(scheme eval)`, `(scheme file)`, `(scheme lazy)` (space-safe iterative `delay-force` + `make-promise` + re-entrant `force`), `(scheme load)`, `(scheme process-context)`, `(scheme r5rs)`, `(scheme read)` (datum labels), `(scheme repl)`, `(scheme time)` (via `time_now` + `rt_clock_ns`), and `(scheme write)` (`write`, `write-shared`, `write-simple`, `display`).
- **M17 (R7RS-small Conformance Sweep):** Drive every R7RS-small row of `tests/scm/conformance.tsv` to `Supported`, pass Alex Shinn's Chibi `r7rs-tests.scm` conformance suite, and verify differential agreement against `guile --r7rs` and (when installed) `chibi-scheme`.

### Gate G5 — R6RS Full Conformance Exit (Report + All 19 Standard Libraries) (`M18`–`M23`)

- **M18 (R6RS Library System & Top-Level Programs):** Implement `(library (name ... (ver)) (export ...) (import ...) ...)`, version/sub-version constraints (`>=`, `<=`, `and`, `or`, `not`), `(for ... (meta N))` explicit phasing enforcement + `--phasing=implicit`, `.sls` resolution, `#!r6rs`, prohibition on mutating imported/exported bindings, and R6RS `letrec*`/definition-context semantics.
- **M19 (R6RS Core, Conditions, Exceptions, Records & `syntax-case`):** Implement `(rnrs base (6))`, `(rnrs control (6))`, `(rnrs exceptions (6))`, `(rnrs conditions (6))` (full compound condition hierarchy + `define-condition-type`), `(rnrs records procedural/inspection/syntactic (6))` (single inheritance, sealed/opaque/nongenerative UIDs, custom protocols), and `(rnrs syntax-case (6))`.
- **M20 (R6RS Unicode, Bytevectors & Arithmetic):** Implement `(rnrs unicode (6))` (categories, `CaseFold`, NFD/NFKD/NFC/NFKC), `(rnrs bytevectors (6))` (all endianness/signedness/arbitrary-width/IEEE-single/IEEE-double/UTF-8/16/32 operations), `(rnrs arithmetic fixnums (6))` (`fixnum-width = 63`), `(rnrs arithmetic flonums (6))` (`&no-infinities`/`&no-nans`), and `(rnrs arithmetic bitwise (6))`.
- **M21 (R6RS I/O Ports, Transcoders, Files & Programs):** Implement `(rnrs io ports (6))` (binary/textual/custom ports, transcoders UTF-8/UTF-16/Latin-1, all 7 EOL styles, all 3 error handling modes `ignore`/`raise`/`replace`, buffering modes, `port-position`/`set-port-position!`), `(rnrs io simple (6))`, `(rnrs files (6))`, and `(rnrs programs (6))`.
- **M22 (R6RS Data Structures & Compatibility):** Implement `(rnrs lists (6))`, `(rnrs sorting (6))`, `(rnrs hashtables (6))` (GC-safe `eq`/`eqv`/custom hash & equiv, mutable/immutable), `(rnrs enums (6))`, `(rnrs eval (6))`, `(rnrs mutable-pairs (6))`, `(rnrs mutable-strings (6))`, `(rnrs r5rs (6))`, and composite `(rnrs (6))`.
- **M23 (R6RS Conformance Sweep):** Drive every R6RS Report and Standard Library row of `tests/scm/conformance.tsv` to `Supported`, pass the official PLT/Larceny R6RS conformance test suite, and verify 3-way differential agreement against `chezscheme 9.5.8`, `plt-r6rs`, and `guile --r6rs` (including explicit-phasing rejection tests matching `plt-r6rs` and implicit-phasing tests matching `chezscheme`).

### Gate G6 — Separate Compilation, Snapshot & Opt-In 18-SRFI Bundle (`M24`–`M25`)

- **M24 (Separate Compilation & `bin/rscheme.layer`):** Implement `ScmIface` (serializing exported values, Flatt syntax transformers + scope sets + phase tables, versions, and `ScmUsage` dependency reads) and `ScmStore` over Rune's `UnitStore`; precompile all `share/rscheme/` standard libraries into `bin/rscheme.layer` in `Makefile`; verify `--verify-store`, cache-mutation tests, and exact `--whole` vs. snapshot byte-identity on both R6RS (macro-heavy) and R7RS multi-library projects.
- **M25 (Opt-In 18-SRFI Core Bundle):** Implement SRFIs `1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151` under `share/rscheme/srfi/` strictly gated behind `--ext=srfi` / `--ext=srfi-N`; verify zero leakage in strict modes, add SRFI reference conformance suites, and differentially test against `guile` and optional `chibi-scheme`.

### Gate G7 — Interactive REPL, Scheme Debugger, Benchmarks & Release Exit (`M26`–`M29`)

- **M26 (Interactive REPL Shell — `src/rscheme/repl/`):** Build the full interactive REPL over live `ScmInterp` + `lib/terminal` (`LineEdit`, `TerminalSession`, `History`) + `lib/pretty` + `Color`: auto-entry & `-i`/`--repl`, separate XDG init/history, balanced S-expr multi-line completeness scanner, syntax highlighting (keywords, literals, comments, delimiter nesting), context-aware Tab completion & faint inline hints, cyclic-datum pretty-printing + multiple-value display + `$1`/`$2` result history, cross-prompt `call/cc`, and `,commands` (`,help`, `,load`, `,import`, `,expand`, `,expand1`, `,core`, `,language`, `,ext`, `,time`, `,stats`, `,keys`, `,color`, `,clear`, `,quit`).
- **M27 (Interactive Scheme Debugger):** Add zero-overhead-when-disabled debug hooks and a bounded 64-entry tail-call trace ring to `ScmInterp`; implement procedure `,trace`/`,untrace` (indented call/return logging), `,break`/`,unbreak` breakpoints, `Ctrl-C` interrupt action menu via `Runtime.catchInterrupt` + `LineEdit.readKey`, and an interactive exception/breakpoint debug sub-REPL (`,bt`, `,up`, `,down`, `,frame`, `,locals`, `,step`, `,next`, `,finish`, `,continue`, `,abort`).
- **M28 (REPL & Debugger Verification Suites):** Add headless `Emulator` tests (`tests/scm/repl/repl_emulator.sml`), transcript/PTY tests (`tests/scm/repl/repl_pty.sml`), and regression tests for multi-line editing, Tab completion, cross-prompt `call/cc`, cyclic printing, `,trace`, breakpoints, tail-call trace ring preservation, and `Ctrl-C` menus.
- **M29 (Benchmarks, External Runner, Docs & Retirement):** Run `E5`–`E7` and Clinger's `r7rs-benchmarks` vs. Chez/Racket/Guile (recording all figures in this document); add `bin/rune-external scmconf` (`tests/runner/scmconf.sml`); write `docs/rscheme.md` and update `docs/{architecture,testing,units,lib/README}.md` and `AGENTS.md`; wire `bin/rscheme`, `share/rscheme`, `bin/rscheme.{support.,eval.,}layer` into `make install` and `make dist`; verify full `make check`, `make test-lib`, `make test-lib-hosts`, and `make test-rscheme` green.

---

## Testing, verification, conformance, and oracles

Five complementary verification tiers—mirroring `rhc` and `rprolog`:

1. **Tier 1 — In-tree SML unit & QuickCheck suites:**
   - `tests/lib/unicode/case_fold.sml` (host-portable, run on Rune AND all 6 SML hosts via `make test-lib-hosts`) and `tests/lib/rational/` (`rationalizeExact`, Rune-only via `make test-lib`).
   - `tests/scm/unit/*.sml`: multi-dialect lexer/reader/printer round-trips (incl. datum labels & cycles), Flatt sets-of-scopes hygiene unit tests, `ScmExpandLint` & `ScmCoreLint` fault-injection mutants, `letrec*` fixer tests, numeric tower QuickCheck algebraic & branch-cut laws, `support_abi` cross-unit representation tests, and `ScmStore` cache-mutation tests.
2. **Tier 2 — Five-standard clause-by-clause conformance table (`tests/scm/conformance.tsv`):**
   - Tracks every normative clause of IEEE 1178-1990, R4RS, R5RS, R6RS (Report + all 19 stdlibs), R7RS-small (all 16 stdlibs), and all 18 opt-in SRFIs. Every `Supported` row names pinned tests; any departure requires a documented ground (`wrong`, `contradictory`, `ambiguous`) in `tests/scm/deviations.tsv` and analysis in `tests/scm/readings.md`.
3. **Tier 3 — Internal multi-engine, optimization & separate-compilation equivalence:**
   - For every test in `tests/scm/`: `ScmInterp` output == compiled `runevm` (Tiers 0, 1, 2, `--jit-stress`, `--deopt-stress`) == `runevm-stack` == `runeopt`, `-O0` == `-O2`, and `--whole` == separate units against `bin/rscheme.layer` (byte-identical `.rbc`).
4. **Tier 4 — Live differential oracles:**
   - **Required installed:** `chezscheme 9.5.8` (R6RS implicit phasing + `(rnrs r5rs)`), `racket 8.10` (`plt-r5rs` for strict R5RS + `plt-r6rs` for strict explicit-phasing R6RS), and `guile 3.0.9` (`--r6rs` + `--r7rs` + SRFIs).
   - **Recommended optional (`Test.requires`):** `chibi-scheme` as a strict second R7RS-small + SRFI oracle (cleanly skipped with install instructions if absent).
5. **Tier 5 — External conformance/benchmark corpora (`bin/rune-external scmconf`) & REPL suites:**
   - Aubrey Jaffer's `r4rstest.scm` & `r5rstest.scm`, official PLT/Larceny R6RS test suite (~5,000+ assertions), Alex Shinn's Chibi `r7rs-tests.scm`, SRFI reference test suites, and Will Clinger's `r7rs-benchmarks` (Gabriel/Larceny); plus headless `Emulator` and PTY suites in `tests/scm/repl/`.

---

## Risks and mitigations

| Risk | Severity | Mitigation |
|---|---|---|
| **CPS closure allocation overhead on tight numeric/list loops** | High | Selective direct-style twins (`D4`, `E1`), `letrec*` fixing eliminating recursive boxes, `call-with-values` fusion, flat `ScmVal` fast paths (`E2`), plus recording contification / `JoinRec` / immediate sub-tagging for `ir-and-optimization.md`. |
| **Direct-style twins breaking `with-exception-handler` or `call/cc` dynamic extent** | High | Restrict direct-style twins strictly to provably continuation-free procedures and route any runtime error through an explicit checked bailout back into CPS exception dispatch (never raw `Mid.Raise` across direct frames); fuzz with randomized `call/cc` + `dynamic-wind` + `raise-continuable` tests. |
| **Flatt sets-of-scopes edge cases vs. `psyntax` in R6RS `syntax-case`** | Medium | Implement flip-scopes + use-site scopes faithfully per Flatt (2016); differentially run the full PLT/Larceny R6RS `syntax-case` suite against BOTH `plt-r6rs` (Flatt) and `chezscheme` (`psyntax`), documenting any spec-underspecified edge case in `tests/scm/readings.md`. |
| **Serializing exported `syntax-case` transformers into `UnitStore` (`ScmIface`)** | Medium | Flatt integer scope sets and flat binding tables serialize deterministically without cyclic closures; validate with `--verify-store`, cache-mutation tests, and `--whole` byte-identity checks on macro-heavy R6RS libraries (`M24`, `E7`). |
| **GC-moving invalidation of `eq?`-hashtables & cycle tables (`equal?`, `write-shared`)** | Medium | Never hash raw heap addresses; use monotonic GC-safe `obj_id` (tuned in `E2`) and verify under `make test-stress` (collection at nearly every allocation) and 32-bit/big-endian portability tests. |
| **R6RS transcoder & EOL/error-mode corner cases (`(rnrs io ports)`)** | Medium | Build clean state-machine codecs for UTF-8, UTF-16 (LE/BE + BOM), and Latin-1 with explicit unit tests for every `(codec × 7 EOL styles × 3 error modes)` combination, differentially checked against `chezscheme` and `plt-r6rs`. |
| **Complex branch cuts, signed zeros (`-0.0`), and exact/inexact contagion** | Medium | Preserve per-component exactness in `Comp (real_num, real_num)`, use `real_sign_bit`/`real_copy_sign` for `-0.0` branch cuts, and differentially test numeric torture cases across `chezscheme`, `plt-r6rs`, and `guile`. |
| **Host-compiler portability of `lib/unicode` `CaseFold` (`M1`)** | Low | Keep `case_fold*.sml` strictly Basis-only with lazy `once`-decoded compact string tables (matching `lib/unicode/code_point_data.sml`), verified on all 6 SML host compilers via `make test-lib-hosts` before Gate `G1`. |
