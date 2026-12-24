(* Word boundaries: the words and segments of a string, by the rules of
   Unicode Standard Annex #29.

   The default word boundary rules of UAX #29 identify boundaries around
   words, numbers, punctuation, whitespace, and emoji sequences. The rules
   are those of the Annex for the version `version` of Unicode; the test data
   of that version (WordBreakTest.txt) passes.

   The functions over strings read UTF-8 by `Utf8.next`: an ill-formed part
   of a string is read as a segment of its own.

   Area: Text and terminals *)
signature WORD_BREAK =
sig
  (* The version of Unicode whose rules and properties are followed.

     Example: `version = "18.0.0"` *)
  val version : string

  (* The values of the property Word_Break (UAX #29 / UAX #44). *)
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

  (* `property c` is the Word_Break property of the code point `c`, and
     `Other` for an integer that is no code point.

     Example: `property 0x41 = ALetter andalso property 0x30 = Numeric` *)
  val property : int -> property

  (* `next (s, i)` is the byte offset just past the word-break segment that
     begins at byte `i` of `s`.

     Raises: `Subscript` unless `0 <= i` and `i < size s`.

     Example: `next ("hello world", 0) = 5` *)
  val next : string * int -> int

  (* `boundaries s` is the sorted list of UAX #29 word boundary byte offsets
     of `s`, including `0` and `size s` when `s` is non-empty.

     Example: `boundaries "a b" = [0, 1, 2, 3] andalso boundaries "" = []` *)
  val boundaries : string -> int list

  (* `segments s` is the list of all UAX #29 word-break segments of `s`, in
     order.

     Example: `segments "a b" = ["a", " ", "b"]` *)
  val segments : string -> string list

  (* `words s` is the word-content segments of `s` as `(startByte, endByte,
     text)` triples, filtering out pure whitespace and punctuation.

     Example: `words "Hello, world!" = [(0, 5, "Hello"), (7, 12, "world")]` *)
  val words : string -> (int * int * string) list
end
