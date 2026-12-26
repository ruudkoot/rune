(* Portable deterministic S-expression reader, writer, and IR text codec
   primitives shared by `ClCoreText`, `ScmCoreText`, `WamText`, and `MidText`.

   Area: Data formats *)
signature SEXPR =
sig
  (* A parsed S-expression tree node. *)
  datatype t =
      Atom of string
    | Str of string
    | List of t list

  (* A parsed S-expression paired with its source span. *)
  datatype spanned =
      SAtom of SourcePos.span * string
    | SStr of SourcePos.span * string
    | SList of SourcePos.span * spanned list

  (* Reader syntax dialect and resource-limit configuration. *)
  type config = {
    lineComment : char option,
    blockComment : (string * string) option,
    allowBrackets : bool,
    maxDepth : int,
    maxNodes : int,
    maxStringBytes : int
  }

  (* Raised on malformed S-expression syntax or limit violations. *)
  exception ParseError of SourcePos.span * string

  (* Default configuration: `;` line comments, no block comments, `(...)` only, bounded depth and node limits. *)
  val defaultConfig : config

  (* `parseWith cfg s` parses a single S-expression from `s` under `cfg`.

     Raises: `ParseError` on syntax errors, trailing tokens, or exceeded limits. *)
  val parseWith : config -> string -> t

  (* `parse s` parses a single S-expression from `s` using `defaultConfig`.

     Example: `Sexpr.parse "(a \"hi\")" = Sexpr.List [Sexpr.Atom "a", Sexpr.Str "hi"]` *)
  val parse : string -> t

  (* `parseAllWith cfg s` parses zero or more top-level S-expressions from `s`.

     Raises: `ParseError` on malformed input or exceeded limits. *)
  val parseAllWith : config -> string -> t list

  (* `parseAll s` parses zero or more top-level S-expressions using `defaultConfig`. *)
  val parseAll : string -> t list

  (* `parseSpannedWith cfg source s` parses one spanned S-expression from `s` tagged with `source`.

     Raises: `ParseError` on syntax errors, trailing tokens, or exceeded limits. *)
  val parseSpannedWith : config -> string option -> string -> spanned

  (* `parseAllSpannedWith cfg source s` parses zero or more top-level spanned S-expressions from `s` tagged with `source`.

     Raises: `ParseError` on malformed input or exceeded limits.

     Example: `List.map Sexpr.stripSpans (Sexpr.parseAllSpannedWith Sexpr.defaultConfig NONE "a (b)") = Sexpr.parseAll "a (b)"` *)
  val parseAllSpannedWith : config -> string option -> string -> spanned list

  (* `stripSpans x` drops all spans from `x`. *)
  val stripSpans : spanned -> t

  (* `toString x` formats `x` as a compact deterministic single-line S-expression.

     Example: `Sexpr.toString (Sexpr.List [Sexpr.Atom "add", Sexpr.Atom "1"]) = "(add 1)"` *)
  val toString : t -> string

  (* `toPretty x` renders `x` as a `unit Pretty.doc` for line-wrapped display. *)
  val toPretty : t -> unit Pretty.doc

  (* `pushEscapedString (buf, s)` appends `s` as a double-quoted string with `\xHH;` control escapes to `buf`. *)
  val pushEscapedString : CharBuf.t * string -> unit

  (* `pushInt (buf, n)` appends signed integer `n` using ASCII `-` for negatives (safe on `Int.minInt`). *)
  val pushInt : CharBuf.t * int -> unit

  (* `pushIntInf (buf, z)` appends signed arbitrary-precision integer `z` using ASCII `-`. *)
  val pushIntInf : CharBuf.t * IntInf.int -> unit

  (* `pushReal (buf, r)` appends exact lossless IEEE-754 notation (`-0.0`, `+inf.0`, `-inf.0`, `+nan.0`, or exact decimal). *)
  val pushReal : CharBuf.t * real -> unit

  (* `decodeReal s` parses a lossless float token emitted by `pushReal` back into a `real`. *)
  val decodeReal : string -> real option
end
