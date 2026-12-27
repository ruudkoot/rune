# signature ASN1_PATH

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_PATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_path\_sig.sml](../../../../lib/asn1/asn1_path_sig.sml) |

## Synopsis

```sml
signature ASN1_PATH
structure Asn1Path :> ASN1_PATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Path`](../str/Asn1Path.md) |  | [lib/asn1/asn1\_path.sml](../../../../lib/asn1/asn1_path.sml) |

Structural path expressions for addressing and updating ASN.1 trees.

Addresses both untyped TLV trees (`[0]/[3]/@ctx(1)`) and schema-resolved
ASN.1 trees (`/tbsCertificate/validity/notAfter`).

## Interface

<pre>
signature ASN1_PATH =
sig
  datatype <a href="#type-segment">segment</a> =
      <a href="#con-index">Index</a> of int
    | <a href="#con-field">Field</a> of string
    | <a href="#con-bytag">ByTag</a> of Asn1Tag.tag
    | <a href="#con-pemindex">PemIndex</a> of int
    | <a href="#con-wildcard">Wildcard</a>
    | <a href="#con-recursive">Recursive</a>
  type <a href="#type-path">path</a>
  val <a href="#val-root">root</a> : path
  val <a href="#val-fromsegments">fromSegments</a> : segment list -&gt; path
  val <a href="#val-segments">segments</a> : path -&gt; segment list
  val <a href="#val-index">index</a> : path * int -&gt; path
  val <a href="#val-field">field</a> : path * string -&gt; path
  val <a href="#val-bytag">byTag</a> : path * Asn1Tag.tag -&gt; path
  val <a href="#val-isconcrete">isConcrete</a> : path -&gt; bool
  val <a href="#val-parse">parse</a> : string -&gt; path
  val <a href="#val-tostring">toString</a> : path -&gt; string
  val <a href="#val-gettlv">getTlv</a> : path * Asn1.tlv -&gt; Asn1.tlv option
  val <a href="#val-getalltlv">getAllTlv</a> : path * Asn1.tlv -&gt; Asn1.tlv list
  val <a href="#val-existstlv">existsTlv</a> : path * Asn1.tlv -&gt; bool
  val <a href="#val-gettyped">getTyped</a> : path * Asn1Codec.typed_value -&gt; Asn1Codec.typed_value option
  val <a href="#val-getalltyped">getAllTyped</a> : path * Asn1Codec.typed_value -&gt; Asn1Codec.typed_value list
  val <a href="#val-existstyped">existsTyped</a> : path * Asn1Codec.typed_value -&gt; bool
  val <a href="#val-gettlvwithtarget">getTlvWithTarget</a> : path * Asn1Codec.target * Asn1.tlv -&gt; Asn1.tlv option
  val <a href="#val-getalltlvwithtarget">getAllTlvWithTarget</a> : path * Asn1Codec.target * Asn1.tlv -&gt; Asn1.tlv list
  val <a href="#val-existstlvwithtarget">existsTlvWithTarget</a> : path * Asn1Codec.target * Asn1.tlv -&gt; bool
  val <a href="#val-equal">equal</a> : path * path -&gt; bool
end
</pre>

### <a name="type-segment"></a>`segment`

```sml
datatype segment =
    Index of int
  | Field of string
  | ByTag of Asn1Tag.tag
  | PemIndex of int
  | Wildcard
  | Recursive
```

A single navigation step in an ASN.1 path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-index"></a>`Index` | `int` | 0-based (or negative from-end) child TLV/sequence index. |
| <a name="con-field"></a>`Field` | `string` | Schema-resolved component or CHOICE alternative name. |
| <a name="con-bytag"></a>`ByTag` | `Asn1Tag.tag` | First child matching `(tagClass, number)`. |
| <a name="con-pemindex"></a>`PemIndex` | `int` | 0-based PEM block index inside a multi-block PEM bundle. |
| <a name="con-wildcard"></a>`Wildcard` |  | `*`: all children at this level. |
| <a name="con-recursive"></a>`Recursive` |  | `..`: recursive descent over descendant nodes. |

### <a name="type-path"></a>`path`

```sml
type path
```

A compiled ASN.1 structural path.

### <a name="val-root"></a>`root`

```sml
val root : path
```

Empty root path.

### <a name="val-fromsegments"></a>`fromSegments`

```sml
val fromSegments : segment list -> path
```

