# rscheme

rscheme is a multi-standard Scheme compiler, CPS interpreter, and interactive
REPL/debugger supporting IEEE Std 1178-1990 (`ieee`), R4RS (`r4rs`), R5RS
(`r5rs`), R6RS (`r6rs`, Report plus all 19 standard libraries), and R7RS-small
(`r7rs-small`, the default, all 16 standard libraries), together with an opt-in
18-SRFI bundle gated behind `--ext=...`. It is written in Standard ML and built
by Rune alone (`make rscheme`; `rscheme.build`), following the second-class
compiler design of [rhc](rhc.md) and [rprolog](rprolog.md).

rscheme includes its own built-in interactive Scheme REPL and debugger
(`src/rscheme/repl/`, independent of Rune's SML REPL and LSP server, reusing
`lib/terminal`, `lib/pretty`, and `Color`). It shares Rune's compiler from `Mid`
on (`lib/compiler/mid.build`): Scheme source is lexed, read, macro-expanded with
Flatt's sets-of-scopes expander (`lib/language/scheme/expand`), lowered to
`ScmCore` (`lib/language/scheme/core`), and compiled by `ScmToMid`
(`lib/language/scheme/lower`) directly to `Mid` with **zero changes** to `Mid`,
`Low`, the bytecodes, or the VM. Compiled `.rbc` programs always link the lean
frozen SML runtime support layer (`bin/rscheme.support.layer`, exposing
`lib/unicode`, `lib/rational`, `lib/math/float`, and `lib/random`), and link a second
on-demand frozen layer (`bin/rscheme.eval.layer`: reader, Flatt expander, and
`ScmInterp`) only when `eval`, `load`, `environment`, `interaction-environment`,
`scheme-report-environment`, or `null-environment` is reachable. How the parts
fit is in [architecture.md](architecture.md), *rscheme*; the compiler roadmap it
was built to is [plans/language/scheme.md](plans/language/scheme.md).

`make dist` ships rscheme (`lib/rscheme/rscheme.rbc`), its Scheme standard and
SRFI libraries (`share/rscheme`), its frozen SML support layers
(`lib/rscheme/rscheme.support.layer` and `lib/rscheme/rscheme.eval.layer`), and
its precompiled library snapshot (`lib/rscheme/rscheme.layer`) in distribution
archives, with launchers (`rscheme` on Linux, `rscheme.cmd` on Windows).
`make install` installs them too when `bin/rscheme.rbc` has been built
(`make rscheme`).

## Running a program

```sh
bin/rscheme                                     # launch interactive REPL (strict r7rs-small)
bin/rscheme --language=r6rs                     # interactive REPL in R6RS (explicit phasing)
bin/rscheme prog.scm                            # run program on ScmInterp
bin/rscheme -i prog.scm -e "(setup)"            # load file, eval EXPR, then enter REPL
bin/rscheme -e "(+ 1 2)"                        # evaluate expression on ScmInterp and print result
bin/rscheme prog.scm -o prog.rbc                # compile to register bytecode (Tier 2 JIT)
bin/runevm prog.rbc                             # run compiled bytecode
bin/rscheme --target=stack prog.scm -o prog.rbc && bin/runevm-stack prog.rbc
bin/rscheme --language=r6rs --phasing=implicit prog.scm -o prog.rbc
bin/rscheme --ext=srfi prog.scm                 # enable all 18 opt-in SRFIs
bin/rscheme --check-only prog.scm               # expand, lower to ScmCore, run ScmCoreLint, stop
bin/rscheme --parse-only prog.scm               # lex and parse only
```

`bin/rscheme` is a wrapper script that runs `bin/rscheme.rbc` on `bin/runevm`
with `--share share/rscheme`, `--support bin/rscheme.support.layer`,
`--eval-support bin/rscheme.eval.layer`, and `--snapshot bin/rscheme.layer`.
When present, `bin/rscheme.stdlib.layer` is also loaded automatically unless
`--no-stdlib` or an explicit `--stdlib DIR` is given.
When invoking `bin/runevm bin/rscheme.rbc` directly, pass those flags explicitly.

Execution mode follows `ScmDriver`:

- **Batch mode:** Any run given `FILE.scm...`, `-e EXPR`, or `--read-core FILE`
  runs in batch mode unless `-i` / `--repl` is also given (and batch-only flags
  `-o`, `--check-only`, `--parse-only`, `--expand-only`, `--print`,
  `--dump-tokens`, `--dump-ast`, `--dump-expanded`, `--dump-core`,
  `--verify-store`, and `--read-core` always stay in batch mode). When `-e EXPR`
  is given without `FILE.scm`, non-void results are printed (`EntryPrint` when
  compiled with `-o`).
- **Interactive REPL:** Bare `bin/rscheme` (with no input files, `-e`, or
  batch-only flags) or `-i` / `--repl` (without a batch-only flag) enters the
  interactive REPL on a live `ScmInterp` session.
