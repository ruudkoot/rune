# signature UNICODE_CASE_FOLD

[Unicode](../README.md) &rsaquo; Text and terminals &rsaquo; **UNICODE_CASE_FOLD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/unicode/case\_fold\_sig.sml](../../../../lib/unicode/case_fold_sig.sml) |

## Synopsis

```sml
signature UNICODE_CASE_FOLD
structure CaseFold :> UNICODE_CASE_FOLD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CaseFold`](../str/CaseFold.md) |  | [lib/unicode/case\_fold.sml](../../../../lib/unicode/case_fold.sml) |

Case folding and full Unicode case mappings (Unicode Standard section
3\.13, CaseFolding.txt, SpecialCasing.txt).

Simple case folding ([`foldCodePoint`](#val-foldcodepoint)) maps each code point to a single
code point using statuses C and S of CaseFolding.txt. Full case folding
([`foldCodePointFull`](#val-foldcodepointfull), [`foldString`](#val-foldstring), [`foldCodes`](#val-foldcodes)) uses statuses C and F,
expanding characters such as U+00DF (sharp s) and U+1E9E (capital sharp s) to "ss".

Full case conversions ([`toUpperString`](#val-toupperstring), [`toLowerString`](#val-tolowerstring), [`toTitleString`](#val-totitlestring),
and their `*Codes` variants) apply the unconditional mappings of
SpecialCasing.txt on top of [`CodePoint`](../str/CodePoint.md)'s simple mappings, together with
the language-insensitive `Final_Sigma` context rule for U+03A3 (Sigma) and
word-boundary titlecasing.

The `*String` functions read UTF-8 by [`Utf8.next`](../sig/UTF8.md#val-next), treating each
ill-formed byte sequence as U+FFFD and never raising. The `*Codes`
functions validate each input code point with [`Utf8.isScalar`](../sig/UTF8.md#val-isscalar), raising
[`Chr`](../../basis/sig/GENERAL.md#exn-chr) on any non-scalar integer.

## Interface

<pre>
signature UNICODE_CASE_FOLD =
sig
  val <a href="#val-version">version</a> : string
  val <a href="#val-foldcodepoint">foldCodePoint</a> : int -&gt; int
  val <a href="#val-foldcodepointfull">foldCodePointFull</a> : int -&gt; int list
  val <a href="#val-foldstring">foldString</a> : string -&gt; string
  val <a href="#val-toupperstring">toUpperString</a> : string -&gt; string
  val <a href="#val-tolowerstring">toLowerString</a> : string -&gt; string
  val <a href="#val-totitlestring">toTitleString</a> : string -&gt; string
  val <a href="#val-foldcodes">foldCodes</a> : int vector -&gt; int vector
  val <a href="#val-touppercodes">toUpperCodes</a> : int vector -&gt; int vector
  val <a href="#val-tolowercodes">toLowerCodes</a> : int vector -&gt; int vector
  val <a href="#val-totitlecodes">toTitleCodes</a> : int vector -&gt; int vector
  val <a href="#val-compareci">compareCI</a> : string * string -&gt; order
  val <a href="#val-equalci">equalCI</a> : string * string -&gt; bool
  val <a href="#val-equivclass">equivClass</a> : int -&gt; int list
  val <a href="#val-hascasevariants">hasCaseVariants</a> : int -&gt; bool
  val <a href="#val-expandcaseranges">expandCaseRanges</a> : (int * int) list -&gt; (int * int) list
end
</pre>

### <a name="val-version"></a>`version`

```sml
val version : string
```

The version of Unicode whose data is followed.

**Example** `version = "18.0.0"`

### <a name="val-foldcodepoint"></a>`foldCodePoint`

```sml
val foldCodePoint : int -> int
```

`foldCodePoint c` is the simple case folding of the code point `c`
(statuses C and S of CaseFolding.txt), or `c` itself when unmapped.

**Law** `foldCodePoint (foldCodePoint c) = foldCodePoint c` (for every `c : int`)

**Example** `foldCodePoint 0x41 = 0x61 andalso foldCodePoint 0xDF = 0xDF andalso foldCodePoint 0x1E9E = 0xDF`

**Example** `foldCodePoint 0x3A3 = 0x3C3 andalso foldCodePoint 0x3C2 = 0x3C3 andalso foldCodePoint ~1 = ~1`

### <a name="val-foldcodepointfull"></a>`foldCodePointFull`

```sml
val foldCodePointFull : int -> int list
```

`foldCodePointFull c` is the full case folding of the code point `c`
(statuses C and F of CaseFolding.txt), or `[c]` when unmapped.

**Law** `List.concat (List.map foldCodePointFull (foldCodePointFull c)) = foldCodePointFull c` (for every `c : int`)

**Example** `foldCodePointFull 0xDF = [0x73, 0x73] andalso foldCodePointFull 0x1E9E = [0x73, 0x73]`

**Example** `foldCodePointFull 0x130 = [0x69, 0x307] andalso foldCodePointFull 0x41 = [0x61]`

### <a name="val-foldstring"></a>`foldString`

```sml
val foldString : string -> string
```

`foldString s` is the full case folding of the UTF-8 string `s`.

**Law** `foldString (foldString s) = foldString s` (for every `s : string`)

**Example** `foldString "Fu\195\159" = "fuss"`

### <a name="val-toupperstring"></a>`toUpperString`

```sml
val toUpperString : string -> string
```

`toUpperString s` is the full uppercase mapping of the UTF-8 string `s`.

**Example** `toUpperString "fu\195\159" = "FUSS"`

### <a name="val-tolowerstring"></a>`toLowerString`

```sml
val toLowerString : string -> string
```

`toLowerString s` is the full lowercase mapping of `s`, including the
`Final_Sigma` rule for U+03A3.

**Example** `toLowerString "\206\159\206\163" = "\206\191\207\130"`

### <a name="val-totitlestring"></a>`toTitleString`

```sml
val toTitleString : string -> string
```

`toTitleString s` is the titlecase mapping of the UTF-8 string `s`, word
by word.

In each word of [`WordBreak`](../str/WordBreak.md) the first cased character becomes titlecase
and those after it lowercase, so that `"A1B"`, one word, gives `"A1b"`.

**Example** `toTitleString "hello world" = "Hello World" andalso toTitleString "don't" = "Don't"`

### <a name="val-foldcodes"></a>`foldCodes`

```sml
val foldCodes : int vector -> int vector
```

`foldCodes cs` is the full case folding of the scalar vector `cs`.

**Raises** [`Chr`](../../basis/sig/GENERAL.md#exn-chr) if an element of `cs` is not a scalar value ([`Utf8.isScalar`](../sig/UTF8.md#val-isscalar)).

**Example** `foldCodes (Vector.fromList [0x46, 0xDF]) = Vector.fromList [0x66, 0x73, 0x73]`

### <a name="val-touppercodes"></a>`toUpperCodes`

```sml
val toUpperCodes : int vector -> int vector
```

`toUpperCodes cs` is the full uppercase mapping of the scalar vector `cs`.

**Raises** [`Chr`](../../basis/sig/GENERAL.md#exn-chr) if an element of `cs` is not a scalar value ([`Utf8.isScalar`](../sig/UTF8.md#val-isscalar)).

**Example** `toUpperCodes (Vector.fromList [0xDF]) = Vector.fromList [0x53, 0x53]`

### <a name="val-tolowercodes"></a>`toLowerCodes`

```sml
val toLowerCodes : int vector -> int vector
```

`toLowerCodes cs` is the full lowercase mapping of the scalar vector `cs`,
including `Final_Sigma`.

**Raises** [`Chr`](../../basis/sig/GENERAL.md#exn-chr) if an element of `cs` is not a scalar value ([`Utf8.isScalar`](../sig/UTF8.md#val-isscalar)).

**Example** `toLowerCodes (Vector.fromList [0x39F, 0x3A3]) = Vector.fromList [0x3BF, 0x3C2]`

### <a name="val-totitlecodes"></a>`toTitleCodes`

```sml
val toTitleCodes : int vector -> int vector
```

`toTitleCodes cs` is the titlecase mapping of the scalar vector `cs`, word
by word as [`toTitleString`](#val-totitlestring) makes it.

**Raises** [`Chr`](../../basis/sig/GENERAL.md#exn-chr) if an element of `cs` is not a scalar value ([`Utf8.isScalar`](../sig/UTF8.md#val-isscalar)).

**Example** `toTitleCodes (Vector.fromList [0x1C6, 0x41]) = Vector.fromList [0x1C5, 0x61]`

### <a name="val-compareci"></a>`compareCI`

```sml
val compareCI : string * string -> order
```

`compareCI (a, b)` compares `a` and `b` case-insensitively under full
case folding.

**Law** `compareCI (a, b) = String.compare (foldString a, foldString b)` (for every `a : string`, `b : string`)

**Example** `compareCI ("Fu\195\159", "FUSS") = EQUAL`

### <a name="val-equalci"></a>`equalCI`

```sml
val equalCI : string * string -> bool
```

`equalCI (a, b)` is whether `a` and `b` are equal under full case
folding.

**Law** `equalCI (a, b) = (compareCI (a, b) = EQUAL)` (for every `a : string`, `b : string`)

**Example** `equalCI ("Fu\195\159", "FUSS") andalso equalCI ("\206\163", "\207\130")`

### <a name="val-equivclass"></a>`equivClass`

```sml
val equivClass : int -> int list
```

`equivClass c` is the sorted list of code points sharing simple case
folding with `c`, or `[c]` when `c` has no case variants.

Uses CaseFolding.txt statuses C and S.

**Law** `List.all (fn x => foldCodePoint x = foldCodePoint c) (equivClass c)` (for every `c : int`)

**Example** `equivClass 0x4B = [0x4B, 0x6B, 0x212A] andalso equivClass 0x30 = [0x30]`

### <a name="val-hascasevariants"></a>`hasCaseVariants`

```sml
val hasCaseVariants : int -> bool
```

`hasCaseVariants c` is `true` iff `c` belongs to a non-trivial simple
case-folding equivalence class.

**Example** `hasCaseVariants 0x41 andalso not (hasCaseVariants 0x30)`

### <a name="val-expandcaseranges"></a>`expandCaseRanges`

```sml
val expandCaseRanges : (int * int) list -> (int * int) list
```

`expandCaseRanges rs` normalizes inclusive `(lo, hi)` code-point ranges and
closes them under [`equivClass`](#val-equivclass).

**Example** `expandCaseRanges [(0x41, 0x41)] = [(0x41, 0x41), (0x61, 0x61)]`

---

<sub>Generated by runedoc from lib/unicode/case\_fold\_sig.sml; do not edit.</sub>
