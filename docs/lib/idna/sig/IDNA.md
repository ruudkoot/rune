# signature IDNA

[Internationalized domain names](../README.md) &rsaquo; XML and Web &rsaquo; **IDNA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 51 of 51 entries documented |
| Tests | not listed |
| Source | [lib/idna/idna\_sig.sml](../../../../lib/idna/idna_sig.sml) |

## Synopsis

```sml
signature IDNA
structure Idna :> IDNA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Idna`](../str/Idna.md) |  | [lib/idna/idna.sml](../../../../lib/idna/idna.sml) |

Internationalized Domain Names for Applications (IDNA):
Unicode Technical Standard \#46 Revision 36 (Unicode 18.0.0),
IETF IDNA2008 (RFC 5890-5894), and WHATWG URL Standard section 3.3.

Default operations use UTS \#46 Nontransitional Processing (Conformance
Clause C2) with `UseSTD3ASCIIRules`, `CheckHyphens`, `CheckBidi`,
`CheckJoiners`, and `VerifyDnsLength` enabled. Plain lowercase ASCII LDH
domains take a zero-table-load fast path.

## Contents

[Configuration presets and builders](#configuration-presets-and-builders) &middot;
[Core UTS \#46 and IDNA2008 processing](#core-uts-46-and-idna2008-processing) &middot;
[WHATWG URL Standard section 3.3](#whatwg-url-standard-section-33) &middot;
[Comparison and label-level operations](#comparison-and-label-level-operations) &middot;
[Error formatting](#error-formatting)

## Interface

<pre>
signature IDNA =
sig
  val <a href="#val-version">version</a> : string
  datatype <a href="#type-standard">standard</a> =
      <a href="#con-uts46">Uts46</a>
    | <a href="#con-idna2008">Idna2008</a>
    | <a href="#con-idna2008withuts46mapping">Idna2008WithUts46Mapping</a>
  type <a href="#type-config">config</a>
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-invalidutf8">InvalidUtf8</a>
    | <a href="#con-inputtoolong">InputTooLong</a>
    | <a href="#con-emptydomain">EmptyDomain</a>
    | <a href="#con-domaintoolong">DomainTooLong</a>
    | <a href="#con-emptylabel">EmptyLabel</a>
    | <a href="#con-labeltoolong">LabelTooLong</a>
    | <a href="#con-notnfc">NotNfc</a>
    | <a href="#con-hyphenin3and4">HyphenIn3And4</a>
    | <a href="#con-leadinghyphen">LeadingHyphen</a>
    | <a href="#con-trailinghyphen">TrailingHyphen</a>
    | <a href="#con-aceprefixdisallowed">AcePrefixDisallowed</a>
    | <a href="#con-labelcontainsdot">LabelContainsDot</a>
    | <a href="#con-leadingcombiningmark">LeadingCombiningMark</a>
    | <a href="#con-disallowedcodepoint">DisallowedCodePoint</a>
    | <a href="#con-disallowedasciistd3">DisallowedAsciiStd3</a>
    | <a href="#con-punycodeinvalid">PunycodeInvalid</a>
    | <a href="#con-punycodeemptyorascii">PunycodeEmptyOrAscii</a>
    | <a href="#con-punycodeencodeerror">PunycodeEncodeError</a>
    | <a href="#con-bidifirstchar">BidiFirstChar</a>
    | <a href="#con-bidirtlchar">BidiRtlChar</a>
    | <a href="#con-bidirtlend">BidiRtlEnd</a>
    | <a href="#con-bidimixeddigits">BidiMixedDigits</a>
    | <a href="#con-bidiltrchar">BidiLtrChar</a>
    | <a href="#con-bidiltrend">BidiLtrEnd</a>
    | <a href="#con-contextjinvalidzwnj">ContextJInvalidZwnj</a>
    | <a href="#con-contextjinvalidzwj">ContextJInvalidZwj</a>
    | <a href="#con-contextoinvalid">ContextOInvalid</a>
    | <a href="#con-unassignedcodepoint">UnassignedCodePoint</a>
    | <a href="#con-roundtripmismatch">RoundTripMismatch</a>
  type <a href="#type-error">error</a> = {
    <a href="#fld-error.code">code</a> : error_code,
    <a href="#fld-error.labelindex">labelIndex</a> : int,
    <a href="#fld-error.codepoint">codePoint</a> : int option,
    <a href="#fld-error.message">message</a> : string
  }
  exception <a href="#exn-invaliddomain">InvalidDomain</a> of error list
  datatype <a href="#type-label_kind">label_kind</a> =
      <a href="#con-asciildh">AsciiLdh</a>
    | <a href="#con-alabel">ALabel</a>
    | <a href="#con-ulabel">ULabel</a>
    | <a href="#con-nonldhascii">NonLdhAscii</a>
    | <a href="#con-invalidlabel">InvalidLabel</a>
  val <a href="#val-default">default</a> : config
  val <a href="#val-uts46">uts46</a> : config
  val <a href="#val-uts46relaxed">uts46Relaxed</a> : config
  val <a href="#val-uts46transitional">uts46Transitional</a> : config
  val <a href="#val-idna2008lookup">idna2008Lookup</a> : config
  val <a href="#val-idna2008register">idna2008Register</a> : config
  val <a href="#val-dns">dns</a> : config
  val <a href="#val-withstandard">withStandard</a> : standard -&gt; config -&gt; config
  val <a href="#val-withusestd3asciirules">withUseStd3AsciiRules</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcheckhyphens">withCheckHyphens</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcheckbidi">withCheckBidi</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcheckjoiners">withCheckJoiners</a> : bool -&gt; config -&gt; config
  val <a href="#val-withcheckcontexto">withCheckContextO</a> : bool -&gt; config -&gt; config
  val <a href="#val-withverifydnslength">withVerifyDnsLength</a> : bool -&gt; config -&gt; config
  val <a href="#val-withtransitional">withTransitional</a> : bool -&gt; config -&gt; config
  val <a href="#val-withignoreinvalidpunycode">withIgnoreInvalidPunycode</a> : bool -&gt; config -&gt; config
  val <a href="#val-withallowtrailingdot">withAllowTrailingDot</a> : bool -&gt; config -&gt; config
  val <a href="#val-withmaxinputbytes">withMaxInputBytes</a> : int -&gt; config -&gt; config
  val <a href="#val-toasciiresult">toAsciiResult</a> : config -&gt; string -&gt; {<a href="#fld-toasciiresult.ascii">ascii</a> : string, <a href="#fld-toasciiresult.errors">errors</a> : error list}
  val <a href="#val-tounicoderesult">toUnicodeResult</a> : config -&gt; string -&gt; {<a href="#fld-tounicoderesult.unicode">unicode</a> : string, <a href="#fld-tounicoderesult.errors">errors</a> : error list}
  val <a href="#val-toascii">toAscii</a> : string -&gt; string
  val <a href="#val-toasciiwith">toAsciiWith</a> : config -&gt; string -&gt; string
  val <a href="#val-toasciiopt">toAsciiOpt</a> : string -&gt; string option
  val <a href="#val-toasciioptwith">toAsciiOptWith</a> : config -&gt; string -&gt; string option
  val <a href="#val-tounicode">toUnicode</a> : string -&gt; string
  val <a href="#val-tounicodewith">toUnicodeWith</a> : config -&gt; string -&gt; string
  val <a href="#val-tounicodelossy">toUnicodeLossy</a> : string -&gt; string
  val <a href="#val-tounicodelossywith">toUnicodeLossyWith</a> : config -&gt; string -&gt; string
  val <a href="#val-preprocessforidna2008">preprocessForIdna2008</a> : string -&gt; {<a href="#fld-preprocessforidna2008.unicode">unicode</a> : string, <a href="#fld-preprocessforidna2008.errors">errors</a> : error list}
  val <a href="#val-isvalid">isValid</a> : string -&gt; bool
  val <a href="#val-isvalidwith">isValidWith</a> : config -&gt; string -&gt; bool
  val <a href="#val-domaintoascii">domainToAscii</a> : {<a href="#fld-domaintoascii.bestrict">beStrict</a> : bool} -&gt; string -&gt; string option
  val <a href="#val-domaintounicode">domainToUnicode</a> : string -&gt; string
  val <a href="#val-equaldomain">equalDomain</a> : string * string -&gt; bool
  val <a href="#val-comparedomain">compareDomain</a> : string * string -&gt; order
  val <a href="#val-splitlabels">splitLabels</a> : string -&gt; string list
  val <a href="#val-classifylabel">classifyLabel</a> : string -&gt; label_kind
  val <a href="#val-isalabel">isALabel</a> : string -&gt; bool
  val <a href="#val-isulabel">isULabel</a> : string -&gt; bool
  val <a href="#val-checkbididomain">checkBidiDomain</a> : int list list -&gt; error list
  val <a href="#val-checkcontextj">checkContextJ</a> : int list -&gt; error list
  val <a href="#val-checkcontexto">checkContextO</a> : int list -&gt; error list
  val <a href="#val-errorcodetag">errorCodeTag</a> : error_code -&gt; string
  val <a href="#val-formaterror">formatError</a> : error -&gt; string
end
</pre>

### <a name="val-version"></a>`version`

```sml
val version : string
```

The Unicode / UTS \#46 version followed (`"18.0.0"`).

**Example** `Idna.version = "18.0.0"`

### <a name="type-standard"></a>`standard`

```sml
datatype standard =
    Uts46
  | Idna2008
  | Idna2008WithUts46Mapping
```

Which IDNA validation profile [`config`](#type-config) applies.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-uts46"></a>`Uts46` |  | UTS \#46 compatibility processing (C1/C2) |
| <a name="con-idna2008"></a>`Idna2008` |  | Strict RFC 5890-5894 without UTS \#46 mapping |
| <a name="con-idna2008withuts46mapping"></a>`Idna2008WithUts46Mapping` |  | UTS \#46 Clause C3 preprocessing + RFC 5890-5894 |

### <a name="type-config"></a>`config`

```sml
type config
```

Opaque processing configuration.

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    InvalidUtf8
  | InputTooLong
  | EmptyDomain
  | DomainTooLong
  | EmptyLabel
  | LabelTooLong
  | NotNfc
  | HyphenIn3And4
  | LeadingHyphen
  | TrailingHyphen
  | AcePrefixDisallowed
  | LabelContainsDot
  | LeadingCombiningMark
  | DisallowedCodePoint
  | DisallowedAsciiStd3
  | PunycodeInvalid
  | PunycodeEmptyOrAscii
  | PunycodeEncodeError
  | BidiFirstChar
  | BidiRtlChar
  | BidiRtlEnd
  | BidiMixedDigits
  | BidiLtrChar
  | BidiLtrEnd
  | ContextJInvalidZwnj
  | ContextJInvalidZwj
  | ContextOInvalid
  | UnassignedCodePoint
  | RoundTripMismatch
```

Exact error codes corresponding 1-to-1 to UTS \#46 IdnaTestV2.txt status
codes and RFC 5891-5893 rules.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-invalidutf8"></a>`InvalidUtf8` |  | ill-formed UTF-8 byte sequence |
| <a name="con-inputtoolong"></a>`InputTooLong` |  | input exceeded configured maxInputBytes cap |
| <a name="con-emptydomain"></a>`EmptyDomain` |  | A4\_1: empty domain name |
| <a name="con-domaintoolong"></a>`DomainTooLong` |  | A4\_1: ASCII domain \> 253 octets excluding root dot |
| <a name="con-emptylabel"></a>`EmptyLabel` |  | A4\_2 / X4\_2: empty label |
| <a name="con-labeltoolong"></a>`LabelTooLong` |  | A4\_2: ASCII label \> 63 octets |
| <a name="con-notnfc"></a>`NotNfc` |  | V1: label not in Unicode Normalization Form C |
| <a name="con-hyphenin3and4"></a>`HyphenIn3And4` |  | V2: '-' at both 3rd and 4th positions |
| <a name="con-leadinghyphen"></a>`LeadingHyphen` |  | V3: label begins with '-' |
| <a name="con-trailinghyphen"></a>`TrailingHyphen` |  | V3: label ends with '-' |
| <a name="con-aceprefixdisallowed"></a>`AcePrefixDisallowed` |  | V4: label begins with "xn--" when CheckHyphens=false |
| <a name="con-labelcontainsdot"></a>`LabelContainsDot` |  | V5: decoded label contains U+002E '.' |
| <a name="con-leadingcombiningmark"></a>`LeadingCombiningMark` |  | V6: label begins with General\_Category=Mark |
| <a name="con-disallowedcodepoint"></a>`DisallowedCodePoint` |  | V7: code point disallowed by UTS \#46 or IDNA2008 |
| <a name="con-disallowedasciistd3"></a>`DisallowedAsciiStd3` |  | U1: ASCII outside \[a-z0-9-\] under UseSTD3ASCIIRules |
| <a name="con-punycodeinvalid"></a>`PunycodeInvalid` |  | P4: invalid Punycode or non-ASCII in xn-- label |
| <a name="con-punycodeemptyorascii"></a>`PunycodeEmptyOrAscii` |  | P4: decoded xn-- label is empty or all-ASCII |
| <a name="con-punycodeencodeerror"></a>`PunycodeEncodeError` |  | A3: Punycode encoding failure |
| <a name="con-bidifirstchar"></a>`BidiFirstChar` |  | B1: RFC 5893 rule 1 |
| <a name="con-bidirtlchar"></a>`BidiRtlChar` |  | B2: RFC 5893 rule 2 |
| <a name="con-bidirtlend"></a>`BidiRtlEnd` |  | B3: RFC 5893 rule 3 |
| <a name="con-bidimixeddigits"></a>`BidiMixedDigits` |  | B4: RFC 5893 rule 4 |
| <a name="con-bidiltrchar"></a>`BidiLtrChar` |  | B5: RFC 5893 rule 5 |
| <a name="con-bidiltrend"></a>`BidiLtrEnd` |  | B6: RFC 5893 rule 6 |
| <a name="con-contextjinvalidzwnj"></a>`ContextJInvalidZwnj` |  | C1: RFC 5892 Appendix A.1 |
| <a name="con-contextjinvalidzwj"></a>`ContextJInvalidZwj` |  | C2: RFC 5892 Appendix A.2 |
| <a name="con-contextoinvalid"></a>`ContextOInvalid` |  | RFC 5892 Appendix A.3-A.9 |
| <a name="con-unassignedcodepoint"></a>`UnassignedCodePoint` |  | RFC 5891/5892 UNASSIGNED code point |
| <a name="con-roundtripmismatch"></a>`RoundTripMismatch` |  | RFC 5891 section 5.5 A-label/U-label mismatch |

### <a name="type-error"></a>`error`

```sml
type error = {
  code : error_code,
  labelIndex : int,
  codePoint : int option,
  message : string
}
```

Structured diagnostic recorded during IDNA processing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error.code"></a>`code` | `error_code` |  |
| <a name="fld-error.labelindex"></a>`labelIndex` | `int` | 0-based label index, or \~1 for whole-domain error |
| <a name="fld-error.codepoint"></a>`codePoint` | `int option` | offending Unicode scalar value, if applicable |
| <a name="fld-error.message"></a>`message` | `string` |  |

### <a name="exn-invaliddomain"></a>`InvalidDomain`

```sml
exception InvalidDomain of error list
```

Raised by raising convenience functions ([`toAscii`](#val-toascii), [`toUnicode`](#val-tounicode), etc.).

### <a name="type-label_kind"></a>`label_kind`

```sml
datatype label_kind =
    AsciiLdh
  | ALabel
  | ULabel
  | NonLdhAscii
  | InvalidLabel
```

RFC 5890 section 2.3.2.1 classification of a single domain label.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-asciildh"></a>`AsciiLdh` |  | valid non-ACE NR-LDH ASCII label |
| <a name="con-alabel"></a>`ALabel` |  | valid RFC 5890 A-label ("xn--..." round-tripping a U-label) |
| <a name="con-ulabel"></a>`ULabel` |  | valid non-ASCII RFC 5890 U-label |
| <a name="con-nonldhascii"></a>`NonLdhAscii` |  | ASCII label containing non-LDH chars such as '\_' |
| <a name="con-invalidlabel"></a>`InvalidLabel` |  | fails label validity or fake A-label |

## Configuration presets and builders

### <a name="val-default"></a>`default`

```sml
val default : config
```

Strict UTS \#46 Nontransitional Processing (Clause C2): all checks enabled,
`transitional = false`, `ignoreInvalidPunycode = false`.

### <a name="val-uts46"></a>`uts46`

```sml
val uts46 : config
```

Alias for [`default`](#val-default).

### <a name="val-uts46relaxed"></a>`uts46Relaxed`

```sml
val uts46Relaxed : config
```

Relaxed UTS \#46 Nontransitional: `useStd3AsciiRules = false`,
`checkHyphens = false`, `verifyDnsLength = false` (admits `_service`
labels and trailing root dots).

### <a name="val-uts46transitional"></a>`uts46Transitional`

```sml
val uts46Transitional : config
```

Deprecated UTS \#46 Transitional Processing (Clause C1), retained for
IdnaTestV2.txt conformance and legacy interop.

### <a name="val-idna2008lookup"></a>`idna2008Lookup`

```sml
val idna2008Lookup : config
```

Strict RFC 5891 section 5 IDNA2008 lookup profile (rejects NV8/symbols
and UNASSIGNED; enforces CONTEXTJ, Bidi, and A-label round-trip).

### <a name="val-idna2008register"></a>`idna2008Register`

```sml
val idna2008Register : config
```

Strict RFC 5891 section 4 IDNA2008 registration profile (adds mandatory
CONTEXTO Appendix A.3-A.9 validation).

### <a name="val-dns"></a>`dns`

```sml
val dns : config
```

DNS FQDN resolver profile: UTS \#46 Nontransitional with
`allowTrailingDot = true`, `useStd3AsciiRules = false`, and strict
non-root 1..63 / 1..253 length limits.

### <a name="val-withstandard"></a>`withStandard`

```sml
val withStandard : standard -> config -> config
```

`withStandard s cfg` selects [`Uts46`](#con-uts46), [`Idna2008`](#con-idna2008), or [`Idna2008WithUts46Mapping`](#con-idna2008withuts46mapping).

### <a name="val-withusestd3asciirules"></a>`withUseStd3AsciiRules`

```sml
val withUseStd3AsciiRules : bool -> config -> config
```

`withUseStd3AsciiRules b cfg` sets UTS \#46 `UseSTD3ASCIIRules`.

### <a name="val-withcheckhyphens"></a>`withCheckHyphens`

```sml
val withCheckHyphens : bool -> config -> config
```

`withCheckHyphens b cfg` sets UTS \#46 `CheckHyphens`.

### <a name="val-withcheckbidi"></a>`withCheckBidi`

```sml
val withCheckBidi : bool -> config -> config
```

`withCheckBidi b cfg` sets UTS \#46 `CheckBidi` (RFC 5893).

### <a name="val-withcheckjoiners"></a>`withCheckJoiners`

```sml
val withCheckJoiners : bool -> config -> config
```

`withCheckJoiners b cfg` sets UTS \#46 `CheckJoiners` (RFC 5892 CONTEXTJ).

### <a name="val-withcheckcontexto"></a>`withCheckContextO`

```sml
val withCheckContextO : bool -> config -> config
```

`withCheckContextO b cfg` enables or disables RFC 5892 Appendix A.3-A.9
CONTEXTO validation.

### <a name="val-withverifydnslength"></a>`withVerifyDnsLength`

```sml
val withVerifyDnsLength : bool -> config -> config
```

`withVerifyDnsLength b cfg` sets UTS \#46 `VerifyDnsLength`.

### <a name="val-withtransitional"></a>`withTransitional`

```sml
val withTransitional : bool -> config -> config
```

`withTransitional b cfg` sets deprecated UTS \#46 `Transitional_Processing`.

### <a name="val-withignoreinvalidpunycode"></a>`withIgnoreInvalidPunycode`

```sml
val withIgnoreInvalidPunycode : bool -> config -> config
```

`withIgnoreInvalidPunycode b cfg` sets UTS \#46 `IgnoreInvalidPunycode`.

### <a name="val-withallowtrailingdot"></a>`withAllowTrailingDot`

```sml
val withAllowTrailingDot : bool -> config -> config
```

`withAllowTrailingDot b cfg` permits a single trailing DNS root dot `.`
even when `verifyDnsLength` is enabled.

### <a name="val-withmaxinputbytes"></a>`withMaxInputBytes`

```sml
val withMaxInputBytes : int -> config -> config
```

`withMaxInputBytes n cfg` bounds input byte length (default `4096`) to
prevent expansion DoS; `n <= 0` disables the cap.

## Core UTS \#46 and IDNA2008 processing

### <a name="val-toasciiresult"></a>`toAsciiResult`

```sml
val toAsciiResult : config -> string -> {ascii : string, errors : error list}
```

`toAsciiResult cfg domain` executes UTS \#46 section 4.2 or IDNA2008
ToASCII, returning the best-effort ASCII string and all recorded errors.

**Example** `let val r = Idna.toAsciiResult Idna.default "B\195\188cher.de" in #ascii r = "xn--bcher-kva.de" andalso null (#errors r) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-toasciiresult.ascii"></a>`ascii` | `string` |  |
| <a name="fld-toasciiresult.errors"></a>`errors` | `error list` |  |

### <a name="val-tounicoderesult"></a>`toUnicodeResult`

```sml
val toUnicodeResult : config -> string -> {unicode : string, errors : error list}
```

`toUnicodeResult cfg domain` executes UTS \#46 section 4.3 or IDNA2008
ToUnicode, always returning the Unicode string and all recorded errors.

**Example** `let val r = Idna.toUnicodeResult Idna.default "xn--bcher-kva.de" in #unicode r = "b\195\188cher.de" andalso null (#errors r) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tounicoderesult.unicode"></a>`unicode` | `string` |  |
| <a name="fld-tounicoderesult.errors"></a>`errors` | `error list` |  |

### <a name="val-toascii"></a>`toAscii`

```sml
val toAscii : string -> string
```

`toAscii domain` converts `domain` to canonical DNS ASCII under [`default`](#val-default).

**Raises** [`InvalidDomain`](#exn-invaliddomain) if any validity error is recorded.

**Example** `Idna.toAscii "Fa\195\159.de" = "xn--fa-hia.de"`

### <a name="val-toasciiwith"></a>`toAsciiWith`

```sml
val toAsciiWith : config -> string -> string
```

`toAsciiWith cfg domain` converts `domain` to DNS ASCII under `cfg`.

**Raises** [`InvalidDomain`](#exn-invaliddomain) if any validity error is recorded.

### <a name="val-toasciiopt"></a>`toAsciiOpt`

```sml
val toAsciiOpt : string -> string option
```

`toAsciiOpt domain` is `SOME (toAscii domain)` or `NONE` on error.

**Example** `Idna.toAsciiOpt "B\195\188cher.de" = SOME "xn--bcher-kva.de"`

### <a name="val-toasciioptwith"></a>`toAsciiOptWith`

```sml
val toAsciiOptWith : config -> string -> string option
```

`toAsciiOptWith cfg domain` is `SOME (toAsciiWith cfg domain)` or `NONE`.

### <a name="val-tounicode"></a>`toUnicode`

```sml
val toUnicode : string -> string
```

`toUnicode domain` converts `domain` to normalized Unicode under [`default`](#val-default).

**Raises** [`InvalidDomain`](#exn-invaliddomain) if any validity error is recorded.

**Law** `Idna.toAscii (Idna.toUnicode (Idna.toAscii s)) = Idna.toAscii s` when `Idna.isValid s` (for every `s : string`)

**Example** `Idna.toUnicode "xn--fa-hia.de" = "fa\195\159.de"`

### <a name="val-tounicodewith"></a>`toUnicodeWith`

```sml
val toUnicodeWith : config -> string -> string
```

`toUnicodeWith cfg domain` converts `domain` to Unicode under `cfg`.

**Raises** [`InvalidDomain`](#exn-invaliddomain) if any validity error is recorded.

### <a name="val-tounicodelossy"></a>`toUnicodeLossy`

```sml
val toUnicodeLossy : string -> string
```

`toUnicodeLossy domain` converts `domain` to Unicode under [`default`](#val-default)
without raising, returning `#unicode (toUnicodeResult default domain)`.

### <a name="val-tounicodelossywith"></a>`toUnicodeLossyWith`

```sml
val toUnicodeLossyWith : config -> string -> string
```

`toUnicodeLossyWith cfg domain` returns `#unicode (toUnicodeResult cfg domain)`.

### <a name="val-preprocessforidna2008"></a>`preprocessForIdna2008`

```sml
val preprocessForIdna2008 : string -> {unicode : string, errors : error list}
```

`preprocessForIdna2008 domain` implements UTS \#46 Conformance Clause C3
(section 4.4 preprocessing for IDNA2008).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-preprocessforidna2008.unicode"></a>`unicode` | `string` |  |
| <a name="fld-preprocessforidna2008.errors"></a>`errors` | `error list` |  |

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : string -> bool
```

`isValid domain` is `true` iff `toAsciiResult default domain` has no errors.

**Example** `Idna.isValid "b\195\188cher.de" andalso not (Idna.isValid "-bad.de")`

### <a name="val-isvalidwith"></a>`isValidWith`

```sml
val isValidWith : config -> string -> bool
```

`isValidWith cfg domain` is `true` iff `toAsciiResult cfg domain` has no errors.

## WHATWG URL Standard section 3.3

### <a name="val-domaintoascii"></a>`domainToAscii`

```sml
val domainToAscii : {beStrict : bool} -> string -> string option
```

`domainToAscii {beStrict} domain` implements WHATWG URL Standard section
3\.3 "domain to ASCII", returning `NONE` on failure.

**Example** `Idna.domainToAscii {beStrict = false} "B\195\188cher.example" = SOME "xn--bcher-kva.example"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-domaintoascii.bestrict"></a>`beStrict` | `bool` |  |

### <a name="val-domaintounicode"></a>`domainToUnicode`

```sml
val domainToUnicode : string -> string
```

`domainToUnicode domain` implements WHATWG URL Standard section 3.3
"domain to Unicode".

**Example** `Idna.domainToUnicode "xn--bcher-kva.example" = "b\195\188cher.example"`

## Comparison and label-level operations

### <a name="val-equaldomain"></a>`equalDomain`

```sml
val equalDomain : string * string -> bool
```

`equalDomain (a, b)` is `true` iff both `a` and `b` are valid under
[`default`](#val-default) and map to identical canonical ASCII domains.

**Example** `Idna.equalDomain ("B\195\188cher.de", "xn--bcher-kva.DE")`

### <a name="val-comparedomain"></a>`compareDomain`

```sml
val compareDomain : string * string -> order
```

`compareDomain (a, b)` compares canonical ASCII domains lexicographically.

**Raises** [`InvalidDomain`](#exn-invaliddomain) if either domain is invalid under [`default`](#val-default).

### <a name="val-splitlabels"></a>`splitLabels`

```sml
val splitLabels : string -> string list
```

`splitLabels domain` splits `domain` on UTS \#46 label separators
(`.`), after mapping `U+3002`, `U+FF0E`, and `U+FF61` to `.`.

### <a name="val-classifylabel"></a>`classifyLabel`

```sml
val classifyLabel : string -> label_kind
```

`classifyLabel label` classifies a single label under RFC 5890 section
2\.3.2.1.

**Example** `Idna.classifyLabel "xn--bcher-kva" = Idna.ALabel andalso Idna.classifyLabel "example" = Idna.AsciiLdh`

### <a name="val-isalabel"></a>`isALabel`

```sml
val isALabel : string -> bool
```

`isALabel label` is `true` iff `classifyLabel label = ALabel`.

### <a name="val-isulabel"></a>`isULabel`

```sml
val isULabel : string -> bool
```

`isULabel label` is `true` iff `classifyLabel label = ULabel`.

### <a name="val-checkbididomain"></a>`checkBidiDomain`

```sml
val checkBidiDomain : int list list -> error list
```

`checkBidiDomain labels` checks RFC 5893 section 2 across the decoded
scalar labels of a domain, returning any `B1`\-`B6` errors.

### <a name="val-checkcontextj"></a>`checkContextJ`

```sml
val checkContextJ : int list -> error list
```

`checkContextJ label` checks RFC 5892 Appendix A.1-A.2 on scalar `label`.

### <a name="val-checkcontexto"></a>`checkContextO`

```sml
val checkContextO : int list -> error list
```

`checkContextO label` checks RFC 5892 Appendix A.3-A.9 on scalar `label`.

## Error formatting

### <a name="val-errorcodetag"></a>`errorCodeTag`

```sml
val errorCodeTag : error_code -> string
```

`errorCodeTag code` returns the official UTS \#46 IdnaTestV2.txt status
code tag ("P4", "V1".."V7", "U1", "A3", "A4\_1", "A4\_2", "B1".."B6",
"C1", "C2", etc.).

**Example** `Idna.errorCodeTag Idna.BidiMixedDigits = "B4"`

### <a name="val-formaterror"></a>`formatError`

```sml
val formatError : error -> string
```

`formatError e` formats `e` as a concise human-readable diagnostic line.

---

<sub>Generated by runedoc from lib/idna/idna\_sig.sml; do not edit.</sub>
