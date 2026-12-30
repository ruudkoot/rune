(* Linear-time O(n) SA-IS suffix array construction, Kasai O(n) LCP array,
   and Burrows-Wheeler Transform shared by `lib/bio` (`BioFmIndex`) and
   `lib/nlp` (`NlpTrie`).

   Area: Data structures, binary, and I/O

   Equivalents: Nong-Zhang-Chan SA-IS (`libdivsufsort`), Kasai et al. LCP,
   Rust `suffix` / `bio::data_structures::suffix_array`. *)
signature SUFFIX_ARRAY =
sig
  (* Immutable suffix array and Kasai LCP index over an indexed sequence. *)
  type t

  (* `buildInt syms` computes the 0-based suffix array and Kasai LCP array of `syms` in O(n) time via SA-IS with coordinate compression.

     Complexity: O(n) time and space for bounded alphabets; O(n log n) when coordinate compression sorts an arbitrary integer alphabet. *)
  val buildInt : int vector -> t

  (* `buildBytes bytes` builds a byte-level suffix array and LCP index over `bytes` in O(n) time. *)
  val buildBytes : Word8Vector.vector -> t

  (* `buildString s` builds a byte-level suffix array and LCP index over `s` in O(n) time. *)
  val buildString : string -> t

  (* `buildUtf8 s` builds a Unicode-scalar suffix array and LCP index over `s`. *)
  val buildUtf8 : string -> t

  (* `length idx` returns the number of symbols in the indexed sequence. *)
  val length : t -> int

  (* `sa idx` returns the 0-based suffix array `SA` of length `length idx`. *)
  val sa : t -> int vector

  (* `lcp idx` returns Kasai's LCP array where `lcp[0] = 0` and `lcp[i] = lcp(SA[i-1], SA[i])`. *)
  val lcp : t -> int vector

  (* `rank idx` returns the inverse suffix array `ISA` satisfying `rank[SA[i]] = i`. *)
  val rank : t -> int vector

  (* `suffixArrayBytes bytes` computes only the 0-based suffix array of `bytes` in O(n) time without allocating an LCP array. *)
  val suffixArrayBytes : Word8Vector.vector -> int vector

  (* `lcpArrayBytes (bytes, sa)` computes Kasai's LCP array for `(bytes, sa)` in O(n) time, assuming `sa` is the suffix array of `bytes`.

     Raises: `Size` if `Word8Vector.length bytes <> Vector.length sa`.

     Raises: `Domain` if `sa` is not a valid permutation of `0 .. Word8Vector.length bytes - 1`. *)
  val lcpArrayBytes : Word8Vector.vector * int vector -> int vector

  (* `bwt bytes` computes the Burrows-Wheeler Transform and primary index of `bytes` in O(n) time. *)
  val bwt : Word8Vector.vector -> {bwt : Word8Vector.vector, primaryIndex : int}

  (* `invertBwt {bwt, primaryIndex}` reconstructs the original byte vector in O(n) time via LF-mapping.

     Raises: `Domain` if `primaryIndex` is out of bounds (`primaryIndex <> 0` for empty `bwt`, or `primaryIndex < 0` or `primaryIndex >= Word8Vector.length bwt` for non-empty `bwt`). *)
  val invertBwt : {bwt : Word8Vector.vector, primaryIndex : int} -> Word8Vector.vector
end
