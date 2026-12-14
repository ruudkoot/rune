# signature PDF_COS

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; **PDF_COS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/pdf/pdf\_cos\_sig.sml](../../../../lib/pdf/pdf_cos_sig.sml) |

## Synopsis

```sml
signature PDF_COS
structure PdfCos : PDF_COS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdfCos`](../str/PdfCos.md) |  | [lib/pdf/pdf\_cos.sml](../../../../lib/pdf/pdf_cos.sml) |

Low-level PDF COS (Carousel Object System) object model, cycle-safe indirect
object store, non-exponential number formatting, and text string codecs.

Implements the PDF 1.7 and PDF 2.0 (ISO 32000-2 sections 7.2-7.3 and 7.9.2.2)
syntax layer, including `#XX`\-escaped names, literal and hexadecimal strings,
UTF-8 / UTF-16BE / `PDFDocEncoding` text strings, and an immutable balanced
tree store keyed by object number.

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Indirect object store](#indirect-object-store) &middot;
[Dictionary and value accessors](#dictionary-and-value-accessors) &middot;
[Formatting, text strings, and serialization](#formatting-text-strings-and-serialization)

## Interface

<pre>
signature PDF_COS =
sig
  type <a href="#type-obj_ref">obj_ref</a> = {<a href="#fld-obj_ref.objnum">objNum</a> : int, <a href="#fld-obj_ref.gen">gen</a> : int}
  datatype <a href="#type-obj">obj</a> =
      <a href="#con-null">Null</a>
    | <a href="#con-bool">Bool</a> of bool
    | <a href="#con-int">Int</a> of int
    | <a href="#con-real">Real</a> of real
    | <a href="#con-str">Str</a> of Word8Vector.vector
    | <a href="#con-name">Name</a> of string
    | <a href="#con-array">Array</a> of obj vector
    | <a href="#con-dict">Dict</a> of (string * obj) list
    | <a href="#con-stream">Stream</a> of {<a href="#fld-stream.dict">dict</a> : (string * obj) list, <a href="#fld-stream.rawdata">rawData</a> : Word8Vector.vector}
    | <a href="#con-ref">Ref</a> of obj_ref
  type <a href="#type-store">store</a>
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-syntaxerror">SyntaxError</a>
    | <a href="#con-invalidheader">InvalidHeader</a>
    | <a href="#con-invalidxref">InvalidXref</a>
    | <a href="#con-invalidobjectstream">InvalidObjectStream</a>
    | <a href="#con-cyclicreference">CyclicReference</a>
    | <a href="#con-missingobject">MissingObject</a>
    | <a href="#con-invalidstreamfilter">InvalidStreamFilter</a>
    | <a href="#con-encrypteddocument">EncryptedDocument</a>
    | <a href="#con-limitexceeded">LimitExceeded</a>
    | <a href="#con-truncateddata">TruncatedData</a>
  exception <a href="#exn-pdferror">PdfError</a> of {<a href="#fld-pdferror.code">code</a> : error_code, <a href="#fld-pdferror.offset">offset</a> : int option, <a href="#fld-pdferror.message">message</a> : string}
  val <a href="#val-emptystore">emptyStore</a> : store
  val <a href="#val-lookup">lookup</a> : store * obj_ref -&gt; obj option
  val <a href="#val-resolve">resolve</a> : store * obj -&gt; obj
  val <a href="#val-resolvemax">resolveMax</a> : int -&gt; store * obj -&gt; obj
  val <a href="#val-alloc">alloc</a> : store * obj -&gt; store * obj_ref
  val <a href="#val-update">update</a> : store * obj_ref * obj -&gt; store
  val <a href="#val-remove">remove</a> : store * obj_ref -&gt; store
  val <a href="#val-objectrefs">objectRefs</a> : store -&gt; obj_ref list
  val <a href="#val-dictget">dictGet</a> : (string * obj) list * string -&gt; obj option
  val <a href="#val-dictset">dictSet</a> : (string * obj) list * string * obj -&gt; (string * obj) list
  val <a href="#val-dictremove">dictRemove</a> : (string * obj) list * string -&gt; (string * obj) list
  val <a href="#val-asint">asInt</a> : obj -&gt; int option
  val <a href="#val-asreal">asReal</a> : obj -&gt; real option
  val <a href="#val-asname">asName</a> : obj -&gt; string option
  val <a href="#val-asstr">asStr</a> : obj -&gt; Word8Vector.vector option
  val <a href="#val-asarray">asArray</a> : obj -&gt; obj vector option
  val <a href="#val-asdict">asDict</a> : obj -&gt; (string * obj) list option
  val <a href="#val-formatreal">formatReal</a> : real -&gt; string
  val <a href="#val-encodeutf8textstring">encodeUtf8TextString</a> : string -&gt; Word8Vector.vector
  val <a href="#val-encodeutf16betextstring">encodeUtf16BeTextString</a> : string -&gt; Word8Vector.vector
  val <a href="#val-decodetextstring">decodeTextString</a> : Word8Vector.vector -&gt; string
  val <a href="#val-parsesingleobject">parseSingleObject</a> : Word8Vector.vector -&gt; obj
  val <a href="#val-serializeobject">serializeObject</a> : obj -&gt; Word8Vector.vector
end
</pre>

## Types and exceptions

### <a name="type-obj_ref"></a>`obj_ref`

```sml
type obj_ref = {objNum : int, gen : int}
```

Indirect object reference identifying object number `objNum` and generation
number `gen`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obj_ref.objnum"></a>`objNum` | `int` |  |
| <a name="fld-obj_ref.gen"></a>`gen` | `int` |  |

### <a name="type-obj"></a>`obj`

```sml
datatype obj =
    Null
  | Bool of bool
  | Int of int
  | Real of real
  | Str of Word8Vector.vector
  | Name of string
  | Array of obj vector
  | Dict of (string * obj) list
  | Stream of {dict : (string * obj) list, rawData : Word8Vector.vector}
  | Ref of obj_ref
```

A PDF Carousel Object System (COS) value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-null"></a>`Null` |  | The PDF null object (`null`). |
| <a name="con-bool"></a>`Bool` | `bool` | A PDF boolean object (`true` or `false`). |
| <a name="con-int"></a>`Int` | `int` | A PDF integer object. |
| <a name="con-real"></a>`Real` | `real` | A PDF real number object. |
| <a name="con-str"></a>`Str` | `Word8Vector.vector` | A raw PDF literal or hexadecimal byte string. |
| <a name="con-name"></a>`Name` | `string` | A decoded PDF name without its leading `/`. |
| <a name="con-array"></a>`Array` | `obj vector` | An ordered PDF array `[ ... ]`. |
| <a name="con-dict"></a>`Dict` | `(string * obj) list` | A PDF dictionary `<< ... >>` of key-value pairs. |
| <a name="con-stream"></a>`Stream` | `{dict : (string * obj) list, rawData : Word8Vector.vector}` | A PDF stream with dictionary and raw encoded payload bytes. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.dict"></a>`dict` | `(string * obj) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-stream.rawdata"></a>`rawData` | `Word8Vector.vector` |  |
| <a name="con-ref"></a>`Ref` | `obj_ref` | An indirect object reference `objNum gen R`. |

### <a name="type-store"></a>`store`

```sml
type store
```

An immutable collection of numbered PDF indirect objects.

### <a name="type-error_code"></a>`error_code`

```sml
datatype error_code =
    SyntaxError
  | InvalidHeader
  | InvalidXref
  | InvalidObjectStream
  | CyclicReference
  | MissingObject
  | InvalidStreamFilter
  | EncryptedDocument
  | LimitExceeded
  | TruncatedData
```

Structured error classification for PDF COS, filter, xref, and content errors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syntaxerror"></a>`SyntaxError` |  | Malformed COS token, object, number, or content syntax. |
| <a name="con-invalidheader"></a>`InvalidHeader` |  | Missing or malformed `%PDF-x.y` file header. |
| <a name="con-invalidxref"></a>`InvalidXref` |  | Corrupt or cyclic cross-reference table or stream. |
| <a name="con-invalidobjectstream"></a>`InvalidObjectStream` |  | Malformed `/Type /ObjStm` compressed object stream. |
| <a name="con-cyclicreference"></a>`CyclicReference` |  | Indirect reference cycle or exceeded resolution depth. |
| <a name="con-missingobject"></a>`MissingObject` |  | Required indirect object not found in the store. |
| <a name="con-invalidstreamfilter"></a>`InvalidStreamFilter` |  | Unsupported or malformed stream filter or predictor data. |
| <a name="con-encrypteddocument"></a>`EncryptedDocument` |  | Document contains `/Encrypt` or non-Identity `/Crypt`. |
| <a name="con-limitexceeded"></a>`LimitExceeded` |  | Security cap on objects, nesting, filter chain, or bytes exceeded. |
| <a name="con-truncateddata"></a>`TruncatedData` |  | Unexpected end of input while decoding PDF data. |

### <a name="exn-pdferror"></a>`PdfError`

```sml
exception PdfError of {code : error_code, offset : int option, message : string}
```

Raised when PDF COS parsing, serialization, resolution, or decoding fails.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pdferror.code"></a>`code` | `error_code` |  |
| <a name="fld-pdferror.offset"></a>`offset` | `int option` |  |
| <a name="fld-pdferror.message"></a>`message` | `string` |  |

## Indirect object store

### <a name="val-emptystore"></a>`emptyStore`

```sml
val emptyStore : store
```

The empty indirect object store with next object number 1.

**Example** `objectRefs emptyStore = []`

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : store * obj_ref -> obj option
```

`lookup (st, r)` returns the object stored at exact reference `r`, or `NONE` if absent.

### <a name="val-resolve"></a>`resolve`

```sml
val resolve : store * obj -> obj
```

`resolve (st, ob)` follows indirect references in `st` up to depth 64.

Unresolved references to missing objects yield [`Null`](#con-null) per ISO 32000-2 section 7.3.10.

**Raises** [`PdfError`](#exn-pdferror) with [`CyclicReference`](#con-cyclicreference) on reference cycles or if depth exceeds 64.

### <a name="val-resolvemax"></a>`resolveMax`

```sml
val resolveMax : int -> store * obj -> obj
```

`resolveMax limit (st, ob)` follows indirect references in `st` up to `limit` hops.

Unresolved references to missing objects yield [`Null`](#con-null) per ISO 32000-2 section 7.3.10.

**Raises** [`PdfError`](#exn-pdferror) with [`CyclicReference`](#con-cyclicreference) on reference cycles or if depth exceeds `limit`.

### <a name="val-alloc"></a>`alloc`

```sml
val alloc : store * obj -> store * obj_ref
```

`alloc (st, ob)` allocates a fresh generation-0 reference in `st` bound to `ob`.

**Example** `let val (st, r) = alloc (emptyStore, Int 42) in case lookup (st, r) of SOME (Int 42) => #objNum r = 1 andalso #gen r = 0 | _ => false end`

### <a name="val-update"></a>`update`

```sml
val update : store * obj_ref * obj -> store
```

`update (st, r, ob)` binds or replaces reference `r` in `st` with `ob`.

**Raises** [`PdfError`](#exn-pdferror) with [`SyntaxError`](#con-syntaxerror) if `#objNum r <= 0` or `#gen r < 0`.

### <a name="val-remove"></a>`remove`

```sml
val remove : store * obj_ref -> store
```

`remove (st, r)` deletes reference `r` from `st` if present at that generation.

### <a name="val-objectrefs"></a>`objectRefs`

```sml
val objectRefs : store -> obj_ref list
```

`objectRefs st` returns all indirect object references in `st` in ascending order.

## Dictionary and value accessors

### <a name="val-dictget"></a>`dictGet`

```sml
val dictGet : (string * obj) list * string -> obj option
```

`dictGet (d, key)` returns the value associated with `key` in dictionary `d`, or `NONE`.

### <a name="val-dictset"></a>`dictSet`

```sml
val dictSet : (string * obj) list * string * obj -> (string * obj) list
```

`dictSet (d, key, v)` inserts or replaces `key` with `v` in dictionary `d`.

### <a name="val-dictremove"></a>`dictRemove`

```sml
val dictRemove : (string * obj) list * string -> (string * obj) list
```

`dictRemove (d, key)` removes all entries for `key` from dictionary `d`.

### <a name="val-asint"></a>`asInt`

```sml
val asInt : obj -> int option
```

`asInt ob` extracts the integer payload of [`Int`](#con-int), or `NONE` for other objects.

### <a name="val-asreal"></a>`asReal`

```sml
val asReal : obj -> real option
```

`asReal ob` extracts a real from [`Real`](#con-real) or widens [`Int`](#con-int), returning `NONE` otherwise.

### <a name="val-asname"></a>`asName`

```sml
val asName : obj -> string option
```

`asName ob` extracts the decoded name string from [`Name`](#con-name), or `NONE` otherwise.

### <a name="val-asstr"></a>`asStr`

```sml
val asStr : obj -> Word8Vector.vector option
```

`asStr ob` extracts the raw bytes from [`Str`](#con-str), or `NONE` otherwise.

### <a name="val-asarray"></a>`asArray`

```sml
val asArray : obj -> obj vector option
```

`asArray ob` extracts the element vector from [`Array`](#con-array), or `NONE` otherwise.

### <a name="val-asdict"></a>`asDict`

```sml
val asDict : obj -> (string * obj) list option
```

`asDict ob` extracts the entry list from [`Dict`](#con-dict), or `NONE` otherwise.

## Formatting, text strings, and serialization

### <a name="val-formatreal"></a>`formatReal`

```sml
val formatReal : real -> string
```

`formatReal x` formats `x` as fixed-decimal PDF text with ASCII `-` and no exponent.

Clamps magnitudes below `1.0e~9` to `"0"`, formats up to 6 fractional digits,
and strips trailing fractional zeros and decimal points.

**Raises** [`PdfError`](#exn-pdferror) with [`SyntaxError`](#con-syntaxerror) if `x` is NaN or infinite.

**Example** `formatReal 1.0 = "1" andalso formatReal ~0.125 = "-0.125" andalso formatReal 0.00001 = "0.00001"`

### <a name="val-encodeutf8textstring"></a>`encodeUtf8TextString`

```sml
val encodeUtf8TextString : string -> Word8Vector.vector
```

`encodeUtf8TextString s` encodes UTF-8 string `s` with a PDF 2.0 UTF-8 BOM (`EF BB BF`).

**Raises** [`PdfError`](#exn-pdferror) with [`SyntaxError`](#con-syntaxerror) if `s` is not valid UTF-8.

### <a name="val-encodeutf16betextstring"></a>`encodeUtf16BeTextString`

```sml
val encodeUtf16BeTextString : string -> Word8Vector.vector
```

`encodeUtf16BeTextString s` encodes UTF-8 string `s` with a UTF-16BE BOM (`FE FF`).

**Raises** [`PdfError`](#exn-pdferror) with [`SyntaxError`](#con-syntaxerror) if `s` is not valid UTF-8.

### <a name="val-decodetextstring"></a>`decodeTextString`

```sml
val decodeTextString : Word8Vector.vector -> string
```

`decodeTextString v` decodes a PDF text string from UTF-8 BOM, UTF-16 BOM, or `PDFDocEncoding`.

**Raises** [`PdfError`](#exn-pdferror) with [`SyntaxError`](#con-syntaxerror) on ill-formed UTF-8 or UTF-16 byte sequences.

**Example** `decodeTextString (encodeUtf16BeTextString "Hello") = "Hello" andalso decodeTextString (encodeUtf8TextString "PDF 2.0") = "PDF 2.0"`

### <a name="val-parsesingleobject"></a>`parseSingleObject`

```sml
val parseSingleObject : Word8Vector.vector -> obj
```

`parseSingleObject v` parses a single complete PDF COS object from `v`.

**Raises** [`PdfError`](#exn-pdferror) with [`SyntaxError`](#con-syntaxerror), [`TruncatedData`](#con-truncateddata), or [`LimitExceeded`](#con-limitexceeded) on invalid input.

**Example** `case parseSingleObject (serializeObject (Name "A B#")) of Name "A B#" => true | _ => false`

### <a name="val-serializeobject"></a>`serializeObject`

```sml
val serializeObject : obj -> Word8Vector.vector
```

`serializeObject ob` serializes `ob` to canonical ASCII-safe PDF COS bytes.

**Raises** [`PdfError`](#exn-pdferror) with [`SyntaxError`](#con-syntaxerror) if `ob` contains a non-finite [`Real`](#con-real).

---

<sub>Generated by runedoc from lib/pdf/pdf\_cos\_sig.sml; do not edit.</sub>
