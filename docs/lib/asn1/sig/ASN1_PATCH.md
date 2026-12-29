# signature ASN1_PATCH

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_PATCH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_patch\_sig.sml](../../../../lib/asn1/asn1_patch_sig.sml) |

## Synopsis

```sml
signature ASN1_PATCH
structure Asn1Patch :> ASN1_PATCH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Patch`](../str/Asn1Patch.md) |  | [lib/asn1/asn1\_patch.sml](../../../../lib/asn1/asn1_patch.sml) |

Structural ASN.1 diff and atomic patch engine for TLV, value, and CST trees.

Supports [`Add`](#con-add), [`Remove`](#con-remove), [`Replace`](#con-replace), [`Move`](#con-move), [`Copy`](#con-copy), and [`Test`](#con-test) over
[`Asn1.tlv`](../sig/ASN1.md#type-tlv), [`Asn1.value`](../sig/ASN1.md#type-value), and lossless [`Asn1Doc.doc`](../sig/ASN1_DOC.md#type-doc) trees.

## Interface

<pre>
signature ASN1_PATCH =
sig
  datatype <a href="#type-operation">operation</a> =
      <a href="#con-add">Add</a> of {<a href="#fld-add.path">path</a> : Asn1Path.path, <a href="#fld-add.tlv">tlv</a> : Asn1.tlv}
    | <a href="#con-remove">Remove</a> of {<a href="#fld-remove.path">path</a> : Asn1Path.path}
    | <a href="#con-replace">Replace</a> of {<a href="#fld-replace.path">path</a> : Asn1Path.path, <a href="#fld-replace.tlv">tlv</a> : Asn1.tlv}
    | <a href="#con-move">Move</a> of {<a href="#fld-move.from">from</a> : Asn1Path.path, <a href="#fld-move.path">path</a> : Asn1Path.path}
    | <a href="#con-copy">Copy</a> of {<a href="#fld-copy.from">from</a> : Asn1Path.path, <a href="#fld-copy.path">path</a> : Asn1Path.path}
    | <a href="#con-test">Test</a> of {<a href="#fld-test.path">path</a> : Asn1Path.path, <a href="#fld-test.tlv">tlv</a> : Asn1.tlv}
  type <a href="#type-patch">patch</a> = operation list
  val <a href="#val-apply">apply</a> : patch * Asn1.tlv -&gt; Asn1.tlv
  val <a href="#val-diff">diff</a> : Asn1.tlv * Asn1.tlv -&gt; patch
  val <a href="#val-applydoc">applyDoc</a> : patch * Asn1Doc.doc -&gt; Asn1Doc.doc
  val <a href="#val-diffdoc">diffDoc</a> : Asn1Doc.doc * Asn1Doc.doc -&gt; patch
  val <a href="#val-applyvalue">applyValue</a> : Asn1Config.config -&gt; patch * Asn1.value -&gt; Asn1.value
  val <a href="#val-diffvalue">diffValue</a> : Asn1Config.config -&gt; Asn1.value * Asn1.value -&gt; patch
end
</pre>

### <a name="type-operation"></a>`operation`

```sml
datatype operation =
    Add of {path : Asn1Path.path, tlv : Asn1.tlv}
  | Remove of {path : Asn1Path.path}
  | Replace of {path : Asn1Path.path, tlv : Asn1.tlv}
  | Move of {from : Asn1Path.path, path : Asn1Path.path}
  | Copy of {from : Asn1Path.path, path : Asn1Path.path}
  | Test of {path : Asn1Path.path, tlv : Asn1.tlv}
```

A single structural ASN.1 patch operation targeting a concrete [`Asn1Path.path`](../sig/ASN1_PATH.md#type-path).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-add"></a>`Add` | `{path : Asn1Path.path, tlv : Asn1.tlv}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.path"></a>`path` | `Asn1Path.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-add.tlv"></a>`tlv` | `Asn1.tlv` |  |
| <a name="con-remove"></a>`Remove` | `{path : Asn1Path.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-remove.path"></a>`path` | `Asn1Path.path` |  |
| <a name="con-replace"></a>`Replace` | `{path : Asn1Path.path, tlv : Asn1.tlv}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.path"></a>`path` | `Asn1Path.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-replace.tlv"></a>`tlv` | `Asn1.tlv` |  |
| <a name="con-move"></a>`Move` | `{from : Asn1Path.path, path : Asn1Path.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.from"></a>`from` | `Asn1Path.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-move.path"></a>`path` | `Asn1Path.path` |  |
| <a name="con-copy"></a>`Copy` | `{from : Asn1Path.path, path : Asn1Path.path}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.from"></a>`from` | `Asn1Path.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-copy.path"></a>`path` | `Asn1Path.path` |  |
| <a name="con-test"></a>`Test` | `{path : Asn1Path.path, tlv : Asn1.tlv}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.path"></a>`path` | `Asn1Path.path` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-test.tlv"></a>`tlv` | `Asn1.tlv` |  |

### <a name="type-patch"></a>`patch`

```sml
type patch = operation list
```

An ordered sequence of patch operations applied atomically.

### <a name="val-apply"></a>`apply`

```sml
val apply : patch * Asn1.tlv -> Asn1.tlv
```

`apply (p, t)` applies patch `p` to raw TLV tree `t`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Path`) if any target/source path or [`Test`](#con-test) assertion fails.

**Example** `let val a = Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1Build.int 1]) val b = Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1Build.int 2]) val p = Asn1Patch.diff (a, b) in Asn1.equalTlv (Asn1Patch.apply (p, a), b) end`

### <a name="val-diff"></a>`diff`

```sml
val diff : Asn1.tlv * Asn1.tlv -> patch
```

`diff (beforeTlv, afterTlv)` computes a minimal structural TLV patch transforming `beforeTlv` into `afterTlv`.

### <a name="val-applydoc"></a>`applyDoc`

```sml
val applyDoc : patch * Asn1Doc.doc -> Asn1Doc.doc
```

`applyDoc (p, d)` applies patch `p` losslessly to `d`, preserving untouched spans.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Path`) on invalid target path or failed [`Test`](#con-test) assertion.

### <a name="val-diffdoc"></a>`diffDoc`

```sml
val diffDoc : Asn1Doc.doc * Asn1Doc.doc -> patch
```

`diffDoc (beforeDoc, afterDoc)` computes a structural patch transforming `beforeDoc` into `afterDoc`.

### <a name="val-applyvalue"></a>`applyValue`

```sml
val applyValue : Asn1Config.config -> patch * Asn1.value -> Asn1.value
```

`applyValue cfg (p, v)` applies patch `p` to [`Asn1.value`](../sig/ASN1.md#type-value) `v` under `cfg`.

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) on path failure or invalid TLV decoding.

### <a name="val-diffvalue"></a>`diffValue`

```sml
val diffValue : Asn1Config.config -> Asn1.value * Asn1.value -> patch
```

`diffValue cfg (beforeVal, afterVal)` computes a structural patch between values under `cfg`.

---

<sub>Generated by runedoc from lib/asn1/asn1\_patch\_sig.sml; do not edit.</sub>
