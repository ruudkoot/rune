# rlisp

rlisp is an ANSI Common Lisp (ANSI INCITS 226-1994 / CLHS) compiler, direct-style
interpreter, and interactive REPL/condition debugger covering all 26 chapters,
25 special operators, and 978 standardized `COMMON-LISP` symbols—including
metaobject-first Chapter 7 CLOS, `DEFSTRUCT`, Conditions and Restarts,
generalized `SETF`, extended `LOOP`, Pathnames and Logical Pathnames, all 7
ANSI stream classes, Waters XP Pretty Printer, and full `FORMAT`—together with
five opt-in modern Common Lisp extensions gated behind `--ext=...` or
`--extensions=modern`. It is written in Standard ML and built by Rune alone
(`make rlisp`; `rlisp.build`), following the second-class compiler design of
[rhc](rhc.md), [rprolog](rprolog.md), and [rscheme](rscheme.md).

rlisp includes its own built-in interactive Common Lisp REPL and restart-driven
condition debugger (`src/rlisp/repl/`, independent of Rune's SML REPL and LSP
server, reusing `lib/terminal`, `lib/pretty`, and `Color`). It shares Rune's
compiler from `Mid` on (`lib/compiler/mid.build`): Common Lisp source is read
with programmable readtables (`lib/language/lisp/syntax`), interned into
Lisp-2 symbols and ANSI packages (`lib/language/lisp/pkg`), macroexpanded
(`lib/language/lisp/expand`) into the 14-node direct-style `ClCore` IR
(`lib/language/lisp/core`), optimized by `ClOpt`, and lowered 100% direct-style
by `ClToMid` (`lib/language/lisp/lower`) to `Mid` with **zero changes** to
`Mid`, `Low`, the bytecodes, or the VM. Compiled `.rbc` programs always link the
frozen SML runtime support layer (`bin/rlisp.support.layer`) and the precompiled
per-unit `.rbu` Lisp standard library (`bin/rlisp.stdlib.layer`), and link an
on-demand eval/compile frozen layer (`bin/rlisp.eval.layer`: reader, packages,
macroexpander, `ClCore`, `.rlf` FASL loader, and `ClInterp`) only when `EVAL`,
`LOAD`, `COMPILE`, `COMPILE-FILE`, or runtime `#.` is reachable. How the parts
fit is in [architecture.md](architecture.md); the compiler roadmap it was built
to is [plans/language/lisp.md](plans/language/lisp.md).

`make dist` ships rlisp (`lib/rlisp/rlisp.rbc`), its Common Lisp standard and
extension libraries (`share/rlisp`), its frozen SML support layers
(`lib/rlisp/rlisp.support.layer` and `lib/rlisp/rlisp.eval.layer`), its
precompiled per-unit standard library layer (`lib/rlisp/rlisp.stdlib.layer`),
and its precompiled library snapshot (`lib/rlisp/rlisp.layer`) in distribution
archives, with launchers (`rlisp` on Linux, `rlisp.cmd` on Windows).
`make install` installs them too when `bin/rlisp.rbc` has been built
(`make rlisp`).

## Running a program

```sh
bin/rlisp                                     # launch interactive REPL (strict --language=ansi)
bin/rlisp prog.lisp                           # load and run program on ClInterp
bin/rlisp -i prog.lisp -e "(setup)"           # load file, eval EXPR, then enter REPL
bin/rlisp -e "(+ 1 2)"                        # evaluate expression on ClInterp and print result
bin/rlisp prog.lisp -o prog.rbc               # compile to register bytecode (Tier 2 JIT)
bin/runevm prog.rbc                           # run compiled bytecode
bin/rlisp --target=stack prog.lisp -o prog.rbc && bin/runevm-stack prog.rbc
bin/rlisp --compile-file mod.lisp -o mod.rlf  # compile to portable .rlf FASL unit
bin/rlisp --ext=mop,pln prog.lisp             # enable AMOP and Package-Local Nicknames
bin/rlisp --extensions=modern prog.lisp       # enable all 5 modern CL extensions
bin/rlisp --check-only prog.lisp              # expand, lower to ClCore, run ClCoreLint, stop
bin/rlisp --parse-only prog.lisp              # read input(s) and stop
```

`bin/rlisp` is a wrapper script that runs `bin/rlisp.rbc` on `bin/runevm` with
`--share share/rlisp`, `--support bin/rlisp.support.layer`, and (when present)
`--eval-support bin/rlisp.eval.layer`, `--stdlib bin/rlisp.stdlib.layer`, and
`--snapshot bin/rlisp.layer`. When invoking `bin/runevm bin/rlisp.rbc` directly,
pass those flags explicitly.

Execution mode follows `ClDriver`:

- **Batch mode:** Any run given `FILE.lisp...`, `-e EXPR`, or `--read-core FILE`
  runs in batch mode unless `-i` / `--repl` is also given (and batch-only flags
  `-o`, `--emit-stdlib`, `--compile-file`, `--check-only`, `--parse-only`,
  `--expand-only`, `--print`, `--dump-tokens`, `--dump-ast`,
  `--dump-expanded`, `--dump-core`, `--verify-store`, and `--read-core` always
  stay in batch mode). When `-e EXPR` is given without `FILE.lisp`, all returned
  values are printed (`EntryPrint` when compiled with `-o`).
