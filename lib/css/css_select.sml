(* CSS Selectors Level 3 and Level 4 parser, specificity calculator,
   formatter, and XmlCursor matcher (docs/plans/lib/svg.md, M5). *)

(* Implements: CSS_SELECT *)
structure CssSelect : CSS_SELECT =
struct
  type specificity = {a : int, b : int, c : int}

  datatype ns_prefix = AnyNs | NoNs | DefaultNs | PrefixNs of string

  datatype attr_op =
      AttrExists
    | AttrEq of string
    | AttrIncludes of string
    | AttrDashMatch of string
    | AttrPrefix of string
    | AttrSuffix of string
    | AttrSubstr of string

  datatype attr_case = CaseSensitive | CaseInsensitive

  type nth = {a : int, b : int}

  datatype simple_selector =
      Universal of ns_prefix
    | TypeSel of ns_prefix * string
    | IdSel of string
    | ClassSel of string
    | AttrSel of {ns : ns_prefix, name : string, op_ : attr_op, case_ : attr_case}
    | PseudoClass of pseudo_class
    | PseudoElement of string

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

  and combinator = Descendant | Child | NextSibling | SubsequentSibling

  and complex_selector =
      Complex of {
        head : simple_selector list,
        tail : (combinator * simple_selector list) list
      }

  type compound_selector = simple_selector list
  type selector_list = complex_selector list

  type match_env = {
    namespaces : (string option * string) list,
    targetId : string option,
    activeStates : string list
  }

  val defaultMatchEnv : match_env = {
    namespaces = [],
    targetId = NONE,
    activeStates = []
  }

  exception SelectorError of string

  (* ---- Small ASCII and component-value helpers ---- *)

  fun asciiLowerChar c =
    if c >= #"A" andalso c <= #"Z" then Char.chr (Char.ord c + 32) else c

  fun asciiLower s =
    CharVector.tabulate (String.size s, fn i => asciiLowerChar (String.sub (s, i)))

  fun isCssWsChar c =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun splitCssWs (s : string) : string list =
    String.tokens isCssWsChar s

  fun hasCssWs (s : string) : bool =
    let
      val n = String.size s
      fun go i = i < n andalso (isCssWsChar (String.sub (s, i)) orelse go (i + 1))
    in
      go 0
    end

  fun containsSubstring (needle : string, hay : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size hay
      fun matchAt (i, j) =
        if j >= nLen then true
        else if String.sub (hay, i + j) = String.sub (needle, j) then matchAt (i, j + 1)
        else false
      fun scan i =
        if i + nLen > hLen then false
        else if matchAt (i, 0) then true
        else scan (i + 1)
    in
      nLen > 0 andalso scan 0
    end

  fun isWsCv (CssSyntax.Token CssSyntax.Whitespace) = true
    | isWsCv _ = false

  fun dropWs [] = []
    | dropWs (cv :: rest) = if isWsCv cv then dropWs rest else cv :: rest

  fun trimWs cvs = List.rev (dropWs (List.rev (dropWs cvs)))

  fun splitTopCommas (cvs : CssSyntax.component_value list) : CssSyntax.component_value list list =
    let
      fun loop ([], curRev, accRev) = List.rev (List.rev curRev :: accRev)
        | loop (CssSyntax.Token CssSyntax.Comma :: rest, curRev, accRev) =
            loop (rest, [], List.rev curRev :: accRev)
        | loop (cv :: rest, curRev, accRev) = loop (rest, cv :: curRev, accRev)
    in
      loop (cvs, [], [])
    end

  fun parseUnsignedInt (s : string) : int option =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (s, i)
          in
            if c >= #"0" andalso c <= #"9" then
              let val d = Char.ord c - Char.ord #"0"
              in
                if acc > 100000000 then NONE
                else loop (i + 1, acc * 10 + d)
              end
            else NONE
          end
    in
      if n = 0 then NONE else loop (0, 0)
    end

  fun parseSignedIntRepr (s : string) : int option =
    let val n = String.size s
    in
      if n = 0 then NONE
      else
        case String.sub (s, 0) of
          #"+" => parseUnsignedInt (String.extract (s, 1, NONE))
        | #"-" => Option.map Int.~ (parseUnsignedInt (String.extract (s, 1, NONE)))
        | _ => parseUnsignedInt s
    end

  fun isSignedRepr (s : string) : bool =
    String.size s > 0 andalso (String.sub (s, 0) = #"+" orelse String.sub (s, 0) = #"-")

  (* ---- An+B microsyntax parser (CSS Syntax 3 section 6) ---- *)

  fun parseNthOffset (rest0 : CssSyntax.component_value list)
      : (int * CssSyntax.component_value list) option =
    case dropWs rest0 of
      CssSyntax.Token (CssSyntax.Delim #"+") :: afterPlus =>
        (case dropWs afterPlus of
           CssSyntax.Token (CssSyntax.Number {repr, isInteger = true, ...}) :: afterNum =>
             if isSignedRepr repr then NONE
             else
               (case parseUnsignedInt repr of
                  SOME b => SOME (b, afterNum)
                | NONE => NONE)
         | _ => NONE)
    | CssSyntax.Token (CssSyntax.Delim #"-") :: afterMinus =>
        (case dropWs afterMinus of
           CssSyntax.Token (CssSyntax.Number {repr, isInteger = true, ...}) :: afterNum =>
             if isSignedRepr repr then NONE
             else
               (case parseUnsignedInt repr of
                  SOME b => SOME (~b, afterNum)
                | NONE => NONE)
         | _ => NONE)
    | CssSyntax.Token (CssSyntax.Number {repr, isInteger = true, ...}) :: afterNum =>
        if isSignedRepr repr then
          (case parseSignedIntRepr repr of
             SOME b => SOME (b, afterNum)
           | NONE => NONE)
        else NONE
    | _ => SOME (0, rest0)

  fun parseNWithUnit (a : int, unitStr : string, rest : CssSyntax.component_value list)
      : (nth * CssSyntax.component_value list) option =
    let val lo = asciiLower unitStr
    in
      if lo = "n" then
        (case parseNthOffset rest of
           SOME (b, rest') => SOME ({a = a, b = b}, rest')
         | NONE => NONE)
      else if lo = "n-" then
        (case dropWs rest of
           CssSyntax.Token (CssSyntax.Number {repr, isInteger = true, ...}) :: afterNum =>
             if isSignedRepr repr then NONE
             else
               (case parseUnsignedInt repr of
                  SOME b => SOME ({a = a, b = ~b}, afterNum)
                | NONE => NONE)
         | _ => NONE)
      else if String.isPrefix "n-" lo then
        (case parseUnsignedInt (String.extract (lo, 2, NONE)) of
           SOME b => SOME ({a = a, b = ~b}, rest)
         | NONE => NONE)
      else NONE
    end

  fun parseNthPrefix (cvs : CssSyntax.component_value list)
      : (nth * CssSyntax.component_value list) option =
    case dropWs cvs of
      CssSyntax.Token (CssSyntax.Ident s) :: rest =>
        let val lo = asciiLower s
        in
          if lo = "odd" then SOME ({a = 2, b = 1}, rest)
          else if lo = "even" then SOME ({a = 2, b = 0}, rest)
          else if String.isPrefix "-n" lo then
            parseNWithUnit (~1, String.extract (lo, 1, NONE), rest)
          else if String.isPrefix "n" lo then
            parseNWithUnit (1, lo, rest)
          else NONE
        end
    | CssSyntax.Token (CssSyntax.Delim #"+") :: CssSyntax.Token (CssSyntax.Ident s) :: rest =>
        let val lo = asciiLower s
        in
          if String.isPrefix "n" lo then parseNWithUnit (1, lo, rest)
          else NONE
        end
    | CssSyntax.Token (CssSyntax.Number {repr, isInteger = true, ...}) :: rest =>
        (case parseSignedIntRepr repr of
           SOME b => SOME ({a = 0, b = b}, rest)
         | NONE => NONE)
    | CssSyntax.Token (CssSyntax.Dimension {repr, isInteger = true, unit, ...}) :: rest =>
        (case parseSignedIntRepr repr of
           SOME a => parseNWithUnit (a, unit, rest)
         | NONE => NONE)
    | _ => NONE

  fun parseNthOnly (cvs : CssSyntax.component_value list) : nth =
    case parseNthPrefix cvs of
      SOME (nth, rest) =>
        if List.null (dropWs rest) then nth
        else raise SelectorError ("trailing tokens in An+B expression: " ^ CssSyntax.formatValues rest)
    | NONE => raise SelectorError ("invalid An+B expression: " ^ CssSyntax.formatValues cvs)

  (* ---- Attribute selector parser ---- *)

  fun parseAttrBracket (inner : CssSyntax.component_value list) : simple_selector =
    let
      val ts0 = dropWs inner
      val (ns, name, rest1) =
        case ts0 of
          CssSyntax.Token (CssSyntax.Delim #"*") :: CssSyntax.Token (CssSyntax.Delim #"|")
            :: CssSyntax.Token (CssSyntax.Ident n) :: rest =>
            (AnyNs, n, rest)
        | CssSyntax.Token (CssSyntax.Delim #"|") :: CssSyntax.Token (CssSyntax.Ident n) :: rest =>
            (NoNs, n, rest)
        | CssSyntax.Token (CssSyntax.Ident p) :: CssSyntax.Token (CssSyntax.Delim #"|")
            :: CssSyntax.Token (CssSyntax.Ident n) :: rest =>
            (PrefixNs p, n, rest)
        | CssSyntax.Token (CssSyntax.Ident n) :: rest =>
            (DefaultNs, n, rest)
        | _ => raise SelectorError ("invalid attribute selector name: " ^ CssSyntax.formatValues inner)
      val rest2 = dropWs rest1
    in
      case rest2 of
        [] => AttrSel {ns = ns, name = name, op_ = AttrExists, case_ = CaseSensitive}
      | _ =>
          let
            val (mkOp, afterOp) =
              case rest2 of
                CssSyntax.Token (CssSyntax.Delim #"=") :: r => (AttrEq, r)
              | CssSyntax.Token (CssSyntax.Delim #"~") :: CssSyntax.Token (CssSyntax.Delim #"=") :: r =>
                  (AttrIncludes, r)
              | CssSyntax.Token (CssSyntax.Delim #"|") :: CssSyntax.Token (CssSyntax.Delim #"=") :: r =>
                  (AttrDashMatch, r)
              | CssSyntax.Token (CssSyntax.Delim #"^") :: CssSyntax.Token (CssSyntax.Delim #"=") :: r =>
                  (AttrPrefix, r)
              | CssSyntax.Token (CssSyntax.Delim #"$") :: CssSyntax.Token (CssSyntax.Delim #"=") :: r =>
                  (AttrSuffix, r)
              | CssSyntax.Token (CssSyntax.Delim #"*") :: CssSyntax.Token (CssSyntax.Delim #"=") :: r =>
                  (AttrSubstr, r)
              | _ => raise SelectorError ("invalid attribute matcher: " ^ CssSyntax.formatValues rest2)
            val (attrVal, afterVal) =
              case dropWs afterOp of
                CssSyntax.Token (CssSyntax.Ident v) :: r => (v, r)
              | CssSyntax.Token (CssSyntax.String v) :: r => (v, r)
              | _ => raise SelectorError "expected attribute value in attribute selector"
            val caseFlag =
              case dropWs afterVal of
                [] => CaseSensitive
              | [CssSyntax.Token (CssSyntax.Ident f)] =>
                  (case asciiLower f of
                     "i" => CaseInsensitive
                   | "s" => CaseSensitive
                   | _ => raise SelectorError ("invalid attribute case flag: " ^ f))
              | _ => raise SelectorError "unexpected trailing tokens in attribute selector"
          in
            AttrSel {ns = ns, name = name, op_ = mkOp attrVal, case_ = caseFlag}
          end
    end

  (* ---- Main recursive-descent selector parser ---- *)

  fun isLegacyPseudoElement (lo : string) : bool =
    lo = "before" orelse lo = "after" orelse lo = "first-line" orelse lo = "first-letter"

  fun parseSelectorListStrict (cvs : CssSyntax.component_value list) : selector_list =
    let
      val parts = splitTopCommas cvs
      fun go [] = []
        | go (p :: ps) =
            let val trimmed = trimWs p
            in
              if List.null trimmed then raise SelectorError "empty selector in selector list"
              else parseComplex trimmed :: go ps
            end
    in
      if List.null (trimWs cvs) then raise SelectorError "empty selector list"
      else go parts
    end

  and parseSelectorListForgiving (cvs : CssSyntax.component_value list) : selector_list =
    if List.null (trimWs cvs) then []
    else
      let
        val parts = splitTopCommas cvs
        fun go [] = []
          | go (p :: ps) =
              let val trimmed = trimWs p
              in
                if List.null trimmed then go ps
                else
                  ((parseComplex trimmed :: go ps)
                   handle SelectorError _ => go ps)
              end
      in
        go parts
      end

  and parseRelativeSelectorList (cvs : CssSyntax.component_value list)
      : (combinator option * complex_selector) list =
    let
      val parts = splitTopCommas cvs
      fun parseOne seg =
        case trimWs seg of
          [] => raise SelectorError "empty relative selector in :has()"
        | CssSyntax.Token (CssSyntax.Delim #">") :: rest =>
            (SOME Child, parseComplex (trimWs rest))
        | CssSyntax.Token (CssSyntax.Delim #"+") :: rest =>
            (SOME NextSibling, parseComplex (trimWs rest))
        | CssSyntax.Token (CssSyntax.Delim #"~") :: rest =>
            (SOME SubsequentSibling, parseComplex (trimWs rest))
        | other => (NONE, parseComplex other)
    in
      if List.null (trimWs cvs) then raise SelectorError "empty :has() argument"
      else List.map parseOne parts
    end

  and parseComplex (cvs : CssSyntax.component_value list) : complex_selector =
    let
      val ts0 = trimWs cvs
    in
      if List.null ts0 then raise SelectorError "empty complex selector"
      else
        let
          val (head, rest0) = parseCompound ts0
          fun loop (ts, accRev) =
            case ts of
              [] => Complex {head = head, tail = List.rev accRev}
            | _ =>
                let
                  val hadWs = case ts of CssSyntax.Token CssSyntax.Whitespace :: _ => true | _ => false
                  val tsNoWs = dropWs ts
                in
                  case tsNoWs of
                    [] => Complex {head = head, tail = List.rev accRev}
                  | CssSyntax.Token (CssSyntax.Delim #">") :: afterComb =>
                      let val (comp, rest') = parseCompound (dropWs afterComb)
                      in loop (rest', (Child, comp) :: accRev) end
                  | CssSyntax.Token (CssSyntax.Delim #"+") :: afterComb =>
                      let val (comp, rest') = parseCompound (dropWs afterComb)
                      in loop (rest', (NextSibling, comp) :: accRev) end
                  | CssSyntax.Token (CssSyntax.Delim #"~") :: afterComb =>
                      let val (comp, rest') = parseCompound (dropWs afterComb)
                      in loop (rest', (SubsequentSibling, comp) :: accRev) end
                  | _ =>
                      if hadWs then
                        let val (comp, rest') = parseCompound tsNoWs
                        in loop (rest', (Descendant, comp) :: accRev) end
                      else
                        raise SelectorError ("unexpected token in selector: " ^ CssSyntax.formatValues tsNoWs)
                end
        in
          loop (rest0, [])
        end
    end

  and parseCompound (ts0 : CssSyntax.component_value list)
      : simple_selector list * CssSyntax.component_value list =
    let
      (* Optional leading type or universal selector (with optional ns| prefix). *)
      val (typeOpt, ts1) =
        case ts0 of
          CssSyntax.Token (CssSyntax.Delim #"*") :: CssSyntax.Token (CssSyntax.Delim #"|")
            :: CssSyntax.Token (CssSyntax.Delim #"*") :: rest =>
            (SOME (Universal AnyNs), rest)
        | CssSyntax.Token (CssSyntax.Delim #"*") :: CssSyntax.Token (CssSyntax.Delim #"|")
            :: CssSyntax.Token (CssSyntax.Ident name) :: rest =>
            (SOME (TypeSel (AnyNs, name)), rest)
        | CssSyntax.Token (CssSyntax.Delim #"|") :: CssSyntax.Token (CssSyntax.Delim #"*") :: rest =>
            (SOME (Universal NoNs), rest)
        | CssSyntax.Token (CssSyntax.Delim #"|") :: CssSyntax.Token (CssSyntax.Ident name) :: rest =>
            (SOME (TypeSel (NoNs, name)), rest)
        | CssSyntax.Token (CssSyntax.Ident p) :: CssSyntax.Token (CssSyntax.Delim #"|")
            :: CssSyntax.Token (CssSyntax.Delim #"*") :: rest =>
            (SOME (Universal (PrefixNs p)), rest)
        | CssSyntax.Token (CssSyntax.Ident p) :: CssSyntax.Token (CssSyntax.Delim #"|")
            :: CssSyntax.Token (CssSyntax.Ident name) :: rest =>
            (SOME (TypeSel (PrefixNs p, name)), rest)
        | CssSyntax.Token (CssSyntax.Delim #"*") :: rest =>
            (SOME (Universal DefaultNs), rest)
        | CssSyntax.Token (CssSyntax.Ident name) :: rest =>
            (SOME (TypeSel (DefaultNs, name)), rest)
        | _ => (NONE, ts0)

      fun parseSubclassLoop (ts, accRev) =
        case ts of
          CssSyntax.Token (CssSyntax.Hash {value, isId = true}) :: rest =>
            parseSubclassLoop (rest, IdSel value :: accRev)
        | CssSyntax.Token (CssSyntax.Hash {value, isId = false}) :: _ =>
            raise SelectorError ("invalid ID selector: #" ^ value)
        | CssSyntax.Token (CssSyntax.Delim #".") :: CssSyntax.Token (CssSyntax.Ident cls) :: rest =>
            parseSubclassLoop (rest, ClassSel cls :: accRev)
        | CssSyntax.Token (CssSyntax.Delim #".") :: _ =>
            raise SelectorError "expected identifier after '.' in class selector"
        | CssSyntax.BracketBlock inner :: rest =>
            parseSubclassLoop (rest, parseAttrBracket inner :: accRev)
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.Token CssSyntax.Colon
            :: CssSyntax.Token (CssSyntax.Ident pe) :: rest =>
            parseSubclassLoop (rest, PseudoElement (asciiLower pe) :: accRev)
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.Token CssSyntax.Colon :: _ =>
            raise SelectorError "expected identifier after '::' in pseudo-element"
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.Token (CssSyntax.Ident pc) :: rest =>
            let
              val lo = asciiLower pc
              val sel =
                if isLegacyPseudoElement lo then PseudoElement lo
                else PseudoClass (parseSimplePseudo lo)
            in
              parseSubclassLoop (rest, sel :: accRev)
            end
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.FunctionBlock {name, args} :: rest =>
            let val pc = parseFunctionalPseudo (asciiLower name, args)
            in parseSubclassLoop (rest, PseudoClass pc :: accRev) end
        | CssSyntax.Token CssSyntax.Colon :: _ =>
            raise SelectorError "expected pseudo-class or pseudo-element after ':'"
        | _ => (List.rev accRev, ts)

      val initAcc = case typeOpt of SOME s => [s] | NONE => []
      val (simples, rest) = parseSubclassLoop (ts1, initAcc)
    in
      if List.null simples then
        raise SelectorError ("expected compound selector at: " ^ CssSyntax.formatValues ts0)
      else (simples, rest)
    end

  and parseSimplePseudo (lo : string) : pseudo_class =
    case lo of
      "root" => PcRoot
    | "empty" => PcEmpty
    | "first-child" => PcFirstChild
    | "last-child" => PcLastChild
    | "only-child" => PcOnlyChild
    | "first-of-type" => PcFirstOfType
    | "last-of-type" => PcLastOfType
    | "only-of-type" => PcOnlyOfType
    | "hover" => PcHover
    | "active" => PcActive
    | "focus" => PcFocus
    | "link" => PcLink
    | "visited" => PcVisited
    | "target" => PcTarget
    | _ => PcUnknown (lo, NONE)

  and parseNthOf (args : CssSyntax.component_value list) : nth * complex_selector list option =
    case parseNthPrefix args of
      NONE => raise SelectorError ("invalid An+B in :nth-child: " ^ CssSyntax.formatValues args)
    | SOME (nth, rest) =>
        (case dropWs rest of
           [] => (nth, NONE)
         | CssSyntax.Token (CssSyntax.Ident kw) :: afterOf =>
             if asciiLower kw = "of" then
               (nth, SOME (parseSelectorListStrict afterOf))
             else
               raise SelectorError ("unexpected token after An+B: " ^ kw)
         | other =>
             raise SelectorError ("unexpected tokens after An+B: " ^ CssSyntax.formatValues other))

  and parseLangArgs (args : CssSyntax.component_value list) : string list =
    let
      val parts = splitTopCommas args
      fun parseOne seg =
        case trimWs seg of
          [CssSyntax.Token (CssSyntax.Ident s)] => s
        | [CssSyntax.Token (CssSyntax.String s)] => s
        | _ => raise SelectorError ("invalid :lang() range: " ^ CssSyntax.formatValues seg)
    in
      if List.null (trimWs args) then raise SelectorError "empty :lang() argument"
      else List.map parseOne parts
    end

  and parseFunctionalPseudo (lo : string, args : CssSyntax.component_value list) : pseudo_class =
    case lo of
      "nth-child" => PcNthChild (parseNthOf args)
    | "nth-last-child" => PcNthLastChild (parseNthOf args)
    | "nth-of-type" => PcNthOfType (parseNthOnly args)
    | "nth-last-of-type" => PcNthLastOfType (parseNthOnly args)
    | "is" => PcIs (parseSelectorListForgiving args)
    | "where" => PcWhere (parseSelectorListForgiving args)
    | "not" => PcNot (parseSelectorListStrict args)
    | "has" => PcHas (parseRelativeSelectorList args)
    | "lang" => PcLang (parseLangArgs args)
    | _ => PcUnknown (lo, SOME args)

  fun parseFromValues (cvs : CssSyntax.component_value list) : selector_list =
    parseSelectorListStrict cvs

  fun parse (src : string) : selector_list =
    parseFromValues (CssSyntax.parseComponentValues src)

  (* ---- Formatting ---- *)

  fun fmtIntAscii (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun fmtNth ({a, b} : nth) : string =
    if a = 0 then fmtIntAscii b
    else if a = 2 andalso b = 1 then "odd"
    else if a = 2 andalso b = 0 then "even"
    else
      let
        val aPart =
          if a = 1 then "n"
          else if a = ~1 then "-n"
          else fmtIntAscii a ^ "n"
        val bPart =
          if b = 0 then ""
          else if b > 0 then "+" ^ Int.toString b
          else "-" ^ Int.toString (~b)
      in
        aPart ^ bPart
      end

  fun fmtNsPrefix (ns : ns_prefix) : string =
    case ns of
      AnyNs => "*|"
    | NoNs => "|"
    | DefaultNs => ""
    | PrefixNs p => CssSyntax.formatValues [CssSyntax.Token (CssSyntax.Ident p)] ^ "|"

  fun fmtIdent (s : string) : string =
    CssSyntax.formatValues [CssSyntax.Token (CssSyntax.Ident s)]

  fun fmtString (s : string) : string =
    CssSyntax.formatValues [CssSyntax.Token (CssSyntax.String s)]

  fun fmtCombinator (c : combinator) : string =
    case c of
      Descendant => " "
    | Child => " > "
    | NextSibling => " + "
    | SubsequentSibling => " ~ "

  fun fmtSimple (s : simple_selector) : string =
    case s of
      Universal ns => fmtNsPrefix ns ^ "*"
    | TypeSel (ns, name) => fmtNsPrefix ns ^ fmtIdent name
    | IdSel id => "#" ^ fmtIdent id
    | ClassSel cls => "." ^ fmtIdent cls
    | AttrSel {ns, name, op_, case_} =>
        let
          val opStr =
            case op_ of
              AttrExists => ""
            | AttrEq v => "=" ^ fmtString v
            | AttrIncludes v => "~=" ^ fmtString v
            | AttrDashMatch v => "|=" ^ fmtString v
            | AttrPrefix v => "^=" ^ fmtString v
            | AttrSuffix v => "$=" ^ fmtString v
            | AttrSubstr v => "*=" ^ fmtString v
          val caseStr =
            case (op_, case_) of
              (AttrExists, _) => ""
            | (_, CaseSensitive) => ""
            | (_, CaseInsensitive) => " i"
        in
          "[" ^ fmtNsPrefix ns ^ fmtIdent name ^ opStr ^ caseStr ^ "]"
        end
    | PseudoElement pe => "::" ^ fmtIdent pe
    | PseudoClass pc => fmtPseudoClass pc

  and fmtPseudoClass (pc : pseudo_class) : string =
    case pc of
      PcRoot => ":root"
    | PcEmpty => ":empty"
    | PcFirstChild => ":first-child"
    | PcLastChild => ":last-child"
    | PcOnlyChild => ":only-child"
    | PcFirstOfType => ":first-of-type"
    | PcLastOfType => ":last-of-type"
    | PcOnlyOfType => ":only-of-type"
    | PcNthChild (nth, NONE) => ":nth-child(" ^ fmtNth nth ^ ")"
    | PcNthChild (nth, SOME sels) => ":nth-child(" ^ fmtNth nth ^ " of " ^ toString sels ^ ")"
    | PcNthLastChild (nth, NONE) => ":nth-last-child(" ^ fmtNth nth ^ ")"
    | PcNthLastChild (nth, SOME sels) => ":nth-last-child(" ^ fmtNth nth ^ " of " ^ toString sels ^ ")"
    | PcNthOfType nth => ":nth-of-type(" ^ fmtNth nth ^ ")"
    | PcNthLastOfType nth => ":nth-last-of-type(" ^ fmtNth nth ^ ")"
    | PcIs sels => ":is(" ^ toString sels ^ ")"
    | PcWhere sels => ":where(" ^ toString sels ^ ")"
    | PcNot sels => ":not(" ^ toString sels ^ ")"
    | PcHas rels =>
        ":has(" ^ String.concatWith ", " (List.map fmtRelative rels) ^ ")"
    | PcLang langs =>
        let
          fun fmtLang s =
            if containsSubstring ("*", s) orelse hasCssWs s then fmtString s
            else fmtIdent s
        in
          ":lang(" ^ String.concatWith ", " (List.map fmtLang langs) ^ ")"
        end
    | PcHover => ":hover"
    | PcActive => ":active"
    | PcFocus => ":focus"
    | PcLink => ":link"
    | PcVisited => ":visited"
    | PcTarget => ":target"
    | PcUnknown (name, NONE) => ":" ^ fmtIdent name
    | PcUnknown (name, SOME args) => ":" ^ fmtIdent name ^ "(" ^ CssSyntax.formatValues args ^ ")"

  and fmtRelative (combOpt : combinator option, csel : complex_selector) : string =
    case combOpt of
      NONE => fmtComplex csel
    | SOME Child => "> " ^ fmtComplex csel
    | SOME NextSibling => "+ " ^ fmtComplex csel
    | SOME SubsequentSibling => "~ " ^ fmtComplex csel
    | SOME Descendant => fmtComplex csel

  and fmtCompound (comp : compound_selector) : string =
    String.concat (List.map fmtSimple comp)

  and fmtComplex (Complex {head, tail}) : string =
    fmtCompound head
    ^ String.concat (List.map (fn (c, comp) => fmtCombinator c ^ fmtCompound comp) tail)

  and toString (sels : selector_list) : string =
    String.concatWith ", " (List.map fmtComplex sels)

  (* ---- Specificity (Selectors Level 4 section 16) ---- *)

  val zeroSpec : specificity = {a = 0, b = 0, c = 0}

  fun addSpec ({a = a1, b = b1, c = c1} : specificity, {a = a2, b = b2, c = c2} : specificity)
      : specificity =
    {a = a1 + a2, b = b1 + b2, c = c1 + c2}

  fun compareSpecificity ({a = a1, b = b1, c = c1} : specificity, {a = a2, b = b2, c = c2} : specificity)
      : order =
    case Int.compare (a1, a2) of
      EQUAL =>
        (case Int.compare (b1, b2) of
           EQUAL => Int.compare (c1, c2)
         | ord => ord)
    | ord => ord

  fun maxSpec (specs : specificity list) : specificity =
    List.foldl (fn (s, best) =>
      case compareSpecificity (s, best) of
        GREATER => s
      | _ => best) zeroSpec specs

  fun specOfSimple (s : simple_selector) : specificity =
    case s of
      Universal _ => zeroSpec
    | TypeSel _ => {a = 0, b = 0, c = 1}
    | IdSel _ => {a = 1, b = 0, c = 0}
    | ClassSel _ => {a = 0, b = 1, c = 0}
    | AttrSel _ => {a = 0, b = 1, c = 0}
    | PseudoElement _ => {a = 0, b = 0, c = 1}
    | PseudoClass pc =>
        (case pc of
           PcWhere _ => zeroSpec
         | PcIs sels => maxSpec (List.map specOfComplex sels)
         | PcNot sels => maxSpec (List.map specOfComplex sels)
         | PcHas rels => maxSpec (List.map (fn (_, cs) => specOfComplex cs) rels)
         | PcNthChild (_, SOME sels) =>
             addSpec ({a = 0, b = 1, c = 0}, maxSpec (List.map specOfComplex sels))
         | PcNthLastChild (_, SOME sels) =>
             addSpec ({a = 0, b = 1, c = 0}, maxSpec (List.map specOfComplex sels))
         | _ => {a = 0, b = 1, c = 0})

  and specOfCompound (comp : compound_selector) : specificity =
    List.foldl (fn (s, acc) => addSpec (acc, specOfSimple s)) zeroSpec comp

  and specOfComplex (Complex {head, tail}) : specificity =
    List.foldl (fn ((_, comp), acc) => addSpec (acc, specOfCompound comp))
      (specOfCompound head) tail

  fun specificityOf (sels : selector_list) : specificity list =
    List.map specOfComplex sels

  (* ---- XML cursor matching ---- *)

  fun lookupNs (nsList : (string option * string) list, key : string option) : string option =
    case nsList of
      [] => NONE
    | (k, u) :: rest => if k = key then SOME u else lookupNs (rest, key)

  fun matchesElementNs (env : match_env, ns : ns_prefix, elemUri : string option) : bool =
    case ns of
      AnyNs => true
    | NoNs => not (Option.isSome elemUri)
    | DefaultNs =>
        (case lookupNs (#namespaces env, NONE) of
           NONE => true
         | SOME defUri => elemUri = SOME defUri)
    | PrefixNs p =>
        (case lookupNs (#namespaces env, SOME p) of
           NONE => false
         | SOME uri => elemUri = SOME uri)

  fun matchesAttrNs (env : match_env, ns : ns_prefix, attrUri : string option) : bool =
    case ns of
      AnyNs => true
    | NoNs => not (Option.isSome attrUri)
    | DefaultNs => not (Option.isSome attrUri)
    | PrefixNs p =>
        (case lookupNs (#namespaces env, SOME p) of
           NONE => false
         | SOME uri => attrUri = SOME uri)

  fun normCase (CaseSensitive, s) = s
    | normCase (CaseInsensitive, s) = asciiLower s

  fun matchAttrValue (op_ : attr_op, case_ : attr_case, rawVal : string) : bool =
    case op_ of
      AttrExists => true
    | AttrEq target => normCase (case_, rawVal) = normCase (case_, target)
    | AttrIncludes target =>
        if target = "" orelse hasCssWs target then false
        else
          let val t = normCase (case_, target)
          in List.exists (fn w => normCase (case_, w) = t) (splitCssWs rawVal) end
    | AttrDashMatch target =>
        let
          val v = normCase (case_, rawVal)
          val t = normCase (case_, target)
        in
          v = t orelse String.isPrefix (t ^ "-") v
        end
    | AttrPrefix target =>
        target <> "" andalso String.isPrefix (normCase (case_, target)) (normCase (case_, rawVal))
    | AttrSuffix target =>
        target <> "" andalso String.isSuffix (normCase (case_, target)) (normCase (case_, rawVal))
    | AttrSubstr target =>
        target <> "" andalso containsSubstring (normCase (case_, target), normCase (case_, rawVal))

  fun hasElementId (elem : Xml.element, target : string) : bool =
    List.exists (fn {name, value, attrType, ...} =>
      value = target
      andalso ((not (Option.isSome (#uri name)) andalso #localName name = "id")
               orelse (#uri name = SOME XmlName.xmlNamespace andalso #localName name = "id")
               orelse attrType = XmlDtd.Id))
      (#attributes elem)

  fun hasElementClass (elem : Xml.element, cls : string) : bool =
    cls <> ""
    andalso List.exists (fn {name, value, ...} =>
      not (Option.isSome (#uri name))
      andalso #localName name = "class"
      andalso List.exists (fn w => w = cls) (splitCssWs value))
      (#attributes elem)

  fun precedingElementSiblings (cur : XmlCursor.cursor) : XmlCursor.cursor list =
    List.filter (fn c => Option.isSome (XmlCursor.currentElement c))
      (XmlCursor.precedingSiblings cur)

  fun followingElementSiblings (cur : XmlCursor.cursor) : XmlCursor.cursor list =
    List.filter (fn c => Option.isSome (XmlCursor.currentElement c))
      (XmlCursor.followingSiblings cur)

  fun prevElementSibling (cur : XmlCursor.cursor) : XmlCursor.cursor option =
    case XmlCursor.prevSibling cur of
      NONE => NONE
    | SOME p =>
        if Option.isSome (XmlCursor.currentElement p) then SOME p
        else prevElementSibling p

  fun nextElementSibling (cur : XmlCursor.cursor) : XmlCursor.cursor option =
    case XmlCursor.nextSibling cur of
      NONE => NONE
    | SOME n =>
        if Option.isSome (XmlCursor.currentElement n) then SOME n
        else nextElementSibling n

  fun matchesNth ({a, b} : nth, idx : int) : bool =
    if idx < 1 then false
    else if a = 0 then idx = b
    else if a > 0 then idx >= b andalso Int.rem (idx - b, a) = 0
    else idx <= b andalso Int.rem (b - idx, ~a) = 0

  fun sameElementType (c1 : XmlCursor.cursor, elem : Xml.element) : bool =
    case XmlCursor.currentElement c1 of
      SOME e1 => XmlName.equalExpanded (#name e1, #name elem)
    | NONE => false

  fun effectiveLang (cur : XmlCursor.cursor) : string option =
    case XmlCursor.xmlLang cur of
      SOME l => SOME l
    | NONE =>
        let
          fun findInAncs [] = NONE
            | findInAncs (c :: rest) =
                (case XmlCursor.currentElement c of
                   NONE => findInAncs rest
                 | SOME e =>
                     let
                       fun findAttr [] = NONE
                         | findAttr ({name, value, ...} :: attrs) =
                             if not (Option.isSome (#uri name)) andalso #localName name = "lang"
                             then SOME value
                             else findAttr attrs
                     in
                       case findAttr (#attributes e) of
                         SOME "" => NONE
                       | SOME v => SOME v
                       | NONE => findInAncs rest
                     end)
        in
          findInAncs (XmlCursor.ancestorsOrSelf cur)
        end

  fun matchLangRange (langTag : string, range : string) : bool =
    let
      val l = asciiLower langTag
      val r = asciiLower range
    in
      if r = "*" then l <> ""
      else if String.isPrefix "*-" r then
        let val suffix = String.extract (r, 1, NONE)
        in String.isSuffix suffix l orelse containsSubstring (suffix ^ "-", l) end
      else l = r orelse String.isPrefix (r ^ "-") l
    end

  fun hasActiveState (env : match_env, st : string) : bool =
    List.exists (fn s => asciiLower s = st) (#activeStates env)

  fun isEmptyElement (elem : Xml.element) : bool =
    not (List.exists (fn n =>
      case n of
        Xml.Element _ => true
      | Xml.Text s => String.size s > 0
      | Xml.UnexpandedEntity _ => true
      | Xml.Comment _ => false
      | Xml.PI _ => false) (#children elem))

  fun matchSimple (env : match_env) (sel : simple_selector, cur : XmlCursor.cursor, elem : Xml.element) : bool =
    case sel of
      Universal ns => matchesElementNs (env, ns, #uri (#name elem))
    | TypeSel (ns, localName) =>
        #localName (#name elem) = localName
        andalso matchesElementNs (env, ns, #uri (#name elem))
    | IdSel id => hasElementId (elem, id)
    | ClassSel cls => hasElementClass (elem, cls)
    | AttrSel {ns, name, op_, case_} =>
        List.exists (fn {name = aname, value, ...} =>
          #localName aname = name
          andalso matchesAttrNs (env, ns, #uri aname)
          andalso matchAttrValue (op_, case_, value))
          (#attributes elem)
    | PseudoElement _ => false
    | PseudoClass pc => matchPseudoClass env (pc, cur, elem)

  and matchPseudoClass (env : match_env) (pc : pseudo_class, cur : XmlCursor.cursor, elem : Xml.element) : bool =
    case pc of
      PcRoot => not (Option.isSome (XmlCursor.parent cur))
    | PcEmpty => isEmptyElement elem
    | PcFirstChild => not (Option.isSome (prevElementSibling cur))
    | PcLastChild => not (Option.isSome (nextElementSibling cur))
    | PcOnlyChild =>
        not (Option.isSome (prevElementSibling cur))
        andalso not (Option.isSome (nextElementSibling cur))
    | PcFirstOfType =>
        not (List.exists (fn s => sameElementType (s, elem)) (precedingElementSiblings cur))
    | PcLastOfType =>
        not (List.exists (fn s => sameElementType (s, elem)) (followingElementSiblings cur))
    | PcOnlyOfType =>
        not (List.exists (fn s => sameElementType (s, elem)) (precedingElementSiblings cur))
        andalso not (List.exists (fn s => sameElementType (s, elem)) (followingElementSiblings cur))
    | PcNthChild (nth, NONE) =>
        matchesNth (nth, 1 + List.length (precedingElementSiblings cur))
    | PcNthChild (nth, SOME sels) =>
        matchList env (sels, cur)
        andalso
        let
          val prevMatching =
            List.filter (fn s => matchList env (sels, s)) (precedingElementSiblings cur)
        in
          matchesNth (nth, 1 + List.length prevMatching)
        end
    | PcNthLastChild (nth, NONE) =>
        matchesNth (nth, 1 + List.length (followingElementSiblings cur))
    | PcNthLastChild (nth, SOME sels) =>
        matchList env (sels, cur)
        andalso
        let
          val nextMatching =
            List.filter (fn s => matchList env (sels, s)) (followingElementSiblings cur)
        in
          matchesNth (nth, 1 + List.length nextMatching)
        end
    | PcNthOfType nth =>
        let
          val prevSame =
            List.filter (fn s => sameElementType (s, elem)) (precedingElementSiblings cur)
        in
          matchesNth (nth, 1 + List.length prevSame)
        end
    | PcNthLastOfType nth =>
        let
          val nextSame =
            List.filter (fn s => sameElementType (s, elem)) (followingElementSiblings cur)
        in
          matchesNth (nth, 1 + List.length nextSame)
        end
    | PcIs sels => matchList env (sels, cur)
    | PcWhere sels => matchList env (sels, cur)
    | PcNot sels => not (matchList env (sels, cur))
    | PcHas rels => List.exists (fn r => matchHasRelative env (r, cur)) rels
    | PcLang ranges =>
        (case effectiveLang cur of
           NONE => false
         | SOME langTag => List.exists (fn r => matchLangRange (langTag, r)) ranges)
    | PcTarget =>
        (case #targetId env of
           SOME tid => hasElementId (elem, tid)
         | NONE => false)
    | PcHover => hasActiveState (env, "hover")
    | PcActive => hasActiveState (env, "active")
    | PcFocus => hasActiveState (env, "focus")
    | PcLink => hasActiveState (env, "link")
    | PcVisited => hasActiveState (env, "visited")
    | PcUnknown _ => false

  and matchCompound (env : match_env) (comp : compound_selector, cur : XmlCursor.cursor) : bool =
    case XmlCursor.currentElement cur of
      NONE => false
    | SOME elem => List.all (fn s => matchSimple env (s, cur, elem)) comp

  and stepForward (comb : combinator, cur : XmlCursor.cursor) : XmlCursor.cursor list =
    case comb of
      Descendant =>
        List.filter (fn c => Option.isSome (XmlCursor.currentElement c))
          (XmlCursor.descendants cur)
    | Child => XmlCursor.childElements cur
    | NextSibling =>
        (case nextElementSibling cur of
           SOME n => [n]
         | NONE => [])
    | SubsequentSibling => followingElementSiblings cur

  and matchHasRelative (env : match_env)
      ((combOpt, Complex {head, tail}) : combinator option * complex_selector, anchor : XmlCursor.cursor) : bool =
    let
      val firstComb = Option.getOpt (combOpt, Descendant)
      fun advance ([], cur) = true
        | advance ((comb, comp) :: rest, cur) =
            List.exists (fn nxt =>
              matchCompound env (comp, nxt) andalso advance (rest, nxt))
              (stepForward (comb, cur))
    in
      List.exists (fn firstNode =>
        matchCompound env (head, firstNode) andalso advance (tail, firstNode))
        (stepForward (firstComb, anchor))
    end

  and matchComplex (env : match_env) (Complex {head, tail}, cur : XmlCursor.cursor) : bool =
    let
      (* Reverse chain so matching runs right-to-left from subject element. *)
      fun reverseSteps (prevComp, [], acc) = (prevComp, acc)
        | reverseSteps (prevComp, (comb, nextComp) :: rest, acc) =
            reverseSteps (nextComp, rest, (comb, prevComp) :: acc)
      val (subjectComp, revChain) = reverseSteps (head, tail, [])

      fun walkBack ([], _) = true
        | walkBack ((comb, comp) :: rest, nodeCur) =
            (case comb of
               Child =>
                 (case XmlCursor.parent nodeCur of
                    NONE => false
                  | SOME p => matchCompound env (comp, p) andalso walkBack (rest, p))
             | Descendant =>
                 List.exists (fn anc =>
                   matchCompound env (comp, anc) andalso walkBack (rest, anc))
                   (XmlCursor.ancestors nodeCur)
             | NextSibling =>
                 (case prevElementSibling nodeCur of
                    NONE => false
                  | SOME p => matchCompound env (comp, p) andalso walkBack (rest, p))
             | SubsequentSibling =>
                 List.exists (fn sib =>
                   matchCompound env (comp, sib) andalso walkBack (rest, sib))
                   (precedingElementSiblings nodeCur))
    in
      matchCompound env (subjectComp, cur) andalso walkBack (revChain, cur)
    end

  and matchList (env : match_env) (sels : selector_list, cur : XmlCursor.cursor) : bool =
    List.exists (fn csel => matchComplex env (csel, cur)) sels

  fun matches (env : match_env) (sels : selector_list, cur : XmlCursor.cursor) : bool =
    matchList env (sels, cur)

  fun allElementCursors (doc : Xml.document) : XmlCursor.cursor list =
    List.filter (fn c => Option.isSome (XmlCursor.currentElement c))
      (XmlCursor.descendantsOrSelf (XmlCursor.fromDocument doc))

  fun queryAll (env : match_env) (sels : selector_list, doc : Xml.document) : XmlCursor.cursor list =
    List.filter (fn cur => matchList env (sels, cur)) (allElementCursors doc)

  fun queryFirst (env : match_env) (sels : selector_list, doc : Xml.document) : XmlCursor.cursor option =
    let
      fun search [] = NONE
        | search (cur :: rest) =
            if matchList env (sels, cur) then SOME cur else search rest
    in
      search (allElementCursors doc)
    end
end
