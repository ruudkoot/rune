# structure Idna

[Internationalized domain names](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **Idna**

|  |  |
| --- | --- |
| Signature | [`IDNA`](../sig/IDNA.md) |
| Status | required |
| Members | 51 |
| Tests | not listed |
| Source | [lib/idna/idna.sml](../../../../lib/idna/idna.sml) |

## Synopsis

```sml
structure Idna :> IDNA
```

## Members

What each means is on [`IDNA`](../sig/IDNA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/IDNA.md#type-config) | *a type of its own* |
| type | [`error`](../sig/IDNA.md#type-error) | `{code : error_code, codePoint : int option, labelIndex : int, message : string}` |
| datatype | [`error_code`](../sig/IDNA.md#type-error_code) | `InvalidUtf8` &#124; `InputTooLong` &#124; `EmptyDomain` &#124; `DomainTooLong` &#124; `EmptyLabel` &#124; `LabelTooLong` &#124; `NotNfc` &#124; `HyphenIn3And4` &#124; `LeadingHyphen` &#124; `TrailingHyphen` &#124; `AcePrefixDisallowed` &#124; `LabelContainsDot` &#124; `LeadingCombiningMark` &#124; `DisallowedCodePoint` &#124; `DisallowedAsciiStd3` &#124; `PunycodeInvalid` &#124; `PunycodeEmptyOrAscii` &#124; `PunycodeEncodeError` &#124; `BidiFirstChar` &#124; `BidiRtlChar` &#124; `BidiRtlEnd` &#124; `BidiMixedDigits` &#124; `BidiLtrChar` &#124; `BidiLtrEnd` &#124; `ContextJInvalidZwnj` &#124; `ContextJInvalidZwj` &#124; `ContextOInvalid` &#124; `UnassignedCodePoint` &#124; `RoundTripMismatch` |
| datatype | [`label_kind`](../sig/IDNA.md#type-label_kind) | `AsciiLdh` &#124; `ALabel` &#124; `ULabel` &#124; `NonLdhAscii` &#124; `InvalidLabel` |
| datatype | [`standard`](../sig/IDNA.md#type-standard) | `Uts46` &#124; `Idna2008` &#124; `Idna2008WithUts46Mapping` |
| exception | [`InvalidDomain`](../sig/IDNA.md#exn-invaliddomain) | `of error list` |
| val | [`checkBidiDomain`](../sig/IDNA.md#val-checkbididomain) | `int list list -> error list` |
| val | [`checkContextJ`](../sig/IDNA.md#val-checkcontextj) | `int list -> error list` |
| val | [`checkContextO`](../sig/IDNA.md#val-checkcontexto) | `int list -> error list` |
| val | [`classifyLabel`](../sig/IDNA.md#val-classifylabel) | `string -> label_kind` |
| val | [`compareDomain`](../sig/IDNA.md#val-comparedomain) | `string * string -> order` |
| val | [`default`](../sig/IDNA.md#val-default) | `config` |
| val | [`dns`](../sig/IDNA.md#val-dns) | `config` |
| val | [`domainToAscii`](../sig/IDNA.md#val-domaintoascii) | `{beStrict : bool} -> string -> string option` |
| val | [`domainToUnicode`](../sig/IDNA.md#val-domaintounicode) | `string -> string` |
| val | [`equalDomain`](../sig/IDNA.md#val-equaldomain) | `string * string -> bool` |
| val | [`errorCodeTag`](../sig/IDNA.md#val-errorcodetag) | `error_code -> string` |
| val | [`formatError`](../sig/IDNA.md#val-formaterror) | `error -> string` |
| val | [`idna2008Lookup`](../sig/IDNA.md#val-idna2008lookup) | `config` |
| val | [`idna2008Register`](../sig/IDNA.md#val-idna2008register) | `config` |
| val | [`isALabel`](../sig/IDNA.md#val-isalabel) | `string -> bool` |
| val | [`isULabel`](../sig/IDNA.md#val-isulabel) | `string -> bool` |
| val | [`isValid`](../sig/IDNA.md#val-isvalid) | `string -> bool` |
| val | [`isValidWith`](../sig/IDNA.md#val-isvalidwith) | `config -> string -> bool` |
| val | [`preprocessForIdna2008`](../sig/IDNA.md#val-preprocessforidna2008) | `string -> {errors : error list, unicode : string}` |
| val | [`splitLabels`](../sig/IDNA.md#val-splitlabels) | `string -> string list` |
| val | [`toAscii`](../sig/IDNA.md#val-toascii) | `string -> string` |
| val | [`toAsciiOpt`](../sig/IDNA.md#val-toasciiopt) | `string -> string option` |
| val | [`toAsciiOptWith`](../sig/IDNA.md#val-toasciioptwith) | `config -> string -> string option` |
| val | [`toAsciiResult`](../sig/IDNA.md#val-toasciiresult) | `config -> string -> {ascii : string, errors : error list}` |
| val | [`toAsciiWith`](../sig/IDNA.md#val-toasciiwith) | `config -> string -> string` |
| val | [`toUnicode`](../sig/IDNA.md#val-tounicode) | `string -> string` |
| val | [`toUnicodeLossy`](../sig/IDNA.md#val-tounicodelossy) | `string -> string` |
| val | [`toUnicodeLossyWith`](../sig/IDNA.md#val-tounicodelossywith) | `config -> string -> string` |
| val | [`toUnicodeResult`](../sig/IDNA.md#val-tounicoderesult) | `config -> string -> {errors : error list, unicode : string}` |
| val | [`toUnicodeWith`](../sig/IDNA.md#val-tounicodewith) | `config -> string -> string` |
| val | [`uts46`](../sig/IDNA.md#val-uts46) | `config` |
| val | [`uts46Relaxed`](../sig/IDNA.md#val-uts46relaxed) | `config` |
| val | [`uts46Transitional`](../sig/IDNA.md#val-uts46transitional) | `config` |
| val | [`version`](../sig/IDNA.md#val-version) | `string` |
| val | [`withAllowTrailingDot`](../sig/IDNA.md#val-withallowtrailingdot) | `bool -> config -> config` |
| val | [`withCheckBidi`](../sig/IDNA.md#val-withcheckbidi) | `bool -> config -> config` |
| val | [`withCheckContextO`](../sig/IDNA.md#val-withcheckcontexto) | `bool -> config -> config` |
| val | [`withCheckHyphens`](../sig/IDNA.md#val-withcheckhyphens) | `bool -> config -> config` |
| val | [`withCheckJoiners`](../sig/IDNA.md#val-withcheckjoiners) | `bool -> config -> config` |
| val | [`withIgnoreInvalidPunycode`](../sig/IDNA.md#val-withignoreinvalidpunycode) | `bool -> config -> config` |
| val | [`withMaxInputBytes`](../sig/IDNA.md#val-withmaxinputbytes) | `int -> config -> config` |
| val | [`withStandard`](../sig/IDNA.md#val-withstandard) | `standard -> config -> config` |
| val | [`withTransitional`](../sig/IDNA.md#val-withtransitional) | `bool -> config -> config` |
| val | [`withUseStd3AsciiRules`](../sig/IDNA.md#val-withusestd3asciirules) | `bool -> config -> config` |
| val | [`withVerifyDnsLength`](../sig/IDNA.md#val-withverifydnslength) | `bool -> config -> config` |

---

<sub>Generated by runedoc from lib/idna/idna.sml; do not edit.</sub>