- **Interactive REPL:** Bare `bin/rlisp` (with no input files, `-e`, or
  batch-only flags) or `-i` / `--repl` (without a batch-only flag) enters the
  interactive REPL on a live `ClInterp` session.
- **Exit status:** Normal completion exits with status `0`; uncaught conditions,
  step-limit exhaustion, compile/lint errors, and invalid command lines exit with
  status `1` after reporting on standard error.

Under `--language=ansi`:

- `CL:NIL` preserves full Lisp duality (`(symbolp nil)`, `(listp nil)`,
  `(null nil)`, `(car nil)`, `(cdr nil)`, `(symbol-value nil)`, and
  `(class-of nil)` as `NULL`) via immediate tag `Nil` mapped to the singleton
  canonical `CL:NIL` descriptor.
- Numbers span 63-bit immediate `FIXNUM` (`[-2^62, 2^62 - 1]`), GMP-backed
  `BIGNUM` (`IntInf.int`), canonical exact `RATIO` (`lib/rational`, including
  exact `Rational.rationalizeExact`), **two distinct IEEE-754 float formats**
  (`SHORT-FLOAT = SINGLE-FLOAT` binary32 and `DOUBLE-FLOAT = LONG-FLOAT`
  binary64), and canonical rectangular `COMPLEX` (`lib/math/float` `Complex` with
  CLHS §12.1.5.3 branch cuts preserving `-0.0`).
- Identity-bearing runtime values carry deterministic monotonic GC-safe
  `obj_id` stamps (never raw heap pointers), keeping `EQ`/`EQL`/`EQUAL`/`EQUALP`
  hash tables, cycle-safe `EQUAL`/`EQUALP`, and `*PRINT-CIRCLE*` `#n=`/`#n#`
  printing independent of Rune's copying GC.

## Interactive REPL and condition debugger

rlisp includes a built-in interactive Common Lisp REPL and restart-driven
condition debugger running over a live `ClInterp` session (`src/rlisp/repl/`),
reusing Rune's `lib/terminal` (`LineEdit` with `readKey`, `TerminalSession`,
`PromptHistory`), `lib/pretty`, and `Color` while remaining independent of Rune's
SML REPL (`rune-repl`, [repl.md](repl.md)).

### Launching, terminal editing, and XDG files

- **Prompts, history variables, and multi-line scanning:** The primary prompt
  shows the active `*package*` name or shortest nickname (e.g. `CL-USER> `),
  switching to `[N] Debug> ` inside nested debugger break levels. Every
  evaluation maintains all ten standard ANSI CL REPL history variables (`-`,
  `+`, `++`, `+++`, `*`, `**`, `***`, `/`, `//`, `///`), and `ReplPrint`
  prints all returned values on separate lines respecting `*print-pretty*`,
  `*print-circle*`, `*print-level*`, `*print-length*`, `*print-base*`,
  `*print-radix*`, `*print-case*`, `*print-escape*`, `*print-array*`,
  `*print-gensym*`, `*print-readably*`, and `*print-right-margin*`. `ReplScan`
  drives `ClReader` directly so `Enter` submits blank lines, `,commands`, or
  balanced S-expressions (strings, `#P"..."` pathnames, `;` comments, nested
  `#|...|#` block comments, `|...|` escaped symbols, `\` single escapes, `#\Char`,
  `#n=`/`#n#`, and reader macros); incomplete forms open `... ` continuation
  prompts.
- **Keymaps and basic mode:** Both Emacs (default) and Vi (`--keys=vi` or
  `,keys vi`) `LineEdit` keymaps are supported, with OSC 133 marks and
  `PROMPT_SP` `%` partial-line recovery via `TerminalSession`. Pipes, `TERM=dumb`
  / `unknown` / `cons25` / `emacs`, `INSIDE_EMACS`, `RUNE_BASIC_REPL=1`, and
  `--basic` fall back cleanly to line-at-a-time basic mode without raw terminal
  editing or ANSI escapes.
- **Highlighting and completion:** `ReplHighlight` tokenizes input via
  `ReplScan` for syntax highlighting across the 25 ANSI special operators,
  standard macros, `:keywords`, `T`/`NIL`, REPL history variables, numbers,
  strings, pathnames, comments, and rainbow parentheses. `ReplComplete`
  completes `,commands` and their arguments, `.lisp`/`.lsp`/`.cl`/`.asd` file
  paths inside strings and `,load`/`,compile-file`/`,cd`, package names for
  `,in-package`, `:keywords`, package-qualified `pkg:ext` / `pkg::int` symbols,
  accessible symbols in `*package*`, and frame locals inside the debugger,
  displaying unique prefix matches as faint inline hints.
- **XDG config and history files:** Separate from Rune, `rprolog`, and
  `rscheme`:
  - Init file: `$XDG_CONFIG_HOME/rlisp/init.lisp` (`%APPDATA%\rlisp\init.lisp`
    on Windows, `~/.config/rlisp/init.lisp` fallback), evaluated on startup
    unless `--no-init` is passed.
  - History file: `$XDG_STATE_HOME/rlisp/history`
    (`$XDG_DATA_HOME/rlisp/history` / `%LOCALAPPDATA%\rlisp\history` /
    `~/.local/state/rlisp/history` fallback; 1000 entries), overridden by
    `--history=FILE` or disabled by `--no-history`.

