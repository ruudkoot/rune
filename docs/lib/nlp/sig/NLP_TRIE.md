# signature NLP_TRIE

[Natural Language Processing](../README.md) &rsaquo; Machine learning, NLP, and vision &rsaquo; **NLP_TRIE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/nlp/nlp\_trie\_sig.sml](../../../../lib/nlp/nlp_trie_sig.sml) |

## Synopsis

```sml
signature NLP_TRIE
structure NlpTrie :> NLP_TRIE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NlpTrie`](../str/NlpTrie.md) | Compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and linear-time SA-IS suffix array with Kasai LCP (docs/plans/lib/nlp.md, M3). | [lib/nlp/nlp\_trie.sml](../../../../lib/nlp/nlp_trie.sml) |

Compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and
linear-time SA-IS suffix array with Kasai LCP.

## Interface

<pre>
signature NLP_TRIE =
sig
  structure <a href="#str-datrie">DaTrie</a> : sig
    type <a href="#type-datrie.t">t</a>
    val <a href="#val-datrie.build">build</a> : (string * int) list -&gt; t
    val <a href="#val-datrie.size">size</a> : t -&gt; int
    val <a href="#val-datrie.lookup">lookup</a> : t * string -&gt; int option
    val <a href="#val-datrie.commonprefixsearch">commonPrefixSearch</a> : t * string * int -&gt; (int * int) list
    val <a href="#val-datrie.serialize">serialize</a> : t -&gt; Word8Vector.vector
    val <a href="#val-datrie.deserialize">deserialize</a> : NlpLimits.t -&gt; Word8Vector.vector -&gt; t
  end
  structure <a href="#str-ahocorasick">AhoCorasick</a> : sig
    type <a href="#type-ahocorasick.t">t</a>
    type <a href="#type-ahocorasick.match_item">match_item</a> = {
      <a href="#fld-ahocorasick.match_item.patternid">patternId</a> : int,
      <a href="#fld-ahocorasick.match_item.startbyte">startByte</a> : int,
      <a href="#fld-ahocorasick.match_item.endbyte">endByte</a> : int
    }
    val <a href="#val-ahocorasick.build">build</a> : string list -&gt; t
    val <a href="#val-ahocorasick.buildwithids">buildWithIds</a> : (string * int) list -&gt; t
    val <a href="#val-ahocorasick.patterncount">patternCount</a> : t -&gt; int
    val <a href="#val-ahocorasick.searchall">searchAll</a> : t * string -&gt; match_item list
    val <a href="#val-ahocorasick.searchleftmostlongest">searchLeftmostLongest</a> : t * string -&gt; match_item list
  end
  structure <a href="#str-suffixarray">SuffixArray</a> : sig
    type <a href="#type-suffixarray.t">t</a>
    val <a href="#val-suffixarray.build">build</a> : int vector -&gt; t
    val <a href="#val-suffixarray.fromstring">fromString</a> : string -&gt; t
    val <a href="#val-suffixarray.fromutf8">fromUtf8</a> : string -&gt; t
    val <a href="#val-suffixarray.length">length</a> : t -&gt; int
    val <a href="#val-suffixarray.sa">sa</a> : t -&gt; int vector
    val <a href="#val-suffixarray.lcp">lcp</a> : t -&gt; int vector
    val <a href="#val-suffixarray.frequentsubstrings">frequentSubstrings</a> :
      t * {<a href="#fld-suffixarray.frequentsubstrings.minlen">minLen</a> : int, <a href="#fld-suffixarray.frequentsubstrings.maxlen">maxLen</a> : int, <a href="#fld-suffixarray.frequentsubstrings.minfreq">minFreq</a> : int, <a href="#fld-suffixarray.frequentsubstrings.maxresults">maxResults</a> : int}
      -&gt; (int vector * int) list
    val <a href="#val-suffixarray.frequentutf8substrings">frequentUtf8Substrings</a> :
      string * {<a href="#fld-suffixarray.frequentutf8substrings.minlen">minLen</a> : int, <a href="#fld-suffixarray.frequentutf8substrings.maxlen">maxLen</a> : int, <a href="#fld-suffixarray.frequentutf8substrings.minfreq">minFreq</a> : int, <a href="#fld-suffixarray.frequentutf8substrings.maxresults">maxResults</a> : int}
      -&gt; (string * int) list
  end
end
</pre>

### <a name="str-datrie"></a>`DaTrie`

Compressed Double-Array Trie mapping byte strings to non-negative integers.

#### <a name="type-datrie.t"></a>`t`

```sml
type t
```

Immutable Double-Array Trie.

#### <a name="val-datrie.build"></a>`build`

