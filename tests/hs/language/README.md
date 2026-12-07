# A module's language

The tests of rhc's record of each module's edition and features (the haskell2010 roadmap's M4, *Tracking language
settings*; [docs/rhc.md](../../../docs/rhc.md), *A module's language*), run by `hs/language/*`
(`tests/runner/hslanguage.sml`; [docs/testing.md](../../../docs/testing.md), *A module's language*).

`cases/NAME` is a program and `cmd`, the arguments of `bin/rhc`, the program's root among them; `expected` is what it
prints, a unit at a time and `--whole` alike, at level 2: standard output, standard error, `status N`.

| Cases | What they show |
|---|---|
| `npk-*` | n+k patterns: Haskell 98's, off in Haskell 2010 by `-XHaskell2010` or a pragma, back by `NPlusKPatterns`, off in 98 by `-XNoNPlusKPatterns`; a module of 98 reads no other name of its header (`npk-98rule`); a module's own `Haskell98` beats the command line's edition, the command line's steps kept (`npk-pragma98*`) |
| `relaxed-*` | 4.5.1's example: refused in 98 (R21), accepted under Haskell 2010 or `-XRelaxedPolyRec`, and not by a pragma of a module of 98 |
| `mixed`, `cycle-*` | modules of both editions in one program, and in one recursive unit: only the bindings of the 98 module refused (`cycle-mixed`); HsLint at level 2 with every signature of such a cycle in scope from the start |
| `literate*` | a pragma read after unlit, and none in commentary |
| `unknown-*` | a name rhc does not know, at the name in a module of 2010, and on the command line |
| `shape-*` | the header's shapes: a lower-case keyword, comments, a pragma over lines, several pragmas, the last edition named, a pragma after `module` (not the header's) |
| `dotted-*` | an import of `Data.Thing` in a module of 2010, refused in one of 98, and read under `--dotted-names` |
| `ext-*` | GHC's names of the haskell2010 roadmap's M19: on by a pragma in a module of 2010 (`ext-pragma-*`) and unread in one of 98 (`ext-98rule`); each on by `-X` and off by the header after it (`ext-off-pragma-*`); on and off by `-X` (`ext-x-off`); NoTraditionalRecordSyntax and NoDatatypeContexts by pragma (`ext-no-pragma-*`), and TraditionalRecordSyntax off and on again by `-X` (`ext-no-x-records`) |
| `mptc-*` | a class of several parameters (the roadmap's M22): used from another module through the store, refused in a module of 2010 without MultiParamTypeClasses, used at too few types, and a method whose type leaves out a parameter |
| `flexible-*`, `contexts-off` | instances at types other than a constructor at distinct variables (FlexibleInstances) and an assertion on such a type (FlexibleContexts), each refused without its name |
| `synonym-*` | an instance at a type synonym under `-XTypeSynonymInstances`, refused in 98 without it |
| `overlap-*` | overlapping instances: the most specific chosen where the pragmas allow, every instance both overlapping and overlappable under `-XOverlappingInstances`, and a use two instances match, neither the more specific, refused |
| `undecidable-*` | an instance's context no smaller than its head, refused without UndecidableInstances |
| `constrained-*` | a method's context on its class's variable, refused without ConstrainedClassMethods |
| `fundeps-*` | functional dependencies (the roadmap's M23): mtl's classes, MonadRWS and their lifting instances (`mtl`), E12's Collection (`collection`), at GHC's output; a class with dependencies used from another module through the store (`units`); an instance's context with a variable the context's dependencies determine (`determined`); refused: the name off (`off`), each condition of D35 by name (`coverage`, `mul`, `full`, `overlap`, `consistency`), improvement from a given (`given`), and `cls.inst.ctx.vars`'s program, its message under the name (`ctx-vars`) |
| `forall-*`, `stv-*`, `tyapp*`, `ambiguous-*`, `isigs*` | the roadmap's M24: X1's `forall.hs` as the Report reads it, `forall` a type variable (`forall-2010`), and refused under ExplicitForAll (`forall-on`); `forall` in signatures, local and in an expression's, and a variable it does not bind refused (`forall-sigs`, `forall-scope`); X1's `stv.hs`, its meaning changed only under ScopedTypeVariables (`stv-off`, `stv-on`), and a signature's, a pattern's and a class's variables in scope (`stv-scoped`); type arguments in the order a signature writes (`tyapp`), through the store from another module (`tyapp-units`), and refused for a value of a module of 98, one without a signature, and without the name (`tyapp-98`, `tyapp-inferred`, `tyapp-off`); a method whose type does not mention its class's variable, refused without AllowAmbiguousTypes (`ambiguous-*`); an instance's signatures, one more general than the method's type refused, and the name off (`isigs*`) |

The edit test's programs are written in the runner itself (`HsLanguageJobs.programs`).
