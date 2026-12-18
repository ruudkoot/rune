# signature OOXML_VALIDATE

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_VALIDATE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_validate\_sig.sml](../../../../lib/ooxml/ooxml_validate_sig.sml) |

## Synopsis

```sml
signature OOXML_VALIDATE
structure OoxmlValidate :> OOXML_VALIDATE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlValidate`](../str/OoxmlValidate.md) | Three-tier OOXML validator over Opc, semantic Office rules, and lib/xsd (docs/plans/lib/ooxml.md, M10). | [lib/ooxml/ooxml\_validate.sml](../../../../lib/ooxml/ooxml_validate.sml) |

Three-tier OOXML validator:
(1) OPC/MCE/security audit (XXE, external links, macros, signatures),
(2) Office semantic constraint checker (matching Microsoft OpenXmlValidator),
(3) Full ISO/IEC 29500-1/2/4 XSD schema validation via `lib/xsd`.

## Interface

<pre>
signature OOXML_VALIDATE =
sig
  datatype <a href="#type-tier">tier</a> = <a href="#con-tieropc">TierOpc</a> | <a href="#con-tiersemantic">TierSemantic</a> | <a href="#con-tierxsd">TierXsd</a> | <a href="#con-tiersecurity">TierSecurity</a>
  datatype <a href="#type-severity">severity</a> = <a href="#con-error">Error</a> | <a href="#con-warning">Warning</a> | <a href="#con-info">Info</a>
  type <a href="#type-finding">finding</a> = {
    <a href="#fld-finding.tier">tier</a> : tier,
    <a href="#fld-finding.severity">severity</a> : severity,
    <a href="#fld-finding.part">part</a> : OpcUri.part_name option,
    <a href="#fld-finding.path">path</a> : string option,
    <a href="#fld-finding.code">code</a> : string,
    <a href="#fld-finding.message">message</a> : string
  }
  type <a href="#type-report">report</a> = {
    <a href="#fld-report.valid">valid</a> : bool,
    <a href="#fld-report.findings">findings</a> : finding list
  }
  type <a href="#type-security_audit">security_audit</a> = {
    <a href="#fld-security_audit.externalrelationships">externalRelationships</a> : (OpcUri.part_name option * Opc.relationship) list,
    <a href="#fld-security_audit.hasmacros">hasMacros</a> : bool,
    <a href="#fld-security_audit.macrostreams">macroStreams</a> : string list,
    <a href="#fld-security_audit.hasactivex">hasActiveX</a> : bool,
    <a href="#fld-security_audit.hasexternaldataconnections">hasExternalDataConnections</a> : bool,
    <a href="#fld-security_audit.signatures">signatures</a> : OpcSig.verify_report list
  }
  type <a href="#type-schema_set">schema_set</a>
  val <a href="#val-loadschemadir">loadSchemaDir</a> : string -&gt; schema_set
  val <a href="#val-validate">validate</a> : Opc.package -&gt; report
  val <a href="#val-validatewithschemas">validateWithSchemas</a> : schema_set -&gt; Opc.package -&gt; report
  val <a href="#val-auditsecurity">auditSecurity</a> : Opc.package -&gt; security_audit
end
</pre>

### <a name="type-tier"></a>`tier`

```sml
datatype tier = TierOpc | TierSemantic | TierXsd | TierSecurity
```

Which validation tier reported a finding.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tieropc"></a>`TierOpc` |  |  |
| <a name="con-tiersemantic"></a>`TierSemantic` |  |  |
| <a name="con-tierxsd"></a>`TierXsd` |  |  |
| <a name="con-tiersecurity"></a>`TierSecurity` |  |  |

### <a name="type-severity"></a>`severity`

```sml
datatype severity = Error | Warning | Info
```

Finding severity level.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-error"></a>`Error` |  |  |
| <a name="con-warning"></a>`Warning` |  |  |
| <a name="con-info"></a>`Info` |  |  |

### <a name="type-finding"></a>`finding`

```sml
type finding = {
  tier : tier,
  severity : severity,
  part : OpcUri.part_name option,
  path : string option,
  code : string,
  message : string
}
```

One structured validation finding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-finding.tier"></a>`tier` | `tier` |  |
| <a name="fld-finding.severity"></a>`severity` | `severity` |  |
| <a name="fld-finding.part"></a>`part` | `OpcUri.part_name option` |  |
| <a name="fld-finding.path"></a>`path` | `string option` |  |
| <a name="fld-finding.code"></a>`code` | `string` |  |
| <a name="fld-finding.message"></a>`message` | `string` |  |

### <a name="type-report"></a>`report`

```sml
type report = {
  valid : bool,
  findings : finding list
}
```

Aggregated validation report (`valid = true` iff zero [`Error`](#con-error) findings).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-report.valid"></a>`valid` | `bool` |  |
| <a name="fld-report.findings"></a>`findings` | `finding list` |  |

### <a name="type-security_audit"></a>`security_audit`

```sml
type security_audit = {
  externalRelationships : (OpcUri.part_name option * Opc.relationship) list,
  hasMacros : bool,
  macroStreams : string list,
  hasActiveX : bool,
  hasExternalDataConnections : bool,
  signatures : OpcSig.verify_report list
}
```

Security audit summary for untrusted OOXML packages.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-security_audit.externalrelationships"></a>`externalRelationships` | `(OpcUri.part_name option * Opc.relationship) list` |  |
| <a name="fld-security_audit.hasmacros"></a>`hasMacros` | `bool` |  |
| <a name="fld-security_audit.macrostreams"></a>`macroStreams` | `string list` |  |
| <a name="fld-security_audit.hasactivex"></a>`hasActiveX` | `bool` |  |
| <a name="fld-security_audit.hasexternaldataconnections"></a>`hasExternalDataConnections` | `bool` |  |
| <a name="fld-security_audit.signatures"></a>`signatures` | `OpcSig.verify_report list` |  |

### <a name="type-schema_set"></a>`schema_set`

```sml
type schema_set
```

Compiled ISO/IEC 29500 XSD schema bundle loaded via `lib/xsd`.

### <a name="val-loadschemadir"></a>`loadSchemaDir`

```sml
val loadSchemaDir : string -> schema_set
```

`loadSchemaDir dir` loads and compiles official ECMA-376 / ISO/IEC 29500 `.xsd`
files from `dir` using `lib/xsd` (`Xsd.withXsdVersion1_0 true`).

### <a name="val-validate"></a>`validate`

```sml
val validate : Opc.package -> report
```

`validate pkg` runs Tier 1 (OPC) + Tier 2 (Office semantic rules) validation.

### <a name="val-validatewithschemas"></a>`validateWithSchemas`

```sml
val validateWithSchemas : schema_set -> Opc.package -> report
```

`validateWithSchemas schemas pkg` runs all three tiers including MCE-preprocessed
ISO/IEC 29500 XSD validation via `lib/xsd`.

### <a name="val-auditsecurity"></a>`auditSecurity`

```sml
val auditSecurity : Opc.package -> security_audit
```

`auditSecurity pkg` inspects external links, VBA macro streams (via [`OpcCfb`](../../opc/str/OpcCfb.md)),
ActiveX controls, external data connections, and XMLDSig signatures.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_validate\_sig.sml; do not edit.</sub>