- **Exit status:** Normal completion and `(exit)` / `(exit 0)` / `(exit #t)`
  exit with status `0`; `(exit #f)` exits with status `1`, `(exit N)` with
  integer `N` exits with status `N`, and uncaught exceptions or step-limit
  exhaustion exit with status `1` after reporting on standard error.

Under all `--language` modes:

- `#f` and `'()` are strictly distinct (`(eq? #f '())` is `#f`).
- Exact integers use 63-bit immediate fixnums (`fixnum-width = 63`) promoted
  seamlessly to GMP-backed arbitrary-precision bignums (`IntInf.int`), exact
  canonical rationals (`lib/rational`, including exact `Rational.rationalizeExact`),
  IEEE-754 binary64 flonums (preserving `-0.0`, `±inf.0`, `+nan.0`), and
  per-component exact/inexact rectangular complex numbers (`lib/math/float` `Complex`
  with R6RS §11.7.4.3 / C99 Annex G branch cuts).
- `equal?` uses Adams–Dybvig (2008) two-phase cycle-safe structural equality
  over monotonic GC-safe `obj_id` stamps (never raw heap addresses, so copying
  GC never affects `eq?` hash tables, `equal?`, or `write-shared`).

## Interactive REPL and debugger

rscheme includes a built-in interactive Scheme REPL and debugger running over a
live `ScmInterp` session (`src/rscheme/repl/`), reusing Rune's `lib/terminal`
(`LineEdit` with `readKey`, `TerminalSession`, `History`), `lib/pretty`, and
`Color` while staying independent of Rune's SML REPL (`rune-repl`,
[repl.md](repl.md)).

### Launching, terminal editing, and XDG files

- **Prompts and multi-line scanning:** The primary prompt shows the active
  standard (`[r7rs] > `, `[r6rs] > `, `[r5rs] > `, `[r4rs] > `, `[ieee] > `),
  switching to `[debug N] > ` inside nested debugger levels. `ReplScan` drives
  `ScmLexer` directly so `Enter` submits blank lines, `,commands`, or balanced
  S-expressions (`(...)`, R6RS `[...]`, `#(...)`, `#u8(`, `#vu8(`, strings, `;`
  line comments, nested `#|...|#` block comments, `#;` datum comments, `|...|`
  escaped symbols, and pending prefix quotes/syntaxes); incomplete buffers open
  a continuation prompt and `Alt-Enter` inserts a literal newline.
- **Keymaps and basic mode:** Both Emacs (default) and Vi (`--keys=vi` or
  `,keys vi`) `LineEdit` keymaps are supported, with OSC 133 marks and
  `PROMPT_SP` `%` partial-line recovery via `TerminalSession`. Pipes, `TERM=dumb`
  / `unknown` / `cons25` / `emacs`, `INSIDE_EMACS`, `RUNE_BASIC_REPL=1`, and
  `--basic` fall back cleanly to line-at-a-time basic mode without raw terminal
  editing or ANSI escapes.
- **Highlighting, completion, and result history:** `ReplHighlight` tokenizes
  input via `ScmLexer` for syntax highlighting and delimiter-nesting colors;
  `ReplComplete` completes `,commands` and their arguments, `.scm`/`.sld`/`.sls`/`.ss`
  file paths inside `,load` and strings, `(scheme ...)` / `(rnrs ...)` /
  `(srfi ...)` library names, active lexical/top-level bindings, macros, and
  `$1`, `$2`, ... result references, displaying unique prefix matches as faint
  inline hints. `ReplPrint` prints non-void single and multiple return values
  using cycle-aware `#n=`/`#n#` datum labels and width-aware `lib/pretty`
  formatting, binding each printed value to `$1`, `$2`, ... in order.
- **Cross-prompt `call/cc`:** Continuations captured via `call/cc` during one
  prompt remain invokable in later prompts while preserving `dynamic-wind`
  winders.
- **XDG config and history files:** Separate from Rune and `rprolog`:
  - Init file: `$XDG_CONFIG_HOME/rscheme/init.scm` (`%APPDATA%\rscheme\init.scm`
    on Windows, `~/.config/rscheme/init.scm` fallback), evaluated on startup
    unless `--no-init` is passed.
  - History file: `$XDG_STATE_HOME/rscheme/history`
    (`%LOCALAPPDATA%\rscheme\history` on Windows,
    `~/.local/state/rscheme/history` fallback; 1000 entries), overridden by
    `--history=FILE` or disabled by `--no-history`.

### `,commands`

REPL commands begin with `,` followed by a letter (`ReplScan.splitCommand`), so
they never collide with Scheme syntax or quasiquote unquotes:

| Command | What it does |
|---|---|
| `,help [TOPIC]`, `,h [TOPIC]` | show overview or detailed help for a command/topic |
| `,load FILE` | read, expand, and evaluate all forms from `FILE` in the live session |
| `,import SPEC...` | import library bindings into the live REPL (in `r7rs-small` or `r6rs` mode) |
| `,expand EXPR` | fully macro-expand `EXPR` using the live Flatt expander without executing it |
| `,expand1 EXPR` | perform a single outermost macro-expansion step on `EXPR` |
| `,core EXPR` | expand `EXPR`, fix `letrec*`, convert assignments, and print `ScmCoreText` IR |
| `,language [LANG]`, `,lang [LANG]` | show or switch active standard (`ieee`, `r4rs`, `r5rs`, `r6rs`, `r7rs-small`), keeping `$1`/`$2` history |
| `,ext [EXTS]` | show or update opt-in extensions (`none`/`clear`, `srfi`, `srfi-N`, `r4rs-macros`, `+EXT`, `-EXT`) |
| `,time EXPR` | evaluate `EXPR` and print `ScmInterp` steps, CPU ms, and real wall ms |
| `,stats` | show active language, extensions, loaded libraries, definitions, saved results, steps, and tail-trace depth |
| `,trace [PROC...]` | trace indented calls and returns on `PROC...` (or list traced procedures) |
| `,untrace [PROC...]` | stop tracing named procedures (or all when omitted) |
| `,break [PROC...]` | set breakpoint(s) on `PROC...` (or list active breakpoints) |
| `,unbreak [PROC...]` | clear breakpoint(s) on `PROC...` (or all when omitted) |
| `,bt`, `,backtrace` | display active continuation frames and the bounded 64-entry tail-call trace ring |
| `,debug [on\|off]` | show or toggle automatic entry into `[debug N] > ` on uncaught exceptions |
| `,keys [emacs\|vi]` | show or switch `LineEdit` keymap |
| `,color [auto\|always\|never]` | show or change terminal colorization mode |
| `,clear` | clear the terminal screen |
| `,quit`, `,q` | exit the REPL |

### Interactive Scheme debugger and `Ctrl-C` interrupts

When `,trace`, `,break`, stepping, and `,debug` are inactive, `ScmInterp`
executes with its debug hooks unset (`NONE`). While evaluating expressions:

- **Bounded 64-entry tail-call trace ring:** `ScmInterp` maintains a fixed-size
  64-entry circular buffer of recent tail calls (`(name, argc, span)`) with zero
  heap growth, so `,bt` displays both active non-tail continuation frames and
  the preceding tail-call trail while preserving exact $O(1)$ tail-call space.
- **`Ctrl-C` interrupt menu:** Wired through `Runtime.catchInterrupt` and
  `Runtime.maskInterrupt`. At an idle prompt, `Ctrl-C` cancels the edit buffer;
  during evaluation, `ScmInterp` polls at safe boundaries and presents
  `Interrupted! [c]ontinue, [d]ebug sub-REPL, [b]acktrace, [a]bort, [q]uit: `
  via `LineEdit.readKey` (`[c]` is available when continuing from an inner
  poll; `[h]`/`?` prints the action summary).
- **Debug sub-REPL (`[debug N] > `):** Entered on breakpoint hits, stepping,
  `[d]` in the interrupt menu, or uncaught exceptions when `,debug on` is set.
  Supports `,bt` / `,backtrace`, `,up [N]`, `,down [N]`, `,frame N`, `,locals`,
  `,step` (`,s`), `,next` (`,n`), `,finish` (`,f`), `,continue` (`,c`),
  `,abort` (`,a`, `,q`, `,quit`), `,trace`, `,untrace`, `,break`, `,unbreak`,
  `,debug [on|off]`, `,help` (`,h`), and arbitrary Scheme `<expr>` evaluated
  in the selected frame's lexical scope.

## Pipeline architecture

```text
FILE.scm ──► ScmLexer / ScmReader ──► ScmExpand ──► ScmLibrary ──► ScmCore ──► ScmOpt ──► ScmToMid ──► Mid ──► MidPipeline ──► .rbc
             UTF-8, datum labels,     Flatt sets    define-library  letrec*,    const fold,  CPS +         MidLint  (Shake, Lift,       ▲
             #!fold-case, Clinger     of scopes,    & R6RS library  assign-conv cwv fusion,  cont-free     MidText   Workers,          │
             floats, #u8/#vu8         syntax-rules  resolution,     ScmCoreText direct twins direct twins  MidCodec  Simplify, Lower,  │
                                      & syntax-case cond-expand     ScmCoreLint                                      Regs/Stack)       │
                                                                    ScmInterp                                                          │
                                                                                                                                       │
                                      bin/rscheme.support.layer (always linked via Link.unitCode) ─────────────────────────────────────┤
                                      bin/rscheme.eval.layer    (linked on demand when eval/load/environment is reachable) ────────────┤
                                      bin/rscheme.layer         (precompiled ScmIface + ScmCore standard library snapshot) ────────────┘
```

Key design invariants across the pipeline (settled by `E1`–`E4`, Decisions
`D19`–`D22`):

- **`ScmCore` IR (`lib/language/scheme/core`):** Minimal, self-contained core
  Scheme IR (`Lit`, `Var`, `Global`, `SetVar`, `SetGlobal`, `Lam`, `App`, `If`,
  `Begin`, `Let`, `LetrecStar`, `PrimOp`, `CallCC`, `Values`, `CallWithValues`,
  `DynamicWind`, `WithExnHandler`, `Raise`, `RaiseContinuable`) with
  Waddell–Sarkar–Dybvig (2005) `letrec*` fixing (`ScmLetrec`), assignment
  conversion (`ScmAssignConv`), lossless `ScmCoreText` round-tripping
  (`--dump-core`, `--read-core`), static phase validation (`ScmCoreLint`), and
  the CPS `ScmInterp` reference oracle.
