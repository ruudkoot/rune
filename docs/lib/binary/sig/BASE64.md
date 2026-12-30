# signature BASE64

[Binary](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **BASE64**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/binary/base64\_sig.sml](../../../../lib/binary/base64_sig.sml) |

## Synopsis

```sml
signature BASE64
structure Base64 :> BASE64
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Base64`](../str/Base64.md) | Base64: RFC 4648 Base64 and Base64url encoding and decoding with precomputed 256-entry decode tables and configurable strictness. | [lib/binary/base64.sml](../../../../lib/binary/base64.sml) |

RFC 4648 Base64 and Base64url encoding and decoding with configurable strictness.

## Interface

<pre>
signature BASE64 =
sig
  datatype <a href="#type-alphabet">alphabet</a> = <a href="#con-standard">Standard</a> | <a href="#con-urlsafe">UrlSafe</a>
  type <a href="#type-decode_opts">decode_opts</a> = {
    <a href="#fld-decode_opts.alphabet">alphabet</a> : alphabet,
    <a href="#fld-decode_opts.acceptbothalphabets">acceptBothAlphabets</a> : bool,
    <a href="#fld-decode_opts.ignorewhitespace">ignoreWhitespace</a> : bool,
    <a href="#fld-decode_opts.requirepadding">requirePadding</a> : bool,
    <a href="#fld-decode_opts.strictpadbits">strictPadBits</a> : bool
  }
  val <a href="#val-standardstrict">standardStrict</a> : decode_opts
  val <a href="#val-standardlenient">standardLenient</a> : decode_opts
  val <a href="#val-urlsafe">urlSafe</a> : decode_opts
  val <a href="#val-encode">encode</a> : Word8Vector.vector -&gt; string
  val <a href="#val-encodewith">encodeWith</a> : {<a href="#fld-encodewith.alphabet">alphabet</a> : alphabet, <a href="#fld-encodewith.pad">pad</a> : bool} -&gt; Word8Vector.vector -&gt; string
  val <a href="#val-decode">decode</a> : string -&gt; Word8Vector.vector option
  val <a href="#val-decodewith">decodeWith</a> : decode_opts -&gt; string -&gt; Word8Vector.vector option
  val <a href="#val-encodestring">encodeString</a> : string -&gt; string
  val <a href="#val-decodestring">decodeString</a> : string -&gt; string option
end
</pre>

### <a name="type-alphabet"></a>`alphabet`

```sml
datatype alphabet = Standard | UrlSafe
```

RFC 4648 section 4 ([`Standard`](#con-standard): `+/`) or section 5 ([`UrlSafe`](#con-urlsafe): `-_`) alphabet.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-standard"></a>`Standard` |  |  |
| <a name="con-urlsafe"></a>`UrlSafe` |  |  |

### <a name="type-decode_opts"></a>`decode_opts`

```sml
type decode_opts = {
  alphabet : alphabet,
  acceptBothAlphabets : bool,
  ignoreWhitespace : bool,
  requirePadding : bool,
  strictPadBits : bool
}
```

Decoding options controlling alphabet, whitespace, padding, and canonical pad bits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decode_opts.alphabet"></a>`alphabet` | `alphabet` |  |
| <a name="fld-decode_opts.acceptbothalphabets"></a>`acceptBothAlphabets` | `bool` |  |
| <a name="fld-decode_opts.ignorewhitespace"></a>`ignoreWhitespace` | `bool` |  |
| <a name="fld-decode_opts.requirepadding"></a>`requirePadding` | `bool` |  |
| <a name="fld-decode_opts.strictpadbits"></a>`strictPadBits` | `bool` |  |

### <a name="val-standardstrict"></a>`standardStrict`

```sml
val standardStrict : decode_opts
```

Strict RFC 4648 / XSD 1.1 `xs:base64Binary` decoding (ignores ASCII whitespace, requires padding and zero pad bits).

### <a name="val-standardlenient"></a>`standardLenient`

```sml
val standardLenient : decode_opts
```

Lenient web/data-URI decoding (accepts standard or URL-safe alphabets, ignores whitespace, optional padding).

### <a name="val-urlsafe"></a>`urlSafe`

```sml
val urlSafe : decode_opts
```

Strict RFC 4648 section 5 URL-safe decoding without padding.

### <a name="val-encode"></a>`encode`

```sml
val encode : Word8Vector.vector -> string
```

`encode v` encodes `v` with the standard Base64 alphabet and `=` padding.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if the encoded output would exceed [`CharArray.maxLen`](../../basis/sig/MONO_ARRAY.md#val-maxlen).

**Example** `Base64.encode (Byte.stringToBytes "Man") = "TWFu"`

### <a name="val-encodewith"></a>`encodeWith`

```sml
val encodeWith : {alphabet : alphabet, pad : bool} -> Word8Vector.vector -> string
```

`encodeWith {alphabet, pad} v` encodes `v` under the selected alphabet and padding flag.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if the encoded output would exceed [`CharArray.maxLen`](../../basis/sig/MONO_ARRAY.md#val-maxlen).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodewith.alphabet"></a>`alphabet` | `alphabet` |  |
| <a name="fld-encodewith.pad"></a>`pad` | `bool` |  |

### <a name="val-decode"></a>`decode`

```sml
val decode : string -> Word8Vector.vector option
```

`decode s` decodes `s` using [`standardStrict`](#val-standardstrict), returning `NONE` on malformed input.

**Example** `case Base64.decode "TWFu" of SOME v => Byte.bytesToString v = "Man" | NONE => false`

### <a name="val-decodewith"></a>`decodeWith`

```sml
val decodeWith : decode_opts -> string -> Word8Vector.vector option
```

`decodeWith opts s` decodes `s` according to `opts`, returning `NONE` on malformed input.

### <a name="val-encodestring"></a>`encodeString`

```sml
val encodeString : string -> string
```

`encodeString s` encodes the raw bytes of `s` using standard padded Base64.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if the encoded output would exceed [`CharArray.maxLen`](../../basis/sig/MONO_ARRAY.md#val-maxlen).

### <a name="val-decodestring"></a>`decodeString`

```sml
val decodeString : string -> string option
```

`decodeString s` decodes `s` under [`standardStrict`](#val-standardstrict) into a raw byte string, or `NONE`.

---

<sub>Generated by runedoc from lib/binary/base64\_sig.sml; do not edit.</sub>
