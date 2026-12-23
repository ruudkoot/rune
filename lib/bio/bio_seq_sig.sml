(* Immutable biological sequences, IUPAC DNA/RNA/Protein alphabets, compact
   2-bit DNA and 4-bit BAM encodings, Phred quality vectors, all 33 NCBI
   genetic code tables, ORF finding, and k-mer / ntHash / minimizer / syncmer
   extraction.

   Area: Science and engineering *)
signature BIO_SEQ =
sig
  (* ---- Types ---- *)

  (* Biological sequence alphabet classification. *)
  datatype alphabet =
      Dna      (* IUPAC DNA alphabet (`A,C,G,T,R,Y,S,W,K,M,B,D,H,V,N,-,.`). *)
    | Rna      (* IUPAC RNA alphabet (`A,C,G,U,R,Y,S,W,K,M,B,D,H,V,N,-,.`). *)
    | Protein  (* Extended IUPAC protein alphabet (`20` standard + `B,Z,J,U,O,X,*,-,.`). *)
    | Custom   (* Unconstrained printable ASCII symbol sequence. *)

  (* Quality score ASCII offset convention. *)
  datatype qual_encoding =
      Phred33  (* Sanger / Illumina 1.8+ `Q + 33` (`!`..`~`). *)
    | Phred64  (* Legacy Illumina 1.3-1.7 `Q + 64` (`@`..`~`). *)
    | Solexa64 (* Legacy Solexa log-odds quality encoding (`;`..`~`). *)

  (* An immutable unboxed byte-backed biological sequence tagged with its alphabet. *)
  type seq

  (* Compact 2-bit packed unambiguous DNA sequence (`A=0, C=1, G=2, T=3`, 4 bases/byte). *)
  type dna2bit

  (* Immutable Phred quality vector storing raw numeric quality scores `0..93`. *)
  type qual

  (* NCBI genetic code translation table descriptor (`id` in `1..33`, e.g., `1` Standard, `2` Vertebrate Mitochondrial, `11` Bacterial). *)
  type genetic_code

  (* Open reading frame discovered by `findOrfs`. *)
  type orf = {
    frame : int,             (* Reading frame: `+1, +2, +3, ~1, ~2, ~3`. *)
    span : BioCoord.span,    (* 0-based half-open nucleotide span on the forward reference strand. *)
    strand : BioCoord.strand,
    protein : seq,           (* Translated amino-acid sequence. *)
    hasStop : bool           (* `true` if terminated by an in-frame stop codon. *)
  }

  (* Canonical or strand-specific k-mer extracted with its 0-based start position. *)
  type kmer_hit = {
    pos : int,               (* 0-based start offset in the source sequence. *)
    hash : Word64.word,      (* 64-bit hash (2-bit code or ntHash value). *)
    code : Word64.word,      (* Packed 2-bit k-mer value (for `k <= 32`). *)
    isReverse : bool         (* `true` if the canonical representative came from the reverse complement. *)
  }

  (* Base/residue composition summary of a sequence. *)
  type composition = {
    length : int,
    counts : (char * int) list,
    gcContent : real,
    nFraction : real,
    cpgObservedExpected : real
  }

  (* ---- Sequence Construction & Conversion ---- *)

  (* `fromString alpha s` validates and constructs an uppercase canonical `seq` under `alpha`.

     Raises: `BioError.BioError` with `Alphabet` if `s` contains symbols outside `alpha`. *)
  val fromString : alphabet -> string -> seq

  (* `fromBytes alpha bv` validates and constructs a `seq` directly from raw ASCII bytes `bv`.

     Raises: `BioError.BioError` with `Alphabet` on invalid symbols. *)
  val fromBytes : alphabet -> Word8Vector.vector -> seq

  (* `fromStringLenient alpha s` strips ASCII whitespace and normalizes case before validating under `alpha`.

     Raises: `BioError.BioError` with `Alphabet` on non-whitespace symbols outside `alpha`. *)
  val fromStringLenient : alphabet -> string -> seq

  (* `alphabetOf s` returns the `alphabet` tag of `s`. *)
  val alphabetOf : seq -> alphabet

  (* `length s` returns the number of symbols in `s` in O(1) time. *)
  val length : seq -> int

  (* `sub (s, i)` returns the symbol at 0-based index `i`.

     Raises: `Subscript` if `i < 0` or `i >= length s`. *)
  val sub : seq * int -> char

  (* `slice (s, start, len)` returns the O(1)-copied subsequence of length `len` starting at `start`.

     Raises: `Subscript` if out of bounds. *)
  val slice : seq * int * int -> seq

  (* `concat (alpha, seqs)` concatenates `seqs`, verifying alphabet compatibility with `alpha`.

     Raises: `BioError.BioError` with `Alphabet` if any sequence alphabet differs from `alpha`. *)
  val concat : alphabet * seq list -> seq

  (* `toString s` returns the ASCII string representation of `s`. *)
  val toString : seq -> string

  (* `toBytes s` returns the backing `Word8Vector.vector` of `s`. *)
  val toBytes : seq -> Word8Vector.vector

  (* ---- IUPAC, Complement, Transcription & Translation ---- *)

  (* `iupacMatches (a, b)` is `true` iff IUPAC nucleotide codes `a` and `b` share at least one concrete base. *)
  val iupacMatches : char * char -> bool

  (* `complement s` returns the IUPAC-aware base-wise complement of DNA or RNA sequence `s`.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Dna` or `Rna`. *)
  val complement : seq -> seq

  (* `reverseComplement s` returns the IUPAC-aware reverse complement of DNA or RNA sequence `s`.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Dna` or `Rna`. *)
  val reverseComplement : seq -> seq

  (* `transcribe s` converts DNA (`T` -> `U`) into an `Rna` sequence.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Dna`. *)
  val transcribe : seq -> seq

  (* `backTranscribe s` converts RNA (`U` -> `T`) into a `Dna` sequence.

     Raises: `BioError.BioError` with `Alphabet` if `s` is not `Rna`. *)
  val backTranscribe : seq -> seq

  (* `geneticCode id` returns the NCBI genetic code table with numeric identifier `id`.

     Raises: `BioError.BioError` with `InvalidArgument` if `id` is not a defined NCBI table. *)
  val geneticCode : int -> genetic_code

  (* `standardCode` is NCBI genetic code table `1` (The Standard Code). *)
  val standardCode : genetic_code

  (* `geneticCodeInfo gc` returns `{id, name}` for `gc`. *)
  val geneticCodeInfo : genetic_code -> {id : int, name : string}

  (* `translate {code, toStop, cds} s` translates DNA or RNA `s` into a `Protein` sequence.

     Raises: `BioError.BioError` with `Alphabet` or `Format` if `cds = true` and start/stop/frame checks fail. *)
  val translate : {code : genetic_code, toStop : bool, cds : bool} -> seq -> seq

  (* `findOrfs {code, minAminoAcids, bothStrands, requireStart} s` discovers open reading frames across 3 or 6 frames. *)
  val findOrfs : {
    code : genetic_code,
    minAminoAcids : int,
    bothStrands : bool,
    requireStart : bool
  } -> seq -> orf list

  (* `composition s` computes per-symbol frequencies, GC fraction, N fraction, and CpG O/E ratio. *)
  val composition : seq -> composition

  (* ---- Compact 2-Bit DNA & 4-Bit BAM Packing ---- *)

  (* `packDna2Bit s` packs unambiguous `A/C/G/T` DNA into 2 bits per base.

     Raises: `BioError.BioError` with `Alphabet` if `s` contains non-ACGT symbols. *)
  val packDna2Bit : seq -> dna2bit

  (* `unpackDna2Bit d` unpacks `d` back into a `Dna` sequence. *)
  val unpackDna2Bit : dna2bit -> seq

  (* `dna2BitLength d` returns the base count of `d`. *)
  val dna2BitLength : dna2bit -> int

  (* `packBam4Bit s` encodes a DNA sequence into SAMv1 4-bit big-endian nibbles (`=ACMGRSVTWYHKDBN`). *)
  val packBam4Bit : seq -> Word8Vector.vector

  (* `unpackBam4Bit (bytes, baseCount)` decodes `baseCount` SAMv1 4-bit nibbles into a `Dna` sequence.

     Raises: `BioError.BioError` with `Format` if `bytes` has fewer than `(baseCount + 1) div 2` bytes. *)
  val unpackBam4Bit : Word8Vector.vector * int -> seq

  (* ---- Phred Quality Scores ---- *)

  (* `qualFromString enc s` decodes ASCII quality string `s` under `enc`.

     Raises: `BioError.BioError` with `Alphabet` if any byte lies outside the valid range for `enc`. *)
  val qualFromString : qual_encoding -> string -> qual

  (* `qualFromPhred v` wraps raw numeric Phred scores `0..93`.

     Raises: `BioError.BioError` with `Alphabet` if any score exceeds `93`. *)
  val qualFromPhred : Word8Vector.vector -> qual

  (* `qualToString enc q` formats `q` into an ASCII quality string under `enc`. *)
  val qualToString : qual_encoding -> qual -> string

  (* `qualToPhred q` returns the raw numeric Phred byte vector of `q`. *)
  val qualToPhred : qual -> Word8Vector.vector

  (* `qualLength q` returns the number of quality scores in `q`. *)
  val qualLength : qual -> int

  (* `phredToErrorProb q` returns `10^(-q / 10)` for Phred score `q`. *)
  val phredToErrorProb : int -> real

  (* `errorProbToPhred p` converts error probability `p in (0, 1]` to a clamped Phred score `0..93`. *)
  val errorProbToPhred : real -> int

  (* `meanQual q` computes the Phred-scale mean quality (averaging in error-probability space). *)
  val meanQual : qual -> real

  (* `expectedErrors q` returns the sum of per-base error probabilities across `q`. *)
  val expectedErrors : qual -> real

  (* `trimMott {cutoff} q` computes the Mott quality-trimming `[start, stop)` interval used by `bwa`/`cutadapt`. *)
  val trimMott : {cutoff : int} -> qual -> int * int

  (* ---- K-mers, ntHash, Minimizers & Syncmers ---- *)

  (* `kmers {k, canonical} s` extracts valid ACGT `k`-mers (`1 <= k <= 32`), skipping spans containing `N`/ambiguous bases.

     Raises: `BioError.BioError` with `InvalidArgument` if `k < 1` or `k > 32`. *)
  val kmers : {k : int, canonical : bool} -> seq -> kmer_hit vector

  (* `ntHash {k, canonical} s` computes rolling 64-bit cyclic-polynomial ntHash values for all valid `k`-mers (`k >= 1`).

     Raises: `BioError.BioError` with `InvalidArgument` if `k < 1`. *)
  val ntHash : {k : int, canonical : bool} -> seq -> kmer_hit vector

  (* `minimizers {k, w, canonical} s` extracts `(w, k)`-minimizers in O(n) via a monotonic deque over ntHash.

     Raises: `BioError.BioError` with `InvalidArgument` if `k < 1` or `w < 1`. *)
  val minimizers : {k : int, w : int, canonical : bool} -> seq -> kmer_hit vector

  (* `openSyncmers {k, s, t, canonical} seq` extracts open `(k, s, t)`-syncmers (`1 <= s < k`, `0 <= t <= k - s`).

     Raises: `BioError.BioError` with `InvalidArgument` if parameters violate bounds. *)
  val openSyncmers : {k : int, s : int, t : int, canonical : bool} -> seq -> kmer_hit vector
end
