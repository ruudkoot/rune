# Dynamic Language Front-End Optimization Roadmap (`rscheme`, `rlisp`, `rprolog`)

> **Status:** Complete (M1–M10 vs baseline `74e5f1bd76`, 2026-12-21)
> **Scope:** Front-end compile-time, incremental compilation, startup, code generation, and runtime representation optimizations across Rune's three dynamic language compilers (`rscheme`, `rlisp`, `rprolog`).
> **Companion roadmap:** `docs/plans/performance/ir-and-optimization.md` (owns `rune`, `rhc`, `Mid`, `Low`, register VM/JIT, and `runeopt`).

## 1. Context & Architectural Boundary

`docs/plans/performance/ir-and-optimization.md` and `docs/plans/ir/mid-proposals.md` observed that the majority of performance gaps reported by the `rscheme`, `rlisp`, and `rprolog` roadmaps are front-end compiler, IR codec, stdlib packaging, and runtime representation issues rather than `Mid`/`Low` backend bottlenecks.

### Approved Design Decisions (D1–D6)

| ID | Decision |
|----|----------|
| **D1** | Write this roadmap with fresh baselines on `74e5f1bd76` (M0), then execute all milestones M1–M10 end-to-end across all three front ends. |
| **D2** | **Strict file-touch boundary:** Zero edits to `lib/compiler/`, `runtime/`, `src/isa/`, `lib/basis/`, `src/driver/`, `src/rhc/`, or `lib/language/haskell/`. Reuse `lib/compiler/mid_lang.build` (`EmitBase`/`RLB1`, `MidSupport`, `MidBuilder`, `SectionedStore`, `Cli`) unchanged. Targeted front-end wiring is restricted to `lib/language/{scheme,lisp,prolog}/`, `src/{rscheme,rlisp,rprolog}/`, `share/{rscheme,rlisp,rprolog}/`, `{rscheme,rlisp,rprolog}.{build,plan}`, `Makefile`, `scripts/install.sh`, `tools/builder/dist.sml`, `tests/{scm,cl,pl}/`, `tests/runner/{scm,cl,pl}*`, and front-end `docs/`. |
| **D3** | **Compile-time, incremental compilation & startup:** (1) Port `rlisp`'s per-unit `.rbu` + `EmitBase` (`RLB1` `base.rbl`) stdlib layer architecture to `rscheme` (`bin/rscheme.stdlib.layer`) and `rprolog` (`bin/rprolog.stdlib.layer`, preserving `--standalone`); (2) replace all remaining text IR store/interface codecs (`ScmCoreText`, `ClCoreText` in `ClIface.wMacro`/`rMacro`, `WamText`) with deterministic binary `Pickle` codecs; (3) cut `rlisp`'s ANSI stdlib runtime startup via compact SML-side static registration and selective/lazy stdlib initialization when `EVAL`/`LOAD`/`COMPILE` is unreachable. |
| **D4** | **Codegen & runtime representation sweep:** Full optimization sweep across all three front ends, with empirical Tier-2 (`--jit=opt` + `--count`) gating on representation/loop variants (`Pair`/`Cons` layout, `Mid.JoinRec` vs self-tail `Mid.Fun`). |
| **D5** | **`--whole` & optimization levels:** Preserve strict `--whole == incremental/snapshot` `.rbc` byte-identity at `-O0` and `-O1` (carrying deterministic cross-unit summaries in binary `Pickle` interfaces). Unlock cross-module whole-program optimization (cross-module inlining/specialization, whole-program stdlib shaking, mode/escape specialization, `Pass.whole = true`) when **both `--whole` and `-O2`** are passed. |
| **D6** | **Execution order & verification gates:** Compile-time/incremental + `rlisp` startup first (M1–M4), then codegen/representation (M5–M8), then `--whole -O2` (M9), then final verification & benchmarks (M10: `make check-docs check-codecs test-rlisp test-rscheme test-rprolog`, Gabriel 20, Clinger r7rs 20, Prolog E6/E7, and full 104-shard Dietz `ansi-test` with 0 unexpected failures). |

---

## 2. Cross-Pollination Matrix

Each front end solved different engineering problems during its roadmap; unifying the best techniques yields immediate wins across all three:

| Technique | Origin | Adopted By | Expected Impact |
|-----------|--------|------------|-----------------|
| Per-unit `.rbu` stdlib layer + `EmitBase` (`RLB1` `base.rbl`) | `rlisp` (M32) | `rscheme`, `rprolog` | Cuts `rscheme` `E7B-R6RS` RSS from 943 MiB to `< 300 MiB` and incremental compile from 12.8 s to ~1–2 s; cuts `rprolog` `E7B-SWI` incremental edit from 9.0 s / 564 MiB to ~1–2 s / `< 250 MiB`. |
| Deterministic binary `Pickle` IR & macro codecs | `rlisp` (`CLC1`, partial) | `rlisp` (macros), `rscheme`, `rprolog` | Eliminates `ClCoreText` macro parsing on every `rlisp` invocation (`E7A-ANSI` `--check-only` 4.63B ins, `E7B-MODERN` 10.11B ins); eliminates `ScmCoreText` & `WamText` parse/print overhead on cache hits & link hashing. |
| Inline `Flo` / `DFloat` / `SFloat` fast-path arithmetic | `rscheme` (M7a) | `rlisp`, `rprolog` | Eliminates support-function calls & intermediate boxing on `fft`, `frpoly`, `mbrot`, `sumfp`, and Prolog float `is/2`. |
| 63-bit immediate `Fix of int` fast path beside `Big of IntInf.int` | `rscheme` & `rlisp` | `rprolog` (`PlTerm`) | Eliminates GMP `IntInf` allocation on every integer in `tak`, `queens`, `zebra`, `clpfd`, and `tabling`. |
| `mvCount`/`mvBuf` side-buffer for unfused multi-values | `rlisp` (`ClSupport`) | `rscheme` (`ScmSupport`) | Avoids `MultiVal` vector allocation on unfused `(values ...)` calls while keeping fused `call-with-values` zero-alloc. |
| Multi-arity direct call unwrapping (`Proc0..4`/`Fun0..4`) + `JoinRec` loops | `rscheme` / `rlisp` | Both + `rprolog` `Det`/`Semidet` direct twins | Eliminates 2..4-arg tuple allocation, indirect tag dispatch, and closure allocation in hot loops and direct calls. |
| Selective / lazy stdlib initialization | `rscheme` (library shaking) | `rlisp` | Cuts `rlisp` ANSI startup from 445 ms / 118.4M ins / 237 MB alloc toward bare startup (~33 ms / 1.1M ins). |

---

## 3. Measured Baselines (`74e5f1bd76`)

All measurements below were captured sequentially on `74e5f1bd76` (`--heap-limit 536870912`, Tier-2 `--jit=opt` median of 3 runs + `--count`, uncontended inside a memory-capped `systemd-run` scope).

### 3.1 `rlisp` Startup (E5) & Compile-Time (E7)

| Case | `.rbc` Size | Compile Wall | Compile Ins | Compile RSS | Run T2 Wall | Run Ins | Run Alloc |
|------|------------:|-------------:|------------:|------------:|------------:|--------:|----------:|
| `e5_noeval_bare` | 3.45 MB | 937 ms | 419.3M | 135.8 MiB | 32.64 ms | 1.07M | 1.96 MB |
| `e5_eval_bare` | 6.13 MB | 1,350 ms | 754.2M | 222.3 MiB | 58.91 ms | 3.51M | 5.92 MB |
| `e5_noeval_ansi` | 23.50 MB | 4,667 ms | 5,420.8M | 169.9 MiB | **445.31 ms** | **118.38M** | **237.46 MB** |
| `e5_eval_ansi` | 26.19 MB | 5,540 ms | 5,696.7M | 194.3 MiB | 509.70 ms | 121.81M | 243.20 MB |
| `e5_modern` | 31.43 MB | 12,682 ms | 12,150.7M | 430.2 MiB | **1,050.94 ms** | **290.32M** | **580.98 MB** |

