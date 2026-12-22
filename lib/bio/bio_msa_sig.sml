(* Multiple Sequence Alignment (MSA) data model, interchange codecs (Aligned
   FASTA, PHYLIP sequential & interleaved, Stockholm Pfam/HMMER, Clustal),
   gap trimming, consensus calling, Shannon entropy / information content, and
   pairwise identity matrices.

   Area: Science and engineering *)
signature BIO_MSA =
sig
  (* ---- Types ---- *)

  (* Supported MSA serialization formats. *)
  datatype format =
      AlignedFasta
    | PhylipSequential
    | PhylipInterleaved
    | Stockholm
    | Clustal

  (* One aligned row in an MSA. *)
  type row = {
    id : string,
    description : string option,
    aligned : BioSeq.seq  (* Includes gap characters `-` or `.`. *)
  }

  (* Stockholm per-file (`#=GF`), per-column (`#=GC`), per-sequence (`#=GS`), and per-residue (`#=GR`) annotations. *)
  type stockholm_meta = {
    gf : (string * string) list,
    gc : (string * string) list,
    gs : (string * string * string) list,
    gr : (string * string * string) list
  }

  (* Validated equal-width Multiple Sequence Alignment. *)
  type msa

  (* Per-column conservation statistics (used by `BioVizPlot` sequence logos). *)
  type column_profile = {
    columnIndex : int,
    counts : (char * int) list,
    gapFraction : real,
    shannonEntropyBits : real,
    informationBits : real, (* `log2(|A|) - H(col)` adjusted for small-sample correction. *)
    consensusChar : char
  }

  (* ---- Construction & Accessors ---- *)

  (* `fromRows {alphabet, rows, meta}` validates equal row widths and builds an `msa`.

     Raises: `BioError.BioError` with `Format` or `Alphabet` if rows are empty, have unequal widths, or violate `alphabet`. *)
  val fromRows : {
    alphabet : BioSeq.alphabet,
    rows : row list,
    meta : stockholm_meta option
  } -> msa

  (* `alphabetOf m` returns the sequence alphabet of `m`. *)
  val alphabetOf : msa -> BioSeq.alphabet

  (* `rowCount m` returns the number of aligned sequences in `m`. *)
  val rowCount : msa -> int

  (* `columnCount m` returns the alignment width (number of columns) of `m`. *)
  val columnCount : msa -> int

  (* `rows m` returns all aligned rows of `m`. *)
  val rows : msa -> row vector

  (* `stockholmMeta m` returns optional Stockholm annotation metadata carried by `m`. *)
  val stockholmMeta : msa -> stockholm_meta option

  (* `column (m, colIdx)` returns the vector of characters across all sequences at column `colIdx`.

     Raises: `Subscript` if `colIdx` is out of bounds. *)
  val column : msa * int -> char vector

  (* `sliceColumns (m, start, len)` extracts a contiguous sub-alignment of width `len`. *)
  val sliceColumns : msa * int * int -> msa

  (* `stripGapColumns {maxGapFraction} m` removes columns whose gap fraction strictly exceeds `maxGapFraction`. *)
  val stripGapColumns : {maxGapFraction : real} -> msa -> msa

  (* ---- Statistics & Consensus ---- *)

  (* `columnProfiles m` computes per-column symbol counts, entropy, information bits, and consensus character. *)
  val columnProfiles : msa -> column_profile vector

  (* `consensus {gapThreshold} m` builds the majority-rule consensus sequence of `m`. *)
  val consensus : {gapThreshold : real} -> msa -> BioSeq.seq

  (* `pairwiseIdentityMatrix m` computes the symmetric `N x N` fraction-identity matrix ignoring double-gap columns. *)
  val pairwiseIdentityMatrix : msa -> LinAlg.mat

  (* ---- Interchange Codecs ---- *)

  (* `parse {format, alphabet, limits} text` parses an MSA in `format` from `text`.

     Raises: `BioError.BioError` with `Format`, `Alphabet`, or `LimitExceeded`. *)
  val parse : {
    format : format,
    alphabet : BioSeq.alphabet,
    limits : BioLimits.limits
  } -> string -> msa

  (* `formatMsa fmt m` serializes `m` into Aligned FASTA, PHYLIP, Stockholm, or Clustal format. *)
  val formatMsa : format -> msa -> string
end