### `,commands`

REPL commands begin with `,` followed by a letter (or digit inside the debugger
for restarts), following the SLIME/Sly convention so they never collide with
Common Lisp `:keywords` or backquote unquotes:

| Command | What it does |
|---|---|
| `,help [TOPIC]`, `,h [TOPIC]` | show overview or detailed help for a command/topic |
| `,in-package [PKG]`, `,pkg [PKG]`, `,package [PKG]` | show or switch active `*package*` |
| `,cd [DIR]`, `,pwd` | change or print working directory |
| `,load FILE` | read, expand, and evaluate all forms from `FILE` in the live session |
| `,compile-file FILE [OUT.rlf]`, `,cf` | compile `FILE` to a portable `.rlf` FASL unit |
| `,macroexpand FORM`, `,me`, `,expand` | fully macro-expand `FORM` using the live expander |
| `,macroexpand1 FORM`, `,me1`, `,expand1` | perform a single macro-expansion step on `FORM` |
| `,core FORM` | expand `FORM` into `ClCoreText` IR and print it |
| `,describe FORM`, `,inspect FORM` | evaluate `FORM` and describe the resulting object |
| `,apropos SUBSTR [PKG]` | search symbols matching `SUBSTR` (case-insensitive) |
| `,time FORM` | evaluate `FORM` and print `ClInterp` steps, CPU ms, and real wall ms |
| `,features` | print active `*features*` |
| `,ext` | show active opt-in extensions |
| `,stats` | show active dialect, extensions, `*package*`, loaded files, and trace stats |
| `,trace [FN...]`, `,untrace [FN...]` | trace indented calls/returns on `FN...` or stop tracing |
| `,step FORM` | evaluate `FORM` under the interactive stepper (`s`/`n`/`c`/`q`/`b`/`l`) |
| `,restarts` | list currently active restarts |
| `,bt`, `,backtrace` | display active call-stack frames |
| `,frame [N]`, `,locals` | select or inspect stack frames and lexical locals |
| `,eval FORM` | evaluate `FORM` |
| `,keys [emacs\|vi]` | show or switch `LineEdit` keymap |
| `,color [auto\|always\|never]` | show or change terminal colorization mode |
| `,clear` | clear the terminal screen |
| `,quit`, `,q`, `,exit` | exit the REPL |

### Interactive restart-driven condition debugger and `Ctrl-C` interrupts

- **`Ctrl-C` interrupt menu:** Wired through `Runtime.catchInterrupt` and
  `Runtime.maskInterrupt`. At an idle prompt, `Ctrl-C` cancels the edit buffer;
  during evaluation, `ClInterp` polls at safe boundaries and presents active
  restarts and `[0/c]ontinue, [d]ebugger, [b]acktrace, [1/a]bort, [q]uit` via
  `LineEdit.readKey`.
- **Debug sub-REPL (`[N] Debug> `):** Entered on unhandled conditions, `(break)`,
  or `[d]` in the interrupt menu. Displays the condition type, `:report` text,
  and numbered active restarts (`0: [ABORT]`, `1: [CONTINUE]`, and any active
  Lisp/SML restarts). Supports:
  - Restart invocation: `0..N`, `,r N` / `,restart N`, `,N`, `,restarts`, `,c` /
    `,continue`, `,a` / `,abort` / `,q` / `,quit`
  - Stack and environment inspection: `,bt` / `,backtrace`, `,up [N]`,
    `,down [N]`, `,frame N`, `,locals`, `,source`
  - Evaluation in selected frame: `,eval FORM` or any `<form>` evaluated with
    access to the selected frame's lexical locals and dynamic bindings

## Pipeline architecture

```text
FILE.lisp ──► ClReader ──► ClExpand ──► ClCore ──► ClOpt ──► ClToMid ──► Mid ──► MidPipeline ──► Lower ──► Regs / Stack ──► Link ──► .rbc
              (Readtable,  (defmacro,   (14 core   (local     (100%       (MidLint, (Shake, Lift,            (bin/runevm,    ▲   ▲   ▲
               Packages,    macrolet,    nodes,     BLOCK/     Direct-     MidText)  Workers, Simplify,      runevm-stack,  │   │   │
               #S/#A/#P,    symbol-mac,  ClCoreText, TAGBODY   Style +               Refs, Uncurry)           native)       │   │   │
               #=/##, #.)   eval-when,   ClCoreLint, -> Join,  Mid.Handle/                                                  │   │   │
                            lambda-list) ClInterp)   MV fuse)  Mid.Raise)                                                   │   │   │
                                             │                                                                              │   │   │
                        REPL & Debugger ◄────┘                          bin/rlisp.support.layer (always, SML runtime) ──────┘   │   │
                        (src/rlisp/repl/ + lib/terminal)                bin/rlisp.stdlib.layer  (per-unit .rbu CL stdlib) ──────┘   │
                                                                        bin/rlisp.eval.layer    (on demand: eval/compile/load) ─────┘
```

Key design invariants across the pipeline (settled by `E1`–`E4`, Decisions
`D19`–`D22`):