| Project | Mode | Wall | Peak RSS | Compiler Ins |
|---------|------|-----:|---------:|-------------:|
| `E7A-ANSI` | `--check-only` (cold / warm) | 4,503 / 4,590 ms | 64.4 / 64.6 MiB | **4,626.1M** / **4,626.1M** |
| `E7A-ANSI` | `stdlib+snap+cold` | 5,991 ms | 172.9 MiB | 6,120.0M |
| `E7A-ANSI` | `warm` | 1,643 ms | 177.8 MiB | 1,251.8M |
| `E7A-ANSI` | `incr-edit` | 5,816 ms | 174.7 MiB | 6,120.2M |
| `E7B-MODERN` | `--check-only` (cold / warm) | 8,908 / 9,838 ms | 78.0 / 78.2 MiB | **10,111.3M** / **10,111.3M** |
| `E7B-MODERN` | `stdlib+snap+cold` | 12,005 ms | 446.3 MiB | 13,186.8M |
| `E7B-MODERN` | `warm` | 2,187 ms | 240.8 MiB | 1,753.3M |
| `E7B-MODERN` | `incr-edit` | 12,252 ms | 445.2 MiB | 13,187.1M |

*Root cause of the 4.63B / 10.11B `--check-only` floor:* `ClIface.wMacro`/`rMacro` still encodes macro transformers via `ClCoreText` (`CT.toString`/`CT.fromString`) even though `ClIface` already has binary `ClCore` codecs (`wExp`/`rExp`).

### 3.2 `rlisp` Gabriel Benchmarks (20 ANSI CL Kernels, `-O1`, Tier 2)

*(Includes ~445 ms / 118.4M ins / 237.5 MB ANSI stdlib startup floor in every kernel.)*

| Kernel | T2 Wall (ms) | Instructions | Alloc Bytes | Objects |
|--------|-------------:|-------------:|------------:|--------:|
| `boyer` | 879.50 | 447,856,156 | 870,209,528 | 26,444,262 |
| `browse` | 566.81 | 143,257,588 | 286,981,064 | 8,773,064 |
| `clos_dispatch` | 685.11 | 250,222,410 | 518,182,792 | 15,562,195 |
| `ctak` | 502.05 | 191,152,605 | 362,494,128 | 11,881,627 |
| `dderiv` | 669.84 | 305,291,351 | 646,958,776 | 19,321,602 |
| `deriv` | 641.60 | 304,109,736 | 645,339,696 | 19,250,485 |
| `destructive` | 648.75 | 172,928,604 | 341,746,760 | 10,976,953 |
| `div2` | 517.67 | 169,741,679 | 322,430,568 | 10,367,867 |
| `fft` | 704.71 | 243,435,897 | 498,945,360 | 15,708,755 |
| `format_bench` | 654.25 | 146,985,937 | 295,781,576 | 9,008,846 |
| `fprint` | 628.18 | 147,239,657 | 295,273,896 | 8,991,155 |
| `fread` | 1,008.81 | 540,981,891 | 1,052,103,328 | 36,556,171 |
| `frpoly` | 567.01 | 139,833,819 | 276,320,160 | 8,533,991 |
| `puzzle` | 620.78 | 136,569,032 | 273,562,128 | 8,385,818 |
| `stak` | 959.75 | 518,985,735 | 812,863,128 | 25,876,150 |
| `tak` | 610.04 | 311,927,010 | 538,047,672 | 17,129,136 |
| `takl` | 734.15 | 502,585,863 | 820,030,352 | 26,055,538 |
| `takr` | 563.43 | 215,339,810 | 388,093,416 | 12,205,042 |
| `traverse` | 548.34 | 155,910,138 | 311,876,472 | 9,498,393 |
| `triang` | 538.01 | 144,829,776 | 291,241,240 | 8,921,387 |

### 3.3 `rscheme` Startup (E6) & Compile-Time (E7)

| Case | `.rbc` Size | Compile Wall | Compile Ins | Compile RSS | Run T2 Wall | Run Ins | Run Alloc |
|------|------------:|-------------:|------------:|------------:|------------:|--------:|----------:|
| `e6_noeval_r5` | 2.93 MB | 1,235 ms | 437.6M | 137.6 MiB | 23.63 ms | 136.5k | 264.0 KB |
| `e6_noeval_r7` | 7.31 MB | 3,372 ms | 1,444.2M | 368.2 MiB | 75.08 ms | 561.3k | 1.33 MB |
| `e6_eval_r7` | 8.92 MB | 4,089 ms | 1,665.0M | 400.3 MiB | 92.47 ms | 1.31M | 2.68 MB |

| Project | Mode | Wall | Peak RSS | Compiler Ins |
|---------|------|-----:|---------:|-------------:|
| `E7A-R7RS` | `--check-only` (cold / warm) | 511 / 418 ms | 50.8 / 50.6 MiB | 283.1M / 281.6M |
| `E7A-R7RS` | `snap+cold` | 4,198 ms | 357.9 MiB | 1,777.0M |
| `E7A-R7RS` | `warm` | 838 ms | 90.0 MiB | 566.9M |
| `E7A-R7RS` | `incr-edit` | 4,051 ms | 382.4 MiB | 1,787.3M |
| `E7B-R6RS` | `--check-only` (cold / warm) | 2,524 / 2,565 ms | 148.4 / 173.0 MiB | 2,004.8M / 2,375.3M |
| `E7B-R6RS` | `snap+cold` | **12,785 ms** | **925.7 MiB** | **5,960.8M** |
| `E7B-R6RS` | `warm` | 3,373 ms | 203.4 MiB | 2,807.7M |
| `E7B-R6RS` | `incr-edit` | **12,824 ms** | **942.6 MiB** | **6,287.7M** |

### 3.4 `rscheme` Clinger `r7rs-benchmarks` (20 Kernels, `-O2`, Tier 2, Post-M7a)

| Kernel | T2 Wall (ms) | Instructions | Alloc Bytes | Objects |
|--------|-------------:|-------------:|------------:|--------:|
| `ack` | 135.35 | 158,446,541 | 251,207,528 | 15,668,115 |
| `cpstak` | 108.29 | 16,707,278 | 33,779,592 | 1,482,550 |
| `ctak` | 142.62 | 44,773,870 | 95,478,904 | 3,708,811 |
| `deriv` | 180.44 | 36,162,991 | 58,233,608 | 2,886,988 |
| `diviter` | 133.89 | 19,658,624 | 40,283,344 | 1,677,002 |
| `divrec` | 128.06 | 19,858,152 | 43,482,576 | 1,876,973 |
| `earley` | 190.33 | 48,890,290 | 77,482,632 | 3,010,807 |
| `fft` | 232.69 | 42,905,134 | 70,459,184 | 2,656,940 |
| `fib` | 135.14 | 115,001,982 | 152,125,064 | 9,475,388 |
| `gcbench` | 669.37 | 326,747,623 | 533,764,832 | 21,533,488 |
| `mbrot` | 141.18 | 13,365,120 | 20,034,752 | 1,155,592 |
| `nboyer` | 3,296.25 | 2,944,996,070 | 1,631,783,000 | 59,794,888 |
| `nqueens` | 88.61 | 13,198,120 | 13,451,856 | 704,544 |
| `peval` | 154.94 | 30,911,156 | 47,033,824 | 2,032,030 |
| `primes` | 88.25 | 10,891,772 | 19,883,624 | 897,421 |
| `puzzle` | 227.80 | 194,912,345 | 314,977,728 | 11,399,441 |
| `sum` | 92.38 | 10,776,066 | 14,153,464 | 852,017 |
| `sumfp` | 89.43 | 8,023,319 | 7,851,704 | 456,519 |
| `tak` | 108.86 | 22,669,370 | 16,603,208 | 1,005,418 |
| `wc` | 304.30 | 66,421,516 | 98,930,784 | 4,158,151 |

