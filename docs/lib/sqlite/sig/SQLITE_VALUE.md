# signature SQLITE_VALUE

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_VALUE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_value\_sig.sml](../../../../lib/sqlite/sqlite_value_sig.sml) |

## Synopsis

```sml
signature SQLITE_VALUE
structure SqliteValue :> SQLITE_VALUE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteValue`](../str/SqliteValue.md) | SQLite 3 dynamic values, storage classes, type affinities, collations, and exact SQLite arithmetic and total ordering semantics. | [lib/sqlite/sqlite\_value.sml](../../../../lib/sqlite/sqlite_value.sml) |

SQLite 3 dynamic values, storage classes, type affinities, collations,
and exact SQLite arithmetic and total ordering semantics.

## Interface

<pre>
signature SQLITE_VALUE =
sig
  datatype <a href="#type-storage_class">storage_class</a> =
      <a href="#con-nullclass">NullClass</a>
    | <a href="#con-intclass">IntClass</a>
    | <a href="#con-realclass">RealClass</a>
    | <a href="#con-textclass">TextClass</a>
    | <a href="#con-blobclass">BlobClass</a>
  datatype <a href="#type-value">value</a> =
      <a href="#con-null">Null</a>
    | <a href="#con-int">Int</a> of Int64.int
    | <a href="#con-real">Real</a> of real
    | <a href="#con-text">Text</a> of string
    | <a href="#con-blob">Blob</a> of Word8Vector.vector
  datatype <a href="#type-affinity">affinity</a> =
      <a href="#con-affinityblob">AffinityBlob</a>
    | <a href="#con-affinitytext">AffinityText</a>
    | <a href="#con-affinitynumeric">AffinityNumeric</a>
    | <a href="#con-affinityinteger">AffinityInteger</a>
    | <a href="#con-affinityreal">AffinityReal</a>
  datatype <a href="#type-text_encoding">text_encoding</a> =
      <a href="#con-utf8">Utf8</a>
    | <a href="#con-utf16le">Utf16Le</a>
    | <a href="#con-utf16be">Utf16Be</a>
  type <a href="#type-collation">collation</a> = string * string -&gt; order
  val <a href="#val-storageclass">storageClass</a> : value -&gt; storage_class
  val <a href="#val-typename">typeName</a> : value -&gt; string
  val <a href="#val-isnull">isNull</a> : value -&gt; bool
  val <a href="#val-istruthy">isTruthy</a> : value -&gt; bool
  val <a href="#val-binarycollation">binaryCollation</a> : collation
  val <a href="#val-nocasecollation">nocaseCollation</a> : collation
  val <a href="#val-rtrimcollation">rtrimCollation</a> : collation
  val <a href="#val-comparewith">compareWith</a> : collation -&gt; value * value -&gt; order
  val <a href="#val-compare">compare</a> : value * value -&gt; order
  val <a href="#val-equalwith">equalWith</a> : collation -&gt; value * value -&gt; bool
  val <a href="#val-affinityfromtypename">affinityFromTypeName</a> : string -&gt; affinity
  val <a href="#val-applyaffinity">applyAffinity</a> : affinity * value -&gt; value
  val <a href="#val-toint64">toInt64</a> : value -&gt; Int64.int
  val <a href="#val-toreal">toReal</a> : value -&gt; real
  val <a href="#val-totext">toText</a> : value -&gt; string
  val <a href="#val-toblob">toBlob</a> : value -&gt; Word8Vector.vector
  val <a href="#val-add">add</a> : value * value -&gt; value
  val <a href="#val-sub">sub</a> : value * value -&gt; value
  val <a href="#val-mul">mul</a> : value * value -&gt; value
  val <a href="#val-divide">divide</a> : value * value -&gt; value
  val <a href="#val-modulo">modulo</a> : value * value -&gt; value
  val <a href="#val-negate">negate</a> : value -&gt; value
  val <a href="#val-bitand">bitAnd</a> : value * value -&gt; value
  val <a href="#val-bitor">bitOr</a> : value * value -&gt; value
  val <a href="#val-bitnot">bitNot</a> : value -&gt; value
  val <a href="#val-shiftleft">shiftLeft</a> : value * value -&gt; value
  val <a href="#val-shiftright">shiftRight</a> : value * value -&gt; value
  val <a href="#val-sqlquote">sqlQuote</a> : value -&gt; string
