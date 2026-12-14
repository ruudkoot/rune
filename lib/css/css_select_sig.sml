(* CSS Selectors Level 3 and Level 4 parsing, specificity calculation,
   formatting, and DOM matching over `XmlCursor.cursor`.

   Supports namespace prefixes, ID and class selectors, all seven attribute
   operators with `i`/`s` case flags, `An+B` microsyntax, structural and
   functional pseudo-classes (`:is`, `:where`, `:not`, `:has`, `:nth-child`
   with `of S`, `:lang`), combinators (` `, `>`, `+`, `~`), and exact Level 4
   `(a, b, c)` specificity.

   Area: Text and terminals *)
signature CSS_SELECT =
sig
  (* ---- Specificity and selector AST ---- *)

  (* Level 4 selector specificity triple `(a, b, c)`: ID selectors (`a`),
     class, attribute, and pseudo-class selectors (`b`), and type and
     pseudo-element selectors (`c`). *)
  type specificity = {a : int, b : int, c : int}

  (* Namespace qualification on a type, universal, or attribute selector. *)
  datatype ns_prefix = AnyNs | NoNs | DefaultNs | PrefixNs of string

  (* Attribute value matching operator inside `[...]`. *)
  datatype attr_op =
      AttrExists
    | AttrEq of string
    | AttrIncludes of string
    | AttrDashMatch of string
    | AttrPrefix of string
    | AttrSuffix of string
    | AttrSubstr of string

  (* Case-sensitivity mode for attribute value matching (`s` vs `i`). *)
  datatype attr_case = CaseSensitive | CaseInsensitive

  (* Parsed `An+B` index formula (`a * n + b` for non-negative integer `n`). *)
  type nth = {a : int, b : int}

  (* A single simple selector within a compound selector. *)
  datatype simple_selector =
      Universal of ns_prefix
    | TypeSel of ns_prefix * string
    | IdSel of string
    | ClassSel of string
    | AttrSel of {ns : ns_prefix, name : string, op_ : attr_op, case_ : attr_case}
    | PseudoClass of pseudo_class
    | PseudoElement of string

  (* A Selectors Level 3 or Level 4 pseudo-class condition. *)
  and pseudo_class =
      PcRoot | PcEmpty
    | PcFirstChild | PcLastChild | PcOnlyChild
    | PcFirstOfType | PcLastOfType | PcOnlyOfType
    | PcNthChild of nth * complex_selector list option
    | PcNthLastChild of nth * complex_selector list option
    | PcNthOfType of nth
    | PcNthLastOfType of nth
    | PcIs of complex_selector list
    | PcWhere of complex_selector list
    | PcNot of complex_selector list
    | PcHas of (combinator option * complex_selector) list
    | PcLang of string list
    | PcHover | PcActive | PcFocus | PcLink | PcVisited | PcTarget
    | PcUnknown of string * CssSyntax.component_value list option

  (* Relationship combinator linking adjacent compound selectors. *)
  and combinator = Descendant | Child | NextSibling | SubsequentSibling

  (* A chain of compound selectors connected by combinators. *)
  and complex_selector =
      Complex of {
        head : simple_selector list,
        tail : (combinator * simple_selector list) list
      }

  (* A sequence of simple selectors matched against a single element. *)
  type compound_selector = simple_selector list

  (* A comma-separated selector list matching when any branch matches. *)
  type selector_list = complex_selector list

  (* ---- Matching environment and errors ---- *)

  (* External state for selector matching: namespaces, target ID, and active
     states.

     `namespaces` binds prefixes (`NONE` for the default namespace) to URIs,
     `targetId` selects the element matching `:target`, and `activeStates`
     enables dynamic pseudo-classes such as `"hover"` and `"focus"`. *)
  type match_env = {
    namespaces : (string option * string) list,
    targetId : string option,
    activeStates : string list
  }

  (* Empty matching environment with no namespace bindings, no target ID, and
     no active dynamic states.

     Example: `List.null (#namespaces defaultMatchEnv)` *)
  val defaultMatchEnv : match_env

  (* Raised by `parse` and `parseFromValues` on malformed selector syntax. *)
  exception SelectorError of string

  (* ---- Parsing, formatting, and specificity ---- *)

  (* `parse s` parses CSS selector list `s`.

     Raises: `SelectorError` if `s` is empty or contains invalid selector syntax.

     Example: `toString (parse "svg > g.layer #box") = "svg > g.layer #box"` *)
  val parse : string -> selector_list

  (* `parseFromValues vals` parses a CSS selector list from already-parsed
     `CssSyntax.component_value` tokens.

     Raises: `SelectorError` if `vals` is empty or invalid.

     Example: `List.length (parseFromValues (CssSyntax.parseComponentValues "a, b")) = 2` *)
  val parseFromValues : CssSyntax.component_value list -> selector_list

  (* `toString sels` formats `sels` back to canonical CSS selector syntax.

     Example: `toString (parse "rect[fill^=\"#\" i]") = "rect[fill^=\"#\" i]"` *)
  val toString : selector_list -> string

  (* `specificityOf sels` computes the Level 4 `(a, b, c)` specificity of each
     complex selector in `sels`.

     `:where(...)` contributes `(0, 0, 0)`, while `:is(...)`, `:not(...)`, and
     `:has(...)` take the maximum specificity among their inner selectors.

     Example: `specificityOf (parse ":where(#a), :is(div, #b.c)") = [{a = 0, b = 0, c = 0}, {a = 1, b = 1, c = 0}]` *)
  val specificityOf : selector_list -> specificity list

  (* `compareSpecificity (s1, s2)` compares `s1` and `s2` lexicographically on
     `(a, b, c)`.

     Example: `compareSpecificity ({a = 1, b = 0, c = 0}, {a = 0, b = 9, c = 9}) = GREATER` *)
  val compareSpecificity : specificity * specificity -> order

  (* ---- Matching and querying over XML ---- *)

  (* `matches env (sels, cursor)` is whether the element focused by `cursor`
     matches at least one complex selector in `sels` under `env`.

     Example: `matches defaultMatchEnv (parse "g > rect.hi", hd (XmlCursor.childElements (XmlCursor.fromDocument (Xml.parse "<g><rect class=\"hi\"/></g>"))))` *)
  val matches : match_env -> selector_list * XmlCursor.cursor -> bool

  (* `queryAll env (sels, doc)` returns cursors for every element in `doc`
     matching `sels` under `env`, in preorder document order.

     Example: `List.length (queryAll defaultMatchEnv (parse "rect", Xml.parse "<svg><rect/><g><rect/></g></svg>")) = 2` *)
  val queryAll : match_env -> selector_list * Xml.document -> XmlCursor.cursor list

  (* `queryFirst env (sels, doc)` returns the first element in `doc` (in
     preorder document order) matching `sels`, or `NONE` if none match.

     Example: `Option.isSome (queryFirst defaultMatchEnv (parse "#x", Xml.parse "<svg><rect id=\"x\"/></svg>"))` *)
  val queryFirst : match_env -> selector_list * Xml.document -> XmlCursor.cursor option
end
