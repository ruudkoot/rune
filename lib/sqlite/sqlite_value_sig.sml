(* file: lib/sqlite/sqlite_value_sig.sml *)
(* SQLite 3 dynamic values, storage classes, type affinities, collations,
   and exact SQLite arithmetic and total ordering semantics.

   Area: Databases *)
signature SQLITE_VALUE =
sig
  (* The five SQLite 3 storage classes, ordered from lowest to highest. *)
  datatype storage_class =
      NullClass
    | IntClass
    | RealClass
    | TextClass
    | BlobClass

  (* A dynamic SQLite 3 value. Integers are exact 64-bit signed two's
     complement (`Int64.int`); floats are finite IEEE-754 binary64 (SQLite
     converts NaN to `Null`). *)
  datatype value =
      Null
    | Int of Int64.int
    | Real of real
    | Text of string
    | Blob of Word8Vector.vector

  (* The five SQLite 3 column type affinities. *)
  datatype affinity =
      AffinityBlob
    | AffinityText
    | AffinityNumeric
    | AffinityInteger
    | AffinityReal

  (* The three SQLite 3 database text encodings. *)
  datatype text_encoding =
      Utf8
    | Utf16Le
    | Utf16Be

  (* A string collation comparing two UTF-8 text values. *)
  type collation = string * string -> order

  (* `storageClass v` is the SQLite storage class of `v`.

     Example: `SqliteValue.storageClass (SqliteValue.Int 42) = SqliteValue.IntClass` *)
  val storageClass : value -> storage_class

  (* `typeName v` is the SQL `typeof(v)` name: `"null"`, `"integer"`,
     `"real"`, `"text"`, or `"blob"`.

     Example: `SqliteValue.typeName SqliteValue.Null = "null"` *)
  val typeName : value -> string

  (* `isNull v` is `true` iff `v` is `Null`.

     Example: `SqliteValue.isNull SqliteValue.Null = true` *)
  val isNull : value -> bool

  (* `isTruthy v` is `true` iff `v` evaluates to true in a SQL `WHERE` clause
     (non-zero numeric conversion; `Null` is `false`).

     Example: `SqliteValue.isTruthy (SqliteValue.Int 1) = true` *)
  val isTruthy : value -> bool

  (* `binaryCollation (a, b)` compares UTF-8 strings byte-for-byte (`BINARY`).

     Example: `SqliteValue.binaryCollation ("a", "b") = LESS` *)
  val binaryCollation : collation

  (* `nocaseCollation (a, b)` compares strings folding ASCII `A`..`Z` to
     `a`..`z` (`NOCASE`, matching C SQLite).

     Example: `SqliteValue.nocaseCollation ("Abc", "abc") = EQUAL` *)
  val nocaseCollation : collation

  (* `rtrimCollation (a, b)` compares strings ignoring trailing ASCII space
     bytes (`0x20`, `RTRIM`).

     Example: `SqliteValue.rtrimCollation ("hi  ", "hi") = EQUAL` *)
  val rtrimCollation : collation

  (* `compareWith coll (a, b)` compares `a` and `b` in SQLite's total order.

     Orders `Null < (Int/Real numerically) < Text (via coll) < Blob`, comparing
     `Int64.int` and `real` exactly without precision loss near `2^53`.

     Example: `SqliteValue.compareWith SqliteValue.binaryCollation (SqliteValue.Null, SqliteValue.Int 0) = LESS` *)
  val compareWith : collation -> value * value -> order

  (* `compare (a, b)` is `compareWith binaryCollation (a, b)`.

     Example: `SqliteValue.compare (SqliteValue.Int 2, SqliteValue.Real 2.0) = EQUAL` *)
  val compare : value * value -> order

  (* `equalWith coll (a, b)` is `compareWith coll (a, b) = EQUAL`.

     Example: `SqliteValue.equalWith SqliteValue.nocaseCollation (SqliteValue.Text "A", SqliteValue.Text "a") = true` *)
  val equalWith : collation -> value * value -> bool

  (* `affinityFromTypeName s` derives the SQLite 3.1 column affinity from a
     declared SQL type name string.

     Example: `SqliteValue.affinityFromTypeName "VARCHAR(64)" = SqliteValue.AffinityText` *)
  val affinityFromTypeName : string -> affinity

  (* `applyAffinity (aff, v)` coerces `v` according to SQLite affinity `aff`,
     preserving values that do not cleanly convert.

     Example: `SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text "42"), SqliteValue.Int 42) = EQUAL` *)
  val applyAffinity : affinity * value -> value

  (* `toInt64 v` converts `v` to a 64-bit integer using SQLite `CAST(... AS INTEGER)` rules.

     Example: `SqliteValue.toInt64 (SqliteValue.Text "123abc") = Int64.fromInt 123` *)
  val toInt64 : value -> Int64.int

  (* `toReal v` converts `v` to binary64 using SQLite `CAST(... AS REAL)` rules.

     Example: `Real.== (SqliteValue.toReal (SqliteValue.Int 7), 7.0)` *)
  val toReal : value -> real

  (* `toText v` converts `v` to UTF-8 text using SQLite `CAST(... AS TEXT)` rules.

     Example: `SqliteValue.toText (SqliteValue.Int 99) = "99"` *)
  val toText : value -> string

  (* `toBlob v` converts `v` to raw bytes using SQLite `CAST(... AS BLOB)` rules.

     Example: `Word8Vector.length (SqliteValue.toBlob (SqliteValue.Text "hi")) = 2` *)
  val toBlob : value -> Word8Vector.vector

  (* `add (a, b)` computes SQLite `a + b`, promoting 64-bit integer overflow to `Real`.

     Example: `SqliteValue.compare (SqliteValue.add (SqliteValue.Int 2, SqliteValue.Int 3), SqliteValue.Int 5) = EQUAL` *)
  val add : value * value -> value

  (* `sub (a, b)` computes SQLite `a - b`, promoting 64-bit integer overflow to `Real`.

     Example: `SqliteValue.compare (SqliteValue.sub (SqliteValue.Int 5, SqliteValue.Int 2), SqliteValue.Int 3) = EQUAL` *)
  val sub : value * value -> value

  (* `mul (a, b)` computes SQLite `a * b`, promoting 64-bit integer overflow to `Real`.

     Example: `SqliteValue.compare (SqliteValue.mul (SqliteValue.Int 4, SqliteValue.Int 5), SqliteValue.Int 20) = EQUAL` *)
  val mul : value * value -> value

  (* `divide (a, b)` computes SQLite `a / b`, returning `Null` on division by zero.

     Example: `SqliteValue.isNull (SqliteValue.divide (SqliteValue.Int 1, SqliteValue.Int 0)) = true` *)
  val divide : value * value -> value

  (* `modulo (a, b)` computes SQLite `a % b`, returning `Null` on division by zero.

     Example: `SqliteValue.compare (SqliteValue.modulo (SqliteValue.Int 7, SqliteValue.Int 3), SqliteValue.Int 1) = EQUAL` *)
  val modulo : value * value -> value

  (* `negate v` computes SQLite unary `-v`, promoting `-Int64.minInt` to `Real`.

     Example: `SqliteValue.compare (SqliteValue.negate (SqliteValue.Int 5), SqliteValue.Int ~5) = EQUAL` *)
  val negate : value -> value

  (* `bitAnd (a, b)` computes SQLite bitwise `a & b`.

     Example: `SqliteValue.compare (SqliteValue.bitAnd (SqliteValue.Int 6, SqliteValue.Int 3), SqliteValue.Int 2) = EQUAL` *)
  val bitAnd : value * value -> value

  (* `bitOr (a, b)` computes SQLite bitwise `a | b`.

     Example: `SqliteValue.compare (SqliteValue.bitOr (SqliteValue.Int 4, SqliteValue.Int 2), SqliteValue.Int 6) = EQUAL` *)
  val bitOr : value * value -> value

  (* `bitNot v` computes SQLite bitwise `~v`.

     Example: `SqliteValue.compare (SqliteValue.bitNot (SqliteValue.Int 0), SqliteValue.Int ~1) = EQUAL` *)
  val bitNot : value -> value

  (* `shiftLeft (a, b)` computes SQLite bitwise `a << b` with exact 64-bit rules.

     Example: `SqliteValue.compare (SqliteValue.shiftLeft (SqliteValue.Int 1, SqliteValue.Int 4), SqliteValue.Int 16) = EQUAL` *)
  val shiftLeft : value * value -> value

  (* `shiftRight (a, b)` computes SQLite arithmetic `a >> b` with exact 64-bit rules.

     Example: `SqliteValue.compare (SqliteValue.shiftRight (SqliteValue.Int 16, SqliteValue.Int 2), SqliteValue.Int 4) = EQUAL` *)
  val shiftRight : value * value -> value

  (* `sqlQuote v` renders `v` as a SQLite SQL literal (the SQL `quote()` function).

     Example: `SqliteValue.sqlQuote (SqliteValue.Text "a'b") = "'a''b'"` *)
  val sqlQuote : value -> string
end
