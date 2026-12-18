(* Unicode Bidirectional Algorithm (UAX #9) properties and text
   reordering: Bidi_Class, Bidi_Paired_Bracket, Bidi_Mirroring_Glyph,
   paragraph level resolution (P2-P3, X1-X10, W1-W7, N0-N2, I1-I2, L1),
   and line visual reordering (L2).

   Area: Text and terminals *)
signature BIDI =
sig
  (* The version of Unicode whose BiDi tables are embedded.

     Example: `Bidi.version = "18.0.0"` *)
  val version : string

  (* Unicode `Bidi_Class` property values (UAX #44). *)
  datatype bidi_class =
      L | R | AL | EN | ES | ET | AN | CS | NSM | BN
    | B | S | WS | ON | LRE | LRO | RLE | RLO | PDF
    | LRI | RLI | FSI | PDI

  (* Kind of a paired bracket (`Bidi_Paired_Bracket_Type`, BD16). *)
  datatype bracket_type = BracketOpen | BracketClose

  (* Requested paragraph base direction for UAX #9 resolution. *)
  datatype base_dir =
      DirAuto (* Infer base direction from the first strong character (P2/P3). *)
    | DirLtr  (* Force left-to-right base level 0. *)
    | DirRtl  (* Force right-to-left base level 1. *)

  (* Resolved directional sense of a run. *)
  datatype dir =
      Ltr (* Even embedding level. *)
    | Rtl (* Odd embedding level. *)

  (* Contiguous UTF-8 byte slice sharing a resolved embedding level. *)
  type run = {
    startByte : int,
    endByte : int,
    level : int,
    dir : dir
  }

  (* `bidiClass cp` returns the Unicode `Bidi_Class` of `cp` (`L` outside `0..0x10FFFF`).

     Example: `Bidi.bidiClass 0x05D0 = Bidi.R andalso Bidi.bidiClass 0x0628 = Bidi.AL` *)
  val bidiClass : int -> bidi_class

  (* `pairedBracket cp` returns `SOME (pairCp, kind)` when `cp` is an opening or
     closing bracket in BidiBrackets.txt, or `NONE` otherwise.

     Example: `Bidi.pairedBracket 0x28 = SOME (0x29, Bidi.BracketOpen)` *)
  val pairedBracket : int -> (int * bracket_type) option

  (* `mirrorCodepoint cp` returns `SOME mirror` from BidiMirroring.txt when
     `cp` has a distinct Unicode mirroring glyph, or `NONE` otherwise.

     Example: `Bidi.mirrorCodepoint 0x28 = SOME 0x29 andalso Bidi.mirrorCodepoint 0x41 = NONE` *)
  val mirrorCodepoint : int -> int option

  (* `resolveLevels baseDir cps` resolves UAX #9 paragraph base level and
     per-code-point embedding levels across `cps`.

     Example: `#baseLevel (Bidi.resolveLevels Bidi.DirAuto (Vector.fromList [0x05D0, 0x20, 0x41])) = 1` *)
  val resolveLevels : base_dir -> int vector -> {baseLevel : int, levels : int vector}

  (* `itemize baseDir s` runs UAX #9 on UTF-8 string `s` and merges contiguous
     characters sharing a resolved embedding level into directional runs.

     Example: `length (#runs (Bidi.itemize Bidi.DirLtr "abc \215\144")) = 2` *)
  val itemize : base_dir -> string -> {baseLevel : int, runs : run list}

  (* `reorderByLevel getLevel runs` reorders a line of runs from logical order
     to visual left-to-right order according to UAX #9 rule L2.

     Example: `Bidi.reorderByLevel (fn x => x) [0, 1, 2] = [0, 2, 1]` *)
  val reorderByLevel : ('a -> int) -> 'a list -> 'a list

  (* `reorderVisual runs` reorders a line of `run` records according to UAX #9
     rule L2.

     Example: `List.map #startByte (Bidi.reorderVisual [{startByte = 0, endByte = 1, level = 1, dir = Bidi.Rtl}, {startByte = 1, endByte = 2, level = 2, dir = Bidi.Ltr}]) = [1, 0]` *)
  val reorderVisual : run list -> run list
end
