# signature ASN1_CONFIG

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_CONFIG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_config\_sig.sml](../../../../lib/asn1/asn1_config_sig.sml) |

## Synopsis

```sml
signature ASN1_CONFIG
structure Asn1Config :> ASN1_CONFIG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Config`](../str/Asn1Config.md) |  | [lib/asn1/asn1\_config.sml](../../../../lib/asn1/asn1_config.sml) |

Forward-compatible configuration, ITU-T transfer-syntax presets, strictness
policies, DoS resource bounds, and emission options for `lib/asn1`.

## Interface

<pre>
signature ASN1_CONFIG =
sig
  datatype <a href="#type-encoding_rule">encoding_rule</a> =
      <a href="#con-der">Der</a>
    | <a href="#con-ber">Ber</a>
    | <a href="#con-cer">Cer</a>
    | <a href="#con-oer">Oer</a>
    | <a href="#con-coer">Coer</a>
    | <a href="#con-uper">Uper</a>
    | <a href="#con-cuper">Cuper</a>
    | <a href="#con-aper">Aper</a>
    | <a href="#con-caper">Caper</a>
    | <a href="#con-xer">Xer</a>
    | <a href="#con-cxer">Cxer</a>
    | <a href="#con-jer">Jer</a>
  datatype <a href="#type-trailing_policy">trailing_policy</a> =
      <a href="#con-rejecttrailing">RejectTrailing</a>
    | <a href="#con-allowtrailing">AllowTrailing</a>
  datatype <a href="#type-pem_mode">pem_mode</a> =
      <a href="#con-pemstrict">PemStrict</a>
    | <a href="#con-pemlenient">PemLenient</a>
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxdepth">maxDepth</a> : int option,
    <a href="#fld-limits.maxlengthbytes">maxLengthBytes</a> : int option,
    <a href="#fld-limits.maxchildren">maxChildren</a> : int option,
    <a href="#fld-limits.maxoidarcs">maxOidArcs</a> : int option,
    <a href="#fld-limits.maxfragments">maxFragments</a> : int option,
    <a href="#fld-limits.maxpemblocks">maxPemBlocks</a> : int option,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : int option,
    <a href="#fld-limits.maxschemaexpansion">maxSchemaExpansion</a> : int option
  }
  type <a href="#type-emit_config">emit_config</a> = {
    <a href="#fld-emit_config.indent">indent</a> : int,
    <a href="#fld-emit_config.width">width</a> : int,
    <a href="#fld-emit_config.pemlinewidth">pemLineWidth</a> : int,
    <a href="#fld-emit_config.hexuppercase">hexUppercase</a> : bool,
    <a href="#fld-emit_config.resolveoidnames">resolveOidNames</a> : bool,
    <a href="#fld-emit_config.lineending">lineEnding</a> : string
  }
  type <a href="#type-config">config</a>
  val <a href="#val-der">der</a> : config
  val <a href="#val-default">default</a> : config
  val <a href="#val-ber">ber</a> : config
  val <a href="#val-cer">cer</a> : config
  val <a href="#val-forrule">forRule</a> : encoding_rule -&gt; config
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-unlimited">unlimited</a> : limits
  val <a href="#val-defaultemit">defaultEmit</a> : emit_config
  val <a href="#val-withrule">withRule</a> : encoding_rule -&gt; config -&gt; config
  val <a href="#val-withtrailing">withTrailing</a> : trailing_policy -&gt; config -&gt; config
  val <a href="#val-withpemmode">withPemMode</a> : pem_mode -&gt; config -&gt; config
  val <a href="#val-withstrictstrings">withStrictStrings</a> : bool -&gt; config -&gt; config
  val <a href="#val-withutctimepivot">withUtcTimePivot</a> : int -&gt; config -&gt; config
  val <a href="#val-withlimits">withLimits</a> : limits -&gt; config -&gt; config
  val <a href="#val-withsourcename">withSourceName</a> : string option -&gt; config -&gt; config
  val <a href="#val-ruleof">ruleOf</a> : config -&gt; encoding_rule
  val <a href="#val-trailingof">trailingOf</a> : config -&gt; trailing_policy
  val <a href="#val-pemmodeof">pemModeOf</a> : config -&gt; pem_mode
  val <a href="#val-strictstringsof">strictStringsOf</a> : config -&gt; bool
  val <a href="#val-utctimepivotof">utcTimePivotOf</a> : config -&gt; int
  val <a href="#val-limitsof">limitsOf</a> : config -&gt; limits
  val <a href="#val-sourcenameof">sourceNameOf</a> : config -&gt; string option
