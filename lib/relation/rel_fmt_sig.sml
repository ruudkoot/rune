(* Demand-loaded `Pretty.doc` Unicode and ASCII tabular rendering for `Rel.t`,
   `Rel.ordered`, and `RelOltp.t`.

   Area: Databases *)
signature REL_FMT =
sig
  (* Semantic style role attached to `Pretty.doc` annotations. *)
  datatype role =
      RoleBorder   (* Box-drawing borders and separators. *)
    | RoleHeader   (* Column names. *)
    | RoleType     (* Column type tags and key/FD banner. *)
    | RoleNumber   (* Right-aligned numeric values. *)
    | RoleNull     (* Faint missing/null markers. *)
    | RoleText     (* Ordinary cell text. *)

  (* Table rendering budget and style options. *)
  type options = {
    maxRows : int,      (* Maximum rows displayed before eliding the middle with `...`. *)
    maxCols : int,      (* Maximum columns displayed before eliding trailing columns. *)
    maxCellWidth : int, (* Maximum display columns per cell before truncation. *)
    ascii : bool,       (* `true` for 7-bit ASCII borders (`+---+`), `false` for UTF-8 box drawing. *)
    showTypes : bool,   (* Show column kind row under headers. *)
    showFds : bool      (* Show candidate key / FD summary banner. *)
  }

  (* Default formatting options (`maxRows = 20`, `maxCols = 12`, `maxCellWidth = 32`, Unicode borders). *)
  val defaultOptions : options

  (* `toDoc opts r` lays out `r` as an annotated `role Pretty.doc`. *)
  val toDoc : options -> Rel.t -> role Pretty.doc

  (* `toString r` renders `r` to a plain string using `defaultOptions`. *)
  val toString : Rel.t -> string

  (* `toStringWith opts r` renders `r` to a plain string under `opts`. *)
  val toStringWith : options -> Rel.t -> string

  (* `orderedToDoc opts ord` lays out Tier-2 ordered sequence `ord` as a `role Pretty.doc`. *)
  val orderedToDoc : options -> Rel.ordered -> role Pretty.doc

  (* `orderedToString ord` renders `ord` using `defaultOptions`. *)
  val orderedToString : Rel.ordered -> string

  (* Box-drawing character set for Unicode and ASCII table borders. *)
  type box_chars = {
    tl : string, tm : string, tr : string,
    ml : string, mm : string, mr : string,
    bl : string, bm : string, br : string,
    hz : string, vt : string
  }

  (* Standard UTF-8 light box-drawing characters. *)
  val unicodeBox : box_chars

  (* 7-bit ASCII box-drawing characters (`+-|`). *)
  val asciiBox : box_chars

  (* `sanitizeCell s` escapes `\n`, `\r`, `\t` and replaces other ASCII control characters in `s` with spaces for single-line tabular display.

     Example: `RelFmt.sanitizeCell "a\tb\nc" = "a\\tb\\nc"` *)
  val sanitizeCell : string -> string

  (* `truncateCell (maxW, raw)` sanitizes `raw`, truncates to at most `maxW` display columns using `DisplayWidth`, and returns `(text, colWidth)`.

     Example: `RelFmt.truncateCell (5, "abcdef") = ("ab...", 5)` *)
  val truncateCell : int * string -> string * int

  (* `repeatStr (unitStr, k)` repeats `unitStr` `k` times (`""` when `k <= 0`).

     Example: `RelFmt.repeatStr ("ab", 3) = "ababab"` *)
  val repeatStr : string * int -> string

  (* `padLeft (s, w, targetW)` left-pads `s` (whose display width is `w`) with spaces to `targetW` columns.

     Example: `RelFmt.padLeft ("42", 2, 5) = "   42"` *)
  val padLeft : string * int * int -> string

  (* `padRight (s, w, targetW)` right-pads `s` (whose display width is `w`) with spaces to `targetW` columns.

     Example: `RelFmt.padRight ("hi", 2, 5) = "hi   "` *)
  val padRight : string * int * int -> string

  (* `padCenter (s, w, targetW)` center-pads `s` (whose display width is `w`) with spaces to `targetW` columns.

     Example: `RelFmt.padCenter ("hi", 2, 6) = "  hi  "` *)
  val padCenter : string * int * int -> string

  (* `oltpToDoc opts tbl` lays out persistent OLTP table `tbl` as a `role Pretty.doc`. *)
  val oltpToDoc : options -> RelOltp.t -> role Pretty.doc
end
