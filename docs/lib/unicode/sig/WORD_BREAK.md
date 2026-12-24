# signature WORD_BREAK

[Unicode](../README.md) &rsaquo; Text and terminals &rsaquo; **WORD_BREAK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/unicode/word\_break\_sig.sml](../../../../lib/unicode/word_break_sig.sml) |

## Synopsis

```sml
signature WORD_BREAK
structure WordBreak :> WORD_BREAK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`WordBreak`](../str/WordBreak.md) |  | [lib/unicode/word\_break.sml](../../../../lib/unicode/word_break.sml) |

Word boundaries: the words and segments of a string, by the rules of
Unicode Standard Annex \#29.

The default word boundary rules of UAX \#29 identify boundaries around
words, numbers, punctuation, whitespace, and emoji sequences. The rules
are those of the Annex for the version [`version`](#val-version) of Unicode; the test data
of that version (WordBreakTest.txt) passes.

The functions over strings read UTF-8 by [`Utf8.next`](../sig/UTF8.md#val-next): an ill-formed part
of a string is read as a segment of its own.

## Interface

<pre>
signature WORD_BREAK =
sig
  val <a href="#val-version">version</a> : string
  datatype <a href="#type-property">property</a> =
      <a href="#con-other">Other</a>
    | <a href="#con-cr">CR</a>
    | <a href="#con-lf">LF</a>
    | <a href="#con-newline">Newline</a>
    | <a href="#con-extend">Extend</a>
    | <a href="#con-zwj">ZWJ</a>
    | <a href="#con-regional_indicator">Regional_Indicator</a>
    | <a href="#con-format">Format</a>
    | <a href="#con-katakana">Katakana</a>
    | <a href="#con-hebrew_letter">Hebrew_Letter</a>
    | <a href="#con-aletter">ALetter</a>
    | <a href="#con-single_quote">Single_Quote</a>
    | <a href="#con-double_quote">Double_Quote</a>
    | <a href="#con-midnumlet">MidNumLet</a>
    | <a href="#con-midletter">MidLetter</a>
    | <a href="#con-midnum">MidNum</a>
    | <a href="#con-numeric">Numeric</a>
    | <a href="#con-extendnumlet">ExtendNumLet</a>
    | <a href="#con-wsegspace">WSegSpace</a>
  val <a href="#val-property">property</a> : int -&gt; property
  val <a href="#val-next">next</a> : string * int -&gt; int
  val <a href="#val-boundaries">boundaries</a> : string -&gt; int list
  val <a href="#val-segments">segments</a> : string -&gt; string list
  val <a href="#val-words">words</a> : string -&gt; (int * int * string) list
end
</pre>

### <a name="val-version"></a>`version`

```sml
val version : string
```

The version of Unicode whose rules and properties are followed.

**Example** `version = "18.0.0"`

### <a name="type-property"></a>`property`

```sml
datatype property =
    Other
  | CR
  | LF
  | Newline
  | Extend
  | ZWJ
  | Regional_Indicator
  | Format
  | Katakana
  | Hebrew_Letter
  | ALetter
  | Single_Quote
  | Double_Quote
  | MidNumLet
  | MidLetter
  | MidNum
  | Numeric
  | ExtendNumLet
  | WSegSpace
```

The values of the property Word\_Break (UAX \#29 / UAX \#44).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-other"></a>`Other` |  |  |
| <a name="con-cr"></a>`CR` |  |  |
| <a name="con-lf"></a>`LF` |  |  |
| <a name="con-newline"></a>`Newline` |  |  |
| <a name="con-extend"></a>`Extend` |  |  |
| <a name="con-zwj"></a>`ZWJ` |  |  |
| <a name="con-regional_indicator"></a>`Regional_Indicator` |  |  |
| <a name="con-format"></a>`Format` |  |  |
| <a name="con-katakana"></a>`Katakana` |  |  |
| <a name="con-hebrew_letter"></a>`Hebrew_Letter` |  |  |
| <a name="con-aletter"></a>`ALetter` |  |  |
| <a name="con-single_quote"></a>`Single_Quote` |  |  |
| <a name="con-double_quote"></a>`Double_Quote` |  |  |
| <a name="con-midnumlet"></a>`MidNumLet` |  |  |
| <a name="con-midletter"></a>`MidLetter` |  |  |
| <a name="con-midnum"></a>`MidNum` |  |  |
| <a name="con-numeric"></a>`Numeric` |  |  |
| <a name="con-extendnumlet"></a>`ExtendNumLet` |  |  |
| <a name="con-wsegspace"></a>`WSegSpace` |  |  |

### <a name="val-property"></a>`property`

```sml
val property : int -> property
```

`property c` is the Word\_Break property of the code point `c`, and
[`Other`](#con-other) for an integer that is no code point.

**Example** `property 0x41 = ALetter andalso property 0x30 = Numeric`

### <a name="val-next"></a>`next`

```sml
val next : string * int -> int
```

`next (s, i)` is the byte offset just past the word-break segment that
begins at byte `i` of `s`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) unless `0 <= i` and `i < size s`.

**Example** `next ("hello world", 0) = 5`

### <a name="val-boundaries"></a>`boundaries`

```sml
val boundaries : string -> int list
```

`boundaries s` is the sorted list of UAX \#29 word boundary byte offsets
of `s`, including `0` and `size s` when `s` is non-empty.

**Example** `boundaries "a b" = [0, 1, 2, 3] andalso boundaries "" = []`

### <a name="val-segments"></a>`segments`

```sml
val segments : string -> string list
```

`segments s` is the list of all UAX \#29 word-break segments of `s`, in
order.

**Example** `segments "a b" = ["a", " ", "b"]`

### <a name="val-words"></a>`words`

```sml
val words : string -> (int * int * string) list
```

`words s` is the word-content segments of `s` as `(startByte, endByte, text)` triples, filtering out pure whitespace and punctuation.

**Example** `words "Hello, world!" = [(0, 5, "Hello"), (7, 12, "world")]`

---

<sub>Generated by runedoc from lib/unicode/word\_break\_sig.sml; do not edit.</sub>
