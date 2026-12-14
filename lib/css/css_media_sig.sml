(* Media Queries Level 4 parser, boolean evaluator, and canonical formatter.

   Evaluates media types (`all`, `screen`, `print`), boolean combinators
   (`not`, `and`, `or`, and comma-separated lists) with Kleene three-valued
   unknown handling, discrete features (`prefers-color-scheme`,
   `prefers-reduced-motion`, `orientation`), and both legacy `min-`/`max-` and
   Level 4 range feature queries (`width`, `height`, `aspect-ratio`,
   `resolution`).

   Area: Text and terminals *)
signature CSS_MEDIA =
sig
  (* ---- Types and default environment ---- *)

  (* User color-scheme preference for `(prefers-color-scheme: ...)`. *)
  datatype color_scheme = Light | Dark

  (* Target CSS media type (`all`, `screen`, `print`, or another lowercase
     media type). *)
  datatype media_type = MediaAll | MediaScreen | MediaPrint | MediaOther of string

  (* Evaluation environment describing the target rendering medium. *)
  type env = {
    mediaType : media_type,
    widthPx : real,
    heightPx : real,
    resolutionDpi : real,
    colorScheme : color_scheme,
    reducedMotion : bool
  }

  (* Default evaluation environment: `MediaScreen`, 800x600px, 96 dpi,
     `Light` color scheme, and `reducedMotion = false`.

     Example: `#colorScheme defaultEnv = Light` *)
  val defaultEnv : env

  (* An opaque parsed Media Queries Level 4 query list. *)
  type query_list

  (* ---- Parsing, evaluation, and formatting ---- *)

  (* `parse vals` parses a comma-separated media query list from component
     values, turning individual malformed queries into `not all`.

     Example: `eval defaultEnv (parse (CssSyntax.parseComponentValues "screen and (min-width: 600px)"))` *)
  val parse : CssSyntax.component_value list -> query_list

  (* `parseString s` parses media query list text `s`.

     Example: `not (eval defaultEnv (parseString "(prefers-color-scheme: dark)"))` *)
  val parseString : string -> query_list

  (* `eval env q` evaluates media query list `q` against `env`.

     An empty query list evaluates to `true`; a non-empty list evaluates to
     `true` when at least one comma-separated query matches.

     Example: `eval defaultEnv (parseString "(width >= 800px)")` *)
  val eval : env -> query_list -> bool

  (* `toString q` formats `q` back to canonical Media Queries Level 4 text.

     Example: `toString (parseString "screen and (min-width: 600px)") = "screen and (min-width: 600px)"` *)
  val toString : query_list -> string
end