`fromSegments segs` builds a [`path`](#type-path) from explicit segments.

### <a name="val-segments"></a>`segments`

```sml
val segments : path -> segment list
```

`segments p` returns the segment list of `p`.

### <a name="val-index"></a>`index`

```sml
val index : path * int -> path
```

`index (p, i)` appends `Index i` to `p`.

### <a name="val-field"></a>`field`

```sml
val field : path * string -> path
```

`field (p, name)` appends `Field name` to `p`.

### <a name="val-bytag"></a>`byTag`

```sml
val byTag : path * Asn1Tag.tag -> path
```

`byTag (p, tag)` appends `ByTag tag` to `p`.

### <a name="val-isconcrete"></a>`isConcrete`

```sml
val isConcrete : path -> bool
```

`isConcrete p` is `true` iff `p` contains no [`Wildcard`](#con-wildcard) or [`Recursive`](#con-recursive) steps.

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> path
```

`parse s` parses path syntax (`""`, `"[0]/[1]"`, `"/tbsCertificate/serialNumber"`,
`"@ctx(3)/[0]"`, `"#pem[1]/[0]/[2]"`).

**Raises** [`Asn1Pos.Asn1Error`](../sig/ASN1_POS.md#exn-asn1error) (`Path`) on invalid syntax.

**Example** `Asn1Path.toString (Asn1Path.parse "[0]/[2]") = "[0]/[2]"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : path -> string
```

`toString p` renders `p` in canonical path syntax.

### <a name="val-gettlv"></a>`getTlv`

```sml
val getTlv : path * Asn1.tlv -> Asn1.tlv option
```

`getTlv (p, t)` resolves concrete path `p` against raw TLV tree `t`.

### <a name="val-getalltlv"></a>`getAllTlv`

```sml
val getAllTlv : path * Asn1.tlv -> Asn1.tlv list
```

`getAllTlv (p, t)` evaluates general path `p` against `t` in document order.

### <a name="val-existstlv"></a>`existsTlv`

```sml
val existsTlv : path * Asn1.tlv -> bool
```

`existsTlv (p, t)` is `true` iff `getAllTlv (p, t)` matches at least one node.

### <a name="val-gettyped"></a>`getTyped`

```sml
val getTyped : path * Asn1Codec.typed_value -> Asn1Codec.typed_value option
```

`getTyped (p, v)` resolves concrete path `p` (including [`Field`](#con-field), [`Index`](#con-index), [`Wildcard`](#con-wildcard)\-free steps) against schema-resolved `v`.

### <a name="val-getalltyped"></a>`getAllTyped`

```sml
val getAllTyped : path * Asn1Codec.typed_value -> Asn1Codec.typed_value list
```

`getAllTyped (p, v)` evaluates general path `p` (including [`Field`](#con-field), [`Wildcard`](#con-wildcard), [`Recursive`](#con-recursive)) against `v` in document order.

### <a name="val-existstyped"></a>`existsTyped`

```sml
val existsTyped : path * Asn1Codec.typed_value -> bool
```

`existsTyped (p, v)` is `true` iff `getAllTyped (p, v)` matches at least one value.

### <a name="val-gettlvwithtarget"></a>`getTlvWithTarget`

```sml
val getTlvWithTarget : path * Asn1Codec.target * Asn1.tlv -> Asn1.tlv option
```

`getTlvWithTarget (p, target, t)` resolves concrete path `p` (including [`Field`](#con-field)) over raw `t` guided by `target`.

### <a name="val-getalltlvwithtarget"></a>`getAllTlvWithTarget`

```sml
val getAllTlvWithTarget : path * Asn1Codec.target * Asn1.tlv -> Asn1.tlv list
```

`getAllTlvWithTarget (p, target, t)` evaluates general path `p` (including [`Field`](#con-field), [`Wildcard`](#con-wildcard), [`Recursive`](#con-recursive)) over `t` guided by `target`.

### <a name="val-existstlvwithtarget"></a>`existsTlvWithTarget`

```sml
val existsTlvWithTarget : path * Asn1Codec.target * Asn1.tlv -> bool
```

`existsTlvWithTarget (p, target, t)` is `true` iff `getAllTlvWithTarget (p, target, t)` matches at least one node.

### <a name="val-equal"></a>`equal`

```sml
val equal : path * path -> bool
```

`equal (a, b)` tests structural path equality.

---

<sub>Generated by runedoc from lib/asn1/asn1\_path\_sig.sml; do not edit.</sub>
