(* Case folding and full Unicode case mappings (Unicode Standard section
   3.13, CaseFolding.txt, SpecialCasing.txt).

   Simple case folding (`foldCodePoint`) maps each code point to a single
   code point using statuses C and S of CaseFolding.txt. Full case folding
   (`foldCodePointFull`, `foldString`, `foldCodes`) uses statuses C and F,
   expanding characters such as U+00DF (sharp s) and U+1E9E (capital sharp s) to "ss".

   Full case conversions (`toUpperString`, `toLowerString`, `toTitleString`,
   and their `*Codes` variants) apply the unconditional mappings of
   SpecialCasing.txt on top of `CodePoint`'s simple mappings, together with
   the language-insensitive `Final_Sigma` context rule for U+03A3 (Sigma) and
   word-boundary titlecasing.

   The `*String` functions read UTF-8 by `Utf8.next`, treating each
   ill-formed byte sequence as U+FFFD and never raising. The `*Codes`
   functions validate each input code point with `Utf8.isScalar`, raising
   `Chr` on any non-scalar integer.

   Area: Text and terminals *)
signature UNICODE_CASE_FOLD =
sig
  (* The version of Unicode whose data is followed.

     Example: `version = "18.0.0"` *)
  val version : string

  (* `foldCodePoint c` is the simple case folding of the code point `c`
     (statuses C and S of CaseFolding.txt), or `c` itself when unmapped.

     Law: `foldCodePoint (foldCodePoint c) = foldCodePoint c`

     Example: `foldCodePoint 0x41 = 0x61 andalso foldCodePoint 0xDF = 0xDF andalso foldCodePoint 0x1E9E = 0xDF`

     Example: `foldCodePoint 0x3A3 = 0x3C3 andalso foldCodePoint 0x3C2 = 0x3C3 andalso foldCodePoint ~1 = ~1` *)
  val foldCodePoint : int -> int

  (* `foldCodePointFull c` is the full case folding of the code point `c`
     (statuses C and F of CaseFolding.txt), or `[c]` when unmapped.

     Law: `List.concat (List.map foldCodePointFull (foldCodePointFull c)) = foldCodePointFull c`

     Example: `foldCodePointFull 0xDF = [0x73, 0x73] andalso foldCodePointFull 0x1E9E = [0x73, 0x73]`

     Example: `foldCodePointFull 0x130 = [0x69, 0x307] andalso foldCodePointFull 0x41 = [0x61]` *)
  val foldCodePointFull : int -> int list

  (* `foldString s` is the full case folding of the UTF-8 string `s`.

     Law: `foldString (foldString s) = foldString s`

     Example: `foldString "Fu\195\159" = "fuss"` *)
  val foldString : string -> string

  (* `toUpperString s` is the full uppercase mapping of the UTF-8 string `s`.

     Example: `toUpperString "fu\195\159" = "FUSS"` *)
  val toUpperString : string -> string

  (* `toLowerString s` is the full lowercase mapping of `s`, including the
     `Final_Sigma` rule for U+03A3.

     Example: `toLowerString "\206\159\206\163" = "\206\191\207\130"` *)
  val toLowerString : string -> string

  (* `toTitleString s` is the titlecase mapping of the UTF-8 string `s`, word
     by word.

     In each word of `WordBreak` the first cased character becomes titlecase
     and those after it lowercase, so that `"A1B"`, one word, gives `"A1b"`.

     Example: `toTitleString "hello world" = "Hello World" andalso toTitleString "don't" = "Don't"` *)
  val toTitleString : string -> string

  (* `foldCodes cs` is the full case folding of the scalar vector `cs`.

     Raises: `Chr` if an element of `cs` is not a scalar value (`Utf8.isScalar`).

     Example: `foldCodes (Vector.fromList [0x46, 0xDF]) = Vector.fromList [0x66, 0x73, 0x73]` *)
  val foldCodes : int vector -> int vector

  (* `toUpperCodes cs` is the full uppercase mapping of the scalar vector `cs`.

     Raises: `Chr` if an element of `cs` is not a scalar value (`Utf8.isScalar`).

     Example: `toUpperCodes (Vector.fromList [0xDF]) = Vector.fromList [0x53, 0x53]` *)
  val toUpperCodes : int vector -> int vector

  (* `toLowerCodes cs` is the full lowercase mapping of the scalar vector `cs`,
     including `Final_Sigma`.

     Raises: `Chr` if an element of `cs` is not a scalar value (`Utf8.isScalar`).

     Example: `toLowerCodes (Vector.fromList [0x39F, 0x3A3]) = Vector.fromList [0x3BF, 0x3C2]` *)
  val toLowerCodes : int vector -> int vector

  (* `toTitleCodes cs` is the titlecase mapping of the scalar vector `cs`, word
     by word as `toTitleString` makes it.

     Raises: `Chr` if an element of `cs` is not a scalar value (`Utf8.isScalar`).

     Example: `toTitleCodes (Vector.fromList [0x1C6, 0x41]) = Vector.fromList [0x1C5, 0x61]` *)
  val toTitleCodes : int vector -> int vector

  (* `compareCI (a, b)` compares `a` and `b` case-insensitively under full
     case folding.

     Law: `compareCI (a, b) = String.compare (foldString a, foldString b)`

     Example: `compareCI ("Fu\195\159", "FUSS") = EQUAL` *)
  val compareCI : string * string -> order

  (* `equalCI (a, b)` is whether `a` and `b` are equal under full case
     folding.

     Law: `equalCI (a, b) = (compareCI (a, b) = EQUAL)`

     Example: `equalCI ("Fu\195\159", "FUSS") andalso equalCI ("\206\163", "\207\130")` *)
  val equalCI : string * string -> bool

  (* `equivClass c` is the sorted list of code points sharing simple case
     folding with `c`, or `[c]` when `c` has no case variants.

     Uses CaseFolding.txt statuses C and S.

     Law: `List.all (fn x => foldCodePoint x = foldCodePoint c) (equivClass c)`

     Example: `equivClass 0x4B = [0x4B, 0x6B, 0x212A] andalso equivClass 0x30 = [0x30]` *)
  val equivClass : int -> int list

  (* `hasCaseVariants c` is `true` iff `c` belongs to a non-trivial simple
     case-folding equivalence class.

     Example: `hasCaseVariants 0x41 andalso not (hasCaseVariants 0x30)` *)
  val hasCaseVariants : int -> bool

  (* `expandCaseRanges rs` normalizes inclusive `(lo, hi)` code-point ranges and
     closes them under `equivClass`.

     Example: `expandCaseRanges [(0x41, 0x41)] = [(0x41, 0x41), (0x61, 0x61)]` *)
  val expandCaseRanges : (int * int) list -> (int * int) list
end
