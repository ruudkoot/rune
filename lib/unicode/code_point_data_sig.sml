(* Generated Unicode 18.0.0 raw lookup tables for `CodePoint` and external
   language runtimes.

   Exposes the raw category ranges, simple case-mapping runs, Latin-1
   lookup table, and `White_Space` span vectors built lazily on first use.

   Area: Text and terminals *)
signature UNICODE_CODE_POINT_DATA =
sig
  (* The Unicode version of the embedded tables.

     Example: `UnicodeCodePointData.version = "18.0.0"` *)
  val version : string

  (* `once build` memoizes a zero-argument table builder `build` on first call. *)
  val once : (unit -> 'a) -> unit -> 'a

  (* General_Category indices (0..29) for code points below 0x100, offset by
     `Char.ord #"0"`. *)
  val latin1 : string

  (* `category ()` returns triples `(lo, hi, catIndex)` for non-`Cn` ranges. *)
  val category : unit -> int vector

  (* `upper ()` returns quadruples `(lo, hi, step, delta)` for Simple_Uppercase_Mapping. *)
  val upper : unit -> int vector

  (* `lower ()` returns quadruples `(lo, hi, step, delta)` for Simple_Lowercase_Mapping. *)
  val lower : unit -> int vector

  (* `title ()` returns quadruples `(lo, hi, step, delta)` for Simple_Titlecase_Mapping. *)
  val title : unit -> int vector

  (* `whiteSpace ()` returns inclusive pairs `(lo, hi)` for White_Space. *)
  val whiteSpace : unit -> int vector
end
