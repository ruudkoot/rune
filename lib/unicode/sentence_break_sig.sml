(* Sentence boundaries: the sentences of a string, by the rules of Unicode
   Standard Annex #29.

   The default sentence boundary rules of UAX #29 split text into sentences
   around sentence terminators, closing punctuation, spaces, and line
   breaks while keeping abbreviations and decimals together. The rules are
   those of the Annex for the version `version` of Unicode; the test data of
   that version (SentenceBreakTest.txt) passes.

   The functions over strings read UTF-8 by `Utf8.next`: an ill-formed part
   of a string is read as a segment of its own.

   Area: Text and terminals *)
signature SENTENCE_BREAK =
sig
  (* The version of Unicode whose rules and properties are followed.

     Example: `version = "18.0.0"` *)
  val version : string

  (* The values of the property Sentence_Break (UAX #29 / UAX #44). *)
  datatype property =
      Other
    | CR
    | LF
    | Extend
    | Sep
    | Format
    | Sp
    | Lower
    | Upper
    | OLetter
    | Numeric
    | ATerm
    | SContinue
    | STerm
    | Close

  (* `property c` is the Sentence_Break property of the code point `c`, and
     `Other` for an integer that is no code point.

     Example: `property 0x2E = ATerm andalso property 0x21 = STerm` *)
  val property : int -> property

  (* `next (s, i)` is the byte offset just past the sentence that begins at
     byte `i` of `s`.

     Raises: `Subscript` unless `0 <= i` and `i < size s`.

     Example: `next ("Hello world. Next?", 0) = 13` *)
  val next : string * int -> int

  (* `boundaries s` is the sorted list of UAX #29 sentence boundary byte
     offsets of `s`, including `0` and `size s` when `s` is non-empty.

     Example: `boundaries "Hi! Bye." = [0, 4, 8] andalso boundaries "" = []` *)
  val boundaries : string -> int list

  (* `sentences s` is the sentences of `s` as `(startByte, endByte, text)`
     triples, in order.

     Example: `sentences "Hi! Bye." = [(0, 4, "Hi! "), (4, 8, "Bye.")]` *)
  val sentences : string -> (int * int * string) list
end
