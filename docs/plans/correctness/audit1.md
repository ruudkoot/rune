# Roadmap: what the audits found, verified and mended

The owner's brief of 2026-12-31, as it was given:

> - this is a brief to verify and fix various points found during audits
>   - ready critically and object where you disagree
> - i may be misrembering but i believe we currently have some runtime casts in rune's sml97 frontend because Mid did not support rank-n polymorphism earlier. e.g. in functor elaboration. these casts should be removed in favour of properly typed elaboration if safer and more performant.
> - an initial exploration for a formal verification roadmap found two classes of issues that should be resolved now:
>   - defects in the compiler: /home/ruud/rune/docs/audit/formal-verification-survey/defects.md
>   - defects in runespec and the definitions: /home/ruud/rune/docs/audit/formal-verification-survey/runespec-export-faults.md - do ensure that rune is sound but no need to fix runespec at this point
> - two audits of the codebase were done. verify and (if applicable) correct the identified issues:
>   - carbon audit: /home/ruud/.gemini/antigravity/worktrees/rune/rune_compiler_audit_report/docs/audit/carbon/audit.md
>   - neon audit:  /home/ruud/.gemini/antigravity/worktrees/rune/rune_compiler_soundness_audit/docs/audit/neon/audit.md
>   - both audit were done before concurrent-runtime was merged to master

This is a list of claims to check before it is a list of things to do. Two audits of the whole tree, Carbon (249 findings and 40
leads) and Neon (232), were made by reading alone: neither built or ran anything, and both read a tree that is 646 commits
older than the master this work starts from (`b128f1313a`, which has the concurrent runtime). A survey for a roadmap of formal
verification ran its five defects of the compiler. So each item gets a verdict with its evidence first, and is mended only where it stands.

[audit1-ledger.tsv](audit1-ledger.tsv) has a row for each distinct defect: the audits' ids, the verdict, what was run or read, and,
where it stands, the commit that mends it and the test that would find it again.

| Verdict | It means |
|---|---|
| *stands* | true of master; mended here, with a regression test |
| *fixed already* | true of what the audit read, no longer of master |
| *refuted* | not true |
| *documented* | a deviation that is written down, and not unsound |
| *declined* | a micro-optimisation or a nit with no program that fails |
| *deferred* | true, and left to the owner or to another roadmap |

## Decided (the owner, 2026-12-31)

* **D1, crafted files: structure only.** The loaders check every offset, length, count, jump, arity and stack bound of a `.rbc`, a unit, a
  `.nat` and an image, and refuse a wrong one with status 2. That tier 2 trusts the types written in a file stays, until
  [vm-verifier.md](vm-verifier.md), and the documentation says so.
* **D2, the casts of functors go,** whatever the speed: structures reach functors as records with types.
* **D3, the scope** has also the slow algorithms, the generator of the FFI, the FFI of Win32 and SDL, and what the audit of the
  libraries left over (`docs/audit/neon-libraries.md`, Section 1).
* **D4, `audit1` is pushed** after each batch that has passed `make check`; the owner merges it.
* **D5, the imperative streams refuse `=`,** as the Basis has them abstract. That they had it was an accident of how they are made, which a
  note then described and a test held (BASIS-SIG-003).
* **D6, the top-level `print` is `TextIO.print`,** its flush at every call included (CARBON-BASIS-010). The documentation says that it is
  slow; a buffered print is left for later (*What is left for later*).
* **D7, the findings that are correct and only slower or larger than they could be** are taken up as well, each measured, after the
  faults of its area (M14): the representations that `Lower` leaves out, the JIT's slow paths and helpers, what a call costs, the loops put
  into one function, the hot paths of the Basis. `rune --serve`, a prototype, is not.

## Where the brief and the audits are not followed

1. **The audits' patches are guidance.** Each mend is made for the code as it is now.
2. **A "critical" that needs a hostile file is hardening,** and comes after wrong code from an ordinary program.
3. **Records with types will hardly be faster.** After `Expand` both forms are ground. What they give is that the lint checks the
   boundary between a functor and its argument, where the audits found three faults of layout.
4. **Some casts stay:** `open_cast`, since the layout there depends on a descriptor that only the run knows; one cast in
   `RuneDynamic`, behind its check of the fingerprint; and `any` itself, which rhc uses.
5. **A deviation that is written down stays,** unless it is unsound.

## The milestones

**M0** set up the work and gave every item its verdict. Then:

