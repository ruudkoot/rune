(* CSS Selectors Level 3 and Level 4 parser, specificity calculator,
   and formatter (DOM matching lives in functor CssSelectFn). *)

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

  datatype attr_case = CaseDefault | CaseSensitive | CaseInsensitive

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

  val asciiLower = Ascii.toLower
  val isCssWsChar = Ascii.isSpace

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
        [] => AttrSel {ns = ns, name = name, op_ = AttrExists, case_ = CaseDefault}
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
                [] => CaseDefault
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

  val maxSelectorDepth = 127

  exception SelectorDepthExceeded

  fun isLegacyPseudoElement (lo : string) : bool =
    lo = "before" orelse lo = "after" orelse lo = "first-line" orelse lo = "first-letter"

  fun compoundHasPseudoElement (comp : simple_selector list) : bool =
    List.exists (fn PseudoElement _ => true | _ => false) comp

  fun parseSelectorListStrict (depth : int, allowPE : bool, inHas : bool, cvs : CssSyntax.component_value list)
      : selector_list =
    if depth > maxSelectorDepth then
      raise SelectorDepthExceeded
    else
      let
        val parts = splitTopCommas cvs
        fun go ([], accRev) = List.rev accRev
          | go (p :: ps, accRev) =
              let val trimmed = trimWs p
              in
                if List.null trimmed then raise SelectorError "empty selector in selector list"
                else go (ps, parseComplex (depth, allowPE, inHas, trimmed) :: accRev)
              end
      in
        if List.null (trimWs cvs) then raise SelectorError "empty selector list"
        else go (parts, [])
      end

  and parseSelectorListForgiving (depth : int, allowPE : bool, inHas : bool, cvs : CssSyntax.component_value list)
      : selector_list =
    if depth > maxSelectorDepth then
      raise SelectorDepthExceeded
    else if List.null (trimWs cvs) then []
    else
      let
        val parts = splitTopCommas cvs
        fun go ([], accRev) = List.rev accRev
          | go (p :: ps, accRev) =
              let val trimmed = trimWs p
              in
                if List.null trimmed then go (ps, accRev)
                else
                  let
                    val resOpt =
                      (SOME (parseComplex (depth, allowPE, inHas, trimmed)))
                      handle SelectorError _ => NONE
                  in
                    case resOpt of
                      SOME cs => go (ps, cs :: accRev)
                    | NONE => go (ps, accRev)
                  end
              end
      in
        go (parts, [])
      end

  and parseRelativeSelectorList (depth : int, cvs : CssSyntax.component_value list)
      : (combinator option * complex_selector) list =
    if depth > maxSelectorDepth then
      raise SelectorDepthExceeded
    else
      let
        val parts = splitTopCommas cvs
        fun parseOne seg =
          case trimWs seg of
            [] => raise SelectorError "empty relative selector in :has()"
          | CssSyntax.Token (CssSyntax.Delim #">") :: rest =>
              (SOME Child, parseComplex (depth, false, true, trimWs rest))
          | CssSyntax.Token (CssSyntax.Delim #"+") :: rest =>
              (SOME NextSibling, parseComplex (depth, false, true, trimWs rest))
          | CssSyntax.Token (CssSyntax.Delim #"~") :: rest =>
              (SOME SubsequentSibling, parseComplex (depth, false, true, trimWs rest))
          | other => (NONE, parseComplex (depth, false, true, other))
      in
        if List.null (trimWs cvs) then raise SelectorError "empty :has() argument"
        else List.map parseOne parts
      end

  and parseComplex (depth : int, allowPE : bool, inHas : bool, cvs : CssSyntax.component_value list)
      : complex_selector =
    let
      val ts0 = trimWs cvs
    in
      if List.null ts0 then raise SelectorError "empty complex selector"
      else
        let
          val (head, rest0) = parseCompound (depth, allowPE, inHas, ts0)
          fun rejectNonSubjectPE comp =
            if compoundHasPseudoElement comp then
              raise SelectorError "pseudo-element only allowed on subject compound selector"
            else ()
          fun loop (prevComp, ts, accRev) =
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
                      let
                        val () = rejectNonSubjectPE prevComp
                        val (comp, rest') = parseCompound (depth, allowPE, inHas, dropWs afterComb)
                      in loop (comp, rest', (Child, comp) :: accRev) end
                  | CssSyntax.Token (CssSyntax.Delim #"+") :: afterComb =>
                      let
                        val () = rejectNonSubjectPE prevComp
                        val (comp, rest') = parseCompound (depth, allowPE, inHas, dropWs afterComb)
                      in loop (comp, rest', (NextSibling, comp) :: accRev) end
                  | CssSyntax.Token (CssSyntax.Delim #"~") :: afterComb =>
                      let
                        val () = rejectNonSubjectPE prevComp
                        val (comp, rest') = parseCompound (depth, allowPE, inHas, dropWs afterComb)
                      in loop (comp, rest', (SubsequentSibling, comp) :: accRev) end
                  | _ =>
                      if hadWs then
                        let
                          val () = rejectNonSubjectPE prevComp
                          val (comp, rest') = parseCompound (depth, allowPE, inHas, tsNoWs)
                        in loop (comp, rest', (Descendant, comp) :: accRev) end
                      else
                        raise SelectorError ("unexpected token in selector: " ^ CssSyntax.formatValues tsNoWs)
                end
        in
          loop (head, rest0, [])
        end
    end

  and parseCompound (depth : int, allowPE : bool, inHas : bool, ts0 : CssSyntax.component_value list)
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

      fun checkNoPriorPE seenPE =
        if seenPE then
          raise SelectorError "selector cannot follow a pseudo-element in compound selector"
        else ()

      fun parseSubclassLoop (ts, seenPE, accRev) =
        case ts of
          CssSyntax.Token (CssSyntax.Hash {value, isId = true}) :: rest =>
            (checkNoPriorPE seenPE;
             parseSubclassLoop (rest, seenPE, IdSel value :: accRev))
        | CssSyntax.Token (CssSyntax.Hash {value, isId = false}) :: _ =>
            raise SelectorError ("invalid ID selector: #" ^ value)
        | CssSyntax.Token (CssSyntax.Delim #".") :: CssSyntax.Token (CssSyntax.Ident cls) :: rest =>
            (checkNoPriorPE seenPE;
             parseSubclassLoop (rest, seenPE, ClassSel cls :: accRev))
        | CssSyntax.Token (CssSyntax.Delim #".") :: _ =>
            raise SelectorError "expected identifier after '.' in class selector"
        | CssSyntax.BracketBlock inner :: rest =>
            (checkNoPriorPE seenPE;
             parseSubclassLoop (rest, seenPE, parseAttrBracket inner :: accRev))
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.Token CssSyntax.Colon
            :: CssSyntax.Token (CssSyntax.Ident pe) :: rest =>
            if not allowPE orelse seenPE then
              raise SelectorError ("pseudo-element ::" ^ pe ^ " not allowed here")
            else
              parseSubclassLoop (rest, true, PseudoElement (asciiLower pe) :: accRev)
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.Token CssSyntax.Colon :: _ =>
            raise SelectorError "expected identifier after '::' in pseudo-element"
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.Token (CssSyntax.Ident pc) :: rest =>
            let
              val lo = asciiLower pc
            in
              if isLegacyPseudoElement lo then
                if not allowPE orelse seenPE then
                  raise SelectorError ("pseudo-element :" ^ pc ^ " not allowed here")
                else
                  parseSubclassLoop (rest, true, PseudoElement lo :: accRev)
              else
                parseSubclassLoop (rest, seenPE, PseudoClass (parseSimplePseudo lo) :: accRev)
            end
        | CssSyntax.Token CssSyntax.Colon :: CssSyntax.FunctionBlock {name, args} :: rest =>
            (checkNoPriorPE seenPE;
             let val pc = parseFunctionalPseudo (depth, inHas, asciiLower name, args)
             in parseSubclassLoop (rest, seenPE, PseudoClass pc :: accRev) end)
        | CssSyntax.Token CssSyntax.Colon :: _ =>
            raise SelectorError "expected pseudo-class or pseudo-element after ':'"
        | _ => (List.rev accRev, ts)

      val initAcc = case typeOpt of SOME s => [s] | NONE => []
      val (simples, rest) = parseSubclassLoop (ts1, false, initAcc)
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

  and parseNthOf (depth : int, inHas : bool, args : CssSyntax.component_value list)
      : nth * complex_selector list option =
    case parseNthPrefix args of
      NONE => raise SelectorError ("invalid An+B in :nth-child: " ^ CssSyntax.formatValues args)
    | SOME (nth, rest) =>
        (case dropWs rest of
           [] => (nth, NONE)
         | CssSyntax.Token (CssSyntax.Ident kw) :: afterOf =>
             if asciiLower kw = "of" then
               (nth, SOME (parseSelectorListStrict (depth + 1, false, inHas, afterOf)))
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

  and parseFunctionalPseudo (depth : int, inHas : bool, lo : string, args : CssSyntax.component_value list)
      : pseudo_class =
    case lo of
      "nth-child" => PcNthChild (parseNthOf (depth, inHas, args))
    | "nth-last-child" => PcNthLastChild (parseNthOf (depth, inHas, args))
    | "nth-of-type" => PcNthOfType (parseNthOnly args)
    | "nth-last-of-type" => PcNthLastOfType (parseNthOnly args)
    | "is" => PcIs (parseSelectorListForgiving (depth + 1, false, inHas, args))
    | "where" => PcWhere (parseSelectorListForgiving (depth + 1, false, inHas, args))
    | "not" => PcNot (parseSelectorListStrict (depth + 1, false, inHas, args))
    | "has" =>
        if inHas then raise SelectorError "nested :has() is not allowed"
        else PcHas (parseRelativeSelectorList (depth + 1, args))
    | "lang" => PcLang (parseLangArgs args)
    | _ => PcUnknown (lo, SOME args)

  fun parseFromValues (cvs : CssSyntax.component_value list) : selector_list =
    parseSelectorListStrict (0, true, false, cvs)
    handle SelectorDepthExceeded => raise SelectorError "selector nesting depth exceeded"

  fun parse (src : string) : selector_list =
    parseFromValues (CssSyntax.parseComponentValues src)

  (* ---- Formatting ---- *)

  fun fmtIntAscii (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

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
          else fmtIntAscii b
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
            | (_, CaseDefault) => ""
            | (_, CaseSensitive) => " s"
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
end