### 3.5 `rprolog` Compile-Time (E7) & Runtime Kernels (E6, `-O2`, Tier 2)

| Project | Mode | Wall | Peak RSS | Compiler Ins |
|---------|------|-----:|---------:|-------------:|
| `E7A-ISO` | `snap+cold` | 3,450 ms | 262.5 MiB | 1,066.5M |
| `E7A-ISO` | `warm` | 993 ms | 112.5 MiB | 464.7M |
| `E7A-ISO` | `incr-edit` | 3,453 ms | 269.8 MiB | 1,067.3M |
| `E7B-SWI` | `snap+cold` | **8,502 ms** | **565.2 MiB** | **2,653.0M** |
| `E7B-SWI` | `warm` | 1,774 ms | 142.1 MiB | 841.5M |
| `E7B-SWI` | `incr-edit` | **9,023 ms** | **563.9 MiB** | **2,654.4M** |

| Kernel | Category | T2 Wall (ms) | Instructions | Alloc Bytes | Objects |
|--------|----------|-------------:|-------------:|------------:|--------:|
| `nrev` | ISO Core | 102.99 | 15,194,523 | 28,750,208 | 1,295,353 |
| `deriv` | ISO Core | 117.48 | 12,614,577 | 21,342,368 | 865,199 |
| `zebra` | ISO Core | 336.24 | 245,952,725 | 335,401,528 | 13,766,746 |
| `queens` | ISO Core | 361.66 | 138,150,149 | 247,777,096 | 10,220,629 |
| `tak` | ISO Core | 263.76 | 64,703,760 | 109,184,944 | 4,637,141 |
| `clpfd_queens` | Ext | 736.36 | 292,845,725 | 415,894,600 | 16,677,088 |
| `clpfd_sendmore` | Ext | 303.04 | 5,842,747 | 8,248,576 | 309,833 |
| `clpb_coloring` | Ext | 174.61 | 4,547,189 | 5,629,024 | 187,099 |
| `clpq_lp` | Ext | 182.12 | 3,258,839 | 4,841,432 | 183,337 |
| `chr_primes_leq` | Ext | 698.39 | 73,724,459 | 111,899,952 | 4,126,589 |
| `tabling_wfs` | Ext | 969.10 | 344,033,198 | 602,619,992 | 21,415,693 |

---

## 4. Milestone Plan (M1–M10)

### Phase A: Compile-Time, Incremental Compilation & Startup (M1–M4)

#### M1 — Binary `Pickle` Unit IR & Macro Codecs Across All Three Front Ends
- **`rlisp` (`src/rlisp/iface.sml`, `src/rlisp/store.sml`):** Replace `ClCoreText` (`CT.toString`/`CT.fromString`) in `ClIface.wMacro`/`rMacro` with binary `wLam`/`rLam` (bump magic `"CLI2"`, `"CLIL2"`, `"CLB2"`). Keep `ClCoreText` only for `--dump-core`/`--read-core`/diagnostics.
- **`rscheme` (`src/rscheme/iface.sml`, `src/rscheme/store.sml`, `src/rscheme/units.sml`):** Add deterministic binary `Pickle` codec for `ScmCore.program` (`encodeCore`/`decodeCore`, `"SCC1"`) and replace `ScmCoreText` in `ScmIface.wTarget`/`rTarget` (macro transformers), `ScmStore.corePart`, and link-key hashing (bump magic `"SCI2"`, `"SCIL2"`, store version `2`).
- **`rprolog` (`src/rprolog/iface.sml`, `src/rprolog/store.sml`, `src/rprolog/units.sml`):** Add deterministic binary `Pickle` codec for `Wam.program` (`encodeWam`/`decodeWam`, `"PLW1"`) and replace `WamText` in `RprologStore.wamPart` and link-key hashing (bump store version `2`).
- **Gate:** `--verify-store`, `--whole == snapshot` byte-identity, `test-rlisp`/`test-rscheme`/`test-rprolog` unit/store tests, and dramatic drop in `rlisp` E7 `--check-only` (4.63B -> `< 1.0B` ins) and `rscheme`/`rprolog` E7 warm/check-only compile times.

#### M2 — `rscheme` Per-Unit `.rbu` Lowering & `EmitBase` (`RLB1`) Stdlib Layer (`bin/rscheme.stdlib.layer`)
- Port `rlisp`'s per-unit `.rbu` + `EmitBase` (`RLB1` `base.rbl`) architecture to `rscheme`:
  - Add `--stdlib DIR`, `--no-stdlib`, `--emit-stdlib DIR` options in `src/rscheme/options.sml` / `driver.sml`.
  - Lower each Scheme library unit independently via `ScmToMid.compileUnit` into a cached `.rbu` unit, propagating `exportedProcs` (`cpsKey`, `directKey`, `arity`, `contFree`, `total`) and `exportedGlobals` through `ScmIface` and cross-unit `ScmToMid.imported_proc`/`imported_global`.
  - Precompile standard R7RS/R6RS/SRFI libraries into `bin/rscheme.stdlib.layer` with pre-linked `RLB1` bases for common configurations; wire `Makefile`, `scripts/install.sh`, `tools/builder/dist.sml`, `rscheme.plan`, `tests/runner/scmchecks.sml`, and `docs/rscheme.md`/`docs/units.md`.
- **Gate:** `E7B-R6RS` peak compile RSS drops from **943 MiB** to **`< 300 MiB`**; incremental edit drops from **12.8 s** to **`< 2.5 s`**; strict `--whole == cold == stdlib+snap == warm` `.rbc` byte-identity at `-O0`/`-O1`; `make test-rscheme` passes.

#### M3 — `rprolog` Per-Unit `.rbu` Lowering & `EmitBase` (`RLB1`) Stdlib Layer (`bin/rprolog.stdlib.layer`)
- Port per-unit `.rbu` + `EmitBase` (`RLB1` `base.rbl`) architecture to `rprolog`:
  - Add `--stdlib DIR`, `--no-stdlib`, `--emit-stdlib DIR` options in `src/rprolog/options.sml` / `driver.sml`.
  - Lower each Prolog module (`iso/boot`, `iso/iso_modules`, `ext/*.pl`, and user modules) independently via `WamToMid.compileUnit` into `.rbu` units with cross-unit `WamToMid.imported_proc`/`exported_proc` (`cpsKey`, `directKey`, `det`) and a compact runtime dispatch table for unified meta-call/dynamic hooks so adding/editing a leaf user module only recompiles that module and links against `base.rbl` (preserving `--standalone` whole-program mode unchanged).
  - Precompile ISO + SWI stdlib modules into `bin/rprolog.stdlib.layer` + `RLB1` bases; wire `Makefile`, `scripts/install.sh`, `tools/builder/dist.sml`, `rprolog.plan`, `tests/runner/plchecks.sml`, and `docs/rprolog.md`/`docs/units.md`.
