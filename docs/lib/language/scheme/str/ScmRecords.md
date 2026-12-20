# structure ScmRecords

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **ScmRecords**

|  |  |
| --- | --- |
| Signature | [`SCM_RECORDS`](../sig/SCM_RECORDS.md) |
| Status | required |
| Members | 61 |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_records.sml](../../../../../lib/language/scheme/runtime/scm_records.sml) |

## Synopsis

```sml
structure ScmRecords :> SCM_RECORDS
```

## Members

What each means is on [`SCM_RECORDS`](../sig/SCM_RECORDS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`rec_res`](../sig/SCM_RECORDS.md#type-rec_res) | `RecOk` &#124; `RecErr` |
| val | [`conditionAccessor`](../sig/SCM_RECORDS.md#val-conditionaccessor) | `ScmVal.rtd * (ScmVal.scm_val -> ScmVal.scm_val rec_res) -> ScmVal.scm_val -> ScmVal.scm_val rec_res` |
| val | [`conditionPredicate`](../sig/SCM_RECORDS.md#val-conditionpredicate) | `ScmVal.rtd -> ScmVal.scm_val -> bool` |
| val | [`errorObjectIrritants`](../sig/SCM_RECORDS.md#val-errorobjectirritants) | `ScmVal.scm_val -> ScmVal.scm_val rec_res` |
| val | [`errorObjectMessage`](../sig/SCM_RECORDS.md#val-errorobjectmessage) | `ScmVal.scm_val -> string rec_res` |
| val | [`isCondition`](../sig/SCM_RECORDS.md#val-iscondition) | `ScmVal.scm_val -> bool` |
| val | [`isErrorObject`](../sig/SCM_RECORDS.md#val-iserrorobject) | `ScmVal.scm_val -> bool` |
| val | [`isFileError`](../sig/SCM_RECORDS.md#val-isfileerror) | `ScmVal.scm_val -> bool` |
| val | [`isInstanceOf`](../sig/SCM_RECORDS.md#val-isinstanceof) | `ScmVal.rtd * ScmVal.scm_val -> bool` |
| val | [`isReadError`](../sig/SCM_RECORDS.md#val-isreaderror) | `ScmVal.scm_val -> bool` |
| val | [`isRecord`](../sig/SCM_RECORDS.md#val-isrecord) | `ScmVal.scm_val -> bool` |
| val | [`isRtd`](../sig/SCM_RECORDS.md#val-isrtd) | `ScmVal.rtd * ScmVal.rtd -> bool` |
| val | [`isRtdFieldMutable`](../sig/SCM_RECORDS.md#val-isrtdfieldmutable) | `ScmVal.rtd * int -> bool rec_res` |
| val | [`isRtdGenerative`](../sig/SCM_RECORDS.md#val-isrtdgenerative) | `ScmVal.rtd -> bool` |
| val | [`isRtdOpaque`](../sig/SCM_RECORDS.md#val-isrtdopaque) | `ScmVal.rtd -> bool` |
| val | [`isRtdSealed`](../sig/SCM_RECORDS.md#val-isrtdsealed) | `ScmVal.rtd -> bool` |
| val | [`makeAssertionError`](../sig/SCM_RECORDS.md#val-makeassertionerror) | `string * string * ScmVal.scm_val list -> ScmVal.scm_val` |
| val | [`makeCondition`](../sig/SCM_RECORDS.md#val-makecondition) | `ScmVal.scm_val list -> ScmVal.scm_val rec_res` |
| val | [`makeIoError`](../sig/SCM_RECORDS.md#val-makeioerror) | `ScmVal.rtd * string * string * ScmVal.scm_val list -> ScmVal.scm_val` |
| val | [`makeRcd`](../sig/SCM_RECORDS.md#val-makercd) | `{parentRcd : ScmVal.rcd option, protocol : ScmVal.proc_val option, rtd : ScmVal.rtd} -> ScmVal.rcd rec_res` |
| val | [`makeRecordDirect`](../sig/SCM_RECORDS.md#val-makerecorddirect) | `ScmVal.rtd * ScmVal.scm_val list -> ScmVal.scm_val rec_res` |
| val | [`makeRtd`](../sig/SCM_RECORDS.md#val-makertd) | `{fields : (string * bool) vector, name : string, opaque : bool, parent : ScmVal.rtd option, sealed : bool, uid : string option} -> ScmVal.rtd rec_res` |
| val | [`makeRuntimeError`](../sig/SCM_RECORDS.md#val-makeruntimeerror) | `string * string * ScmVal.scm_val list -> ScmVal.scm_val` |
| val | [`recordAccessor`](../sig/SCM_RECORDS.md#val-recordaccessor) | `ScmVal.rtd * int -> ScmVal.scm_val -> ScmVal.scm_val rec_res` |
| val | [`recordConstructor`](../sig/SCM_RECORDS.md#val-recordconstructor) | `ScmVal.rcd -> ScmVal.proc_val` |
| val | [`recordMutator`](../sig/SCM_RECORDS.md#val-recordmutator) | `ScmVal.rtd * int -> ScmVal.scm_val * ScmVal.scm_val -> unit rec_res` |
| val | [`recordPredicate`](../sig/SCM_RECORDS.md#val-recordpredicate) | `ScmVal.rtd -> ScmVal.scm_val -> bool` |
| val | [`recordRtd`](../sig/SCM_RECORDS.md#val-recordrtd) | `ScmVal.scm_val -> ScmVal.rtd rec_res` |
| val | [`rtdAssertion`](../sig/SCM_RECORDS.md#val-rtdassertion) | `ScmVal.rtd` |
| val | [`rtdCondition`](../sig/SCM_RECORDS.md#val-rtdcondition) | `ScmVal.rtd` |
| val | [`rtdError`](../sig/SCM_RECORDS.md#val-rtderror) | `ScmVal.rtd` |
| val | [`rtdFieldNames`](../sig/SCM_RECORDS.md#val-rtdfieldnames) | `ScmVal.rtd -> string vector` |
| val | [`rtdImplRestriction`](../sig/SCM_RECORDS.md#val-rtdimplrestriction) | `ScmVal.rtd` |
| val | [`rtdIo`](../sig/SCM_RECORDS.md#val-rtdio) | `ScmVal.rtd` |
| val | [`rtdIoDecoding`](../sig/SCM_RECORDS.md#val-rtdiodecoding) | `ScmVal.rtd` |
| val | [`rtdIoEncoding`](../sig/SCM_RECORDS.md#val-rtdioencoding) | `ScmVal.rtd` |
| val | [`rtdIoFileAlreadyExists`](../sig/SCM_RECORDS.md#val-rtdiofilealreadyexists) | `ScmVal.rtd` |
| val | [`rtdIoFileDoesNotExist`](../sig/SCM_RECORDS.md#val-rtdiofiledoesnotexist) | `ScmVal.rtd` |
| val | [`rtdIoFileIsReadOnly`](../sig/SCM_RECORDS.md#val-rtdiofileisreadonly) | `ScmVal.rtd` |
| val | [`rtdIoFileProtection`](../sig/SCM_RECORDS.md#val-rtdiofileprotection) | `ScmVal.rtd` |
| val | [`rtdIoFilename`](../sig/SCM_RECORDS.md#val-rtdiofilename) | `ScmVal.rtd` |
| val | [`rtdIoInvalidPosition`](../sig/SCM_RECORDS.md#val-rtdioinvalidposition) | `ScmVal.rtd` |
| val | [`rtdIoPort`](../sig/SCM_RECORDS.md#val-rtdioport) | `ScmVal.rtd` |
| val | [`rtdIoRead`](../sig/SCM_RECORDS.md#val-rtdioread) | `ScmVal.rtd` |
| val | [`rtdIoWrite`](../sig/SCM_RECORDS.md#val-rtdiowrite) | `ScmVal.rtd` |
| val | [`rtdIrritants`](../sig/SCM_RECORDS.md#val-rtdirritants) | `ScmVal.rtd` |
| val | [`rtdLexical`](../sig/SCM_RECORDS.md#val-rtdlexical) | `ScmVal.rtd` |
| val | [`rtdMessage`](../sig/SCM_RECORDS.md#val-rtdmessage) | `ScmVal.rtd` |
| val | [`rtdName`](../sig/SCM_RECORDS.md#val-rtdname) | `ScmVal.rtd -> string` |
| val | [`rtdNoInfinities`](../sig/SCM_RECORDS.md#val-rtdnoinfinities) | `ScmVal.rtd` |
| val | [`rtdNoNans`](../sig/SCM_RECORDS.md#val-rtdnonans) | `ScmVal.rtd` |
| val | [`rtdNonContinuable`](../sig/SCM_RECORDS.md#val-rtdnoncontinuable) | `ScmVal.rtd` |
| val | [`rtdParent`](../sig/SCM_RECORDS.md#val-rtdparent) | `ScmVal.rtd -> ScmVal.rtd option` |
| val | [`rtdSerious`](../sig/SCM_RECORDS.md#val-rtdserious) | `ScmVal.rtd` |
| val | [`rtdSyntax`](../sig/SCM_RECORDS.md#val-rtdsyntax) | `ScmVal.rtd` |
| val | [`rtdUid`](../sig/SCM_RECORDS.md#val-rtduid) | `ScmVal.rtd -> string option` |
| val | [`rtdUndefined`](../sig/SCM_RECORDS.md#val-rtdundefined) | `ScmVal.rtd` |
| val | [`rtdViolation`](../sig/SCM_RECORDS.md#val-rtdviolation) | `ScmVal.rtd` |
| val | [`rtdWarning`](../sig/SCM_RECORDS.md#val-rtdwarning) | `ScmVal.rtd` |
| val | [`rtdWho`](../sig/SCM_RECORDS.md#val-rtdwho) | `ScmVal.rtd` |
| val | [`simpleConditions`](../sig/SCM_RECORDS.md#val-simpleconditions) | `ScmVal.scm_val -> ScmVal.scm_val list rec_res` |

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_records.sml; do not edit.</sub>
