# structure BioSeq

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **BioSeq**

|  |  |
| --- | --- |
| Signature | [`BIO_SEQ`](../sig/BIO_SEQ.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/bio/bio\_seq.sml](../../../../lib/bio/bio_seq.sml) |

## Synopsis

```sml
structure BioSeq :> BIO_SEQ
```

## Members

What each means is on [`BIO_SEQ`](../sig/BIO_SEQ.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`alphabet`](../sig/BIO_SEQ.md#type-alphabet) | `Dna` &#124; `Rna` &#124; `Protein` &#124; `Custom` |
| type | [`composition`](../sig/BIO_SEQ.md#type-composition) | `{counts : (char * int) list, cpgObservedExpected : real, gcContent : real, length : int, nFraction : real}` |
| type | [`dna2bit`](../sig/BIO_SEQ.md#type-dna2bit) | *a type of its own* |
| type | [`genetic_code`](../sig/BIO_SEQ.md#type-genetic_code) | *a type of its own* |
| type | [`kmer_hit`](../sig/BIO_SEQ.md#type-kmer_hit) | `{code : Word64.word, hash : Word64.word, isReverse : bool, pos : int}` |
| type | [`orf`](../sig/BIO_SEQ.md#type-orf) | `{frame : int, hasStop : bool, protein : seq, span : BioCoord.span, strand : BioCoord.strand}` |
| type | [`qual`](../sig/BIO_SEQ.md#type-qual) | *a type of its own* |
| datatype | [`qual_encoding`](../sig/BIO_SEQ.md#type-qual_encoding) | `Phred33` &#124; `Phred64` &#124; `Solexa64` |
| type | [`seq`](../sig/BIO_SEQ.md#type-seq) | *a type of its own* |
| val | [`alphabetOf`](../sig/BIO_SEQ.md#val-alphabetof) | `seq -> alphabet` |
| val | [`backTranscribe`](../sig/BIO_SEQ.md#val-backtranscribe) | `seq -> seq` |
| val | [`complement`](../sig/BIO_SEQ.md#val-complement) | `seq -> seq` |
| val | [`composition`](../sig/BIO_SEQ.md#val-composition) | `seq -> composition` |
| val | [`concat`](../sig/BIO_SEQ.md#val-concat) | `alphabet * seq list -> seq` |
| val | [`dna2BitLength`](../sig/BIO_SEQ.md#val-dna2bitlength) | `dna2bit -> int` |
| val | [`errorProbToPhred`](../sig/BIO_SEQ.md#val-errorprobtophred) | `real -> int` |
| val | [`expectedErrors`](../sig/BIO_SEQ.md#val-expectederrors) | `qual -> real` |
| val | [`findOrfs`](../sig/BIO_SEQ.md#val-findorfs) | `{bothStrands : bool, code : genetic_code, minAminoAcids : int, requireStart : bool} -> seq -> orf list` |
| val | [`fromBytes`](../sig/BIO_SEQ.md#val-frombytes) | `alphabet -> Word8Vector.vector -> seq` |
| val | [`fromString`](../sig/BIO_SEQ.md#val-fromstring) | `alphabet -> string -> seq` |
| val | [`fromStringLenient`](../sig/BIO_SEQ.md#val-fromstringlenient) | `alphabet -> string -> seq` |
| val | [`geneticCode`](../sig/BIO_SEQ.md#val-geneticcode) | `int -> genetic_code` |
| val | [`geneticCodeInfo`](../sig/BIO_SEQ.md#val-geneticcodeinfo) | `genetic_code -> {id : int, name : string}` |
| val | [`iupacMatches`](../sig/BIO_SEQ.md#val-iupacmatches) | `char * char -> bool` |
| val | [`kmers`](../sig/BIO_SEQ.md#val-kmers) | `{canonical : bool, k : int} -> seq -> kmer_hit vector` |
| val | [`length`](../sig/BIO_SEQ.md#val-length) | `seq -> int` |
| val | [`meanQual`](../sig/BIO_SEQ.md#val-meanqual) | `qual -> real` |
| val | [`minimizers`](../sig/BIO_SEQ.md#val-minimizers) | `{canonical : bool, k : int, w : int} -> seq -> kmer_hit vector` |
| val | [`ntHash`](../sig/BIO_SEQ.md#val-nthash) | `{canonical : bool, k : int} -> seq -> kmer_hit vector` |
| val | [`openSyncmers`](../sig/BIO_SEQ.md#val-opensyncmers) | `{canonical : bool, k : int, s : int, t : int} -> seq -> kmer_hit vector` |
| val | [`packBam4Bit`](../sig/BIO_SEQ.md#val-packbam4bit) | `seq -> Word8Vector.vector` |
| val | [`packDna2Bit`](../sig/BIO_SEQ.md#val-packdna2bit) | `seq -> dna2bit` |
| val | [`phredToErrorProb`](../sig/BIO_SEQ.md#val-phredtoerrorprob) | `int -> real` |
| val | [`qualFromPhred`](../sig/BIO_SEQ.md#val-qualfromphred) | `Word8Vector.vector -> qual` |
| val | [`qualFromString`](../sig/BIO_SEQ.md#val-qualfromstring) | `qual_encoding -> string -> qual` |
| val | [`qualLength`](../sig/BIO_SEQ.md#val-quallength) | `qual -> int` |
| val | [`qualToPhred`](../sig/BIO_SEQ.md#val-qualtophred) | `qual -> Word8Vector.vector` |
| val | [`qualToString`](../sig/BIO_SEQ.md#val-qualtostring) | `qual_encoding -> qual -> string` |
| val | [`reverseComplement`](../sig/BIO_SEQ.md#val-reversecomplement) | `seq -> seq` |
| val | [`slice`](../sig/BIO_SEQ.md#val-slice) | `seq * int * int -> seq` |
| val | [`standardCode`](../sig/BIO_SEQ.md#val-standardcode) | `genetic_code` |
| val | [`sub`](../sig/BIO_SEQ.md#val-sub) | `seq * int -> char` |
| val | [`toBytes`](../sig/BIO_SEQ.md#val-tobytes) | `seq -> Word8Vector.vector` |
| val | [`toString`](../sig/BIO_SEQ.md#val-tostring) | `seq -> string` |
| val | [`transcribe`](../sig/BIO_SEQ.md#val-transcribe) | `seq -> seq` |
| val | [`translate`](../sig/BIO_SEQ.md#val-translate) | `{cds : bool, code : genetic_code, toStop : bool} -> seq -> seq` |
| val | [`trimMott`](../sig/BIO_SEQ.md#val-trimmott) | `{cutoff : int} -> qual -> int * int` |
| val | [`unpackBam4Bit`](../sig/BIO_SEQ.md#val-unpackbam4bit) | `Word8Vector.vector * int -> seq` |
| val | [`unpackDna2Bit`](../sig/BIO_SEQ.md#val-unpackdna2bit) | `dna2bit -> seq` |

---

<sub>Generated by runedoc from lib/bio/bio\_seq.sml; do not edit.</sub>
