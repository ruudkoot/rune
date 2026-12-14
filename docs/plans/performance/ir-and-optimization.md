- this is a draft roadmap to redesign/complete the intermediate representation in rune and rhc
  - review this roadmap critically, carefully and object where you disagree
  - during the rhc/haskell98 we found it necessary to build and tune several variants of optimization passes and runtime mechanisms before deciding on the final version to take. we can assume this appraoch here from the outset: drafting this roadmap means planning all the variants that will need to be build and tuned during the implementation phase following roadmap creation. during roadmap creation you should also run experiments/simulations/benchmarks to constrain the design space to viable candidates.
- this roadmap is large and has several deliverable
  - a reconsideration of all the intermediate representations in both rune and rhc in light of the optimization passes that we want to run
  - addition of all optimization passes required to have rune and rhc generate best-in-class code with best-in-class performance
  - addition of a state-of-the-art native code generation back-end in addition to the current jit compiler
- for the intermediate representations
  - consider the pipelines of existing functional compilers and the literature to identify candidate ir pipelines that will need to be build and 
  - on tricky aspect during optimization passes are effects. consider if we should move from typed intermediate representations to IRs with a type-and-effect system
  - do consider that many compiler may have chosen their IRs relatively early in development and then been frozen. ruen does not necessarily want to emulate any one compiler. we want to find the most optimal pipeline and use that.
  - you should consider separate pipelines/irs/optimizations for the separate and whole-program compilation modes so whole program compilation can produce the fastest possible code. and what the common prefix can be in that case. we may even need separte pipelines for the native and jit targets
- research the other implemenations and literature for the optimization passes we should have at each level
  - higher-level passes at the higher-level irs (subexpression elimination, dead code elimination, expression simplification, strictness, rewrite rules, data flow analysis, control-flow analysis, partial evalaution, etc.)
  - also low-level passes like register allocation, data flow, control flow, vectorization, peephole optimziation, instruction selection, etc. at the low-level irs / machine code generation
  - some optimization passes are complex enough that they are better done as their own roadmap with literature analysis, comparison of implementatios, benchmarking/simulation and tuning. be honest about this. e.g propose to do a basic version now to and the state-of-the-art version as a separate roadmap. the most important part of this roadmap is to get the intermediate representation pipeline right so we can do all the state-of-the-art optimization with them.
  - we should measure the cost/benefit of each optimization pass to determing if they go in O1/O2/O3
    - O1: low cost / high gain
    - O2: balanced cost / gain
    - O3: high cost / low gain
- for native code generation please implement all the required machinery (assembly, linking, object file format) as rune/sml97 libraries under lib. no external dependencies.
- use the sml and nofib benchmarks as well as compilation of rune, mlton, and hol4 to identify where rune and rhc are still lacking compared to the other sml compilers and ghc (e.g. by analyzing and comparing the generated intermediate represenations)
- please perform a thorough literature review and review of current state-of-the-art implemenations and their intermediate representation pipelines and passes. suggestions to consider are:
  - mlton
  - ocaml 5 and flambda2
  - ghc and grin
  - llvm
  - gcc
  - some implementations available at /home/ruud/reference
- future plan to take into account (but not part of this roadmap)
  - rune is currently strict sml97. we will move this to rml: ML compiler with standard ml '97 and ocaml language modes
  - rune will diverge from strict sml97 and incorporate soem successor ml and haskell language features (rank-n types, higher-kinded types, existential types, lazyness annotations)
  - we will add a coq/lean compiler to prototype dependent types and may extend rune itself with dependent types after the rune/rml split

---

## Scheme (`rscheme`) Optimization Wishlist (from `E5`–`E7` & Clinger `r7rs-benchmarks`)

Empirical measurements across `rscheme` experiments `E1`–`E7` and the 20-kernel Clinger `r7rs-benchmarks` suite (see [scheme.md](../language/scheme.md) and [`tests/scm/experiments/results_e5_e7.txt`](../../../tests/scm/experiments/results_e5_e7.txt); zero changes made to `Mid`, `Low`, `src/isa/`, or `runtime/` in the `rscheme` roadmap) isolate six high-leverage `Mid` / `Lower` / `Regs` / runtime upgrades that directly close the remaining gap to native Chez Scheme while benefiting SML97, `rhc`, and `rprolog`:

