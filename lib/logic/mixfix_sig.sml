(* General mixfix parser with precedence/associativity layers, ambiguity
   detection, ASCII/Unicode aliases, and parenthesis-minimal Pretty.doc
   printing for both first-order Term.t and higher-order HoTerm.t.

   Area: Logic and solvers *)
signature MIXFIX =
sig
  (* Output character mode for pretty-printing operators and binders. *)
  datatype print_mode =
      AsciiMode   (* Emit primary 7-bit ASCII operator tokens. *)
    | UnicodeMode (* Emit configured Unicode aliases where available. *)

  (* Printing layout options controlling line width and symbol notation. *)
  type print_options = {
    mode : print_mode,
    width : int,
    showTypes : bool
  }

  (* Source location span in 1-based line and column coordinates. *)
  type span = {line : int, col : int, endLine : int, endCol : int}

  (* Structured syntax or ambiguity diagnostic from mixfix parsing. *)
  datatype parse_error =
      SyntaxError of {span : span, message : string}         (* Lexical, unexpected token, or sort error. *)
    | AmbiguousParse of {span : span, readings : string list} (* Multiple distinct valid parses at equal precedence. *)
    | LimitExceeded of string                                 (* Token, chart, or AST DoS cap hit. *)

  (* Result of mixfix parsing: either a typed AST value or a structured diagnostic. *)
  datatype 'a parse_result =
      Parsed of 'a              (* Successful unambiguous parse. *)
    | ParseFailed of parse_error (* Lexical, syntax, ambiguity, sort, or DoS-cap error. *)

  (* Parser resource limits and variable-typing policy. *)
  type parse_options = {
    maxInputBytes : int,
    maxTokens : int,
    maxChartItems : int,
    defaultSort : Signature.sort_id option,
    varEnv : (string * Signature.sort_id) list
  }

  (* Higher-order parser options with typed free/metavariable environments. *)
  type ho_parse_options = {
    maxInputBytes : int,
    maxTokens : int,
    maxChartItems : int,
    defaultTy : HoTerm.ty option,
    freeEnv : (string * HoTerm.ty) list,
    metaEnv : (string * HoTerm.ty) list
  }

  (* Default printing options (`AsciiMode`, width `80`, `showTypes = false`). *)
  val defaultPrintOptions : print_options

  (* Default first-order parser options (`65536` bytes, `8192` tokens, `200000` chart items). *)
  val defaultParseOptions : parse_options

  (* Default higher-order parser options (`65536` bytes, `8192` tokens, `200000` chart items). *)
  val defaultHoParseOptions : ho_parse_options

  (* `formatError err` renders a human-readable diagnostic string for `err`. *)
  val formatError : parse_error -> string

  (* `parseTerm opts (sig0, input)` parses a first-order term under the mixfix grammar of `sig0`. *)
  val parseTerm : parse_options -> Signature.t * string -> Term.t parse_result

  (* `parseTermExn opts (sig0, input)` parses a first-order term or raises `Signature.LogicError`. *)
  val parseTermExn : parse_options -> Signature.t * string -> Term.t

  (* `parseEquation opts (sig0, input)` parses `lhs = rhs` into a sorted `Term.equation`. *)
  val parseEquation : parse_options -> Signature.t * string -> Term.equation parse_result

  (* `parseHoTerm opts (hs, input)` parses a higher-order term with mixfix, juxtaposition, and binders. *)
  val parseHoTerm : ho_parse_options -> HoTerm.ho_sig * string -> HoTerm.t parse_result

  (* `parseHoTermExn opts (hs, input)` parses a higher-order term or raises `Signature.LogicError`. *)
  val parseHoTermExn : ho_parse_options -> HoTerm.ho_sig * string -> HoTerm.t

  (* `docTerm opts (sig0, tm)` formats `tm` as a parenthesis-minimal `unit Pretty.doc`. *)
  val docTerm : print_options -> Signature.t * Term.t -> unit Pretty.doc

  (* `printTerm opts (sig0, tm)` renders `docTerm opts (sig0, tm)` at `#width opts`.

     Example: `let val (s, i) = Signature.addSort (Signature.empty, "i") val v = Term.Var (Term.mkVar ("x", i)) in printTerm defaultPrintOptions (s, v) = "x" end` *)
  val printTerm : print_options -> Signature.t * Term.t -> string

  (* `printEquation opts (sig0, eq)` renders `lhs = rhs` using `opts`. *)
  val printEquation : print_options -> Signature.t * Term.equation -> string

  (* `docHoTerm opts (hs, tm)` formats a higher-order term as a `unit Pretty.doc`. *)
  val docHoTerm : print_options -> HoTerm.ho_sig * HoTerm.t -> unit Pretty.doc

  (* `printHoTerm opts (hs, tm)` renders `docHoTerm opts (hs, tm)` at `#width opts`. *)
  val printHoTerm : print_options -> HoTerm.ho_sig * HoTerm.t -> string
end
