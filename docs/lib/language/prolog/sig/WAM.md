# signature WAM

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **WAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/wam/wam\_sig.sml](../../../../../lib/language/prolog/wam/wam_sig.sml) |

## Synopsis

```sml
signature WAM
structure Wam : WAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Wam`](../str/Wam.md) | WAM-lite intermediate language datatypes and inspection utilities (wam\_sig.sml). | [lib/language/prolog/wam/wam.sml](../../../../../lib/language/prolog/wam/wam.sml) |

WAM-lite intermediate language for rprolog (docs/plans/language/prolog.md,
D2 and M7).

WAM-lite retains classic WAM head/body unification, two-stream read/write
structure matching, first-argument indexing, choice-point chains, cut
levels, exceptions, and delimited control, while omitting WAM stack frames,
permanent Y variables, and heap-top resets that Rune's Mid closure
conversion and generational GC handle automatically.

## Contents

[Identifiers and annotations](#identifiers-and-annotations) &middot;
[Instructions](#instructions) &middot;
[Blocks, procedures, and programs](#blocks-procedures-and-programs) &middot;
[Inspection utilities](#inspection-utilities)

## Interface

<pre>
signature WAM =
sig
  type <a href="#type-pi">pi</a> = {<a href="#fld-pi.module">module</a> : string, <a href="#fld-pi.name">name</a> : string, <a href="#fld-pi.arity">arity</a> : int}
  datatype <a href="#type-det">det</a> =
      <a href="#con-det">Det</a>
    | <a href="#con-semidet">Semidet</a>
    | <a href="#con-multi">Multi</a>
    | <a href="#con-nondet">Nondet</a>
  type <a href="#type-reg">reg</a> = int
  type <a href="#type-lbl">lbl</a> = int
  datatype <a href="#type-instr">instr</a> =
      <a href="#con-getvar">GetVar</a> of reg * reg
    | <a href="#con-getval">GetVal</a> of reg * reg
    | <a href="#con-getatom">GetAtom</a> of int * reg
    | <a href="#con-getint">GetInt</a> of IntInf.int * reg
    | <a href="#con-getfloat">GetFloat</a> of real * reg
    | <a href="#con-getstring">GetString</a> of string * reg
    | <a href="#con-getrat">GetRat</a> of IntInf.int * IntInf.int * reg
    | <a href="#con-getlist">GetList</a> of reg * reg * reg
    | <a href="#con-getstr">GetStr</a> of int * int * reg * reg list
    | <a href="#con-putvar">PutVar</a> of reg
    | <a href="#con-putatom">PutAtom</a> of reg * int
    | <a href="#con-putint">PutInt</a> of reg * IntInf.int
    | <a href="#con-putfloat">PutFloat</a> of reg * real
    | <a href="#con-putstring">PutString</a> of reg * string
    | <a href="#con-putrat">PutRat</a> of reg * IntInf.int * IntInf.int
    | <a href="#con-putlist">PutList</a> of reg * reg * reg
    | <a href="#con-putstr">PutStr</a> of reg * int * reg list
    | <a href="#con-putdict">PutDict</a> of reg * reg * (int * reg) list
    | <a href="#con-switchonterm">SwitchOnTerm</a> of {
        <a href="#fld-switchonterm.arg">arg</a> : reg,
        <a href="#fld-switchonterm.l_var">l_var</a> : lbl option,
        <a href="#fld-switchonterm.l_atom">l_atom</a> : lbl option,
        <a href="#fld-switchonterm.l_int">l_int</a> : lbl option,
        <a href="#fld-switchonterm.l_float">l_float</a> : lbl option,
        <a href="#fld-switchonterm.l_list">l_list</a> : lbl option,
        <a href="#fld-switchonterm.l_str">l_str</a> : lbl option,
        <a href="#fld-switchonterm.l_other">l_other</a> : lbl option
      }
    | <a href="#con-switchonconst">SwitchOnConst</a> of {
        <a href="#fld-switchonconst.arg">arg</a> : reg,
        <a href="#fld-switchonconst.atoms">atoms</a> : (int * lbl) list,
        <a href="#fld-switchonconst.ints">ints</a> : (IntInf.int * lbl) list,
        <a href="#fld-switchonconst.default">default</a> : lbl option
      }
    | <a href="#con-switchonstruct">SwitchOnStruct</a> of {
        <a href="#fld-switchonstruct.arg">arg</a> : reg,
        <a href="#fld-switchonstruct.table">table</a> : (int * lbl) list,
        <a href="#fld-switchonstruct.default">default</a> : lbl option
      }
    | <a href="#con-try">Try</a> of lbl * lbl
    | <a href="#con-retry">Retry</a> of lbl * lbl
    | <a href="#con-trust">Trust</a> of lbl
    | <a href="#con-jump">Jump</a> of lbl
    | <a href="#con-getlevel">GetLevel</a> of reg
    | <a href="#con-cut">Cut</a> of reg
    | <a href="#con-neckcut">NeckCut</a>
    | <a href="#con-call">Call</a> of pi * reg list * lbl
    | <a href="#con-execute">Execute</a> of pi * reg list
    | <a href="#con-proceed">Proceed</a>
    | <a href="#con-fail">Fail</a>
    | <a href="#con-directcall">DirectCall</a> of pi * reg list * reg option
    | <a href="#con-branchbool">BranchBool</a> of reg * lbl * lbl
    | <a href="#con-catch">Catch</a> of lbl * reg * lbl
    | <a href="#con-throw">Throw</a> of reg
    | <a href="#con-reset">Reset</a> of lbl * reg * reg * lbl
    | <a href="#con-shift">Shift</a> of reg
    | <a href="#con-builtin">Builtin</a> of string * reg list * reg option
    | <a href="#con-span">Span</a> of string * int * int
  type <a href="#type-block">block</a> = {
    <a href="#fld-block.label">label</a> : lbl,
    <a href="#fld-block.instrs">instrs</a> : instr list
  }
  type <a href="#type-proc">proc</a> = {
    <a href="#fld-proc.pi">pi</a> : pi,
    <a href="#fld-proc.det">det</a> : det,
    <a href="#fld-proc.shift_free">shift_free</a> : bool,
    <a href="#fld-proc.dynamic">dynamic</a> : bool,
    <a href="#fld-proc.arity">arity</a> : int,
    <a href="#fld-proc.nregs">nregs</a> : int,
    <a href="#fld-proc.entry">entry</a> : lbl,
    <a href="#fld-proc.blocks">blocks</a> : block list
  }
  type <a href="#type-program">program</a> = {
    <a href="#fld-program.atoms">atoms</a> : string vector,
    <a href="#fld-program.functors">functors</a> : (int * int) vector,
    <a href="#fld-program.procs">procs</a> : proc list,
    <a href="#fld-program.init">init</a> : pi list
  }
  val <a href="#val-pieq">piEq</a> : pi * pi -&gt; bool
  val <a href="#val-picompare">piCompare</a> : pi * pi -&gt; order
  val <a href="#val-pitostring">piToString</a> : pi -&gt; string
  val <a href="#val-isterminator">isTerminator</a> : instr -&gt; bool
  val <a href="#val-targetlabels">targetLabels</a> : instr -&gt; lbl list
  val <a href="#val-usedregs">usedRegs</a> : instr -&gt; reg list
  val <a href="#val-findproc">findProc</a> : program * pi -&gt; proc option
  val <a href="#val-findblock">findBlock</a> : proc * lbl -&gt; block option
end
</pre>

## Identifiers and annotations

### <a name="type-pi"></a>`pi`

```sml
type pi = {module : string, name : string, arity : int}
```

A fully qualified predicate indicator: module, functor name, and arity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pi.module"></a>`module` | `string` |  |
| <a name="fld-pi.name"></a>`name` | `string` |  |
| <a name="fld-pi.arity"></a>`arity` | `int` |  |

### <a name="type-det"></a>`det`

```sml
datatype det =
    Det
  | Semidet
  | Multi
  | Nondet
```

Static determinism classification of a compiled procedure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-det"></a>`Det` |  | succeeds exactly once or throws |
| <a name="con-semidet"></a>`Semidet` |  | succeeds at most once |
| <a name="con-multi"></a>`Multi` |  | succeeds one or more times |
| <a name="con-nondet"></a>`Nondet` |  | succeeds zero or more times |

### <a name="type-reg"></a>`reg`

```sml
type reg = int
```

A virtual register index within a procedure, zero-based.

### <a name="type-lbl"></a>`lbl`

```sml
type lbl = int
```

A basic-block label within a procedure, non-negative.

## Instructions

### <a name="type-instr"></a>`instr`

```sml
datatype instr =
    GetVar of reg * reg
  | GetVal of reg * reg
  | GetAtom of int * reg
  | GetInt of IntInf.int * reg
  | GetFloat of real * reg
  | GetString of string * reg
  | GetRat of IntInf.int * IntInf.int * reg
  | GetList of reg * reg * reg
  | GetStr of int * int * reg * reg list
  | PutVar of reg
  | PutAtom of reg * int
  | PutInt of reg * IntInf.int
  | PutFloat of reg * real
  | PutString of reg * string
  | PutRat of reg * IntInf.int * IntInf.int
  | PutList of reg * reg * reg
  | PutStr of reg * int * reg list
  | PutDict of reg * reg * (int * reg) list
  | SwitchOnTerm of {
      arg : reg,
      l_var : lbl option,
      l_atom : lbl option,
      l_int : lbl option,
      l_float : lbl option,
      l_list : lbl option,
      l_str : lbl option,
      l_other : lbl option
    }
  | SwitchOnConst of {
      arg : reg,
      atoms : (int * lbl) list,
      ints : (IntInf.int * lbl) list,
      default : lbl option
    }
  | SwitchOnStruct of {
      arg : reg,
      table : (int * lbl) list,
      default : lbl option
    }
  | Try of lbl * lbl
  | Retry of lbl * lbl
  | Trust of lbl
  | Jump of lbl
  | GetLevel of reg
  | Cut of reg
  | NeckCut
  | Call of pi * reg list * lbl
  | Execute of pi * reg list
  | Proceed
  | Fail
  | DirectCall of pi * reg list * reg option
  | BranchBool of reg * lbl * lbl
  | Catch of lbl * reg * lbl
  | Throw of reg
  | Reset of lbl * reg * reg * lbl
  | Shift of reg
  | Builtin of string * reg list * reg option
  | Span of string * int * int
```

A WAM-lite instruction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-getvar"></a>`GetVar` | `reg * reg` | copy `src` into `dst`: `GetVar (dst, src)` |
| <a name="con-getval"></a>`GetVal` | `reg * reg` | unify registers `r1` and `r2` |
| <a name="con-getatom"></a>`GetAtom` | `int * reg` | unify atom `atomId` with register `r` |
| <a name="con-getint"></a>`GetInt` | `IntInf.int * reg` | unify integer `z` with register `r` |
| <a name="con-getfloat"></a>`GetFloat` | `real * reg` | unify float `f` with register `r` |
| <a name="con-getstring"></a>`GetString` | `string * reg` | unify SWI-7 string `s` with register `r` |
| <a name="con-getrat"></a>`GetRat` | `IntInf.int * IntInf.int * reg` | unify rational `p/q` with register `r` |
| <a name="con-getlist"></a>`GetList` | `reg * reg * reg` | two-stream read/write list match: `GetList (src, head, tail)` |
| <a name="con-getstr"></a>`GetStr` | `int * int * reg * reg list` | two-stream read/write compound match: `GetStr (fid, arity, src, args)` |
| <a name="con-putvar"></a>`PutVar` | `reg` | allocate a fresh unbound variable into `dst` |
| <a name="con-putatom"></a>`PutAtom` | `reg * int` | store atom `atomId` into `dst` |
| <a name="con-putint"></a>`PutInt` | `reg * IntInf.int` | store integer `z` into `dst` |
| <a name="con-putfloat"></a>`PutFloat` | `reg * real` | store float `f` into `dst` |
| <a name="con-putstring"></a>`PutString` | `reg * string` | store SWI-7 string `s` into `dst` |
| <a name="con-putrat"></a>`PutRat` | `reg * IntInf.int * IntInf.int` | store rational `p/q` into `dst` |
| <a name="con-putlist"></a>`PutList` | `reg * reg * reg` | build cons cell `[head\|tail]` into `dst`: `PutList (dst, head, tail)` |
| <a name="con-putstr"></a>`PutStr` | `reg * int * reg list` | build compound term into `dst`: `PutStr (dst, fid, args)` |
| <a name="con-putdict"></a>`PutDict` | `reg * reg * (int * reg) list` | build SWI-7 dict into `dst` from `tag` and `(keyAtomId, valReg)` entries |
| <a name="con-switchonterm"></a>`SwitchOnTerm` | `{ arg : reg, l_var : lbl option, l_atom : lbl option, l_int : lbl option, l_float : lbl option, l_list : lbl option, l_str : lbl option, l_other : lbl option }` | first-argument type dispatch terminator |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.arg"></a>`arg` | `reg` | register to inspect |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.l_var"></a>`l_var` | `lbl option` | branch when unbound variable |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.l_atom"></a>`l_atom` | `lbl option` | branch when atom |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.l_int"></a>`l_int` | `lbl option` | branch when integer |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.l_float"></a>`l_float` | `lbl option` | branch when float |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.l_list"></a>`l_list` | `lbl option` | branch when cons cell |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.l_str"></a>`l_str` | `lbl option` | branch when compound structure |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonterm.l_other"></a>`l_other` | `lbl option` | branch when string, rational, blob, or dict |
| <a name="con-switchonconst"></a>`SwitchOnConst` | `{ arg : reg, atoms : (int * lbl) list, ints : (IntInf.int * lbl) list, default : lbl option }` | constant dispatch terminator |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonconst.arg"></a>`arg` | `reg` | register to inspect |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonconst.atoms"></a>`atoms` | `(int * lbl) list` | atom id dispatch table |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonconst.ints"></a>`ints` | `(IntInf.int * lbl) list` | integer dispatch table |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonconst.default"></a>`default` | `lbl option` | fallback label when no entry matches |
| <a name="con-switchonstruct"></a>`SwitchOnStruct` | `{ arg : reg, table : (int * lbl) list, default : lbl option }` | structure functor dispatch terminator |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonstruct.arg"></a>`arg` | `reg` | register to inspect |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonstruct.table"></a>`table` | `(int * lbl) list` | functor id dispatch table |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-switchonstruct.default"></a>`default` | `lbl option` | fallback label when no entry matches |
| <a name="con-try"></a>`Try` | `lbl * lbl` | push choice point for `alt` and jump to `body`: `Try (body, alt)` |
| <a name="con-retry"></a>`Retry` | `lbl * lbl` | update choice point to `alt` and jump to `body`: `Retry (body, alt)` |
| <a name="con-trust"></a>`Trust` | `lbl` | jump to final alternative `body` without pushing a choice point |
| <a name="con-jump"></a>`Jump` | `lbl` | unconditional jump to `target` |
| <a name="con-getlevel"></a>`GetLevel` | `reg` | save the enclosing cut level into `dst` |
| <a name="con-cut"></a>`Cut` | `reg` | cut choice points back to the level stored in `r` |
| <a name="con-neckcut"></a>`NeckCut` |  | cut choice points back to the current procedure entry level |
| <a name="con-call"></a>`Call` | `pi * reg list * lbl` | CPS call to `callee` with `args`, continuing at `cont` on success |
| <a name="con-execute"></a>`Execute` | `pi * reg list` | tail call to `callee` with `args` |
| <a name="con-proceed"></a>`Proceed` |  | succeed and invoke the active success continuation |
| <a name="con-fail"></a>`Fail` |  | fail and invoke the active failure continuation |
| <a name="con-directcall"></a>`DirectCall` | `pi * reg list * reg option` | shift-free [`Det`](#con-det)/[`Semidet`](#con-semidet) call; `SOME r` captures boolean result |
| <a name="con-branchbool"></a>`BranchBool` | `reg * lbl * lbl` | branch to `onTrue` or `onFalse` on boolean register `r` |
| <a name="con-catch"></a>`Catch` | `lbl * reg * lbl` | run `body` with exception handler `handler` receiving ball in `ballReg` |
| <a name="con-throw"></a>`Throw` | `reg` | raise the term in `ballReg` to the innermost catcher |
| <a name="con-reset"></a>`Reset` | `lbl * reg * reg * lbl` | run `body` under a prompt, continuing at `after` with `ballReg` and `contReg` |
| <a name="con-shift"></a>`Shift` | `reg` | suspend to the innermost [`Reset`](#con-reset) prompt with the term in `ballReg` |
| <a name="con-builtin"></a>`Builtin` | `string * reg list * reg option` | invoke named runtime builtin with `args` and optional destination register |
| <a name="con-span"></a>`Span` | `string * int * int` | source position annotation: file path, line, and column |

## Blocks, procedures, and programs

### <a name="type-block"></a>`block`

```sml
type block = {
  label : lbl,
  instrs : instr list
}
```

A labeled basic block ending in a terminator instruction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-block.label"></a>`label` | `lbl` | unique label within the enclosing procedure |
| <a name="fld-block.instrs"></a>`instrs` | `instr list` | non-empty sequence of instructions |

### <a name="type-proc"></a>`proc`

```sml
type proc = {
  pi : pi,
  det : det,
  shift_free : bool,
  dynamic : bool,
  arity : int,
  nregs : int,
  entry : lbl,
  blocks : block list
}
```

A compiled Prolog procedure in WAM-lite form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-proc.pi"></a>`pi` | `pi` | qualified predicate indicator |
| <a name="fld-proc.det"></a>`det` | `det` | determinism classification |
| <a name="fld-proc.shift_free"></a>`shift_free` | `bool` | true when no unhandled [`Shift`](#con-shift) can escape |
| <a name="fld-proc.dynamic"></a>`dynamic` | `bool` | true for dynamic database predicates |
| <a name="fld-proc.arity"></a>`arity` | `int` | number of arguments, matching `#arity pi` |
| <a name="fld-proc.nregs"></a>`nregs` | `int` | total virtual register slots, at least `arity` |
| <a name="fld-proc.entry"></a>`entry` | `lbl` | entry basic-block label |
| <a name="fld-proc.blocks"></a>`blocks` | `block list` | basic blocks comprising the procedure |

### <a name="type-program"></a>`program`

```sml
type program = {
  atoms : string vector,
  functors : (int * int) vector,
  procs : proc list,
  init : pi list
}
```

A self-contained WAM-lite program unit.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-program.atoms"></a>`atoms` | `string vector` | interned atom spelling table |
| <a name="fld-program.functors"></a>`functors` | `(int * int) vector` | interned `(atomId, arity)` functor table |
| <a name="fld-program.procs"></a>`procs` | `proc list` | procedure definitions |
| <a name="fld-program.init"></a>`init` | `pi list` | initialization goals executed in order |

## Inspection utilities

### <a name="val-pieq"></a>`piEq`

```sml
val piEq : pi * pi -> bool
```

`piEq (a, b)` returns `true` iff `a` and `b` denote the same predicate.

### <a name="val-picompare"></a>`piCompare`

```sml
val piCompare : pi * pi -> order
```

`piCompare (a, b)` orders predicate indicators lexicographically by
module, name, and arity.

### <a name="val-pitostring"></a>`piToString`

```sml
val piToString : pi -> string
```

`piToString pi` formats `pi` as `"module:name/arity"`.

### <a name="val-isterminator"></a>`isTerminator`

```sml
val isTerminator : instr -> bool
```

`isTerminator instr` returns `true` iff `instr` ends a basic block.

### <a name="val-targetlabels"></a>`targetLabels`

```sml
val targetLabels : instr -> lbl list
```

`targetLabels instr` lists all basic-block labels referenced by `instr`
in deterministic order.

### <a name="val-usedregs"></a>`usedRegs`

```sml
val usedRegs : instr -> reg list
```

`usedRegs instr` lists all register indices referenced by `instr` in
deterministic order.

### <a name="val-findproc"></a>`findProc`

```sml
val findProc : program * pi -> proc option
```

`findProc (prog, pi)` returns `SOME proc` if `pi` is defined in `prog`,
or `NONE` otherwise.

### <a name="val-findblock"></a>`findBlock`

```sml
val findBlock : proc * lbl -> block option
```

`findBlock (proc, label)` returns `SOME block` if `label` exists in
`proc`, or `NONE` otherwise.

---

<sub>Generated by runedoc from lib/language/prolog/wam/wam\_sig.sml; do not edit.</sub>
