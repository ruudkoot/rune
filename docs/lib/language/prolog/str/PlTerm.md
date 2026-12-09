# structure PlTerm

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlTerm**

|  |  |
| --- | --- |
| Signature | [`PL_TERM`](../sig/PL_TERM.md) |
| Status | required |
| Members | 89 |
| Tests | not listed |
| Source | [lib/language/prolog/wam/pl\_term.sml](../../../../../lib/language/prolog/wam/pl_term.sml) |

## Synopsis

```sml
structure PlTerm : PL_TERM
```

Shared Prolog runtime term representation, interned tables, trail, and
cycle-safe term operations (pl\_term\_sig.sml).

## Members

What each means is on [`PL_TERM`](../sig/PL_TERM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`atom_table`](../sig/PL_TERM.md#type-atom_table) | `{buckets : (string * int) list array ref, count : int ref, names : string array ref}` |
| datatype | [`attr_entry`](../sig/PL_TERM.md#type-attr_entry) | `AttrEntry` &#124; `AttrNil` |
| datatype | [`binding`](../sig/PL_TERM.md#type-binding) | `Unbound` &#124; `Bound` |
| type | [`forward_trail`](../sig/PL_TERM.md#type-forward_trail) | `(binding ref * binding) vector` |
| type | [`functor_table`](../sig/PL_TERM.md#type-functor_table) | `{buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}` |
| datatype | [`occurs_check`](../sig/PL_TERM.md#type-occurs_check) | `OccursFalse` &#124; `OccursTrue` &#124; `OccursError` |
| type | [`state`](../sig/PL_TERM.md#type-state) | `{atoms : atom_table, cp_gen : int ref, functors : functor_table, next_var_id : int ref, occurs_check : occurs_check ref, prompt_depth : int ref, trail : (binding ref * binding) option array ref, trail_top : int ref, wakeups : wakeup list ref}` |
| datatype | [`term`](../sig/PL_TERM.md#type-term) | `Atom` &#124; `Blob` &#124; `Dict` &#124; `Float` &#124; `Int` &#124; `List` &#124; `Rat` &#124; `Str` &#124; `Str1` &#124; `Str2` &#124; `Str3` &#124; `String` &#124; `Var` |
| datatype | [`unify_result`](../sig/PL_TERM.md#type-unify_result) | `UnifyOk` &#124; `UnifyFail` &#124; `UnifyOccursError` |
| type | [`wakeup`](../sig/PL_TERM.md#type-wakeup) | `binding ref * attr_entry * term` |
| val | [`acyclicTerm`](../sig/PL_TERM.md#val-acyclicterm) | `term -> bool` |
| val | [`atomArrow`](../sig/PL_TERM.md#val-atomarrow) | `int` |
| val | [`atomAttr`](../sig/PL_TERM.md#val-atomattr) | `int` |
| val | [`atomColon`](../sig/PL_TERM.md#val-atomcolon) | `int` |
| val | [`atomComma`](../sig/PL_TERM.md#val-atomcomma) | `int` |
| val | [`atomCons`](../sig/PL_TERM.md#val-atomcons) | `int` |
| val | [`atomCount`](../sig/PL_TERM.md#val-atomcount) | `atom_table -> int` |
| val | [`atomCurly`](../sig/PL_TERM.md#val-atomcurly) | `int` |
| val | [`atomCut`](../sig/PL_TERM.md#val-atomcut) | `int` |
| val | [`atomEq`](../sig/PL_TERM.md#val-atomeq) | `int` |
| val | [`atomError`](../sig/PL_TERM.md#val-atomerror) | `int` |
| val | [`atomFail`](../sig/PL_TERM.md#val-atomfail) | `int` |
| val | [`atomFalse`](../sig/PL_TERM.md#val-atomfalse) | `int` |
| val | [`atomName`](../sig/PL_TERM.md#val-atomname) | `atom_table * int -> string` |
| val | [`atomNeck`](../sig/PL_TERM.md#val-atomneck) | `int` |
| val | [`atomNil`](../sig/PL_TERM.md#val-atomnil) | `int` |
| val | [`atomSemi`](../sig/PL_TERM.md#val-atomsemi) | `int` |
| val | [`atomTableFromVector`](../sig/PL_TERM.md#val-atomtablefromvector) | `string vector -> atom_table` |
| val | [`atomTableToVector`](../sig/PL_TERM.md#val-atomtabletovector) | `atom_table -> string vector` |
| val | [`atomTrue`](../sig/PL_TERM.md#val-atomtrue) | `int` |
| val | [`atomUser`](../sig/PL_TERM.md#val-atomuser) | `int` |
| val | [`atoms`](../sig/PL_TERM.md#val-atoms) | `state -> atom_table` |
| val | [`bind`](../sig/PL_TERM.md#val-bind) | `state -> binding ref * term -> unit` |
| val | [`blobCont`](../sig/PL_TERM.md#val-blobcont) | `int` |
| val | [`blobCut`](../sig/PL_TERM.md#val-blobcut) | `int` |
| val | [`blobSolver`](../sig/PL_TERM.md#val-blobsolver) | `int` |
| val | [`blobStream`](../sig/PL_TERM.md#val-blobstream) | `int` |
| val | [`blobTable`](../sig/PL_TERM.md#val-blobtable) | `int` |
| val | [`bumpCpGen`](../sig/PL_TERM.md#val-bumpcpgen) | `state -> int` |
| val | [`clearWakeups`](../sig/PL_TERM.md#val-clearwakeups) | `state -> unit` |
| val | [`copyTerm`](../sig/PL_TERM.md#val-copyterm) | `state -> term -> term` |
| val | [`copyTerm3`](../sig/PL_TERM.md#val-copyterm3) | `state -> term -> term * (term * int * term) list` |
| val | [`copyTerms`](../sig/PL_TERM.md#val-copyterms) | `state -> term list -> term list` |
| val | [`cpGen`](../sig/PL_TERM.md#val-cpgen) | `state -> int` |
| val | [`delAttr`](../sig/PL_TERM.md#val-delattr) | `state -> term * int -> unit` |
| val | [`deref`](../sig/PL_TERM.md#val-deref) | `term -> term` |
| val | [`enterPrompt`](../sig/PL_TERM.md#val-enterprompt) | `state -> unit` |
| val | [`freshVar`](../sig/PL_TERM.md#val-freshvar) | `state -> term` |
| val | [`functorCount`](../sig/PL_TERM.md#val-functorcount) | `functor_table -> int` |
| val | [`functorInfo`](../sig/PL_TERM.md#val-functorinfo) | `functor_table * int -> int * int` |
| val | [`functorTableFromVector`](../sig/PL_TERM.md#val-functortablefromvector) | `(int * int) vector -> functor_table` |
| val | [`functorTableToVector`](../sig/PL_TERM.md#val-functortabletovector) | `functor_table -> (int * int) vector` |
| val | [`functors`](../sig/PL_TERM.md#val-functors) | `state -> functor_table` |
| val | [`getAttr`](../sig/PL_TERM.md#val-getattr) | `term * int -> term option` |
| val | [`ground`](../sig/PL_TERM.md#val-ground) | `term -> bool` |
| val | [`hasWakeups`](../sig/PL_TERM.md#val-haswakeups) | `state -> bool` |
| val | [`internAtom`](../sig/PL_TERM.md#val-internatom) | `atom_table * string -> int` |
| val | [`internFunctor`](../sig/PL_TERM.md#val-internfunctor) | `functor_table * int * int -> int` |
| val | [`leavePrompt`](../sig/PL_TERM.md#val-leaveprompt) | `state -> unit` |
| val | [`lookupAtom`](../sig/PL_TERM.md#val-lookupatom) | `atom_table * string -> int option` |
| val | [`lookupFunctor`](../sig/PL_TERM.md#val-lookupfunctor) | `functor_table * int * int -> int option` |
| val | [`makeList`](../sig/PL_TERM.md#val-makelist) | `term list -> term` |
| val | [`makeStr`](../sig/PL_TERM.md#val-makestr) | `state -> int * term vector -> term` |
| val | [`mkStr`](../sig/PL_TERM.md#val-mkstr) | `int * term vector -> term` |
| val | [`newAtomTable`](../sig/PL_TERM.md#val-newatomtable) | `unit -> atom_table` |
| val | [`newFunctorTable`](../sig/PL_TERM.md#val-newfunctortable) | `unit -> functor_table` |
| val | [`newState`](../sig/PL_TERM.md#val-newstate) | `unit -> state` |
| val | [`newStateWith`](../sig/PL_TERM.md#val-newstatewith) | `{atoms : atom_table, functors : functor_table, occurs_check : occurs_check} -> state` |
| val | [`occursCheck`](../sig/PL_TERM.md#val-occurscheck) | `state -> occurs_check` |
| val | [`promptDepth`](../sig/PL_TERM.md#val-promptdepth) | `state -> int` |
| val | [`putAttr`](../sig/PL_TERM.md#val-putattr) | `state -> term * int * term -> bool` |
| val | [`setOccursCheck`](../sig/PL_TERM.md#val-setoccurscheck) | `state * occurs_check -> unit` |
| val | [`setPromptDepth`](../sig/PL_TERM.md#val-setpromptdepth) | `state * int -> unit` |
| val | [`strArg`](../sig/PL_TERM.md#val-strarg) | `term * int -> term option` |
| val | [`strArgs`](../sig/PL_TERM.md#val-strargs) | `term -> term vector option` |
| val | [`strArity`](../sig/PL_TERM.md#val-strarity) | `term -> int option` |
| val | [`strFunctor`](../sig/PL_TERM.md#val-strfunctor) | `term -> int option` |
| val | [`takeWakeups`](../sig/PL_TERM.md#val-takewakeups) | `state -> wakeup list` |
| val | [`termCompare`](../sig/PL_TERM.md#val-termcompare) | `state -> term * term -> order` |
| val | [`termEq`](../sig/PL_TERM.md#val-termeq) | `term * term -> bool` |
| val | [`termVariables`](../sig/PL_TERM.md#val-termvariables) | `term -> term list` |
| val | [`tidyTrail`](../sig/PL_TERM.md#val-tidytrail) | `state * int * int -> unit` |
| val | [`toString`](../sig/PL_TERM.md#val-tostring) | `state -> term -> string` |
| val | [`trailMark`](../sig/PL_TERM.md#val-trailmark) | `state -> int` |
| val | [`trailReplay`](../sig/PL_TERM.md#val-trailreplay) | `state -> forward_trail -> unit` |
| val | [`trailSlice`](../sig/PL_TERM.md#val-trailslice) | `state -> int -> forward_trail` |
| val | [`trailUndo`](../sig/PL_TERM.md#val-trailundo) | `state -> int -> unit` |
| val | [`unify`](../sig/PL_TERM.md#val-unify) | `state -> term * term -> unify_result` |
| val | [`unifyWithOccursCheck`](../sig/PL_TERM.md#val-unifywithoccurscheck) | `state -> term * term -> unify_result` |

---

<sub>Generated by runedoc from lib/language/prolog/wam/pl\_term.sml; do not edit.</sub>
