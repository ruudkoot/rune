# signature IDNA_SECURITY

[Internationalized domain names](../README.md) &rsaquo; XML and Web &rsaquo; **IDNA_SECURITY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/idna/idna\_security\_sig.sml](../../../../lib/idna/idna_security_sig.sml) |

## Synopsis

```sml
signature IDNA_SECURITY
structure IdnaSecurity :> IDNA_SECURITY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IdnaSecurity`](../str/IdnaSecurity.md) |  | [lib/idna/idna\_security.sml](../../../../lib/idna/idna_security.sml) |

IDN spoofing and homograph protection combining UTS \#46 / IDNA2008 with
UTS \#39 Unicode Security Mechanisms ([`UnicodeSecurity`](../../unicode/str/UnicodeSecurity.md), Unicode 18.0.0).

Neither IDNA2008 nor UTS \#46 prevents confusable lookalike domains such as
Cyrillic "p\<U+0430\>ypal.com". [`IdnaSecurity`](../str/IdnaSecurity.md) implements the UTS \#39 / UTR \#36
label-by-label display fallback policy (showing a label as Unicode only
when it satisfies restriction-level, identifier-status, mixed-number, and
IDNA2008 rules, otherwise falling back to its `"xn--"` A-label) together
with domain-level confusable skeletons.

## Interface

<pre>
signature IDNA_SECURITY =
sig
  type <a href="#type-display_policy">display_policy</a> = {
    <a href="#fld-display_policy.maxrestriction">maxRestriction</a> : UnicodeSecurity.restriction,
    <a href="#fld-display_policy.rejectrestrictedchars">rejectRestrictedChars</a> : bool,
    <a href="#fld-display_policy.rejectnv8symbols">rejectNv8Symbols</a> : bool,
    <a href="#fld-display_policy.rejectmixednumbers">rejectMixedNumbers</a> : bool,
    <a href="#fld-display_policy.requireidna2008">requireIdna2008</a> : bool
  }
  type <a href="#type-label_assessment">label_assessment</a> = {
    <a href="#fld-label_assessment.labelindex">labelIndex</a> : int,
    <a href="#fld-label_assessment.ascii">ascii</a> : string,
    <a href="#fld-label_assessment.unicode">unicode</a> : string,
    <a href="#fld-label_assessment.restriction">restriction</a> : UnicodeSecurity.restriction,
    <a href="#fld-label_assessment.resolvedscripts">resolvedScripts</a> : string list option,
    <a href="#fld-label_assessment.hasrestrictedchars">hasRestrictedChars</a> : bool,
    <a href="#fld-label_assessment.hasnv8chars">hasNv8Chars</a> : bool,
    <a href="#fld-label_assessment.hasmixednumbers">hasMixedNumbers</a> : bool,
    <a href="#fld-label_assessment.idna2008valid">idna2008Valid</a> : bool,
    <a href="#fld-label_assessment.safeforunicodedisplay">safeForUnicodeDisplay</a> : bool
  }
  type <a href="#type-assessment">assessment</a> = {
    <a href="#fld-assessment.isvalid">isValid</a> : bool,
    <a href="#fld-assessment.isbididomain">isBidiDomain</a> : bool,
    <a href="#fld-assessment.worstrestriction">worstRestriction</a> : UnicodeSecurity.restriction,
    <a href="#fld-assessment.labels">labels</a> : label_assessment list
  }
  val <a href="#val-defaultpolicy">defaultPolicy</a> : display_policy
  val <a href="#val-strictpolicy">strictPolicy</a> : display_policy
  val <a href="#val-safedisplay">safeDisplay</a> : display_policy -&gt; string -&gt; string
  val <a href="#val-safedisplaydefault">safeDisplayDefault</a> : string -&gt; string
  val <a href="#val-assess">assess</a> : display_policy -&gt; string -&gt; assessment
  val <a href="#val-domainskeleton">domainSkeleton</a> : string -&gt; string
  val <a href="#val-isconfusabledomain">isConfusableDomain</a> : string * string -&gt; bool
end
</pre>

### <a name="type-display_policy"></a>`display_policy`

```sml
type display_policy = {
  maxRestriction : UnicodeSecurity.restriction,
  rejectRestrictedChars : bool,
  rejectNv8Symbols : bool,
  rejectMixedNumbers : bool,
  requireIdna2008 : bool
}
```

