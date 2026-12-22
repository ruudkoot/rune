(* Compressed Double-Array Trie, Aho-Corasick multi-pattern automaton, and
   linear-time SA-IS suffix array with Kasai LCP.

   Area: Machine learning, NLP, and vision

   See also: `NLP_LIMITS`, `NLP_ERROR` *)
signature NLP_TRIE =
sig
  (* Compressed Double-Array Trie mapping byte strings to non-negative integers. *)
  structure DaTrie : sig
    (* Immutable Double-Array Trie. *)
    type t

    (* `build pairs` constructs a compressed Double-Array Trie from `(key, value)` pairs.

       Duplicate keys keep the last value. Raises `NlpError.Error` with `Format` if any
       value is negative.

       Example: `NlpTrie.DaTrie.lookup (NlpTrie.DaTrie.build [("he", 1), ("her", 2)], "her") = SOME 2` *)
    val build : (string * int) list -> t

    (* `size trie` returns the number of keys stored in `trie`.

       Example: `NlpTrie.DaTrie.size (NlpTrie.DaTrie.build [("a", 0), ("b", 1), ("a", 2)]) = 2` *)
    val size : t -> int

    (* `lookup (trie, key)` returns `SOME value` if `key` is in `trie`, or `NONE`.

       Example: `NlpTrie.DaTrie.lookup (NlpTrie.DaTrie.build [("ab", 7)], "a") = NONE` *)
    val lookup : t * string -> int option

    (* `commonPrefixSearch (trie, text, startByte)` returns `(byteLen, value)` for all keys matching prefixes of `text` at `startByte`.

       Results are ordered by ascending `byteLen`. Raises `Subscript` if `startByte < 0` or `startByte > String.size text`.

       Example: `NlpTrie.DaTrie.commonPrefixSearch (NlpTrie.DaTrie.build [("a", 1), ("ab", 2)], "abc", 0) = [(1, 1), (2, 2)]` *)
    val commonPrefixSearch : t * string * int -> (int * int) list

    (* `serialize trie` encodes `trie` into a compact portable binary representation. *)
    val serialize : t -> Word8Vector.vector

    (* `deserialize limits bytes` decodes and validates a serialized `DaTrie`.

       Raises: `NlpError.Error` with `Format` on corrupted headers, truncated payloads, or
       cyclic/out-of-bounds transitions, and `LimitExceeded` if `limits` are exceeded. *)
    val deserialize : NlpLimits.t -> Word8Vector.vector -> t
  end

  (* Aho-Corasick multi-pattern byte automaton. *)
  structure AhoCorasick : sig
    (* Immutable Aho-Corasick automaton. *)
    type t

    (* A pattern match spanning `[startByte, endByte)` in the input text. *)
    type match_item = {
      patternId : int,
      startByte : int,
      endByte : int
    }

    (* `build patterns` compiles `patterns` with sequential 0-based `patternId`s.

       Raises: `NlpError.Error` with `Format` if any pattern is empty.

       Example: `length (NlpTrie.AhoCorasick.searchAll (NlpTrie.AhoCorasick.build ["he", "she"], "she")) = 2` *)
    val build : string list -> t

    (* `buildWithIds pairs` compiles `(pattern, patternId)` pairs into an automaton.

       Raises: `NlpError.Error` with `Format` if any pattern is empty. *)
    val buildWithIds : (string * int) list -> t

    (* `patternCount ac` returns the number of patterns compiled into `ac`.

       Example: `NlpTrie.AhoCorasick.patternCount (NlpTrie.AhoCorasick.build ["a", "bc"]) = 2` *)
    val patternCount : t -> int

    (* `searchAll (ac, text)` finds all overlapping matches in `text` ordered by `(endByte, startByte, patternId)`.

       Example: `map #patternId (NlpTrie.AhoCorasick.searchAll (NlpTrie.AhoCorasick.build ["a", "ab", "b"], "ab")) = [0, 1, 2]` *)
    val searchAll : t * string -> match_item list

    (* `searchLeftmostLongest (ac, text)` finds non-overlapping matches preferring earliest start then longest length.

       Example: `map #patternId (NlpTrie.AhoCorasick.searchLeftmostLongest (NlpTrie.AhoCorasick.build ["a", "ab", "b"], "ab")) = [1]` *)
    val searchLeftmostLongest : t * string -> match_item list
  end

  (* Linear-time SA-IS suffix array and Kasai O(n) LCP array. *)
  structure SuffixArray : sig
    (* Immutable suffix array and LCP index over a symbol sequence. *)
    type t

    (* `build syms` builds a suffix array and LCP array over `syms` in O(n) time.

       Example: `Vector.sub (NlpTrie.SuffixArray.sa (NlpTrie.SuffixArray.build (Vector.fromList [2, 1, 2])), 0) = 1` *)
    val build : int vector -> t

    (* `fromString s` builds a byte-level suffix array and LCP array over `s`.

       Example: `Vector.sub (NlpTrie.SuffixArray.sa (NlpTrie.SuffixArray.fromString "banana"), 0) = 5` *)
    val fromString : string -> t

    (* `fromUtf8 s` builds a Unicode-scalar suffix array and LCP array over `s`.

       Example: `NlpTrie.SuffixArray.length (NlpTrie.SuffixArray.fromUtf8 "a\240\159\152\128a") = 3` *)
    val fromUtf8 : string -> t

    (* `length idx` returns the length of the indexed sequence.

       Example: `NlpTrie.SuffixArray.length (NlpTrie.SuffixArray.fromString "abc") = 3` *)
    val length : t -> int

    (* `sa idx` returns the suffix array `SA` of 0-based start offsets.

       Example: `NlpTrie.SuffixArray.sa (NlpTrie.SuffixArray.fromString "abab") = Vector.fromList [2, 0, 3, 1]` *)
    val sa : t -> int vector

    (* `lcp idx` returns Kasai's longest-common-prefix array with `lcp[0] = 0`.

       Example: `Vector.sub (NlpTrie.SuffixArray.lcp (NlpTrie.SuffixArray.fromString "abab"), 1) = 2` *)
    val lcp : t -> int vector

    (* `frequentSubstrings (idx, opts)` extracts repeated right-maximal symbol substrings for SentencePiece seeding.

       Raises: `NlpError.Error` with `Format` if `minLen < 1`, `maxLen < minLen`, `minFreq < 1`, or `maxResults < 0`. *)
    val frequentSubstrings :
      t * {minLen : int, maxLen : int, minFreq : int, maxResults : int}
      -> (int vector * int) list

    (* `frequentUtf8Substrings (s, opts)` extracts repeated valid UTF-8 substrings and frequencies from `s`.

       Raises: `NlpError.Error` with `Format` if `opts` bounds are invalid.

       Example: `case NlpTrie.SuffixArray.frequentUtf8Substrings ("abab", {minLen = 2, maxLen = 2, minFreq = 2, maxResults = 5}) of [("ab", 2)] => true | _ => false` *)
    val frequentUtf8Substrings :
      string * {minLen : int, maxLen : int, minFreq : int, maxResults : int}
      -> (string * int) list
  end
end