end
</pre>

### <a name="type-storage_class"></a>`storage_class`

```sml
datatype storage_class =
    NullClass
  | IntClass
  | RealClass
  | TextClass
  | BlobClass
```

The five SQLite 3 storage classes, ordered from lowest to highest.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nullclass"></a>`NullClass` |  |  |
| <a name="con-intclass"></a>`IntClass` |  |  |
| <a name="con-realclass"></a>`RealClass` |  |  |
| <a name="con-textclass"></a>`TextClass` |  |  |
| <a name="con-blobclass"></a>`BlobClass` |  |  |

### <a name="type-value"></a>`value`

```sml
datatype value =
    Null
  | Int of Int64.int
  | Real of real
  | Text of string
  | Blob of Word8Vector.vector
```

A dynamic SQLite 3 value. Integers are exact 64-bit signed two's
complement ([`Int64.int`](../../basis/sig/INTEGER.md#type-int)); floats are finite IEEE-754 binary64 (SQLite
converts NaN to [`Null`](#con-null)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-null"></a>`Null` |  |  |
| <a name="con-int"></a>`Int` | `Int64.int` |  |
| <a name="con-real"></a>`Real` | `real` |  |
| <a name="con-text"></a>`Text` | `string` |  |
| <a name="con-blob"></a>`Blob` | `Word8Vector.vector` |  |

### <a name="type-affinity"></a>`affinity`

```sml
datatype affinity =
    AffinityBlob
  | AffinityText
  | AffinityNumeric
  | AffinityInteger
  | AffinityReal
```

The five SQLite 3 column type affinities.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-affinityblob"></a>`AffinityBlob` |  |  |
| <a name="con-affinitytext"></a>`AffinityText` |  |  |
| <a name="con-affinitynumeric"></a>`AffinityNumeric` |  |  |
| <a name="con-affinityinteger"></a>`AffinityInteger` |  |  |
| <a name="con-affinityreal"></a>`AffinityReal` |  |  |

### <a name="type-text_encoding"></a>`text_encoding`

```sml
datatype text_encoding =
    Utf8
  | Utf16Le
  | Utf16Be
```

The three SQLite 3 database text encodings.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-utf8"></a>`Utf8` |  |  |
| <a name="con-utf16le"></a>`Utf16Le` |  |  |
| <a name="con-utf16be"></a>`Utf16Be` |  |  |

### <a name="type-collation"></a>`collation`

```sml
type collation = string * string -> order
```

A string collation comparing two UTF-8 text values.

### <a name="val-storageclass"></a>`storageClass`

```sml
val storageClass : value -> storage_class
```

`storageClass v` is the SQLite storage class of `v`.

**Example** `SqliteValue.storageClass (SqliteValue.Int 42) = SqliteValue.IntClass`

### <a name="val-typename"></a>`typeName`

```sml
val typeName : value -> string
```

`typeName v` is the SQL `typeof(v)` name: `"null"`, `"integer"`,
`"real"`, `"text"`, or `"blob"`.

**Example** `SqliteValue.typeName SqliteValue.Null = "null"`

### <a name="val-isnull"></a>`isNull`

```sml
val isNull : value -> bool
```

`isNull v` is `true` iff `v` is [`Null`](#con-null).

**Example** `SqliteValue.isNull SqliteValue.Null = true`

### <a name="val-istruthy"></a>`isTruthy`

```sml
val isTruthy : value -> bool
```

`isTruthy v` is `true` iff `v` evaluates to true in a SQL `WHERE` clause
(non-zero numeric conversion; [`Null`](#con-null) is `false`).

**Example** `SqliteValue.isTruthy (SqliteValue.Int 1) = true`

### <a name="val-binarycollation"></a>`binaryCollation`

```sml
val binaryCollation : collation
```

`binaryCollation (a, b)` compares UTF-8 strings byte-for-byte ([`BINARY`](../../binary/sig/BINARY.md)).

**Example** `SqliteValue.binaryCollation ("a", "b") = LESS`

### <a name="val-nocasecollation"></a>`nocaseCollation`

```sml
val nocaseCollation : collation
```

`nocaseCollation (a, b)` compares strings folding ASCII `A`..`Z` to
`a`..`z` (`NOCASE`, matching C SQLite).

**Example** `SqliteValue.nocaseCollation ("Abc", "abc") = EQUAL`

### <a name="val-rtrimcollation"></a>`rtrimCollation`

```sml
val rtrimCollation : collation
```

`rtrimCollation (a, b)` compares strings ignoring trailing ASCII space
bytes (`0x20`, `RTRIM`).

**Example** `SqliteValue.rtrimCollation ("hi  ", "hi") = EQUAL`

### <a name="val-comparewith"></a>`compareWith`

```sml
val compareWith : collation -> value * value -> order
```

`compareWith coll (a, b)` compares `a` and `b` in SQLite's total order.

Orders `Null < (Int/Real numerically) < Text (via coll) < Blob`, comparing
[`Int64.int`](../../basis/sig/INTEGER.md#type-int) and [`real`](../../basis/sig/REAL.md#val-fromint) exactly without precision loss near `2^53`.

**Example** `SqliteValue.compareWith SqliteValue.binaryCollation (SqliteValue.Null, SqliteValue.Int 0) = LESS`

### <a name="val-compare"></a>`compare`

```sml
val compare : value * value -> order
```

`compare (a, b)` is `compareWith binaryCollation (a, b)`.

**Example** `SqliteValue.compare (SqliteValue.Int 2, SqliteValue.Real 2.0) = EQUAL`

### <a name="val-equalwith"></a>`equalWith`

```sml
val equalWith : collation -> value * value -> bool
```

`equalWith coll (a, b)` is `compareWith coll (a, b) = EQUAL`.

**Example** `SqliteValue.equalWith SqliteValue.nocaseCollation (SqliteValue.Text "A", SqliteValue.Text "a") = true`

### <a name="val-affinityfromtypename"></a>`affinityFromTypeName`

```sml
val affinityFromTypeName : string -> affinity
```

`affinityFromTypeName s` derives the SQLite 3.1 column affinity from a
declared SQL type name string.

**Example** `SqliteValue.affinityFromTypeName "VARCHAR(64)" = SqliteValue.AffinityText`

### <a name="val-applyaffinity"></a>`applyAffinity`

```sml
val applyAffinity : affinity * value -> value
```

`applyAffinity (aff, v)` coerces `v` according to SQLite affinity `aff`,
preserving values that do not cleanly convert.

**Example** `SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text "42"), SqliteValue.Int 42) = EQUAL`

### <a name="val-toint64"></a>`toInt64`

```sml
val toInt64 : value -> Int64.int
```

`toInt64 v` converts `v` to a 64-bit integer using SQLite `CAST(... AS INTEGER)` rules.

**Example** `SqliteValue.toInt64 (SqliteValue.Text "123abc") = Int64.fromInt 123`

### <a name="val-toreal"></a>`toReal`

```sml
val toReal : value -> real
```

`toReal v` converts `v` to binary64 using SQLite `CAST(... AS REAL)` rules.

**Example** `Real.== (SqliteValue.toReal (SqliteValue.Int 7), 7.0)`

### <a name="val-totext"></a>`toText`

```sml
val toText : value -> string
```

`toText v` converts `v` to UTF-8 text using SQLite `CAST(... AS TEXT)` rules.

**Example** `SqliteValue.toText (SqliteValue.Int 99) = "99"`

### <a name="val-toblob"></a>`toBlob`

```sml
val toBlob : value -> Word8Vector.vector
```

`toBlob v` converts `v` to raw bytes using SQLite `CAST(... AS BLOB)` rules.

**Example** `Word8Vector.length (SqliteValue.toBlob (SqliteValue.Text "hi")) = 2`

### <a name="val-add"></a>`add`

```sml
val add : value * value -> value
```

`add (a, b)` computes SQLite `a + b`, promoting 64-bit integer overflow to [`Real`](#con-real).

**Example** `SqliteValue.compare (SqliteValue.add (SqliteValue.Int 2, SqliteValue.Int 3), SqliteValue.Int 5) = EQUAL`

### <a name="val-sub"></a>`sub`

```sml
val sub : value * value -> value
```

`sub (a, b)` computes SQLite `a - b`, promoting 64-bit integer overflow to [`Real`](#con-real).

**Example** `SqliteValue.compare (SqliteValue.sub (SqliteValue.Int 5, SqliteValue.Int 2), SqliteValue.Int 3) = EQUAL`

### <a name="val-mul"></a>`mul`

```sml
val mul : value * value -> value
```

`mul (a, b)` computes SQLite `a * b`, promoting 64-bit integer overflow to [`Real`](#con-real).

**Example** `SqliteValue.compare (SqliteValue.mul (SqliteValue.Int 4, SqliteValue.Int 5), SqliteValue.Int 20) = EQUAL`

### <a name="val-divide"></a>`divide`

```sml
val divide : value * value -> value
```

`divide (a, b)` computes SQLite `a / b`, returning [`Null`](#con-null) on division by zero.

**Example** `SqliteValue.isNull (SqliteValue.divide (SqliteValue.Int 1, SqliteValue.Int 0)) = true`

### <a name="val-modulo"></a>`modulo`

```sml
val modulo : value * value -> value
```

`modulo (a, b)` computes SQLite `a % b`, returning [`Null`](#con-null) on division by zero.

**Example** `SqliteValue.compare (SqliteValue.modulo (SqliteValue.Int 7, SqliteValue.Int 3), SqliteValue.Int 1) = EQUAL`

### <a name="val-negate"></a>`negate`

```sml
val negate : value -> value
```

`negate v` computes SQLite unary `-v`, promoting `-Int64.minInt` to [`Real`](#con-real).

**Example** `SqliteValue.compare (SqliteValue.negate (SqliteValue.Int 5), SqliteValue.Int ~5) = EQUAL`

### <a name="val-bitand"></a>`bitAnd`

```sml
val bitAnd : value * value -> value
```

`bitAnd (a, b)` computes SQLite bitwise `a & b`.

**Example** `SqliteValue.compare (SqliteValue.bitAnd (SqliteValue.Int 6, SqliteValue.Int 3), SqliteValue.Int 2) = EQUAL`

### <a name="val-bitor"></a>`bitOr`

```sml
val bitOr : value * value -> value
```

`bitOr (a, b)` computes SQLite bitwise `a | b`.

**Example** `SqliteValue.compare (SqliteValue.bitOr (SqliteValue.Int 4, SqliteValue.Int 2), SqliteValue.Int 6) = EQUAL`

### <a name="val-bitnot"></a>`bitNot`

```sml
val bitNot : value -> value
```

`bitNot v` computes SQLite bitwise `~v`.

**Example** `SqliteValue.compare (SqliteValue.bitNot (SqliteValue.Int 0), SqliteValue.Int ~1) = EQUAL`

### <a name="val-shiftleft"></a>`shiftLeft`

```sml
val shiftLeft : value * value -> value
```

`shiftLeft (a, b)` computes SQLite bitwise `a << b` with exact 64-bit rules.

**Example** `SqliteValue.compare (SqliteValue.shiftLeft (SqliteValue.Int 1, SqliteValue.Int 4), SqliteValue.Int 16) = EQUAL`

### <a name="val-shiftright"></a>`shiftRight`

```sml
val shiftRight : value * value -> value
```

`shiftRight (a, b)` computes SQLite arithmetic `a >> b` with exact 64-bit rules.

**Example** `SqliteValue.compare (SqliteValue.shiftRight (SqliteValue.Int 16, SqliteValue.Int 2), SqliteValue.Int 4) = EQUAL`

### <a name="val-sqlquote"></a>`sqlQuote`

```sml
val sqlQuote : value -> string
```

`sqlQuote v` renders `v` as a SQLite SQL literal (the SQL `quote()` function).

**Example** `SqliteValue.sqlQuote (SqliteValue.Text "a'b") = "'a''b'"`

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_value\_sig.sml; do not edit.</sub>
