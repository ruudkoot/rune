(* CSS Syntax Level 3 tokenization, error-recovering parsing, and lossless,
   minified, and pretty-printed serialization.

   Follows W3C CSS Syntax Module Level 3 input stream preprocessing (section
   3.3), full tokenization with `\XXXXXX` hex escape decoding, component-value
   tree construction, declaration-list error recovery, and `!important`
   parsing. All numeric formatters emit ASCII `-` rather than SML `~`.

   Area: Text and terminals *)
signature CSS_SYNTAX =
sig
  (* ---- Tokens and spans ---- *)

  (* Source location of a token: 0-based byte offsets in the original input and
     1-based line and column numbers. *)
  type span = {startByte : int, endByte : int, line : int, col : int}

  (* Lexical tokens defined by CSS Syntax Module Level 3. *)
  datatype token =
      Ident of string
    | Function of string
    | AtKeyword of string
    | Hash of {value : string, isId : bool}
    | String of string
    | BadString of string
    | Url of string
    | BadUrl of string
    | Delim of char
    | Number of {value : real, repr : string, isInteger : bool}
    | Percentage of {value : real, repr : string}
    | Dimension of {value : real, repr : string, isInteger : bool, unit : string}
    | Whitespace
    | Cdo
    | Cdc
    | Colon
    | Semicolon
    | Comma
    | LBracket | RBracket
    | LParen | RParen
    | LBrace | RBrace

  (* A token paired with its source `span`. *)
  type spanned_token = {token : token, span : span}

  (* ---- Component values, declarations, and rules ---- *)

  (* A preserved token or a balanced block or function call. *)
  datatype component_value =
      Token of token
    | CurlyBlock of component_value list
    | ParenBlock of component_value list
    | BracketBlock of component_value list
    | FunctionBlock of {name : string, args : component_value list}

  (* A CSS property declaration (`name: value` with optional `!important`). *)
  type declaration = {
    name : string,
    value : component_value list,
    important : bool
  }

  (* A top-level or nested CSS rule: either a qualified rule or an at-rule. *)
  datatype rule =
      QualifiedRule of {
        prelude : component_value list,
        block : component_value list
      }
    | AtRule of {
        name : string,
        prelude : component_value list,
        block : component_value list option
      }

  (* An item inside a declaration block: a property declaration or a nested
     at-rule. *)
  datatype decl_item =
      Decl of declaration
    | NestedAtRule of {
        name : string,
        prelude : component_value list,
        block : component_value list option
      }

  (* A raw CSS stylesheet represented as a list of rules. *)
  type stylesheet = rule list

  (* ---- Tokenization and parsing ---- *)

  (* `tokenize s` preprocesses `s` per CSS Syntax 3 section 3.3 and produces
     its list of spanned tokens, omitting comments.

     Example: `List.length (tokenize "a { color: red; }") = 11` *)
  val tokenize : string -> spanned_token list

  (* `parseComponentValues s` parses `s` into a balanced list of component
     values.

     Example: `List.length (parseComponentValues "rgb(255, 0, 0)") = 1` *)
  val parseComponentValues : string -> component_value list

  (* `parseDeclarationList s` parses `s` into declarations and nested at-rules
     with CSS Syntax 3 error recovery.

     Malformed declarations are skipped up to the next `;` or end of input
     without discarding subsequent valid declarations.

     Example: `List.length (parseDeclarationList "fill: red; bad; stroke: blue") = 2` *)
  val parseDeclarationList : string -> decl_item list

  (* `parseDeclarations s` parses `s` as a declaration list and returns only
     its valid property declarations.

     Example: `case parseDeclarations "fill: red ! important" of [d] => #name d = "fill" andalso #important d | _ => false` *)
  val parseDeclarations : string -> declaration list

  (* `parseStylesheet s` parses `s` as a CSS Syntax 3 stylesheet, ignoring
     top-level `<!--` and `-->` tokens and skipping incomplete qualified rules.

     Example: `List.length (parseStylesheet "rect { fill: red; } circle { r: 5px; }") = 2` *)
  val parseStylesheet : string -> stylesheet

  (* ---- Serialization ---- *)

  (* `formatValues vals` formats a component-value list back to CSS text while
     preserving token boundaries.

     Example: `formatValues (parseComponentValues "10px 20px") = "10px 20px"` *)
  val formatValues : component_value list -> string

  (* `formatDeclarations decls` formats property declarations separated by
     `"; "` with `!important` preserved.

     Example: `formatDeclarations (parseDeclarations "fill: red !important") = "fill: red !important"` *)
  val formatDeclarations : declaration list -> string

  (* `formatStylesheet sheet` serializes `sheet` as readable CSS text.

     Example: `List.length (parseStylesheet (formatStylesheet (parseStylesheet "a { fill: red; }"))) = 1` *)
  val formatStylesheet : stylesheet -> string

  (* `minifyStylesheet sheet` serializes `sheet` into compact minified CSS
     without comments or redundant whitespace.

     Example: `minifyStylesheet (parseStylesheet "a { fill: red; }") = "a{fill:red}"` *)
  val minifyStylesheet : stylesheet -> string

  (* `prettyStylesheet width sheet` pretty-prints `sheet` to target column
     width `width` using `Pretty`.

     Example: `List.length (parseStylesheet (prettyStylesheet 80 (parseStylesheet "a{fill:red;stroke:blue}"))) = 1` *)
  val prettyStylesheet : int -> stylesheet -> string
end