end
</pre>

### <a name="type-encoding_rule"></a>`encoding_rule`

```sml
datatype encoding_rule =
    Der
  | Ber
  | Cer
  | Oer
  | Coer
  | Uper
  | Cuper
  | Aper
  | Caper
  | Xer
  | Cxer
  | Jer
```

ITU-T ASN.1 transfer syntax (encoding rule).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-der"></a>`Der` |  | ITU-T X.690 Distinguished Encoding Rules (default, canonical). |
| <a name="con-ber"></a>`Ber` |  | ITU-T X.690 Basic Encoding Rules (general TLV). |
| <a name="con-cer"></a>`Cer` |  | ITU-T X.690 Canonical Encoding Rules (indefinite + 1000-byte chunks). |
| <a name="con-oer"></a>`Oer` |  | ITU-T X.696 Basic Octet Encoding Rules. |
| <a name="con-coer"></a>`Coer` |  | ITU-T X.696 Canonical Octet Encoding Rules. |
| <a name="con-uper"></a>`Uper` |  | ITU-T X.691 Basic Unaligned Packed Encoding Rules. |
| <a name="con-cuper"></a>`Cuper` |  | ITU-T X.691 Canonical Unaligned Packed Encoding Rules. |
| <a name="con-aper"></a>`Aper` |  | ITU-T X.691 Basic Aligned Packed Encoding Rules. |
| <a name="con-caper"></a>`Caper` |  | ITU-T X.691 Canonical Aligned Packed Encoding Rules. |
| <a name="con-xer"></a>`Xer` |  | ITU-T X.693 Basic XML Encoding Rules. |
| <a name="con-cxer"></a>`Cxer` |  | ITU-T X.693 Canonical XML Encoding Rules. |
| <a name="con-jer"></a>`Jer` |  | ITU-T X.697 JSON Encoding Rules. |

### <a name="type-trailing_policy"></a>`trailing_policy`

```sml
datatype trailing_policy =
    RejectTrailing
  | AllowTrailing
```

Policy when trailing bytes follow a complete top-level ASN.1 value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rejecttrailing"></a>`RejectTrailing` |  | Strict default: raise `Asn1Error` (`Content`). |
| <a name="con-allowtrailing"></a>`AllowTrailing` |  | Stop cleanly at end of first complete value. |

### <a name="type-pem_mode"></a>`pem_mode`

```sml
datatype pem_mode =
    PemStrict
  | PemLenient
```

Policy for RFC 7468 PEM whitespace, headers, and line length.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pemstrict"></a>`PemStrict` |  | Strict RFC 7468: exact 64-char Base64 lines, no Proc-Type headers. |
| <a name="con-pemlenient"></a>`PemLenient` |  | Accepts legacy OpenSSL PEM headers, varied wrapping, and surrounding text. |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxDepth : int option,
  maxLengthBytes : int option,
  maxChildren : int option,
  maxOidArcs : int option,
  maxFragments : int option,
  maxPemBlocks : int option,
  maxInputBytes : int option,
  maxSchemaExpansion : int option
}
```

Configurable DoS and memory-safety resource bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxdepth"></a>`maxDepth` | `int option` |  |
| <a name="fld-limits.maxlengthbytes"></a>`maxLengthBytes` | `int option` |  |
| <a name="fld-limits.maxchildren"></a>`maxChildren` | `int option` |  |
| <a name="fld-limits.maxoidarcs"></a>`maxOidArcs` | `int option` |  |
| <a name="fld-limits.maxfragments"></a>`maxFragments` | `int option` |  |
| <a name="fld-limits.maxpemblocks"></a>`maxPemBlocks` | `int option` |  |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `int option` |  |
| <a name="fld-limits.maxschemaexpansion"></a>`maxSchemaExpansion` | `int option` |  |

### <a name="type-emit_config"></a>`emit_config`

```sml
type emit_config = {
  indent : int,
  width : int,
  pemLineWidth : int,
  hexUppercase : bool,
  resolveOidNames : bool,
  lineEnding : string
}
```

Formatting options for Value Notation, `.asn` schema, PEM, XER, and JER emission.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-emit_config.indent"></a>`indent` | `int` |  |
| <a name="fld-emit_config.width"></a>`width` | `int` |  |
| <a name="fld-emit_config.pemlinewidth"></a>`pemLineWidth` | `int` |  |
| <a name="fld-emit_config.hexuppercase"></a>`hexUppercase` | `bool` |  |
| <a name="fld-emit_config.resolveoidnames"></a>`resolveOidNames` | `bool` |  |
| <a name="fld-emit_config.lineending"></a>`lineEnding` | `string` |  |

### <a name="type-config"></a>`config`

```sml
type config
```

Abstract ASN.1 parser, codec, and validator configuration.

### <a name="val-der"></a>`der`

```sml
val der : config
```

Strict ITU-T X.690 DER preset with safe resource bounds (default).

### <a name="val-default"></a>`default`

```sml
val default : config
```

Default configuration (alias for [`der`](#val-der)).

### <a name="val-ber"></a>`ber`

```sml
val ber : config
```

General ITU-T X.690 BER preset (allows indefinite lengths and constructed strings).

### <a name="val-cer"></a>`cer`

```sml
val cer : config
```

ITU-T X.690 CER preset (enforces indefinite constructed and 1000-byte chunking).

### <a name="val-forrule"></a>`forRule`

```sml
val forRule : encoding_rule -> config
```

`forRule r` constructs a preset configuration targeting transfer syntax `r`.

**Example** `Asn1Config.ruleOf (Asn1Config.forRule Asn1Config.Uper) = Asn1Config.Uper`

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Safe default resource bounds preventing deep-nesting, length-claim, and flood DoS.

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : limits
```