- **`ClCore` IR (`lib/language/lisp/core`):** Direct-style core IR reducing
  ANSI CL's 25 special operators into `Lit`, `LexRef`, `LexSet`, `SpecRef`,
  `SpecSet`, `SpecBind`, `Progv`, `FunRef`, `Lam`, `App`, `MVCall`, `MVProg1`,
  `Values`, `If`, `Progn`, `Let`, `Labels`, `Block`, `ReturnFrom`, `Tagbody`,
  `Go`, `Catch`, `Throw`, `UnwindProtect`, `LoadTimeValue`, and `PrimOp`, with
  deterministic `ClCoreText` serialization (`--dump-core`, `--read-core`),
  static phase validation (`ClCoreLint`), portable `"RLF1"` FASL serialization
  (`ClFasl`), and the direct-style `ClInterp` reference oracle.
- **100% direct-style `ClToMid` lowering (`D3`, `D4`, `D19`):** No CPS
  transform. Local `BLOCK`/`RETURN-FROM` lowers directly to `Mid.Join`/`Mid.Jump`;
  local `TAGBODY`/`GO` lowers to a per-tag tail-recursive local `Mid.Fun` loop;
  escaping `BLOCK`/`TAGBODY`, `CATCH`/`THROW`, and `UNWIND-PROTECT` lower to
  `Mid.Handle`/`Mid.Raise` with live-extent validation (`CONTROL-ERROR` on
  expired frames); and `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` run non-unwinding
  directly on Rune's native value stack.
- **Multiple values (`D21`) and shallow `SPECIAL` / CLOS dispatch (`D22`):**
  Single-value calls return primary `cl_val` with zero MV overhead, while
  multiple values use `(mv_count, mv_buf)` paired with `ClOpt` MV fusion.
  `SPECIAL` variables use a shallow-bound `sym.val ref` dynamic unwind trail,
  and CLOS generic functions use a 4-entry polymorphic class-wrapper inline
  cache (`PIC4`) with direct `ClSupport` 1/2-arg dispatch and compiled
  `STANDARD` chains (`:around`/`:before`/`:after`/slot-accessors), falling back
  to full AMOP when metaclasses or dispatch protocols are specialized.
- **Fast buffered I/O & `FORMAT` specialization:** `ClStream` buffers `FILE-STREAM`
  output (8 KiB) and exposes direct buffer carriers (`ClReader.openInputSource`)
  for standard-readtable ASCII batch scanning; `ClExpand` specializes constant-control
  `FORMAT`/`FORMATTER` forms onto `$fmt-write-int` and stream primitives; and
  non-pretty cycle-free `write`/`prin1`/`princ`/`print` bypass XP queues via
  native `ClStream.writeObjectFast`.
- **Flat `ClVal` layout (`D20`):** `Fixnum`, `SFloat`, and `DFloat` live
  directly on `ClVal.cl_val`, cons cells use two mutable `ref` cells, `SINGLE-FLOAT`
  arithmetic rounds via `real_to_single` (`Real32.fromLarge`) with `BinaryFloat`
  for binary32 stream I/O, and `ClToMid` binds `ClVal` datatypes identically to
  `bin/rlisp.support.layer` via `Ty.bindDatatypeDirect`.

## Four-layer packaging, separate compilation, `.rlf` FASLs, and `--whole`

Compiled Common Lisp programs combine up to four prebuilt artifacts:

1. **Frozen SML support layer (`bin/rlisp.support.layer`):** Always linked into
   compiled `.rbc` programs (`registers/` and `stack/` targets, built from
   `lib/language/lisp/runtime/support_layer.build` via `bin/rune --units`).
   Contains `ClVal`, `ClNum`, `ClEqual`, `ClSpecial`, `ClControl`, `ClArray`,
   `ClHashtab`, `ClSubtype` (Baker/BDD `SUBTYPEP`), `ClClosRt`, `ClPathname`,
   `ClStream`, `ClPrims`, and `ClSupport` over `lib/{collections,binary,unicode,
   digest,rational,math/float,bdd,random}`.
2. **On-demand eval/compile layer (`bin/rlisp.eval.layer`):** Built from
   `lib/language/lisp/runtime/eval_runtime.build` (`ClReader`, `ClPackage`,
   `ClExpand`, `ClCore`, `ClFasl`, `ClInterp`, `ClEvalBridge`, `eval_entry.sml`)
   and delta-filtered against `bin/rlisp.support.layer`'s unit identities so
   zero duplicate units or initializers exist. `ClUnits` links it **only** when
   `EVAL`, `LOAD`, `COMPILE`, `COMPILE-FILE`, or runtime `#.` is reachable.
3. **Precompiled per-unit Lisp standard library layer (`bin/rlisp.stdlib.layer`):**
   Emitted by `rlisp --emit-stdlib` (`stdlib.manifest`, `ifaces/*.cli`,
   `registers/*.rbu`, `stack/*.rbu`, plus prelinked `base.rbl` / `base_eval.rbl`).
   Each module under `share/rlisp/ansi/` and `share/rlisp/ext/` is compiled into
   its own `.rbu` unit and `ClIface` metadata so compiling user `.lisp` files
   lower only user code into `Mid` (keeping peak compile RSS under 300 MiB).
   At runtime, built-in primitive symbol-function cells resolve lazily on first
   dynamic reference (`ClSym` + `ClPrims`), and heavy ANSI/extension subsystem
   setup (`setf`, `pathnames`, `clos`, `conditions`, `xp-pprint`, `format`,
   `ext/mop`, `ext/gray-streams`, `ext/extensible-sequences`) registers lazy
   initializers via `%register-subsys`: `ClToMid` eagerly triggers only
   statically referenced subsystems (with dependencies) when `evalReachable` is
   `false`, triggers all registered subsystems when `evalReachable` is `true`,
   and falls back to on-demand lazy initialization on dynamic entrypoints.