- **Single Flatt sets-of-scopes expander (`lib/language/scheme/expand`):**
  Implements `ScmScopes` (canonical sorted `int vector` scope sets),
  `ScmSyntaxObj`, phase-indexed binding tables, flip-scopes and use-site scopes,
  R4RS/R5RS/R7RS `syntax-rules` (with custom ellipsis, `_`, and `syntax-error`),
  and full R6RS `syntax-case` (`syntax`, `quasisyntax`, `unsyntax`,
  `unsyntax-splicing`, `with-syntax`, `datum->syntax`, `syntax->datum`,
  `bound-identifier=?`, `free-identifier=?`, `generate-temporaries`,
  `identifier-syntax`, `make-variable-transformer`), running transformers in
  `ScmInterp`. Enforces strict explicit phasing by default in R6RS (`D6`), with
  `--phasing=implicit` opt-in.
- **CPS + selective direct-style lowering (`ScmOpt` + `ScmToMid`):** General
  Scheme procedures compile to CPS `f(k, args...) : unit` with specialized
  closure layouts (`Proc0`..`Proc4`, `ProcN`, `CaseLam`, `D22`) and single-arg
  continuations `k : scm_val -> unit` using a thread-local multiple-value
  side-buffer (`mvCount : int ref` + `mvBuf : scm_val array`, snapshotted and
  restored across `call/cc`, `dynamic-wind`, and `with-exception-handler`)
  paired with direct-style `(call-with-values ...)` fusion (`D21`). `ScmOpt`
  performs small-function & one-site inlining, constant/copy propagation,
  intra-procedural tag/type-flow propagation, and single-assignment R7RS
  top-level `define` (`$uninit` + `set!`) unboxing. Provably continuation-free
  (`ContFree`) procedures also get direct-style twins on Rune's value stack:
  total procedures and total primitive calls omit `errFlag` polling, while
  fallible `ContFree` calls use the `errFlag`/`errVal` bailout (`D19`).
  `ScmToMid` fuses condition predicates in `if` directly to `Mid.If`/`Mid.Case`
  branches over shared `Mid.Join`s, and lowers direct tail-recursive loops to
  `Mid.JoinRec` with unboxed `Ty.int` / `Ty.real` accumulators (`ScmToMid.joinRecLoops`,
  overridable via `RSCHEME_NO_JOINREC=1`).
- **Multiple values without `MultiVal`:** a local procedure every return of
  which gives the same n values (2 to 16; a loop that ends in `values`
  counts), called by the producer of a `call-with-values` whose consumer takes
  n, gets a second direct twin that returns the n values as a tuple; the
  producer then runs direct and the consumer is called with the tuple's parts.
  Calls of `values` and `call-with-values` through the libraries' globals
  become the core forms when the global is set once before the call. Neither
  fusion runs at `-O0`.
- **Flonum fast path:** `+`, `-`, `*`, `<`, `>`, `<=`, `>=` and `=` on two
  flonums use the VM's real operations inline, beside the fixnum path; a
  mixed or exact operand goes through the numeric tower.
- **Flat `ScmVal` layout (`D20`):** `Fix of int` (63-bit fixnum) and
  `Flo of real` (IEEE-754 binary64) live directly on `ScmVal.scm_val`, pairs
  use two mutable `ref` cells (`Pair of scm_val ref * scm_val ref * bool`), and
  `obj_id` stamps are assigned lazily via a GC-safe side table only when
  needed by `eq?`/`eqv?` hash tables, cycle-safe `equal?`, or `write-shared`.
  `ScmToMid` binds `ScmVal` datatypes identically to `bin/rscheme.support.layer`
  through `Ty.bindDatatypeDirect`.

## Support layers, snapshot, `--whole`, and units

Compiled Scheme programs combine up to three prebuilt artifacts:

1. **Lean frozen SML support layer (`bin/rscheme.support.layer`):** Always
   linked into compiled `.rbc` programs (`registers/` and `stack/` targets,
   built from `lib/language/scheme/runtime/support_layer.build` via
   `bin/rune --units`). Contains `ScmVal`, the numeric tower (`ScmNum`),
   cycle-safe `ScmEqual`, `ScmControl`, `ScmRecords`, `ScmPorts`, `ScmBytevec`,
   `ScmHashtab`, `ScmEnums`, `ScmPrims`, and `ScmSupport` over `lib/unicode`,
   `lib/rational`, `lib/math/float`, `lib/random`, `lib/collections`, `lib/binary`,
   and `lib/digest`.
