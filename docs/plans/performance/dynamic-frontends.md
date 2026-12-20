# Dynamic Language Front-End Optimization Roadmap (`rscheme`, `rlisp`, `rprolog`)

> **Status:** In progress (baseline commit `74e5f1bd76`, 2026-12-20)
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

*(To be populated in M10 after all milestones M1–M9 complete.)*
