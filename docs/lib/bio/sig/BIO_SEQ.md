# signature BIO_SEQ

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_SEQ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_seq\_sig.sml](../../../../lib/bio/bio_seq_sig.sml) |

## Synopsis

```sml
signature BIO_SEQ
structure BioSeq :> BIO_SEQ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioSeq`](../str/BioSeq.md) |  | [lib/bio/bio\_seq.sml](../../../../lib/bio/bio_seq.sml) |

Immutable biological sequences, IUPAC DNA/RNA/Protein alphabets, compact
2-bit DNA and 4-bit BAM encodings, Phred quality vectors, all 33 NCBI
genetic code tables, ORF finding, and k-mer / ntHash / minimizer / syncmer
extraction.

## Contents

[Types](#types) &middot;
[Sequence Construction &amp; Conversion](#sequence-construction--conversion) &middot;
[IUPAC, Complement, Transcription &amp; Translation](#iupac-complement-transcription--translation) &middot;
[Compact 2-Bit DNA &amp; 4-Bit BAM Packing](#compact-2-bit-dna--4-bit-bam-packing) &middot;
[Phred Quality Scores](#phred-quality-scores) &middot;
[K-mers, ntHash, Minimizers &amp; Syncmers](#k-mers-nthash-minimizers--syncmers)

## Interface

<pre>
signature BIO_SEQ =
sig
  datatype <a href="#type-alphabet">alphabet</a> =
      <a href="#con-dna">Dna</a>
    | <a href="#con-rna">Rna</a>
    | <a href="#con-protein">Protein</a>
    | <a href="#con-custom">Custom</a>
  datatype <a href="#type-qual_encoding">qual_encoding</a> =
      <a href="#con-phred33">Phred33</a>
    | <a href="#con-phred64">Phred64</a>
    | <a href="#con-solexa64">Solexa64</a>
  type <a href="#type-seq">seq</a>
  type <a href="#type-dna2bit">dna2bit</a>
  type <a href="#type-qual">qual</a>
  type <a href="#type-genetic_code">genetic_code</a>
  type <a href="#type-orf">orf</a> = {
    <a href="#fld-orf.frame">frame</a> : int,
    <a href="#fld-orf.span">span</a> : BioCoord.span,
    <a href="#fld-orf.strand">strand</a> : BioCoord.strand,
    <a href="#fld-orf.protein">protein</a> : seq,
    <a href="#fld-orf.hasstop">hasStop</a> : bool
  }
  type <a href="#type-kmer_hit">kmer_hit</a> = {
    <a href="#fld-kmer_hit.pos">pos</a> : int,
    <a href="#fld-kmer_hit.hash">hash</a> : Word64.word,
    <a href="#fld-kmer_hit.code">code</a> : Word64.word,
    <a href="#fld-kmer_hit.isreverse">isReverse</a> : bool
  }
  type <a href="#type-composition">composition</a> = {
    <a href="#fld-composition.length">length</a> : int,
    <a href="#fld-composition.counts">counts</a> : (char * int) list,
    <a href="#fld-composition.gccontent">gcContent</a> : real,
    <a href="#fld-composition.nfraction">nFraction</a> : real,
    <a href="#fld-composition.cpgobservedexpected">cpgObservedExpected</a> : real
  }
  val <a href="#val-fromstring">fromString</a> : alphabet -&gt; string -&gt; seq
  val <a href="#val-frombytes">fromBytes</a> : alphabet -&gt; Word8Vector.vector -&gt; seq
  val <a href="#val-fromstringlenient">fromStringLenient</a> : alphabet -&gt; string -&gt; seq
  val <a href="#val-alphabetof">alphabetOf</a> : seq -&gt; alphabet
  val <a href="#val-length">length</a> : seq -&gt; int
  val <a href="#val-sub">sub</a> : seq * int -&gt; char
  val <a href="#val-slice">slice</a> : seq * int * int -&gt; seq
  val <a href="#val-concat">concat</a> : alphabet * seq list -&gt; seq
  val <a href="#val-tostring">toString</a> : seq -&gt; string
  val <a href="#val-tobytes">toBytes</a> : seq -&gt; Word8Vector.vector
  val <a href="#val-iupacmatches">iupacMatches</a> : char * char -&gt; bool
  val <a href="#val-complement">complement</a> : seq -&gt; seq
  val <a href="#val-reversecomplement">reverseComplement</a> : seq -&gt; seq
  val <a href="#val-transcribe">transcribe</a> : seq -&gt; seq
  val <a href="#val-backtranscribe">backTranscribe</a> : seq -&gt; seq
  val <a href="#val-geneticcode">geneticCode</a> : int -&gt; genetic_code
  val <a href="#val-standardcode">standardCode</a> : genetic_code
  val <a href="#val-geneticcodeinfo">geneticCodeInfo</a> : genetic_code -&gt; {<a href="#fld-geneticcodeinfo.id">id</a> : int, <a href="#fld-geneticcodeinfo.name">name</a> : string}
  val <a href="#val-translate">translate</a> : {<a href="#fld-translate.code">code</a> : genetic_code, <a href="#fld-translate.tostop">toStop</a> : bool, <a href="#fld-translate.cds">cds</a> : bool} -&gt; seq -&gt; seq
  val <a href="#val-findorfs">findOrfs</a> : {
    <a href="#fld-findorfs.code">code</a> : genetic_code,
    <a href="#fld-findorfs.minaminoacids">minAminoAcids</a> : int,
    <a href="#fld-findorfs.bothstrands">bothStrands</a> : bool,
    <a href="#fld-findorfs.requirestart">requireStart</a> : bool
  } -&gt; seq -&gt; orf list
  val <a href="#val-composition">composition</a> : seq -&gt; composition
  val <a href="#val-packdna2bit">packDna2Bit</a> : seq -&gt; dna2bit
  val <a href="#val-unpackdna2bit">unpackDna2Bit</a> : dna2bit -&gt; seq
  val <a href="#val-dna2bitlength">dna2BitLength</a> : dna2bit -&gt; int
  val <a href="#val-packbam4bit">packBam4Bit</a> : seq -&gt; Word8Vector.vector
  val <a href="#val-unpackbam4bit">unpackBam4Bit</a> : Word8Vector.vector * int -&gt; seq
  val <a href="#val-qualfromstring">qualFromString</a> : qual_encoding -&gt; string -&gt; qual
  val <a href="#val-qualfromphred">qualFromPhred</a> : Word8Vector.vector -&gt; qual
  val <a href="#val-qualtostring">qualToString</a> : qual_encoding -&gt; qual -&gt; string
  val <a href="#val-qualtophred">qualToPhred</a> : qual -&gt; Word8Vector.vector
  val <a href="#val-quallength">qualLength</a> : qual -&gt; int
  val <a href="#val-phredtoerrorprob">phredToErrorProb</a> : int -&gt; real
  val <a href="#val-errorprobtophred">errorProbToPhred</a> : real -&gt; int
  val <a href="#val-meanqual">meanQual</a> : qual -&gt; real
  val <a href="#val-expectederrors">expectedErrors</a> : qual -&gt; real
  val <a href="#val-trimmott">trimMott</a> : {<a href="#fld-trimmott.cutoff">cutoff</a> : int} -&gt; qual -&gt; int * int
  val <a href="#val-kmers">kmers</a> : {<a href="#fld-kmers.k">k</a> : int, <a href="#fld-kmers.canonical">canonical</a> : bool} -&gt; seq -&gt; kmer_hit vector
  val <a href="#val-nthash">ntHash</a> : {<a href="#fld-nthash.k">k</a> : int, <a href="#fld-nthash.canonical">canonical</a> : bool} -&gt; seq -&gt; kmer_hit vector
  val <a href="#val-minimizers">minimizers</a> : {<a href="#fld-minimizers.k">k</a> : int, <a href="#fld-minimizers.w">w</a> : int, <a href="#fld-minimizers.canonical">canonical</a> : bool} -&gt; seq -&gt; kmer_hit vector
  val <a href="#val-opensyncmers">openSyncmers</a> : {<a href="#fld-opensyncmers.k">k</a> : int, <a href="#fld-opensyncmers.s">s</a> : int, <a href="#fld-opensyncmers.t">t</a> : int, <a href="#fld-opensyncmers.canonical">canonical</a> : bool} -&gt; seq -&gt; kmer_hit vector
end
</pre>

## Types

### <a name="type-alphabet"></a>`alphabet`

```sml
datatype alphabet =
    Dna
  | Rna
  | Protein
  | Custom
```

Biological sequence alphabet classification.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dna"></a>`Dna` |  | IUPAC DNA alphabet (`A,C,G,T,R,Y,S,W,K,M,B,D,H,V,N,-,.`). |
| <a name="con-rna"></a>`Rna` |  | IUPAC RNA alphabet (`A,C,G,U,R,Y,S,W,K,M,B,D,H,V,N,-,.`). |
| <a name="con-protein"></a>`Protein` |  | Extended IUPAC protein alphabet (`20` standard + `B,Z,J,U,O,X,*,-,.`). |
| <a name="con-custom"></a>`Custom` |  | Unconstrained printable ASCII symbol sequence. |

### <a name="type-qual_encoding"></a>`qual_encoding`

```sml
datatype qual_encoding =
    Phred33
  | Phred64
  | Solexa64
```

Quality score ASCII offset convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-phred33"></a>`Phred33` |  | Sanger / Illumina 1.8+ `Q + 33` (`!`..`~`). |
| <a name="con-phred64"></a>`Phred64` |  | Legacy Illumina 1.3-1.7 `Q + 64` (`@`..`~`). |
| <a name="con-solexa64"></a>`Solexa64` |  | Legacy Solexa log-odds quality encoding (`;`..`~`). |

### <a name="type-seq"></a>`seq`

```sml
type seq
```

An immutable unboxed byte-backed biological sequence tagged with its alphabet.

### <a name="type-dna2bit"></a>`dna2bit`

```sml
type dna2bit
```

Compact 2-bit packed unambiguous DNA sequence (`A=0, C=1, G=2, T=3`, 4 bases/byte).

### <a name="type-qual"></a>`qual`

```sml
type qual
```

Immutable Phred quality vector storing raw numeric quality scores `0..93`.

### <a name="type-genetic_code"></a>`genetic_code`

```sml
type genetic_code
```

NCBI genetic code translation table descriptor (`id` in `1..33`, e.g., `1` Standard, `2` Vertebrate Mitochondrial, `11` Bacterial).

### <a name="type-orf"></a>`orf`

```sml
type orf = {
  frame : int,
  span : BioCoord.span,
  strand : BioCoord.strand,
  protein : seq,
  hasStop : bool
}
```

Open reading frame discovered by [`findOrfs`](#val-findorfs).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orf.frame"></a>`frame` | `int` | Reading frame: `+1, +2, +3, ~1, ~2, ~3`. |
| <a name="fld-orf.span"></a>`span` | `BioCoord.span` | 0-based half-open nucleotide span on the forward reference strand. |
| <a name="fld-orf.strand"></a>`strand` | `BioCoord.strand` |  |
| <a name="fld-orf.protein"></a>`protein` | `seq` | Translated amino-acid sequence. |
| <a name="fld-orf.hasstop"></a>`hasStop` | `bool` | `true` if terminated by an in-frame stop codon. |

### <a name="type-kmer_hit"></a>`kmer_hit`

```sml
type kmer_hit = {
  pos : int,
  hash : Word64.word,
  code : Word64.word,
  isReverse : bool
}
```

Canonical or strand-specific k-mer extracted with its 0-based start position.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmer_hit.pos"></a>`pos` | `int` | 0-based start offset in the source sequence. |
| <a name="fld-kmer_hit.hash"></a>`hash` | `Word64.word` | 64-bit hash (2-bit code or ntHash value). |
| <a name="fld-kmer_hit.code"></a>`code` | `Word64.word` | Packed 2-bit k-mer value (for `k <= 32`). |
| <a name="fld-kmer_hit.isreverse"></a>`isReverse` | `bool` | `true` if the canonical representative came from the reverse complement. |

### <a name="type-composition"></a>`composition`

```sml
type composition = {
  length : int,
  counts : (char * int) list,
  gcContent : real,
  nFraction : real,
  cpgObservedExpected : real
}
```

Base/residue composition summary of a sequence.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-composition.length"></a>`length` | `int` |  |
| <a name="fld-composition.counts"></a>`counts` | `(char * int) list` |  |
| <a name="fld-composition.gccontent"></a>`gcContent` | `real` |  |
| <a name="fld-composition.nfraction"></a>`nFraction` | `real` |  |
| <a name="fld-composition.cpgobservedexpected"></a>`cpgObservedExpected` | `real` |  |

## Sequence Construction &amp; Conversion

### <a name="val-fromstring"></a>`fromString`

```sml
val fromString : alphabet -> string -> seq
```

`fromString alpha s` validates and constructs an uppercase canonical [`seq`](#type-seq) under `alpha`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if `s` contains symbols outside `alpha`.

### <a name="val-frombytes"></a>`fromBytes`

```sml
val fromBytes : alphabet -> Word8Vector.vector -> seq
```

`fromBytes alpha bv` validates and constructs a [`seq`](#type-seq) directly from raw ASCII bytes `bv`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` on invalid symbols.

### <a name="val-fromstringlenient"></a>`fromStringLenient`

```sml
val fromStringLenient : alphabet -> string -> seq
```

`fromStringLenient alpha s` strips ASCII whitespace and normalizes case before validating under `alpha`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` on non-whitespace symbols outside `alpha`.

### <a name="val-alphabetof"></a>`alphabetOf`

```sml
val alphabetOf : seq -> alphabet
```

`alphabetOf s` returns the [`alphabet`](#type-alphabet) tag of `s`.

### <a name="val-length"></a>`length`

```sml
val length : seq -> int
```

`length s` returns the number of symbols in `s` in O(1) time.

### <a name="val-sub"></a>`sub`

```sml
val sub : seq * int -> char
```

`sub (s, i)` returns the symbol at 0-based index `i`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if `i < 0` or `i >= length s`.

### <a name="val-slice"></a>`slice`

```sml
val slice : seq * int * int -> seq
```

`slice (s, start, len)` returns the O(1)-copied subsequence of length `len` starting at `start`.

**Raises** [`Subscript`](../../basis/sig/GENERAL.md#exn-subscript) if out of bounds.

### <a name="val-concat"></a>`concat`

```sml
val concat : alphabet * seq list -> seq
```

`concat (alpha, seqs)` concatenates `seqs`, verifying alphabet compatibility with `alpha`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if any sequence alphabet differs from `alpha`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : seq -> string
```

`toString s` returns the ASCII string representation of `s`.

### <a name="val-tobytes"></a>`toBytes`

```sml
val toBytes : seq -> Word8Vector.vector
```

`toBytes s` returns the backing [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector) of `s`.

## IUPAC, Complement, Transcription &amp; Translation

### <a name="val-iupacmatches"></a>`iupacMatches`

```sml
val iupacMatches : char * char -> bool
```

`iupacMatches (a, b)` is `true` iff IUPAC nucleotide codes `a` and `b` share at least one concrete base.

### <a name="val-complement"></a>`complement`

```sml
val complement : seq -> seq
```

`complement s` returns the IUPAC-aware base-wise complement of DNA or RNA sequence `s`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if `s` is not [`Dna`](#con-dna) or [`Rna`](#con-rna).

### <a name="val-reversecomplement"></a>`reverseComplement`

```sml
val reverseComplement : seq -> seq
```

`reverseComplement s` returns the IUPAC-aware reverse complement of DNA or RNA sequence `s`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if `s` is not [`Dna`](#con-dna) or [`Rna`](#con-rna).

### <a name="val-transcribe"></a>`transcribe`

```sml
val transcribe : seq -> seq
```

`transcribe s` converts DNA (`T` \-\> `U`) into an [`Rna`](#con-rna) sequence.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if `s` is not [`Dna`](#con-dna).

### <a name="val-backtranscribe"></a>`backTranscribe`

```sml
val backTranscribe : seq -> seq
```

`backTranscribe s` converts RNA (`U` \-\> `T`) into a [`Dna`](#con-dna) sequence.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if `s` is not [`Rna`](#con-rna).

### <a name="val-geneticcode"></a>`geneticCode`

```sml
val geneticCode : int -> genetic_code
```

`geneticCode id` returns the NCBI genetic code table with numeric identifier `id`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `id` is not a defined NCBI table.

### <a name="val-standardcode"></a>`standardCode`

```sml
val standardCode : genetic_code
```

[`standardCode`](#val-standardcode) is NCBI genetic code table `1` (The Standard Code).

### <a name="val-geneticcodeinfo"></a>`geneticCodeInfo`

```sml
val geneticCodeInfo : genetic_code -> {id : int, name : string}
```

`geneticCodeInfo gc` returns `{id, name}` for `gc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-geneticcodeinfo.id"></a>`id` | `int` |  |
| <a name="fld-geneticcodeinfo.name"></a>`name` | `string` |  |

### <a name="val-translate"></a>`translate`

```sml
val translate : {code : genetic_code, toStop : bool, cds : bool} -> seq -> seq
```

`translate {code, toStop, cds} s` translates DNA or RNA `s` into a [`Protein`](#con-protein) sequence.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` or `Format` if `cds = true` and start/stop/frame checks fail.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-translate.code"></a>`code` | `genetic_code` |  |
| <a name="fld-translate.tostop"></a>`toStop` | `bool` |  |
| <a name="fld-translate.cds"></a>`cds` | `bool` |  |

### <a name="val-findorfs"></a>`findOrfs`

```sml
val findOrfs : {
  code : genetic_code,
  minAminoAcids : int,
  bothStrands : bool,
  requireStart : bool
} -> seq -> orf list
```

`findOrfs {code, minAminoAcids, bothStrands, requireStart} s` discovers open reading frames across 3 or 6 frames.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findorfs.code"></a>`code` | `genetic_code` |  |
| <a name="fld-findorfs.minaminoacids"></a>`minAminoAcids` | `int` |  |
| <a name="fld-findorfs.bothstrands"></a>`bothStrands` | `bool` |  |
| <a name="fld-findorfs.requirestart"></a>`requireStart` | `bool` |  |

### <a name="val-composition"></a>`composition`

```sml
val composition : seq -> composition
```

`composition s` computes per-symbol frequencies, GC fraction, N fraction, and CpG O/E ratio.

## Compact 2-Bit DNA &amp; 4-Bit BAM Packing

### <a name="val-packdna2bit"></a>`packDna2Bit`

```sml
val packDna2Bit : seq -> dna2bit
```

`packDna2Bit s` packs unambiguous `A/C/G/T` DNA into 2 bits per base.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if `s` contains non-ACGT symbols.

### <a name="val-unpackdna2bit"></a>`unpackDna2Bit`

```sml
val unpackDna2Bit : dna2bit -> seq
```

`unpackDna2Bit d` unpacks `d` back into a [`Dna`](#con-dna) sequence.

### <a name="val-dna2bitlength"></a>`dna2BitLength`

```sml
val dna2BitLength : dna2bit -> int
```

`dna2BitLength d` returns the base count of `d`.

### <a name="val-packbam4bit"></a>`packBam4Bit`

```sml
val packBam4Bit : seq -> Word8Vector.vector
```

`packBam4Bit s` encodes a DNA sequence into SAMv1 4-bit big-endian nibbles (`=ACMGRSVTWYHKDBN`).

### <a name="val-unpackbam4bit"></a>`unpackBam4Bit`

```sml
val unpackBam4Bit : Word8Vector.vector * int -> seq
```

`unpackBam4Bit (bytes, baseCount)` decodes `baseCount` SAMv1 4-bit nibbles into a [`Dna`](#con-dna) sequence.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Format` if `bytes` has fewer than `(baseCount + 1) div 2` bytes.

## Phred Quality Scores

### <a name="val-qualfromstring"></a>`qualFromString`

```sml
val qualFromString : qual_encoding -> string -> qual
```

`qualFromString enc s` decodes ASCII quality string `s` under `enc`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if any byte lies outside the valid range for `enc`.

### <a name="val-qualfromphred"></a>`qualFromPhred`

```sml
val qualFromPhred : Word8Vector.vector -> qual
```

`qualFromPhred v` wraps raw numeric Phred scores `0..93`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Alphabet` if any score exceeds `93`.

### <a name="val-qualtostring"></a>`qualToString`

```sml
val qualToString : qual_encoding -> qual -> string
```

`qualToString enc q` formats `q` into an ASCII quality string under `enc`.

### <a name="val-qualtophred"></a>`qualToPhred`

```sml
val qualToPhred : qual -> Word8Vector.vector
```

`qualToPhred q` returns the raw numeric Phred byte vector of `q`.

### <a name="val-quallength"></a>`qualLength`

```sml
val qualLength : qual -> int
```

`qualLength q` returns the number of quality scores in `q`.

### <a name="val-phredtoerrorprob"></a>`phredToErrorProb`

```sml
val phredToErrorProb : int -> real
```

`phredToErrorProb q` returns `10^(-q / 10)` for Phred score `q`.

### <a name="val-errorprobtophred"></a>`errorProbToPhred`

```sml
val errorProbToPhred : real -> int
```

`errorProbToPhred p` converts error probability `p in (0, 1]` to a clamped Phred score `0..93`.

### <a name="val-meanqual"></a>`meanQual`

```sml
val meanQual : qual -> real
```

`meanQual q` computes the Phred-scale mean quality (averaging in error-probability space).

### <a name="val-expectederrors"></a>`expectedErrors`

```sml
val expectedErrors : qual -> real
```

`expectedErrors q` returns the sum of per-base error probabilities across `q`.

### <a name="val-trimmott"></a>`trimMott`

```sml
val trimMott : {cutoff : int} -> qual -> int * int
```

`trimMott {cutoff} q` computes the Mott quality-trimming `[start, stop)` interval used by `bwa`/`cutadapt`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trimmott.cutoff"></a>`cutoff` | `int` |  |

## K-mers, ntHash, Minimizers &amp; Syncmers

### <a name="val-kmers"></a>`kmers`

```sml
val kmers : {k : int, canonical : bool} -> seq -> kmer_hit vector
```

`kmers {k, canonical} s` extracts valid ACGT `k`\-mers (`1 <= k <= 32`), skipping spans containing `N`/ambiguous bases.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `k < 1` or `k > 32`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kmers.k"></a>`k` | `int` |  |
| <a name="fld-kmers.canonical"></a>`canonical` | `bool` |  |

### <a name="val-nthash"></a>`ntHash`

```sml
val ntHash : {k : int, canonical : bool} -> seq -> kmer_hit vector
```

`ntHash {k, canonical} s` computes rolling 64-bit cyclic-polynomial ntHash values for all valid `k`\-mers (`k >= 1`).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `k < 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nthash.k"></a>`k` | `int` |  |
| <a name="fld-nthash.canonical"></a>`canonical` | `bool` |  |

### <a name="val-minimizers"></a>`minimizers`

```sml
val minimizers : {k : int, w : int, canonical : bool} -> seq -> kmer_hit vector
```

`minimizers {k, w, canonical} s` extracts `(w, k)`\-minimizers in O(n) via a monotonic deque over ntHash.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if `k < 1` or `w < 1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimizers.k"></a>`k` | `int` |  |
| <a name="fld-minimizers.w"></a>`w` | `int` |  |
| <a name="fld-minimizers.canonical"></a>`canonical` | `bool` |  |

### <a name="val-opensyncmers"></a>`openSyncmers`

```sml
val openSyncmers : {k : int, s : int, t : int, canonical : bool} -> seq -> kmer_hit vector
```

`openSyncmers {k, s, t, canonical} seq` extracts open `(k, s, t)`\-syncmers (`1 <= s < k`, `0 <= t <= k - s`).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `InvalidArgument` if parameters violate bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opensyncmers.k"></a>`k` | `int` |  |
| <a name="fld-opensyncmers.s"></a>`s` | `int` |  |
| <a name="fld-opensyncmers.t"></a>`t` | `int` |  |
| <a name="fld-opensyncmers.canonical"></a>`canonical` | `bool` |  |

---

<sub>Generated by runedoc from lib/bio/bio\_seq\_sig.sml; do not edit.</sub>