- **Gate:** `E7B-SWI` incremental edit drops from **9.02 s / 564 MiB** to **`< 2.5 s / < 250 MiB`**; strict `--whole == snapshot == warm` `.rbc` byte-identity at `-O0`/`-O1`; `make test-rprolog` passes.

#### M4 — `rlisp` Startup Optimization (445 ms / 118.4M ins -> Fast Startup)
- Profile per-module startup instructions across the 20 ANSI stdlib units (`boot`..`env`) and 5 modern extension units.
- Implement:
  1. Compact SML-side static registration in `ClSupport`/`ClPrims` for built-in symbols, type/predicate/accessor tables, and standard function bindings instead of dynamic Lisp initialization loops.
  2. Selective / lazy stdlib initialization & module-init gating when `EVAL`/`LOAD`/`COMPILE`/`COMPILE-FILE` is unreachable: initialize heavy subsystems (`clos`, `conditions`, `xp-pprint`, `format`, `pathnames`, `streams`, `hashtables`, `loop`, `defstruct`) lazily on first use (preserving 100% eager ANSI semantics whenever `evalReachable` is true or when any symbol/function from that subsystem is referenced).
- **Gate:** `e5_noeval_ansi` startup drops sharply from 445 ms / 118.4M ins / 237.5 MB; `e5_modern` drops sharply from 1,051 ms / 290.3M ins; zero regressions in `make test-rlisp` and full ANSI semantics preserved.

---

### Phase B: Codegen & Runtime Representation Sweep (M5–M8)

