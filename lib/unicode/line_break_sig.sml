(* Unicode Line Breaking Algorithm (UAX #14): `Line_Break` property values
   and line-break opportunity classification over UTF-8 text.

   The rules are those of the Annex for the version `version` of Unicode; the
   test data of that version (LineBreakTest.txt) passes.

   Area: Text and terminals *)
signature LINE_BREAK =
sig
  (* The version of Unicode whose `Line_Break` table is embedded.

     Example: `LineBreak.version = "18.0.0"` *)
  val version : string

  (* Unicode `Line_Break` property values (UAX #14 / UAX #44). *)
  datatype line_break_class =
      AI | AK | AL | AP | AS | B2 | BA | BB | BK | CB | CJ | CL
    | CM | CP | CR | EB | EM | EX | GL | H2 | H3 | HH | HL | HY
    | ID | IN | IS | JL | JT | JV | LF | NL | NS | NU | OP | PO
    | PR | QU | RI | SA | SG | SP | SY | VF | VI | WJ | XX | ZW | ZWJ

  (* Line-break opportunity classification at a byte boundary. *)
  datatype break_kind =
      BreakMandatory  (* Mandatory line break (BK, CR, LF, NL, or end of text). *)
    | BreakAllowed    (* Permissible soft line-wrap opportunity. *)
    | BreakProhibited (* Line break is prohibited at this boundary. *)

  (* `lineBreakClass cp` returns the Unicode `Line_Break` property of `cp`
     (`XX` outside `0..0x10FFFF`).

     Example: `LineBreak.lineBreakClass 0x20 = LineBreak.SP andalso LineBreak.lineBreakClass 0x2010 = LineBreak.HH` *)
  val lineBreakClass : int -> line_break_class

  (* `opportunities s` returns `(endByte, break_kind)` for every UTF-8 character
     boundary in `s`.

     Example: `Vector.length (LineBreak.opportunities "a b") = 3` *)
  val opportunities : string -> (int * break_kind) vector
end
