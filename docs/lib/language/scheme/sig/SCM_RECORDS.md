# signature SCM_RECORDS

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_RECORDS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/runtime/scm\_records\_sig.sml](../../../../../lib/language/scheme/runtime/scm_records_sig.sml) |

## Synopsis

```sml
signature SCM_RECORDS
structure ScmRecords :> SCM_RECORDS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmRecords`](../str/ScmRecords.md) |  | [lib/language/scheme/runtime/scm\_records.sml](../../../../../lib/language/scheme/runtime/scm_records.sml) |

Unified R6RS procedural/inspection/syntactic records and R7RS/SRFI-9
records, plus the R6RS compound condition hierarchy and R7RS error objects
(docs/plans/language/scheme.md, M7).

## Contents

[Record Type Descriptors (RTDs) and Record Constructor Descriptors (RCDs)](#record-type-descriptors-rtds-and-record-constructor-descriptors-rcds) &middot;
[Inspection](#inspection) &middot;
[R6RS Compound Conditions &amp; Standard Condition Hierarchy](#r6rs-compound-conditions--standard-condition-hierarchy) &middot;
[R7RS Error Objects](#r7rs-error-objects)

## Interface

<pre>
signature SCM_RECORDS =
sig
  datatype 'a <a href="#type-rec_res">rec_res</a> =
      <a href="#con-recok">RecOk</a> of 'a
    | <a href="#con-recerr">RecErr</a> of string
  val <a href="#val-makertd">makeRtd</a> : {
    <a href="#fld-makertd.name">name</a> : string,
    <a href="#fld-makertd.parent">parent</a> : ScmVal.rtd option,
    <a href="#fld-makertd.uid">uid</a> : string option,
    <a href="#fld-makertd.sealed">sealed</a> : bool,
    <a href="#fld-makertd.opaque">opaque</a> : bool,
    <a href="#fld-makertd.fields">fields</a> : (string * bool) vector
  } -&gt; ScmVal.rtd rec_res
  val <a href="#val-isrtd">isRtd</a> : ScmVal.rtd * ScmVal.rtd -&gt; bool
  val <a href="#val-isinstanceof">isInstanceOf</a> : ScmVal.rtd * ScmVal.scm_val -&gt; bool
  val <a href="#val-makercd">makeRcd</a> : {
    <a href="#fld-makercd.rtd">rtd</a> : ScmVal.rtd,
    <a href="#fld-makercd.parentrcd">parentRcd</a> : ScmVal.rcd option,
    <a href="#fld-makercd.protocol">protocol</a> : ScmVal.proc_val option
  } -&gt; ScmVal.rcd rec_res
  val <a href="#val-recordconstructor">recordConstructor</a> : ScmVal.rcd -&gt; ScmVal.proc_val
  val <a href="#val-recordpredicate">recordPredicate</a> : ScmVal.rtd -&gt; ScmVal.scm_val -&gt; bool
  val <a href="#val-recordaccessor">recordAccessor</a> : ScmVal.rtd * int -&gt; ScmVal.scm_val -&gt; ScmVal.scm_val rec_res
  val <a href="#val-recordmutator">recordMutator</a> : ScmVal.rtd * int -&gt; ScmVal.scm_val * ScmVal.scm_val -&gt; unit rec_res
  val <a href="#val-makerecorddirect">makeRecordDirect</a> : ScmVal.rtd * ScmVal.scm_val list -&gt; ScmVal.scm_val rec_res
  val <a href="#val-isrecord">isRecord</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-recordrtd">recordRtd</a> : ScmVal.scm_val -&gt; ScmVal.rtd rec_res
  val <a href="#val-rtdname">rtdName</a> : ScmVal.rtd -&gt; string
  val <a href="#val-rtdparent">rtdParent</a> : ScmVal.rtd -&gt; ScmVal.rtd option
  val <a href="#val-rtduid">rtdUid</a> : ScmVal.rtd -&gt; string option
  val <a href="#val-isrtdgenerative">isRtdGenerative</a> : ScmVal.rtd -&gt; bool
  val <a href="#val-isrtdsealed">isRtdSealed</a> : ScmVal.rtd -&gt; bool
  val <a href="#val-isrtdopaque">isRtdOpaque</a> : ScmVal.rtd -&gt; bool
  val <a href="#val-rtdfieldnames">rtdFieldNames</a> : ScmVal.rtd -&gt; string vector
  val <a href="#val-isrtdfieldmutable">isRtdFieldMutable</a> : ScmVal.rtd * int -&gt; bool rec_res
  val <a href="#val-rtdcondition">rtdCondition</a> : ScmVal.rtd
  val <a href="#val-rtdmessage">rtdMessage</a> : ScmVal.rtd
  val <a href="#val-rtdwarning">rtdWarning</a> : ScmVal.rtd
  val <a href="#val-rtdserious">rtdSerious</a> : ScmVal.rtd
  val <a href="#val-rtderror">rtdError</a> : ScmVal.rtd
  val <a href="#val-rtdviolation">rtdViolation</a> : ScmVal.rtd
  val <a href="#val-rtdassertion">rtdAssertion</a> : ScmVal.rtd
  val <a href="#val-rtdirritants">rtdIrritants</a> : ScmVal.rtd
  val <a href="#val-rtdwho">rtdWho</a> : ScmVal.rtd
  val <a href="#val-rtdnoncontinuable">rtdNonContinuable</a> : ScmVal.rtd
  val <a href="#val-rtdimplrestriction">rtdImplRestriction</a> : ScmVal.rtd
  val <a href="#val-rtdlexical">rtdLexical</a> : ScmVal.rtd
  val <a href="#val-rtdsyntax">rtdSyntax</a> : ScmVal.rtd
  val <a href="#val-rtdundefined">rtdUndefined</a> : ScmVal.rtd
  val <a href="#val-rtdio">rtdIo</a> : ScmVal.rtd
  val <a href="#val-rtdioread">rtdIoRead</a> : ScmVal.rtd
  val <a href="#val-rtdiowrite">rtdIoWrite</a> : ScmVal.rtd
  val <a href="#val-rtdioinvalidposition">rtdIoInvalidPosition</a> : ScmVal.rtd
  val <a href="#val-rtdiofilename">rtdIoFilename</a> : ScmVal.rtd
  val <a href="#val-rtdiofileprotection">rtdIoFileProtection</a> : ScmVal.rtd
  val <a href="#val-rtdiofileisreadonly">rtdIoFileIsReadOnly</a> : ScmVal.rtd
  val <a href="#val-rtdiofilealreadyexists">rtdIoFileAlreadyExists</a> : ScmVal.rtd
  val <a href="#val-rtdiofiledoesnotexist">rtdIoFileDoesNotExist</a> : ScmVal.rtd
  val <a href="#val-rtdioport">rtdIoPort</a> : ScmVal.rtd
  val <a href="#val-rtdiodecoding">rtdIoDecoding</a> : ScmVal.rtd
  val <a href="#val-rtdioencoding">rtdIoEncoding</a> : ScmVal.rtd
  val <a href="#val-rtdnoinfinities">rtdNoInfinities</a> : ScmVal.rtd
  val <a href="#val-rtdnonans">rtdNoNans</a> : ScmVal.rtd
  val <a href="#val-iscondition">isCondition</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-makecondition">makeCondition</a> : ScmVal.scm_val list -&gt; ScmVal.scm_val rec_res
  val <a href="#val-simpleconditions">simpleConditions</a> : ScmVal.scm_val -&gt; ScmVal.scm_val list rec_res
  val <a href="#val-conditionpredicate">conditionPredicate</a> : ScmVal.rtd -&gt; ScmVal.scm_val -&gt; bool
  val <a href="#val-conditionaccessor">conditionAccessor</a> : ScmVal.rtd * (ScmVal.scm_val -&gt; ScmVal.scm_val rec_res) -&gt; ScmVal.scm_val -&gt; ScmVal.scm_val rec_res
  val <a href="#val-makeassertionerror">makeAssertionError</a> : string * string * ScmVal.scm_val list -&gt; ScmVal.scm_val
  val <a href="#val-makeruntimeerror">makeRuntimeError</a> : string * string * ScmVal.scm_val list -&gt; ScmVal.scm_val
  val <a href="#val-makeioerror">makeIoError</a> : ScmVal.rtd * string * string * ScmVal.scm_val list -&gt; ScmVal.scm_val
  val <a href="#val-iserrorobject">isErrorObject</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-errorobjectmessage">errorObjectMessage</a> : ScmVal.scm_val -&gt; string rec_res
  val <a href="#val-errorobjectirritants">errorObjectIrritants</a> : ScmVal.scm_val -&gt; ScmVal.scm_val rec_res
  val <a href="#val-isreaderror">isReadError</a> : ScmVal.scm_val -&gt; bool
  val <a href="#val-isfileerror">isFileError</a> : ScmVal.scm_val -&gt; bool
end
</pre>

### <a name="type-rec_res"></a>`rec_res`

```sml
datatype 'a rec_res =
    RecOk of 'a
  | RecErr of string
```

Result of a record or condition operation: either a value or an error message.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-recok"></a>`RecOk` | `'a` |  |
| <a name="con-recerr"></a>`RecErr` | `string` |  |

## Record Type Descriptors (RTDs) and Record Constructor Descriptors (RCDs)

### <a name="val-makertd"></a>`makeRtd`

```sml
val makeRtd : {
  name : string,
  parent : ScmVal.rtd option,
  uid : string option,
  sealed : bool,
  opaque : bool,
  fields : (string * bool) vector
} -> ScmVal.rtd rec_res
```

`makeRtd {name, parent, uid, sealed, opaque, fields}` creates an RTD.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makertd.name"></a>`name` | `string` |  |
| <a name="fld-makertd.parent"></a>`parent` | `ScmVal.rtd option` |  |
| <a name="fld-makertd.uid"></a>`uid` | `string option` |  |
| <a name="fld-makertd.sealed"></a>`sealed` | `bool` |  |
| <a name="fld-makertd.opaque"></a>`opaque` | `bool` |  |
| <a name="fld-makertd.fields"></a>`fields` | `(string * bool) vector` |  |

### <a name="val-isrtd"></a>`isRtd`

```sml
val isRtd : ScmVal.rtd * ScmVal.rtd -> bool
```

`isRtd (child, parent)` tests whether `child` equals or inherits from `parent`.

### <a name="val-isinstanceof"></a>`isInstanceOf`

```sml
val isInstanceOf : ScmVal.rtd * ScmVal.scm_val -> bool
```

`isInstanceOf (rtd, v)` tests whether `v` is an instance of `rtd` or a subtype.

### <a name="val-makercd"></a>`makeRcd`

```sml
val makeRcd : {
  rtd : ScmVal.rtd,
  parentRcd : ScmVal.rcd option,
  protocol : ScmVal.proc_val option
} -> ScmVal.rcd rec_res
```

`makeRcd {rtd, parentRcd, protocol}` constructs a record constructor descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makercd.rtd"></a>`rtd` | `ScmVal.rtd` |  |
| <a name="fld-makercd.parentrcd"></a>`parentRcd` | `ScmVal.rcd option` |  |
| <a name="fld-makercd.protocol"></a>`protocol` | `ScmVal.proc_val option` |  |

### <a name="val-recordconstructor"></a>`recordConstructor`

```sml
val recordConstructor : ScmVal.rcd -> ScmVal.proc_val
```

`recordConstructor rcd` builds the Scheme constructor procedure for `rcd`.

### <a name="val-recordpredicate"></a>`recordPredicate`

```sml
val recordPredicate : ScmVal.rtd -> ScmVal.scm_val -> bool
```

`recordPredicate rtd` returns a predicate testing membership in `rtd`.

### <a name="val-recordaccessor"></a>`recordAccessor`

```sml
val recordAccessor : ScmVal.rtd * int -> ScmVal.scm_val -> ScmVal.scm_val rec_res
```

`recordAccessor (rtd, k)` returns a field getter for field `k` of `rtd`.

### <a name="val-recordmutator"></a>`recordMutator`

```sml
val recordMutator : ScmVal.rtd * int -> ScmVal.scm_val * ScmVal.scm_val -> unit rec_res
```

`recordMutator (rtd, k)` returns a field setter for mutable field `k` of `rtd`.

### <a name="val-makerecorddirect"></a>`makeRecordDirect`

```sml
val makeRecordDirect : ScmVal.rtd * ScmVal.scm_val list -> ScmVal.scm_val rec_res
```

`makeRecordDirect (rtd, args)` constructs an instance of `rtd` directly.

## Inspection

### <a name="val-isrecord"></a>`isRecord`

```sml
val isRecord : ScmVal.scm_val -> bool
```

`isRecord v` tests whether `v` is a non-opaque Scheme record.

### <a name="val-recordrtd"></a>`recordRtd`

```sml
val recordRtd : ScmVal.scm_val -> ScmVal.rtd rec_res
```

`recordRtd v` returns the RTD of non-opaque record `v`.

### <a name="val-rtdname"></a>`rtdName`

```sml
val rtdName : ScmVal.rtd -> string
```

`rtdName rtd` returns the symbolic name of `rtd`.

### <a name="val-rtdparent"></a>`rtdParent`

```sml
val rtdParent : ScmVal.rtd -> ScmVal.rtd option
```

`rtdParent rtd` returns the parent RTD of `rtd`, if any.

### <a name="val-rtduid"></a>`rtdUid`

```sml
val rtdUid : ScmVal.rtd -> string option
```

`rtdUid rtd` returns the nongenerative UID of `rtd`, if any.

### <a name="val-isrtdgenerative"></a>`isRtdGenerative`

```sml
val isRtdGenerative : ScmVal.rtd -> bool
```

`isRtdGenerative rtd` tests whether `rtd` is generative.

### <a name="val-isrtdsealed"></a>`isRtdSealed`

```sml
val isRtdSealed : ScmVal.rtd -> bool
```

`isRtdSealed rtd` tests whether `rtd` is sealed against inheritance.

### <a name="val-isrtdopaque"></a>`isRtdOpaque`

```sml
val isRtdOpaque : ScmVal.rtd -> bool
```

`isRtdOpaque rtd` tests whether instances of `rtd` are opaque.

### <a name="val-rtdfieldnames"></a>`rtdFieldNames`

```sml
val rtdFieldNames : ScmVal.rtd -> string vector
```

`rtdFieldNames rtd` returns the declared field names of `rtd`.

### <a name="val-isrtdfieldmutable"></a>`isRtdFieldMutable`

```sml
val isRtdFieldMutable : ScmVal.rtd * int -> bool rec_res
```

`isRtdFieldMutable (rtd, k)` tests whether field `k` of `rtd` is mutable.

## R6RS Compound Conditions &amp; Standard Condition Hierarchy

### <a name="val-rtdcondition"></a>`rtdCondition`

```sml
val rtdCondition : ScmVal.rtd
```

Standard R6RS `&condition` root record type descriptor.

### <a name="val-rtdmessage"></a>`rtdMessage`

```sml
val rtdMessage : ScmVal.rtd
```

Standard R6RS `&message` condition type descriptor.

### <a name="val-rtdwarning"></a>`rtdWarning`

```sml
val rtdWarning : ScmVal.rtd
```

Standard R6RS `&warning` condition type descriptor.

### <a name="val-rtdserious"></a>`rtdSerious`

```sml
val rtdSerious : ScmVal.rtd
```

Standard R6RS `&serious` condition type descriptor.

### <a name="val-rtderror"></a>`rtdError`

```sml
val rtdError : ScmVal.rtd
```

Standard R6RS `&error` condition type descriptor.

### <a name="val-rtdviolation"></a>`rtdViolation`

```sml
val rtdViolation : ScmVal.rtd
```

Standard R6RS `&violation` condition type descriptor.

### <a name="val-rtdassertion"></a>`rtdAssertion`

```sml
val rtdAssertion : ScmVal.rtd
```

Standard R6RS `&assertion` condition type descriptor.

### <a name="val-rtdirritants"></a>`rtdIrritants`

```sml
val rtdIrritants : ScmVal.rtd
```

Standard R6RS `&irritants` condition type descriptor.

### <a name="val-rtdwho"></a>`rtdWho`

```sml
val rtdWho : ScmVal.rtd
```

Standard R6RS `&who` condition type descriptor.

### <a name="val-rtdnoncontinuable"></a>`rtdNonContinuable`

```sml
val rtdNonContinuable : ScmVal.rtd
```

Standard R6RS `&non-continuable` condition type descriptor.

### <a name="val-rtdimplrestriction"></a>`rtdImplRestriction`

```sml
val rtdImplRestriction : ScmVal.rtd
```

Standard R6RS `&implementation-restriction` condition type descriptor.

### <a name="val-rtdlexical"></a>`rtdLexical`

```sml
val rtdLexical : ScmVal.rtd
```

Standard R6RS `&lexical` condition type descriptor.

### <a name="val-rtdsyntax"></a>`rtdSyntax`

```sml
val rtdSyntax : ScmVal.rtd
```

Standard R6RS `&syntax` condition type descriptor.

### <a name="val-rtdundefined"></a>`rtdUndefined`

```sml
val rtdUndefined : ScmVal.rtd
```

Standard R6RS `&undefined` condition type descriptor.

### <a name="val-rtdio"></a>`rtdIo`

```sml
val rtdIo : ScmVal.rtd
```

Standard R6RS `&i/o` condition type descriptor.

### <a name="val-rtdioread"></a>`rtdIoRead`

```sml
val rtdIoRead : ScmVal.rtd
```

Standard R6RS `&i/o-read` condition type descriptor.

### <a name="val-rtdiowrite"></a>`rtdIoWrite`

```sml
val rtdIoWrite : ScmVal.rtd
```

Standard R6RS `&i/o-write` condition type descriptor.

### <a name="val-rtdioinvalidposition"></a>`rtdIoInvalidPosition`

```sml
val rtdIoInvalidPosition : ScmVal.rtd
```

Standard R6RS `&i/o-invalid-position` condition type descriptor.

### <a name="val-rtdiofilename"></a>`rtdIoFilename`

```sml
val rtdIoFilename : ScmVal.rtd
```

Standard R6RS `&i/o-filename` condition type descriptor.

### <a name="val-rtdiofileprotection"></a>`rtdIoFileProtection`

```sml
val rtdIoFileProtection : ScmVal.rtd
```

Standard R6RS `&i/o-file-protection` condition type descriptor.

### <a name="val-rtdiofileisreadonly"></a>`rtdIoFileIsReadOnly`

```sml
val rtdIoFileIsReadOnly : ScmVal.rtd
```

Standard R6RS `&i/o-file-is-read-only` condition type descriptor.

### <a name="val-rtdiofilealreadyexists"></a>`rtdIoFileAlreadyExists`

```sml
val rtdIoFileAlreadyExists : ScmVal.rtd
```

Standard R6RS `&i/o-file-already-exists` condition type descriptor.

### <a name="val-rtdiofiledoesnotexist"></a>`rtdIoFileDoesNotExist`

```sml
val rtdIoFileDoesNotExist : ScmVal.rtd
```

Standard R6RS `&i/o-file-does-not-exist` condition type descriptor.

### <a name="val-rtdioport"></a>`rtdIoPort`

```sml
val rtdIoPort : ScmVal.rtd
```

Standard R6RS `&i/o-port` condition type descriptor.

### <a name="val-rtdiodecoding"></a>`rtdIoDecoding`

```sml
val rtdIoDecoding : ScmVal.rtd
```

Standard R6RS `&i/o-decoding` condition type descriptor.

### <a name="val-rtdioencoding"></a>`rtdIoEncoding`

```sml
val rtdIoEncoding : ScmVal.rtd
```

Standard R6RS `&i/o-encoding` condition type descriptor.

### <a name="val-rtdnoinfinities"></a>`rtdNoInfinities`

```sml
val rtdNoInfinities : ScmVal.rtd
```

Standard R6RS `&no-infinities` condition type descriptor.

### <a name="val-rtdnonans"></a>`rtdNoNans`

```sml
val rtdNoNans : ScmVal.rtd
```

Standard R6RS `&no-nans` condition type descriptor.

### <a name="val-iscondition"></a>`isCondition`

```sml
val isCondition : ScmVal.scm_val -> bool
```

`isCondition v` tests whether `v` is an R6RS condition object.

### <a name="val-makecondition"></a>`makeCondition`

```sml
val makeCondition : ScmVal.scm_val list -> ScmVal.scm_val rec_res
```

`makeCondition cs` combines simple or compound conditions `cs`.

### <a name="val-simpleconditions"></a>`simpleConditions`

```sml
val simpleConditions : ScmVal.scm_val -> ScmVal.scm_val list rec_res
```

`simpleConditions c` returns the flattened list of simple conditions in `c`.

### <a name="val-conditionpredicate"></a>`conditionPredicate`

```sml
val conditionPredicate : ScmVal.rtd -> ScmVal.scm_val -> bool
```

`conditionPredicate rtd` returns a predicate testing for condition component `rtd`.

### <a name="val-conditionaccessor"></a>`conditionAccessor`

```sml
val conditionAccessor : ScmVal.rtd * (ScmVal.scm_val -> ScmVal.scm_val rec_res) -> ScmVal.scm_val -> ScmVal.scm_val rec_res
```

`conditionAccessor (rtd, acc)` extracts a component via `acc` for `rtd`.

### <a name="val-makeassertionerror"></a>`makeAssertionError`

```sml
val makeAssertionError : string * string * ScmVal.scm_val list -> ScmVal.scm_val
```

`makeAssertionError (who, msg, irritants)` builds a compound assertion condition.

### <a name="val-makeruntimeerror"></a>`makeRuntimeError`

```sml
val makeRuntimeError : string * string * ScmVal.scm_val list -> ScmVal.scm_val
```

`makeRuntimeError (who, msg, irritants)` builds a compound error condition.

### <a name="val-makeioerror"></a>`makeIoError`

```sml
val makeIoError : ScmVal.rtd * string * string * ScmVal.scm_val list -> ScmVal.scm_val
```

`makeIoError (rtd, who, msg, irritants)` builds a compound I/O error condition.

## R7RS Error Objects

### <a name="val-iserrorobject"></a>`isErrorObject`

```sml
val isErrorObject : ScmVal.scm_val -> bool
```

`isErrorObject v` tests whether `v` satisfies R7RS `error-object?`.

### <a name="val-errorobjectmessage"></a>`errorObjectMessage`

```sml
val errorObjectMessage : ScmVal.scm_val -> string rec_res
```

`errorObjectMessage v` extracts the message string of error object `v`.

### <a name="val-errorobjectirritants"></a>`errorObjectIrritants`

```sml
val errorObjectIrritants : ScmVal.scm_val -> ScmVal.scm_val rec_res
```

`errorObjectIrritants v` extracts the irritant list of error object `v`.

### <a name="val-isreaderror"></a>`isReadError`

```sml
val isReadError : ScmVal.scm_val -> bool
```

`isReadError v` tests whether `v` is an R7RS read error object.

### <a name="val-isfileerror"></a>`isFileError`

```sml
val isFileError : ScmVal.scm_val -> bool
```

`isFileError v` tests whether `v` is an R7RS file error object.

---

<sub>Generated by runedoc from lib/language/scheme/runtime/scm\_records\_sig.sml; do not edit.</sub>