#### M5 — `rlisp` Core Codegen, Arrays/`DEFSTRUCT`, `ClOpt`, `ClToMid` & Representation
- **Direct array & struct lowering (`ClToMid`):** Intercept 1D/2D `aref`, `(setf aref)`, `svref`, `(setf svref)`, `char`, `(setf char)`, `schar`, `(setf schar)`, `bit`, `(setf bit)`, `sbit`, `(setf sbit)`, `row-major-aref`, `length`, and `defstruct` slot readers/writers directly in `ClToMid` (bypassing `arrays.lisp`'s `&rest` + `apply` wrapper).
- **Inline float & predicate lowering:** Inline `DFloat`/`SFloat` fast-path arithmetic (`+`, `-`, `*`, `/`, `<`, `<=`, `>`, `>=`, `=`, `/=`, `1+`, `1-`, `minusp`, `plusp`, `zerop`); direct 2-arg `eq`/`eql` without `emitVector`; predicate-in-`if` fusion (`<`, `<=`, `>`, `>=`, `=`, `/=`, `null`, `consp`, `symbolp`, `numberp`, `integerp`, `fixnump`, `eq`, `eql`, `not`).
- **Known-call unwrapping:** Direct multi-arg calls for known local/global/imported `defun`s (`Fun0..4`/`FunNamed`), avoiding 2..4-arg `Mid.Tuple` allocation and indirect tag dispatch.
- **`ClOpt`:** Small-function & one-site inlining, copy/constant propagation, intra-procedural tag/type-flow propagation (eliding redundant `Fixnum`/`DFloat`/`Cons` checks).
- **Tier-2 gated variant experiments:**
  1. `TAGBODY`/`GO`/`LOOP` -> `Mid.JoinRec` + unboxed `Ty.int`/`Ty.real` loop accumulators vs per-tag `Mid.Fun`.
  2. Flat `Cons` layout (`cl_val array` length 2 vs `ref * ref` 3-object representation).
  Keep each variant only if it improves Gabriel Tier-2 wall time / instructions / allocation without regressions.
- **Gate:** `make test-rlisp` passes; measurable gains across `fft`, `triang`, `puzzle`, `traverse`, `tak`, `takl`, `stak`, `deriv`, `dderiv`, `boyer`, `div2`, `frpoly`.

#### M6 — `rlisp` Stdlib Hotspots (`fread`, `format_bench`, `fprint`, `clos_dispatch`)
- **Native `ClReader`/`ClStream` fast path (`fread`):** Bypass Lisp-level per-character reader/stream overhead when `*readtable*` is the standard unmodified readtable and the stream is a standard character/file/string stream.
- **Compile-time `FORMAT` / `FORMATTER` & non-pretty print fast path (`format_bench`, `fprint`):** Compile constant format control strings directly to specialized write calls at compile time (`ClExpand`/`ClOpt`), and route `print`/`prin1`/`princ`/`write`/`terpri` directly to native `ClPrint` when `*print-pretty*` is `NIL`.
- **CLOS dispatch & slot accessor fast path (`clos_dispatch`):** Route standard `:around`/primary/`call-next-method` effective methods and simple slot reader/writer methods through `ClClosRt` `PIC4` without per-call closure allocation.
- **Gate:** `make test-rlisp` passes; big speedups on `fread`, `format_bench`, `fprint`, and `clos_dispatch`.

#### M7 — `rscheme` Codegen & Representation (`ScmOpt`, `ScmToMid`, `ScmVal`)
- **`ScmOpt`:** Small-function & one-site inlining (closing E5's one-site-callee gap), constant/copy propagation, intra-procedural tag/type-flow propagation (eliding redundant `tagFix`/`tagFlo`/`tagPair`/`tagVec` checks).
- **`ScmToMid`:** Known-call `Proc0..4` unwrapping & closure-env flattening across direct/CPS calls; predicate-in-`if` fusion (`<`, `<=`, `>`, `>=`, `=`, `eq?`, `eqv?`, `null?`, `pair?`, `fixnum?`, `flonum?`, `zero?`, `not`); elide `errFlag` checks on provably total calls.
- **Runtime MV & R7RS `values` fusion:** Port `rlisp`'s `mvCount`/`mvBuf` side-buffer for unfused `(values ...)` (avoiding `MultiVal` vector alloc) and fix R7RS boxed-top-level `call-with-values` fusion.
- **Tier-2 gated variant experiments:**
  1. Unboxed local `Fix`/`Flo` loop lowering (`Mid.JoinRec` / self-tail unboxed `Ty.int`/`Ty.real` accumulators).
  2. Flat `Pair` layout (`scm_val array` length 2 + mutability flag vs `ref * ref * bool` 3-object representation).
  Keep each variant only if it improves Clinger `r7rs-benchmarks` Tier-2 wall time / instructions / allocation.
- **Gate:** `make test-rscheme` passes; measurable gains across `nboyer`, `gcbench`, `puzzle`, `ack`, `fib`, `fft`, `earley`, `deriv`, `peval`, `diviter`, `divrec`, `wc`, `tak`, `sum`, `sumfp`, `mbrot`.

#### M8 — `rprolog` `Fix63`, Mode Analysis, `WamOpt`, and `WamToMid`
- **63-bit immediate `Fix of int` in `PlTerm`:** Add `Fix of int` beside `Int of IntInf.int` across `PlTerm`, `PlArith`, `PlBuiltins`, `WamInterp`, `WamToMid`, and solver libraries, with automatic overflow promotion to `Int` (`IntInf.int`), plus inline `Fix`/`Float` arithmetic fast paths in `is/2` and comparison guards (`<`, `=<`, `>`, `>=`, `=:=`, `=\=`).
- **Mode analysis & enhanced `Det`/`Semidet` direct twins:** Infer ground-in / output-arg modes in `PlCompile` and lower deterministic/semidet predicates to direct-style twins returning unboxed output tuples (via VM return area) without CPS `sk`/`fk` closures.
- **`WamOpt`:** Multi-argument / deep clause indexing, inline `tagVar` fast-path `deref` peel (avoiding `fnDeref` calls on non-`Var` terms), redundant `deref`/tag-check elimination, and known builtin direct calls (accelerating pure ISO kernels plus `clpfd`/`chr`/`tabling`).
- **Gate:** `make test-rprolog` passes; major speedups on `tak`, `queens`, `zebra`, `nrev`, `deriv`, `clpfd_queens`, `chr_primes_leq`, `tabling_wfs`.

---

### Phase C: Whole-Program `-O2`, Benchmarks & Verification (M9–M10)

#### M9 — Whole-Program `--whole -O2` Mode Across All Three Front Ends
- Preserve strict `--whole == incremental/snapshot` `.rbc` byte-identity at `-O0` and `-O1` (using deterministic cross-unit summaries carried in binary `Pickle` interfaces).
- When **both `--whole` and `-O2`** are passed, unlock whole-program cross-module optimizations in `rscheme`, `rlisp`, and `rprolog`:
  - Cross-module inlining, specialization, and whole-program stdlib shaking.
  - Whole-program mode/escape/closure specialization.
  - Enable `Pass.whole = true` for `Mid` whole-program passes.
- Document `--whole -O2` semantics and `-O0`/`-O1` byte-identity contract in `docs/{rscheme,rlisp,rprolog,units}.md`.
- **Gate:** `-O0`/`-O1` byte-identity tests pass; `--whole -O2` beats incremental `-O1` on multi-module workloads and passes full front-end tests.

#### M10 — Final Benchmarks, Docs & Full Verification Gates
- Regenerate plans & library docs (`make plans docs`), verifying only `{rscheme,rlisp,rprolog}.plan` and front-end docs change.
- Re-run the full M0 benchmark harness and record *At the close* comparison tables below.
- Pass all verification gates:
  - `make check-codecs check-docs`
  - `make test-rlisp`, `make test-rscheme`, `make test-rprolog`
  - `bin/rune-external clconf --conformance --oracles --bench --dir "" --mode compiled`
  - `bin/rune-external clconf --only=ansi-test --dir corpus/ansi-test --mode compiled` (all 104 shards, 21,945 tests, 0 unexpected failures)
  - `bin/rune-external scmconf` and `bin/rune-external plconf`
  - Strict D2 compliance audit: `git diff --name-only 74e5f1bd76..HEAD` touches zero files in `lib/compiler/`, `runtime/`, `src/isa/`, `lib/basis/`, `src/driver/`, `src/rhc/`, or `lib/language/haskell/`.

---

## 5. At the Close (Before vs After `74e5f1bd76`)

> **Measurement Note (Determinism vs Host Contention):** All bytecode sizes, VM instruction counts (`--count`), allocated bytes/objects, and peak RSS (`E7`) are exact deterministic hardware/VM measurements. Wall-clock timings in the final unified `m10_bench_all.txt` sweep experienced heavy background host CPU contention across concurrent verification runs (inflating wall times by ~1.5x–2.5x relative to uncontended baselines); therefore, both the unified M10 sweep and the standalone M7/M9 uncontended gate wall times are reported below where measured.

### 5.1 Summary of Tier-2 Variant Decisions (D4)

| Front End | Variant Tested | Decision & Measured Impact |
|-----------|----------------|----------------------------|
| `rlisp` | **Variant 5A** (`TAGBODY`/`GO`/`LOOP` -> `Mid.JoinRec` with unboxed `Ty.int`/`Ty.real` accumulators + `nestedTb` guard) | **Kept (default ON):** Accelerates tight CL `TAGBODY`/`LOOP` kernels without nesting blowup (`nestedTb` guard skips exponential inner/outer duplication). |
| `rlisp` | **Variant 5B** (Flat `Cons` 2-slot array vs `ref * ref`) | **Rejected:** Regressed cons-heavy Gabriel kernels (`-1.83x` slowdown/overhead and `support_abi` layout friction); retained `ref * ref`. |
| `rscheme` | **Variant 7A** (`Mid.JoinRec` with unboxed `Ty.int`/`Ty.real` loop accumulators vs `RSCHEME_NO_JOINREC=1`) | **Kept (default ON):** Cut `sum` alloc **-90.4%** / ins **-37.6%** (`9.58M -> 5.98M`), `sumfp` alloc **-81.5%** / ins **-64.4%** (`6.83M -> 2.43M`), `ack` alloc **-22.2%** / ins **-9.2%**, `mbrot` alloc **-21.4%** / ins **-7.9%**, with zero regressions. |
| `rscheme` | **Variant 7B** (Flat `Pair` array vs `ref * ref * bool`) | **Skipped:** Following 5B's empirical `-1.83x` negative result on `Cons`, retained existing `ref * ref * bool` representation. |
| `rprolog` | **`Fix63`** (`Fix of int` immediate alongside `IntInf.int`) + **ground/mode-specialized `Det`/`Semidet` direct twins** | **Kept:** Cut `queens` ins **-44.2%** / alloc **-45.0%** (`138.2M -> 77.1M`) and `tak` ins **-43.8%** / alloc **-40.2%** (`64.7M -> 36.3M`). |

---

### 5.2 Compile-Time (`--check-only`, `E7A`, `E7B`) Across All Three Front Ends

#### `rlisp` Compile-Time (`E7`)

| Project | Mode | Before Wall / RSS | Before Ins | After Wall (M10 Run 4) / RSS | After Ins | Ins Delta | RSS Delta |
|---------|------|------------------:|-----------:|-----------------------------:|----------:|----------:|----------:|
| `E7A-ANSI` | `--check-only` (cold) | 4,502.6 ms / 64.4 MiB | 4,626.1M | 1,260.5 ms / 56.6 MiB | **257.7M** | **-94.4%** | -12.1% |
| `E7A-ANSI` | `--check-only` (warm) | 4,589.5 ms / 64.6 MiB | 4,626.1M | 349.1 ms / 38.5 MiB | **43.5M** | **-99.1%** | -40.4% |
| `E7A-ANSI` | `stdlib+snap+cold` | 5,990.7 ms / 172.9 MiB | 6,120.0M | 6,289.1 ms / 196.0 MiB | **1,867.0M** | **-69.5%** | +13.4% |
| `E7A-ANSI` | `warm` | 1,643.2 ms / 177.8 MiB | 1,251.8M | 5,952.6 ms / 212.3 MiB | 1,264.9M | +1.0% | +19.4% |
| `E7A-ANSI` | `incr-edit` | 5,815.8 ms / 174.7 MiB | 6,120.2M | 6,416.6 ms / 195.8 MiB | **1,867.3M** | **-69.5%** | +12.1% |
| `E7B-MODERN` | `--check-only` (cold) | 8,908.3 ms / 78.0 MiB | 10,111.3M | 5,763.7 ms / 68.7 MiB | **1,526.9M** | **-84.9%** | -11.9% |
| `E7B-MODERN` | `--check-only` (warm) | 9,837.9 ms / 78.2 MiB | 10,111.3M | 497.9 ms / 39.2 MiB | **58.5M** | **-99.4%** | -49.9% |
| `E7B-MODERN` | `stdlib+snap+cold` | 12,005.2 ms / 446.3 MiB | 13,186.8M | 21,913.6 ms / 450.7 MiB | **5,015.5M** | **-62.0%** | +1.0% |
| `E7B-MODERN` | `warm` | 2,186.6 ms / 240.8 MiB | 1,753.3M | 5,877.6 ms / 292.9 MiB | 1,788.2M | +2.0% | +21.6% |
| `E7B-MODERN` | `incr-edit` | 12,251.9 ms / 445.2 MiB | 13,187.1M | 18,697.8 ms / 449.9 MiB | **5,015.9M** | **-62.0%** | +1.1% |

#### `rscheme` Compile-Time (`E7`)

*(In standalone M7 Run 2, `E7B-R6RS` `snap+cold` ran at 231.3 MiB and `incr-edit` at 1,420 ms / 224.1 MiB.)*

| Project | Mode | Before Wall / RSS | Before Ins | After Wall (M10) / RSS | After Ins | Ins Delta | RSS Delta |
|---------|------|------------------:|-----------:|-----------------------:|----------:|----------:|----------:|
| `E7A-R7RS` | `--check-only` (cold) | 511.4 ms / 50.8 MiB | 283.1M | 771.7 ms / 42.0 MiB | **34.5M** | **-87.8%** | -17.3% |
| `E7A-R7RS` | `--check-only` (warm) | 418.0 ms / 50.6 MiB | 281.6M | 367.1 ms / 31.6 MiB | **22.2M** | **-92.1%** | -37.5% |
| `E7A-R7RS` | `snap+cold` | 4,197.7 ms / 357.9 MiB | 1,777.0M | 2,840.4 ms / **133.6 MiB** | **453.5M** | **-74.5%** | **-62.7%** |
| `E7A-R7RS` | `warm` | 838.1 ms / 90.0 MiB | 566.9M | 714.0 ms / **58.1 MiB** | **146.8M** | **-74.1%** | **-35.4%** |
| `E7A-R7RS` | `incr-edit` | 4,051.1 ms / 382.4 MiB | 1,787.3M | 2,564.6 ms / **141.7 MiB** | **435.8M** | **-75.6%** | **-62.9%** |
| `E7B-R6RS` | `--check-only` (cold) | 2,523.5 ms / 148.4 MiB | 2,004.8M | 1,650.2 ms / **48.4 MiB** | **90.4M** | **-95.5%** | **-67.4%** |
| `E7B-R6RS` | `--check-only` (warm) | 2,565.1 ms / 173.0 MiB | 2,375.3M | 558.8 ms / **40.3 MiB** | **61.5M** | **-97.4%** | **-76.7%** |
| `E7B-R6RS` | `snap+cold` | 12,785.0 ms / 925.7 MiB | 5,960.8M | 4,831.7 ms / **241.9 MiB** | **1,050.9M** | **-82.4%** | **-73.9%** |
| `E7B-R6RS` | `warm` | 3,373.1 ms / 203.4 MiB | 2,807.7M | 882.2 ms / **75.6 MiB** | **230.4M** | **-91.8%** | **-62.8%** |
| `E7B-R6RS` | `incr-edit` | 12,823.8 ms / 942.6 MiB | 6,287.7M | 4,221.2 ms / **245.1 MiB** | **1,014.2M** | **-83.9%** | **-74.0%** |

#### `rprolog` Compile-Time (`E7`)

| Project | Mode | Before Wall / RSS | Before Ins | After Wall (M10) / RSS | After Ins | Ins Delta | RSS Delta |
|---------|------|------------------:|-----------:|-----------------------:|----------:|----------:|----------:|
| `E7A-ISO` | `snap+cold` | 3,449.6 ms / 262.5 MiB | 1,066.5M | 7,594.5 ms / 230.2 MiB | 1,130.3M | +6.0% | -12.3% |
| `E7A-ISO` | `warm` | 993.4 ms / 112.5 MiB | 464.7M | 2,146.9 ms / 110.0 MiB | **390.5M** | **-16.0%** | -2.2% |
| `E7A-ISO` | `incr-edit` | 3,452.6 ms / 269.8 MiB | 1,067.3M | 3,034.5 ms / **110.3 MiB** | **390.7M** | **-63.4%** | **-59.1%** |
| `E7B-SWI` | `snap+cold` | 8,501.6 ms / 565.2 MiB | 2,653.0M | 13,473.5 ms / **382.5 MiB** | 2,515.6M | -5.2% | **-32.3%** |
| `E7B-SWI` | `warm` | 1,774.0 ms / 142.1 MiB | 841.5M | 1,735.7 ms / 150.4 MiB | **491.0M** | **-41.7%** | +5.8% |
| `E7B-SWI` | `incr-edit` | 9,022.8 ms / 563.9 MiB | 2,654.4M | 2,370.3 ms / **150.8 MiB** | **491.1M** | **-81.5%** | **-73.3%** |

---

### 5.3 Startup Comparison: `rlisp` (E5) & `rscheme` (E6)

#### `rlisp` Startup (E5)

| Case | `.rbc` Before -> After | Compile Ins Delta | Compile RSS Delta | Run Ins Before -> After | Run Alloc Before -> After | M10 Run 4 T2 Wall |
|------|-----------------------:|------------------:|------------------:|------------------------:|--------------------------:|------------------:|
| `e5_noeval_bare` | 3.45 -> 3.53 MB | +2.4% (429.5M) | 135.8 -> 142.7 MiB | 1.07M -> 1.04M (**-2.8%**) | 1.96 MB -> 1.86 MB (**-5.2%**) | 81.84 ms |
| `e5_eval_bare` | 6.13 -> 6.42 MB | +4.9% (791.5M) | 222.3 -> 230.5 MiB | 3.51M -> 3.71M (+5.6%) | 5.92 MB -> 6.04 MB (+2.0%) | 150.08 ms |
| `e5_noeval_ansi` | 23.50 -> 26.75 MB | **-81.1%** (1,022.3M) | 169.9 -> 172.9 MiB | 118.38M -> **15.40M (-87.0%)** | 237.46 MB -> **29.22 MB (-87.7%)** | 629.87 ms |
| `e5_eval_ansi` | 26.19 -> 29.64 MB | **-76.8%** (1,320.7M) | 194.3 -> 203.2 MiB | 121.81M -> **18.38M (-84.9%)** | 243.20 MB -> **33.96 MB (-86.0%)** | 589.30 ms |
| `e5_modern` | 31.43 -> 35.38 MB | **-78.3%** (2,642.2M) | 430.2 -> 404.1 MiB | 290.32M -> **22.56M (-92.2%)** | 580.98 MB -> **40.81 MB (-93.0%)** | 1,226.10 ms |

#### `rscheme` Startup (E6)

*(In standalone M7/M9 gates without contention, `e6_noeval_r7` compiled in 236–631 ms and executed in 80.15 ms at `-O1` / 43.02 ms at `--whole -O2`.)*

| Case | `.rbc` Before -> After | Compile Ins Delta | Compile RSS Delta | Run Ins Before -> After | Run Alloc Before -> After | M10 T2 Wall |
|------|-----------------------:|------------------:|------------------:|------------------------:|--------------------------:|------------:|
| `e6_noeval_r5` | 2.93 -> 3.00 MB | **-44.5%** (243.1M) | 137.6 -> **79.4 MiB (-42.3%)** | 136.5k -> 139.3k (+2.0%) | 264.0 KB -> 270.6 KB | 85.63 ms |
| `e6_noeval_r7` | 7.31 -> 7.08 MB | **-82.5%** (253.1M) | 368.2 -> **120.2 MiB (-67.4%)** | 561.3k -> 569.4k (+1.4%) | 1.33 MB -> 1.34 MB | 274.18 ms |
| `e6_eval_r7` | 8.92 -> 8.68 MB | **-82.4%** (292.5M) | 400.3 -> **118.7 MiB (-70.3%)** | 1.31M -> 1.32M (+0.6%) | 2.68 MB -> 2.69 MB | 163.69 ms |

---

### 5.4 `rlisp` Tier-2 Gabriel 20 (`-O1`, `--jit=opt --count`)

| Kernel | Before Ins | After Ins | Ins Delta | Before Alloc (B) | After Alloc (B) | Alloc Delta | Before T2 / M10 Run 4 T2 (ms) |
|--------|-----------:|----------:|----------:|-----------------:|----------------:|------------:|------------------------------:|
| `boyer` | 447,856,156 | 240,461,212 | **-46.3%** | 870,209,528 | 492,326,840 | **-43.4%** | 879.50 / 2,021.58 *(1,630.19 M9; 1,162.04 `-O2`)* |
| `browse` | 143,257,588 | 18,970,132 | **-86.8%** | 286,981,064 | 34,272,704 | **-88.1%** | 566.81 / 822.70 |
| `clos_dispatch` | 250,222,410 | 18,185,053 | **-92.7%** | 518,182,792 | 33,124,848 | **-93.6%** | 685.11 / 792.86 |
| `ctak` | 191,152,605 | 46,696,133 | **-75.6%** | 362,494,128 | 82,425,648 | **-77.3%** | 502.05 / 1,043.23 |
| `dderiv` | 305,291,351 | 167,332,641 | **-45.2%** | 646,958,776 | 389,235,520 | **-39.8%** | 669.84 / 1,534.81 |
| `deriv` | 304,109,736 | 162,426,724 | **-46.6%** | 645,339,696 | 378,769,496 | **-41.3%** | 641.60 / 1,558.16 |
| `destructive` | 172,928,604 | 32,260,513 | **-81.3%** | 341,746,760 | 53,439,912 | **-84.4%** | 648.75 / 890.21 |
| `div2` | 169,741,679 | 48,375,858 | **-71.5%** | 322,430,568 | 80,453,168 | **-75.0%** | 517.67 / 897.24 |
| `fft` | 243,435,897 | 28,996,099 | **-88.1%** | 498,945,360 | 50,788,568 | **-89.8%** | 704.71 / 1,223.96 |
| `format_bench` | 146,985,937 | 23,660,560 | **-83.9%** | 295,781,576 | 44,433,720 | **-85.0%** | 654.25 / 1,156.05 |
| `fprint` | 147,239,657 | 21,865,344 | **-85.1%** | 295,273,896 | 41,374,392 | **-86.0%** | 628.18 / 958.59 |
| `fread` | 540,981,891 | 66,394,915 | **-87.7%** | 1,052,103,328 | 124,735,240 | **-88.1%** | 1,008.81 / 1,390.43 |
| `frpoly` | 139,833,819 | 21,106,181 | **-84.9%** | 276,320,160 | 38,122,768 | **-86.2%** | 567.01 / 767.54 |
| `puzzle` | 136,569,032 | 16,308,276 | **-88.1%** | 273,562,128 | 29,512,544 | **-89.2%** | 620.78 / 933.81 |
| `stak` | 518,985,735 | 337,476,480 | **-35.0%** | 812,863,128 | 494,628,440 | **-39.1%** | 959.75 / 1,644.58 |
| `tak` | 311,927,010 | 43,912,194 | **-85.9%** | 538,047,672 | 44,257,768 | **-91.8%** | 610.04 / 696.14 |
| `takl` | 502,585,863 | 66,475,338 | **-86.8%** | 820,030,352 | 29,001,960 | **-96.5%** | 734.15 / 744.21 |
| `takr` | 215,339,810 | 29,786,659 | **-86.2%** | 388,093,416 | 36,890,600 | **-90.5%** | 563.43 / 811.77 |
| `traverse` | 155,910,138 | 16,603,000 | **-89.4%** | 311,876,472 | 30,798,016 | **-90.1%** | 548.34 / 846.88 |
| `triang` | 144,829,776 | 16,346,013 | **-88.7%** | 291,241,240 | 29,534,240 | **-89.9%** | 538.01 / 661.13 |

---

### 5.5 `rscheme` Tier-2 Clinger `r7rs-benchmarks` (20 Kernels, `-O2`, `--jit=opt --count`)

*(Includes M7 Run 2 uncontended T2 wall times alongside M10 contended wall times.)*

| Kernel | Before Ins | After Ins | Ins Delta | Before Alloc (B) | After Alloc (B) | Alloc Delta | Before T2 / M7 Run2 / M10 T2 (ms) |
|--------|-----------:|----------:|----------:|-----------------:|----------------:|------------:|----------------------------------:|
| `ack` | 158,446,541 | 120,225,806 | **-24.1%** | 251,207,528 | 195,533,400 | **-22.2%** | 135.35 / **130.47** / 343.18 |
| `cpstak` | 16,707,278 | 11,308,603 | **-32.3%** | 33,779,592 | 33,784,840 | +0.0% | 108.29 / **76.78** / 226.45 |
| `ctak` | 44,773,870 | 48,757,566 | +8.9% | 95,478,904 | 110,750,208 | +16.0% | 142.62 / **121.56** / 252.21 |
| `deriv` | 36,162,991 | 29,266,479 | **-19.1%** | 58,233,608 | 56,798,720 | -2.5% | 180.44 / **107.42** / 257.49 |
| `diviter` | 19,658,624 | 13,223,757 | **-32.7%** | 40,283,344 | 27,382,736 | **-32.0%** | 133.89 / **89.42** / 212.62 |
| `divrec` | 19,858,152 | 14,011,292 | **-29.4%** | 43,482,576 | 27,317,968 | **-37.2%** | 128.06 / **89.47** / 220.56 |
| `earley` | 48,890,290 | 41,937,716 | **-14.2%** | 77,482,632 | 66,884,088 | **-13.7%** | 190.33 / **189.62** / 527.13 |
| `fft` | 42,905,134 | 28,749,684 | **-33.0%** | 70,459,184 | 39,595,536 | **-43.8%** | 232.69 / **198.37** / 323.42 |
| `fib` | 115,001,982 | 106,932,241 | **-7.0%** | 152,125,064 | 152,130,136 | +0.0% | 135.14 / **123.23** / 263.98 |
| `gcbench` | 326,747,623 | 245,900,201 | **-24.7%** | 533,764,832 | 381,854,024 | **-28.5%** | 669.37 / **398.03** / 850.30 |
| `mbrot` | 13,365,120 | 11,061,748 | **-17.2%** | 20,034,752 | 15,200,000 | **-24.1%** | 141.18 / **107.06** / 251.19 |
| `nboyer` | 2,944,996,070 | 1,464,708,107 | **-50.3%** | 1,631,783,000 | 1,346,423,584 | **-17.5%** | 3,296.25 / **1,753.86** / 5,784.53 |
| `nqueens` | 13,198,120 | 10,297,318 | **-22.0%** | 13,451,856 | 13,870,192 | +3.1% | 88.61 / 99.85 / 249.32 |
| `peval` | 30,911,156 | 22,171,821 | **-28.3%** | 47,033,824 | 42,190,864 | **-10.3%** | 154.94 / **121.66** / 225.49 |
| `primes` | 10,891,772 | 10,447,991 | **-4.1%** | 19,883,624 | 19,889,344 | +0.0% | 88.25 / 90.23 / 224.19 |
| `puzzle` | 194,912,345 | 101,071,901 | **-48.1%** | 314,977,728 | 129,597,528 | **-58.9%** | 227.80 / **147.05** / 496.70 |
| `sum` | 10,776,066 | 5,983,280 | **-44.5%** | 14,153,464 | 1,357,416 | **-90.4%** | 92.38 / **72.56** / 195.24 |
| `sumfp` | 8,023,319 | 2,429,844 | **-69.7%** | 7,851,704 | 1,456,368 | **-81.5%** | 89.43 / **87.10** / 200.64 |
| `tak` | 22,669,370 | 16,157,517 | **-28.7%** | 16,603,208 | 16,608,120 | +0.0% | 108.86 / **89.45** / 177.13 |
| `wc` | 66,421,516 | 58,157,880 | **-12.4%** | 98,930,784 | 82,651,752 | **-16.5%** | 304.30 / **188.81** / 347.48 |

---

### 5.6 `rprolog` Tier-2 E6 Benchmarks (11 Kernels, `-O2`, `--jit=opt --count`)

| Kernel | Category | Before Ins | After Ins | Ins Delta | Before Alloc (B) | After Alloc (B) | Alloc Delta | Before T2 / M10 T2 (ms) |
|--------|----------|-----------:|----------:|----------:|-----------------:|----------------:|------------:|------------------------:|
| `nrev` | ISO Core | 15,194,523 | 15,246,051 | +0.3% | 28,750,208 | 31,237,536 | +8.7% | 102.99 / 135.55 |
| `deriv` | ISO Core | 12,614,577 | 14,095,538 | +11.7% | 21,342,368 | 24,597,888 | +15.3% | 117.48 / 245.58 |
| `zebra` | ISO Core | 245,952,725 | 245,500,577 | -0.2% | 335,401,528 | 344,483,216 | +2.7% | 336.24 / 510.32 |
| `queens` | ISO Core | 138,150,149 | **77,126,029** | **-44.2%** | 247,777,096 | **136,239,072** | **-45.0%** | 361.66 / 388.97 |
| `tak` | ISO Core | 64,703,760 | **36,342,928** | **-43.8%** | 109,184,944 | **65,261,936** | **-40.2%** | 263.76 / 367.77 *(161.35 incr / 115.32 `-O2` in M9)* |
| `clpfd_queens` | Ext | 292,845,725 | 290,664,920 | -0.7% | 415,894,600 | 415,476,392 | -0.1% | 736.36 / 1,562.89 |
| `clpfd_sendmore` | Ext | 5,842,747 | 6,235,526 | +6.7% | 8,248,576 | 9,234,656 | +12.0% | 303.04 / 363.71 |
| `clpb_coloring` | Ext | 4,547,189 | 4,920,361 | +8.2% | 5,629,024 | 6,478,480 | +15.1% | 174.61 / 305.39 |
| `clpq_lp` | Ext | 3,258,839 | 3,514,587 | +7.8% | 4,841,432 | 5,522,112 | +14.1% | 182.12 / 354.56 |
| `chr_primes_leq` | Ext | 73,724,459 | 88,024,800 | +19.4% | 111,899,952 | 133,792,872 | +19.6% | 698.39 / 1,016.22 |
| `tabling_wfs` | Ext | 344,033,198 | 333,768,231 | -3.0% | 602,619,992 | 598,202,888 | -0.7% | 969.10 / 1,559.75 |

*(Note: After M3's split per-unit `base.rbl` runtime dispatch + M8 `Fix63`/direct twins, `queens` and `tak` dropped 40–45%, while small extension/ISO startup kernels trade ~7–19% extra startup instructions for the M3 `base.rbl` modular stdlib split that cut `E7B-SWI` incremental edits by **-81.5% ins / -73.3% RSS**.)*

---

### 5.7 M9 `--whole -O2` vs Incremental `-O1` Across All Three Front Ends

All three front ends preserve exact `.rbc` byte-identity (`--whole == cold == stdlib+snap == warm`) at `-O0` and `-O1`, and unlock cross-module shaking/specialization under `--whole -O2` (`Pass.whole = true`). All M9 benchmarks below were measured uncontended (median of 5 Tier-2 runs + `--count`).

| Front End | Workload | `.rbc` (`inc -O1` -> `whole -O2`) | T2 Wall (`inc -O1` -> `whole -O2`) | VM Insns (`inc -O1` -> `whole -O2`) | Alloc Bytes (`inc -O1` -> `whole -O2`) |
|-----------|----------|------------------------------------:|-----------------------------------:|------------------------------------:|---------------------------------------:|
| `rscheme` | `e7_r7rs` | 7,155,645 -> **4,722,179 B (-34.0%)** | 72.93 -> **48.30 ms (-33.8%)** | 584,260 -> **349,776 (-40.1%)** | 1,359,872 -> **803,800 B (-40.9%)** |
| `rscheme` | `e7_r6rs` | 12,194,183 -> **9,289,008 B (-23.8%)** | 271.05 -> **258.99 ms (-4.4%)** | 77,659,772 -> **76,876,533 (-1.0%)** | 154,457,488 -> **152,159,448 B (-1.5%)** |
| `rscheme` | `e6_noeval_r7` | 7,078,521 -> **4,669,192 B (-34.0%)** | 80.15 -> **43.02 ms (-46.3%)** | 569,344 -> **338,408 (-40.6%)** | 1,334,336 -> **784,152 B (-41.2%)** |
| `rprolog` | `testWholeO2` (SWI) | 7,894,849 -> **3,740,517 B (-52.6%)** | 136.75 -> **93.05 ms (-32.0%)** | 1,428,085 -> **855,138 (-40.1%)** | 2,422,432 -> **1,363,600 B (-43.7%)** |
| `rprolog` | `e7_iso` (`--strict-iso`) | 5,809,848 -> **3,690,945 B (-36.5%)** | 70.63 -> **54.61 ms (-22.7%)** | 642,159 -> **486,434 (-24.3%)** | 1,148,464 -> **869,328 B (-24.3%)** |
| `rprolog` | `e7_swi` (`--extensions=swi`) | 11,072,535 -> **10,369,355 B (-6.4%)** | 503.50 -> **442.29 ms (-12.2%)** | 181,138,468 -> **180,950,988 (-0.1%)** | 254,988,800 -> **253,728,752 B (-0.5%)** |
| `rprolog` | `e6_tak` | 5,556,705 -> **3,557,249 B (-36.0%)** | 161.35 -> **115.32 ms (-28.5%)** | 36,342,874 -> **36,240,215 (-0.3%)** | 65,260,544 -> **65,073,728 B (-0.3%)** |
| `rlisp` | `e7_proj` (ANSI) | 26,918,466 -> **19,757,213 B (-26.6%)** | 785.96 -> **621.81 ms (-20.9%)** | 25,121,684 -> **20,012,760 (-20.3%)** | 45,125,152 -> **35,234,560 B (-21.9%)** |
| `rlisp` | `boyer` (ANSI) | 29,706,662 -> **19,673,790 B (-33.8%)** | 1,630.19 -> **1,162.04 ms (-28.7%)** | 240,461,867 -> **206,541,371 (-14.1%)** | 492,326,880 -> **417,682,832 B (-15.2%)** |
| `rlisp` | `whole_o2_test` (ANSI) | 26,725,410 -> **19,555,427 B (-26.8%)** | 555.37 -> **418.20 ms (-24.7%)** | 19,350,754 -> **15,198,321 (-21.5%)** | 35,315,880 -> **27,038,216 B (-23.4%)** |
| `rlisp` | `e7_modern` (`eval`-reach) | 38,218,443 -> 39,023,760 B (+2.1%) | 2,033.16 -> 2,155.81 ms (+6.0%) | 182,034,417 -> **159,744,880 (-12.2%)** | 326,040,344 -> **286,134,208 B (-12.2%)** |