2. **On-demand eval support layer (`bin/rscheme.eval.layer`):** Built from
   `lib/language/scheme/runtime/eval_runtime.build` (`ScmLexer`, `ScmReader`,
   `ScmExpand`, `ScmLibrary`, `ScmCore`, `ScmInterp`, `ScmEvalBridge`,
   `eval_entry.sml`) and delta-filtered against `bin/rscheme.support.layer`'s
   unit identities so zero duplicate units or initializers exist.
   `ScmUnits`/`ScmDriver` links it **if and only if** `eval`, `load`,
   `environment`, `interaction-environment`, `scheme-report-environment`, or
   `null-environment` is referenced in the expanded `ScmCore` program—supporting
   runtime hygienic macros and cross-boundary `call/cc` without bloating
   non-`eval` binaries or bundling `Mid`.
3. **Precompiled Scheme library snapshot (`bin/rscheme.layer`) & `ScmStore`:**
   `make rscheme` precompiles `share/rscheme/` across R7RS-small, R6RS
   (explicit and implicit phasing), and SRFI configurations into a read-only
   `ScmStore` (over `UnitStore`, magic `"RSC"` version `2`), and prunes stale
   compiler identities with `--prune-store`. User compilations read from their
   writable overlay store (`.rscheme` beside the root file, or `--store DIR` /
   `RSCHEME_STORE`; `--no-store` disables it), then any `--layer DIR`, then
   `--snapshot DIR`.

4. **Per-unit `.rbu` stdlib layer & `RLB1` prelinked bases (`--emit-stdlib DIR`, `--stdlib DIR`, `--no-stdlib`):**
   Bytecode compilation (`-o OUT`) lowers each imported Scheme library unit
   independently via `ScmToMid.compileUnit` (`EntryLibrary`) into a separate
   `.rbu` code unit plus `exportedProcs` / `exportedGlobals` (`ScmIface`, magic
   `"SCB2"` / `"SCM1"`), propagating transitive `importedProcs` and
   `importedGlobals` downstream and to `rscheme:main`. Shared `$boot` globals
   (such as `eval`, `load`, and REPL environments) are materialized by one
   designated boot-owner unit only and imported downstream so no duplicate
   `scm$glob$...` exports occur. `--emit-stdlib DIR` writes per-unit `.cli`
   interfaces, per-target `.rbu` + `.meta` objects (`registers/`, `stack/` at
   `-O1` and `registers-O2/`, `stack-O2/` at `-O2`), and pre-linked `RLB1`
   base images (`base_support.rbl`, `base_support_eval.rbl`, `base_r7rs.rbl`,
   `base_r7rs_eval.rbl`, `base_r6rs_exp.rbl`, `base_r6rs_imp.rbl`,
   `base_r6rs_io_exp.rbl`, `base_r6rs_io_imp.rbl`) validated at link time via
   `EmitBase.baseHeaderMatches`.
   They are the code of `-O1` and `-O2` without another option that changes it:
   with one (`--inline-size` and its like), and with `--native`, the library's
   units a program uses are compiled with it.

- `--whole` bypasses all stores, snapshots, and `--stdlib` bases, compiling
  every standard and user unit from source while preserving the exact per-unit
  `.rbu` boundaries and link order at `-O0` and `-O1`; compiled `.rbc` output
  is held byte-for-byte identical across `--whole`, cold, `--stdlib`, and warm
  store builds at `-O0` and `-O1`.
- `--whole -O2` unlocks cross-module whole-program optimization: all reachable
  library and user units are linked into a single `ScmCore.program`
  (`ScmLibrary.linkUnits`), optimized globally via `ScmOpt.optimizeWhole`
  (cross-module small/one-site inlining, constant/tag propagation,
  `call-with-values` fusion, and dead-definition shaking when `eval` is not
  reachable; `eval`-reachable programs retain dynamic `eval` bindings while
  still running global `ScmOpt`), and lowered into one unified `rscheme:main`
  unit via `MidBuilder.compileMidUnit` (`exports = []`, linked against
  `bin/rscheme.support.layer` / `bin/rscheme.eval.layer`).
- `--verify-store` recompiles every unit and link fresh and enforces
  byte-for-byte agreement with stored entries (`usages`, `ScmIface`, `ScmCoreText`,
  and linked `.rbc`).
- `--show-units` prints each unit's and link's `compiled` or `cached` status to
  standard error.
- `--prune-store DIR` removes configurations belonging to other compiler
  identities from `DIR`.

How `ScmStore`, `ScmIface` (including serialized Flatt integer scope sets and
macro transformers), dependency usages, and `Link.unitCode` integration work in
detail is in [units.md](units.md), *rscheme's units*.

## Libraries

Two existing Rune libraries were extended for `rscheme`:

- `lib/unicode` (`UNICODE_CASE_FOLD`, host-portable across all 6 SML hosts):
  `CaseFold` provides full Unicode 18.0.0 `CaseFolding.txt` (`C+S` simple
  `foldCodePoint`, `C+F` full `foldCodePointFull`, `foldString`/`foldCodes`,
  `compareCI`/`equalCI`) and `SpecialCasing.txt` (`toUpperString`/`toLowerString`/
  `toTitleString` and `*Codes`, including unconditional multi-character rules and
  context-sensitive Greek `Final_Sigma`), generated by `bin/rune-generate unicode`.