| | Work | Main files | Beyond focused tests |
|---|---|---|---|
| **M1** | Type soundness: unifier, value restriction (refuted by M0: see *Progress*), equality of local datatypes, sharing and `where type` | `lib/compiler/elab/{unify,elaborate,sigmatch}.sml` | `check-levels` |
| **M2** | The Definition: `val .. and rec`, rebinding `=`, duplicate constructors, `abstype` fixity, grammar. The runespec faults as programs Rune must judge rightly | `frontend/{lexer,parser_core}.sml`, `elab` | `tests/errors`, `docs/language.md` |
| **M3** | AstLint: the survey's four holes (two are one, in `compareDelta`), its crashes on valid SML, the false `[15 Clos]` error | `elab/astlint.sml` | seeded faults in `tests/runner/tools.sml` |
| **M4** | Middle end: dropped loops, reloadable globals taken as constants (survey 5), refs in loops, stale lifted arities, the 64-argument limit, type-variable capture | `core/{shake,simplify,cse,effects,refs,workers,lift,ty}.sml` | `check-levels`, `check-units` |
| **M5** | Back end: the int-case crash (survey 2), reads hoisted over loops, `RegVerify`, primitives' effects | `backend/{lower,low,regverify}.sml`, `src/isa` | `make isa`, `make templates` |
| **M6** | Cache and driver: configuration hash, import identities, seals and `--allow-prim`, store pruning, analysis engine, `--serve`, Windows paths | `driver/`, `api/`, `src/driver` | `make codecs`, `test-cache-random`, `test-cache-mutants` |
| **M7** | Functor layouts (COMP-FE-004, COMP-CORE-003, COMP-CORE-011), before the records change | `elab/elaborate.sml`, `core/{ty,tomid}.sml` | `--units`, `--functor-budget=0` |
| **M8** | Typed functor records (below) | `core/{translate,expand,midlint}.sml` | `check-units`, bootstrap |
| **M9** | Collector and runtime core: block ends in compaction, CAF tables, stale frames, 32-bit sizes, callbacks | `runtime/`, `runtime/gc` | `test-heap`, `test-stress`, `vm-asan`, `test-tsan`, mutant rows |
| **M10** | Loaders refuse malformed `.rbc`, units, `.nat` and images with status 2; the docs state what is still trusted | `loader.c`, `isa_stack.c`, `isa_regs.c`, `aot.c`, `image.c` | crafted-file suite, `portability` |
| **M11** | JIT and native code: root masks, homes across calls, liveness of `FORCE`, AArch64 compares, object formats, linkers | `runtime/register/jit`, `lib/native`, `lib/binfmt`, `lib/link` | `test-register-jit`, `test-register-native`, `test-windows` |
| **M12** | Basis and system layer: shortest digits (survey 4), rounding, NaN signs, descriptors closed twice, `poll`, equality leaks, `Rune*` structures (`RuneDynamic.cast`) hidden from programs | `lib/basis`, `runtime/sys`, `runtime/prims.c` | `test-basis`, `test-windows` |
| **M13** | FFI: generator, runtime and marshalling; then Win32 and SDL, after reading the active Win32 branches' diffs so that we do not fix the same lines twice | `lib/ffi`, `src/ffi` | the FFI suites |
| **M14** | Slow algorithms, only where a measurement shows the growth; the DAP adapter's bound and list appends | as found | `--count` before and after |
| **M15** | Close: campaign, hosts, documentation, ledger complete, memory updated, worktrees removed | | see Verification |

The order: wrong code, unsoundness and memory corruption from ordinary programs first (M1, M4 to M7, M9), then M8, then the rest.

## What is left for later

* **A buffered print** (D6), under a name of its own: `TextIO.output (TextIO.stdOut, s)` is what there is until then.
* **The full 64 bits of a file's position,** its inode and what else the system counts so (RT-CORE-015), which raise `OS.SysErr` beyond an
  `int`: the full value needs another type in `lib/basis`.
* **`CW_USEDEFAULT` as an `int` of 31 bits** (FFI-020) belongs to the change to that `int`.
* **A new window under an old one's handle** (NEW-ffi-5) belongs to the work on the Win32 back end.

## M8: records with types in place of casts

* **The type of a record** is a tuple of its slots' own types: a polymorphic value is a `Ty.forall`, an exception `Ty.exnCon`, a
  descriptor of a layout `int`, a substructure the type of its own record.
* **A call.** The functor's function stays typed over the names its parameter leaves abstract. What each becomes, which `functor_marker`
  said beside the call, is the one type the function is used at, and `MidLint` checks argument and result under it. Mid needs no
  functions on types for it.
* **A record that is shared** and whose slots are more general than the signature asks for passes through a step that `MidLint` checks slot
  by slot with `Ty.match` and that `Lower` makes no instruction for. It never goes through `any`.
* **Dynamic modules** lose the cast of every slot. One is left, in `RuneDynamic`, behind the fingerprint.
* **What goes:** `toAny` and `fromAny` in `translate.sml`, the folding of casts in `expand.sml`, `functor_cast` and `castBack` in the
  lints, and their lines in `lower.sml`, `src/isa/prims.sml` and the seeded faults.
