# signature SUFFIX_ARRAY

[Suffix](../README.md) &rsaquo; Data structures, binary, and I/O &rsaquo; **SUFFIX_ARRAY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/suffix/suffix\_array\_sig.sml](../../../../lib/suffix/suffix_array_sig.sml) |

## Synopsis

```sml
signature SUFFIX_ARRAY
structure SuffixArray :> SUFFIX_ARRAY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SuffixArray`](../str/SuffixArray.md) | Linear-time O(n) SA-IS suffix array construction, Kasai O(n) LCP array, and Burrows-Wheeler Transform with LF-mapping inversion. | [lib/suffix/suffix\_array.sml](../../../../lib/suffix/suffix_array.sml) |

Linear-time O(n) SA-IS suffix array construction, Kasai O(n) LCP array,
and Burrows-Wheeler Transform shared by `lib/bio` (`BioFmIndex`) and
`lib/nlp` (`NlpTrie`).

**Equivalents** Nong-Zhang-Chan SA-IS (`libdivsufsort`), Kasai et al. LCP,
Rust `suffix` / `bio::data_structures::suffix_array`.

## Interface

<pre>
signature SUFFIX_ARRAY =
sig
  type <a href="#type-t">t</a>
  val <a href="#val-buildint">buildInt</a> : int vector -&gt; t
  val <a href="#val-buildbytes">buildBytes</a> : Word8Vector.vector -&gt; t
  val <a href="#val-buildstring">buildString</a> : string -&gt; t
  val <a href="#val-buildutf8">buildUtf8</a> : string -&gt; t
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-sa">sa</a> : t -&gt; int vector
  val <a href="#val-lcp">lcp</a> : t -&gt; int vector
  val <a href="#val-rank">rank</a> : t -&gt; int vector
  val <a href="#val-suffixarraybytes">suffixArrayBytes</a> : Word8Vector.vector -&gt; int vector
  val <a href="#val-lcparraybytes">lcpArrayBytes</a> : Word8Vector.vector * int vector -&gt; int vector
  val <a href="#val-bwt">bwt</a> : Word8Vector.vector -&gt; {<a href="#fld-bwt.bwt">bwt</a> : Word8Vector.vector, <a href="#fld-bwt.primaryindex">primaryIndex</a> : int}
  val <a href="#val-invertbwt">invertBwt</a> : {<a href="#fld-invertbwt.bwt">bwt</a> : Word8Vector.vector, <a href="#fld-invertbwt.primaryindex">primaryIndex</a> : int} -&gt; Word8Vector.vector
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable suffix array and Kasai LCP index over an indexed sequence.

### <a name="val-buildint"></a>`buildInt`

```sml
val buildInt : int vector -> t
```

`buildInt syms` computes the 0-based suffix array and Kasai LCP array of `syms` in O(n) time via SA-IS with coordinate compression.

**Complexity** O(n) time and space for bounded alphabets; O(n log n) when coordinate compression sorts an arbitrary integer alphabet.

### <a name="val-buildbytes"></a>`buildBytes`

```sml
val buildBytes : Word8Vector.vector -> t
```

`buildBytes bytes` builds a byte-level suffix array and LCP index over `bytes` in O(n) time.

### <a name="val-buildstring"></a>`buildString`

```sml
val buildString : string -> t
```

`buildString s` builds a byte-level suffix array and LCP index over `s` in O(n) time.

### <a name="val-buildutf8"></a>`buildUtf8`

```sml
val buildUtf8 : string -> t
```

`buildUtf8 s` builds a Unicode-scalar suffix array and LCP index over `s`.

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length idx` returns the number of symbols in the indexed sequence.

### <a name="val-sa"></a>`sa`

```sml
val sa : t -> int vector
```

`sa idx` returns the 0-based suffix array `SA` of length `length idx`.

### <a name="val-lcp"></a>`lcp`

```sml
val lcp : t -> int vector
```

`lcp idx` returns Kasai's LCP array where `lcp[0] = 0` and `lcp[i] = lcp(SA[i-1], SA[i])`.

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int vector
```

`rank idx` returns the inverse suffix array `ISA` satisfying `rank[SA[i]] = i`.

### <a name="val-suffixarraybytes"></a>`suffixArrayBytes`

```sml
val suffixArrayBytes : Word8Vector.vector -> int vector
```

`suffixArrayBytes bytes` computes only the 0-based suffix array of `bytes` in O(n) time without allocating an LCP array.

### <a name="val-lcparraybytes"></a>`lcpArrayBytes`

```sml
val lcpArrayBytes : Word8Vector.vector * int vector -> int vector
```

`lcpArrayBytes (bytes, sa)` computes Kasai's LCP array for `(bytes, sa)` in O(n) time, assuming `sa` is the suffix array of `bytes`.

**Raises** [`Size`](../../basis/sig/GENERAL.md#exn-size) if `Word8Vector.length bytes <> Vector.length sa`.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `sa` is not a valid permutation of `0 .. Word8Vector.length bytes - 1`.

### <a name="val-bwt"></a>`bwt`

```sml
val bwt : Word8Vector.vector -> {bwt : Word8Vector.vector, primaryIndex : int}
```

`bwt bytes` computes the Burrows-Wheeler Transform and primary index of `bytes` in O(n) time.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bwt.bwt"></a>`bwt` | `Word8Vector.vector` |  |
| <a name="fld-bwt.primaryindex"></a>`primaryIndex` | `int` |  |

### <a name="val-invertbwt"></a>`invertBwt`

```sml
val invertBwt : {bwt : Word8Vector.vector, primaryIndex : int} -> Word8Vector.vector
```

`invertBwt {bwt, primaryIndex}` reconstructs the original byte vector in O(n) time via LF-mapping.

**Raises** [`Domain`](../../basis/sig/GENERAL.md#exn-domain) if `primaryIndex` is out of bounds (`primaryIndex <> 0` for empty `bwt`, or `primaryIndex < 0` or `primaryIndex >= Word8Vector.length bwt` for non-empty `bwt`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invertbwt.bwt"></a>`bwt` | `Word8Vector.vector` |  |
| <a name="fld-invertbwt.primaryindex"></a>`primaryIndex` | `int` |  |

---

<sub>Generated by runedoc from lib/suffix/suffix\_array\_sig.sml; do not edit.</sub>
