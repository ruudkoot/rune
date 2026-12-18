(* Shared tabular listing formatting helpers over `lib/pretty` and
   `lib/calendar` for Rune archive libraries.

   Area: Compression and archives *)
signature ARCHIVE_PRETTY =
sig
  (* `padLeft (width, s)` pads `s` on the left with spaces to at least `width` characters.

     Example: `padLeft (5, "42") = "   42"` *)
  val padLeft : int * string -> string

  (* `padRight (width, s)` pads `s` on the right with spaces to at least `width` characters.

     Example: `padRight (5, "zip") = "zip  "` *)
  val padRight : int * string -> string

  (* `hexWord32 w` formats `w` as an 8-character lowercase hexadecimal string.

     Example: `hexWord32 0wx00FF0A12 = "00ff0a12"` *)
  val hexWord32 : Word32.word -> string

  (* `fmtIntInf n` formats `n` in decimal. *)
  val fmtIntInf : IntInf.int -> string

  (* `fmtInstant inst` formats `inst` in UTC as `"YYYY-MM-DD HH:MM:SS"`.

     Example: `fmtInstant DateTime.unixEpochInstant = "1970-01-01 00:00:00"` *)
  val fmtInstant : DateTime.instant -> string

  (* `fmtInstantOpt opt` formats `SOME inst` as `"YYYY-MM-DD HH:MM:SS"` or `NONE` as 19 spaces/dashes (`"-------------------"`). *)
  val fmtInstantOpt : DateTime.instant option -> string

  (* `joinLines docs` vertically joins `docs` with `Pretty.hardline` (returning `Pretty.empty` for `[]`). *)
  val joinLines : unit Pretty.doc list -> unit Pretty.doc

  (* `renderTextLines lines` builds a `unit Pretty.doc` from raw line strings. *)
  val renderTextLines : string list -> unit Pretty.doc

  (* `render80 doc` renders `doc` at width 80 via `Pretty.render`. *)
  val render80 : unit Pretty.doc -> string
end
