# structure PlBuiltins

[Prolog front end and WAM-lite compiler](../README.md) &rsaquo; Languages &rsaquo; [Structures](../structures.md) &rsaquo; **PlBuiltins**

|  |  |
| --- | --- |
| Signature | [`PL_BUILTINS`](../sig/PL_BUILTINS.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/language/prolog/runtime/pl\_builtins.sml](../../../../../lib/language/prolog/runtime/pl_builtins.sml) |

## Synopsis

```sml
structure PlBuiltins : PL_BUILTINS
```

Central Prolog runtime environment and built-in predicate dispatcher
(pl\_builtins\_sig.sml).

## Members

What each means is on [`PL_BUILTINS`](../sig/PL_BUILTINS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`runtime_env`](../sig/PL_BUILTINS.md#type-runtime_env) | `{backQuotes : PlLexer.back_quotes ref, charConv : PlLexer.char_conv ref, charConversion : bool ref, characterEscapes : bool ref, db : {dbGen : int ref, nextClauseId : int ref, onMutation : ({arity : int, module : string, name : string} -> unit) option ref, preds : {active : bool ref, clauses : {body : PlTerm.term, born : int, dead : int option ref, firstArgKey : PlDb.first_arg_key, head : PlTerm.term, id : int} list ref, pi : {arity : int, module : string, name : string}, props : PlDb.pred_prop list ref} list ref}, debug : bool ref, dictTrail : ((int * PlTerm.term) vector ref * (int * PlTerm.term) vector) list ref, doubleQuotes : PlLexer.double_quotes ref, extensions : string list ref, extraFlags : (string * PlTerm.term) list ref, haltHook : (int -> unit) option ref, io : {aliases : (string * int) list ref, curIn : int ref, curOut : int ref, nextId : int ref, streams : {backend : backend, byteOffset : int ref, charCount : int ref, closed : bool ref, eofAction : PlIo.eof_action, eofState : PlIo.eof_state ref, fileName : string option, id : int, isStandard : bool, lineCount : int ref, linePos : int ref, mode : PlIo.io_mode, peekBuf : int list ref, reposition : bool, streamType : PlIo.stream_type} option array ref}, lastCpuMs : IntInf.int ref, lastWallMs : IntInf.int ref, ops : PlOp.table ref, portrayCallback : (PlTerm.term -> string option) option ref, preferRationals : bool ref, protocolOut : TextIO.outstream option ref, protocolWriter : (string -> unit) option ref, replCallback : (string * PlTerm.term list -> WamInterp.builtin_result) option ref, solvers : {active : bool ref, bddMgr : Bdd.manager, chrEntries : {alive : bool ref, args : PlTerm.term vector, functorId : int, id : int} option array ref, chrHistory : string list array, chrNextId : int ref, chrTrail : chr_undo list ref, chrTrailLen : int ref, clpbBddToTerm : PlTerm.term option array ref, clpbNextVar : int ref, clpbStore : Bdd.node ref, clpbTrail : Bdd.node list ref, clpbTrailLen : int ref, clpbVidToBdd : (int * int) list ref, clpfd : FdSolver.store, clpq : RationalSimplex.state, clpr : FloatSimplex.state, markCount : int ref, marks : {chr : int, clpb : int, clpfd : int, clpq : int, clpr : int} option array ref}, startCpu : Timer.cpu_timer, startReal : Timer.real_timer, statsProvider : (unit -> {inferences : int}) option ref, strictIso : bool ref, tabling : {buckets : (string * int) list array ref, entries : {answers : {delayLists : PlTabling.delay_lit list list ref, idx : int, key : string, skel : PlTerm.term vector} list ref, callKey : string, callSkel : PlTerm.term vector, consumers : {contBlob : PlTerm.term, delayCtx : PlTabling.delay_lit list, nextAnsIdx : int ref, ownerMeta : PlTerm.term, targetVars : PlTerm.term vector} list ref, deleted : bool ref, depEntries : int list ref, depPis : {arity : int, module : string, name : string} list ref, dependents : int list ref, directlyInvalid : bool ref, id : int, incremental : bool, invalid : bool ref, negWaiters : (int * int) list ref, nextAnsIdx : int ref, notifiedFailed : bool ref, notifiedTrue : bool ref, pi : {arity : int, module : string, name : string}, posWaiters : (int * int * int) list ref, prevAnswerKeys : string list ref, scc : {dfn : int ref, inStack : bool ref, leader : int ref, lowlink : int ref}, status : PlTabling.status ref, subsumption : PlTabling.subsumption} option array ref, nextId : int ref}, term : {atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref}, unknown : string ref}` |
| exception | [`Halted`](../sig/PL_BUILTINS.md#exn-halted) | `of int` |
| val | [`allBuiltinNames`](../sig/PL_BUILTINS.md#val-allbuiltinnames) | `string list` |
| val | [`allFlags`](../sig/PL_BUILTINS.md#val-allflags) | `runtime_env -> (string * PlTerm.term) list` |
| val | [`arithConfig`](../sig/PL_BUILTINS.md#val-arithconfig) | `runtime_env -> {preferRationals : bool, rationals : bool}` |
| val | [`asWamBuiltins`](../sig/PL_BUILTINS.md#val-aswambuiltins) | `runtime_env -> (string * ({atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * PlTerm.term list -> WamInterp.builtin_result)) list` |
| val | [`closeProtocol`](../sig/PL_BUILTINS.md#val-closeprotocol) | `runtime_env -> unit` |
| val | [`createEnv`](../sig/PL_BUILTINS.md#val-createenv) | `unit -> runtime_env` |
| val | [`createEnvWithTerm`](../sig/PL_BUILTINS.md#val-createenvwithterm) | `{atoms : {buckets : (string * int) list array ref, count : int ref, names : string array ref}, cp_gen : int ref, functors : {buckets : ((int * int) * int) list array ref, count : int ref, entries : (int * int) array ref}, next_var_id : int ref, occurs_check : PlTerm.occurs_check ref, prompt_depth : int ref, trail : (PlTerm.binding ref * PlTerm.binding) option array ref, trail_top : int ref, wakeups : (PlTerm.binding ref * PlTerm.attr_entry * PlTerm.term) list ref} * bool -> runtime_env` |
| val | [`createSwiEnv`](../sig/PL_BUILTINS.md#val-createswienv) | `unit -> runtime_env` |
| val | [`dictTrailMark`](../sig/PL_BUILTINS.md#val-dicttrailmark) | `runtime_env -> int` |
| val | [`dictTrailUndo`](../sig/PL_BUILTINS.md#val-dicttrailundo) | `runtime_env * int -> unit` |
| val | [`dispatch`](../sig/PL_BUILTINS.md#val-dispatch) | `runtime_env * string * PlTerm.term list -> WamInterp.builtin_result` |
| val | [`enableExtension`](../sig/PL_BUILTINS.md#val-enableextension) | `runtime_env * string -> unit` |
| val | [`getFlag`](../sig/PL_BUILTINS.md#val-getflag) | `runtime_env * string -> PlTerm.term option` |
| val | [`hasExtension`](../sig/PL_BUILTINS.md#val-hasextension) | `runtime_env * string -> bool` |
| val | [`isProtocolActive`](../sig/PL_BUILTINS.md#val-isprotocolactive) | `runtime_env -> bool` |
| val | [`parserState`](../sig/PL_BUILTINS.md#val-parserstate) | `runtime_env -> {lexer : {backQuotes : PlLexer.back_quotes, charConvTable : PlLexer.char_conv, charConversion : bool, characterEscapes : bool, doubleQuotes : PlLexer.double_quotes, rationals : bool, swiDicts : bool, swiStrings : bool, unicodeIdentifiers : bool}, ops : PlOp.table}` |
| val | [`portrayTerm`](../sig/PL_BUILTINS.md#val-portrayterm) | `runtime_env * PlTerm.term -> string option` |
| val | [`protocolWrite`](../sig/PL_BUILTINS.md#val-protocolwrite) | `runtime_env * string -> unit` |
| val | [`setFlag`](../sig/PL_BUILTINS.md#val-setflag) | `runtime_env * string * PlTerm.term -> unit` |
| val | [`setPortrayCallback`](../sig/PL_BUILTINS.md#val-setportraycallback) | `runtime_env * (PlTerm.term -> string option) option -> unit` |
| val | [`setProtocolWriter`](../sig/PL_BUILTINS.md#val-setprotocolwriter) | `runtime_env * (string -> unit) option -> unit` |
| val | [`setReplCallback`](../sig/PL_BUILTINS.md#val-setreplcallback) | `runtime_env * (string * PlTerm.term list -> WamInterp.builtin_result) option -> unit` |
| val | [`setStatsProvider`](../sig/PL_BUILTINS.md#val-setstatsprovider) | `runtime_env * (unit -> {inferences : int}) option -> unit` |
| val | [`solverTrailHooks`](../sig/PL_BUILTINS.md#val-solvertrailhooks) | `runtime_env -> {mark : unit -> int, restore : int -> unit}` |
| val | [`stripAnsi`](../sig/PL_BUILTINS.md#val-stripansi) | `string -> string` |

---

<sub>Generated by runedoc from lib/language/prolog/runtime/pl\_builtins.sml; do not edit.</sub>
