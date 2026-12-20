# signature PL_DB

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_DB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_db\_sig.sml](../../../../../lib/language/prolog/runtime/pl_db_sig.sml) |

## Synopsis

```sml
signature PL_DB
structure PlDb : PL_DB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlDb`](../str/PlDb.md) | ISO/IEC 13211-1 Clause 7.5.4 Logical Update View dynamic database (pl\_db\_sig.sml). | [lib/language/prolog/runtime/pl\_db.sml](../../../../../lib/language/prolog/runtime/pl_db.sml) |

ISO/IEC 13211-1 Clause 7.5.4 Logical Update View dynamic database
(docs/plans/language/prolog.md, D19 and M12).

Maintains dynamic clauses stamped with monotonic birth and death generations
(`born`, `dead`) so active calls and `clause/2`/`retract/1` activations see
an immutable snapshot frozen at call entry, unaffected by subsequent
[`asserta`](#val-asserta), [`assertz`](#val-assertz), `retract`, `retractall`, or [`abolish`](#val-abolish) mutations.
Supports first-argument indexing, predicate property metadata, and a
mutation callback hook for incremental SLG tabling.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Lifecycle and hooks](#lifecycle-and-hooks) &middot;
[Key extraction and clause copying](#key-extraction-and-clause-copying) &middot;
[Predicate properties and queries](#predicate-properties-and-queries) &middot;
[Logical Update View mutations and snapshots](#logical-update-view-mutations-and-snapshots)

## Interface

<pre>
signature PL_DB =
sig
  datatype <a href="#type-first_arg_key">first_arg_key</a> =
      <a href="#con-keyvar">KeyVar</a>
    | <a href="#con-keyatom">KeyAtom</a> of int
    | <a href="#con-keyint">KeyInt</a> of IntInf.int
    | <a href="#con-keylist">KeyList</a>
    | <a href="#con-keystr">KeyStr</a> of int
    | <a href="#con-keystring">KeyString</a> of string
    | <a href="#con-keyother">KeyOther</a>
  datatype <a href="#type-pred_prop">pred_prop</a> =
      <a href="#con-propdynamic">PropDynamic</a>
    | <a href="#con-propstatic">PropStatic</a>
    | <a href="#con-propmultifile">PropMultifile</a>
    | <a href="#con-propdiscontiguous">PropDiscontiguous</a>
    | <a href="#con-propbuiltin">PropBuiltIn</a>
    | <a href="#con-propincremental">PropIncremental</a>
    | <a href="#con-proptabled">PropTabled</a>
    | <a href="#con-propexported">PropExported</a>
    | <a href="#con-propimportedfrom">PropImportedFrom</a> of string
    | <a href="#con-propmetapredicate">PropMetaPredicate</a> of PlTerm.term
  type <a href="#type-clause_rec">clause_rec</a> = {
    <a href="#fld-clause_rec.id">id</a> : int,
    <a href="#fld-clause_rec.head">head</a> : PlTerm.term,
    <a href="#fld-clause_rec.body">body</a> : PlTerm.term,
    <a href="#fld-clause_rec.born">born</a> : int,
    <a href="#fld-clause_rec.dead">dead</a> : int option ref,
    <a href="#fld-clause_rec.firstargkey">firstArgKey</a> : first_arg_key
  }
  type <a href="#type-snapshot">snapshot</a> = {
    <a href="#fld-snapshot.gen">gen</a> : int,
    <a href="#fld-snapshot.clauses">clauses</a> : clause_rec list
  }
  type <a href="#type-state">state</a>
  exception <a href="#exn-dberror">DbError</a> of PlTerm.term
  val <a href="#val-create">create</a> : unit -&gt; state
  val <a href="#val-currentgen">currentGen</a> : state -&gt; int
  val <a href="#val-setonmutation">setOnMutation</a> : state * (Wam.pi -&gt; unit) option -&gt; unit
  val <a href="#val-keyofterm">keyOfTerm</a> : PlTerm.term -&gt; first_arg_key
  val <a href="#val-firstargkeyofhead">firstArgKeyOfHead</a> : PlTerm.term -&gt; first_arg_key
  val <a href="#val-copyclause">copyClause</a> : PlTerm.state * clause_rec -&gt; PlTerm.term * PlTerm.term
  val <a href="#val-declareprop">declareProp</a> : state * Wam.pi * pred_prop -&gt; unit
  val <a href="#val-hasprop">hasProp</a> : state * Wam.pi * pred_prop -&gt; bool
  val <a href="#val-predprops">predProps</a> : state * Wam.pi -&gt; pred_prop list
  val <a href="#val-isdynamic">isDynamic</a> : state * Wam.pi -&gt; bool
  val <a href="#val-isstatic">isStatic</a> : state * Wam.pi -&gt; bool
  val <a href="#val-currentpredicates">currentPredicates</a> : state -&gt; Wam.pi list
  val <a href="#val-asserta">asserta</a> : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -&gt; int
  val <a href="#val-assertz">assertz</a> : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -&gt; int
  val <a href="#val-snapshot">snapshot</a> : state * Wam.pi * PlTerm.term option -&gt; snapshot
  val <a href="#val-retractbyid">retractById</a> : state * Wam.pi * int -&gt; bool
  val <a href="#val-retractfirst">retractFirst</a> : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -&gt; bool
  val <a href="#val-retractall">retractAll</a> : state * PlTerm.state * Wam.pi * PlTerm.term -&gt; int
  val <a href="#val-abolish">abolish</a> : state * PlTerm.state * Wam.pi -&gt; unit
end
</pre>

## Types and exceptions

### <a name="type-first_arg_key"></a>`first_arg_key`

```sml
datatype first_arg_key =
    KeyVar
  | KeyAtom of int
  | KeyInt of IntInf.int
  | KeyList
  | KeyStr of int
  | KeyString of string
  | KeyOther
```

First-argument index key extracted from a clause head or call argument.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-keyvar"></a>`KeyVar` |  | unbound variable or 0-arity predicate |
| <a name="con-keyatom"></a>`KeyAtom` | `int` | interned atom id |
| <a name="con-keyint"></a>`KeyInt` | `IntInf.int` | arbitrary-precision integer |
| <a name="con-keylist"></a>`KeyList` |  | cons cell `[H\|T]` |
| <a name="con-keystr"></a>`KeyStr` | `int` | interned functor id |
| <a name="con-keystring"></a>`KeyString` | `string` | SWI-7 atomic string |
| <a name="con-keyother"></a>`KeyOther` |  | float, rational, dict, or blob |

### <a name="type-pred_prop"></a>`pred_prop`

```sml
datatype pred_prop =
    PropDynamic
  | PropStatic
  | PropMultifile
  | PropDiscontiguous
  | PropBuiltIn
  | PropIncremental
  | PropTabled
  | PropExported
  | PropImportedFrom of string
  | PropMetaPredicate of PlTerm.term
```

Predicate property tags queried by `predicate_property/2`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-propdynamic"></a>`PropDynamic` |  | dynamic procedure modifiable at runtime |
| <a name="con-propstatic"></a>`PropStatic` |  | static compiled procedure |
| <a name="con-propmultifile"></a>`PropMultifile` |  | clauses may span multiple source files |
| <a name="con-propdiscontiguous"></a>`PropDiscontiguous` |  | clauses need not be adjacent |
| <a name="con-propbuiltin"></a>`PropBuiltIn` |  | system built-in procedure |
| <a name="con-propincremental"></a>`PropIncremental` |  | participates in incremental tabling IDG |
| <a name="con-proptabled"></a>`PropTabled` |  | SLG-tabled procedure |
| <a name="con-propexported"></a>`PropExported` |  | exported by its defining module |
| <a name="con-propimportedfrom"></a>`PropImportedFrom` | `string` | imported from the named module |
| <a name="con-propmetapredicate"></a>`PropMetaPredicate` | `PlTerm.term` | declared with the given `meta_predicate/1` template |

### <a name="type-clause_rec"></a>`clause_rec`

```sml
type clause_rec = {
  id : int,
  head : PlTerm.term,
  body : PlTerm.term,
  born : int,
  dead : int option ref,
  firstArgKey : first_arg_key
}
```

A single stored dynamic clause with Logical Update View generation stamps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clause_rec.id"></a>`id` | `int` | unique monotonic clause identifier |
| <a name="fld-clause_rec.head"></a>`head` | `PlTerm.term` | copied clause head term |
| <a name="fld-clause_rec.body"></a>`body` | `PlTerm.term` | copied clause body term (`true` for facts) |
| <a name="fld-clause_rec.born"></a>`born` | `int` | `db_gen` at which this clause was asserted |
| <a name="fld-clause_rec.dead"></a>`dead` | `int option ref` | `SOME g` when retracted/abolished at `db_gen = g` |
| <a name="fld-clause_rec.firstargkey"></a>`firstArgKey` | `first_arg_key` | first-argument index key of `head` |

### <a name="type-snapshot"></a>`snapshot`

```sml
type snapshot = {
  gen : int,
  clauses : clause_rec list
}
```

A frozen Logical Update View snapshot of clauses visible at `gen`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snapshot.gen"></a>`gen` | `int` |  |
| <a name="fld-snapshot.clauses"></a>`clauses` | `clause_rec list` |  |

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable dynamic database state.

### <a name="exn-dberror"></a>`DbError`

```sml
exception DbError of PlTerm.term
```

Raised on permission or domain errors (such as modifying a static procedure),
carrying the ISO `error(ErrorTerm, ImpDef)` term.

## Lifecycle and hooks

### <a name="val-create"></a>`create`

```sml
val create : unit -> state
```

`create ()` creates a fresh empty dynamic database at generation `0`.

### <a name="val-currentgen"></a>`currentGen`

```sml
val currentGen : state -> int
```

`currentGen db` returns the current monotonic database generation counter.

### <a name="val-setonmutation"></a>`setOnMutation`

```sml
val setOnMutation : state * (Wam.pi -> unit) option -> unit
```

`setOnMutation (db, cbOpt)` installs or clears a callback invoked whenever
any predicate is mutated by [`asserta`](#val-asserta), [`assertz`](#val-assertz), `retract`, `retractall`,
or [`abolish`](#val-abolish).

## Key extraction and clause copying

### <a name="val-keyofterm"></a>`keyOfTerm`

```sml
val keyOfTerm : PlTerm.term -> first_arg_key
```

`keyOfTerm t` extracts the [`first_arg_key`](#type-first_arg_key) of `PlTerm.deref t`.

### <a name="val-firstargkeyofhead"></a>`firstArgKeyOfHead`

```sml
val firstArgKeyOfHead : PlTerm.term -> first_arg_key
```

`firstArgKeyOfHead head` extracts the index key of the first argument of
clause head `head`, or [`KeyVar`](#con-keyvar) for 0-arity heads.

### <a name="val-copyclause"></a>`copyClause`

```sml
val copyClause : PlTerm.state * clause_rec -> PlTerm.term * PlTerm.term
```

`copyClause (plSt, clause)` returns a fresh variable-renamed `(head, body)`
copy of `clause`, preserving variable sharing between head and body.

## Predicate properties and queries

### <a name="val-declareprop"></a>`declareProp`

```sml
val declareProp : state * Wam.pi * pred_prop -> unit
```

`declareProp (db, pi, prop)` records property `prop` on predicate `pi`.

### <a name="val-hasprop"></a>`hasProp`

```sml
val hasProp : state * Wam.pi * pred_prop -> bool
```

`hasProp (db, pi, prop)` is `true` iff `pi` carries property `prop`.

### <a name="val-predprops"></a>`predProps`

```sml
val predProps : state * Wam.pi -> pred_prop list
```

`predProps (db, pi)` lists all properties currently declared on `pi` in
deterministic order.

### <a name="val-isdynamic"></a>`isDynamic`

```sml
val isDynamic : state * Wam.pi -> bool
```

`isDynamic (db, pi)` is `true` iff `pi` is marked dynamic.

### <a name="val-isstatic"></a>`isStatic`

```sml
val isStatic : state * Wam.pi -> bool
```

`isStatic (db, pi)` is `true` iff `pi` is marked static or built-in.

### <a name="val-currentpredicates"></a>`currentPredicates`

```sml
val currentPredicates : state -> Wam.pi list
```

`currentPredicates db` lists all currently existing predicates in `db`
sorted by [`Wam.piCompare`](../sig/WAM.md#val-picompare).

## Logical Update View mutations and snapshots

### <a name="val-asserta"></a>`asserta`

```sml
val asserta : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -> int
```

`asserta (db, plSt, pi, head, body)` prepends `(head :- body)` to dynamic
predicate `pi`, returning the new clause id.

**Raises** [`DbError`](#exn-dberror) with `permission_error(modify, static_procedure, PI)` if
`pi` is static or built-in.

### <a name="val-assertz"></a>`assertz`

```sml
val assertz : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -> int
```

`assertz (db, plSt, pi, head, body)` appends `(head :- body)` to dynamic
predicate `pi`, returning the new clause id.

**Raises** [`DbError`](#exn-dberror) with `permission_error(modify, static_procedure, PI)` if
`pi` is static or built-in.

### <a name="val-snapshot"></a>`snapshot`

```sml
val snapshot : state * Wam.pi * PlTerm.term option -> snapshot
```

`snapshot (db, pi, firstArgOpt)` freezes the Logical Update View of `pi`
at `currentGen db`, optionally filtering by `firstArgOpt` while preserving
clause order.

### <a name="val-retractbyid"></a>`retractById`

```sml
val retractById : state * Wam.pi * int -> bool
```

`retractById (db, pi, clauseId)` marks clause `clauseId` of `pi` dead at
the next generation if still alive, returning `true` iff it was retracted.

### <a name="val-retractfirst"></a>`retractFirst`

```sml
val retractFirst : state * PlTerm.state * Wam.pi * PlTerm.term * PlTerm.term -> bool
```

`retractFirst (db, plSt, pi, headPat, bodyPat)` retracts the first live
clause of `pi` unifying with `(headPat, bodyPat)`, returning `true` on match.

**Raises** [`DbError`](#exn-dberror) if `pi` is static or built-in.

### <a name="val-retractall"></a>`retractAll`

```sml
val retractAll : state * PlTerm.state * Wam.pi * PlTerm.term -> int
```

`retractAll (db, plSt, pi, headPat)` retracts every live clause of `pi`
whose head unifies with `headPat`, returning the number of clauses removed.

**Raises** [`DbError`](#exn-dberror) if `pi` is static or built-in.

### <a name="val-abolish"></a>`abolish`

```sml
val abolish : state * PlTerm.state * Wam.pi -> unit
```

`abolish (db, plSt, pi)` marks all live clauses of dynamic predicate `pi`
dead and removes `pi` from active metadata without breaking open snapshots.

**Raises** [`DbError`](#exn-dberror) if `pi` is static or built-in.

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_db\_sig.sml; do not edit.</sub>
