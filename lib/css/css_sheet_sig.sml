(* Structured CSS stylesheet AST, conversion from `CssSyntax`, and canonical
   and `Pretty`-backed serialization.

   Lifts raw `CssSyntax.stylesheet` rules into typed `StyleRule`, `MediaRule`,
   `SupportsRule`, `NamespaceRule`, `ImportRule`, `FontFaceRule`,
   `KeyframesRule`, and `OtherAtRule` nodes while dropping rules with invalid
   selectors per W3C CSS error recovery.

   Area: Text and terminals *)
signature CSS_SHEET =
sig
  (* ---- Structured stylesheet AST ---- *)

  (* A qualified style rule with parsed selectors and declarations. *)
  type style_rule = {
    selectors : CssSelect.selector_list,
    declarations : CssSyntax.declaration list
  }

  (* Parsed `@font-face` descriptor summary alongside its full declaration
     list. *)
  type font_face = {
    family : string option,
    src : string list,
    weight : string option,
    style : string option,
    unicodeRange : string option,
    declarations : CssSyntax.declaration list
  }

  (* A single stop block inside `@keyframes` (e.g. `from`, `50%`, `to`). *)
  type keyframe_block = {
    stops : string list,
    declarations : CssSyntax.declaration list
  }

  (* A structured rule inside a stylesheet or conditional group rule. *)
  datatype sheet_item =
      StyleRule of style_rule
    | MediaRule of {query : CssMedia.query_list, items : sheet_item list}
    | SupportsRule of {condition : CssSyntax.component_value list, items : sheet_item list}
    | NamespaceRule of {prefix : string option, uri : string}
    | ImportRule of {uri : string, query : CssMedia.query_list option}
    | FontFaceRule of font_face
    | KeyframesRule of {name : string, blocks : keyframe_block list}
    | OtherAtRule of {
        name : string,
        prelude : CssSyntax.component_value list,
        block : CssSyntax.component_value list option
      }

  (* A structured stylesheet as an ordered list of `sheet_item` values. *)
  type t = sheet_item list

  (* ---- Parsing, conversion, and formatting ---- *)

  (* `parse s` parses CSS text `s` into a structured stylesheet.

     Example: `List.length (parse "rect { fill: red; } @media screen { circle { r: 4px; } }") = 2` *)
  val parse : string -> t

  (* `fromSyntax sheet` lifts a raw `CssSyntax.stylesheet` into structured
     `sheet_item` values, dropping qualified rules whose selectors fail to
     parse.

     Example: `List.length (fromSyntax (CssSyntax.parseStylesheet "@namespace svg \"http://www.w3.org/2000/svg\";")) = 1` *)
  val fromSyntax : CssSyntax.stylesheet -> t

  (* `toString sheet` serializes `sheet` to valid CSS text.

     Example: `List.length (parse (toString (parse "rect { fill: red; }"))) = 1` *)
  val toString : t -> string

  (* `pretty width sheet` pretty-prints `sheet` to target column width `width`
     using `Pretty`.

     Example: `List.length (parse (pretty 80 (parse "@media screen { a { color: red; } }"))) = 1` *)
  val pretty : int -> t -> string
end
