(* String distance metrics, edit alignment, n-gram similarity, and phonetic
   encodings for `lib/nlp`.

   Area: Machine learning and NLP

   See also: `NLP_ERROR`, `HUNSPELL`, `SPELLCHECK` *)
signature NLP_SIMILARITY =
sig
  (* Alignment operation between two Unicode scalar sequences. *)
  datatype edit_op =
      Match of string                 (* Identical scalar in both strings. *)
    | Insert of string                (* Scalar inserted into the target string. *)
    | Delete of string                (* Scalar deleted from the source string. *)
    | Substitute of string * string   (* Source scalar replaced by target scalar. *)
    | Transpose of string * string    (* Adjacent source scalars swapped. *)

  (* `levenshtein (a, b)` computes the Levenshtein edit distance over Unicode scalars.

     Example: `NlpSimilarity.levenshtein ("kitten", "sitting") = 3` *)
  val levenshtein : string * string -> int

  (* `osa (a, b)` computes the Optimal String Alignment (restricted Damerau-Levenshtein) distance.

     Example: `NlpSimilarity.osa ("ca", "abc") = 3 andalso NlpSimilarity.osa ("ab", "ba") = 1` *)
  val osa : string * string -> int

  (* `damerauLevenshtein (a, b)` computes the true unrestricted Damerau-Levenshtein distance.

     Raises: `NlpError.Error` with `LimitExceeded` if the DP matrix exceeds resource bounds.

     Example: `NlpSimilarity.damerauLevenshtein ("ca", "abc") = 2` *)
  val damerauLevenshtein : string * string -> int

  (* `editAlignment (a, b)` returns an optimal sequence of `edit_op` edits transforming `a` into `b`.

     Raises: `NlpError.Error` with `LimitExceeded` if the DP matrix exceeds resource bounds.

     Example: `NlpSimilarity.editAlignment ("ab", "ba") = [NlpSimilarity.Transpose ("a", "b")]` *)
  val editAlignment : string * string -> edit_op list

  (* `hamming (a, b)` returns `SOME d` with the Hamming distance if `a` and `b` have equal scalar length, or `NONE`.

     Example: `NlpSimilarity.hamming ("karolin", "kathrin") = SOME 3 andalso NlpSimilarity.hamming ("a", "ab") = NONE` *)
  val hamming : string * string -> int option

  (* `jaro (a, b)` computes the Jaro similarity in `[0.0, 1.0]` over Unicode scalars.

     Example: `NlpSimilarity.jaro ("martha", "marhta") > 0.94` *)
  val jaro : string * string -> real

  (* `jaroWinkler (a, b)` computes the Jaro-Winkler similarity with prefix scale `0.1` and threshold `0.7`.

     Example: `NlpSimilarity.jaroWinkler ("martha", "marhta") > NlpSimilarity.jaro ("martha", "marhta")` *)
  val jaroWinkler : string * string -> real

  (* `jaroWinklerWith {prefixScale, boostThreshold} (a, b)` computes Jaro-Winkler similarity with custom parameters.

     Raises: `NlpError.Error` with `Format` if `prefixScale` is outside `[0.0, 0.25]` or
     `boostThreshold` is NaN. *)
  val jaroWinklerWith : {prefixScale : real, boostThreshold : real} -> string * string -> real

  (* `lcsLength (a, b)` computes the length of the longest common subsequence in Unicode scalars.

     Example: `NlpSimilarity.lcsLength ("ABCDGH", "AEDFHR") = 3` *)
  val lcsLength : string * string -> int

  (* `ngramCosine n (a, b)` computes character `n`-gram TF cosine similarity in `[0.0, 1.0]`.

     Raises: `NlpError.Error` with `Format` if `n < 1`.

     Example: `NlpSimilarity.ngramCosine 2 ("night", "nacht") > 0.2` *)
  val ngramCosine : int -> string * string -> real

  (* `ngramJaccard n (a, b)` computes character `n`-gram set Jaccard similarity in `[0.0, 1.0]`.

     Raises: `NlpError.Error` with `Format` if `n < 1`.

     Example: `NlpSimilarity.ngramJaccard 2 ("abc", "abc") > 0.99` *)
  val ngramJaccard : int -> string * string -> real

  (* `ngramDice n (a, b)` computes character `n`-gram set Sorensen-Dice similarity in `[0.0, 1.0]`.

     Raises: `NlpError.Error` with `Format` if `n < 1`.

     Example: `NlpSimilarity.ngramDice 2 ("night", "nacht") > 0.24` *)
  val ngramDice : int -> string * string -> real

  (* `soundex s` computes the 4-character American Soundex code for ASCII letters in `s`.

     Example: `NlpSimilarity.soundex "Robert" = "R163" andalso NlpSimilarity.soundex "Ashcraft" = "A261"` *)
  val soundex : string -> string

  (* `nysiis s` computes the NYSIIS phonetic encoding for ASCII letters in `s`.

     Example: `NlpSimilarity.nysiis "Watkins" = "WATCAN"` *)
  val nysiis : string -> string

  (* `metaphone s` computes the Metaphone phonetic encoding for ASCII letters in `s`.

     Example: `NlpSimilarity.metaphone "knight" = "NT"` *)
  val metaphone : string -> string

  (* `doubleMetaphone s` computes `(primary, alternate)` Double Metaphone codes; `alternate` is `""` when identical.

     Example: `NlpSimilarity.doubleMetaphone "Smith" = ("SM0", "XMT")` *)
  val doubleMetaphone : string -> string * string
end
