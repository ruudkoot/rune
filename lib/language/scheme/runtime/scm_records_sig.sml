(* Unified R6RS procedural/inspection/syntactic records and R7RS/SRFI-9
   records, plus the R6RS compound condition hierarchy and R7RS error objects
   (docs/plans/language/scheme.md, M7).

   Area: Compiler and languages *)
signature SCM_RECORDS =
sig
  (* Result of a record or condition operation: either a value or an error message. *)
  datatype 'a rec_res =
      RecOk of 'a
    | RecErr of string

  (* ---- Record Type Descriptors (RTDs) and Record Constructor Descriptors (RCDs) ---- *)

  (* `makeRtd {name, parent, uid, sealed, opaque, fields}` creates an RTD. *)
  val makeRtd : {
    name : string,
    parent : ScmVal.rtd option,
    uid : string option,
    sealed : bool,
    opaque : bool,
    fields : (string * bool) vector
  } -> ScmVal.rtd rec_res

  (* `isRtd (child, parent)` tests whether `child` equals or inherits from `parent`. *)
  val isRtd : ScmVal.rtd * ScmVal.rtd -> bool

  (* `isInstanceOf (rtd, v)` tests whether `v` is an instance of `rtd` or a subtype. *)
  val isInstanceOf : ScmVal.rtd * ScmVal.scm_val -> bool

  (* `makeRcd {rtd, parentRcd, protocol}` constructs a record constructor descriptor. *)
  val makeRcd : {
    rtd : ScmVal.rtd,
    parentRcd : ScmVal.rcd option,
    protocol : ScmVal.proc_val option
  } -> ScmVal.rcd rec_res

  (* `recordConstructor rcd` builds the Scheme constructor procedure for `rcd`. *)
  val recordConstructor : ScmVal.rcd -> ScmVal.proc_val

  (* `recordPredicate rtd` returns a predicate testing membership in `rtd`. *)
  val recordPredicate : ScmVal.rtd -> ScmVal.scm_val -> bool

  (* `recordAccessor (rtd, k)` returns a field getter for field `k` of `rtd`. *)
  val recordAccessor : ScmVal.rtd * int -> ScmVal.scm_val -> ScmVal.scm_val rec_res

  (* `recordMutator (rtd, k)` returns a field setter for mutable field `k` of `rtd`. *)
  val recordMutator : ScmVal.rtd * int -> ScmVal.scm_val * ScmVal.scm_val -> unit rec_res

  (* `makeRecordDirect (rtd, args)` constructs an instance of `rtd` directly. *)
  val makeRecordDirect : ScmVal.rtd * ScmVal.scm_val list -> ScmVal.scm_val rec_res

  (* ---- Inspection ---- *)

  (* `isRecord v` tests whether `v` is a non-opaque Scheme record. *)
  val isRecord : ScmVal.scm_val -> bool

  (* `recordRtd v` returns the RTD of non-opaque record `v`. *)
  val recordRtd : ScmVal.scm_val -> ScmVal.rtd rec_res

  (* `rtdName rtd` returns the symbolic name of `rtd`. *)
  val rtdName : ScmVal.rtd -> string

  (* `rtdParent rtd` returns the parent RTD of `rtd`, if any. *)
  val rtdParent : ScmVal.rtd -> ScmVal.rtd option

  (* `rtdUid rtd` returns the nongenerative UID of `rtd`, if any. *)
  val rtdUid : ScmVal.rtd -> string option

  (* `isRtdGenerative rtd` tests whether `rtd` is generative. *)
  val isRtdGenerative : ScmVal.rtd -> bool

  (* `isRtdSealed rtd` tests whether `rtd` is sealed against inheritance. *)
  val isRtdSealed : ScmVal.rtd -> bool

  (* `isRtdOpaque rtd` tests whether instances of `rtd` are opaque. *)
  val isRtdOpaque : ScmVal.rtd -> bool

  (* `rtdFieldNames rtd` returns the declared field names of `rtd`. *)
  val rtdFieldNames : ScmVal.rtd -> string vector

  (* `isRtdFieldMutable (rtd, k)` tests whether field `k` of `rtd` is mutable. *)
  val isRtdFieldMutable : ScmVal.rtd * int -> bool rec_res

  (* ---- R6RS Compound Conditions & Standard Condition Hierarchy ---- *)

  (* Standard R6RS `&condition` root record type descriptor. *)
  val rtdCondition : ScmVal.rtd

  (* Standard R6RS `&message` condition type descriptor. *)
  val rtdMessage : ScmVal.rtd

  (* Standard R6RS `&warning` condition type descriptor. *)
  val rtdWarning : ScmVal.rtd

  (* Standard R6RS `&serious` condition type descriptor. *)
  val rtdSerious : ScmVal.rtd

  (* Standard R6RS `&error` condition type descriptor. *)
  val rtdError : ScmVal.rtd

  (* Standard R6RS `&violation` condition type descriptor. *)
  val rtdViolation : ScmVal.rtd

  (* Standard R6RS `&assertion` condition type descriptor. *)
  val rtdAssertion : ScmVal.rtd

  (* Standard R6RS `&irritants` condition type descriptor. *)
  val rtdIrritants : ScmVal.rtd

  (* Standard R6RS `&who` condition type descriptor. *)
  val rtdWho : ScmVal.rtd

  (* Standard R6RS `&non-continuable` condition type descriptor. *)
  val rtdNonContinuable : ScmVal.rtd

  (* Standard R6RS `&implementation-restriction` condition type descriptor. *)
  val rtdImplRestriction : ScmVal.rtd

  (* Standard R6RS `&lexical` condition type descriptor. *)
  val rtdLexical : ScmVal.rtd

  (* Standard R6RS `&syntax` condition type descriptor. *)
  val rtdSyntax : ScmVal.rtd

  (* Standard R6RS `&undefined` condition type descriptor. *)
  val rtdUndefined : ScmVal.rtd

  (* Standard R6RS `&i/o` condition type descriptor. *)
  val rtdIo : ScmVal.rtd

  (* Standard R6RS `&i/o-read` condition type descriptor. *)
  val rtdIoRead : ScmVal.rtd

  (* Standard R6RS `&i/o-write` condition type descriptor. *)
  val rtdIoWrite : ScmVal.rtd

  (* Standard R6RS `&i/o-invalid-position` condition type descriptor. *)
  val rtdIoInvalidPosition : ScmVal.rtd

  (* Standard R6RS `&i/o-filename` condition type descriptor. *)
  val rtdIoFilename : ScmVal.rtd

  (* Standard R6RS `&i/o-file-protection` condition type descriptor. *)
  val rtdIoFileProtection : ScmVal.rtd

  (* Standard R6RS `&i/o-file-is-read-only` condition type descriptor. *)
  val rtdIoFileIsReadOnly : ScmVal.rtd

  (* Standard R6RS `&i/o-file-already-exists` condition type descriptor. *)
  val rtdIoFileAlreadyExists : ScmVal.rtd

  (* Standard R6RS `&i/o-file-does-not-exist` condition type descriptor. *)
  val rtdIoFileDoesNotExist : ScmVal.rtd

  (* Standard R6RS `&i/o-port` condition type descriptor. *)
  val rtdIoPort : ScmVal.rtd

  (* Standard R6RS `&i/o-decoding` condition type descriptor. *)
  val rtdIoDecoding : ScmVal.rtd

  (* Standard R6RS `&i/o-encoding` condition type descriptor. *)
  val rtdIoEncoding : ScmVal.rtd

  (* Standard R6RS `&no-infinities` condition type descriptor. *)
  val rtdNoInfinities : ScmVal.rtd

  (* Standard R6RS `&no-nans` condition type descriptor. *)
  val rtdNoNans : ScmVal.rtd

  (* `isCondition v` tests whether `v` is an R6RS condition object. *)
  val isCondition : ScmVal.scm_val -> bool

  (* `makeCondition cs` combines simple or compound conditions `cs`. *)
  val makeCondition : ScmVal.scm_val list -> ScmVal.scm_val rec_res

  (* `simpleConditions c` returns the flattened list of simple conditions in `c`. *)
  val simpleConditions : ScmVal.scm_val -> ScmVal.scm_val list rec_res

  (* `conditionPredicate rtd` returns a predicate testing for condition component `rtd`. *)
  val conditionPredicate : ScmVal.rtd -> ScmVal.scm_val -> bool

  (* `conditionAccessor (rtd, acc)` extracts a component via `acc` for `rtd`. *)
  val conditionAccessor : ScmVal.rtd * (ScmVal.scm_val -> ScmVal.scm_val rec_res) -> ScmVal.scm_val -> ScmVal.scm_val rec_res

  (* `makeAssertionError (who, msg, irritants)` builds a compound assertion condition. *)
  val makeAssertionError : string * string * ScmVal.scm_val list -> ScmVal.scm_val

  (* `makeRuntimeError (who, msg, irritants)` builds a compound error condition. *)
  val makeRuntimeError : string * string * ScmVal.scm_val list -> ScmVal.scm_val

  (* `makeIoError (rtd, who, msg, irritants)` builds a compound I/O error condition. *)
  val makeIoError : ScmVal.rtd * string * string * ScmVal.scm_val list -> ScmVal.scm_val

  (* ---- R7RS Error Objects ---- *)

  (* `isErrorObject v` tests whether `v` satisfies R7RS `error-object?`. *)
  val isErrorObject : ScmVal.scm_val -> bool

  (* `errorObjectMessage v` extracts the message string of error object `v`. *)
  val errorObjectMessage : ScmVal.scm_val -> string rec_res

  (* `errorObjectIrritants v` extracts the irritant list of error object `v`. *)
  val errorObjectIrritants : ScmVal.scm_val -> ScmVal.scm_val rec_res

  (* `isReadError v` tests whether `v` is an R7RS read error object. *)
  val isReadError : ScmVal.scm_val -> bool

  (* `isFileError v` tests whether `v` is an R7RS file error object. *)
  val isFileError : ScmVal.scm_val -> bool
end
