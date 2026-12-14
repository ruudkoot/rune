(* Unicode UAX #9 Bidirectional Algorithm, UAX #24 Script Itemization, and
   UAX #14 Line Breaking Opportunities.

   Area: Graphics *)
signature FONT_BIDI =
sig
  (* ---- Types ---- *)

  (* Requested paragraph base direction for UAX #9 paragraph level detection. *)
  datatype base_dir =
      DirAuto (* Infer base direction from the first strong directional character (P2/P3). *)
    | DirLtr  (* Force left-to-right base embedding level 0. *)
    | DirRtl  (* Force right-to-left base embedding level 1. *)

  (* Resolved directional sense of a single visual or logical run. *)
  datatype dir =
      Ltr (* Left-to-right run (even embedding level). *)
    | Rtl (* Right-to-left run (odd embedding level). *)

  (* UAX #14 line break opportunity classification at a byte boundary. *)
  datatype break_kind =
      BreakMandatory  (* Mandatory line break (BK, CR, LF, NL, or end of text). *)
    | BreakAllowed    (* Permissible soft line-wrap opportunity. *)
    | BreakProhibited (* Line break is prohibited at this boundary. *)

  (* A contiguous byte slice sharing a resolved BiDi embedding level and ISO 15924 script. *)
  type bidi_run = {
    startByte : int,
    endByte : int,
    level : int,
    dir : dir,
    script : string
  }

  (* ---- Bidirectional itemization, reordering, scripts, and line breaks ---- *)

  (* `itemize base s` runs UAX #9 bidirectional resolution and UAX #24 script itemization on UTF-8 string `s`.

     Returns the paragraph `baseLevel` (`0` for LTR, `1` for RTL) and contiguous logical `runs` covering `s`.

     Example: `let val r = itemize DirAuto "Hello" in #baseLevel r = 0 andalso List.length (#runs r) = 1 end` *)
  val itemize : base_dir -> string -> {baseLevel : int, runs : bidi_run list}

  (* `reorderLineVisual runs` reorders a line's logical runs into visual left-to-right order per UAX #9 rule L2.

     Example: `List.map #startByte (reorderLineVisual [{startByte = 0, endByte = 2, level = 1, dir = Rtl, script = "Arab"}, {startByte = 2, endByte = 4, level = 2, dir = Ltr, script = "Latn"}]) = [2, 0]` *)
  val reorderLineVisual : bidi_run list -> bidi_run list

  (* `mirrorCodepoint cp` returns the UAX #9 Bidi_Mirroring_Glyph for `cp`, or `NONE` if `cp` does not mirror.

     Example: `mirrorCodepoint 0x28 = SOME 0x29 andalso mirrorCodepoint 0x41 = NONE` *)
  val mirrorCodepoint : int -> int option

  (* `scriptOf cp` returns the 4-character ISO 15924 script tag for Unicode code point `cp` per UAX #24.

     Example: `scriptOf 0x41 = "Latn" andalso scriptOf 0x0627 = "Arab" andalso scriptOf 0x03B1 = "Grek"` *)
  val scriptOf : int -> string

  (* `lineBreakOpportunities s` returns UAX #14 line break opportunities `(byteOffset, kind)` after each character of `s`.

     Example: `let val ops = lineBreakOpportunities "a b" in Vector.length ops = 3 andalso #2 (Vector.sub (ops, 1)) = BreakAllowed andalso #2 (Vector.sub (ops, 2)) = BreakMandatory end` *)
  val lineBreakOpportunities : string -> (int * break_kind) vector
end
