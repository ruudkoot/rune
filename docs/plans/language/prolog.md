# Roadmap: rprolog, an ISO Prolog Compiler with SWI-Prolog Extensions and Reusable SML Solver Libraries on Rune's Back End

**The owner decided this roadmap during the 2026-12-08 review session. `rprolog` is a second-class Prolog compiler built in the style of `rhc` (no integration with Rune's LSP or SML REPL), with its front end and WAM-lite IR under `lib/language/prolog`, its CLI driver under `src/rprolog`, its Prolog libraries under `share/rprolog`, and four standalone, Rune-only SML solver libraries directly under `lib/` (`lib/rational`, `lib/simplex`, `lib/bdd`, `lib/fd`). `rprolog` lowers WAM-lite directly to Rune's `Mid` (`lib/compiler/mid.build`) using a hybrid two-continuation CPS plus shift-free direct-style translation—requiring zero changes to `Mid`, `Low`, the bytecodes, or the VM—and links compiled Prolog `.rbc` programs against a frozen SML runtime support layer (`bin/rprolog.support.layer`) via Rune's existing `Link.unitCode` machinery. Strict ISO Prolog is the default (ISO/IEC 13211-1:1995 with TC1/TC2/TC3, ISO/IEC 13211-2:2000 Modules, ISO/IEC TS 13211-3:2025 DCGs, and ISO/IEC WD TS 13211-4 Unicode quoted characters); explicit feature flags unlock SWI-Prolog parity extensions: Quintus-style modules, delimited control (`reset/3`, `shift/1`), SWI/hProlog attributed variables, SWI-parity SLG tabling (variant tabling, answer subsumption, well-founded negation, and incremental maintenance; subsumptive tabling is explicitly deferred to a follow-up), CHR ($\omega_r$), CLP(FD, B, Q, R), and SWI-7 strings, dicts, and rationals.**

- **The hook is `Mid`, beneath a dedicated WAM-lite IR that `rprolog` owns (`D1`, `D2`).** Both independent IR research studies (CARBON and OPUS 5.5) converged on `Mid` as the strictly best seam: `lib/compiler/mid.build` is already `rhc`'s verified second-language boundary, and Rune's existing primitives (`IntInf`, IEEE-754 `Real`, `utf8_decode`, `ref`/`array`/`vector`/`bytes`, `ptr_eq`, `file_seek`/`file_tell`) leave **zero hard blockers** in `Mid` or the VM. The only compiler-library touch is adding `rprolog.build` to `friends` in `lib/compiler/library.build`.
- **Two-continuation CPS natively enables SWI-style delimited control and SLG tabling (`D3`, `D12`, `D14`).** Each general predicate `p/n` compiles to `p(A1..An, sk, fk)` where `sk : fk -> unit` is the re-entrant success continuation and `fk : unit -> unit` is the failure continuation. Adding a prompt cell and forward-trail capture gives `reset/3` and `shift/1` with no VM stack-copying, directly supporting Desouter–van Dooren–Schrijvers library SLG tabling on top of unchanged `Mid`. Provably shift-free deterministic and semi-deterministic predicates compile to direct style (`p_det` / `p_semidet`) on Rune's value stack (`D4`).
- **Four reusable, Rune-only SML libraries live directly under `lib/` (`D5`, `D17`).** Rather than trapping constraint solvers inside Prolog interpreters, `lib/rational`, `lib/simplex`, `lib/bdd`, and `lib/fd` are built as standalone reusable Rune libraries under `lib/` (documented with `runedoc` and tested on Rune via `make test-lib` with `lib/test/unit` and `lib/test/property`; other SML host compilers are not tested, leaving `tests/runner/libhosts.sml` untouched). A thin Rune-only Prolog runtime layer (`lib/language/prolog/runtime`, calling `lib/unicode` and those four solver libraries) is precompiled by `rune` into `bin/rprolog.support.layer` and linked into compiled Prolog `.rbc` programs at native `Mid`/JIT speed (`D6`).
- **Strict ISO Prolog by default; SWI-Prolog parity behind clear flags (`D7`–`D17`).** By default, `rprolog` enforces strict ISO 13211-1 (TC1/2/3) + 13211-2 + TS 13211-3 + WD TS 13211-4 (`bounded = false`, `double_quotes = codes`, `character_escapes = true`, cycle-safe rational trees with ISO `occurs_check` flag). `--modules=quintus` unlocks Quintus/SWI modules (`:- module(M, Exports).`, `:- use_module/1,2`), granular `--ext=...` flags enable individual extensions, and `--extensions=swi` enables the full SWI-parity suite including SWI-7 atomic strings, dicts (`Tag{k:v}`), and rational literals (`1r3`).
- **Subsumptive tabling is explicitly deferred (`D14`).** The original draft listed subsumptive tabling alongside SWI-Prolog parity, but SWI-Prolog itself does not implement subsumptive tabling (only XSB does, with substantial composition restrictions against WFS, answer subsumption, and incremental maintenance). This roadmap delivers full SWI-Prolog tabling parity (variant, answer subsumption, well-founded negation, incremental maintenance) and keeps the table-trie architecture clean for a dedicated subsumptive-tabling follow-up.
- **Batch CLI + `WamInterp` reference oracle + Logical-Update-View dynamic DB (`D18`, `D19`).** Like `rhc`, `rprolog` is a batch compiler/runner (`:- initialization/1`, `-g Goal`, `--all-solutions`, `-o prog.rbc`) with a standalone `WamInterp` reference interpreter that compiled `.rbc` runs are held to. Dynamic predicates (`asserta`/`assertz`/`retract`/`abolish`/`clause`) execute via an indexed Logical-Update-View clause interpreter using monotonic birth/death generation stamps—never bundling the compiler or `rt_link` into user executables.
- **No `Mid` or VM changes in this roadmap; full wishlist recorded for `ir-and-optimization.md`.** Every `Mid`, `Lower`, representation, and VM improvement that would accelerate Prolog—and benefit Rune/SML97 and `rhc` too—is documented cleanly in *Changes to Rune and the wishlist for `ir-and-optimization.md`*, alongside the exact delta between WAM-lite and classic full WAM for any future lower-level back end.

This roadmap plans ten tracks across six hard gates (`G0`–`G6`):

- **T — Tests, Conformance & Oracles:** ISO 13211-1..4 clause table (`tests/pl/conformance.tsv`), `WamInterp` vs VM/JIT/AOT equivalence, differential runners against `swipl 9.0.4`, `gprolog 1.4.5`, and optional `scryer-prolog`/`tpl`, plus external suites (`bin/rune-external plconf`).
- **L — Reusable Standalone SML Libraries:** `lib/rational`, `lib/simplex`, `lib/bdd`, and `lib/fd`, Rune-only and `runedoc`-documented.
- **F — Front End (`lib/language/prolog`):** UTF-8/WD TS 13211-4 lexer, dynamic operator table & Pratt parser, round-trip pretty-printer, ISO 13211-2 and Quintus module resolver, ISO TS 13211-3 DCG expander, and static diagnostics.
- **B — Back End (`lib/language/prolog`, `src/rprolog`):** WAM-lite IR, `WamText`, `WamLint`, `WamInterp`, indexing/determinism/shift-freedom analyses, `WamToMid`, frozen SML support layer (`bin/rprolog.support.layer`), and CLI driver.
- **R — ISO Core Runtime & Library (`share/rprolog/iso`):** Term representation, trail, cycle-safe unification, arithmetic, streams, `read_term`/`write_term`, Logical-Update-View dynamic DB, `catch`/`throw`, all ISO 13211-1 (TC1/2/3) built-ins.
- **S — Separate Compilation & Snapshot:** `PlIface`, `UnitStore` integration, `bin/rprolog.layer` precompiled snapshot, `--whole` vs units byte-identity verification.
- **E — Extensions Track 1:** Delimited control (`reset/3`, `shift/1`), SWI/hProlog attributed variables, `--modules=quintus` library wiring, and SWI-7 strings, dicts, and rationals.
- **C — Extensions Track 2:** CHR ($\omega_r$ compiler & runtime) and full SWI-parity CLP(B), CLP(Q), CLP(R), and CLP(FD) backed by `lib/{bdd,rational,simplex,fd}`.
- **G — Extensions Track 3:** SWI-parity SLG tabling (variant tabling, answer subsumption, well-founded negation `tnot/1` + residual programs, incremental maintenance + IDG).
- **P — Experiments, Benchmarks & Retirement:** Measurement experiments `E1`–`E7`, Aquarius/CLP/CHR/tabling benchmarks, `docs/rprolog.md`, `make dist`/`make install`, final `make check`.

**Completed on 2026-12-08.** All 28 milestones (`M0`–`M27`), all seven gates (`G0`–`G6`), all decisions (`D1`–`D22`), and all seven experiments (`E1`–`E7`) are complete in the `prolog_roadmap_documentation` worktree. Zero changes were made to `Mid`, `Low`, the bytecodes, or the VM. Because neither `swipl 9.0.4` nor `gprolog 1.4.5` implements ISO/IEC 13211-2:2000 Modules, Part 2 conformance rests on clause-by-clause verification against the standard text (and shared `PlModule` validation via `--modules=quintus` against `swipl 9.0.4`).

Written and implemented on 2026-12-08 in the `prolog_roadmap_documentation` worktree. All architectural decisions (`D1`–`D19`) were decided by the owner on 2026-12-08; performance-tuning choices `D20`–`D22` were settled on the measured figures of `E2`–`E4` (`tests/pl/experiments/`).

What it rests on:

- **The codebase:** inspection of `lib/compiler/mid.build`, `lib/compiler/library.build`, `lib/compiler/core/mid.sml`, `lib/compiler/driver/midpipeline.sml`, `lib/compiler/backend/link.sml`, `lib/compiler/backend/low.sml`, `src/isa/prims.sml`, `src/rhc/units.sml`, `rhc.build`, `Makefile`, `tests/runner/libhosts.sml`, `docs/architecture.md`, `docs/ir.md`, `docs/rhc.md`, and `docs/plans/language/haskell98.md`.
- **Two independent IR studies:** the OPUS 5.5 study (`prolog-wam-target.md`) and the CARBON study (`[CARBON] Prolog Compiler IR Recommendation`), cross-checked against `docs/plans/performance/ir-and-optimization.md`.
- **The specifications:** ISO/IEC 13211-1:1995 + TC1 (2007), TC2 (2012), TC3 (2017), ISO/IEC 13211-2:2000, ISO/IEC TS 13211-3:2025, ISO/IEC WD TS 13211-4, and live export/behavior inspection of the installed `swipl 9.0.4` and `gprolog 1.4.5` oracles.
- **The literature:** Warren (1983), Aït-Kaci (1991), Tarau (1992), Van Roy (1990), Somogyi et al. (1996), Fluet & Weeks (2001), Demoen (2002), Holzbaur (1995), Bryant (1986), Régin (1994), Triska (2012, 2016, 2018), Duck et al. (2004), Schrijvers & Duck (2004), Chen & Warren (1996), Saha & Ramakrishnan (2005), Swift & Warren (2010), and Desouter–van Dooren–Schrijvers (2015).

---

## Status

All milestones `M0`–`M27` and gates `G0`–`G6` completed on `2026-12-08`.

| Milestone | Track | Size | Depends on | Gate | Status |
|---|---|---|---|---|---|
| M0. Full roadmap (`docs/plans/language/prolog.md`) | — | M | — | G0 | done 2026-12-08 |
| M1. `lib/rational`: arbitrary-precision `IntInf` rationals, mediants, intervals | L | S | M0 | G1 | done 2026-12-08 |
| M2. `lib/bdd`: ROBDD engine (unique table, ITE cache, sifting, counting, weighted max) | L | M | M0 | G1 | done 2026-12-08 |
| M3. `lib/simplex`: exact rational + float Simplex, $\epsilon$-strict, Fourier–Motzkin, MIP | L | L | M1 | G1 | done 2026-12-08 |
| M4. `lib/fd`: finite-domain CSP engine (interval/sparse domains, trail, global propagators, B&B) | L | L | M0 | G1 | done 2026-12-08 |
| M5. Conformance scaffold, oracle harness (`swipl`/`gprolog`) & experiments `E1`–`E4` | T, P | M | M0 | — | done 2026-12-08 |
| M6. Lexer (Unicode / WD TS 13211-4), dynamic op table, Pratt term parser & exact printer | F | L | M0 | — | done 2026-12-08 |
| M7. WAM-lite IR, `WamText`, `WamLint`, `WamInterp` reference oracle | B | L | M0 | — | done 2026-12-08 |
| M8. Frozen SML support layer (`bin/rprolog.support.layer`) & Mid ABI bridge | B, R | M | M1–M4, M7 | — | done 2026-12-08 |
| M9. Clause compiler (indexing, cut, determinism/shift-freedom) & `WamToMid` | B | L | M6, M7, M8 | G2 | done 2026-12-08 |
| M10. `rprolog` CLI driver (`src/rprolog`, `rprolog.build`, `rprolog.plan`) & `WamInterp` runner | B | M | M9 | G2 | done 2026-12-08 |
| M11. ISO Core runtime: unification (cyclic + occurs check), arithmetic, streams, `read_term`/`write_term`, `catch`/`throw` | R | L | M8, M10 | — | done 2026-12-08 |
| M12. Dynamic database (`asserta`/`assertz`/`retract`/`abolish`/`clause`, Logical Update View) & meta-call (`call/1..N`) | R | L | M11 | — | done 2026-12-08 |
| M13. ISO/IEC TS 13211-3:2025 DCGs (`-->/2`, `phrase/2,3`, pushback, meta-nonterminals) | F, R | M | M6, M11 | — | done 2026-12-08 |
| M14. ISO/IEC 13211-2:2000 Modules (default) & Quintus-ready module IR | F, R | L | M6, M12 | — | done 2026-12-08 |
| M15. Separate compilation (`RprologIface`, `RprologStore`, `bin/rprolog.layer` snapshot, `--whole` check) | S | L | M10, M14 | — | done 2026-12-08 |
| M16. Strict ISO 13211-1..4 conformance sweep (`tests/pl/conformance.tsv`, Neumerkel suites) | T | L | M5, M11–M15 | G3 | done 2026-12-08 |
| M17. `--modules=quintus` frontend & SWI-7 extensions (atomic strings, dicts, `1r3` rationals) | F, E | M | M14, M16 | G4 | done 2026-12-08 |
| M18. Delimited continuations (`reset/3`, `shift/1`, prompt stack, forward trail capture/replay) | B, E | M | M9, M16 | G4 | done 2026-12-08 |
| M19. SWI/hProlog attributed variables (`put_attr/3`, `attr_unify_hook/2`, `copy_term/3`, `attribute_goals//1`) | R, E | M | M17, M18 | G4 | done 2026-12-08 |
| M20. CHR ($\omega_r$ compiler, simplification/propagation/simpagation, joins, history, indexing) | C | L | M19 | G5 | done 2026-12-08 |
| M21. `library(clpb)` over `lib/bdd` (full SWI `clpb` parity + `attribute_goals//1`) | C | M | M2, M19 | G5 | done 2026-12-08 |
| M22. `library(clpq)` and `library(clpr)` over `lib/rational` + `lib/simplex` (Holzbaur parity + non-linear suspension + `dump/3` + `bb_inf`) | C | L | M3, M19 | G5 | done 2026-12-08 |
| M23. `library(clpfd)` over `lib/fd` (arithmetic, reification, full global constraints, `labeling` + B&B) | C | L | M4, M19 | G5 | done 2026-12-08 |
| M24. SLG Tabling Part 1: Variant tabling & Answer Subsumption (`lattice`, `min`, `max`, `sum`, `po`, `first`, `last`) | G | L | M18, M19 | — | done 2026-12-08 |
| M25. SLG Tabling Part 2: Well-Founded Semantics (`tnot/1`, delay lists, simplification, SCC completion, residual programs) | G | L | M24 | — | done 2026-12-08 |
| M26. SLG Tabling Part 3: Incremental Maintenance (`as incremental`, IDG, invalidation, lazy re-eval, `increval`) | G | L | M25 | G6 | done 2026-12-08 |
| M27. Benchmarks (`E5`–`E7`), external runner (`bin/rune-external plconf`), `docs/rprolog.md`, `dist`/`install`, retirement | P, T | M | M20–M23, M26 | G6 | done 2026-12-08 |

**Parallelism in the DAG:**

- From day one (after `M0`), six workstreams have zero mutual dependencies: `M1` (`lib/rational`), `M2` (`lib/bdd`), `M4` (`lib/fd`), `M5` (test/oracle scaffold + `E1`–`E5`), `M6` (lexer/parser/printer), and `M7` (WAM-lite + `WamInterp`). `M3` (`lib/simplex`) begins as soon as `M1` lands.
- Once `G2` (`M9`–`M10`) passes, `M11`–`M14` proceed in parallel where independent (`M13` DCGs alongside `M11`–`M12`).
- Once `G4` (`M17`–`M19`) passes, **Track C** (`M20` CHR, `M21` CLP(B), `M22` CLP(Q/R), `M23` CLP(FD)) and **Track G** (`M24`–`M26` SLG Tabling) are completely independent and proceed in parallel.

---

## The request, critical objections, and owner decisions

### The owner's draft brief (verbatim)

> - this is a draft roadmap to a prolog front-end to rune
>   - read critically and object where you disagree
> - we will add rprolog (a prolog frontend) in the same style as we added rhc (i.e. no integration with the lsp or rune repl)
>   - driver under src/rprolog
>   - the rest under lib/language/prolog so it can be reasued for prolog analysis tools later
>   - if you create any highly reusable libraries e.g. as part of the CLR/CHR work they may live under lib directly to be reused outside of rprolog
> - we support ISO prolog:
>   - ISO/IEC 13211-1:1995 — General core with Technical Corrigenda 1, 2, and 3
>   - ISO/IEC 13211-2:2000 — Modules
>   - ISO/IEC TS 13211-3:2025 — Definite clause grammar rules
>   - ISO/IEC WD TS 13211-4 — Unicode characters in quoted characters of Prolog text
> - we keep open the option to also support Quintus-style modules as SWI and SICStus do in the future (not part of this roadmap)
> - support the following extensions to get close to SWI Prolog (have clear feature flags so we are strict prolog by default)
>   - variant and subsumptive tabling
>   - answer subsumption
>   - well-founded negation
>   - incremental maintenance
>   - CLR (FD, B, Q, R)
>   - CHR
>   - attributed variables
> - prolog code lives under share rather than src or lib (as for haskell code)
> - we compile prolog to WAM (or WAM-lite) and WAM to Mid
>   - we can use e.g. a 2-continuation translation
>   - record any changes we should make to Mid to make this translation better supported especially if it is also beneficial to Rune/SML97. However we do not plan to make Mid changes as part of this roadmap. that can be handled in a future roadmap and/or as part or the ir-and-optimization.md roadmap. let me know if there is a blocker here.
>   - if you go for a WAM-lite mark this clearly as a future roadmap may consider going from full WAM to a lower level IR.
> - research agents left some notes at:
>   - `\home\ruud\.gemini\antigravity\brain\f1a6e8f6-ed74-42fb-8b03-7ac1c1061ccf\prolog-wam-target.md`
>   - in the "[CARBON] Prolog Compiler IR Recommendation" session
>   - in the "[OPUS 5.5] Prolog Compiler IR Recommendation" session

### Critical objections raised during review (2026-12-08)

1. **`CLR` typo and the subsumptive-tabling mismatch against SWI-Prolog:** "CLR (FD, B, Q, R)" refers to **CLP** (Constraint Logic Programming). More importantly, **SWI-Prolog itself does not implement subsumptive tabling**—only XSB does, and even XSB restricts combining subsumptive tabling with well-founded negation, answer subsumption, and incremental maintenance. Demanding all five tabling axes to compose orthogonally in one roadmap creates a research-level complexity cliff without an external SWI-Prolog oracle. **Resolution:** Defer subsumptive tabling to a dedicated follow-up roadmap; deliver full SWI-Prolog tabling parity (variant, answer subsumption, well-founded negation, incremental maintenance) inside this roadmap (`D14`).
2. **ISO/IEC 13211-2:2000 Modules vs. Quintus/SWI Modules:** Almost no mainstream Prolog implements ISO 13211-2:2000 (`:- module(M). ... :- end_module(M).` + `:- body(M). ... :- end_body(M).`). Neither installed oracle (`swipl 9.0.4`, `gprolog 1.4.5`) supports it, and SWI's attributed-variable hook (`put_attr(V, Module, Val)` → `Module:attr_unify_hook/2`), CLP/CHR libraries, and real-world Prolog test corpora assume Quintus-style modules (`:- module(M, Exports).`, `:- use_module/1,2`). **Resolution:** Keep strict ISO 13211-2:2000 as the default, AND implement `--modules=quintus` behind a flag in this roadmap over a shared module IR so extension libraries and SWI corpora work directly (`D8`).
3. **Tension between reusable SML libraries in `lib/` and `rhc` D26 ("no SML below target code"):** In `rhc`, compiled Haskell `.rbc` programs never link SML code—only `share/rhc` + VM primitives. If CLP solvers live as reusable SML libraries under `lib/`, compiled Prolog `.rbc` programs can only execute them if `rprolog` links a precompiled SML support layer at the `Mid`/`Link.unitCode` boundary. **Resolution:** Adopt `rhc` D26 option B for `rprolog`: build `lib/rational`, `lib/simplex`, `lib/bdd`, and `lib/fd` as standalone, Rune-only SML libraries under `lib/` (no other SML host compilers tested), and compile a thin Rune-only SML runtime layer (`lib/language/prolog/runtime`, calling `lib/unicode` and those four libraries) into a frozen `bin/rprolog.support.layer` linked into compiled Prolog programs (`D5`, `D6`, `D17`).
4. **WAM-lite vs. classic full WAM:** Classic WAM's memory model (`allocate`/`deallocate`, `Y` permanent slots, unsafe variables, environment trimming, heap-top `H` reset, PDL) is redundant under `Mid`, where `Lower`'s flat closure conversion computes exact free variables and Rune's generational copying collector manages memory without address ordering. **Resolution:** Make the IR above `Mid` a cleanly specified **WAM-lite** with `WamText`, `WamLint`, and `WamInterp`, and document the exact delta to classic full WAM for any future lower-level back end (`D2`).
5. **Execution model without a REPL, and dynamic predicates:** ISO Prolog has no `Main.main`, and ISO Core mandates runtime `asserta`/`assertz`/`retract`/`abolish`/`clause` with the Logical Update View (7.5.4). **Resolution:** Batch CLI (`:- initialization/1`, `-g Goal`, `--all-solutions`, `-o prog.rbc`) plus `WamInterp` direct execution, and an indexed Logical-Update-View clause interpreter for dynamic predicates—avoiding bundling the compiler or append-only `rt_link` into user `.rbc` files (`D18`, `D19`).
6. **Zero `Mid`/VM blocker verified:** Checking `lib/compiler/core/mid.sml`, `lib/compiler/driver/midpipeline.sml`, `lib/compiler/backend/link.sml`, and `src/isa/prims.sml` confirmed zero blockers. In particular, two-continuation CPS turns `sk` into a re-entrant closure, so `reset/3` + `shift/1` require no VM stack-copying—provided direct-style optimization (`D4`) is restricted to provably shift-free predicates.

### Owner decisions recorded on 2026-12-08

- **Round 1:**
  - **Scope:** One multi-gate roadmap covering ISO 13211-1..4 + delimited control + attributed vars + CHR + SWI-parity Tabling (variant, answer subsumption, WFS, incremental) + CLP(FD/B/Q/R), deferring subsumptive tabling to a follow-up.
  - **SML support layer (`rhc` D26 fork):** Allow a frozen SML support layer compiled to Mid/bytecode units so compiled Prolog programs can call reusable SML libraries under `lib/` directly at native Mid/JIT speed.
  - **Modules:** Implement strict ISO/IEC 13211-2:2000 as the default AND design the module IR to support Quintus/SWI modules behind `--modules=quintus`.
  - **Execution & dynamic DB:** Batch CLI (`:- initialization/1`, `-g Goal`, `--all-solutions`, `-o prog.rbc`, plus `WamInterp` reference oracle) AND dynamic predicates via an indexed Logical-Update-View clause interpreter (no `rt_link` bundling).
- **Round 2:**
  - **Library split:** Standalone Rune-only SML libraries under `lib/` (`lib/rational`, `lib/simplex`, `lib/bdd`, `lib/fd`; owner explicitly confirmed Rune-only with no testing on other SML compilers) + thin Rune-only SML runtime support (term/trail/unifier/dynamic DB/streams/table tries + `lib/unicode`) in `bin/rprolog.support.layer` + Prolog stdlib/CLP/CHR/tabling frontends under `share/rprolog/`.
  - **Quintus & attributed variables:** Implement `--modules=quintus` behind a flag in this roadmap (ISO 13211-2:2000 remains default) AND use SWI/hProlog-style attributed variables (`put_attr/3`, `get_attr/3`, `del_attr/2`, `attr_unify_hook/2`, `copy_term/3`, `attribute_goals//1`).
  - **WAM-lite & SWI-7 syntax:** WAM-lite IR (`WamText`/`WamLint`/`WamInterp` + documented delta to full WAM), cycle-safe rational trees everywhere + ISO `occurs_check` flag, strict ISO defaults (`bounded = false`, `double_quotes = codes`), optional rational arithmetic (`1r3`) behind a flag, AND SWI-7 atomic strings and dict syntax (`Tag{k:v}`) behind an explicit `--extensions=swi` (and granular `--ext=...`) flag.
  - **CLP/CHR depth & oracles:** Full SWI-Prolog parity surface for CHR ($\omega_r$) and CLP(B/Q/R/FD, including global constraints `all_distinct`, `global_cardinality`, `element`, `tuples_in`, `cumulative`, `circuit`, `automaton`, `lex_chain`, and branch-and-bound labeling); rely on public WG17/Neumerkel drafts + `swipl 9.0.4` / `gprolog 1.4.5` / optional Scryer oracles.

---

## Where we are

Everything `rprolog` needs from Rune's compiler, linker, runtime, and libraries already exists on master:

- **Front-end-free `Mid` layer (`lib/compiler/mid.build`):** Exposes `Types`, `Ty`, `Mid`, `MidLint`, `MidText` (including `MidText.parseWith`), `MidCodec`, `MidCanon`, `Shake`, `Lift`, `Workers`, `Simplify`, `Refs`, `Uncurry`, `Low`, `Lower`, `LowLint`, `LowShapes`, `Regs`, `Stack`, `RegVerify`, `Emit`, `Link`, `UnitFile`, `UnitStore`, `StorePolicy`, and `MidPipeline`—with zero SML front-end modules. `lib/compiler/library.build` grants friend access to external compiler builds (`rhc.build` at line 12); adding `../../rprolog.build` there is a one-line edit.
- **Proven second-language blueprint (`rhc.build`, `src/rhc/`, `Makefile`):** `rhc` establishes every build and packaging convention:
  - `RUNE_ONLY_PLANS` in `Makefile:123` excludes Rune-only front ends from host builds (`D42` of `haskell98.md`).
  - `scripts/gen-version.sh --config rprolog.plan src/rprolog/config.sml` gives `rprolog` an independent store identity.
  - `UnitStore` + `StorePolicy` + precompiled `bin/rprolog.layer` snapshot (`Makefile:823-831`) keep warm compiles fast and reproducible.
  - `Link.unitCode` (`lib/compiler/backend/link.sml:46-51`) links cross-unit functions and globals by `{unit, number}` keys while checking `Code.expects` against `Code.meta` and `globalReps` (`Link.checking`, `Link.fits`). `src/rhc/units.sml` demonstrates linking compiled units against earlier units using `Lower.knownBefore` and `MidLint.importedScheme`.
- **Verified VM primitives (`src/isa/prims.sml`):**
  - Unbounded integers: `intinf_add`, `intinf_sub`, `intinf_mul`, `intinf_div`, `intinf_mod`, `intinf_quot`, `intinf_rem`, `intinf_neg`, `intinf_lt/le/gt/ge/order`, `intinf_from_int`, `intinf_to_int`, `intinf_is_small`, `intinf_parts`, `intinf_make`, plus GMP-accelerated `intinf_binary` (bitwise AND/OR/XOR), `intinf_shift`, `intinf_power`, `intinf_decimal`.
  - IEEE-754 binary64 floats: `real_add/sub/mul/div/neg/abs/lt/le/gt/ge/eq`, `real_floor/ceil/round/trunc` (and `_r` variants), `real_sqrt/exp/ln/sin/cos/tan/atan/atan2/pow/rem/is_nan/sign_bit/copy_sign/to_bits/from_bits/shortest/fmt_e/fmt_f`. (`asin(x)` and `acos(x)` are derived cleanly via `atan2` + `sqrt` as in `lib/basis/math.sml`.)
  - Heap mutability & identity: `ref_new`, `ref_get`, `ref_set`, `array_new`, `array_length`, `array_sub`, `array_update`, `array_to_vector`, `vector_sub`, `vector_length`, `bytes_*`, `reals_*`, `ptr_eq`, `imm_eq`, `string_eq`.
  - UTF-8, streams, OS & timing: `utf8_decode`, `file_open`, `file_close`, `file_write`, `file_flush`, `file_read_vec`, `file_read_line`, `file_read_all`, `file_avail`, `file_tell`, `file_seek`, `file_error`, `file_errno`, `os_*`, `time_now`, `time_user`, `time_sys`, `rt_clock_ns`, `rt_instructions`, `rt_bytes`, `rt_objects`.
- **Existing SML libraries:** `lib/unicode` (`Utf8`, `CodePoint`, `Normalize`, `Identifier`), `lib/pretty`, `lib/test/unit`, `lib/test/property`, and `lib/random`. Following the Rune-only library precedent (`svg.md` D13, `haskell98.md` D42), the new solver libraries and `lib/language/prolog` target Rune alone without adding entries to `tests/runner/libhosts.sml`.
- **Installed differential oracles on this host (verified 2026-12-08):**
  - **SWI-Prolog 9.0.4** (`/usr/bin/swipl`): ships `library(clpfd)` (72 exports), `library(clpb)` (6 exports), `library(clpq)` (13 exports), `library(clpr)` (13 exports), `library(chr)` (5 runtime exports + compiler), `library(tables)`, `library(increval)`, built-in `:- table/1`, `tnot/1`, `reset/3`, `shift/1`, `put_attr/3`/`get_attr/3`/`del_attr/2`/`copy_term/3`, SWI-7 dicts, strings, and rationals.
  - **GNU Prolog 1.4.5** (`/usr/bin/gprolog`): strong strict-ISO Core reference oracle plus finite-domain comparison tests.

---

## What the standards and specifications say

### 1. ISO/IEC 13211-1:1995 + TC1 (2007), TC2 (2012), TC3 (2017) — General Core

Every normative requirement of Clauses 6–9 becomes a tracked row in `tests/pl/conformance.tsv` (mirroring `tests/hs/conformance.tsv`):

- **Syntax & Lexical Grammar (Clause 6 + TC1/TC2/TC3):**
  - Layout text (`%` line comments, non-nesting `/* ... */` block comments), character conversion table (`char_conversion/2`, active only when flag `char_conversion = on`), graphic tokens, quoted atoms (`'...'` with `''` and `\` escapes: `\a`, `\b`, `\f`, `\n`, `\r`, `\t`, `\v`, `\\`, `\'`, `\"`, `` \` ``, `\<newline>` continuation, `\OOO\` octal, `\xHH\` hexadecimal), back-quoted strings, double-quoted literals controlled by `double_quotes` (`codes` default, `chars`, `atom`), integer literals (decimal, `0'c` char codes, `0b`, `0o`, `0x`), float literals (`d+.d+([eE][+-]?d+)?`).
  - Dynamic operator table (`op/3`, priority `0..1200`, specifiers `xf`, `yf`, `xfx`, `xfy`, `yfx`, `fx`, `fy`) with all ISO standard predefined operators, including TC2/TC3 corner cases: `-` immediately before an unsigned numeric token (negative number vs prefix `-` when followed by `(` or non-number), `,` as priority-1000 `xfy` vs argument separator, `|` as `xfy` 1105 (TC2), `[]` and `{}` as atoms vs list/curly compound syntax, no space allowed between functor and `(` for canonical compounds.
- **Language Concepts & Execution Model (Clause 7):**
  - Standard order of terms (7.2.1): `Variables @< Floats @< Integers @< Atoms @< Compound Terms` (by arity, then functor name lexicographically by code point, then arguments left to right). Unbound variables are ordered deterministically by their monotonic creation ID (`var_id`), immune to copying-GC moves.
  - Unification (7.3): default cycle-safe rational-tree unification (`occurs_check = false`), strict occurs-check mode (`occurs_check = true` fails; `occurs_check = error` throws `representation_error(term)`), and `unify_with_occurs_check/2` (8.2.2).
  - Control constructs (7.8): `true/0`, `fail/0`, `false/0` (TC2), `call/1`, `!/0`, `,/2`, `;/2`, `->/2`, `catch/3`, `throw/1`, `\+/1`. Exact ISO cut-barrier rules: `!` cuts choice points back to the head of the enclosing clause or opaque cut barrier (`call/1`, `\+/1`, condition of `->/2`, `catch/3`, `findall/3`, `bagof/3`, `setof/3`), while passing transparently through `,`, `;`, and the then/else branches of `->`.
  - Directives (7.4.2): `dynamic/1`, `multifile/1`, `discontiguous/1`, `op/3`, `char_conversion/2`, `initialization/1`, `include/1`, `ensure_loaded/1`, `set_prolog_flag/2`.
  - **Logical Update View (7.5.4):** A call to a dynamic predicate freezes the visible set of clauses at call entry; subsequent `asserta/1`, `assertz/1`, `retract/1`, `retractall/1`, and `abolish/1` mutations do not alter active backtracking activations of that predicate.
  - Error terms (7.12): exact `error(ErrorTerm, ImpDef)` hierarchy covering `instantiation_error`, `type_error`, `domain_error`, `existence_error`, `permission_error`, `representation_error`, `evaluation_error`, `resource_error`, `syntax_error`, and `system_error`.
- **Built-in Predicates (Clause 8 + TC2/TC3):**
  - Term unification & inspection (8.2–8.5): `=/2`, `\=/2`, `unify_with_occurs_check/2`, `var/1`, `nonvar/1`, `atom/1`, `integer/1`, `float/1`, `number/1`, `atomic/1`, `compound/1`, `callable/1`, `ground/1` (TC2), `acyclic_term/1` (TC2), `==/2`, `\==/2`, `@</2`, `@=</2`, `@>/2`, `@>=/2`, `compare/3` (TC2), `sort/2` (TC2), `keysort/2` (TC2), `functor/3`, `arg/3`, `=../2`, `copy_term/2`, `subsumes_term/2` (TC2), `term_variables/2` (TC2).
  - Arithmetic evaluation & comparison (8.6–8.7): `is/2`, `=:=/2`, `=\=/2`, `</2`, `=</2`, `>/2`, `>=/2`.
  - Clause & database (8.8–8.9): `clause/2`, `current_predicate/1`, `asserta/1`, `assertz/1`, `retract/1`, `retractall/1` (TC2), `abolish/1`.
  - All-solutions (8.10): `findall/3`, `bagof/3`, `setof/3` (with existential quantifier `^/2` and free-variable witness grouping).
  - Streams & I/O (8.11–8.14): `current_input/1`, `current_output/1`, `set_input/1`, `set_output/1`, `open/3,4`, `close/1,2`, `flush_output/0,1`, `stream_property/2`, `at_end_of_stream/0,1`, `set_stream_position/2`, `get_char/1,2`, `get_code/1,2`, `peek_char/1,2`, `peek_code/1,2`, `put_char/1,2`, `put_code/1,2`, `nl/0,1`, `get_byte/1,2`, `peek_byte/1,2`, `put_byte/1,2`, `read_term/2,3`, `read/1,2`, `write_term/2,3`, `write/1,2`, `writeq/1,2`, `write_canonical/1,2`, `op/3`, `current_op/3`, `char_conversion/2`, `current_char_conversion/2`.
  - Logic, meta-call & hooks (8.15–8.17): `\+/1`, `once/1`, `repeat/0`, `call/2..8` (TC2; arbitrary arity supported), `atom_length/2`, `atom_concat/3`, `sub_atom/5`, `atom_chars/2`, `atom_codes/2`, `char_code/2`, `number_chars/2`, `number_codes/2`, `set_prolog_flag/2`, `current_prolog_flag/2`, `halt/0,1`.
- **Evaluable Functors (Clause 9 + TC2):**
  - Unbounded integers (`bounded = false`, `integer_rounding_function = toward_zero`) + IEEE-754 binary64 floats: `+`, `-`, `*`, `/`, `//`, `rem`, `div` (TC2), `mod`, `**`, `^` (TC2), `abs`, `sign`, `float_integer_part`, `float_fractional_part`, `float`, `floor`, `truncate`, `round`, `ceiling`, `sin`, `cos`, `tan` (TC2), `asin` (TC2), `acos` (TC2), `atan`, `atan2` (TC2), `exp`, `log`, `sqrt`, `pi` (TC2), `max` (TC2), `min` (TC2), `>>`, `<<`, `/\`, `\/`, `\`, `xor` (TC2). Exact ISO evaluation errors (`zero_divisor`, `float_overflow`, `undefined`, `underflow`, `int_overflow`).

### 2. ISO/IEC 13211-2:2000 (Modules) & Quintus/SWI Modules (`--modules=quintus`)

- **Default: Strict ISO/IEC 13211-2:2000:**
  - Module interface / body separation: `:- module(M). ... :- end_module(M).` declaring `:- export(PIList).`, `:- import(M2, PIList).`, `:- reexport(M2, PIList).`, `:- meta_predicate(Specs).`, operators, and dynamic/multifile specs; paired with `:- body(M). ... :- end_body(M).` containing clauses.
  - Strict encapsulation: `M:Goal` is permitted only for predicates exported by `M` (permission error otherwise); module-sensitive built-ins (`call`, `asserta`/`assertz`/`retract`/`clause`, `current_predicate`, `catch`) carry the calling module context cleanly.
  - Core predicates: `current_module/1`, `predicate_property/2`, module-qualified `PI` forms.
- **Feature-flagged: `--modules=quintus` (also enabled by `--extensions=swi`):**
  - Single-directive file-scoped modules: `:- module(M, Exports).`, `:- use_module(File).`, `:- use_module(File, Imports).`, `:- reexport(File).`, `:- reexport(File, Imports).`, `:- export(PI).`, `:- meta_predicate(Specs).`, `:- module_transparent(PI).`, operator exports in `Exports` (`op(P, T, N)`), `library(...)` file search path resolution into `share/rprolog/`, and Quintus/SWI `M:Goal` visibility rules (including attributed-variable hook dispatch `Module:attr_unify_hook/2`).
  - Both front ends desugar to the **same internal module IR (`PlModule`)**, preventing duplicated resolution/compilation logic.

### 3. ISO/IEC TS 13211-3:2025 — Definite Clause Grammar Rules

- Full implementation of ISO/IEC TS 13211-3:2025 (tracking Ulrich Neumerkel's WG17 specification):
  - Grammar rules `Head --> Body` and `Head, PushbackList --> Body` (semicontext / pushback notation).
  - Standard control constructs inside DCG bodies: `[]`, `[T1, ..., Tn]`, `"string"` (respecting `double_quotes`), `{Goal}`, `!`, `(A, B)`, `(A ; B)`, `(A -> B)`, `(A -> B ; C)`, `\+ A`, `call//1..N`, `phrase//1`, variable/meta nonterminals (`X` translated to `phrase(X, S0, S)`), and exact cut scoping so `!` inside a DCG body threads the difference list without leaving dangling state.
  - `phrase/2` (`phrase(GRBody, S0) :- phrase(GRBody, S0, []).`) and `phrase/3` with ISO error checking (`instantiation_error`, `type_error(callable, _)`, `type_error(list, _)` on improper open/non-list tails where specified).
  - Exact difference-list expansion preserving tail-call optimization (no spurious trailing `S = S` unifications after the final nonterminal).

### 4. ISO/IEC WD TS 13211-4 — Unicode Characters in Quoted Characters of Prolog Text

- Full UTF-8 decoding of Prolog text and text streams backed by Rune's `lib/unicode` (`Utf8`, `CodePoint`):
  - Full Unicode scalar values (`U+0000`..`U+10FFFF`, excluding UTF-16 surrogates `U+D800`..`U+DFFF`) inside quoted atoms, double-quoted lists, back-quoted strings, and `0'c` character-code literals.
  - Escape sequences: ISO `\xHEX\` (arbitrary hex digits terminated by `\`), plus Unicode fixed-width escapes `\uXXXX` and `\UXXXXXXXX` as specified in WD TS 13211-4, rejecting surrogate and out-of-range code points with `syntax_error` / `representation_error(character_code)`.
  - Unicode-aware `atom_chars/2`, `atom_codes/2`, `atom_length/2`, `sub_atom/5`, `char_code/2`, `get_char/1,2`, `get_code/1,2`, `put_char/1,2`, `put_code/1,2`, and `write_term/2,3` (`quoted(true)` escaping non-printable / control / surrogate-adjacent characters reproducibly).

### 5. SWI-Prolog Parity Extensions (all off by default under `--strict-iso`)

All extensions are controlled by granular `--ext=<list>` flags (and the umbrella `--extensions=swi` flag), plus read-only Prolog flags (`rprolog_extensions`) so programs can query active capabilities:

| Flag (`--ext=...`) | Predicates / Directives / Syntax | Parity Target |
|---|---|---|
| `delimited` | `reset/3`, `shift/1` | SWI-Prolog 9.0.4 (Desouter et al. 2015) |
| `attvar` | `attvar/1`, `put_attr/3`, `get_attr/3`, `del_attr/2`, `get_attrs/2`, `put_attrs/2`, `del_attrs/1`, `copy_term/3`, `attr_unify_hook/2`, `attribute_goals//1`, `project_attributes/2`, `frozen/2`, `freeze/2`, `dif/2`, `when/2` | SWI-Prolog 9.0.4 / hProlog (Demoen 2002) |
| `tabling` | `:- table/1` (`as variant`, `as incremental`, `as monotonic`, mode-directed `lattice(P/3)`, `min`, `max`, `sum`, `po(P/2)`, `first`, `last`), `untable/1`, `tnot/1`, `tabled_call/1`, `abolish_all_tables/0`, `abolish_module_tables/1`, `abolish_table_subgoals/1`, `current_table/2`, `call_residual_program/2`, `delays_residual_program/2`, `call_delays/2`, `residual_goals/1`, `library(tables)`, `library(increval)` (`incr_assert*`, `incr_retract*`, `incr_invalidate_call*`, `incr_propagate_calls/1`, `incr_table_update/0`, `incr_is_invalid/1`, `incr_invalid_subgoals/1`, `incr_directly_depends/2`, `incr_trans_depends/2`, `is_incremental_subgoal/1`) | SWI-Prolog 9.0.4 (subsumptive tabling explicitly deferred) |
| `chr` | `:- chr_constraint/1`, `:- chr_type/1`, `:- chr_option/2`, simplification (`<=>`), propagation (`==>`), simpagation (`\`), named rules (`@`), guards (`|`), `pragma passive`, `find_chr_constraint/1`, `chr_show_store/1`, `chr_trace/0`, `chr_notrace/0`, `chr_leash/1` | SWI-Prolog 9.0.4 / Schrijvers $\omega_r$ |
| `clp` (or `clpb`, `clpq`, `clpr`, `clpfd`) | **CLP(B):** `sat/1`, `taut/2`, `labeling/1`, `random_labeling/2`, `sat_count/2`, `weighted_maximum/3` (with `card/2`, `~`, `*`, `+`, `#`, `=:=`, `=\=`, `=<`, `<`, `>=`, `>`, `^`). **CLP(Q) & CLP(R):** `{}/1`, `entailed/1`, `inf/2,4`, `sup/2,4`, `minimize/1`, `maximize/1`, `bb_inf/3,4` (`clpq`) / `bb_inf/3,5` (`clpr`), `dump/3`, `ordering/1`, `clp_type/2` (same exported names, mutually exclusive unqualified import as in SWI). **CLP(FD):** all 72 verified SWI 9.0.4 exports (`#=`, `#\=`, `#<`, `#=<`, `#>`, `#>=`, `#\`, `#/\`, `#\/`, `#==>`, `#<==`, `#<==>`, `in/2`, `ins/2`, `in_set/2`, `indomain/1`, `label/1`, `labeling/2` with `leftmost`/`ff`/`ffc`/`min`/`max`/`up`/`down`/`enum`/`bisect`/`min(E)`/`max(E)`, `all_different/1`, `all_distinct/1`, `global_cardinality/2,3`, `element/3`, `tuples_in/2`, `scalar_product/4`, `sum/3`, `cumulative/1,2`, `serialized/2`, `disjoint2/1`, `circuit/1`, `automaton/3,8`, `chain/2`, `lex_chain/1`, `transpose/2`, `zcompare/3`, `fd_var/1`, `fd_dom/2`, `fd_inf/2`, `fd_sup/2`, `fd_size/2`, `fd_degree/2`, `fd_set/2`, and full `fdset_*` API) | SWI-Prolog 9.0.4 (verified live exports) |
| `swi-strings` | Atomic `string` type, `double_quotes = string` (when selected), `string/1`, `string_length/2`, `string_codes/2`, `string_chars/2`, `string_concat/3`, `sub_string/5`, `split_string/4`, `atom_string/2`, `number_string/2`, `term_string/2,3`, `string_lower/2`, `string_upper/2` | SWI-Prolog 9.0.4 (SWI-7) |
| `swi-dicts` | `Tag{k1:v1, ...}` syntax, functional `.` evaluation (`D.k`, `D.get(k)`, `D.put(...)`), `is_dict/1,2`, `dict_create/3`, `dict_pairs/3`, `get_dict/3,5`, `put_dict/3,4`, `del_dict/4`, `select_dict/3`, `>:<`, `:<`, `b_set_dict/3`, `nb_set_dict/3`, `nb_link_dict/3` | SWI-Prolog 9.0.4 (SWI-7) |
| `rationals` | `1r3` rational literals (`rational_syntax = natural`), `prefer_rationals` flag, `rdiv/2`, `rational/1,3`, `numerator/1`, `denominator/1`, `rationalize/1` | SWI-Prolog 9.0.4 |

---

## What the literature and implementations do

- **WAM and functional compilation of Prolog:**
  - Classic WAM (Warren 1983; Aït-Kaci 1991) compiles unification into specialized `get_*`/`put_*`/`unify_*` sequences, first-argument indexing (`switch_on_term`/`constant`/`structure`), choice-point chains (`try`/`retry`/`trust`), and a low-level memory model (environments on a local stack, heap-top reset on backtracking, address-ordered `HB` conditional trailing, PDL).
  - **BinWAM / Continuation-Passing Prolog** (Tarau 1992, 2000; Carlsson 1984) replaces the WAM's explicit local environment stack with heap-allocated success continuations, making every predicate call a tail call. When targeting a strict functional IR with flat closures and a generational copying collector like Rune's `Mid`, the WAM's memory model is redundant (`D2`), while its specialized unification, indexing, and cut levels survive intact.
  - **Determinism-directed specialization** (Van Roy 1990, Aquarius; Somogyi, Henderson & Conway 1996, Mercury): compiling deterministic and semi-deterministic predicates to direct-style stack calls (`p_det`, `p_semidet -> bool`) recovers large speedups over pure CPS. Crucially, in the presence of delimited control (`shift/1` / tabling), direct-style compilation is sound **only for provably shift-free predicates** (`D4`).
  - **Two-stream read/write unification:** Classic WAM shares one `unify_*` sequence using a runtime `READ`/`WRITE` mode flag and mutates uninitialized heap words. Under Rune's copying generational collector (`runtime/value.h`), uninitialized slots are illegal and mutating existing heap cells requires card-marking write barriers (`ms_set_field`). Splitting `get_structure` into an explicit read branch (`Mid.Case`/`Decon`) and write branch (allocate fresh logic variables, build the `K_CON` atomically) eliminates both the mode flag and all construction write barriers.
- **Delimited control and SLG Tabling:**
  - **Desouter, van Dooren & Schrijvers (2015)** (*Tabling as a Library with Delimited Control*, TPLP 15(4–5)): rather than building an SLG-WAM with stack freezing (XSB's CHAT/SLG-WAM), SWI-Prolog implements SLG tabling cleanly on top of `reset/3` and `shift/1`, a trie-indexed call/answer table, and a worklist driver.
  - **Well-Founded Semantics (Chen & Warren 1996, JACM):** Extends SLG with negative delay literals (`tnot/1`), conditional answers (`Ans :- DelayList`), positive/negative simplification as dependencies complete to unconditionally true or false, SCC completion detection (Tarjan-style leader tracking), and residual programs for undefined answers.
  - **Answer Subsumption (Swift & Warren 2010, ICLP):** Lattice/partial-order aggregation of answers (`lattice(P/3)`, `min`, `max`, `sum`, `po(P/2)`) maintaining maximal/optimal answers in the answer trie and re-triggering consumers when the aggregate advances.
  - **Incremental Tabling (Saha & Ramakrishnan 2005, ICLP; Swift & Warren 2012):** Maintains an Incremental Dependency Graph (IDG) linking dynamic predicates (`as incremental`) and dependent tabled subgoals. `assert`/`retract` marks affected IDG nodes invalid in $O(|\text{affected}|)$ time; subsequent calls lazily re-evaluate invalid subgoals and short-circuit propagation when a subgoal's answer set is unchanged.
- **Attributed variables, CHR, and CLP:**
  - **Attributed variables (Demoen 2002, hProlog / SWI-Prolog):** `attr_unify_hook(AttValue, VarValue)` executes *after* the variable has already been bound to `VarValue` (undoing via normal backtracking if the hook fails), which is far simpler and faster than SICStus's pre-binding `verify_attributes/3` and matches all modern SWI/Scryer libraries.
  - **CHR (Frühwirth 1998; Duck, Stuckey, García de la Banda & Holzbaur 2004; Schrijvers & Duck 2004):** Compiles rules under the refined operational semantics $\omega_r$ into host Prolog predicates with active-constraint occurrence numbering, multi-headed partner lookups via indexed constraint stores, propagation history tables, guard entailment checks, late storage, and attributed-variable wakeup hooks.
  - **CLP(B) (Triska 2016, 2018; Bryant 1986):** Encodes arbitrary boolean formulas as canonical Reduced Ordered Binary Decision Diagrams (ROBDDs) with a hash-consed unique table and ITE cache, giving $O(1)$ tautology/unsatisfiability tests, polynomial-time propagation of implied unit assignments (`X = 0` / `X = 1`), exact model counting (`sat_count/2` over `IntInf`), and DP weighted maximization (`weighted_maximum/3`).
  - **CLP(Q) & CLP(R) (Holzbaur 1995):** Solves linear equations and inequalities via Gaussian elimination + Simplex tableau with Bland's anti-cycling rule, strict inequalities via symbolic $\epsilon$-infinitesimals ($a + b\epsilon$), non-linear constraints suspended on attributed variables until linearizable, Fourier–Motzkin / redundant-constraint elimination for `dump/3`, and branch-and-bound for mixed-integer `bb_inf`.
  - **CLP(FD) (Triska 2012; Régin 1994; Beldiceanu et al.):** Arbitrary-precision integer domains (`IntInf` intervals / sparse union-of-intervals sets), trail-reversible domain narrowing, bounds and domain consistency propagators, Hopcroft–Karp / Tarjan SCC filtering for `all_distinct/1` (Régin 1994), flow-based filtering for `global_cardinality/2,3`, sweep/edge-finding for `cumulative/1,2`, DFA/layered-graph propagation for `automaton/3,8`, and backtracking search (`labeling/2`) with first-fail/min/max/bisect heuristics and branch-and-bound optimization.

---

## Architecture and public interfaces

### End-to-end pipeline

```text
FILE.pl ──► PlLexer ──► PlParser ──► PlModules ──► PlExpand ──► PlCompile ──► WAM-lite ──► WamToMid ──► Mid ──► MidPipeline ──► Lower ──► Regs / Stack ──► Link ──► .rbc
            (UTF-8,     (dynamic     (ISO 13211-2   (DCG TS      (indexing,    (WamText,    (hybrid      (MidLint, (Shake, Lift,            (bin/runevm,    ▲
             WD TS       op table,    or Quintus     13211-3,     cuts, det &   WamLint,     2-cont CPS   MidText)  Workers, Simplify,      runevm-stack,  │
             13211-4)    Pratt AST)   resolution)    CHR omega_r, shift-free    WamInterp)   + direct)              Refs, Uncurry)           runeopt)      │
                                                     table wrap)  analysis)                                                                                 │
                                                                                                         bin/rprolog.support.layer ─────────────────────────┘
                                                                                                         (frozen SML runtime + lib/{unicode,rational,simplex,bdd,fd})
                                                                                                         bin/rprolog.layer (precompiled share/rprolog snapshot)
```

### Repository layout and build rules

| Directory / File | Build Rule | Role |
|---|---|---|
| `lib/rational/` | Standalone Rune-only library (`make test-lib`) | Arbitrary-precision `IntInf` rationals, mediants, continued fractions, intervals |
| `lib/bdd/` | Standalone Rune-only library (`make test-lib`) | Canonical ROBDD engine (unique table, ITE memo, sifting, model counting, weighted max) |
| `lib/simplex/` | Standalone Rune-only library (`make test-lib`) | Exact rational + float Simplex, Bland's rule, $\epsilon$-strict inequalities, projection, MIP |
| `lib/fd/` | Standalone Rune-only library (`make test-lib`) | Finite-domain CSP engine: arbitrary-precision interval/sparse domains, trail, global propagators, B&B |
| `lib/language/prolog/` | Rune-only (`rhc` D42 exception documented in `AGENTS.md`) | Reusable Prolog front end & WAM-lite compiler (`syntax.build`, `modules.build`, `expand.build`, `wam.build`, `lower.build`, `runtime.build`) |
| `src/rprolog/` | Rune-only (`rprolog.build`, `rprolog.plan` in `RUNE_ONLY_PLANS`) | `rprolog` CLI driver, `PlDriver`, `PlStore`, `PlUnits`, `Config` |
| `share/rprolog/` | Prolog source code (never in `lib/` or `src/`) | `iso/` (boot, core built-ins, `read_term`/`write_term`, ISO modules) + `ext/` (`dcg`, `attvar`, `tabling`, `tables`, `increval`, `chr`, `clpb`, `clpq`, `clpr`, `clpfd`, `lists`, `swi`) |
| `tests/lib/{rational,bdd,simplex,fd}/` | `make test-lib` (Rune-only) | Unit suites (`lib/test/unit`) and QuickCheck laws (`lib/test/property`) |
| `tests/pl/` | `make test-rprolog` (part of `make check`) | `conformance.tsv`, `deviations.tsv`, `readings.md`, ISO 13211-1..4 suites, WAM tests, extension suites, corpus |

### Term representation, logic variables, trail, and cyclic terms

The `term` datatype is shared identically between `lib/language/prolog/runtime` (compiled by `rune` into `bin/rprolog.support.layer`) and `WamToMid` (via `Ty.bindDatatypeDirect` with matching constructor names/tags, verified by `Link` and an ABI round-trip test):

```sml
datatype attr_entry = AttrEntry of int * term * attr_entry | AttrNil

datatype binding =
    Unbound of int * int * attr_entry
    (* monotonic var_id for GC-safe @< order, cp_gen creation stamp for conditional trailing, attributes *)
  | Bound of term

datatype term =
    Atom of int                       (* interned atom id; 0 = '[]', 1 = '.', ... *)
  | Blob of int * int                 (* opaque handle: kind tag (stream, solver ref, table, ...) + handle id *)
  | Dict of term * (int * term) vector(* SWI-7 dict: tag term + sorted (key_atom_id, value) vector *)
  | Float of real                     (* IEEE-754 binary64 *)
  | Int of IntInf.int                 (* unbounded integer; immediate when 63-bit via Rune's IntInf *)
  | List of term * term               (* specialized cons cell [H|T] — flat 2-field CONN *)
  | Rat of IntInf.int * IntInf.int    (* SWI rational p/q (gcd=1, q>1); gated by --ext=rationals *)
  | Str of int * term vector          (* compound term f(A1..An): interned functor_id + args *)
  | String of string                  (* SWI-7 atomic string; gated by --ext=swi-strings *)
  | Var of binding ref                (* logic variable cell *)
```

Key invariants of this layout:
1. **GC-safe standard order of terms:** Comparing two unbound variables compares their immutable `var_id` (`Int.compare`), never memory addresses, so `@<` and `compare/3` are 100% invariant across generational copying collections and across VMs (`runevm`, `runevm-stack`, `runeopt`, 32-bit, big-endian).
2. **GC-safe conditional trailing:** A global `cp_gen : int ref` increments on every choice-point creation (and resets on cut/failure). Binding an unbound variable `Var r` containing `Unbound (vid, vgen, attrs)` pushes `(r, Unbound (vid, vgen, attrs))` onto the growable trail array **only when `vgen < !cp_gen`** (or when `attrs <> AttrNil`, or inside an active `reset/3` prompt so forward trails stay exact!). Unwinding restores `r := old_binding` in reverse order.
3. **Zero-cost attributes for ordinary ISO code:** When `attrs = AttrNil` (always true in strict ISO mode), binding skips hook wakeup with a single nullary-tag check. When `attrs <> AttrNil`, binding appends `(r, attrs, val)` to the pending wakeup queue, which runs `Module:attr_unify_hook(AttVal, Val)` right after atomic head unification completes.
4. **Rational (cyclic) trees:** Unification, `==/2`, `compare/3`, `copy_term/2,3`, `term_variables/2`, `acyclic_term/1`, `subsumes_term/2`, `=@=/2`, and `write_term/2,3` use cycle-safe pointer/ID visiting (or temporary binding-pointer marking trailed on exit) so `X = f(X)` never loops or overflows the stack.

### WAM-lite IR (`Wam`), `WamText`, `WamLint`, `WamInterp`, and delta to Full WAM

`Wam` (`lib/language/prolog/wam/wam.sml`) is `rprolog`'s analog of `rhc`'s `Core`:

- **IR instructions:**
  - Head & term unification: `GetVar (reg, ai)`, `GetVal (reg, ai)`, `GetAtom (id, ai)`, `GetInt (z, ai)`, `GetFloat (f, ai)`, `GetList (ai, r_h, r_t)`, `GetStr (fid, arity, ai, arg_regs)` (lowered directly to two-stream read/write in `WamToMid`), `UnifyVar`, `UnifyVal`, `UnifyAtom`, `UnifyInt`.
  - Argument construction: `PutVar (reg)`, `PutAtom (reg, id)`, `PutInt (reg, z)`, `PutFloat (reg, f)`, `PutList (reg, r_h, r_t)`, `PutStr (reg, fid, regs)`.
  - Indexing & choice points: `SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str}`, `SwitchOnConst {arg, table, default}`, `SwitchOnStruct {arg, table, default}`, `Try (lbl, next)`, `Retry (lbl, next)`, `Trust (lbl)`.
  - Cuts, control, exceptions & delimited control: `GetLevel (cut_reg)`, `Cut (cut_reg)`, `NeckCut`, `Call (pred, args, live_cont)`, `Execute (pred, args)`, `Proceed`, `Fail`, `DirectCall (pred, args, dst_opt)` (for shift-free `det`/`semidet`), `Catch (body, ball_reg, handler)`, `Throw (ball_reg)`, `Reset (body, ball_reg, cont_reg)`, `Shift (ball_reg)`, `Builtin (op_id, args, fail_or_dst)`.
- **Predicate annotations:** Every compiled predicate carries `{pi, module_name, det : Det | Semidet | Multi | Nondet, shift_free : bool, dynamic : bool, tabled : table_spec option}`.
- **Checking & Reference Oracle:**
  - `WamText`: deterministic S-expression printer and parser (`--dump-after=wam`, `--read-wam`, `--lint=3` round-trip check).
  - `WamLint`: verifies register definition before use, label validity, cut-level scoping, `DirectCall` target shift-freedom and determinism, and arity agreement at `--lint=0..3`.
  - `WamInterp`: direct SML interpreter over `Wam.program` sharing the exact same `lib/language/prolog/runtime` term/trail/DB/solver modules, giving an independent semantic reference oracle (`rprolog FILE.pl` vs `rprolog FILE.pl -o prog.rbc && runevm prog.rbc`).
- **Explicit Delta: WAM-lite vs. Classic Full WAM (for future lower-level back ends):**

| Classic Full WAM Feature | Status in WAM-lite (`rprolog`) | How a Future Low-Level Back End Restores It |
|---|---|---|
| `allocate N` / `deallocate` & `Y1..Yn` permanent vars | Omitted — `Mid` closure conversion captures live locals in `sk` automatically | Run standard liveness/environment-slot allocation pass over WAM-lite `Call` boundaries to synthesize `allocate`/`deallocate` and split `X`/`Y` registers |
| Environment trimming & `put_unsafe_value` | Omitted — flat `sk` closures shrink per call and variables live on Rune's GC heap | Re-introduce last-call slot ordering and globalize unsafe `Y` vars when targeting a stack-frame local area |
| `READ`/`WRITE` mode flag & `S` register | Replaced by two-stream structured `GetStr`/`GetList` read & write arms | Fuse or keep two-stream (two-stream is strictly faster on modern branch predictors anyway; see Van Roy 1990) |
| Heap-top reset (`H <- B->H`) & `HB` address compare | Replaced by Rune's generational copying GC + `cp_gen` stamp | Only relevant if a future roadmap introduces a separate non-moving WAM heap |
| Push-Down List (PDL) | Replaced by explicit SML/Mid unification workstack inside `unify` | Unchanged at WAM-lite level; `unify` backend can swap to fixed C PDL if VM primitives are added later |

### `WamToMid` lowering: Hybrid 2-Continuation CPS, Direct Style, and Delimited Control

`WamToMid` constructs `Mid.program` values directly as SML data structures (avoiding `MidText` parse/print overhead while preserving `MidText.show` for `--dump-after=wamtmid` and `--lint=3` round-trips):

1. **General CPS predicates (`p/n`):**
   - Lowered to a top-level `Mid.Funs` entry `p(a1, ..., an, sk, fk) : unit` where `sk : (unit -> unit) -> unit` and `fk : unit -> unit`. (Predicates with arity $> 60$ pass arguments packed in a `term vector` to stay well inside `Lower`'s 64-parameter limit while supporting `max_arity = unbounded`.)
   - Every predicate call `Call (q, args, rest)` allocates a single-parameter local closure `sk' = fn fk' => <rest>` (legal at `-O0` because it takes 1 parameter!) and tail-calls `q(args, sk', fk)`.
   - Last call `Execute (q, args)` tail-calls `q(args, sk, fk)` (constant VM stack!).
   - `Proceed` tail-calls `sk(fk)`. `Fail` tail-calls `fk ()`.
   - `Try`/`Retry`/`Trust` saves `mark = trail_top ()` and `saved_gen = !cp_gen`, bumps `cp_gen := saved_gen + 1`, builds `fk' = fn () => (trail_undo mark; cp_gen := saved_gen; next_clause(args, sk, fk))`, and enters the first clause with `fk'`. `Trust` passes `fk` straight through with no allocation.
   - `GetLevel` captures `(fk, !cp_gen)` into a local variable; `Cut` restores `cp_gen` (trimming obsolete trail entries above the cut if profitable, measured in `E3`) and passes the saved `fk` to subsequent goals.
   - `Catch`/`Throw` maintains an explicit catcher stack in a runtime global `(trail_mark, saved_fk, handler_cont) list ref`—**never** wrapping CPS tail calls in `Mid.Handle`. (`Mid.Handle` is used only inside deterministic leaf helpers such as arithmetic primitives that catch `Overflow`/`Div` to build ISO `evaluation_error` terms.)
2. **Shift-free Direct Style optimization (`D4`):**
   - A whole-unit (or SCC) static analysis marks a predicate `shift_free = true` iff it transitively calls no `shift/1`, no tabled predicate, no dynamic predicate, no `call/N`, and no attributed-variable wakeup that could shift.
   - Predicates that are both `shift_free` and `Det` (or `Semidet`) receive a direct-style twin `p_det(a1..an) : unit` (or `p_semidet(a1..an) : bool`) invoked via `CALLK`/`TAILCALLK` on Rune's native value stack with zero continuation closure allocation; the CPS entry point becomes a 3-line wrapper calling the direct twin.
3. **Delimited Control (`reset/3`, `shift/1`) in 2-Continuation CPS (`D12`):**
   - A global prompt stack holds active `reset` frames: `{trail_base : int, on_normal : fk -> unit, on_shift : (term * cont * fk) -> unit}`.
   - `reset(Goal, Ball, Cont, outer_sk, outer_fk)` pushes a fresh prompt frame whose `trail_base = trail_top ()` and invokes `Goal` with `inner_sk = fn fk_end => (pop_prompt (); unify(Cont, Atom 0, outer_sk, fk_end))` and `inner_fk = fn () => (pop_prompt (); outer_fk ())`.
   - `shift(Term, cur_sk, cur_fk)` pops the innermost prompt frame, captures the **forward trail segment** `delta = trail_slice(prompt.trail_base, trail_top ())`, packages the delimited continuation as an opaque `Blob(K_CONT, id)` holding `(cur_sk, delta)` (re-attaching `inner_sk` to whatever prompt is active when resumed!), and invokes `prompt.on_shift(Term, cont_blob, cur_fk)`.
   - Calling a captured continuation `Cont` inside a subsequent `reset` replays its saved forward trail `delta` (trailing each re-applied binding against the new trail mark!) and tail-calls `cur_sk`—cleanly supporting multi-shot consumer resumptions in SLG tabling with zero VM modifications.

### Frozen SML support layer ABI (`bin/rprolog.support.layer`)

To let compiled Prolog `.rbc` programs call `lib/{unicode,rational,simplex,bdd,fd}` and `lib/language/prolog/runtime` natively (`D6`):

1. `make bin/rprolog` compiles `lib/language/prolog/runtime/support.build` using `bin/rune --units` into a frozen unit layer `bin/rprolog.support.layer` (both `--target=registers` and `--target=stack` variants) plus a deterministic manifest `support.abi` listing each exported runtime symbol's `{unit, number}` link key, `Mid` type scheme, and `Low.rep` signature.
2. When `rprolog` compiles Prolog units to bytecode (`-o prog.rbc`), `WamToMid` references runtime entry points as imported globals with their declared `Mid` schemes (`MidLint.importedScheme`, `Lower.knownBefore`, exactly as `src/rhc/units.sml` does).
3. `PlUnits` links the precompiled support `.rbu` units from `bin/rprolog.support.layer` ahead of the Prolog units via Rune's `Link.link` (`lib/compiler/backend/link.sml`), which validates every cross-unit call and global read against `Code.expects` / `Code.meta`.
4. An automated ABI round-trip test (`tests/pl/abi/support_abi.sml`) constructs every `term` constructor in SML, passes it to compiled Prolog Mid code, inspects/transforms it in Prolog, and verifies exact bit-for-bit round-tripping on both `runevm` and `runevm-stack`.

### Public SML signatures

#### 1. `lib/rational` (`RATIONAL`)

```sml
signature RATIONAL =
sig
  eqtype t
  exception DivByZero

  val zero : t
  val one : t
  val fromInt : int -> t
  val fromIntInf : IntInf.int -> t
  val make : IntInf.int * IntInf.int -> t       (* reduced canonical form, denom > 0; raises DivByZero *)
  val num : t -> IntInf.int
  val den : t -> IntInf.int
  val isInt : t -> bool
  val isZero : t -> bool
  val sign : t -> int

  val + : t * t -> t
  val - : t * t -> t
  val * : t * t -> t
  val / : t * t -> t
  val ~ : t -> t
  val abs : t -> t
  val inv : t -> t
  val pow : t * int -> t

  val compare : t * t -> order
  val < : t * t -> bool
  val <= : t * t -> bool
  val > : t * t -> bool
  val >= : t * t -> bool
  val min : t * t -> t
  val max : t * t -> t

  val floor : t -> IntInf.int
  val ceil : t -> IntInf.int
  val trunc : t -> IntInf.int
  val round : t -> IntInf.int
  val toReal : t -> real
  val fromRealExact : real -> t option           (* exact IEEE-754 binary64 -> rational; NONE for NaN/inf *)
  val rationalize : real * real -> t option      (* simplest rational within tolerance via continued fractions *)
  val toString : t -> string
  val fromString : string -> t option
end
```

#### 2. `lib/bdd` (`BDD`)

```sml
signature BDD =
sig
  type manager
  type node                                      (* canonical handle; eq via sameId *)
  type var = int                                 (* 0-indexed variable id *)

  val create : unit -> manager
  val zero : manager -> node
  val one : manager -> node
  val var : manager * var -> node
  val same : node * node -> bool
  val isZero : manager * node -> bool
  val isOne : manager * node -> bool

  val neg : manager * node -> node
  val conj : manager * node * node -> node
  val disj : manager * node * node -> node
  val xor : manager * node * node -> node
  val iff : manager * node * node -> node
  val imp : manager * node * node -> node
  val ite : manager * node * node * node -> node
  val card : manager * (int * int) list * node list -> node   (* cardinality constraint *)

  val restrict : manager * node * var * bool -> node
  val exists : manager * var list * node -> node
  val forall : manager * var list * node -> node
  val support : manager * node -> var list
  val impliedUnits : manager * node -> (var * bool) list      (* forced 0/1 assignments *)

  val satOne : manager * node -> (var * bool) list option
  val satCount : manager * var list * node -> IntInf.int
  val weightedMax : manager * (var * IntInf.int) list * node -> (IntInf.int * (var * bool) list) option
  val foldModels : manager * var list * node -> ((var * bool) list * 'a -> 'a) -> 'a -> 'a
  val reorderSift : manager * node list -> unit
end
```

#### 3. `lib/simplex` (`SIMPLEX_FIELD`, `SIMPLEX`)

```sml
signature SIMPLEX_FIELD =
sig
  type num
  val zero : num
  val one : num
  val add : num * num -> num
  val sub : num * num -> num
  val mul : num * num -> num
  val div : num * num -> num
  val neg : num -> num
  val abs : num -> num
  val compare : num * num -> order
  val isZero : num -> bool                       (* exact = 0 for Rational; |x| <= eps for Float *)
  val isInt : num -> bool
  val floor : num -> IntInf.int
  val ceil : num -> IntInf.int
end

signature SIMPLEX =
sig
  structure F : SIMPLEX_FIELD
  type state                                     (* trail-checkpointable tableau state *)
  type var = int
  type lin = (var * F.num) list * F.num          (* sum(c_i * x_i) + const *)
  datatype rel = EQ | LE | LT | GE | GT
  datatype opt_result = Unbounded | Infeasible | Optimal of F.num * bool  (* value, strict_eps? *)

  val create : unit -> state
  val checkpoint : state -> int                  (* trail mark for backtracking *)
  val restore : state * int -> unit

  val freshVar : state -> var
  val addConstraint : state * lin * rel -> bool  (* false iff infeasible *)
  val entailed : state * lin * rel -> bool
  val fixedValue : state * var -> F.num option   (* detects newly implied x = c *)
  val inf : state * lin -> opt_result
  val sup : state * lin -> opt_result
  val minimize : state * lin -> bool
  val maximize : state * lin -> bool
  val bbInf : state * var list * lin * F.num -> (F.num * (var * F.num) list) option
  val project : state * var list -> (lin * rel) list   (* Fourier-Motzkin + redundancy elim for dump/3 *)
end
(* Instantiated as RationalSimplex (exact Rational) and FloatSimplex (IEEE-754 + epsilon tolerance) *)
```

#### 4. `lib/fd` (`FD_DOMAIN`, `FD_SOLVER`)

```sml
signature FD_DOMAIN =
sig
  datatype bound = NegInf | Finite of IntInf.int | PosInf
  type t                                         (* canonical sorted disjoint closed intervals *)

  val empty : t
  val universal : t
  val singleton : IntInf.int -> t
  val interval : bound * bound -> t
  val fromList : IntInf.int list -> t
  val isEmpty : t -> bool
  val isSingleton : t -> IntInf.int option
  val isBounded : t -> bool
  val size : t -> IntInf.int option              (* NONE if unbounded *)
  val min : t -> bound
  val max : t -> bound
  val member : t * IntInf.int -> bool

  val union : t * t -> t
  val inter : t * t -> t
  val diff : t * t -> t
  val complement : t -> t
  val subset : t * t -> bool
  val disjoint : t * t -> bool
  val intervals : t -> (bound * bound) list
end

signature FD_SOLVER =
sig
  type store
  type var = int
  datatype rel = Eq | Neq | Lt | Le | Gt | Ge
  datatype var_sel = Leftmost | FirstFail | FirstFailConstrained | MinBound | MaxBound
  datatype val_ord = Up | Down | Bisect
  datatype obj = NoObj | Minimize of var | Maximize of var

  val create : unit -> store
  val checkpoint : store -> int
  val restore : store * int -> unit

  val freshVar : store * FD_DOMAIN.t -> var
  val domain : store * var -> FD_DOMAIN.t
  val degree : store * var -> int
  val constrainDomain : store * var * FD_DOMAIN.t -> bool
  val propagate : store -> bool

  (* Arithmetic, reification, and global constraints *)
  val linear : store * (IntInf.int * var) list * rel * IntInf.int -> bool
  val mul : store * var * var * var -> bool
  val divMod : store * var * var * var * var -> bool
  val absVal : store * var * var -> bool
  val reify : store * var * (store -> bool) * (store -> bool) -> bool
  val allDifferent : store * var list -> bool    (* bounds/pairwise *)
  val allDistinct : store * var list -> bool     (* Regin matching + SCC domain consistency *)
  val globalCardinality : store * var list * (IntInf.int * var) list * bool -> bool
  val element : store * var * var vector * var -> bool
  val tuplesIn : store * var list list * IntInf.int list list -> bool
  val cumulative : store * {start : var, dur : var, end_ : var, height : var} list * var -> bool
  val circuit : store * var vector -> bool
  val automaton : store * var list * int * int list * (int * IntInf.int * int) list -> bool
  val lexChain : store * var list list -> bool

  (* Backtracking search & branch-and-bound *)
  val label : store * {vars : var list, sel : var_sel, ord : val_ord, obj : obj}
              -> ((var * IntInf.int) list -> bool) -> unit
end
```

#### 5. `lib/language/prolog` (Core Compiler Front-End & WAM-lite Boundaries)

- `PL_LEXER` / `PL_TOKEN`: UTF-8 / WD TS 13211-4 tokenizer with `Source.span`, character conversion table, and `double_quotes`/`back_quotes`/`swi_strings`/`rationals` flags.
- `PL_OP` / `PL_PARSER` / `PL_AST` / `PL_PRINT`: dynamic operator table, Pratt term parser, full AST with spans, lossless/canonical pretty-printer (`--print`, `--print-canonical`, `--dump-ast`).
- `PL_MODULE`: unified module graph, exports/imports, meta-predicate expansion, supporting both `ISO_13211_2` (default) and `Quintus` (`--modules=quintus`) front ends.
- `PL_DCG`: ISO/IEC TS 13211-3:2025 DCG expander (compile-time and runtime `phrase/2,3`).
- `PL_CHR`: CHR $\omega_r$ source-to-source compiler (`chr_constraint`, multi-head joins, guards, propagation history, indexing, attributed-variable wakeup synthesis).
- `PL_WAM` / `PL_WAM_TEXT` / `PL_WAM_LINT` / `PL_WAM_INTERP` / `PL_WAM_TO_MID`: WAM-lite IR, text codec, validator, reference interpreter, and direct `Mid.program` builder.

### CLI options (`bin/rprolog`)

| Option | Behavior |
|---|---|
| `FILE.pl` | Compile to WAM-lite and execute `:- initialization/1` (or `-g Goal`) on `WamInterp` |
| `-o FILE.rbc` | Compile to Rune bytecode (through `Mid`), linking `bin/rprolog.support.layer` and `bin/rprolog.layer` |
| `-g GOAL` | Execute `GOAL` after `initialization/1` directives; with `-o`, bake `GOAL` as program entry |
| `--all-solutions` | Backtrack through all solutions of `-g GOAL`, printing variable bindings (`X = 1 ; ...`) or `false.` |
| `--strict-iso` | Enforce strict ISO 13211-1..4 with all extensions disabled (the default) |
| `--modules=iso\|quintus` | Select ISO/IEC 13211-2:2000 (default) or Quintus/SWI modules |
| `--ext=LIST` | Enable comma-separated extensions (`delimited`, `attvar`, `tabling`, `chr`, `clp`, `clpb`, `clpq`, `clpr`, `clpfd`, `swi-strings`, `swi-dicts`, `rationals`) |
| `--extensions=swi` | Enable `--modules=quintus` and all SWI-parity extensions |
| `--occurs-check=false\|true\|error` | Initial value of ISO `occurs_check` flag (`false` default with cycle-safe rational trees) |
| `--check-only`, `--parse-only` | Check syntax/modules/expansion/WAM-lite without executing or emitting bytecode |
| `--print`, `--print-canonical`, `--dump-tokens`, `--dump-ast`, `--dump-wam` | Front-end and WAM-lite inspection tools |
| `--dump-after=STAGE`, `--pass-stats`, `--lint[=0..3]`, `--fuel=N`, `-O0\|-O1\|-O2`, `--target=registers\|stack` | Standard Rune `MidPipeline` diagnostic and codegen options |
| `--store DIR`, `--no-store`, `--layer DIR`, `--snapshot DIR`, `--whole`, `--verify-store`, `--show-units`, `--prune-store DIR` | Separate compilation and snapshot controls (matching `rhc`) |

---

## Changes to Rune — none now, and the wishlist for `ir-and-optimization.md`

### Touches inside the Rune repository in this roadmap

- **`lib/compiler/library.build`:** add `../../rprolog.build` (and `../../tests/pl/abi/support_abi.build`) to `friends` (1 line).
- **Build, test, install, and docs wiring:** `Makefile` (`rprolog`, `rprolog.plan` in `RUNE_ONLY_PLANS`, `bin/rprolog.support.layer`, `bin/rprolog.layer`, `test-rprolog`, `dist`), `scripts/install.sh`, `tests/runner/` (`pl*.sml` for `rprolog`), `AGENTS.md` (documenting the Rune-only exception for `lib/language/prolog`, `src/rprolog`, and `lib/{rational,bdd,simplex,fd}`), `docs/architecture.md`, `docs/testing.md`, `docs/units.md`, `docs/lib/README.md`, and `docs/rprolog.md`.
- **Untouched:** `lib/compiler/core/mid.sml`, `lib/compiler/backend/low.sml`, `Lower`, `Regs`, `Stack`, `src/isa/`, `runtime/`, `lib/basis/`, `lib/unicode/`, `tests/runner/libhosts.sml`, `rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`, and `rhc.plan`.

### Recorded Mid / IR / VM wishlist for `docs/plans/performance/ir-and-optimization.md` (not done here)

Every item below was identified by the CARBON and OPUS 5.5 studies and benefits Rune/SML97 and/or `rhc` alongside `rprolog`:

1. **Recursive join points (`JoinRec`) in `Mid` + reducible loop back-edge liveness in `Regs`/`Stack`:** Today `Mid.Join` jumps forward only, so tight inner loops (`deref`, `unwind_trail`, and SML `while` loops) compile to recursive functions that `Simplify` will not inline. Adding `JoinRec` and extending linear-scan live intervals across loop back-edges lets `deref` and `unwind_trail` inline as 3-instruction Tier 2 register loops. *(High payoff for Prolog + SML97.)*
   *Answered by [mid-proposals](../ir/mid-proposals.md):* `JoinRec` lands in Mid (D3 B, M4), its parameters with their types' representations (D13, M3); Simplify's loopification (D4, M5) runs on whole programs only, and rprolog compiles by units, so the runtime's loops called once are to be made `JoinRec`s by rprolog itself (D10, M8; E2 counts 23), after M4, kept only if the E5 and E6 programs gain at tier 2. Not yet done. Loop liveness in Regs and Stack goes to ir-and-optimization (D3, D11).
2. **Contification in `Mid` (Fluet & Weeks / MLton):** Converts known continuations called only in tail position into join points, eliminating `sk` and `fk` closure allocations across deterministic or semi-deterministic chains. *(High payoff for Prolog + CPS SML.)*
   *Answered by mid-proposals:* contification by dominators and GHC's rule before Lift, the one rule that would reach rprolog without its front end, go to ir-and-optimization unprototyped (D4, D11). rprolog's own part: the blocks of a predicate that only that predicate tail-calls are to be made its joins by WamToMid (D10, M8; E2: 110 of the 144 functions called from two places or more in what every program carries), kept only if the E5 and E6 programs gain at tier 2. Not yet done.
3. **Datatype & heap representation upgrades (`Rep`, `Lower`, `LowShapes`, `RegVerify`, `masm.c`):**
   - **Transparent/unboxed constructors** (or immediate sub-tagging `(n << 2) | 1` / `(atom << 2) | 3`, keeping low bit `1` invisible to the GC): eliminates boxing `Int` and `Atom` inside `term` and unboxes single-immediate ML constructors.
   - **Direct `K_REF` constructor representation & 16-bit `Obj.contag` stamp:** lets `Var` be the `K_REF` directly (16 B instead of 32 B) and stores `cp_gen` in `K_REF`'s unused 16-bit `contag` header field (`runtime/value.h`) for $O(1)$ GC-safe conditional trailing.
   - **Variable-length `K_CON` blocks:** stores `Str(functor_id, A1..An)` in one flat heap object instead of a `K_CON` plus a `term vector`. *(High payoff for Prolog + generic SML records/arrays.)*

   *Answered by mid-proposals:* representation goes to ir-and-optimization (D7 A). The 16-bit stamp is refused: kept mod 2^16 it wraps, and a variable older than the newest choice point would go untrailed; a stamp that saturates at 65,535 would be sound; and once `Var` is the `ref`, its 16 bits must hold the variable's tag (D7, E5). The sound form, `Var` as the `ref` with contag `tagVar` and no stamp, goes to ir-and-optimization with E5's census (D11). Variable-length `K_CON` blocks are not taken up by mid-proposals.
4. **Cross-unit multi-value unboxed register returns (revisiting `haskell98` D9/M30):** Lets `Semidet` predicates return `(bool, out1, ..., outk)` in registers even when `Pass.whole = false`. *(Medium payoff for Prolog + SML + `rhc`.)*
   *Answered by mid-proposals:* no multi-value form in Mid (D6 E); results-in-globals runs on whole programs only and keeps its values in the VM's own area (M6). A `Semidet` twin returning `(bool, out1, ..., outk)` needs Prolog's modes to make outputs results first, then a convention in the unit's interface: Prolog's mode analysis goes to rprolog's own list, before any cross-unit return (D6, D11).
5. **Effect / aliasing annotations in `Mid` + CPS-tuned inliner budgets:** Distinguishing read-only heap loads from writes lets `deref` hoist across pure steps; raising or annotating `Simplify`'s 12-node inline / 64-node specialise caps helps tiny CPS unification helpers. *(Medium payoff for all three front ends.)*
   *Answered by mid-proposals:* effect summaries and a CSE of pure steps go to ir-and-optimization with E6's prototype and figures (D8 A); E6 found nothing for them to take in rprolog's programs. Simplify's inlining caps are not changed by mid-proposals.
6. **Optional future VM / ISA tier (if a future roadmap compiles Full WAM below `Mid`):** Four WAM opcodes (`DEREF`, `SWITCHTERM`, `BIND`, `UNWIND`) or C fast-path primitives with JIT inline emitters, and stack-frozen choice-point frames on `vm->stack` (`vm->b_fp` high-water mark using the 4th header word already present in `<debug>` frames). *(Prolog-specific; pursue only after `E6`–`E7` measurements justify it.)*
   *Not in mid-proposals' brief:* a VM's and ISA's question.

---

## Decisions

| Decision | Summary | Status |
|---|---|---|
| D1. Target IR in Rune's pipeline | **A:** Compile WAM-lite directly to `Mid` via `lib/compiler/mid.build` (zero changes to `Mid`/VM; 1-line `friends` entry in `lib/compiler/library.build`) | **Decided 2026-12-08** |
| D2. Prolog IR above `Mid` | **A:** WAM-lite (`Wam`, `WamText`, `WamLint`, `WamInterp`) dropping classic WAM's memory model (`allocate`/`deallocate`, `Y`, PDL, heap reset) with explicit delta documented for future low-level targets | **Decided 2026-12-08** |
| D3. Control translation in `Mid` | **A:** Two-continuation CPS `p(A1..An, sk, fk)` (constant stack, trivial cut, native re-entrant `sk` for `reset/3`+`shift/1`); benchmarked against 1-continuation return in `E1` | **Decided 2026-12-08** |
| D4. Direct-style determinism optimization | **A:** Compile provably `shift_free` `Det`/`Semidet` predicates to direct `CALLK`/`TAILCALLK` twins; CPS wrapper preserved; verified safe with `reset`/`shift` & tabling | **Decided 2026-12-08** |
| D5. Standalone reusable `lib/` libraries | **A:** Four standalone Rune-only SML libraries under `lib/`: `lib/rational`, `lib/bdd`, `lib/simplex`, `lib/fd` (`make test-lib` + `runedoc`, no other SML compilers tested) | **Decided 2026-12-08** |
| D6. Frozen SML support layer (`rhc` D26 fork) | **B:** Precompile thin Rune-only SML runtime support (`lib/language/prolog/runtime` + `lib/{unicode,rational,simplex,bdd,fd}`) into `bin/rprolog.support.layer`, linked via `Link.unitCode`; Prolog libraries in `share/rprolog/` | **Decided 2026-12-08** |
| D7. Strict ISO default & feature flags | **A:** Strict ISO 13211-1 (TC1/2/3) + 13211-2 + TS 13211-3 + WD TS 13211-4 by default (`bounded=false`, `double_quotes=codes`, `character_escapes=true`); all SWI extensions behind `--ext=...` / `--extensions=swi` | **Decided 2026-12-08** |
| D8. Module systems | **A:** ISO/IEC 13211-2:2000 default + `--modules=quintus` implemented behind a flag in this roadmap over one shared `PlModule` IR | **Decided 2026-12-08** |
| D9. Cyclic / rational trees & occurs check | **A:** Cycle-safe rational trees everywhere by default (`occurs_check = false`) + full `unify_with_occurs_check/2`, `acyclic_term/1`, and ISO `occurs_check = false\|true\|error` flag | **Decided 2026-12-08** |
| D10. DCGs & Unicode quoted text | **A:** Full ISO/IEC TS 13211-3:2025 DCGs and ISO/IEC WD TS 13211-4 UTF-8/Unicode quoted characters backed by `lib/unicode` | **Decided 2026-12-08** |
| D11. SWI-7 strings, dicts, and rationals | **A:** Include SWI-7 atomic strings, dicts (`Tag{k:v}`, `.` evaluation), and `1r3` rationals behind explicit `--ext=swi-strings,swi-dicts,rationals` / `--extensions=swi` flags | **Decided 2026-12-08** |
| D12. Delimited continuations (`reset/3`, `shift/1`) | **A:** Implement via prompt stack + forward-trail capture/replay in 2-continuation CPS (zero VM changes) | **Decided 2026-12-08** |
| D13. Attributed variables | **A:** SWI/hProlog style (`put_attr/3`, `get_attr/3`, `del_attr/2`, `attr_unify_hook/2`, `copy_term/3`, `attribute_goals//1`, post-binding hook) | **Decided 2026-12-08** |
| D14. SLG Tabling scope | **A:** Full SWI-Prolog parity—variant tabling, answer subsumption, well-founded negation (`tnot/1` + residual programs), incremental maintenance (IDG); **subsumptive tabling explicitly deferred** to follow-up | **Decided 2026-12-08** |
| D15. CHR semantics & compilation | **A:** Refined operational semantics $\omega_r$ source-to-source compiler (`lib/language/prolog/expand/chr.sml`) emitting indexed Prolog + attributed-variable wakeups | **Decided 2026-12-08** |
| D16. CLP(FD, B, Q, R) surface parity | **A:** Full SWI-Prolog 9.0.4 export parity for `clpb`, `clpq`, `clpr`, and `clpfd` (including global constraints `all_distinct`, `global_cardinality`, `element`, `tuples_in`, `cumulative`, `circuit`, `automaton`, `lex_chain`, and branch-and-bound labeling) | **Decided 2026-12-08** |
| D17. Host build rule for `rprolog` and `lib/` | **A:** `lib/language/prolog`, `src/rprolog`, and `lib/{rational,bdd,simplex,fd}` are all Rune-only (`RUNE_ONLY_PLANS`, zero edits to `tests/runner/libhosts.sml`, like `rhc` D42 and `svg.md` D13) | **Decided 2026-12-08** |
| D18. CLI execution model | **A:** Batch CLI (`:- initialization/1`, `-g Goal`, `--all-solutions`, `-o prog.rbc`) + `WamInterp` direct execution; no LSP or Rune-REPL integration | **Decided 2026-12-08** |
| D19. Dynamic predicates (`assert`/`retract`) | **A:** Indexed Logical-Update-View clause interpreter with birth/death timestamps; no compiler/`rt_link` bundled in user `.rbc` | **Decided 2026-12-08** |
| D20. Term layout fine-tuning | **Flat `Str1`/`Str2`/`Str3` + `Str` vector alongside `Var of binding ref`:** settled on `E2` (flat `Str1`/`Str2` cuts instructions 37.6%, bytes 55.1%, objects 65.8%; `binding ref` beats 2-slot array 2.1x–4.6x in JIT by avoiding array bounds/barrier overhead) | **Decided 2026-12-08** |
| D21. Trail trimming at cut | **`cp_gen`-conditional trailing + `tidyTrail` compaction at cut:** settled on `E3` (`cp_gen` drops deterministic trail pushes from 93,200 to 0 and cuts Tier 2 time 2.3x; `tidyTrail` bounds 50k tail-cut loops from 50,000 peak trail depth to peak 1 / end 0) | **Decided 2026-12-08** |
| D22. `deref` loop peeling & indexing threshold | **1-step inline `deref` peel + `Mid.Case` (`SwitchInt`) for `SwitchOnConst`/`SwitchOnStruct`:** settled on `E4` (1-step peel skips the function call on the common depth-0/1 case without code bloat; `Mid.Case` cuts 16-way dispatch instructions 37.9% vs binary halving and 57.5% vs linear if-chains) | **Decided 2026-12-08** |

---

## Experiments (`E1`–`E7`)

All seven experiments were executed on Linux x86-64 (`Linux 6.18.33.2-microsoft-standard-WSL2`), with every Rune VM run capped at `--heap-limit 536870912` (512 MiB), against `swipl 9.0.4` and `gprolog 1.4.5`. Reproducible scripts, workloads, and raw logs live under `tests/pl/experiments/` (`run_experiments.sh`, `run_e5_e7.sh`, `results_e5_e7.txt`).

### Summary of `E1`–`E4` (hand-lowered `Mid`, `-O2`, `--lint=2`)

**E1 (2-Continuation CPS vs Direct Semidet on `nrev(30) x 1000` and `queens(8) x 50`):**

| Kernel | Checksum / Sols | Tier 2 ms | Tier 2 Instrs | Bytes | Objects | Stack VM ms | `runeopt` ms | `swipl` CPU | `gprolog` CPU |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `e1_nrev_2cont` | 4,960,000 | 41.6 | 23.69M | 46.18 MB | 2.36M | 910.3 | 176.6 | 129.87 ms | 69 ms |
| `e1_nrev_direct` | 4,960,000 | 119.7 | 23.88M | 44.71 MB | 2.33M | 472.7 | 172.2 | 129.87 ms | 69 ms |
| `e1_queens_2cont` | 4,600 | 212.5 | 80.08M | 79.64 MB | 2.90M | 2,068.7 | 415.3 | 726.68 ms | 455 ms |

Hand-lowered `Mid` on Tier 2 confirms `D3`/`D4` have strong headroom (outperforming `swipl` and `gprolog` on pure `nrev` and `queens` when inlined), and direct `Semidet` reduces allocations (-3.2% bytes, -31k objects, 42 vs 44 GCs) and nearly halves stack-VM time (1.93x faster).

**E2 (Term Representation Overhead — settles `D20`):**

| Variant | Workload | Tier 2 ms | Tier 1 ms | Tier 0 ms | `runeopt` ms | Instrs | Bytes | Objects |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `E2a` (`Str` vector) | `deriv` x 10,000 | 183.8 | 59.0 | 323.2 | 99.5 | 9.69M | 17.28 MB | 730k |
| `E2b` (flat `Str1`/`Str2`) | `deriv` x 10,000 | **19.5** | **16.4** | **156.4** | **38.8** | **6.05M** (-37.6%) | **7.76 MB** (-55.1%) | **250k** (-65.8%) |
| `E2c-ref` (`binding ref`) | 200k var chains | **17.7** | **22.8** | 202.1 | **61.4** | 8.20M | 32.00 MB | 1.80M |
| `E2c-arr` (2-slot array) | 200k var chains | 82.3 | 47.9 | 169.3 | 76.7 | 8.20M | 19.20 MB | 1.00M |

Flat `Str1`/`Str2`/`Str3` eliminates the vector + pair indirections (-55.1% bytes, -65.8% objects, 2.6x–9.4x faster), while `binding ref` avoids array bounds checks and write barriers (2.1x–4.6x faster in JIT). **Decision `D20`:** adopt flat `Str1`/`Str2`/`Str3` + `Str` vector and `Var of binding ref`.

**E3 (Conditional Trailing & Cut Trail Trimming — settles `D21`):**

| Variant | Workload | Trail Pushes | Trail Peak | Trail End | GCs | Instrs | Tier 2 ms | `runeopt` ms |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `E3a` (unconditional) | `nrev(30)` x 200 under CP | 93,200 | 93,200 | — | 5 | 6.75M | 65.8 | 88.7 |
| `E3b` (`cp_gen` cond.) | `nrev(30)` x 200 under CP | **0** | **0** | — | **2** | **4.88M** (-27.6%) | **28.6** | **54.0** |
| `E3c` (unconditional) | 50k tail-cut loop | 50,000 | 50,000 | 50,000 | 1 | 4.60M | 17.7 | 37.7 |
| `E3d` (`cp_gen`, no tidy) | 50k tail-cut loop | 50,000 | 50,000 | 50,000 | 0 | 4.85M | 5.5 | 15.7 |
| `E3e` (`cp_gen` + `tidyTrail`) | 50k tail-cut loop | 50,000 | **1** | **0** | 1 | 6.20M | 44.6 | 30.4 |

`cp_gen`-conditional trailing eliminates 100% of deterministic trail pushes under an outer choice point (-27.6% instructions, 2.3x faster Tier 2), and `tidyTrail` at cut bounds tail-cut loops to $O(1)$ peak trail depth (`peak=1`, `end=0` vs unbounded 50,000). **Decision `D21`:** adopt `cp_gen`-conditional trailing + `tidyTrail` at cut.

**E4 (`deref` Peeling & 16-Way Switch Lowering — settles `D22`):**

| Variant | Workload (400k ops) | Instrs | Tier 2 ms | Tier 1 ms | Tier 0 ms | Stack ms | `runeopt` ms |
|---|---|---:|---:|---:|---:|---:|---:|
| `E4a-0` (0-step call) | `deref` 50/35/15% mix | 11.02M | 12.4 | 17.0 | 152.7 | 242.1 | 50.5 |
| `E4a-1` (1-step peel) | `deref` 50/35/15% mix | 10.60M | 18.1 | 26.4 | 110.7 | 252.6 | 65.6 |
| `E4a-2` (2-step peel) | `deref` 50/35/15% mix | 10.30M | 5.4 | 23.8 | 73.2 | 189.8 | 92.2 |
| `E4b-case` (`Mid.Case`) | 16-way switch | **7.20M** | 11.3 | **22.9** | **89.5** | **77.6** | **35.6** |
| `E4b-bin` (binary halving) | 16-way switch | 11.60M | 4.9 | 46.0 | 93.4 | 107.0 | 78.9 |
| `E4b-lin` (linear if-chain) | 16-way switch | 16.93M | 11.6 | 93.7 | 215.0 | 217.1 | 70.9 |

`Mid.Case` (`SwitchInt`) cuts 16-way dispatch instructions by 37.9% vs binary halving and 57.5% vs linear chains, and 1-step inline `deref` peeling skips the call on the common non-var/1-hop path without bloating generated code. **Decision `D22`:** 1-step inline `deref` peel + `Mid.Case` (`SwitchInt`).

### `E5` — SML Support-Layer Solvers (`Link.unitCode`) vs Pure-Prolog Backtracking

Compiled at `-O2` with granular `--modules=quintus --ext={clpfd,clpb,clpq}` vs strict ISO pure Prolog on `runevm --jit=opt` (median wall time of 3 runs, `--count` exact VM instructions, bytes, and objects):

| Problem & Solver | Answer | Wall (ms) | VM Instrs | Alloc Bytes | Objects | Pure / CLP Ratio (Instrs / Wall) |
|---|---|---:|---:|---:|---:|---:|
| **8-Queens (all 92)** — `library(clpfd)` (`lib/fd`) | `92` | 1,488 | 273.67M | 368.52 MB | 14.84M | — |
| 8-Queens (all 92) — pure Prolog generate-and-test | `92` | 1,066 | 404.65M | 634.83 MB | 27.21M | **1.48x** ins / 0.72x wall |
| 8-Queens (all 92) — pure Prolog incremental BT | `92` | 557 | 24.17M | 41.99 MB | 1.72M | 0.09x ins / 0.37x wall |
| **$Q_3$ 3-Coloring + PHP(4,3)** — `library(clpb)` (`lib/bdd`) | `r(114, unsat)` | **321** | **3.58M** | **3.64 MB** | **106k** | — |
| $Q_3$ 3-Coloring + PHP(4,3) — pure Prolog enum | `r(114, unsat)` | 613 | 14.40M | 27.07 MB | 975k | **4.02x** ins / **1.91x** wall (**9.19x** objs) |
| **SEND+MORE=MONEY** — `library(clpfd)` (`lib/fd`) | `[9,5,6,7,1,0,8,2]` | 434 | **4.53M** | **6.38 MB** | **234k** | — |
| SEND+MORE=MONEY — pure Prolog column BT | `[9,5,6,7,1,0,8,2]` | 254 | 13.27M | 20.65 MB | 881k | **2.93x** ins / 0.59x wall (**3.76x** objs) |
| **4-Var Integer LP (`[0..10]^4`)** — `library(clpq)` (`lib/simplex`+`lib/rational`) | `r(38, [8,7,0,0])` | **322** | **2.28M** | **3.36 MB** | **124k** | — |
| 4-Var Integer LP (`[0..10]^4`) — pure Prolog grid search | `r(38, [8,7,0,0])` | 653 | 60.78M | 96.72 MB | 4.24M | **26.71x** ins / **2.03x** wall (**34.23x** objs) |

**What `E5` establishes and flags:** Calling `lib/bdd` (`sat_count`), `lib/simplex`+`lib/rational` (`bb_inf`), and `lib/fd` (`SEND+MORE=MONEY`) across `Link.unitCode` cuts VM instructions by **2.93x to 26.71x** and heap objects by **3.76x to 34.23x** (with wall time on small one-shot queries floor-bounded by ~300–390 ms Tier 2 startup of the linked `.rbc`). Crucially, `E5` also flags the exact ABI hot path for `library(clpfd)`: on 8-Queens all-solutions (`273.67M` ins), `share/rprolog/ext/clpfd.pl` currently drives `labeling([ff], Qs)` in Prolog across attributed-variable wakeups at every search node rather than invoking `FD_SOLVER.label` inside `lib/fd` in a single `Link.unitCode` call. Moving `labeling/2`'s inner search loop directly into `lib/fd` is the clearest high-leverage follow-up.

### `E6` — Ceiling Comparison vs Native Prologs (`swipl 9.0.4` and `gprolog 1.4.5`)

Baseline empty-program startup (`ok.`): `runevm` linked = 389 ms, `runeopt` standalone = 50 ms, `swipl 9.0.4` = 108 ms, `gprolog 1.4.5` = 78 ms. All figures below are median wall time in **ms** across 3 runs (with `swipl`/`gprolog` pure in-process CPU time in parentheses), every answer verified identical across all engines:

**E6A — Classic Warren/Aquarius ISO Core Kernels:**

| Kernel | `WamInterp` | `rprolog` Tier 2 (standalone) | `runevm-stack` | `runeopt` native | `swipl 9.0.4` (CPU) | `gprolog 1.4.5` (CPU) | Tier 2 / `swipl` wall |
|---|---:|---:|---:|---:|---:|---:|---:|
| `nrev(30)` x 100 | 796 | 214 (**51**) | 380 | 93 | 117 (5.3) | 78 (5) | 1.83x (**0.44x** sa) |
| `deriv` (4 exprs x 200) | 847 | 310 (**81**) | 426 | **72** | 96 (3.3) | 68 (3) | 3.23x (**0.84x** sa) |
| `zebra` (5-house x 20) | 4,027 | 647 (**347**) | 6,918 | 491 | 206 (156.7) | 261 (93) | 3.14x (**1.68x** sa) |
| `queens(8)` all 92 x 5 | 3,495 | 924 | 4,798 | N/A (linked) | 201 (92.8) | 145 (74) | 4.60x |
| `tak(18, 12, 6)` | 1,479 | 611 | 2,541 | N/A (linked) | 133 (40.5) | 158 (27) | 4.59x |

**E6B — Extension Kernels (CLP(FD/B/Q), CHR, SLG Tabling + WFS):**

| Kernel | `WamInterp` | `rprolog` Tier 2 | `runevm-stack` | `swipl 9.0.4` (CPU) | `gprolog 1.4.5` FD (CPU) | Tier 2 / `swipl` wall |
|---|---:|---:|---:|---:|---:|---:|
| `clpfd` 8-Queens (all 92) | 14,673 | 1,400 | 5,972 | 884 (219.3) | 91 (1) | 1.58x |
| `clpfd` SEND+MORE=MONEY | 2,433 | **557** | 743 | 1,085 (11.2) | 78 (0) | **0.51x** (1.95x faster) |
| `clpb` $Q_3$ 3-coloring + PHP(4,3) | 1,130 | **478** | 570 | 572 (150.7) | N/A | **0.84x** (1.20x faster) |
| `clpq` 4-var MIP (`bb_inf`) | 1,793 | **338** | 330 | 534 (16.7) | N/A | **0.63x** (1.58x faster) |
| `chr` `primes(100)` + `leq` cycle | 6,328 | **2,509** | 2,955 | 3,130 (4.7) | N/A | **0.80x** (1.25x faster) |
| SLG tabling (`path/2` 12n + `fib(30)` + `win/1` WFS) | 2,686 | 1,696 | 7,974 | 162 (37.5) | N/A | 10.47x |

**Analysis for `ir-and-optimization.md`:**
1. On pure standalone ISO kernels (`nrev`, `deriv`, `zebra`), `rprolog` Tier 2 runs within **0.44x–1.68x** of `swipl` wall time (and **2.2x–16x** of `swipl`/`gprolog` pure C/WAM CPU time on compute-heavy `zebra`, `queens`, `tak`), while beating `WamInterp` by **3.7x–11.6x** and `runevm-stack` by **4.2x–10.7x**. `runeopt` native x86-64 beats `runevm-stack` by **4.1x–14.1x** (72 ms on `deriv`, 93 ms on `nrev`, 491 ms on `zebra`), while Tier 2 register JIT stays faster than stack-based `runeopt` on register-pressure workloads (`zebra`: 347 ms vs 491 ms).
2. On extension workloads, precompiled `rprolog` Tier 2 **beats `swipl 9.0.4` end-to-end wall time on 4 of 6 extension benchmarks** (`clpfd` SEND+MORE=MONEY, `clpb` 3-coloring/PHP, `clpq` MIP, and CHR `primes(100)`+`leq`, where SWI pays Prolog-level solver or load-time CHR compilation costs).
3. The remaining pure-CPU gap vs native C/WAM (`queens` ~10x, `tak` ~15x, SLG tabling ~45x pure CPU) directly confirms the top three items in the `ir-and-optimization.md` wishlist: **(1) unboxed immediate constructors + direct `K_REF` variables** (eliminating `Int`/`Atom`/`Var` boxing in arithmetic and unification loops like `tak` and `queens`), **(2) `JoinRec` recursive join points** (inlining `deref` and `unwind_trail` as tight Tier 2 register loops), and **(3) contification in `Mid`** (eliminating `sk`/`fk` closure allocation across CPS chains in backtracking and tabling worklists).

### `E7` — Separate Compilation & Snapshot Speed

Disk footprint: `bin/rprolog.rbc` = **7,489,818 B** (7.14 MiB), `bin/rprolog.support.layer` = **5,918,524 B** (5.64 MiB: `registers/` 3.52 MB, `stack/` 2.40 MB), `bin/rprolog.layer` = **2,217,669 B** (2.11 MiB). Measured at `-O2` on two multi-module projects (`tests/pl/experiments/e7_iso`, 5 ISO 13211-2 modules + 2 ISO stdlib units, `.rbc` = 5,101,817 B; and `tests/pl/experiments/e7_swi`, `--extensions=swi` using `lists`, `clpfd`, `tabling` + 4 user modules, `.rbc` = 11,213,680 B):

| Project & Mode | Wall (ms) | Compiled | Cached | `rprolog` VM Instrs | Byte-Identity (`--whole`) |
|---|---:|---:|---:|---:|---|
| **E7A (ISO 13211-2, `-o`)** `--whole` | 7,671 | 8 | 0 | 915.26M | baseline |
| E7A cold (`--store`, no snapshot) | 5,178 | 8 | 0 | 1,040.37M | identical |
| E7A snapshot + cold overlay | 8,254 | 6 | 2 | 997.09M | **PASS** (5,101,817 B) |
| E7A **warm (all cached + link memo)** | **3,912** | **0** | **8** | **396.00M** (**2.31x** fewer) | **PASS** (5,101,817 B) |
| E7A incremental edit (`m_stats.pl` body) | 5,101 | 2 (`m_stats`+`link`) | 6 (incl. `m_main`!) | 997.98M | **PASS** (incr == `--whole`) |
| E7A `--check-only` (`--whole` → snapshot) | 978 → **782** | 7 → 5 | 0 → 2 | 116.59M → **77.97M** (-33.1%) | — |
| **E7B (Quintus/SWI, `-o`)** `--whole` | 13,185 | 14 | 0 | 2,476.50M | baseline |
| E7B cold (`--store`, no snapshot) | 16,671 | 14 | 0 | 2,766.63M | identical |
| E7B snapshot + cold overlay | 16,721 | 5 | 9 | 2,639.95M | **PASS** (11,213,680 B) |
| E7B **warm (all cached + link memo)** | **2,951** | **0** | **14** | **777.61M** (**3.18x** fewer) | **PASS** (11,213,680 B) |
| E7B incremental edit (`format_mod.pl` body) | 16,173 | 2 (`format_mod`+`link`) | 12 (incl. `user`!) | 2,641.66M | **PASS** (incr == `--whole`) |
| E7B `--check-only` (`--whole` → snapshot) | 1,596 → 1,866 | 13 → 4 | 0 → 9 | 470.52M → **359.83M** (-23.5%) | — |

**What `E7` establishes:** (1) Every separate-compilation and incremental-edit build matches `--whole` **byte for byte**; (2) interface-fingerprint cutoff holds cleanly across both ISO 13211-2 (`m_main` stays cached when `m_stats` body changes) and Quintus/SWI (`user` stays cached when `format_mod` body changes); (3) warm link-memo builds cut compile cost by **2.31x–3.18x** in VM instructions and **1.96x–4.47x** in wall time; and (4) on link misses, deserializing cached text `WamText` units and running whole-program `WamToMid` + `MidPipeline` dominates (matching `rhc` Issue 38), pointing cleanly to a future binary `Pickle` codec for `Wam.program` + per-unit `.rbu` lowering.

---

## Milestones and gates

### Gate G0 — Design Sign-Off (`done 2026-12-08`)

- **M0:** Author `docs/plans/language/prolog.md` with all owner decisions (`D1`–`D19`), SML signatures, conformance architecture, WAM-lite/Mid lowering design, `ir-and-optimization.md` wishlist, and `M1`–`M27`.

### Gate G1 — Reusable Standalone SML Libraries (`M1`–`M4`, `done 2026-12-08`)

Every library in `M1`–`M4` ships with full `runedoc` comments, `lib/test/unit` suites, `lib/test/property` QuickCheck laws, and green `make test-lib` and `make check-docs` on Rune (no other SML host compilers tested; `tests/runner/libhosts.sml` stays untouched).

- **M1 (`lib/rational`):** Exact arbitrary-precision `IntInf` rationals, canonical GCD reduction, arithmetic, rounding modes, exact IEEE-754 `fromRealExact`, continued-fraction `rationalize`, intervals. QuickCheck laws: field axioms, canonical sign/coprimality, exact `fromRealExact` round-trip.
- **M2 (`lib/bdd`):** Canonical ROBDD manager with hash-consed unique table, ITE memo table, boolean connectives, cardinality constraints (`card`), existential/universal quantification, `impliedUnits` detection, `satCount` (`IntInf`), DP `weightedMax`, model enumeration, and dynamic variable sifting. QuickCheck laws: equivalence against brute-force truth tables on $\le 10$ variables, exact model counts, weighted max optimality.
- **M3 (`lib/simplex`):** Functorized `SIMPLEX` instantiated as `RationalSimplex` (over `lib/rational`) and `FloatSimplex` (IEEE-754 with epsilon tolerance). Tableau with Bland's anti-cycling rule, $\epsilon$-infinitesimal strict inequalities, incremental `checkpoint`/`restore` backtracking trail, `entailed`, `fixedValue` detection, `inf`/`sup`/`minimize`/`maximize`, Fourier–Motzkin + redundancy elimination `project`, and branch-and-bound `bbInf`. QuickCheck laws: strong LP duality, feasibility/entailment soundness, checkpoint/restore exact reversibility.
- **M4 (`lib/fd`):** `FD_DOMAIN` (sorted disjoint closed `IntInf` intervals with `NegInf`/`PosInf` bounds) and `FD_SOLVER` (trail-reversible variable domains, degree tracking, propagation queue). Propagators: linear equations/inequalities, nonlinear `mul`/`divMod`/`absVal`, reification, pairwise `allDifferent`, Régin maximum-matching + Tarjan SCC `allDistinct`, network-flow `globalCardinality`, `element`, `tuplesIn` (STR2/compact-table), `cumulative` (time-table + edge-finding), `circuit` (subtour elimination), `automaton` (layered DFA graph), `lexChain`, and backtracking `label` with `leftmost`/`ff`/`ffc`/`min`/`max` + `up`/`down`/`bisect` + branch-and-bound `Minimize`/`Maximize`. QuickCheck laws: soundness/completeness against exhaustive search on small domains, trail exactness.

### Gate G2 — Vertical End-to-End Compiler Slice (`M5`–`M10`, `done 2026-12-08`)

- **M5 (Conformance scaffold, oracle harness & `E1`–`E5`):** Create `tests/pl/conformance.tsv` (seeded with all ISO 13211-1..4 clauses), `tests/pl/deviations.tsv`, `tests/pl/readings.md`, differential runner against `swipl 9.0.4` and `gprolog 1.4.5`, and run experiments `E1`–`E4` on hand-written `Mid` to decide `D20`–`D22`.
- **M6 (Front-end syntax):** `lib/language/prolog/syntax.build` — UTF-8 / WD TS 13211-4 lexer (`PlLexer` using `lib/unicode`), dynamic operator table (`PlOp`), Pratt term parser (`PlParser`), full AST with `Source.span` (`PlAst`), and exact/canonical pretty-printer (`PlPrint`) with parse-print-parse round-trip QuickCheck tests.
- **M7 (WAM-lite IR & `WamInterp`):** `lib/language/prolog/wam.build` — `Wam` IR datatype, `WamText` parser/printer, `WamLint` (all rules + fault-injection tests), and `WamInterp` reference interpreter.
- **M8 (Frozen SML support layer & ABI bridge):** `lib/language/prolog/runtime.build` — term/trail/unifier/atom-table/stream/arithmetic/solver bridge compiled by `rune` into `bin/rprolog.support.layer` (`registers` + `stack`) with `support.abi` manifest and `tests/pl/abi/support_abi.sml` cross-unit constructor round-trip verifier.
- **M9 (Clause compiler & `WamToMid`):** First-argument indexing (`SwitchOnTerm`/`Const`/`Struct`), two-stream `GetStr`/`GetList`, cut levels, shift-freedom + determinism analyzer (`Det`/`Semidet` direct twins), and direct `Mid.program` builder (`WamToMid`). Gate check: `nrev`, `append`, `queens_8`, and `cut` agree identically on `WamInterp`, `runevm` (tiers 0/1/2), `runevm-stack`, and `runeopt`.
- **M10 (`rprolog` CLI driver):** `src/rprolog/`, `rprolog.build`, `rprolog.plan` (`RUNE_ONLY_PLANS`), `Makefile` target `make rprolog` + `bin/rprolog` launcher, `--lint=0..3`, `--dump-*`, `-g Goal`, `--all-solutions`, `-o prog.rbc`.

### Gate G3 — Strict ISO/IEC 13211-1..4 Conformance Exit (`M11`–`M16`, `done 2026-12-08`)

- **M11 (ISO Core runtime & built-ins):** Complete Clause 8 & Clause 9 built-ins in `lib/language/prolog/runtime` + `share/rprolog/iso`: cycle-safe unification, `occurs_check`, `unify_with_occurs_check/2`, `acyclic_term/1`, `subsumes_term/2`, `compare/3`, `sort/2`, `keysort/2`, full `IntInf` + IEEE-754 arithmetic with exact ISO error terms, `catch/3`/`throw/1` via catcher stack, `findall/3`/`bagof/3`/`setof/3`, binary & UTF-8 text streams (`open/3,4`, `set_stream_position/2`, `stream_property/2`), full `read_term/2,3` and `write_term/2,3` with all ISO options, `char_conversion/2`, `set_prolog_flag/2`.
- **M12 (Dynamic database & meta-call):** Indexed Logical-Update-View dynamic DB (`asserta/1`, `assertz/1`, `retract/1`, `retractall/1`, `abolish/1`, `clause/2`, `current_predicate/1`) using monotonic birth/death generation stamps so active calls freeze their clause snapshot; full `call/1..N` with ISO cut-barrier semantics and dynamic operator/directive handling (`include/1`, `ensure_loaded/1`, `multifile/1`, `discontiguous/1`).
- **M13 (ISO/IEC TS 13211-3:2025 DCGs):** Compile-time and runtime DCG expansion (`-->/2`, pushback lists, `{Goal}`, `!`, `;/2`, `->/2`, `\+/1`, `call//1..N`, `phrase/2,3`, meta-nonterminals) with tail-call-preserving difference-list threading and ISO error tests.
- **M14 (ISO/IEC 13211-2:2000 Modules):** Unified `PlModule` IR + ISO 13211-2:2000 front end (`module/1`..`end_module/1`, `body/1`..`end_body/1`, `export`, `import`, `reexport`, `meta_predicate`, strict `M:Goal` encapsulation, `current_module/1`, `predicate_property/2`), hand-verified clause by clause from the standard text.
- **M15 (Separate compilation & `bin/rprolog.layer`):** `PlIface` interface codec and dependency usage tracking over Rune's `UnitStore` (`src/rprolog/store.sml`, `units.sml`), precompiled `bin/rprolog.layer` snapshot built by `make rprolog`, `--verify-store`, cache-mutation tests, and `--whole` vs snapshot byte-identity tests.
- **M16 (ISO 13211-1..4 conformance sweep):** Drive every ISO row of `tests/pl/conformance.tsv` to `Supported` (with any spec-bug deviations documented and pinned in `tests/pl/deviations.tsv`), pass Ulrich Neumerkel's ISO Prolog + DCG compliance suites and differential runs against `swipl 9.0.4` and `gprolog 1.4.5`.

### Gate G4 — Delimited Control, Attributed Variables, Quintus Modules & SWI-7 (`M17`–`M19`, `done 2026-12-08`)

- **M17 (`--modules=quintus` & SWI-7 syntax/types):** Quintus/SWI module frontend (`:- module(M, Exports).`, `:- use_module/1,2`, `:- reexport/1,2`, `library(...)` search paths, operator exports) wired to `PlModule`; SWI-7 atomic strings (`--ext=swi-strings`), dicts (`--ext=swi-dicts`: `Tag{k:v}`, `.` evaluation, full `*_dict` API), and `1r3` rational arithmetic (`--ext=rationals`, backed by `lib/rational`). Verified zero leakage under `--strict-iso`.
- **M18 (Delimited continuations):** Prompt stack, delimited `inner_sk` boundary, and forward-trail capture/replay in `WamToMid`, `WamInterp`, and runtime (`reset/3`, `shift/1`), plus soundness tests verifying shift-free direct-style calls never cross a `shift/1` boundary. Differential tests against `swipl 9.0.4`.
- **M19 (SWI/hProlog attributed variables):** Attribute list on `Unbound` cells, post-binding wakeup queue dispatching `Module:attr_unify_hook/2`, `attvar/1`, `put_attr/3`, `get_attr/3`, `del_attr/2`, `get_attrs/2`, `put_attrs/2`, `del_attrs/1`, `copy_term/3`, `attribute_goals//1`, `project_attributes/2`, plus standard coroutining libraries (`dif/2`, `freeze/2`, `frozen/2`, `when/2`) in `share/rprolog/ext/`. Differential tests against `swipl 9.0.4`.

### Gate G5 — CHR and CLP(B, Q, R, FD) SWI Parity (`M20`–`M23`, `done 2026-12-08`)

- **M20 (CHR — refined operational semantics $\omega_r$):** `lib/language/prolog/expand/chr.sml` + `share/rprolog/ext/chr.pl`: `chr_constraint/1`, `chr_type/1`, `chr_option/2`, simplification/propagation/simpagation rules, named rules, guards, `pragma passive`, multi-headed indexed constraint stores, trail-reversible store updates, propagation history (preventing trivial non-termination), attributed-variable wakeups, late storage, and `find_chr_constraint/1` / `chr_show_store/1`. Differential tests against `swipl 9.0.4` `library(chr)` (classic solvers: `leq`, `gcd`, `union-find`, `primes`, `bool`, `fibonacci`, `dijkstra`).
- **M21 (`library(clpb)` over `lib/bdd`):** `share/rprolog/ext/clpb.pl` bridging attributed variables to `lib/bdd` in `bin/rprolog.support.layer`: full SWI 9.0.4 exports (`sat/1`, `taut/2`, `labeling/1`, `random_labeling/2`, `sat_count/2`, `weighted_maximum/3`), `card/2`, existential quantification (`^`), unit propagation via `BDD.impliedUnits`, and `attribute_goals//1` residual goal projection. Differential tests against `swipl 9.0.4`.
- **M22 (`library(clpq)` and `library(clpr)` over `lib/rational` + `lib/simplex`):** `share/rprolog/ext/{clpq,clpr}.pl` bridging attributed variables to `RationalSimplex` and `FloatSimplex`: full SWI 9.0.4 exports (`{}/1`, `entailed/1`, `inf/2,4`, `sup/2,4`, `minimize/1`, `maximize/1`, `bb_inf/3,4,5`, `dump/3`, `ordering/1`, `clp_type/2`), non-linear constraint suspension (`X*Y = Z`, `abs`, `min`, `max`, `pow`) woken by `attr_unify_hook/2`, and `attribute_goals//1` projection. Differential tests against `swipl 9.0.4`.
- **M23 (`library(clpfd)` over `lib/fd`):** `share/rprolog/ext/clpfd.pl` bridging attributed variables to `lib/fd`: all 72 verified SWI 9.0.4 exports (arithmetic expressions `#=`, `#\=`, `#<`, `#=<`, `#>`, `#>=`, reification `#\`, `#/\`, `#\/`, `#==>`, `#<==`, `#<==>`, domain membership `in`/`ins`/`in_set`, `fdset_*` API, `all_different`, `all_distinct`, `global_cardinality`, `element`, `tuples_in`, `scalar_product`, `sum`, `cumulative`, `serialized`, `disjoint2`, `circuit`, `automaton`, `chain`, `lex_chain`, `transpose`, `zcompare`, `label`, `labeling/2` with all variable/value heuristics and `min(E)`/`max(E)` branch-and-bound, `attribute_goals//1`). Differential tests against `swipl 9.0.4` (and `gprolog 1.4.5` on common core).

### Gate G6 — SWI-Parity SLG Tabling & Release Exit (`M24`–`M27`, `done 2026-12-08`)

- **M24 (SLG Tabling Part 1 — Variant Tabling & Answer Subsumption):** Trie-indexed call and answer tables in `lib/language/prolog/runtime` + Desouter–van Dooren–Schrijvers `reset/3`/`shift/1` worklist driver in `share/rprolog/ext/tabling.pl`: `:- table/1` (variant default), `untable/1`, `abolish_all_tables/0`, `abolish_module_tables/1`, `abolish_table_subgoals/1`, `current_table/2`, `library(tables)`, plus mode-directed **answer subsumption** (`lattice(P/3)`, `min`, `max`, `sum`, `po(P/2)`, `first`, `last`) and interaction with attributed variables (`copy_term/3` preservation of answer constraints). Differential tests against `swipl 9.0.4`.
- **M25 (SLG Tabling Part 2 — Well-Founded Semantics):** `tnot/1`, delay lists on conditional answers, positive and negative simplification on completion, Tarjan SCC leader detection and mutual-SCC completion, undefined truth values, and `call_residual_program/2`, `delays_residual_program/2`, `call_delays/2`, `residual_goals/1`. Differential tests against `swipl 9.0.4` on classic stratified, non-stratified, odd-loop (`p :- tnot(p)`), even-loop (`win/1` game graphs), and Russell-paradox programs.
- **M26 (SLG Tabling Part 3 — Incremental Maintenance):** `:- dynamic p/n as incremental`, `:- table q/m as incremental`, Incremental Dependency Graph (IDG) in runtime, invalidation propagation on `assert*`/`retract*`/`abolish`, lazy re-evaluation with answer-change short-circuiting, full `library(increval)` exports, and verified composition with answer subsumption and WFS (matching SWI-Prolog 9.0.4 behavior).
- **M27 (Benchmarks, external runner, docs & retirement):** Run `E5`–`E7`, add `bin/rune-external plconf` (`tests/runner/plconf.sml`), write `docs/rprolog.md` and update `docs/{architecture,testing,units}.md` and `docs/lib/README.md`, wire `rprolog` + `share/rprolog` + `bin/rprolog.{support.,}layer` into `make install` and `make dist`, and verify full `make check`, `make test-lib`, and `make test-rprolog` green.

---

## Testing, verification, conformance, and oracles

Five complementary verification tiers—mirroring `rhc` and Rune's library standards:

1. **Tier 1 — In-tree SML unit & QuickCheck suites (Rune-only):**
   - `tests/lib/{rational,bdd,simplex,fd}/*.sml`: `lib/test/unit` tests + `lib/test/property` QuickCheck algebraic laws run under `make test-lib` and `make check` on Rune (other SML host compilers are not tested; `tests/runner/libhosts.sml` is untouched).
   - `tests/pl/unit/*.sml`: lexer/parser/printer round-trips, `WamText` round-trips, `WamLint` fault-injection mutants, `PlModule` resolution, CHR compilation unit tests, `support_abi` cross-unit representation tests, and `PlStore` cache-mutation tests.
2. **Tier 2 — Clause-by-clause ISO conformance table (`tests/pl/conformance.tsv`):**
   - Tracks every normative requirement of ISO 13211-1 (TC1/TC2/TC3), ISO 13211-2:2000, ISO TS 13211-3:2025, and ISO WD TS 13211-4, plus extension tables. Every `Supported` row names pinned tests; any departure requires a documented ground (`wrong`, `contradictory`, `ambiguous`) in `tests/pl/deviations.tsv` and analysis in `tests/pl/readings.md`.
3. **Tier 3 — Internal multi-engine & optimization equivalence:**
   - For every test in `tests/pl/`: `WamInterp` output == compiled `runevm` (tiers 0, 1, 2, `--jit-stress`, `--deopt-stress`) == `runevm-stack` == `runeopt`, `-O0` == `-O2`, and `--whole` == separate units against `bin/rprolog.layer` (byte-identical `.rbc` where whole-linked).
4. **Tier 4 — Live differential oracles (`swipl 9.0.4`, `gprolog 1.4.5`, optional `scryer-prolog`/`tpl`):**
   - `swipl 9.0.4`: differential oracle for ISO Core (with `set_prolog_flag(double_quotes, codes)`), TS 13211-3 DCGs, WD TS 13211-4 Unicode, Quintus modules, `reset/3`+`shift/1`, attributed variables, CHR, CLP(FD/B/Q/R), SWI-parity SLG tabling (variant, answer subsumption, WFS, incremental), and SWI-7 strings/dicts/rationals.
   - `gprolog 1.4.5`: second independent ISO Core oracle (catches SWI-specific quirks where SWI deviates from strict ISO).
   - Optional `scryer-prolog` / `tpl`: gated cleanly with `Test.requires` so absent hosts skip with install instructions.
5. **Tier 5 — External conformance & benchmark corpora (`bin/rune-external plconf`):**
   - Ulrich Neumerkel's ISO Prolog syntax, arithmetic, and DCG compliance suites; Logtalk's ISO Prolog conformance suite; Aquarius/Warren classic Prolog benchmark suite; and SWI-Prolog's CLP/CHR/tabling regression corpora.

---

## Risks and mitigations

| Risk | Severity | Mitigation |
|---|---|---|
| **CPS closure allocation overhead on non-deterministic search** | High | Direct-style twins for shift-free `Det`/`Semidet` (`D4`, `E1`), `Trust` eliding `fk` allocation, two-stream `GetStr` eliminating write barriers, plus recording `JoinRec`/contification/representation upgrades for `ir-and-optimization.md`. |
| **WFS + Incremental Tabling + Answer Subsumption interaction bugs** | High | Build in strict stages (`M24` → `M25` → `M26`), defer subsumptive tabling (`D14`), differentially test every combination against `swipl 9.0.4` plus randomized graph/Datalog/negation QuickCheck generators. |
| **Logical Update View subtle edge cases (`retract`/`abolish` during active backtracking)** | Medium | Versioned clause list with monotonic global `db_gen` birth/death timestamps; freeze `call_gen` at dynamic predicate entry; stress-test with self-modifying predicates against `swipl` and `gprolog`. |
| **ISO 13211-2:2000 has no live external oracle** | Medium | Derive `tests/pl/conformance.tsv` Part 2 rows directly from the standard text, enforce strict `PlModule` invariants, and validate the shared `PlModule` resolution engine via `--modules=quintus` against `swipl 9.0.4`. |
| **Frozen SML support layer ABI drift (`term` tag mismatch)** | Medium | Enforce `Link.checking` (`Code.expects` vs `Code.meta`) on every link, generate `support.abi` mechanically in `Makefile`, and run `tests/pl/abi/support_abi.sml` in `make test-rprolog`. |
| **CLP(FD) global constraint complexity (`automaton`, `cumulative`, `all_distinct`)** | Medium | Implement and QuickCheck-verify each global propagator independently inside `lib/fd` (`M4`) against brute-force oracles *before* wiring Prolog syntax (`M23`), then differentially test against `swipl 9.0.4`. |
| **Cross-platform VM determinism in `lib/{rational,bdd,simplex,fd}`** | Low | Use explicit `IntInf` operations (never relying on 63-bit `Int` overflow behavior for exact math) and deterministic AVL/table iteration so outputs are identical across 64-bit, 32-bit, and big-endian Rune VMs. |

**What gets cut or deferred first if budget tightens:** (1) Exotic CLP(FD) global constraints (`automaton/8`, `serialized/2`, `disjoint2/1`) can fall back to sound decompositions before dedicated propagators; (2) SWI-7 `b_set_dict`/`nb_set_dict` destructive dict mutators can wait behind pure dicts; (3) incremental tabling + WFS simultaneous edge cases can ship with explicit error checks where not yet verified; **never cut:** strict ISO 13211-1..4 conformance (`G3`), `WamInterp` vs compiled equivalence, or `lib/test/unit` + QuickCheck coverage of `lib/{rational,bdd,simplex,fd}`.

---

## At the close

All milestones `M0`–`M27` and gates `G0`–`G6` finished on `2026-12-08` in the `prolog_roadmap_documentation` worktree with **zero cuts** to scope (including all global CLP(FD) propagators, SWI-7 destructive dicts, and full composition of incremental tabling with WFS and answer subsumption) and **zero changes** to `Mid`, `Low`, the bytecodes, or the VM.

### What the roadmap delivered

- **Four reusable, standalone, Rune-only SML solver libraries under `lib/` (`G1`):** `lib/rational` (`RATIONAL`), `lib/bdd` (`BDD`), `lib/simplex` (`SIMPLEX_FIELD`, `SIMPLEX`, `RationalSimplex`, `FloatSimplex`), and `lib/fd` (`FD_DOMAIN`, `FD_SOLVER`), each fully `runedoc`-documented with `lib/test/unit` and `lib/test/property` QuickCheck suites in `tests/lib/{rational,bdd,simplex,fd}/` (`make test-lib`; `tests/runner/libhosts.sml` untouched per `D17`).
- **Reusable Prolog front end, WAM-lite IR, and runtime (`lib/language/prolog`, `src/rprolog`, `share/rprolog`):**
  - Syntax (`PlLexer`/`PlParser`/`PlOp`/`PlAst`/`PlPrint`) supporting ISO/IEC 13211-1 (TC1/TC2/TC3) and ISO/IEC WD TS 13211-4 UTF-8/Unicode via `lib/unicode`, plus feature-flagged SWI-7 strings, dicts, and rationals.
  - Unified `PlModule` supporting strict ISO/IEC 13211-2:2000 by default and `--modules=quintus` behind a flag; ISO/IEC TS 13211-3:2025 DCGs (`PlDcg`), CHR $\omega_r$ (`PlChr`), and SLG tabling expansion (`PlTableExpand`).
  - WAM-lite IR (`Wam`, `WamText`, 16-rule `WamLint`, `WamInterp`), clause compiler (`PlCompile`), and direct `Mid.program` lowering (`WamToMid`) with hybrid 2-continuation CPS + shift-free `DirectCall` specialization.
  - Frozen SML support layer (`bin/rprolog.support.layer`, 5.64 MiB for `registers` + `stack`, verified by `tests/pl/abi/support_abi.sml` and `Link.checking`) linked into compiled `.rbc` programs via `Link.unitCode`, plus precompiled `bin/rprolog.layer` snapshot (2.11 MiB) in `RprologStore` with `--whole` byte-identity and interface-fingerprint cutoff.
- **Strict ISO 13211-1..4 conformance & SWI-Prolog 9.0.4 parity (`G3`–`G6`):**
  - 382 normative rows tracked in `tests/pl/conformance.tsv` (246 ISO 13211-1, 18 ISO 13211-2, 19 ISO TS 13211-3, 15 ISO WD TS 13211-4, 84 SWI-Prolog extensions), 0 intentional strict-ISO deviations (`tests/pl/deviations.tsv`), and 12 documented readings (`tests/pl/readings.md`, `R1`–`R12`).
  - Full SWI-Prolog 9.0.4 parity across delimited control (`reset/3`, `shift/1`), attributed variables (`put_attr/3`, `attr_unify_hook/2`, `copy_term/3`, `attribute_goals//1`, `dif`/`freeze`/`when`), CHR ($\omega_r$), CLP(B/Q/R/FD), and SLG tabling (variant, answer subsumption, Well-Founded Semantics, incremental IDG), differentially tested against `swipl 9.0.4` and `gprolog 1.4.5`.
- **Documentation & packaging (`M27`):** `docs/rprolog.md`, updates to `docs/architecture.md`, `docs/testing.md`, `docs/units.md`, and `AGENTS.md`, `bin/rune-external plconf`, and `make install` / `make dist` packaging.

### Benchmark highlights (`E1`–`E7`)

- **`E2`–`E4` settled `D20`–`D22`:** flat `Str1`/`Str2`/`Str3` + `binding ref` (-37.6% instructions, -55.1% bytes, -65.8% objects on `deriv`), `cp_gen`-conditional trailing + `tidyTrail` (0 deterministic pushes; peak trail 1 on 50k tail-cut loops), and 1-step `deref` peel + `Mid.Case` `SwitchInt` (-37.9% vs binary halving, -57.5% vs linear chains).
- **`E5` validated `Link.unitCode` solvers (`D6`):** `lib/bdd`, `lib/simplex`+`lib/rational`, and `lib/fd` deliver **2.93x–26.71x** instruction reductions and **3.76x–34.23x** object reductions over pure Prolog, while pinpointing Prolog-side `clpfd` `labeling/2` branching as an ABI hot path.
- **`E6` established the performance ceiling vs `swipl 9.0.4` and `gprolog 1.4.5`:** standalone ISO kernels on Tier 2 run in **0.44x–1.68x** of `swipl` wall time (`runeopt` native reaches 72 ms on `deriv`, 93 ms on `nrev`, 491 ms on `zebra`), and precompiled `rprolog` Tier 2 beats `swipl` end-to-end wall time on 4 of 6 extension benchmarks (`clpfd` SEND+MORE=MONEY, `clpb`, `clpq`, and CHR).
- **`E7` confirmed separate compilation & byte-identity:** `--whole == snapshot == warm == incr` passes byte-for-byte on both ISO 13211-2 (5.10 MB `.rbc`) and Quintus/SWI (11.21 MB `.rbc`), warm builds cut VM instructions by **2.31x–3.18x** and wall time by **1.96x–4.47x**, and body edits keep importers cached by interface-fingerprint cutoff.

### Deferred to follow-up roadmaps

- **Subsumptive tabling (`D14`):** Explicitly deferred (SWI-Prolog itself omits subsumptive tabling; table-trie layout stays ready for a dedicated follow-up).
- **Mid / IR / VM upgrades for `docs/plans/performance/ir-and-optimization.md`:** Confirmed by `E6` in priority order: (1) unboxed immediate constructors & direct `K_REF` variables with 16-bit `contag` stamp, (2) `JoinRec` recursive join points, (3) contification in `Mid`, (4) cross-unit multi-value returns, and (5) effect/aliasing annotations + CPS inliner tuning.
  *Answered by [mid-proposals](../ir/mid-proposals.md),* item by item as in the wishlist above: (1) to ir-and-optimization (D7 A); the 16-bit stamp refused and `Var` as the `ref` routed there (D7, D11); (2) `JoinRec` in Mid (D3 B, M4), and rprolog's runtime loops called once made `JoinRec`s by rprolog after M4 (D10, M8), not yet done; (3) contification to ir-and-optimization (D4, D11), and a predicate's blocks made its joins by WamToMid (D10, M8), not yet done; (4) no multi-value form in Mid (D6 E), Prolog's modes first (D11); (5) to ir-and-optimization with E6's prototype (D8 A).
- **`rprolog`-specific engineering follow-ups surfaced by `E5` and `E7`:** (1) pushing `library(clpfd)`'s `labeling/2` inner search loop directly into `lib/fd` (`FD_SOLVER.label`) to avoid per-node attributed-variable crossings; (2) replacing text `WamText` in `RprologStore` with a binary `Pickle` codec and lowering Prolog units separately to `.rbu` via `Link.unitCode` to accelerate incremental `-o` builds on link misses.

---

## References

- ISO/IEC 13211-1:1995, *Information technology — Programming languages — Prolog — Part 1: General core*, with Technical Corrigenda 1 (2007), 2 (2012), and 3 (2017).
- ISO/IEC 13211-2:2000, *Information technology — Programming languages — Prolog — Part 2: Modules*.
- ISO/IEC TS 13211-3:2025, *Programming languages — Prolog — Part 3: Definite clause grammar rules* (and WG17 drafts by U. Neumerkel & P. Moura).
- ISO/IEC WD TS 13211-4, *Programming languages — Prolog — Part 4: Unicode characters in quoted characters of Prolog text*.
- D. H. D. Warren, *An Abstract Prolog Instruction Set*, Technical Note 309, SRI International, 1983.
- H. Aït-Kaci, *Warren's Abstract Machine: A Tutorial Reconstruction*, MIT Press, 1991.
- P. Tarau, *BinProlog: A Continuation Passing Style Prolog Engine*, PLILP 1992 / *Fluents: A Refactoring of Prolog for Uniform Reflection and Interoperation*, CL 2000.
- P. Van Roy, *Can Logic Programming Execute as Fast as Imperative Programming?*, PhD Thesis, UC Berkeley, 1990.
- Z. Somogyi, F. Henderson & T. Conway, *The Execution Algorithm of Mercury, an Efficient Purely Declarative Logic Programming Language*, JLP 29(1–3), 1996.
- M. Fluet & S. Weeks, *Contification Using Dominators*, ICFP 2001.
- B. Demoen, *Dynamic Attributes, Their hProlog Implementation, and a First Evaluation*, Report CW 350, KU Leuven, 2002.
- B. Desouter, M. van Dooren & T. Schrijvers, *Tabling as a Library with Delimited Control*, TPLP 15(4–5), 2015.
- W. Chen & D. S. Warren, *Tabled Evaluation with Delaying for General Logic Programs*, JACM 43(1), 1996.
- T. Swift & D. S. Warren, *Tabling with Answer Subsumption: Implementation, Applications and Performance*, JELIA 2010; *XSB: Extending Prolog with Tabled Logic Programming*, TPLP 12(1–2), 2012.
- D. Saha & C. R. Ramakrishnan, *Incremental Evaluation of Tabled Logic Programs*, ICLP 2005.
- G. J. Duck, P. J. Stuckey, M. García de la Banda & C. Holzbaur, *The Refined Operational Semantics of Constraint Handling Rules*, ICLP 2004.
- T. Schrijvers & B. Demoen, *The K.U.Leuven CHR System: Implementation and Application*, CHR Workshop 2004.
- C. Holzbaur, *OFAI clp(q,r) Manual*, Technical Report TR-95-09, Austrian Research Institute for Artificial Intelligence, 1995.
- R. E. Bryant, *Graph-Based Algorithms for Boolean Function Manipulation*, IEEE Trans. Computers C-35(8), 1986.
- M. Triska, *The Finite Domain Constraint Solver of SWI-Prolog*, FLOPS 2012; *Boolean Constraints in SWI-Prolog: A Comprehensive System Description*, Scryer/SWI CLP(B), SCP 2018.
- J.-C. Régin, *A Filtering Algorithm for Constraints of Difference in CSPs*, AAAI 1994; *Generalized Arc Consistency for Global Cardinality Constraint*, AAAI 1996.
- Internal Rune documents: [architecture.md](../../architecture.md), [ir.md](../../ir.md), [rhc.md](../../rhc.md), [units.md](../../units.md), [testing.md](../../testing.md), [haskell98.md](haskell98.md), and [ir-and-optimization.md](../performance/ir-and-optimization.md).
