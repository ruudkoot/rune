(* Locale-independent US-ASCII character classification, case folding, and trimming.

   Area: Text and terminals *)
signature ASCII =
sig
  (* `isSpace c` is `true` for ASCII space, tab, LF, FF, or CR (`" \t\n\012\r"`). *)
  val isSpace : char -> bool

  (* `isDigit c` is `true` for ASCII decimal digits `#"0"..#"9"`. *)
  val isDigit : char -> bool

  (* `isHexDigit c` is `true` for ASCII hex digits `0-9`, `a-f`, `A-F`. *)
  val isHexDigit : char -> bool

  (* `hexVal c` returns `SOME n` (`0..15`) for an ASCII hex digit, or `NONE`. *)
  val hexVal : char -> int option

  (* `isAlpha c` is `true` for ASCII letters `A-Z` or `a-z`. *)
  val isAlpha : char -> bool

  (* `isAlphaNum c` is `true` for ASCII letters or digits. *)
  val isAlphaNum : char -> bool

  (* `toLowerChar c` maps `#"A"..#"Z"` to `#"a"..#"z"`, leaving all other bytes unchanged. *)
  val toLowerChar : char -> char

  (* `toUpperChar c` maps `#"a"..#"z"` to `#"A"..#"Z"`, leaving all other bytes unchanged. *)
  val toUpperChar : char -> char

  (* `toLower s` lower-cases ASCII letters in `s`, preserving non-ASCII UTF-8 bytes untouched.

     Example: `Ascii.toLower "HTTP/1.1" = "http/1.1"` *)
  val toLower : string -> string

  (* `toUpper s` upper-cases ASCII letters in `s`, preserving non-ASCII UTF-8 bytes untouched. *)
  val toUpper : string -> string

  (* `eqIgnoreCase (a, b)` compares `a` and `b` case-insensitively on ASCII letters.

     Example: `Ascii.eqIgnoreCase ("Utf-8", "UTF-8")` *)
  val eqIgnoreCase : string * string -> bool

  (* `trimWith p s` strips leading and trailing characters satisfying `p` from `s`. *)
  val trimWith : (char -> bool) -> string -> string

  (* `trimLeftWith p s` strips leading characters satisfying `p` from `s`. *)
  val trimLeftWith : (char -> bool) -> string -> string

  (* `trimRightWith p s` strips trailing characters satisfying `p` from `s`. *)
  val trimRightWith : (char -> bool) -> string -> string

  (* `trim s` strips leading and trailing ASCII whitespace (`isSpace`) from `s`.

     Example: `Ascii.trim "  hi \r\n" = "hi"` *)
  val trim : string -> string

  (* `trimLeft s` strips leading ASCII whitespace from `s`. *)
  val trimLeft : string -> string

  (* `trimRight s` strips trailing ASCII whitespace from `s`. *)
  val trimRight : string -> string

  (* `startsWith {prefix, text}` is `true` iff `text` starts with `prefix`. *)
  val startsWith : {prefix : string, text : string} -> bool

  (* `endsWith {suffix, text}` is `true` iff `text` ends with `suffix`. *)
  val endsWith : {suffix : string, text : string} -> bool
end