* **What is measured:** the instructions of `tests/perf`, and of compiling what is made of functors (`compile-funnest*`, MLton's sources).
  The owner is asked before the merge if a compile takes over 10% more.

## Progress

**M0 (2026-12-31).** Eight areas (the front end, the middle end, the back end with native code, the driver, the runtime, the JIT, the Basis
with the system layer, the FFI with the libraries) each read its findings against `b128f1313a` and ran what can run. What it showed first:

* **Neither audit's word is enough, nor is reading.** The value restriction that both call broken (CARBON-FE-002, COMP-FE-001, "critical")
  holds: twenty-three programs against it were refused. The filter of `WM_QUIT` (FFI-019) is as Microsoft documents it, and the audit's
  patch would have been the fault. The other way round, the room for a call into C on Windows (CARBON-JIT-002), taken for mended, is missing.
* **What an ordinary program meets** and no test had: a wrong number from twelve lines of Standard ML at the default level
  (CARBON-CORE-002), a compiled loop that no interrupt ends (RT-JIT-013), four ways to a stale answer of the cache, a read error that
  counts as the end of a file.

**M1 to M7 (2026-12-31).** The front end, the middle end, the back end, the cache and the layouts of functors. Two things were found that no
audit had: what a pass takes for a constant though the program sets it again (a module loaded again, and then a global of Scheme and a
load-time value of Lisp, which the lint of that rule showed), and a small function that lost its copies where one called once went into it.

**M8 (2027-01-01).** Built as planned. Two of its own faults were found before it was merged. A virtual functor applied in the body of
another gave a program, compiled whole, that stopped: the expansion asked a table by numbers that the program no longer had. No test of the
tree had such a functor, and the lead had read the line and passed it; `mod.dynamic.functor_virtual-in-a-body` holds it now. And the table of
types, which a session never emptied, became three times as large: a unit's types leave it once the unit is compiled, which the lint's level
2 checks at every type made or compared.

| Compile | Instructions | Memory |
|---|---|---|
| `tests/perf`, its 17 programs | the same bytes | |
| nested functors, whole | -1.3% to -14.4% | |
| nested functors, in units | -6.0% to -16.8% | |
| MLton, 606 files in units | +2.7% | what lives at the end +0.2% |
| MLton whole, `-O1` and `-O2` | +6.1%, +5.7% | peak +1.0% |

**M9 to M11.** The collectors, the loaders and the JIT with native code. One mend was wrong and is replaced: a program that has both selectors
and suspensions that run again was refused, which valid ones are that are loaded in units; now a selector follows no indirection there.

**M12 to M14.** The Basis, the FFI, and what was only slow. `print` is `TextIO.print` (D6), which costs the compile of a small program 18%
more instructions and a program that reads a file 14 KB of bytecode; reading and writing by characters and lines takes about half of what it
took.

**M15.** The level campaign found what `make check` had passed. One mend had made programs slower: a match of more than some 16,400 rules,
or of a thousand of which one has an or-pattern, was tried rule by rule where it had been one jump, since the count that bounds the
or-patterns' rows also set the budget of the match's tests (`scale/jumps` holds both). `print`, which now waits by itself, had blinded four
mutants of the fibers, whose programs no longer go through it. The rest were lists and checks that had not followed a change: the manifest of
Haskell's Core, the library's layers, the debugger's names of `F.con`, and the mutants of the REPL, whose runs need `--allow-prim`.

## At the close

**What programs meet that they did not before.** `docs/language.md` has each:

* Refused now: a comma before `}`, a bar before the first constructor of a datatype, `*` as the name of a type, a symbol as the name of a
  module; and the library's own `Rune*` structures, but in a file compiled with `--allow-prim`.
* The types that the specification has as a plain `type` have no `=` (CARBON-BASIS-011): an exit status (`OS.Process.isSuccess` asks; MLton
  takes `=`, and its benchmark `fxp` uses it), the slices and substrings, `Unix.proc`, the sockets and their addresses, the directory streams.
* The imperative streams have no `=` either (D5), and a `print` is written at once (D6). In a program with fibers on Windows a fiber waits for
  the write of each.
* A file that is not whole -- bytecode, a unit, native code, an image -- is refused with status 2. What is trusted still is the types
  written in it (D1).
* A frame of the VM's own between a closure and its arguments (`<apply K R>`) is in no trace.
* A position in a file beyond what an `int` holds raises `OS.SysErr` where the program ended.

**For the owner:**

* *A profile of MinGW for the FFI's SDL set* (FFI-002). There is none, and the documentation says so.
* *The reuse of dead code in the JIT* (CARBON-WATCH-JIT-003) stays as it is.
* *Mended without a test that fails before:* four faults of the JIT, two of the driver (COMP-DRV-005, COMP-DRV-008), and in the Basis a file
  that `Runtime.load` left open where it raised, `tmpName`, descriptors without `O_CLOEXEC` and `RuneShow.flat`. Each row says why.
* *Commits that do not compile alone:* cd5f937929 wants 5db0875c82, and 3e960389a8 wants 2a9ff4000f. Take each pair together.
* *CARBON-FE-034* is only partly better.
* *Conflicts to come:* the branches for Win32 have their own `lib/unicode/bidi*.sml`.
* *`writtenAs` and `writeAs` of `tools/codecs`* have no user left.

**What is known and older.** On Poly/ML the checks of the benchmark programs `comp-lab`, `graph500` and `scs`, which are in no level, fail as
they did before. `ffi/sdl/host-projects` needs the compiler that each of six hosts builds, so that a run of one host's suite alone fails it
where all six are installed. Poly/ML's own `Date` takes over ten minutes for each law of `DATE.year`.