Policy controlling when [`safeDisplay`](#val-safedisplay) renders a label in Unicode versus
falling back to its Punycode A-label.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-display_policy.maxrestriction"></a>`maxRestriction` | `UnicodeSecurity.restriction` |  |
| <a name="fld-display_policy.rejectrestrictedchars"></a>`rejectRestrictedChars` | `bool` |  |
| <a name="fld-display_policy.rejectnv8symbols"></a>`rejectNv8Symbols` | `bool` |  |
| <a name="fld-display_policy.rejectmixednumbers"></a>`rejectMixedNumbers` | `bool` |  |
| <a name="fld-display_policy.requireidna2008"></a>`requireIdna2008` | `bool` |  |

### <a name="type-label_assessment"></a>`label_assessment`

```sml
type label_assessment = {
  labelIndex : int,
  ascii : string,
  unicode : string,
  restriction : UnicodeSecurity.restriction,
  resolvedScripts : string list option,
  hasRestrictedChars : bool,
  hasNv8Chars : bool,
  hasMixedNumbers : bool,
  idna2008Valid : bool,
  safeForUnicodeDisplay : bool
}
```

Per-label security report produced by [`assess`](#val-assess).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-label_assessment.labelindex"></a>`labelIndex` | `int` |  |
| <a name="fld-label_assessment.ascii"></a>`ascii` | `string` |  |
| <a name="fld-label_assessment.unicode"></a>`unicode` | `string` |  |
| <a name="fld-label_assessment.restriction"></a>`restriction` | `UnicodeSecurity.restriction` |  |
| <a name="fld-label_assessment.resolvedscripts"></a>`resolvedScripts` | `string list option` |  |
| <a name="fld-label_assessment.hasrestrictedchars"></a>`hasRestrictedChars` | `bool` |  |
| <a name="fld-label_assessment.hasnv8chars"></a>`hasNv8Chars` | `bool` |  |
| <a name="fld-label_assessment.hasmixednumbers"></a>`hasMixedNumbers` | `bool` |  |
| <a name="fld-label_assessment.idna2008valid"></a>`idna2008Valid` | `bool` |  |
| <a name="fld-label_assessment.safeforunicodedisplay"></a>`safeForUnicodeDisplay` | `bool` |  |

### <a name="type-assessment"></a>`assessment`

```sml
type assessment = {
  isValid : bool,
  isBidiDomain : bool,
  worstRestriction : UnicodeSecurity.restriction,
  labels : label_assessment list
}
```

Whole-domain security assessment produced by [`assess`](#val-assess).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-assessment.isvalid"></a>`isValid` | `bool` |  |
| <a name="fld-assessment.isbididomain"></a>`isBidiDomain` | `bool` |  |
| <a name="fld-assessment.worstrestriction"></a>`worstRestriction` | `UnicodeSecurity.restriction` |  |
| <a name="fld-assessment.labels"></a>`labels` | `label_assessment list` |  |

### <a name="val-defaultpolicy"></a>`defaultPolicy`

```sml
val defaultPolicy : display_policy
```

Default browser-style display policy: `ModeratelyRestrictive` with
restricted chars, NV8 symbols, mixed numbers, and non-IDNA2008 rejected.

### <a name="val-strictpolicy"></a>`strictPolicy`

```sml
val strictPolicy : display_policy
```

Stricter policy allowing only `HighlyRestrictive` (Latin + CJK/Kore/Hanb)
or `SingleScript` / `ASCIIOnly` labels.

### <a name="val-safedisplay"></a>`safeDisplay`

```sml
val safeDisplay : display_policy -> string -> string
```

`safeDisplay policy domain` renders each safe label in Unicode and falls
back to Punycode A-labels for any label failing `policy` or validation.

**Example** `IdnaSecurity.safeDisplay IdnaSecurity.defaultPolicy "xn--bcher-kva.de" = "b\195\188cher.de"`

**Example** `IdnaSecurity.safeDisplay IdnaSecurity.defaultPolicy "p\208\176ypal.com" = "xn--pypal-4ve.com"`

### <a name="val-safedisplaydefault"></a>`safeDisplayDefault`

```sml
val safeDisplayDefault : string -> string
```

`safeDisplayDefault domain` is `safeDisplay defaultPolicy domain`.

### <a name="val-assess"></a>`assess`

```sml
val assess : display_policy -> string -> assessment
```

`assess policy domain` evaluates every label of `domain` under `policy`
and returns a structured security report.

### <a name="val-domainskeleton"></a>`domainSkeleton`

```sml
val domainSkeleton : string -> string
```

`domainSkeleton domain` computes the label-wise UTS \#39 confusable
skeleton of `domain` after UTS \#46 `ToUnicode`.

**Example** `IdnaSecurity.domainSkeleton "p\208\176yp\208\176l.com" = IdnaSecurity.domainSkeleton "paypal.com"`

### <a name="val-isconfusabledomain"></a>`isConfusableDomain`

```sml
val isConfusableDomain : string * string -> bool
```

`isConfusableDomain (a, b)` is `true` iff `a` and `b` have the same
label-wise UTS \#39 confusable skeleton (catching both raw UTF-8 and
Punycode A-label lookalikes).

**Example** `IdnaSecurity.isConfusableDomain ("paypal.com", "xn--pypal-4ve.com")`

---

<sub>Generated by runedoc from lib/idna/idna\_security\_sig.sml; do not edit.</sub>
