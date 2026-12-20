# signature PL_TABLING

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Compiler and languages &rsaquo; **PL_TABLING**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_tabling\_sig.sml](../../../../../lib/language/prolog/runtime/pl_tabling_sig.sml) |

## Synopsis

```sml
signature PL_TABLING
structure PlTabling : PL_TABLING
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlTabling`](../str/PlTabling.md) | SLG tabling runtime engine: variant tabling, answer subsumption, WFS, and incremental dependency graph maintenance (pl\_tabling\_sig.sml). | [lib/language/prolog/runtime/pl\_tabling.sml](../../../../../lib/language/prolog/runtime/pl_tabling.sml) |

SLG tabling runtime engine supporting variant tabling, answer subsumption,
Well-Founded Semantics (WFS), and incremental maintenance (IDG)
(docs/plans/language/prolog.md, D14 and M24-M26).

Canonicalizes subgoal calls up to variable renaming (`=@=`) in a cycle-safe
variant call table, maintains answer tries with conditional delay lists and
mode-directed answer subsumption, runs fixpoint WFS positive/negative
simplification on SCC completion, and tracks the Incremental Dependency
Graph for `as incremental` subgoals.

## Contents

[Types](#types) &middot;
[Lifecycle and variant canonicalization](#lifecycle-and-variant-canonicalization) &middot;
[Subgoal table lookup and inspection](#subgoal-table-lookup-and-inspection) &middot;
[Answers, subsumption, and consumers](#answers-subsumption-and-consumers) &middot;
[WFS completion and residual programs](#wfs-completion-and-residual-programs) &middot;
[Incremental Dependency Graph (IDG) and abolishing](#incremental-dependency-graph-idg-and-abolishing)

## Interface

<pre>
signature PL_TABLING =
sig
  type <a href="#type-entry_id">entry_id</a> = int
  datatype <a href="#type-status">status</a> =
      <a href="#con-fresh">Fresh</a>
    | <a href="#con-active">Active</a>
    | <a href="#con-complete">Complete</a>
    | <a href="#con-invalid">Invalid</a>
  datatype <a href="#type-subsumption">subsumption</a> =
      <a href="#con-subvariant">SubVariant</a>
    | <a href="#con-sublattice">SubLattice</a> of Wam.pi
    | <a href="#con-submin">SubMin</a>
    | <a href="#con-submax">SubMax</a>
    | <a href="#con-subsum">SubSum</a>
    | <a href="#con-subpo">SubPo</a> of Wam.pi
    | <a href="#con-subfirst">SubFirst</a>
    | <a href="#con-sublast">SubLast</a>
  datatype <a href="#type-delay_lit">delay_lit</a> =
      <a href="#con-posdelay">PosDelay</a> of entry_id * int
    | <a href="#con-negdelay">NegDelay</a> of entry_id
  datatype <a href="#type-truth_val">truth_val</a> =
      <a href="#con-truthtrue">TruthTrue</a>
    | <a href="#con-truthfalse">TruthFalse</a>
    | <a href="#con-truthundefined">TruthUndefined</a>
  type <a href="#type-answer_rec">answer_rec</a> = {
    <a href="#fld-answer_rec.idx">idx</a> : int,
    <a href="#fld-answer_rec.key">key</a> : string,
    <a href="#fld-answer_rec.skel">skel</a> : PlTerm.term vector,
    <a href="#fld-answer_rec.delaylists">delayLists</a> : delay_lit list list ref
  }
  type <a href="#type-consumer">consumer</a> = {
    <a href="#fld-consumer.contblob">contBlob</a> : PlTerm.term,
    <a href="#fld-consumer.targetvars">targetVars</a> : PlTerm.term vector,
    <a href="#fld-consumer.delayctx">delayCtx</a> : delay_lit list,
    <a href="#fld-consumer.nextansidx">nextAnsIdx</a> : int ref,
    <a href="#fld-consumer.ownermeta">ownerMeta</a> : PlTerm.term
  }
  type <a href="#type-scc_meta">scc_meta</a> = {
    <a href="#fld-scc_meta.dfn">dfn</a> : int ref,
    <a href="#fld-scc_meta.lowlink">lowlink</a> : int ref,
    <a href="#fld-scc_meta.leader">leader</a> : int ref,
    <a href="#fld-scc_meta.instack">inStack</a> : bool ref
  }
  datatype <a href="#type-add_answer_result">add_answer_result</a> =
      <a href="#con-answernew">AnswerNew</a> of int
    | <a href="#con-answerdup">AnswerDup</a> of int
    | <a href="#con-answerupgraded">AnswerUpgraded</a> of int
    | <a href="#con-answerupdated">AnswerUpdated</a> of int
    | <a href="#con-answerfalsified">AnswerFalsified</a>
    | <a href="#con-answerneedsjoin">AnswerNeedsJoin</a> of int * PlTerm.term * PlTerm.term * Wam.pi
  type <a href="#type-residual_clause">residual_clause</a> = {
    <a href="#fld-residual_clause.entryid">entryId</a> : entry_id,
    <a href="#fld-residual_clause.pi">pi</a> : Wam.pi,
    <a href="#fld-residual_clause.callskel">callSkel</a> : PlTerm.term vector,
    <a href="#fld-residual_clause.ansidx">ansIdx</a> : int,
    <a href="#fld-residual_clause.answerskel">answerSkel</a> : PlTerm.term vector,
    <a href="#fld-residual_clause.delaylists">delayLists</a> : delay_lit list list
  }
  type <a href="#type-state">state</a>
  val <a href="#val-create">create</a> : unit -&gt; state
  val <a href="#val-canonicalize">canonicalize</a> : PlTerm.state * PlTerm.term vector -&gt; string * PlTerm.term vector
  val <a href="#val-isvariant">isVariant</a> : PlTerm.state * PlTerm.term * PlTerm.term -&gt; bool
  val <a href="#val-lookuporcreate">lookupOrCreate</a> : state * PlTerm.state * Wam.pi * PlTerm.term vector * subsumption * bool
                       -&gt; entry_id * PlTerm.term vector * status
  val <a href="#val-lookup">lookup</a> : state * PlTerm.state * Wam.pi * PlTerm.term vector -&gt; entry_id option
  val <a href="#val-status">status</a> : state * entry_id -&gt; status
  val <a href="#val-setstatus">setStatus</a> : state * entry_id * status -&gt; unit
  val <a href="#val-entrypi">entryPi</a> : state * entry_id -&gt; Wam.pi
  val <a href="#val-entrycallskel">entryCallSkel</a> : state * entry_id -&gt; PlTerm.term vector
  val <a href="#val-entryscc">entryScc</a> : state * entry_id -&gt; scc_meta
  val <a href="#val-allentries">allEntries</a> : state -&gt; entry_id list
  val <a href="#val-answertruth">answerTruth</a> : answer_rec -&gt; truth_val
  val <a href="#val-addanswer">addAnswer</a> : state * PlTerm.state * entry_id * PlTerm.term vector * delay_lit list -&gt; add_answer_result
  val <a href="#val-addanswerwithjoin">addAnswerWithJoin</a> : state * PlTerm.state * entry_id * PlTerm.term vector * delay_lit list
                          * (PlTerm.term * PlTerm.term -&gt; PlTerm.term option) -&gt; add_answer_result
  val <a href="#val-updateanswer">updateAnswer</a> : state * PlTerm.state * entry_id * int * PlTerm.term vector * delay_lit list
                     -&gt; add_answer_result
  val <a href="#val-answers">answers</a> : state * entry_id -&gt; answer_rec list
  val <a href="#val-unconditionalanswers">unconditionalAnswers</a> : state * entry_id -&gt; answer_rec list
  val <a href="#val-hasunconditionalanswer">hasUnconditionalAnswer</a> : state * entry_id -&gt; bool
  val <a href="#val-iscompletelyfailed">isCompletelyFailed</a> : state * entry_id -&gt; bool
  val <a href="#val-addconsumer">addConsumer</a> : state * entry_id * consumer -&gt; unit
  val <a href="#val-consumers">consumers</a> : state * entry_id -&gt; consumer list
  val <a href="#val-clearconsumers">clearConsumers</a> : state * entry_id -&gt; unit
  val <a href="#val-completescc">completeScc</a> : state * entry_id list -&gt; unit
  val <a href="#val-getresidual">getResidual</a> : state * entry_id -&gt; residual_clause list
  val <a href="#val-callresidualprogram">callResidualProgram</a> : state * entry_id -&gt; residual_clause list
  val <a href="#val-recorddeppi">recordDepPi</a> : state * entry_id * Wam.pi -&gt; unit
  val <a href="#val-recorddepentry">recordDepEntry</a> : state * entry_id * entry_id -&gt; unit
  val <a href="#val-invalidatepi">invalidatePi</a> : state * Wam.pi -&gt; entry_id list
  val <a href="#val-invalidatecall">invalidateCall</a> : state * entry_id -&gt; entry_id list
  val <a href="#val-isinvalid">isInvalid</a> : state * entry_id -&gt; bool
  val <a href="#val-invalidsubgoals">invalidSubgoals</a> : state -&gt; entry_id list
  val <a href="#val-directlydepends">directlyDepends</a> : state * entry_id -&gt; {<a href="#fld-directlydepends.pis">pis</a> : Wam.pi list, <a href="#fld-directlydepends.entries">entries</a> : entry_id list}
  val <a href="#val-transdepends">transDepends</a> : state * entry_id -&gt; {<a href="#fld-transdepends.pis">pis</a> : Wam.pi list, <a href="#fld-transdepends.entries">entries</a> : entry_id list}
  val <a href="#val-beginreeval">beginReeval</a> : state * entry_id -&gt; unit
  val <a href="#val-finishreeval">finishReeval</a> : state * entry_id -&gt; bool
  val <a href="#val-abolishall">abolishAll</a> : state -&gt; unit
  val <a href="#val-abolishmodule">abolishModule</a> : state * string -&gt; unit
  val <a href="#val-abolishsubgoals">abolishSubgoals</a> : state * PlTerm.state * Wam.pi * PlTerm.term vector -&gt; int
end
</pre>

## Types

### <a name="type-entry_id"></a>`entry_id`

```sml
type entry_id = int
```

Unique integer identifier of a tabled subgoal entry.

### <a name="type-status"></a>`status`

```sml
datatype status =
    Fresh
  | Active
  | Complete
  | Invalid
```

Lifecycle status of a tabled subgoal.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fresh"></a>`Fresh` |  | newly created; generator has not started |
| <a name="con-active"></a>`Active` |  | currently being evaluated in an active SCC |
| <a name="con-complete"></a>`Complete` |  | evaluation finished; answers and residual delays finalized |
| <a name="con-invalid"></a>`Invalid` |  | incremental subgoal invalidated by an upstream IDG mutation |

### <a name="type-subsumption"></a>`subsumption`

```sml
datatype subsumption =
    SubVariant
  | SubLattice of Wam.pi
  | SubMin
  | SubMax
  | SubSum
  | SubPo of Wam.pi
  | SubFirst
  | SubLast
```

Answer aggregation / subsumption mode of a tabled predicate.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-subvariant"></a>`SubVariant` |  | standard variant tabling |
| <a name="con-sublattice"></a>`SubLattice` | `Wam.pi` | user-defined lattice join predicate `P/3` |
| <a name="con-submin"></a>`SubMin` |  | keep minimum aggregated argument |
| <a name="con-submax"></a>`SubMax` |  | keep maximum aggregated argument |
| <a name="con-subsum"></a>`SubSum` |  | sum aggregated numeric arguments |
| <a name="con-subpo"></a>`SubPo` | `Wam.pi` | user-defined partial-order predicate `P/2` |
| <a name="con-subfirst"></a>`SubFirst` |  | keep first answer per key |
| <a name="con-sublast"></a>`SubLast` |  | keep most recent answer per key |

### <a name="type-delay_lit"></a>`delay_lit`

```sml
datatype delay_lit =
    PosDelay of entry_id * int
  | NegDelay of entry_id
```

A single delay literal attached to a conditional WFS answer.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-posdelay"></a>`PosDelay` | `entry_id * int` | positive dependency on `(entryId, ansIdx)` |
| <a name="con-negdelay"></a>`NegDelay` | `entry_id` | negative dependency on `tnot(entryId)` |

### <a name="type-truth_val"></a>`truth_val`

```sml
datatype truth_val =
    TruthTrue
  | TruthFalse
  | TruthUndefined
```

Three-valued Well-Founded Semantics truth status of an answer.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-truthtrue"></a>`TruthTrue` |  | unconditionally true (`delayLists = [[]]`) |
| <a name="con-truthfalse"></a>`TruthFalse` |  | simplified away as false (`delayLists = []`) |
| <a name="con-truthundefined"></a>`TruthUndefined` |  | conditional on non-empty residual delay lists |

### <a name="type-answer_rec"></a>`answer_rec`

```sml
type answer_rec = {
  idx : int,
  key : string,
  skel : PlTerm.term vector,
  delayLists : delay_lit list list ref
}
```

Stored answer record within a table entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-answer_rec.idx"></a>`idx` | `int` |  |
| <a name="fld-answer_rec.key"></a>`key` | `string` |  |
| <a name="fld-answer_rec.skel"></a>`skel` | `PlTerm.term vector` |  |
| <a name="fld-answer_rec.delaylists"></a>`delayLists` | `delay_lit list list ref` |  |

### <a name="type-consumer"></a>`consumer`

```sml
type consumer = {
  contBlob : PlTerm.term,
  targetVars : PlTerm.term vector,
  delayCtx : delay_lit list,
  nextAnsIdx : int ref,
  ownerMeta : PlTerm.term
}
```

Suspended consumer continuation waiting for further answers of a subgoal.

`ownerMeta` preserves live variable sharing with the owning generator's
answer skeleton across suspension and resumption without `assertz` copying.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-consumer.contblob"></a>`contBlob` | `PlTerm.term` |  |
| <a name="fld-consumer.targetvars"></a>`targetVars` | `PlTerm.term vector` |  |
| <a name="fld-consumer.delayctx"></a>`delayCtx` | `delay_lit list` |  |
| <a name="fld-consumer.nextansidx"></a>`nextAnsIdx` | `int ref` |  |
| <a name="fld-consumer.ownermeta"></a>`ownerMeta` | `PlTerm.term` |  |

### <a name="type-scc_meta"></a>`scc_meta`

```sml
type scc_meta = {
  dfn : int ref,
  lowlink : int ref,
  leader : int ref,
  inStack : bool ref
}
```

Tarjan SCC completion metadata for an active table entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scc_meta.dfn"></a>`dfn` | `int ref` |  |
| <a name="fld-scc_meta.lowlink"></a>`lowlink` | `int ref` |  |
| <a name="fld-scc_meta.leader"></a>`leader` | `int ref` |  |
| <a name="fld-scc_meta.instack"></a>`inStack` | `bool ref` |  |

### <a name="type-add_answer_result"></a>`add_answer_result`

```sml
datatype add_answer_result =
    AnswerNew of int
  | AnswerDup of int
  | AnswerUpgraded of int
  | AnswerUpdated of int
  | AnswerFalsified
  | AnswerNeedsJoin of int * PlTerm.term * PlTerm.term * Wam.pi
```

Outcome of attempting to add an answer to a table entry.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-answernew"></a>`AnswerNew` | `int` | inserted new answer at index |
| <a name="con-answerdup"></a>`AnswerDup` | `int` | duplicate or already subsumed |
| <a name="con-answerupgraded"></a>`AnswerUpgraded` | `int` | conditional answer upgraded to unconditional |
| <a name="con-answerupdated"></a>`AnswerUpdated` | `int` | subsumption updated existing aggregate |
| <a name="con-answerfalsified"></a>`AnswerFalsified` |  | delay list immediately falsified by WFS |
| <a name="con-answerneedsjoin"></a>`AnswerNeedsJoin` | `int * PlTerm.term * PlTerm.term * Wam.pi` | lattice/PO callback required |

### <a name="type-residual_clause"></a>`residual_clause`

```sml
type residual_clause = {
  entryId : entry_id,
  pi : Wam.pi,
  callSkel : PlTerm.term vector,
  ansIdx : int,
  answerSkel : PlTerm.term vector,
  delayLists : delay_lit list list
}
```

Residual clause in a WFS residual program (`callSkel :- delayLists`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-residual_clause.entryid"></a>`entryId` | `entry_id` |  |
| <a name="fld-residual_clause.pi"></a>`pi` | `Wam.pi` |  |
| <a name="fld-residual_clause.callskel"></a>`callSkel` | `PlTerm.term vector` |  |
| <a name="fld-residual_clause.ansidx"></a>`ansIdx` | `int` |  |
| <a name="fld-residual_clause.answerskel"></a>`answerSkel` | `PlTerm.term vector` |  |
| <a name="fld-residual_clause.delaylists"></a>`delayLists` | `delay_lit list list` |  |

### <a name="type-state"></a>`state`

```sml
type state
```

Mutable SLG tabling runtime state.

## Lifecycle and variant canonicalization

### <a name="val-create"></a>`create`

```sml
val create : unit -> state
```

`create ()` creates a fresh empty SLG tabling state.

### <a name="val-canonicalize"></a>`canonicalize`

```sml
val canonicalize : PlTerm.state * PlTerm.term vector -> string * PlTerm.term vector
```

`canonicalize (plSt, args)` computes a deterministic, cycle-safe variant key
and distinct template variable vector for `args`.

### <a name="val-isvariant"></a>`isVariant`

```sml
val isVariant : PlTerm.state * PlTerm.term * PlTerm.term -> bool
```

`isVariant (plSt, t1, t2)` is `true` iff `t1` and `t2` are structural variants (`=@=/2`).

## Subgoal table lookup and inspection

### <a name="val-lookuporcreate"></a>`lookupOrCreate`

```sml
val lookupOrCreate : state * PlTerm.state * Wam.pi * PlTerm.term vector * subsumption * bool
                     -> entry_id * PlTerm.term vector * status
```

`lookupOrCreate (tbl, plSt, pi, args, spec, incremental)` finds or creates
the variant table entry for `(pi, args)`, returning `(id, callVars, status)`.

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : state * PlTerm.state * Wam.pi * PlTerm.term vector -> entry_id option
```

`lookup (tbl, plSt, pi, args)` returns `SOME id` if a variant entry exists, or `NONE`.

### <a name="val-status"></a>`status`

```sml
val status : state * entry_id -> status
```

`status (tbl, id)` returns the current [`status`](#val-status) of table entry `id`.

### <a name="val-setstatus"></a>`setStatus`

```sml
val setStatus : state * entry_id * status -> unit
```

`setStatus (tbl, id, st)` updates the lifecycle status of table entry `id`.

### <a name="val-entrypi"></a>`entryPi`

```sml
val entryPi : state * entry_id -> Wam.pi
```

`entryPi (tbl, id)` returns the predicate indicator of table entry `id`.

### <a name="val-entrycallskel"></a>`entryCallSkel`

```sml
val entryCallSkel : state * entry_id -> PlTerm.term vector
```

`entryCallSkel (tbl, id)` returns the stored call argument skeleton of `id`.

### <a name="val-entryscc"></a>`entryScc`

```sml
val entryScc : state * entry_id -> scc_meta
```

`entryScc (tbl, id)` returns the mutable Tarjan SCC metadata of `id`.

### <a name="val-allentries"></a>`allEntries`

```sml
val allEntries : state -> entry_id list
```

`allEntries tbl` returns all live table entry ids in deterministic ascending order.

## Answers, subsumption, and consumers

### <a name="val-answertruth"></a>`answerTruth`

```sml
val answerTruth : answer_rec -> truth_val
```

`answerTruth ans` classifies `ans` as [`TruthTrue`](#con-truthtrue), [`TruthFalse`](#con-truthfalse), or [`TruthUndefined`](#con-truthundefined).

### <a name="val-addanswer"></a>`addAnswer`

```sml
val addAnswer : state * PlTerm.state * entry_id * PlTerm.term vector * delay_lit list -> add_answer_result
```

`addAnswer (tbl, plSt, id, ansSkel, delayList)` inserts an answer into `id`,
applying `id`'s subsumption mode and immediate WFS simplification.

### <a name="val-addanswerwithjoin"></a>`addAnswerWithJoin`

```sml
val addAnswerWithJoin : state * PlTerm.state * entry_id * PlTerm.term vector * delay_lit list
                        * (PlTerm.term * PlTerm.term -> PlTerm.term option) -> add_answer_result
```

`addAnswerWithJoin (tbl, plSt, id, ansSkel, delayList, joinFn)` inserts an answer
using `joinFn (oldVal, newVal)` for [`SubLattice`](#con-sublattice) / [`SubPo`](#con-subpo) subsumption.

### <a name="val-updateanswer"></a>`updateAnswer`

```sml
val updateAnswer : state * PlTerm.state * entry_id * int * PlTerm.term vector * delay_lit list
                   -> add_answer_result
```

`updateAnswer (tbl, plSt, id, ansIdx, newSkel, delayList)` replaces answer `ansIdx`
in entry `id` after an external `lattice`/`po` join evaluation.

Returns `AnswerUpdated ansIdx` when the answer changed or upgraded,
`AnswerDup ansIdx` when unchanged, or [`AnswerFalsified`](#con-answerfalsified) if `delayList`
is falsified by WFS.

### <a name="val-answers"></a>`answers`

```sml
val answers : state * entry_id -> answer_rec list
```

`answers (tbl, id)` returns all live (non-falsified) answers of `id` in index order.

### <a name="val-unconditionalanswers"></a>`unconditionalAnswers`

```sml
val unconditionalAnswers : state * entry_id -> answer_rec list
```

`unconditionalAnswers (tbl, id)` returns all unconditionally true answers of `id`.

### <a name="val-hasunconditionalanswer"></a>`hasUnconditionalAnswer`

```sml
val hasUnconditionalAnswer : state * entry_id -> bool
```

`hasUnconditionalAnswer (tbl, id)` is `true` iff `id` has at least one unconditionally true answer.

### <a name="val-iscompletelyfailed"></a>`isCompletelyFailed`

```sml
val isCompletelyFailed : state * entry_id -> bool
```

`isCompletelyFailed (tbl, id)` is `true` iff `id` is [`Complete`](#con-complete) with zero live answers.

### <a name="val-addconsumer"></a>`addConsumer`

```sml
val addConsumer : state * entry_id * consumer -> unit
```

`addConsumer (tbl, id, consumer)` suspends `consumer` on table entry `id`.

### <a name="val-consumers"></a>`consumers`

```sml
val consumers : state * entry_id -> consumer list
```

`consumers (tbl, id)` returns all consumers suspended on `id` in registration order.

### <a name="val-clearconsumers"></a>`clearConsumers`

```sml
val clearConsumers : state * entry_id -> unit
```

`clearConsumers (tbl, id)` removes all suspended consumers from `id` upon completion.

## WFS completion and residual programs

### <a name="val-completescc"></a>`completeScc`

```sml
val completeScc : state * entry_id list -> unit
```

`completeScc (tbl, ids)` marks all subgoals in `ids` [`Complete`](#con-complete) and runs WFS
positive/negative delay simplification to fixpoint.

### <a name="val-getresidual"></a>`getResidual`

```sml
val getResidual : state * entry_id -> residual_clause list
```

`getResidual (tbl, id)` returns all conditional (undefined) answers of `id`
and their simplified residual delay lists.

### <a name="val-callresidualprogram"></a>`callResidualProgram`

```sml
val callResidualProgram : state * entry_id -> residual_clause list
```

`callResidualProgram (tbl, rootId)` returns the transitively reachable WFS
residual program starting from `rootId` in deterministic order.

## Incremental Dependency Graph (IDG) and abolishing

### <a name="val-recorddeppi"></a>`recordDepPi`

```sml
val recordDepPi : state * entry_id * Wam.pi -> unit
```

`recordDepPi (tbl, entryId, pi)` records that incremental entry `entryId` depends on `pi`.

### <a name="val-recorddepentry"></a>`recordDepEntry`

```sml
val recordDepEntry : state * entry_id * entry_id -> unit
```

`recordDepEntry (tbl, childId, parentId)` records that `childId` depends on `parentId`.

### <a name="val-invalidatepi"></a>`invalidatePi`

```sml
val invalidatePi : state * Wam.pi -> entry_id list
```

`invalidatePi (tbl, pi)` invalidates all incremental subgoals transitively depending on `pi`,
returning the sorted list of invalidated entry ids.

### <a name="val-invalidatecall"></a>`invalidateCall`

```sml
val invalidateCall : state * entry_id -> entry_id list
```

`invalidateCall (tbl, id)` invalidates `id` and all transitive incremental dependents,
returning the sorted list of invalidated entry ids.

### <a name="val-isinvalid"></a>`isInvalid`

```sml
val isInvalid : state * entry_id -> bool
```

`isInvalid (tbl, id)` is `true` iff table entry `id` is currently marked invalid.

### <a name="val-invalidsubgoals"></a>`invalidSubgoals`

```sml
val invalidSubgoals : state -> entry_id list
```

`invalidSubgoals tbl` lists all currently invalid incremental entry ids in ascending order.

### <a name="val-directlydepends"></a>`directlyDepends`

```sml
val directlyDepends : state * entry_id -> {pis : Wam.pi list, entries : entry_id list}
```

`directlyDepends (tbl, id)` returns direct dynamic predicate and tabled subgoal dependencies of `id`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-directlydepends.pis"></a>`pis` | `Wam.pi list` |  |
| <a name="fld-directlydepends.entries"></a>`entries` | `entry_id list` |  |

### <a name="val-transdepends"></a>`transDepends`

```sml
val transDepends : state * entry_id -> {pis : Wam.pi list, entries : entry_id list}
```

`transDepends (tbl, id)` returns all transitive predicate and subgoal dependencies of `id`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transdepends.pis"></a>`pis` | `Wam.pi list` |  |
| <a name="fld-transdepends.entries"></a>`entries` | `entry_id list` |  |

### <a name="val-beginreeval"></a>`beginReeval`

```sml
val beginReeval : state * entry_id -> unit
```

`beginReeval (tbl, id)` snapshots previous answer keys and resets `id` to [`Active`](#con-active) for lazy re-evaluation.

### <a name="val-finishreeval"></a>`finishReeval`

```sml
val finishReeval : state * entry_id -> bool
```

`finishReeval (tbl, id)` completes re-evaluation of `id` and returns `true` iff its answer set changed.

### <a name="val-abolishall"></a>`abolishAll`

```sml
val abolishAll : state -> unit
```

`abolishAll tbl` removes all table entries and resets the tabling state.

### <a name="val-abolishmodule"></a>`abolishModule`

```sml
val abolishModule : state * string -> unit
```

`abolishModule (tbl, modName)` removes all table entries belonging to `modName`.

### <a name="val-abolishsubgoals"></a>`abolishSubgoals`

```sml
val abolishSubgoals : state * PlTerm.state * Wam.pi * PlTerm.term vector -> int
```

`abolishSubgoals (tbl, plSt, pi, patArgs)` removes all table entries of `pi`
whose call skeleton unifies with `patArgs`.

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_tabling\_sig.sml; do not edit.</sub>