Unbounded limits for trusted large streaming inputs ([`Asn1Stream`](../str/Asn1Stream.md)).

### <a name="val-defaultemit"></a>`defaultEmit`

```sml
val defaultEmit : emit_config
```

Default formatting options (2-space indent, width 80, 64-char PEM lines, LF).

### <a name="val-withrule"></a>`withRule`

```sml
val withRule : encoding_rule -> config -> config
```

`withRule r cfg` selects transfer syntax `r`.

### <a name="val-withtrailing"></a>`withTrailing`

```sml
val withTrailing : trailing_policy -> config -> config
```

`withTrailing p cfg` sets the trailing-bytes policy.

### <a name="val-withpemmode"></a>`withPemMode`

```sml
val withPemMode : pem_mode -> config -> config
```

`withPemMode m cfg` selects strict RFC 7468 or lenient PEM parsing.

### <a name="val-withstrictstrings"></a>`withStrictStrings`

```sml
val withStrictStrings : bool -> config -> config
```

`withStrictStrings b cfg` controls strict restricted character-set validation.

### <a name="val-withutctimepivot"></a>`withUtcTimePivot`

```sml
val withUtcTimePivot : int -> config -> config
```

`withUtcTimePivot year cfg` sets the 2-digit `UTCTime` pivot year (default `1950`,
mapping `50..99` \-\> `1950..1999` and `00..49` \-\> `2000..2049` per RFC 5280).

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : limits -> config -> config
```

`withLimits lim cfg` installs resource bounds `lim`.

### <a name="val-withsourcename"></a>`withSourceName`

```sml
val withSourceName : string option -> config -> config
```

`withSourceName name cfg` attaches an optional source filename or label for diagnostics.

### <a name="val-ruleof"></a>`ruleOf`

```sml
val ruleOf : config -> encoding_rule
```

`ruleOf cfg` returns the active transfer syntax of `cfg`.

### <a name="val-trailingof"></a>`trailingOf`

```sml
val trailingOf : config -> trailing_policy
```

`trailingOf cfg` returns the trailing-bytes policy of `cfg`.

### <a name="val-pemmodeof"></a>`pemModeOf`

```sml
val pemModeOf : config -> pem_mode
```

`pemModeOf cfg` returns the PEM strictness mode of `cfg`.

### <a name="val-strictstringsof"></a>`strictStringsOf`

```sml
val strictStringsOf : config -> bool
```

`strictStringsOf cfg` returns whether restricted character-string sets are strictly validated.

### <a name="val-utctimepivotof"></a>`utcTimePivotOf`

```sml
val utcTimePivotOf : config -> int
```

`utcTimePivotOf cfg` returns the 2-digit `UTCTime` pivot year.

### <a name="val-limitsof"></a>`limitsOf`

```sml
val limitsOf : config -> limits
```

`limitsOf cfg` returns the DoS resource bounds of `cfg`.

### <a name="val-sourcenameof"></a>`sourceNameOf`

```sml
val sourceNameOf : config -> string option
```

`sourceNameOf cfg` returns the optional source name attached to `cfg`.

---

<sub>Generated by runedoc from lib/asn1/asn1\_config\_sig.sml; do not edit.</sub>