4. **Precompiled snapshot (`bin/rlisp.layer`) & `ClStore`:** `make rlisp` warms
   `bin/rlisp.layer` (`UnitStore`, magic `"RLC"` version `1`, separating
   target-independent `unitSettings` from `codeSettings`) across ANSI and
   extension configurations and prunes stale compiler identities with
   `--prune-store`. User builds read from their writable overlay store
   (`.rlisp` beside the root file, or `--store DIR` / `RLISP_STORE`; `--no-store`
   disables it), then `--layer DIR`, then `--snapshot DIR`.

- `--compile-file FILE.lisp [-o OUT.rlf]` (and Lisp `(compile-file ...)`)
  emits portable `"RLF1"` FASL units loadable via `(load ...)`.
- `--whole` bypasses all stores, layers, and snapshots, compiling every standard
  and user unit from source; at `-O0` and `-O1`, compiled `.rbc` output is held
  byte-identical to `bin/rlisp.stdlib.layer` + `bin/rlisp.layer` builds.
- `--whole -O2` unlocks whole-program optimization: reachable standard/extension
  and user `ClCore` units are expanded into a unified program, folded for
  compiled-runtime guards, pruned of unreachable top-level `$defun`s when
  `eval` and dynamic symbol lookup are absent (`ClOpt.optimizeWholeMerged`),
  cross-inlined across stdlib/user boundaries, and lowered as a single unit via
  `ClToMid.lowerWhole` + `ClToMid.compileMidUnit` (or `ClToMid.compileWholeUnit`,
  with `Pass.whole = true` during lowering and `exports = []`); when `eval` or
  dynamic symbol lookup is reachable, stdlib units are compiled in bounded `-O2`
  batches (`Pass.whole = false`) with cross-batch `importedFuns`, linked against
  `bin/rlisp.support.layer` / `bin/rlisp.eval.layer`).
- `--verify-store` recompiles every unit and link fresh and enforces
  byte-for-byte agreement with stored entries.
- `--show-units` prints each unit's and link's `compiled`/`expanded`/`cached`
  status to standard error.
- `--prune-store DIR` drops entries belonging to other compiler identities from
  `DIR`.

## Libraries

`lib/language/lisp/` contains the Rune-only SML compiler and runtime library
(`pkg/pkg.build`, `syntax/syntax.build`, `core/core.build`,
`expand/expand.build`, `runtime/runtime.build`, `runtime/support_layer.build`,
`runtime/eval_runtime.build`, `library/cl_library.sml`, and friend-only
`lower/lower.build`).

Common Lisp standard and opt-in extension sources live under `share/rlisp/`:

- `share/rlisp/ansi/manifest` (20 modules): `boot.lisp`, `control.lisp`,
  `setf.lisp`, `types.lisp`, `numbers.lisp`, `chars.lisp`, `strings.lisp`,
  `conses.lisp`, `arrays.lisp`, `sequences.lisp`, `hashtables.lisp`,
  `loop.lisp`, `defstruct.lisp`, `pathnames.lisp`, `streams.lisp`, `clos.lisp`,
  `conditions.lisp`, `xp-pprint.lisp`, `format.lisp`, and `env.lisp`.
- `share/rlisp/ext/` (5 opt-in modules): `mop.lisp`, `gray-streams.lisp`,
  `pln.lisp`, `extensible-sequences.lisp`, and `os.lisp`.

## Options

`bin/rlisp --help` prints all options. Grouped by role:

**Interactive REPL.**

| Option | What it does |
|---|---|
| `-i`, `--repl` | enter interactive REPL (after loading files / evaluating `-e EXPR`) |
| `-q`, `--quiet` | suppress startup banner and informational messages |
| `--basic` | line-at-a-time mode without raw terminal editing or ANSI escapes |
| `--color[=WHEN]` | colorize output: `auto` (default), `always`, or `never` (bare `--color` is `always`) |
| `--no-init` | skip loading `$XDG_CONFIG_HOME/rlisp/init.lisp` (`~/.config/rlisp/init.lisp`) |
| `--history=FILE` | override REPL history file (`~/.local/state/rlisp/history`) |
| `--no-history` | disable reading and writing REPL history |
| `--keys=emacs\|vi` | line-editing keymap: `emacs` (default) or `vi` |

**Execution and compilation.**

