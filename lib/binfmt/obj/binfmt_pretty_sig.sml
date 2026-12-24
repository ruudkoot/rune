(* `readelf`/`objdump`/`nm`-style pretty printing (`lib/pretty`) and structured
   JSON export (`lib/json`) for `lib/binfmt` (docs/plans/lib/binfmt.md, M8).

   Area: Compiler and languages

   See also: `BINFMT_OBJ`, `PRETTY`, `JSON` *)
signature BINFMT_PRETTY =
sig
  (* `toPretty width bin` renders a human-readable header, section, symbol, relocation, and DWARF summary of `bin`. *)
  val toPretty : int -> BinfmtObj.binary -> string

  (* `toJson bin` converts `bin` into a structured `Json.value` object. *)
  val toJson : BinfmtObj.binary -> Json.value
end