1. **Immediate sub-tagging and `Fix`/`Flo`/`Char` unboxing across `ScmVal` (`Rep`, `Lower`, `LowShapes`, `masm.c`):**
   - *Observed bottleneck:* Every arithmetic and character step currently allocates heap-boxed `ScmVal` constructors (`Fix of int`, `Flo of real`, `Char of int`), and `ScmToMid` falls back to `ScmNum` support calls for flonum ops. In `r7rs-benchmarks`, integer `sum` allocates **14.15 MB** (`852k` objects, `163.01 ms`), whereas identical `sumfp` allocates **203.07 MB** (`10.26M` objects, `525.69 ms` — **14.4x** more bytes); `mbrot` allocates **432.25 MB** (`21.44M` objects, `541.10 ms`) and `wc` allocates **99.01 MB** (`4.16M` objects, `495.43 ms`) mostly on `Char`/`Fix`/`Flo` wrappers.
   - *Target upgrade:* 63-bit tagged immediate representations (`Fix`, `Char`, `Bool`, `Nil`, `Void`, `Eof`) invisible to GC plus scalar-unboxed `real` (`Flo`) in loops and specialized inline flonum fast paths.
2. **Contification (`Fluet & Weeks 2001`) and recursive join points (`JoinRec`) in `Mid` + loop back-edge live ranges (`Regs`, `Stack`):**
   - *Observed bottleneck:* In `E5`, forcing full CPS (`e5_numeric_cps`) vs. selective direct-style (`e5_numeric`) increases Tier-2 wall time **4.53x** (`134.32 ms → 608.58 ms`), instructions **5.31x** (`145.8M → 773.9M`), and heap bytes **6.48x** (`167.4 MB → 1,085.5 MB`). Moreover, forward-only `Mid.Join` forces named-`let` loops (`sum`, `mbrot`, `fft`, `earley`) into tail `App` function calls rather than tight register loops.
   - *Target upgrade:* Contification of non-escaping CPS continuations into `Mid.Join` plus backward-edge `JoinRec` with loop-aware register allocation in `Regs`/`Stack`.
3. **Multi-value unboxed register returns, `MultiVal` elimination, and checked direct-style returns (`Mid`, `Lower`, `Link`):**
   - *Observed bottleneck:* Unfused `values`/`call-with-values` allocates `MultiVal` vectors (`E3` showed **3.49x** wall and **-62.3%** byte savings when `ScmOpt` fuses them), and fallible direct-style `cont_free` procedures (`D19`) poll global `errFlag : bool ref` on every return to preserve `with-exception-handler` dynamic extent.
   - *Target upgrade:* Unboxed multi-register returns `(v0, v1, ...)` and `(ok_tag, val)` across `Mid` and `Link` unit boundaries, eliminating `MultiVal` heap vectors and `errFlag` ref traffic.
4. **Scheme closure environment flattening and known-call `Proc0..4` unwrapping in `Mid` (`Simplify`, `Uncurry`, `Lower`):**
   - *Observed bottleneck:* Closure-heavy higher-order kernels (`e5_hof`: `58.2M` ins / `90.7 MB`, `peval`: `47.0 MB`, `nboyer`: `3.62B` ins / `1.63 GB`) pass values through `Proc0..Proc4`/`ProcN`/`CaseLam` wrappers with repeated tag checks even when call targets or environment shapes are statically known across `map`/`fold`/CPS-continuation helpers.
   - *Target upgrade:* Closure-environment flattening, known-call `Proc0..4` unwrapping, and worker/wrapper splitting across `Mid` (`Workers`/`Simplify`).
5. **Escape-analyzed scalar replacement, effect/alias annotations, and tail-position primitive fusion (`Mid`, `Lower`):**
   - *Observed bottleneck:* `Pair` uses two mutable `ref` cells (`ref_new` x 2 per `cons`), and `ScmToMid` re-checks `tagPair`/`tagFix`/`tagVec` on every `car`/`cdr`/`+`/`vector-ref` (`nboyer` **1.63 GB / 59.8M objs**, `gcbench` **533.8 MB / 21.5M objs**, `puzzle` **315.0 MB**), while `if (< y x)` materializes `Bool` globals before branching.
   - *Target upgrade:* Effect/alias tracking in `Mid` to hoist/CSE redundant tag & bounds checks, scalar-replace non-escaping pairs/boxes, and fuse tail-position predicate comparisons directly into conditional branches.
6. **Binary `Pickle` unit IR codecs and per-unit `.rbu` lowering (`UnitStore`, `MidCodec`):**
   - *Observed bottleneck:* In `E7`, warm link-memo builds cut compile wall time **5.83x–10.09x** (`E7A-R7RS` `14.71 s → 2.52 s`, `E7B-R6RS` `40.41 s → 4.00 s`) and peak RSS **3.67x–4.36x**, but on any link miss (`snapshot+cold` or single-file `incr` edit), monolithic `ScmToMid` + `Regs.alloc` over the full transitive `(rnrs ...)` unit graph still consumes **16.01–31.31 s**, **10.0B+ instructions**, and **858.7–957.4 MiB RSS**.
   - *Target upgrade:* Binary `Pickle` serialization for cached unit IRs plus per-unit `.rbu` lowering via `Link.unitCode` so incremental builds only re-lower the modified Scheme library unit.