| Option | What it does |
|---|---|
| `FILE.lisp...` | load and execute Common Lisp source file(s) on `ClInterp` (or compile with `-o`) |
| `-e EXPR`, `--eval=EXPR` | evaluate Common Lisp expression `EXPR` (repeatable; prints values when no files are given) |
| `-o FILE` | write compiled `.rbc` bytecode (or `.rlf` with `--compile-file`) |
| `--compile-file` | compile `FILE.lisp` to a portable `.rlf` FASL unit |
| `--read-core FILE` | read `ClCoreText` S-expression IR (repeatable) and run on `ClInterp` or compile with `-o` |
| `--steps=N` | step budget (`N >= 1`) for `ClInterp` execution |
| `-- ARG...` | pass remaining arguments to the Lisp program |

**Language dialect and opt-in extensions.**

| Option | What it does |
|---|---|
| `--language=DIALECT` | select dialect: `ansi` (default, strict ANSI INCITS 226-1994) |
| `--ext=LIST` | enable comma-separated extensions: `mop`, `gray-streams`, `pln`, `extensible-sequences`, `os` |
| `--extensions=modern` | enable all five modern Common Lisp extensions (`--extensions=none` keeps current) |
| `-I DIR`, `--lib-dir=DIR` | add library search directory (repeatable; also accepts `-IDIR`) |

**Inspection, diagnostics, and code generation.**

