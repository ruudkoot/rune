# signature PL_TERM

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_TERM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 95 of 95 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/wam/pl\_term\_sig.sml](../../../../../lib/language/prolog/wam/pl_term_sig.sml) |

## Synopsis

```sml
signature PL_TERM
structure PlTerm : PL_TERM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlTerm`](../str/PlTerm.md) | Shared Prolog runtime term representation, interned tables, trail, and cycle-safe term operations (pl\_term\_sig.sml). | [lib/language/prolog/wam/pl\_term.sml](../../../../../lib/language/prolog/wam/pl_term.sml) |

Shared Prolog runtime term representation, interned atom and functor tables,
conditional backtracking trail, forward trail, and cycle-safe term operations.

The [`term`](#type-term) datatype is shared identically between the WAM-lite reference
interpreter and the frozen SML runtime support layer linked by compiled
Prolog programs (`docs/plans/language/prolog.md`, M7 and M8). Unbound
variables carry a monotonic creation identifier for GC-safe ISO standard
order, a choice-point generation stamp for conditional trailing, and an
attribute list for SWI/hProlog attributed variables.

## Contents

[Runtime term representation](#runtime-term-representation) &middot;
[Immediate fixnum integer helpers](#immediate-fixnum-integer-helpers) &middot;
[Well-known atom and blob identifiers](#well-known-atom-and-blob-identifiers) &middot;
[Interned atom and functor tables](#interned-atom-and-functor-tables) &middot;
[Trail, variable state, and attributed wakeups](#trail-variable-state-and-attributed-wakeups) &middot;
[Term construction and cycle-safe operations](#term-construction-and-cycle-safe-operations)

## Interface

<pre>
signature PL_TERM =
sig
  datatype <a href="#type-attr_entry">attr_entry</a> =
      <a href="#con-attrentry">AttrEntry</a> of int * term * attr_entry
    | <a href="#con-attrnil">AttrNil</a>
  and <a href="#type-binding">binding</a> =
      <a href="#con-unbound">Unbound</a> of int * int * attr_entry
    | <a href="#con-bound">Bound</a> of term
  and <a href="#type-term">term</a> =
      <a href="#con-atom">Atom</a> of int
    | <a href="#con-blob">Blob</a> of int * int
    | <a href="#con-dict">Dict</a> of term * (int * term) vector ref
    | <a href="#con-fix">Fix</a> of int
    | <a href="#con-float">Float</a> of real
    | <a href="#con-int">Int</a> of IntInf.int
    | <a href="#con-list">List</a> of term * term
    | <a href="#con-rat">Rat</a> of IntInf.int * IntInf.int
    | <a href="#con-str">Str</a> of int * term vector
    | <a href="#con-str1">Str1</a> of int * term
    | <a href="#con-str2">Str2</a> of int * term * term
    | <a href="#con-str3">Str3</a> of int * term * term * term
    | <a href="#con-string">String</a> of string
    | <a href="#con-var">Var</a> of binding ref
  val <a href="#val-fixmin">fixMin</a> : IntInf.int
  val <a href="#val-fixmax">fixMax</a> : IntInf.int
  val <a href="#val-fitsfixnum">fitsFixnum</a> : IntInf.int -&gt; bool
  val <a href="#val-fromint">fromInt</a> : int -&gt; term
  val <a href="#val-fromintinf">fromIntInf</a> : IntInf.int -&gt; term
  val <a href="#val-tointinf">toIntInf</a> : term -&gt; IntInf.int option
  val <a href="#val-atomnil">atomNil</a> : int
  val <a href="#val-atomcons">atomCons</a> : int
  val <a href="#val-atomcomma">atomComma</a> : int
  val <a href="#val-atomsemi">atomSemi</a> : int
  val <a href="#val-atomarrow">atomArrow</a> : int
  val <a href="#val-atomcut">atomCut</a> : int
  val <a href="#val-atomtrue">atomTrue</a> : int
  val <a href="#val-atomfail">atomFail</a> : int
  val <a href="#val-atomfalse">atomFalse</a> : int
  val <a href="#val-atomerror">atomError</a> : int
  val <a href="#val-atomcolon">atomColon</a> : int
  val <a href="#val-atomcurly">atomCurly</a> : int
  val <a href="#val-atomuser">atomUser</a> : int
  val <a href="#val-atomneck">atomNeck</a> : int
  val <a href="#val-atomeq">atomEq</a> : int
  val <a href="#val-atomattr">atomAttr</a> : int
  val <a href="#val-blobcont">blobCont</a> : int
  val <a href="#val-blobcut">blobCut</a> : int
  val <a href="#val-blobstream">blobStream</a> : int
  val <a href="#val-blobsolver">blobSolver</a> : int
  val <a href="#val-blobtable">blobTable</a> : int
  type <a href="#type-atom_table">atom_table</a>
  type <a href="#type-functor_table">functor_table</a>
  val <a href="#val-newatomtable">newAtomTable</a> : unit -&gt; atom_table
  val <a href="#val-atomtablefromvector">atomTableFromVector</a> : string vector -&gt; atom_table
  val <a href="#val-internatom">internAtom</a> : atom_table * string -&gt; int
  val <a href="#val-lookupatom">lookupAtom</a> : atom_table * string -&gt; int option
  val <a href="#val-atomname">atomName</a> : atom_table * int -&gt; string
  val <a href="#val-atomcount">atomCount</a> : atom_table -&gt; int
  val <a href="#val-atomtabletovector">atomTableToVector</a> : atom_table -&gt; string vector
  val <a href="#val-newfunctortable">newFunctorTable</a> : unit -&gt; functor_table
  val <a href="#val-functortablefromvector">functorTableFromVector</a> : (int * int) vector -&gt; functor_table
  val <a href="#val-internfunctor">internFunctor</a> : functor_table * int * int -&gt; int
  val <a href="#val-lookupfunctor">lookupFunctor</a> : functor_table * int * int -&gt; int option
  val <a href="#val-functorinfo">functorInfo</a> : functor_table * int -&gt; int * int
  val <a href="#val-functorcount">functorCount</a> : functor_table -&gt; int
  val <a href="#val-functortabletovector">functorTableToVector</a> : functor_table -&gt; (int * int) vector
  datatype <a href="#type-occurs_check">occurs_check</a> =
      <a href="#con-occursfalse">OccursFalse</a>
    | <a href="#con-occurstrue">OccursTrue</a>
    | <a href="#con-occurserror">OccursError</a>
  datatype <a href="#type-unify_result">unify_result</a> =
      <a href="#con-unifyok">UnifyOk</a>
    | <a href="#con-unifyfail">UnifyFail</a>
    | <a href="#con-unifyoccurserror">UnifyOccursError</a>
  type <a href="#type-wakeup">wakeup</a> = binding ref * attr_entry * term
  type <a href="#type-forward_trail">forward_trail</a> = (binding ref * binding) vector
  type <a href="#type-state">state</a>
  val <a href="#val-newstate">newState</a> : unit -&gt; state
  val <a href="#val-newstatewith">newStateWith</a> : {<a href="#fld-newstatewith.atoms">atoms</a> : atom_table, <a href="#fld-newstatewith.functors">functors</a> : functor_table, <a href="#fld-newstatewith.occurs_check">occurs_check</a> : occurs_check} -&gt; state
  val <a href="#val-atoms">atoms</a> : state -&gt; atom_table
  val <a href="#val-functors">functors</a> : state -&gt; functor_table
  val <a href="#val-cpgen">cpGen</a> : state -&gt; int
  val <a href="#val-bumpcpgen">bumpCpGen</a> : state -&gt; int
  val <a href="#val-promptdepth">promptDepth</a> : state -&gt; int
  val <a href="#val-enterprompt">enterPrompt</a> : state -&gt; unit
  val <a href="#val-leaveprompt">leavePrompt</a> : state -&gt; unit
  val <a href="#val-setpromptdepth">setPromptDepth</a> : state * int -&gt; unit
  val <a href="#val-occurscheck">occursCheck</a> : state -&gt; occurs_check
  val <a href="#val-setoccurscheck">setOccursCheck</a> : state * occurs_check -&gt; unit
  val <a href="#val-freshvar">freshVar</a> : state -&gt; term
  val <a href="#val-deref">deref</a> : term -&gt; term
  val <a href="#val-bind">bind</a> : state -&gt; binding ref * term -&gt; unit
  val <a href="#val-putattr">putAttr</a> : state -&gt; term * int * term -&gt; bool
  val <a href="#val-getattr">getAttr</a> : term * int -&gt; term option
  val <a href="#val-delattr">delAttr</a> : state -&gt; term * int -&gt; unit
  val <a href="#val-haswakeups">hasWakeups</a> : state -&gt; bool
  val <a href="#val-takewakeups">takeWakeups</a> : state -&gt; wakeup list
  val <a href="#val-clearwakeups">clearWakeups</a> : state -&gt; unit
  val <a href="#val-trailmark">trailMark</a> : state -&gt; int
  val <a href="#val-trailundo">trailUndo</a> : state -&gt; int -&gt; unit
  val <a href="#val-tidytrail">tidyTrail</a> : state * int * int -&gt; unit
  val <a href="#val-trailslice">trailSlice</a> : state -&gt; int -&gt; forward_trail
  val <a href="#val-trailreplay">trailReplay</a> : state -&gt; forward_trail -&gt; unit
  val <a href="#val-mkstr">mkStr</a> : int * term vector -&gt; term
  val <a href="#val-makestr">makeStr</a> : state -&gt; int * term vector -&gt; term
  val <a href="#val-strfunctor">strFunctor</a> : term -&gt; int option
  val <a href="#val-strarity">strArity</a> : term -&gt; int option
  val <a href="#val-strargs">strArgs</a> : term -&gt; term vector option
  val <a href="#val-strarg">strArg</a> : term * int -&gt; term option
  val <a href="#val-makelist">makeList</a> : term list -&gt; term
  val <a href="#val-unify">unify</a> : state -&gt; term * term -&gt; unify_result
  val <a href="#val-unifywithoccurscheck">unifyWithOccursCheck</a> : state -&gt; term * term -&gt; unify_result
  val <a href="#val-termeq">termEq</a> : term * term -&gt; bool
  val <a href="#val-termcompare">termCompare</a> : state -&gt; term * term -&gt; order
  val <a href="#val-acyclicterm">acyclicTerm</a> : term -&gt; bool
  val <a href="#val-ground">ground</a> : term -&gt; bool
  val <a href="#val-termvariables">termVariables</a> : term -&gt; term list
  val <a href="#val-copyterm">copyTerm</a> : state -&gt; term -&gt; term
  val <a href="#val-copyterms">copyTerms</a> : state -&gt; term list -&gt; term list
  val <a href="#val-copyterm3">copyTerm3</a> : state -&gt; term -&gt; term * (term * int * term) list
  val <a href="#val-tostring">toString</a> : state -&gt; term -&gt; string
end
</pre>

## Runtime term representation

### <a name="type-attr_entry"></a>`attr_entry`

```sml
datatype attr_entry =
    AttrEntry of int * term * attr_entry
  | AttrNil
```

A linked list of module-keyed attributes attached to an unbound variable.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-attrentry"></a>`AttrEntry` | `int * term * attr_entry` | module atom id, attribute value, and remaining entries |
| <a name="con-attrnil"></a>`AttrNil` |  | no further attributes |

### <a name="type-binding"></a>`binding`

```sml
datatype binding =
    Unbound of int * int * attr_entry
  | Bound of term
```

The mutable cell state of a logic variable.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unbound"></a>`Unbound` | `int * int * attr_entry` | monotonic var id, creation generation, and attributes |
| <a name="con-bound"></a>`Bound` | `term` | dereferencing link to the bound term |

### <a name="type-term"></a>`term`

```sml
datatype term =
    Atom of int
  | Blob of int * int
  | Dict of term * (int * term) vector ref
  | Fix of int
  | Float of real
  | Int of IntInf.int
  | List of term * term
  | Rat of IntInf.int * IntInf.int
  | Str of int * term vector
  | Str1 of int * term
  | Str2 of int * term * term
  | Str3 of int * term * term * term
  | String of string
  | Var of binding ref
```

A Prolog runtime term; constructors are ordered deterministically for
cross-unit ABI compatibility.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-atom"></a>`Atom` | `int` | interned atom identifier |
| <a name="con-blob"></a>`Blob` | `int * int` | opaque handle: kind tag and handle id |
| <a name="con-dict"></a>`Dict` | `term * (int * term) vector ref` | SWI-7 dict: tag term and mutable sorted key-value pairs |
| <a name="con-fix"></a>`Fix` | `int` | immediate 63-bit signed fixnum integer |
| <a name="con-float"></a>`Float` | `real` | IEEE-754 binary64 floating-point number |
| <a name="con-int"></a>`Int` | `IntInf.int` | arbitrary-precision integer |
| <a name="con-list"></a>`List` | `term * term` | specialized cons cell `[H\|T]` |
| <a name="con-rat"></a>`Rat` | `IntInf.int * IntInf.int` | canonical reduced rational `p/q` with `q > 1` |
| <a name="con-str"></a>`Str` | `int * term vector` | general compound term `f(A1..An)` with arity `0` or `>= 4` |
| <a name="con-str1"></a>`Str1` | `int * term` | flat 1-argument compound term `f(A1)` |
| <a name="con-str2"></a>`Str2` | `int * term * term` | flat 2-argument compound term `f(A1, A2)` |
| <a name="con-str3"></a>`Str3` | `int * term * term * term` | flat 3-argument compound term `f(A1, A2, A3)` |
| <a name="con-string"></a>`String` | `string` | SWI-7 atomic string |
| <a name="con-var"></a>`Var` | `binding ref` | mutable logic variable cell |

## Immediate fixnum integer helpers

### <a name="val-fixmin"></a>`fixMin`

```sml
val fixMin : IntInf.int
```

Minimum integer representable as an immediate [`Fix`](#con-fix) term.

### <a name="val-fixmax"></a>`fixMax`

```sml
val fixMax : IntInf.int
```

Maximum integer representable as an immediate [`Fix`](#con-fix) term.

### <a name="val-fitsfixnum"></a>`fitsFixnum`

```sml
val fitsFixnum : IntInf.int -> bool
```

`fitsFixnum z` returns `true` iff `z` lies in `[fixMin, fixMax]`.

### <a name="val-fromint"></a>`fromInt`

```sml
val fromInt : int -> term
```

`fromInt n` constructs a canonical `Fix n` integer term.

### <a name="val-fromintinf"></a>`fromIntInf`

```sml
val fromIntInf : IntInf.int -> term
```

`fromIntInf z` constructs `Fix (IntInf.toInt z)` when `fitsFixnum z`, or `Int z` otherwise.

### <a name="val-tointinf"></a>`toIntInf`

```sml
val toIntInf : term -> IntInf.int option
```

`toIntInf t` returns `SOME z` when `deref t` is [`Fix`](#con-fix) or [`Int`](#con-int), or `NONE` otherwise.

## Well-known atom and blob identifiers

### <a name="val-atomnil"></a>`atomNil`

```sml
val atomNil : int
```

Atom id `0`, for the empty list atom `"[]"`.

### <a name="val-atomcons"></a>`atomCons`

```sml
val atomCons : int
```

Atom id `1`, for the list cons functor `"."`.

### <a name="val-atomcomma"></a>`atomComma`

```sml
val atomComma : int
```

Atom id `2`, for the conjunction functor `","`.

### <a name="val-atomsemi"></a>`atomSemi`

```sml
val atomSemi : int
```

Atom id `3`, for the disjunction functor `";"`.

### <a name="val-atomarrow"></a>`atomArrow`

```sml
val atomArrow : int
```

Atom id `4`, for the if-then functor `"->"`.

### <a name="val-atomcut"></a>`atomCut`

```sml
val atomCut : int
```

Atom id `5`, for the cut atom `"!"`.

### <a name="val-atomtrue"></a>`atomTrue`

```sml
val atomTrue : int
```

Atom id `6`, for `"true"`.

### <a name="val-atomfail"></a>`atomFail`

```sml
val atomFail : int
```

Atom id `7`, for `"fail"`.

### <a name="val-atomfalse"></a>`atomFalse`

```sml
val atomFalse : int
```

Atom id `8`, for `"false"`.

### <a name="val-atomerror"></a>`atomError`

```sml
val atomError : int
```

Atom id `9`, for `"error"`.

### <a name="val-atomcolon"></a>`atomColon`

```sml
val atomColon : int
```

Atom id `10`, for the module qualification functor `":"`.

### <a name="val-atomcurly"></a>`atomCurly`

```sml
val atomCurly : int
```

Atom id `11`, for the curly-brace atom `"{}"`.

### <a name="val-atomuser"></a>`atomUser`

```sml
val atomUser : int
```

Atom id `12`, for the default user module `"user"`.

### <a name="val-atomneck"></a>`atomNeck`

```sml
val atomNeck : int
```

Atom id `13`, for the clause neck functor `":-"`.

### <a name="val-atomeq"></a>`atomEq`

```sml
val atomEq : int
```

Atom id `14`, for the unification functor `"="`.

### <a name="val-atomattr"></a>`atomAttr`

```sml
val atomAttr : int
```

Atom id `15`, for `"attr"`.

### <a name="val-blobcont"></a>`blobCont`

```sml
val blobCont : int
```

Blob kind tag `0`, for captured delimited continuations.

### <a name="val-blobcut"></a>`blobCut`

```sml
val blobCut : int
```

Blob kind tag `1`, for cut-level handles.

### <a name="val-blobstream"></a>`blobStream`

```sml
val blobStream : int
```

Blob kind tag `2`, for I/O stream handles.

### <a name="val-blobsolver"></a>`blobSolver`

```sml
val blobSolver : int
```

Blob kind tag `3`, for external constraint-solver handles.

### <a name="val-blobtable"></a>`blobTable`

```sml
val blobTable : int
```

Blob kind tag `4`, for tabling handles.

## Interned atom and functor tables

### <a name="type-atom_table"></a>`atom_table`

```sml
type atom_table
```

Mutable table mapping atom names bijectively to sequential integer ids.

### <a name="type-functor_table"></a>`functor_table`

```sml
type functor_table
```

Mutable table mapping `(atom_id, arity)` pairs to sequential functor ids.

### <a name="val-newatomtable"></a>`newAtomTable`

```sml
val newAtomTable : unit -> atom_table
```

`newAtomTable ()` creates an atom table pre-populated with the well-known
atoms `0..15`.

### <a name="val-atomtablefromvector"></a>`atomTableFromVector`

```sml
val atomTableFromVector : string vector -> atom_table
```

`atomTableFromVector v` creates an atom table initialized with the names in
`v` at their exact indices.

### <a name="val-internatom"></a>`internAtom`

```sml
val internAtom : atom_table * string -> int
```

`internAtom (tbl, name)` returns the integer id of `name`, inserting it if
not already present.

### <a name="val-lookupatom"></a>`lookupAtom`

```sml
val lookupAtom : atom_table * string -> int option
```

`lookupAtom (tbl, name)` returns `SOME id` if `name` is interned in `tbl`,
or `NONE` otherwise.

### <a name="val-atomname"></a>`atomName`

```sml
val atomName : atom_table * int -> string
```

`atomName (tbl, id)` returns the string spelling of atom `id`.

**Raises** [`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript) if `id` is out of range.

### <a name="val-atomcount"></a>`atomCount`

```sml
val atomCount : atom_table -> int
```

`atomCount tbl` returns the number of interned atoms in `tbl`.

### <a name="val-atomtabletovector"></a>`atomTableToVector`

```sml
val atomTableToVector : atom_table -> string vector
```

`atomTableToVector tbl` snapshots all interned atoms in id order.

### <a name="val-newfunctortable"></a>`newFunctorTable`

```sml
val newFunctorTable : unit -> functor_table
```

`newFunctorTable ()` creates an empty functor table.

### <a name="val-functortablefromvector"></a>`functorTableFromVector`

```sml
val functorTableFromVector : (int * int) vector -> functor_table
```

`functorTableFromVector v` creates a functor table initialized with the
`(atom_id, arity)` entries in `v` at their exact indices.

### <a name="val-internfunctor"></a>`internFunctor`

```sml
val internFunctor : functor_table * int * int -> int
```

`internFunctor (tbl, atomId, arity)` returns the functor id for
`(atomId, arity)`, inserting it if absent.

### <a name="val-lookupfunctor"></a>`lookupFunctor`

```sml
val lookupFunctor : functor_table * int * int -> int option
```

`lookupFunctor (tbl, atomId, arity)` returns `SOME fid` if
`(atomId, arity)` is interned, or `NONE` otherwise.

### <a name="val-functorinfo"></a>`functorInfo`

```sml
val functorInfo : functor_table * int -> int * int
```

`functorInfo (tbl, fid)` returns `(atomId, arity)` for functor `fid`.

**Raises** [`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript) if `fid` is out of range.

### <a name="val-functorcount"></a>`functorCount`

```sml
val functorCount : functor_table -> int
```

`functorCount tbl` returns the number of interned functors in `tbl`.

### <a name="val-functortabletovector"></a>`functorTableToVector`

```sml
val functorTableToVector : functor_table -> (int * int) vector
```

`functorTableToVector tbl` snapshots all interned functors in id order.

## Trail, variable state, and attributed wakeups

### <a name="type-occurs_check"></a>`occurs_check`

```sml
datatype occurs_check =
    OccursFalse
  | OccursTrue
  | OccursError
```

ISO [`occurs_check`](#type-occurs_check) flag mode governing unification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-occursfalse"></a>`OccursFalse` |  | rational-tree unification without occurs check |
| <a name="con-occurstrue"></a>`OccursTrue` |  | fail unification on an occurs-check cycle |
| <a name="con-occurserror"></a>`OccursError` |  | signal an ISO representation error on an occurs-check cycle |

### <a name="type-unify_result"></a>`unify_result`

```sml
datatype unify_result =
    UnifyOk
  | UnifyFail
  | UnifyOccursError
```

Outcome of unifying two terms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unifyok"></a>`UnifyOk` |  | unification succeeded |
| <a name="con-unifyfail"></a>`UnifyFail` |  | terms do not unify or failed occurs check |
| <a name="con-unifyoccurserror"></a>`UnifyOccursError` |  | occurs check failed under [`OccursError`](#con-occurserror) mode |

### <a name="type-wakeup"></a>`wakeup`

```sml
type wakeup = binding ref * attr_entry * term
```

A pending attributed-variable wakeup: bound variable cell, its prior
attribute list, and the term it was bound to.

### <a name="type-forward_trail"></a>`forward_trail`

```sml
type forward_trail = (binding ref * binding) vector
```

A captured forward trail slice for delimited continuation replay.

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable runtime state holding tables, trail, generation counter, prompt
depth, occurs-check mode, and pending wakeups.

### <a name="val-newstate"></a>`newState`

```sml
val newState : unit -> state
```

`newState ()` creates a fresh runtime state with default atom and functor
tables and [`OccursFalse`](#con-occursfalse).

### <a name="val-newstatewith"></a>`newStateWith`

```sml
val newStateWith : {atoms : atom_table, functors : functor_table, occurs_check : occurs_check} -> state
```

`newStateWith {atoms, functors, occurs_check}` creates a runtime state
initialized with the given tables and occurs-check mode.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newstatewith.atoms"></a>`atoms` | `atom_table` |  |
| <a name="fld-newstatewith.functors"></a>`functors` | `functor_table` |  |
| <a name="fld-newstatewith.occurs_check"></a>`occurs_check` | `occurs_check` |  |

### <a name="val-atoms"></a>`atoms`

```sml
val atoms : state -> atom_table
```

`atoms st` returns the atom table of `st`.

### <a name="val-functors"></a>`functors`

```sml
val functors : state -> functor_table
```

`functors st` returns the functor table of `st`.

### <a name="val-cpgen"></a>`cpGen`

```sml
val cpGen : state -> int
```

`cpGen st` returns the current monotonic choice-point generation.

### <a name="val-bumpcpgen"></a>`bumpCpGen`

```sml
val bumpCpGen : state -> int
```

`bumpCpGen st` increments the choice-point generation counter and returns
the new value.

### <a name="val-promptdepth"></a>`promptDepth`

```sml
val promptDepth : state -> int
```

`promptDepth st` returns the current nesting depth of active `reset`
prompts.

### <a name="val-enterprompt"></a>`enterPrompt`

```sml
val enterPrompt : state -> unit
```

`enterPrompt st` increments the active prompt nesting depth.

### <a name="val-leaveprompt"></a>`leavePrompt`

```sml
val leavePrompt : state -> unit
```

`leavePrompt st` decrements the active prompt nesting depth if positive.

### <a name="val-setpromptdepth"></a>`setPromptDepth`

```sml
val setPromptDepth : state * int -> unit
```

`setPromptDepth (st, depth)` sets the active prompt nesting depth to
`depth`.

### <a name="val-occurscheck"></a>`occursCheck`

```sml
val occursCheck : state -> occurs_check
```

`occursCheck st` returns the current [`occurs_check`](#type-occurs_check) mode of `st`.

### <a name="val-setoccurscheck"></a>`setOccursCheck`

```sml
val setOccursCheck : state * occurs_check -> unit
```

`setOccursCheck (st, mode)` updates the [`occurs_check`](#type-occurs_check) mode of `st`.

### <a name="val-freshvar"></a>`freshVar`

```sml
val freshVar : state -> term
```

`freshVar st` allocates a fresh unbound variable with a monotonic id and
current generation stamp.

### <a name="val-deref"></a>`deref`

```sml
val deref : term -> term
```

`deref t` follows [`Bound`](#con-bound) variable chains to the representative term.

### <a name="val-bind"></a>`bind`

```sml
val bind : state -> binding ref * term -> unit
```

`bind st (cell, value)` binds an unbound `cell` to `value`, conditionally
trailing it and queuing wakeups if it carries attributes.

### <a name="val-putattr"></a>`putAttr`

```sml
val putAttr : state -> term * int * term -> bool
```

`putAttr st (t, modId, attrVal)` attaches or replaces attribute `modId` on
an unbound variable `t`, returning `true`, or `false` if `t` is nonvar.

### <a name="val-getattr"></a>`getAttr`

```sml
val getAttr : term * int -> term option
```

`getAttr (t, modId)` returns `SOME attrVal` if `t` is an unbound variable
with attribute `modId`, or `NONE` otherwise.

### <a name="val-delattr"></a>`delAttr`

```sml
val delAttr : state -> term * int -> unit
```

`delAttr st (t, modId)` removes attribute `modId` from unbound variable `t`
if present, trailing the previous state when needed.

### <a name="val-haswakeups"></a>`hasWakeups`

```sml
val hasWakeups : state -> bool
```

`hasWakeups st` returns `true` when at least one attributed-variable wakeup
is pending.

### <a name="val-takewakeups"></a>`takeWakeups`

```sml
val takeWakeups : state -> wakeup list
```

`takeWakeups st` drains and returns all pending attributed-variable wakeups
in FIFO order.

### <a name="val-clearwakeups"></a>`clearWakeups`

```sml
val clearWakeups : state -> unit
```

`clearWakeups st` discards all pending attributed-variable wakeups.

### <a name="val-trailmark"></a>`trailMark`

```sml
val trailMark : state -> int
```

`trailMark st` returns the current trail watermark index.

### <a name="val-trailundo"></a>`trailUndo`

```sml
val trailUndo : state -> int -> unit
```

`trailUndo st mark` unwinds all trailed cell mutations back to `mark`.

### <a name="val-tidytrail"></a>`tidyTrail`

```sml
val tidyTrail : state * int * int -> unit
```

`tidyTrail (st, mark, cutGen)` compacts obsolete trail entries above `mark`
whose variable creation generation is at least `cutGen`.

Does nothing when `promptDepth st > 0` so active forward trails stay exact.

### <a name="val-trailslice"></a>`trailSlice`

```sml
val trailSlice : state -> int -> forward_trail
```

`trailSlice st mark` captures a forward trail slice recording the current
bindings of all cells trailed since `mark`.

### <a name="val-trailreplay"></a>`trailReplay`

```sml
val trailReplay : state -> forward_trail -> unit
```

`trailReplay st slice` re-applies a captured forward trail slice, trailing
each overwritten cell against the current execution context.

## Term construction and cycle-safe operations

### <a name="val-mkstr"></a>`mkStr`

```sml
val mkStr : int * term vector -> term
```

`mkStr (fid, args)` builds flat [`Str1`](#con-str1), [`Str2`](#con-str2), or [`Str3`](#con-str3) for arities 1..3
and `Str (fid, args)` otherwise; cons lists use [`List`](#con-list) explicitly.

### <a name="val-makestr"></a>`makeStr`

```sml
val makeStr : state -> int * term vector -> term
```

`makeStr st (fid, args)` builds `List (a0, a1)` when `fid` is `"."/2`, and
dispatches via [`mkStr`](#val-mkstr) to [`Str1`](#con-str1)/[`Str2`](#con-str2)/[`Str3`](#con-str3)/[`Str`](#con-str) otherwise.

### <a name="val-strfunctor"></a>`strFunctor`

```sml
val strFunctor : term -> int option
```

`strFunctor t` returns `SOME fid` if `deref t` is [`Str`](#con-str), [`Str1`](#con-str1), [`Str2`](#con-str2),
or [`Str3`](#con-str3), and `NONE` otherwise.

### <a name="val-strarity"></a>`strArity`

```sml
val strArity : term -> int option
```

`strArity t` returns `SOME arity` if `deref t` is [`Str`](#con-str), [`Str1`](#con-str1), [`Str2`](#con-str2),
or [`Str3`](#con-str3), and `NONE` otherwise.

### <a name="val-strargs"></a>`strArgs`

```sml
val strArgs : term -> term vector option
```

`strArgs t` returns `SOME args` as a vector if `deref t` is [`Str`](#con-str), [`Str1`](#con-str1),
[`Str2`](#con-str2), or [`Str3`](#con-str3), and `NONE` otherwise.

### <a name="val-strarg"></a>`strArg`

```sml
val strArg : term * int -> term option
```

`strArg (t, i)` returns `SOME arg` for zero-based argument `i` of a
[`Str`](#con-str), [`Str1`](#con-str1), [`Str2`](#con-str2), [`Str3`](#con-str3), or [`List`](#con-list) term, and `NONE` otherwise.

### <a name="val-makelist"></a>`makeList`

```sml
val makeList : term list -> term
```

`makeList ts` builds a proper Prolog list from `ts` terminated by
`Atom atomNil`.

### <a name="val-unify"></a>`unify`

```sml
val unify : state -> term * term -> unify_result
```

`unify st (t1, t2)` unifies `t1` and `t2` according to `st`'s
[`occurs_check`](#type-occurs_check) mode, rolling back partial bindings on failure.

### <a name="val-unifywithoccurscheck"></a>`unifyWithOccursCheck`

```sml
val unifyWithOccursCheck : state -> term * term -> unify_result
```

`unifyWithOccursCheck st (t1, t2)` unifies `t1` and `t2` with strict occurs
checking regardless of `st`'s current flag.

### <a name="val-termeq"></a>`termEq`

```sml
val termEq : term * term -> bool
```

`termEq (t1, t2)` tests cycle-safe structural term identity (`==/2`).

### <a name="val-termcompare"></a>`termCompare`

```sml
val termCompare : state -> term * term -> order
```

`termCompare st (t1, t2)` compares `t1` and `t2` under cycle-safe ISO
7\.2.1 standard term order (`@<`).

### <a name="val-acyclicterm"></a>`acyclicTerm`

```sml
val acyclicTerm : term -> bool
```

`acyclicTerm t` returns `true` iff `t` contains no cycles.

### <a name="val-ground"></a>`ground`

```sml
val ground : term -> bool
```

`ground t` returns `true` iff `t` contains no unbound variables, terminating
on cyclic terms.

### <a name="val-termvariables"></a>`termVariables`

```sml
val termVariables : term -> term list
```

`termVariables t` returns the distinct unbound variables of `t` in
left-to-right first-occurrence order, terminating on cyclic terms.

### <a name="val-copyterm"></a>`copyTerm`

```sml
val copyTerm : state -> term -> term
```

`copyTerm st t` copies `t` with fresh variables, preserving sharing and
cycles while stripping attributes.

### <a name="val-copyterms"></a>`copyTerms`

```sml
val copyTerms : state -> term list -> term list
```

`copyTerms st ts` copies a list of terms together under one shared variable
renaming map, preserving cross-term sharing and cycles.

### <a name="val-copyterm3"></a>`copyTerm3`

```sml
val copyTerm3 : state -> term -> term * (term * int * term) list
```

`copyTerm3 st t` copies `t` without attributes and returns the extracted
`(copiedVar, modAtomId, copiedAttrVal)` triples in deterministic order.

### <a name="val-tostring"></a>`toString`

```sml
val toString : state -> term -> string
```

`toString st t` formats `t` as a readable, cycle-safe diagnostic string.

---

<sub>Generated by runedoc from lib/language/prolog/wam/pl\_term\_sig.sml; do not edit.</sub>
