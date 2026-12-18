# signature ODF_VALIDATE

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_VALIDATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_validate\_sig.sml](../../../../lib/odf/odf_validate_sig.sml) |

## Synopsis

```sml
signature ODF_VALIDATE
structure OdfValidate :> ODF_VALIDATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfValidate`](../str/OdfValidate.md) | Three-tier ODF validator (Package + Semantic/Security + direct pure-SML lib/relaxng RELAX NG schema validation) (docs/plans/lib/odf.md, M10 &amp; D6). | [lib/odf/odf\_validate.sml](../../../../lib/odf/odf_validate.sml) |

Three-tier OASIS ODF validator:
\- Tier 1: Package (`mimetype` offset 30, `META-INF/manifest.xml`, encryption, XMLDSig/XAdES)
\- Tier 2: Semantic &amp; security audit (external `xlink:href` links, StarBasic/Python macros, event listeners)
\- Tier 3: Direct pure-SML OASIS ODF RELAX NG schema validation via `lib/relaxng` ([`RelaxNg.schema`](../../relaxng/sig/RELAX_NG.md#type-schema))

## Interface

<pre>
signature ODF_VALIDATE =
sig
  datatype <a href="#type-severity">severity</a> = <a href="#con-error">Error</a> | <a href="#con-warning">Warning</a> | <a href="#con-info">Info</a>
  type <a href="#type-diagnostic">diagnostic</a> = {
    <a href="#fld-diagnostic.severity">severity</a> : severity,
    <a href="#fld-diagnostic.code">code</a> : string,
    <a href="#fld-diagnostic.entry">entry</a> : string option,
    <a href="#fld-diagnostic.message">message</a> : string
  }
  type <a href="#type-report">report</a> = {
    <a href="#fld-report.valid">valid</a> : bool,
    <a href="#fld-report.diagnostics">diagnostics</a> : diagnostic list
  }
  type <a href="#type-security_audit">security_audit</a> = {
    <a href="#fld-security_audit.isencrypted">isEncrypted</a> : bool,
    <a href="#fld-security_audit.hasmacros">hasMacros</a> : bool,
    <a href="#fld-security_audit.macroentries">macroEntries</a> : string list,
    <a href="#fld-security_audit.externallinks">externalLinks</a> : string list,
    <a href="#fld-security_audit.signatures">signatures</a> : XmlDsig.verify_result list
  }
  val <a href="#val-validate">validate</a> : OdfPackage.package -&gt; report
  val <a href="#val-validatewithrelaxng">validateWithRelaxNg</a> : {
    <a href="#fld-validatewithrelaxng.contentschema">contentSchema</a> : RelaxNg.schema option,
    <a href="#fld-validatewithrelaxng.manifestschema">manifestSchema</a> : RelaxNg.schema option
  } -&gt; OdfPackage.package -&gt; report
  val <a href="#val-auditsecurity">auditSecurity</a> : OdfPackage.package -&gt; security_audit
end
</pre>

### <a name="type-severity"></a>`severity`

```sml
datatype severity = Error | Warning | Info
```

Diagnostic severity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-error"></a>`Error` |  |  |
| <a name="con-warning"></a>`Warning` |  |  |
| <a name="con-info"></a>`Info` |  |  |

### <a name="type-diagnostic"></a>`diagnostic`

```sml
type diagnostic = {
  severity : severity,
  code : string,
  entry : string option,
  message : string
}
```

One validation diagnostic.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diagnostic.severity"></a>`severity` | `severity` |  |
| <a name="fld-diagnostic.code"></a>`code` | `string` |  |
| <a name="fld-diagnostic.entry"></a>`entry` | `string option` |  |
| <a name="fld-diagnostic.message"></a>`message` | `string` |  |

### <a name="type-report"></a>`report`

```sml
type report = {
  valid : bool,
  diagnostics : diagnostic list
}
```

Full validation report.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-report.valid"></a>`valid` | `bool` |  |
| <a name="fld-report.diagnostics"></a>`diagnostics` | `diagnostic list` |  |

### <a name="type-security_audit"></a>`security_audit`

```sml
type security_audit = {
  isEncrypted : bool,
  hasMacros : bool,
  macroEntries : string list,
  externalLinks : string list,
  signatures : XmlDsig.verify_result list
}
```

Security audit summary of an ODF package.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-security_audit.isencrypted"></a>`isEncrypted` | `bool` |  |
| <a name="fld-security_audit.hasmacros"></a>`hasMacros` | `bool` |  |
| <a name="fld-security_audit.macroentries"></a>`macroEntries` | `string list` |  |
| <a name="fld-security_audit.externallinks"></a>`externalLinks` | `string list` |  |
| <a name="fld-security_audit.signatures"></a>`signatures` | `XmlDsig.verify_result list` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : OdfPackage.package -> report
```

`validate pkg` runs Tier 1 (package/manifest/signatures) and Tier 2 (semantic) validation on `pkg`.

### <a name="val-validatewithrelaxng"></a>`validateWithRelaxNg`

```sml
val validateWithRelaxNg : {
  contentSchema : RelaxNg.schema option,
  manifestSchema : RelaxNg.schema option
} -> OdfPackage.package -> report
```

`validateWithRelaxNg {contentSchema, manifestSchema} pkg` runs Tiers 1 &amp; 2
plus Tier 3 direct pure-SML RELAX NG schema validation via `lib/relaxng`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validatewithrelaxng.contentschema"></a>`contentSchema` | `RelaxNg.schema option` |  |
| <a name="fld-validatewithrelaxng.manifestschema"></a>`manifestSchema` | `RelaxNg.schema option` |  |

### <a name="val-auditsecurity"></a>`auditSecurity`

```sml
val auditSecurity : OdfPackage.package -> security_audit
```

`auditSecurity pkg` inspects encryption, embedded `Basic/`/`Scripts/` macros, external `xlink:href` links, and XMLDSig/XAdES signatures.

---

<sub>Generated by runedoc from lib/odf/odf\_validate\_sig.sml; do not edit.</sub>