| Option | What it does |
|---|---|
| `--parse-only` | read input(s) and stop |
| `--expand-only` | expand input(s), run `ClExpandLint`, and stop |
| `--check-only` | expand, lower to `ClCore`, run `ClCoreLint`, and stop |
| `--print` | print read datum(s) |
| `--dump-tokens` | print read nodes with source spans |
| `--dump-ast` | print parsed spanned datums |
| `--dump-expanded` | print macro-expanded `ClCore` forms |
| `--dump-core` | print `ClCore` S-expression IR |
| `--dump-after=STAGE` | dump stage IR: `core`, `clopt`, `cltomid`, `mid`, any `MidPipeline` pass, `lower`, `registers`, `stack`, or `all` |
| `--pass-stats`, `--pass-stats=count` | print stage timing, IR sizes, and optional VM instruction counts to stderr |
| `--lint[=LEVEL]` | check level: `off` or `0`..`3` (bare `--lint` is `2`; honors `RUNE_LINT`) |
| `--fuel=N` | limit middle-end optimization rewrites to `N` |
| `--passes=P,...` | run only these optional `Mid` passes |
| `--with-passes=P,...` | run these optional `Mid` passes beside the level's: one the level goes without, or one that no level runs, all of which `all` names ([ir.md](ir.md), *Passes that no level runs*) |
| `--int-bits=63\|64` | target immediate integer bit width (`63` default) |
| `-O0`, `-O1`, `-O2` | middle-end optimization level (`-O1` default; `-O0` disables optional `ClOpt` and `Mid` passes) |
| `--loopify=MODE` | where Mid's `simplify` puts a self-tail-recursive function called once at its call as a loop: `auto` (default) where it pays, `on` wherever it may be, `off` nowhere; a setting of Mid's optional optimisations shared by every front end ([ir.md](ir.md), *The optional optimisations' settings*), in the code configuration where it is not `auto`. It acts on a whole program only, and rlisp compiles a program a unit at a time, so today it changes no code |
| `--target=registers\|stack` | target VM bytecode (`registers` default, or `stack` for `runevm-stack`) |
| `--native` | with `-o`, make this machine's code of the program too, in `P.nat` beside `P.rbc`, for `runevm --native`, or, where the file is not `P.rbc`, an executable ([native.md](native.md), *The other front ends*) |
| `--native=TARGET` | the same for another machine: `x86_64-linux`, `x86_64-windows` or `aarch64-linux` ([native.md](native.md), *The targets*) |
| `--runtime DIR` | what an executable is linked with (`librunevm.a`, `native-link.txt`), which `bin/rlisp` names |

**Libraries, support layers, store, and identity.**

| Option | What it does |
|---|---|
| `--share DIR` | directory containing Common Lisp stdlib (`bin/rlisp` passes it) |
| `--support DIR` | directory containing frozen SML support layer (`bin/rlisp` passes it) |
| `--eval-support DIR` | directory containing on-demand eval/compile layer (`bin/rlisp` passes it) |
| `--stdlib DIR` | directory containing precompiled `.rbu` stdlib layer (`bin/rlisp` passes it) |
| `--no-stdlib` | do not read a precompiled `.rbu` stdlib layer |
| `--emit-stdlib DIR` | emit precompiled `.rbu`/`.cli` stdlib layer and `base*.rbl` to `DIR` |
| `--store DIR` | read-write unit store directory (default `.rlisp` beside root file; honors `RLISP_STORE`) |
| `--no-store` | do not read or write an overlay store (layers and snapshot only) |
| `--layer DIR` | add read-only store layer (repeatable) |
| `--snapshot DIR` | read-only precompiled library snapshot (`bin/rlisp.layer`; `bin/rlisp` passes it) |
| `--no-snapshot` | ignore any snapshot layer |
| `--whole` | bypass store, layers, and snapshot (per-unit byte-identical at `-O0`/`-O1`; unified whole-program optimization at `-O2`) |
| `--verify-store` | recompile every unit and link fresh and verify byte-identity with stored entries |
| `--show-units` | report `compiled`/`expanded` vs `cached` status per unit and link to stderr |
| `--prune-store DIR` | remove entries of other compiler identities from `DIR` |
| `--identity` | print rlisp's compiler identity digest |
| `--version` | print version and identity |
| `--help`, `-h` | print the usage summary |

Environment variables: `RLISP_STORE` overrides the default `.rlisp` overlay
directory (empty string disables the overlay store, as `--no-store`);
`RLISP_INSTRUCTIONS` prints the compiler's VM instruction count to stderr;
`RUNE_LINT` sets the default lint level when `--lint` is not passed;
`RUNE_BASIC_REPL=1` forces basic REPL mode; `XDG_CONFIG_HOME` / `APPDATA` and
`XDG_STATE_HOME` / `XDG_DATA_HOME` / `LOCALAPPDATA` locate `rlisp/init.lisp`
and `rlisp/history`.

## Dialect strictness and opt-in extensions

Under default `--language=ansi`, `COMMON-LISP` exports strictly the 978
standardized symbols with zero extension packages or non-standard feature
keywords (`*FEATURES*` contains `:ANSI-CL`, `:COMMON-LISP`,
`:IEEE-FLOATING-POINT`, `:RLISP`, `:UNIX` or `:WIN32`, and `:LITTLE-ENDIAN`).

Opt-in modern Common Lisp extensions are enabled via `--ext=...` or
`--extensions=modern`:

| Extension (`--ext=...`) | Package / Feature(s) | Summary |
|---|---|---|
| `mop` | `RLISP-MOP` (`MOP`, `CLOSER-MOP`) / `:RLISP-MOP`, `:CLOSER-MOP` | Full AMOP (Kiczales, des Rivières & Bobrow Ch 5–6): introspection (`class-*`, `slot-definition-*`, `generic-function-*`, `method-*`, `eql-specializer`, `funcallable-standard-object`/`class`) and intercession (`validate-superclass`, `finalize-inheritance`, `compute-slots`, `slot-value-using-class`, `compute-discriminating-function`, `compute-effective-method`, `make-method-lambda`, `ensure-class`/`generic-function-using-class`, dependent protocol) |
| `gray-streams` | `RLISP-GRAY` / `:GRAY-STREAMS` | David Gray (1988) Fundamental Streams protocol (`fundamental-stream`, `stream-read-char`, `stream-write-char`, `stream-read-byte`, `stream-write-byte`, `stream-read-sequence`, `stream-write-sequence`, etc.), integrated with ANSI streams and XP pretty printing |
| `pln` | `RLISP-PLN` / `:PACKAGE-LOCAL-NICKNAMES` | Package-Local Nicknames (`:local-nicknames` in `defpackage`, `package-local-nicknames`, `package-locally-nicknamed-by-list`, `add-package-local-nickname`, `remove-package-local-nickname`) |
| `extensible-sequences` | `RLISP-SEQUENCE` / `:EXTENSIBLE-SEQUENCES` | Christophe Rhodes (2007) User-Extensible Sequences protocol (`make-sequence-like`, `adjust-sequence`, `make-sequence-iterator`, `dosequence`, etc.), integrated with Chapter 17 sequence functions |
| `os` | `RLISP-EXT` (`OS`, `RLISP-OS`, `UIOP-MIN`) / `:RLISP-OS` | Practical OS/process/filesystem utilities over Rune's `os_*`/`proc_*` primitives (`getenv`/`setenv`/`unsetenv`, `command-line-arguments`, `exit`/`quit`, `getcwd`/`chdir`/`current-directory`, `run-program`, `file-stat`/`file-kind`/`file-size`, `make-directory`/`delete-directory`) |

## Conformance, differential oracles, and `clconf`

- **Clause table (`tests/cl/conformance.tsv`):** Tracks all 26 ANSI CLHS
  chapters, all 978 `COMMON-LISP` symbols, `mop.*`, and `ext.*` clauses
  (1,024 rows total).
- **Deviations (`tests/cl/deviations.tsv`):** Records any intentional standard
  departure with its ground (`wrong`, `contradictory`, `ambiguous`, or
  `conceded by the Standard`) and pinned test.
- **Readings (`tests/cl/readings.md`):** Documents normative readings
  (`R1`–`R14`) where the specification leaves choices open or where installed
  differential oracles (**SBCL 2.2.9**, **GNU CLISP 2.49.93** `-ansi`, and
  optional **ECL**) differ.
- **Suites and external runner:** `make test-rlisp` (part of `make check`) runs
  the conformance table audit (`cl/conformance-audit`), unit suites
  (`tests/cl/unit/`), support-layer ABI round-trip (`tests/cl/abi/support_abi.sml`),
  interactive REPL and condition debugger suites (`tests/cl/repl/`), ANSI/CLOS/
  AMOP/extension suites and multi-engine equivalence checks (`ClInterp` ==
  `runevm` Tiers 0/1/2 / `--jit-stress` / `--deopt-stress` == native code
  == `runevm-stack`, `-O0` == `-O2`, `--whole` == snapshot), and differential oracle
  jobs. `make test-lib` runs `bin/rune-lib` over `lib/language/lisp`.
  `bin/rune-external clconf` runs the Tier 5 external runner (`tests/runner/clconf.sml`):
  strict in-tree conformance audit (`1024/1024` rows pinned to `tests/cl/`
  suites, `cl.sym=978`, `Planned=0`, `14` readings, `0` intentional standard
  deviations in `tests/cl/deviations.tsv`), ANSI/CLOS/MOP/ext suites, **Paul
  Dietz's `ansi-test`** (external edge-conformance corpus defaulting to
  `corpus/ansi-test` or `$RUNE_CL_ANSI_TEST`, overridden via `--dir DIR`, or
  skipped cleanly when absent or given `--dir ""`), live differential
  comparisons against `sbcl`, `clisp -ansi`, and optional `ecl`
  (`oracle-ansi-diff`, `oracle-clos-diff`, `oracle-mop-diff`, `oracle-ext-diff`,
  and `oracle-ecl-diff`), and the 20-kernel Gabriel Common Lisp benchmark suite
  (`bench-gabriel`). `ansi-test` runs sharded across all 24 chapters (104
  isolated parallel shards controlled via `--jobs N`, defaulting to compiled
  `runevm --heap-limit 536870912` with zero writes to `corpus/ansi-test`); pass
  `--dir ""` to skip the external corpus during quick conformance/oracle/Gabriel
  runs. See [testing.md](testing.md).