- `lib/rational` (`RATIONAL`, Rune-only): `rationalizeExact : t * t -> t option`
  computes the simplest exact rational in `[x - eps, x + eps]` via exact
  Stern–Brocot / continued-fraction bounds.

The Scheme compiler library lives in `lib/language/scheme/` (`syntax/syntax.build`,
`core/core.build`, `expand/expand.build`, `library/scm_library.sml`,
`runtime/runtime.build`, `runtime/support_layer.build`,
`runtime/eval_runtime.build`, and friend-only `lower/lower.build`).

Scheme standard and SRFI library sources live under `share/rscheme/`:

- `share/rscheme/common/`: shared Scheme runtime/stdlib wrappers (`char.scm`,
  `control.scm`, `io.scm`, `list.scm`, `math.scm`, `string.scm`, `vector.scm`).
- `share/rscheme/ieee/`: IEEE Std 1178-1990 environment (`init.scm`, `manifest`).
- `share/rscheme/r4rs/`: R4RS environment (`init.scm`, `io.scm`, `manifest`, plus
  `macros.scm` gated behind `--ext=r4rs-macros`).
- `share/rscheme/r5rs/`: R5RS environment (`init.scm`, `control.scm`, `env.scm`,
  `io.scm`, `macros.scm`, `manifest`).
- `share/rscheme/r7rs/scheme/`: all 16 R7RS-small `.sld` libraries (`base`,
  `case-lambda`, `char`, `complex`, `cxr`, `eval`, `file`, `inexact`, `lazy`,
  `load`, `process-context`, `r5rs`, `read`, `repl`, `time`, `write`).
- `share/rscheme/r6rs/`: all 19 R6RS `.sls` libraries under `rnrs/` plus
  composite `(rnrs (6))` (`rnrs.sls`).
- `share/rscheme/srfi/`: the 18 opt-in `.sld`/`.sls` SRFI libraries (`1, 2, 6, 8,
  9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151`).

## Options

`bin/rscheme --help` prints all options. Grouped by role:

**Interactive REPL.**

| Option | What it does |
|---|---|
| `-i`, `--repl` | enter interactive REPL (after loading files / evaluating `-e EXPR`) |
| `-q`, `--quiet` | suppress startup banner and informational messages |
| `--basic` | line-at-a-time mode without raw terminal editing or ANSI escapes |
| `--color[=WHEN]` | colorize output: `auto` (default), `always`, or `never` (bare `--color` is `always`) |
| `--no-init` | skip loading `$XDG_CONFIG_HOME/rscheme/init.scm` (`~/.config/rscheme/init.scm`) |
| `--history=FILE` | override REPL history file (`~/.local/state/rscheme/history`) |
| `--no-history` | disable reading and writing REPL history |
| `--keys=emacs\|vi` | line-editing keymap: `emacs` (default) or `vi` |

**Execution and compilation.**

| Option | What it does |
|---|---|
| `FILE.scm...` | run Scheme source file(s) on `ScmInterp` (or compile with `-o`) |
| `-e EXPR`, `--eval=EXPR` | evaluate Scheme expression `EXPR` (repeatable; prints non-void results when no files are given) |
| `-o FILE.rbc` | compile to Rune bytecode via `ScmCore` → `ScmToMid` → `Mid` |
| `--read-core FILE` | read `ScmCoreText` S-expression IR (repeatable) and run on `ScmInterp` or compile with `-o` |
| `--steps=N` | step budget (`N >= 1`) for `ScmInterp` execution |
| `-- ARG...` | pass remaining arguments to the Scheme program (`command-line`) |

**Language standard, phasing, and extensions.**

| Option | What it does |
|---|---|
| `--language=STD` | select standard: `ieee`, `r4rs`, `r5rs`, `r6rs`, or `r7rs-small` (default) |
| `--phasing=MODE` | R6RS library phasing: `explicit` (default) or `implicit` |
| `--ext=LIST` | enable comma-separated extensions: `r4rs-macros`, `srfi`, or `srfi-N` (`1,2,6,8,9,11,13,14,16,26,27,28,39,48,69,95,111,151`) |
| `-I DIR`, `--lib-dir=DIR` | add library search directory (repeatable; also accepts `-IDIR`) |

**Inspection, diagnostics, and code generation.**

