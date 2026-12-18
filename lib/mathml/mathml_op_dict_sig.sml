(* W3C MathML 3.0 Appendix C and MathML Core Operator Dictionary, named
   mathspace resolution, and Unicode Mathematical Alphanumeric / Arabic
   `mathvariant` character transforms.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_LAYOUT` *)
signature MATHML_OP_DICT =
sig
  (* Syntactic operator form (MathML 3.0 section 3.2.5.7). *)
  datatype form = Prefix | Infix | Postfix

  (* All 14 MathML 3.0 Latin/Greek/digit and 4 Arabic `mathvariant` values. *)
  datatype math_variant =
      Normal
    | Bold
    | Italic
    | BoldItalic
    | DoubleStruck
    | BoldFraktur
    | Script
    | BoldScript
    | Fraktur
    | SansSerif
    | BoldSansSerif
    | SansSerifItalic
    | SansSerifBoldItalic
    | Monospace
    | Initial
    | Tailed
    | Looped
    | Stretched

  (* Resolved Operator Dictionary entry (`lspace`/`rspace` in `1/18 em` units `0..7`). *)
  type entry = {
    operator : string,
    form : form,
    lspace : int,
    rspace : int,
    stretchy : bool,
    symmetric : bool,
    largeop : bool,
    movablelimits : bool,
    accent : bool,
    fence : bool,
    separator : bool
  }

  (* `lookup (opText, form)` looks up an exact `(opText, form)` entry in the sorted Operator Dictionary.

     Example: `case MathmlOpDict.lookup ("+", MathmlOpDict.Infix) of SOME e => #lspace e = 4 andalso #rspace e = 4 | NONE => false` *)
  val lookup : string * form -> entry option

  (* `lookupAny opText` returns all entries (`Prefix`, `Infix`, `Postfix`) matching `opText`. *)
  val lookupAny : string -> entry list

  (* `resolve (opText, form)` looks up `(opText, form)`, falling back per MathML Core to any matching form or the default infix entry (`lspace = 5, rspace = 5`). *)
  val resolve : string * form -> entry

  (* `inferForm {index, count}` determines operator form from its 0-based position `index` among `count` non-space-like siblings per MathML 3.0 section 3.2.5.7.

     Example: `MathmlOpDict.inferForm {index = 0, count = 2} = MathmlOpDict.Prefix andalso MathmlOpDict.inferForm {index = 1, count = 3} = MathmlOpDict.Infix` *)
  val inferForm : {index : int, count : int} -> form

  (* `mathspaceEm n` converts integer mathspace `n` (`0..7`) into `em` units (`real n / 18.0`).

     Example: `Real.== (MathmlOpDict.mathspaceEm 0, 0.0)` *)
  val mathspaceEm : int -> real

  (* `namedSpaceEm name` resolves the 14 MathML 3.0 namedspace keywords (`veryverythinmathspace`..`veryverythickmathspace` and `negative*`) to `em` units.

     Example: `case MathmlOpDict.namedSpaceEm "mediummathspace" of SOME v => Real.abs (v - 4.0 / 18.0) < 1e~6 | NONE => false` *)
  val namedSpaceEm : string -> real option

  (* `parseVariant s` parses a MathML `mathvariant` attribute string.

     Example: `MathmlOpDict.parseVariant "double-struck" = SOME MathmlOpDict.DoubleStruck` *)
  val parseVariant : string -> math_variant option

  (* `variantToString v` formats `v` as its canonical MathML attribute value.

     Example: `MathmlOpDict.variantToString MathmlOpDict.BoldItalic = "bold-italic"` *)
  val variantToString : math_variant -> string

  (* `transformCodePoint (v, cp)` maps Unicode scalar `cp` under `mathvariant` `v`.

     Maps Latin, Greek, and digit scalars into Unicode Mathematical Alphanumeric (`U+1D400..U+1D7FF`, respecting BMP holes) or Arabic Mathematical Alphabetic (`U+1EE00..U+1EEFF`) code points. *)
  val transformCodePoint : math_variant * int -> int

  (* `applyVariant (v, text)` transforms every UTF-8 scalar in `text` under `mathvariant` `v`.

     Example: `MathmlOpDict.applyVariant (MathmlOpDict.DoubleStruck, "R") = Utf8.encode 0x211D` *)
  val applyVariant : math_variant * string -> string
end
