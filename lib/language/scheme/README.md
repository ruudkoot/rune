# Scheme front end, core IR, hygienic expander, and runtime support

<!-- Area: Compiler and languages -->

This library is the front end, core intermediate representation, Flatt
sets-of-scopes hygienic macro expander, and runtime support layer of `rscheme`,
the multi-standard Scheme compiler and interpreter planned in
`docs/plans/language/scheme.md`. Rune alone builds it (decision D17, matching
`rhc` and `rprolog`).

The syntax layer (`syntax/syntax.build`, M4) implements UTF-8 lexing,
reading, and cycle-aware printing across IEEE 1178-1990, R4RS, R5RS, R6RS,
and R7RS-small over `lib/unicode`, `lib/rational`, and `lib/math/float`: `ScmSource`,
`ScmDialect`, `ScmDatum`, `ScmLexer`, `ScmReader` (with `#n=`/`#n#` datum
labels and Clinger decimal float conversion), and `ScmPrint` (`write`,
`write-shared`, `write-simple`, `display`).

The core layer (`core/core.build`, M6) defines the `ScmCore` intermediate
representation, the Waddell–Sarkar–Dybvig `letrec*`/`letrec` fixer
(`ScmLetrec`), assignment conversion (`ScmAssignConv`), lossless S-expression
codec (`ScmCoreText`), static phase validator (`ScmCoreLint`), and CPS
reference interpreter (`ScmInterp`) with O(1) tail recursion, multi-shot
`call/cc`, `dynamic-wind`, `values`/`call-with-values`,
`with-exception-handler`/`raise`/`raise-continuable`, and a bounded 64-entry
tail-call trace ring.

The expansion layer (`expand/expand.build`, M5) implements Flatt
sets-of-scopes hygiene (`ScmScopes`, `ScmSyntaxObj`), R4RS/R5RS/R7RS
`syntax-rules` and full R6RS `syntax-case` (`ScmExpand`) with strict explicit
phasing by default and opt-in `--phasing=implicit`, and static post-expansion
validation (`ScmExpandLint`).

The runtime support layer (`runtime/runtime.build`, M7) provides the shared
`ScmVal` representation, full exact/inexact numeric tower (`ScmNum`),
cycle-safe `equal?` (`ScmEqual`), `dynamic-wind`/exceptions/parameters/promises
(`ScmControl`), unified R6RS/R7RS records and conditions (`ScmRecords`),
binary/textual/custom ports and transcoders (`ScmPorts`), bytevectors
(`ScmBytevec`), GC-safe hash tables (`ScmHashtab`), R6RS enum sets (`ScmEnums`),
primitive dispatch (`ScmPrims`), and the flat monomorphic Mid support ABI
(`ScmSupport`, compiled into `bin/rscheme.support.layer` via
`runtime/support_layer.build`).

The `ScmCore` optimizer (`ScmOpt`), direct `ScmToMid` lowering, and
`ScmSupportAbi` unit linker live under `lower/lower.build` (used directly by
friend build `rscheme.build` alongside `lib/compiler/mid.build`). The roadmap
is `docs/plans/language/scheme.md`.