| Option | What it does |
|---|---|
| `--parse-only` | lex and parse input(s) and stop |
| `--expand-only` | expand input(s), run `ScmExpandLint`, and stop |
| `--check-only` | expand, lower to `ScmCore`, run `ScmCoreLint`, and stop |
| `--print` | print parsed datum(s) |
| `--dump-tokens` | print lexed tokens with source spans |
| `--dump-ast` | print parsed spanned datums |
| `--dump-expanded` | print macro-expanded Scheme syntax forms (or `ScmCoreText` for library programs) |
| `--dump-core` | print `ScmCoreText` S-expression IR |
| `--dump-after=STAGE` | dump stage IR: `core`, `scmopt`, `scmtomid`, `mid`, any `MidPipeline` pass (`shake`, `lift`, `workers`, `simplify`, `refs`, `uncurry`), `lower`, `registers`, `stack`, or `all` |
| `--pass-stats`, `--pass-stats=count` | print stage timing, IR sizes, and optional VM instruction counts to stderr |
| `--lint[=LEVEL]` | check level: `off` or `0`..`3` (bare `--lint` is `2`; honors `RUNE_LINT`) |
| `--fuel=N` | limit middle-end optimization rewrites to `N` |
| `-O0`, `-O1`, `-O2` | optimization level (`-O1` default; `-O0` disables `ScmOpt` folding/fusion/specialization and `Mid` optional passes) |
| `--loopify=MODE` | where Mid's `simplify` puts a self-tail-recursive function called once at its call as a loop: `auto` (default) where it pays, `on` wherever it may be, `off` nowhere; a setting of Mid's optional optimisations shared by every front end ([ir.md](ir.md), *The optional optimisations' settings*), in the code configuration where it is not `auto`. It acts on a whole program only, and rscheme compiles a program a unit at a time, so today it changes no code |
| `--target=registers\|stack` | target VM bytecode (`registers` default, or `stack` for `runevm-stack`) |
| `--native` | with `-o`, make this machine's code of the program too, in `P.nat` beside `P.rbc`, for `runevm --native`, or, where the file is not `P.rbc`, an executable ([native.md](native.md), *The other front ends*) |
| `--native=TARGET` | the same for another machine: `x86_64-linux`, `x86_64-windows` or `aarch64-linux` ([native.md](native.md), *The targets*) |
| `--runtime DIR` | what an executable is linked with (`librunevm.a`, `native-link.txt`), which `bin/rscheme` names |

**Libraries, support layer, store, and identity.**

| Option | What it does |
|---|---|
| `--share DIR` | directory containing Scheme stdlib (`bin/rscheme` passes it) |
| `--support DIR` | directory containing frozen SML support layer (`bin/rscheme` passes it) |
| `--eval-support DIR` | directory containing on-demand eval support layer (`bin/rscheme` passes it) |
| `--stdlib DIR` | load precompiled Scheme stdlib `.cli`/`.rbu` units & `RLB1` base images from `DIR` |
| `--no-stdlib` | disable automatic loading of `bin/rscheme.stdlib.layer` |
| `--emit-stdlib DIR` | emit precompiled stdlib `.cli`/`.rbu` units and `RLB1` prelinked bases to `DIR` |
| `--store DIR` | read-write unit store directory (default `.rscheme` beside root file; honors `RSCHEME_STORE`) |
| `--no-store` | do not read or write an overlay store (layers and snapshot only) |
| `--layer DIR` | add read-only store layer (repeatable) |
| `--snapshot DIR` | read-only precompiled library snapshot (`bin/rscheme.layer`; `bin/rscheme` passes it) |
| `--whole` | bypass store, layers, and snapshot, compiling all units fresh |
| `--verify-store` | recompile every unit and link fresh and verify byte-for-byte equality with stored entries |
| `--show-units` | report `compiled` vs `cached` status per unit and link to stderr |
| `--prune-store DIR` | remove entries of other compiler identities from `DIR` |
| `--identity` | print rscheme's compiler identity digest |
| `--version` | print version and identity |
| `--help`, `-h` | print the usage summary |

Environment variables: `RSCHEME_STORE` overrides the default `.rscheme` overlay
directory (empty string disables the overlay store, as `--no-store`);
`RSCHEME_INSTRUCTIONS` prints the compiler's VM instruction count to stderr;
`RUNE_LINT` sets the default lint level when `--lint` is not passed;
`RUNE_BASIC_REPL=1` forces basic REPL mode; `XDG_CONFIG_HOME` / `APPDATA` and
`XDG_STATE_HOME` / `LOCALAPPDATA` locate `rscheme/init.scm` and
`rscheme/history`.

## Standards, libraries, and SRFIs

- **Strict dialect isolation (`D2`, `D10`):** `--language=ieee`, `r4rs`, and
  `r5rs` default to case-insensitive identifiers (canonical Unicode case folding
  via `CaseFold`), whereas `--language=r6rs` and `r7rs-small` are case-sensitive
  by default (honoring `#!fold-case` / `#!no-fold-case` and `include-ci`).
  `--language=ieee` omits macros and `load`/`char-ready?`/`transcript-*`;
  `--language=r4rs` gates R4RS Appendix `syntax-rules` behind
  `--ext=r4rs-macros`. In library mode, `(scheme ...)` is invisible under
  `--language=r6rs` and `(rnrs ...)` is invisible under `--language=r7rs-small`.
- **R7RS-small `cond-expand` features:** In strict `--language=r7rs-small`,
  `features` / `cond-expand` advertises `r7rs`, `exact-closed`, `exact-complex`,
  `ieee-float`, `full-unicode`, `ratios`, `posix` or `windows`, `little-endian`
  or `big-endian`, `rscheme`, and `rscheme-<version>`. No `srfi-*` feature is
  advertised unless enabled with `--ext=srfi` or `--ext=srfi-N`.
- **R6RS phasing (`D6`):** `--language=r6rs` enforces strict explicit phasing
  (`(for <import-set> (meta N))`, matching R6RS §7.2 and `plt-r6rs`) by default;
  `--phasing=implicit` enables implicit instantiation for Chez/Guile-targeted
  libraries.
- **Opt-in 18-SRFI bundle (`--ext=srfi` or `--ext=srfi-N`, `D12`):** Strictly
  absent unless enabled:
  - `1` (list library), `2` (`and-let*`), `6` (basic string ports), `8`
    (`receive`), `9` (`define-record-type`), `11` (`let-values`/`let*-values`),
    `13` (string library), `14` (character sets over `lib/unicode`), `16`
    (`case-lambda`), `26` (`cut`/`cute`), `27` (random bits over `lib/random` +
    `rt_random_bytes`), `28` (basic `format`), `39` (parameter objects), `48`
    (intermediate `format`), `69` (basic hash tables over `ScmHashtab`), `95`
    (sorting and merging), `111` (boxes), and `151` (bitwise operations over
    GMP `IntInf`).

## Conformance, readings, and testing

- **Clause table (`tests/scm/conformance.tsv`):** Tracks all normative
  clauses across IEEE 1178-1990, R4RS, R5RS, R6RS (Report + 19 standard
  libraries), R7RS-small (16 standard libraries), and the 18 opt-in SRFIs.
- **Deviations (`tests/scm/deviations.tsv`):** Records any intentional
  standard departure with its ground (`wrong`, `contradictory`, `ambiguous`, or
  `conceded by the Standard`) and pinned test (currently empty).
- **Readings (`tests/scm/readings.md`):** Documents normative readings
  (`R1`–`R10`+) where standards leave choices open or where installed
  oracles (`chezscheme 9.5.8`, `plt-r5rs` / `plt-r6rs` Racket 8.10, `guile
  3.0.9`, and optional `chibi-scheme 0.9.1`) disagree.
- **Suites:** `make test-rscheme` (part of `make check`) runs the conformance
  table audit (`scm/conformance-audit`), unit suites (`tests/scm/unit/`),
  support-layer ABI round-trip (`tests/scm/abi/support_abi.sml`), interactive
  REPL and debugger suites (`tests/scm/repl/`), all five standard suites and
  multi-engine equivalence checks (`ScmInterp` == `runevm` Tiers 0/1/2 /
  `--jit-stress` / `--deopt-stress` == native code == `runevm-stack`, `-O0` ==
  `-O2`, `--whole` == `bin/rscheme.layer`), and live differential oracle jobs;
  `make test-lib` and `make test-lib-hosts` test `lib/unicode` `CaseFold`, and
  `make test-lib` tests Rune-only `lib/rational` `rationalizeExact`;
  `bin/rune-external scmconf` runs external Scheme conformance and benchmark
  corpora (Jaffer `r4rstest`/`r5rstest`, PLT/Larceny R6RS suite, Chibi
  `r7rs-tests.scm`, SRFI suites, and Clinger `r7rs-benchmarks`). See
  [testing.md](testing.md), *rscheme's tests*.

## Diagnostics

- Lexer, reader, syntax, expansion, and library errors report
  `FILE:LINE:COL: KIND: MESSAGE` on standard error and exit with status `1`.
- Invalid command lines print `rscheme: MESSAGE` and
  `rscheme --help lists supported options` with status `1`.
- Lint, `ScmCoreText`, lowering, support-layer, link ABI, store-corruption, and
  internal errors print `rscheme: ...` on standard error with status `1`.
- Uncaught runtime exceptions and step-limit exhaustion report
  `rscheme: uncaught exception: VALUE` or `rscheme: step limit exceeded (N)` on
  standard error and exit with status `1`.

## What rscheme does not do

- **LSP or Rune SML REPL integration:** rscheme provides its own built-in
  interactive Scheme REPL and debugger (`src/rscheme/repl/`), with no
  integration into Rune's LSP server (`rune-ide`), SML REPL (`rune-repl`),
  `rune-dap`, or `rune-kernel`, matching [rhc](rhc.md) and
  [rprolog](rprolog.md).
- **ANSI Common Lisp:** Deferred to its own separate compiler and roadmap
  (`rcl`, Decision `D1`).
- **R7RS-large and concurrency SRFIs:** R7RS-large editions and SRFI-18 / 115 /
  125 / 128 are deferred to a follow-up roadmap (Decision `D12`).
- **Multi-host SML compilation:** `lib/language/scheme` and `src/rscheme` are
  built and tested on Rune alone (Decision `D17`), while the `lib/unicode`
  `CaseFold` additions remain 100% host-portable across all six SML hosts.
- **Mid or VM changes:** rscheme targets Rune's existing `Mid` and VMs
  unchanged; future optimizations (immediate sub-tagging, alias annotations,
  binary unit IR codecs, and optional native delimited continuations) are
  recorded in [plans/language/scheme.md](plans/language/scheme.md).