- **In-tree conformance and external Dietz `ansi-test` (`corpus/ansi-test`):**
  The `1024/1024` `Supported` count in `tests/cl/conformance.tsv` measures the
  in-tree conformance sweep pinned to `tests/cl/` (`14` readings in
  `tests/cl/readings.md`, `0` intentional standard departures in
  `tests/cl/deviations.tsv`). Against Paul Dietz's external `ansi-test` suite
  (`bin/rune-external clconf --only=ansi-test --dir corpus/ansi-test --mode compiled`),
  all **21,945** tests across all 24 chapters (104 parallel shards, `--jobs 12`,
  `--heap-limit 536870912`) complete in ~14m38s with **21,934 passing**,
  **0 unexpected failures**, **0 crashes/OOMs/timeouts**, and exactly **11**
  documented standard-reading exclusions verified against live `sbcl 2.2.9`,
  `clisp 2.49.93 -ansi`, and `ecl 21.2.1` (`tests/cl/readings.md` `R11`–`R13`):
  - **8 tests disabled** via Dietz's `:NO-FLOATING-POINT-UNDERFLOW-BY-DEFAULT`
    `:ANSI-SPEC-PROBLEM` note (`EXP.ERROR.8`–`11`, `EXPT.ERROR.8`–`11`):
    IEEE-754 gradual underflow to `0.0` by default, matching SBCL and ECL (`R11`).
  - **2 tests disabled** via Dietz's `:MAKE-CONDITION-WITH-COMPOUND-NAME`
    `:ANSI-SPEC-PROBLEM` note (`MAKE-CONDITION.3`, `MAKE-CONDITION.4`):
    atomic condition type names only, matching SBCL, CLISP, and ECL (`R12`).
  - **1 expected failure** (`SUBTYPEP-COMPLEX.8`): Dietz's `:case2` contradicts
    CLHS §4.2.3 on `(SUBTYPEP '(COMPLEX SINGLE-FLOAT) '(COMPLEX FLOAT))`,
    matching ECL (`R13`).
  - All 56 `(ARRAY NIL)` / `:NIL-VECTORS-ARE-STRINGS` tests pass without
    disabling any note (`R14`).

## Diagnostics

- Reader, readtable, package, lambda-list, expansion, and library errors
  report `FILE:LINE:COL: KIND: MESSAGE` or `rlisp: KIND: MESSAGE` on standard
  error and exit with status `1`.
- Invalid command lines print `rlisp: MESSAGE` and
  `rlisp --help lists supported options` with status `1`.
- Lint, `ClCoreText`, lowering, FASL, support-layer, link ABI, store-damage,
  and internal errors print `rlisp: ...` on standard error with status `1`.
- Uncaught runtime conditions and step-limit exhaustion report
  `rlisp: uncaught condition: CONDITION` or `rlisp: step limit exceeded (N)` on
  standard error and exit with status `1`.

## What rlisp does not do

- **LSP or Rune SML REPL integration:** rlisp provides its own built-in
  interactive Common Lisp REPL and condition debugger (`src/rlisp/repl/`), with
  no integration into Rune's LSP server (`rune-ide`), SML REPL (`rune-repl`),
  `rune-dap`, or `rune-kernel`, matching [rhc](rhc.md), [rprolog](rprolog.md),
  and [rscheme](rscheme.md).
- **Concurrency and weak GC references:** `bordeaux-threads` and
  `trivial-garbage` weak hash tables/finalizers are deferred until Rune's
  concurrent-runtime and weak-GC roadmaps land.
- **Multi-host SML compilation:** `lib/language/lisp` and `src/rlisp` are
  built and tested on Rune alone (`rlisp.plan` in `RUNE_ONLY_PLANS`).
- **Mid or VM changes:** rlisp targets Rune's existing `Mid` and VMs
  unchanged; future optimization opportunities (immediate sub-tagging,
  recursive `JoinRec` loops, unboxed multi-value returns, native binary32
  `Real32` primitives, CLOS wrapper hoisting, binary unit IR codecs) are
  recorded in [plans/language/lisp.md](plans/language/lisp.md) and
  [plans/performance/ir-and-optimization.md](plans/performance/ir-and-optimization.md).