```sml
val build : (string * int) list -> t
```

`build pairs` constructs a compressed Double-Array Trie from `(key, value)` pairs.

Duplicate keys keep the last value. Raises [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any
value is negative.

**Example** `NlpTrie.DaTrie.lookup (NlpTrie.DaTrie.build [("he", 1), ("her", 2)], "her") = SOME 2`

#### <a name="val-datrie.size"></a>`size`

```sml
val size : t -> int
```

`size trie` returns the number of keys stored in `trie`.

**Example** `NlpTrie.DaTrie.size (NlpTrie.DaTrie.build [("a", 0), ("b", 1), ("a", 2)]) = 2`

#### <a name="val-datrie.lookup"></a>`lookup`

```sml
val lookup : t * string -> int option
```

`lookup (trie, key)` returns `SOME value` if `key` is in `trie`, or `NONE`.

**Example** `NlpTrie.DaTrie.lookup (NlpTrie.DaTrie.build [("ab", 7)], "a") = NONE`

#### <a name="val-datrie.commonprefixsearch"></a>`commonPrefixSearch`

```sml
val commonPrefixSearch : t * string * int -> (int * int) list
```

`commonPrefixSearch (trie, text, startByte)` returns `(byteLen, value)` for all keys matching prefixes of `text` at `startByte`.

Results are ordered by ascending `byteLen`. Raises [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `startByte < 0` or `startByte > String.size text`.

**Example** `NlpTrie.DaTrie.commonPrefixSearch (NlpTrie.DaTrie.build [("a", 1), ("ab", 2)], "abc", 0) = [(1, 1), (2, 2)]`

#### <a name="val-datrie.serialize"></a>`serialize`

```sml
val serialize : t -> Word8Vector.vector
```

`serialize trie` encodes `trie` into a compact portable binary representation.

#### <a name="val-datrie.deserialize"></a>`deserialize`

```sml
val deserialize : NlpLimits.t -> Word8Vector.vector -> t
```

`deserialize limits bytes` decodes and validates a serialized [`DaTrie`](#str-datrie).

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` on corrupted headers, truncated payloads, or
cyclic/out-of-bounds transitions, and `LimitExceeded` if `limits` are exceeded.

### <a name="str-ahocorasick"></a>`AhoCorasick`

Aho-Corasick multi-pattern byte automaton.

#### <a name="type-ahocorasick.t"></a>`t`

```sml
type t
```

Immutable Aho-Corasick automaton.

#### <a name="type-ahocorasick.match_item"></a>`match_item`

```sml
type match_item = {
  patternId : int,
  startByte : int,
  endByte : int
}
```

A pattern match spanning `[startByte, endByte)` in the input text.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ahocorasick.match_item.patternid"></a>`patternId` | `int` |  |
| <a name="fld-ahocorasick.match_item.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-ahocorasick.match_item.endbyte"></a>`endByte` | `int` |  |

#### <a name="val-ahocorasick.build"></a>`build`

```sml
val build : string list -> t
```

`build patterns` compiles `patterns` with sequential 0-based `patternId`s.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any pattern is empty.

**Example** `length (NlpTrie.AhoCorasick.searchAll (NlpTrie.AhoCorasick.build ["he", "she"], "she")) = 2`

#### <a name="val-ahocorasick.buildwithids"></a>`buildWithIds`

```sml
val buildWithIds : (string * int) list -> t
```

`buildWithIds pairs` compiles `(pattern, patternId)` pairs into an automaton.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if any pattern is empty.

#### <a name="val-ahocorasick.patterncount"></a>`patternCount`

```sml
val patternCount : t -> int
```

`patternCount ac` returns the number of patterns compiled into `ac`.

**Example** `NlpTrie.AhoCorasick.patternCount (NlpTrie.AhoCorasick.build ["a", "bc"]) = 2`

#### <a name="val-ahocorasick.searchall"></a>`searchAll`

```sml
val searchAll : t * string -> match_item list
```

`searchAll (ac, text)` finds all overlapping matches in `text` ordered by `(endByte, startByte, patternId)`.

**Example** `map #patternId (NlpTrie.AhoCorasick.searchAll (NlpTrie.AhoCorasick.build ["a", "ab", "b"], "ab")) = [0, 1, 2]`

#### <a name="val-ahocorasick.searchleftmostlongest"></a>`searchLeftmostLongest`

```sml
val searchLeftmostLongest : t * string -> match_item list
```

`searchLeftmostLongest (ac, text)` finds non-overlapping matches preferring earliest start then longest length.

**Example** `map #patternId (NlpTrie.AhoCorasick.searchLeftmostLongest (NlpTrie.AhoCorasick.build ["a", "ab", "b"], "ab")) = [1]`

### <a name="str-suffixarray"></a>`SuffixArray`

Linear-time SA-IS suffix array and Kasai O(n) LCP array.

#### <a name="type-suffixarray.t"></a>`t`

```sml
type t
```

Immutable suffix array and LCP index over a symbol sequence.

#### <a name="val-suffixarray.build"></a>`build`

```sml
val build : int vector -> t
```

`build syms` builds a suffix array and LCP array over `syms` in O(n) time.

**Example** `Vector.sub (NlpTrie.SuffixArray.sa (NlpTrie.SuffixArray.build (Vector.fromList [2, 1, 2])), 0) = 1`

#### <a name="val-suffixarray.fromstring"></a>`fromString`

```sml
val fromString : string -> t
```

`fromString s` builds a byte-level suffix array and LCP array over `s`.

**Example** `Vector.sub (NlpTrie.SuffixArray.sa (NlpTrie.SuffixArray.fromString "banana"), 0) = 5`

#### <a name="val-suffixarray.fromutf8"></a>`fromUtf8`

```sml
val fromUtf8 : string -> t
```

`fromUtf8 s` builds a Unicode-scalar suffix array and LCP array over `s`.

**Example** `NlpTrie.SuffixArray.length (NlpTrie.SuffixArray.fromUtf8 "a\240\159\152\128a") = 3`

#### <a name="val-suffixarray.length"></a>`length`

```sml
val length : t -> int
```

`length idx` returns the length of the indexed sequence.

**Example** `NlpTrie.SuffixArray.length (NlpTrie.SuffixArray.fromString "abc") = 3`

#### <a name="val-suffixarray.sa"></a>`sa`

```sml
val sa : t -> int vector
```

`sa idx` returns the suffix array `SA` of 0-based start offsets.

**Example** `NlpTrie.SuffixArray.sa (NlpTrie.SuffixArray.fromString "abab") = Vector.fromList [2, 0, 3, 1]`

#### <a name="val-suffixarray.lcp"></a>`lcp`

```sml
val lcp : t -> int vector
```

`lcp idx` returns Kasai's longest-common-prefix array with `lcp[0] = 0`.

**Example** `Vector.sub (NlpTrie.SuffixArray.lcp (NlpTrie.SuffixArray.fromString "abab"), 1) = 2`

#### <a name="val-suffixarray.frequentsubstrings"></a>`frequentSubstrings`

```sml
val frequentSubstrings :
  t * {minLen : int, maxLen : int, minFreq : int, maxResults : int}
  -> (int vector * int) list
```

`frequentSubstrings (idx, opts)` extracts repeated right-maximal symbol substrings for SentencePiece seeding.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `minLen < 1`, `maxLen < minLen`, `minFreq < 1`, or `maxResults < 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-suffixarray.frequentsubstrings.minlen"></a>`minLen` | `int` |  |
| <a name="fld-suffixarray.frequentsubstrings.maxlen"></a>`maxLen` | `int` |  |
| <a name="fld-suffixarray.frequentsubstrings.minfreq"></a>`minFreq` | `int` |  |
| <a name="fld-suffixarray.frequentsubstrings.maxresults"></a>`maxResults` | `int` |  |

#### <a name="val-suffixarray.frequentutf8substrings"></a>`frequentUtf8Substrings`

```sml
val frequentUtf8Substrings :
  string * {minLen : int, maxLen : int, minFreq : int, maxResults : int}
  -> (string * int) list
```

`frequentUtf8Substrings (s, opts)` extracts repeated valid UTF-8 substrings and frequencies from `s`.

**Raises** [`NlpError.Error`](../sig/NLP_ERROR.md#exn-error) with `Format` if `opts` bounds are invalid.

**Example** `case NlpTrie.SuffixArray.frequentUtf8Substrings ("abab", {minLen = 2, maxLen = 2, minFreq = 2, maxResults = 5}) of [("ab", 2)] => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-suffixarray.frequentutf8substrings.minlen"></a>`minLen` | `int` |  |
| <a name="fld-suffixarray.frequentutf8substrings.maxlen"></a>`maxLen` | `int` |  |
| <a name="fld-suffixarray.frequentutf8substrings.minfreq"></a>`minFreq` | `int` |  |
| <a name="fld-suffixarray.frequentutf8substrings.maxresults"></a>`maxResults` | `int` |  |

## See also

[`NLP_LIMITS`](../sig/NLP_LIMITS.md), [`NLP_ERROR`](../sig/NLP_ERROR.md)

---

<sub>Generated by runedoc from lib/nlp/nlp\_trie\_sig.sml; do not edit.</sub>
