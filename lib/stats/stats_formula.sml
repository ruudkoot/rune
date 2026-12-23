(* Wilkinson/R/lme4/survival statistical formula AST, depth- and term-bounded
   parser, contrast matrices, and polynomial/spline basis builders.

   Implements: STATS_FORMULA *)
structure StatsFormula :> STATS_FORMULA =
struct
  structure T = Tensor
  structure D = TensorDtype

  datatype contrast_kind =
      ContrastTreatment of string option
    | ContrastSum
    | ContrastHelmert
    | ContrastPoly
    | ContrastDiff

  datatype lhs =
      LhsVar of string
    | LhsTransform of string * string
    | LhsSurv of {time : string, event : string}
    | LhsSurvInterval of {startCol : string, stopCol : string, event : string}
    | LhsNone

  datatype random_term = RandomTerm of {
    intercept : bool,
    slopes : string list,
    group : string list,
    correlated : bool
  }

  datatype smooth_kind = SmoothBspline | SmoothCubic | SmoothNatural | SmoothThinPlate

  datatype ident_expr =
      ExprVar of string
    | ExprConst of real
    | ExprNeg of ident_expr
    | ExprAdd of ident_expr * ident_expr
    | ExprSub of ident_expr * ident_expr
    | ExprMul of ident_expr * ident_expr
    | ExprDiv of ident_expr * ident_expr
    | ExprPow of ident_expr * ident_expr
    | ExprCall of string * ident_expr

  datatype term_factor =
      FactorVar of string
    | FactorTransform of string * string
    | FactorIdent of string * ident_expr
    | FactorContrast of string * contrast_kind
    | FactorPoly of {var : string, degree : int, orthogonal : bool}
    | FactorBspline of {var : string, df : int, degree : int}
    | FactorNatSpline of {var : string, df : int}
    | FactorSmooth of {var : string, kind : smooth_kind, df : int}

  datatype formula = Formula of {
    lhs : lhs,
    intercept : bool,
    terms : term_factor list list,
    excluded : term_factor list list,
    randoms : random_term list,
    smooths : {var : string, kind : smooth_kind, df : int} list,
    offset : string option,
    contrasts : (string * contrast_kind) list,
    hasDot : bool
  }

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | TensorError.TensorError {code, message} =>
             let
               val sc =
                 case code of
                   TensorError.NonFiniteInput => StatsError.NonFiniteInput
                 | TensorError.ShapeMismatch => StatsError.ShapeMismatch
                 | TensorError.BroadcastError => StatsError.ShapeMismatch
                 | TensorError.InvalidShape => StatsError.ShapeMismatch
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  (* ---- Lexer ---- *)

  datatype tok_kind =
      Tilde
    | Plus
    | Minus
    | Star
    | Slash
    | Colon
    | Caret
    | BarBar
    | Bar
    | LParen
    | RParen
    | Comma
    | Eq
    | Str of string
    | Int of int
    | Real of real
    | Ident of string
    | Eof

  type tok = {kind : tok_kind, startPos : int, endPos : int}

  fun isIdentStart (c : char) : bool =
    Char.isAlpha c orelse c = #"_"

  fun isIdentCont (c : char) : bool =
    Char.isAlphaNum c orelse c = #"_" orelse c = #"."

  fun tokenize (lim : StatsError.limits) (src : string) : tok list =
    let
      val n = String.size src
      val () =
        if IntInf.fromInt n > #maxBytes lim then
          StatsError.fail (StatsError.LimitExceeded, "formula string exceeds maxBytes")
        else ()
      fun sub i = String.sub (src, i)
      fun skipWs i =
        if i < n andalso Char.isSpace (sub i) then skipWs (i + 1) else i
      fun scanIdent i =
        if i < n andalso isIdentCont (sub i) then scanIdent (i + 1) else i
      fun scanDigits i =
        if i < n andalso Char.isDigit (sub i) then scanDigits (i + 1) else i
      fun scanString (quoteChar : char, i : int, acc : char list) : string * int =
        if i >= n then
          StatsError.fail (StatsError.InvalidFormula, "unterminated string literal in formula")
        else
          let val c = sub i
          in
            if c = quoteChar then (String.implode (List.rev acc), i + 1)
            else if c = #"\\" then
              if i + 1 >= n then
                StatsError.fail (StatsError.InvalidFormula, "unterminated escape in formula string")
              else scanString (quoteChar, i + 2, sub (i + 1) :: acc)
            else scanString (quoteChar, i + 1, c :: acc)
          end
      fun loop (i0, depth, acc) =
        let val i = skipWs i0
        in
          if i >= n then List.rev ({kind = Eof, startPos = n, endPos = n} :: acc)
          else
            let val c = sub i
            in
              case c of
                #"~" => loop (i + 1, depth, {kind = Tilde, startPos = i, endPos = i + 1} :: acc)
              | #"+" => loop (i + 1, depth, {kind = Plus, startPos = i, endPos = i + 1} :: acc)
              | #"-" => loop (i + 1, depth, {kind = Minus, startPos = i, endPos = i + 1} :: acc)
              | #"*" => loop (i + 1, depth, {kind = Star, startPos = i, endPos = i + 1} :: acc)
              | #"/" => loop (i + 1, depth, {kind = Slash, startPos = i, endPos = i + 1} :: acc)
              | #":" => loop (i + 1, depth, {kind = Colon, startPos = i, endPos = i + 1} :: acc)
              | #"^" => loop (i + 1, depth, {kind = Caret, startPos = i, endPos = i + 1} :: acc)
              | #"," => loop (i + 1, depth, {kind = Comma, startPos = i, endPos = i + 1} :: acc)
              | #"=" => loop (i + 1, depth, {kind = Eq, startPos = i, endPos = i + 1} :: acc)
              | #"(" =>
                  let val d' = depth + 1
                  in
                    if d' > #maxFormulaDepth lim then
                      StatsError.fail (StatsError.LimitExceeded, "formula nesting exceeds maxFormulaDepth")
                    else
                      loop (i + 1, d', {kind = LParen, startPos = i, endPos = i + 1} :: acc)
                  end
              | #")" =>
                  let val d' = depth - 1
                  in
                    if d' < 0 then
                      StatsError.fail (StatsError.InvalidFormula, "unmatched ')' in formula")
                    else
                      loop (i + 1, d', {kind = RParen, startPos = i, endPos = i + 1} :: acc)
                  end
              | #"|" =>
                  if i + 1 < n andalso sub (i + 1) = #"|" then
                    loop (i + 2, depth, {kind = BarBar, startPos = i, endPos = i + 2} :: acc)
                  else
                    loop (i + 1, depth, {kind = Bar, startPos = i, endPos = i + 1} :: acc)
              | #"\"" =>
                  let val (s, j) = scanString (#"\"", i + 1, [])
                  in loop (j, depth, {kind = Str s, startPos = i, endPos = j} :: acc) end
              | #"'" =>
                  let val (s, j) = scanString (#"'", i + 1, [])
                  in loop (j, depth, {kind = Str s, startPos = i, endPos = j} :: acc) end
              | #"." =>
                  if i + 1 < n andalso Char.isDigit (sub (i + 1)) then
                    let
                      val j0 = scanDigits (i + 1)
                      val j =
                        if j0 < n andalso (sub j0 = #"e" orelse sub j0 = #"E") then
                          let
                            val k0 = j0 + 1
                            val k1 = if k0 < n andalso (sub k0 = #"+" orelse sub k0 = #"-" orelse sub k0 = #"~") then k0 + 1 else k0
                            val k2 = scanDigits k1
                          in
                            if k2 = k1 then StatsError.fail (StatsError.InvalidFormula, "malformed exponent in formula number")
                            else k2
                          end
                        else j0
                      val txt = String.substring (src, i, j - i)
                    in
                      case Real.fromString txt of
                        SOME r => loop (j, depth, {kind = Real r, startPos = i, endPos = j} :: acc)
                      | NONE => StatsError.fail (StatsError.InvalidFormula, "invalid real literal: " ^ txt)
                    end
                  else
                    loop (i + 1, depth, {kind = Ident ".", startPos = i, endPos = i + 1} :: acc)
              | _ =>
                  if Char.isDigit c then
                    let
                      val j0 = scanDigits i
                      val hasDot = j0 < n andalso sub j0 = #"."
                      val j1 = if hasDot then scanDigits (j0 + 1) else j0
                      val hasExp = j1 < n andalso (sub j1 = #"e" orelse sub j1 = #"E")
                      val j2 =
                        if hasExp then
                          let
                            val k0 = j1 + 1
                            val k1 = if k0 < n andalso (sub k0 = #"+" orelse sub k0 = #"-" orelse sub k0 = #"~") then k0 + 1 else k0
                            val k2 = scanDigits k1
                          in
                            if k2 = k1 then StatsError.fail (StatsError.InvalidFormula, "malformed exponent in formula number")
                            else k2
                          end
                        else j1
                      val txt = String.substring (src, i, j2 - i)
                    in
                      if hasDot orelse hasExp then
                        case Real.fromString txt of
                          SOME r => loop (j2, depth, {kind = Real r, startPos = i, endPos = j2} :: acc)
                        | NONE => StatsError.fail (StatsError.InvalidFormula, "invalid real literal: " ^ txt)
                      else
                        (case Int.fromString txt of
                           SOME iv => loop (j2, depth, {kind = Int iv, startPos = i, endPos = j2} :: acc)
                         | NONE => StatsError.fail (StatsError.LimitExceeded, "integer literal overflow in formula")
                         handle Overflow => StatsError.fail (StatsError.LimitExceeded, "integer literal overflow in formula"))
                    end
                  else if isIdentStart c then
                    let
                      val j = scanIdent (i + 1)
                      val txt = String.substring (src, i, j - i)
                    in
                      loop (j, depth, {kind = Ident txt, startPos = i, endPos = j} :: acc)
                    end
                  else
                    StatsError.fail (StatsError.InvalidFormula,
                      "unexpected character in formula: '" ^ Char.toString c ^ "'")
            end
        end
    in
      loop (0, 0, [])
    end

  (* ---- Factor Canonicalization & Formatting ---- *)

  fun contrastToString (ck : contrast_kind) : string =
    case ck of
      ContrastTreatment NONE => "treatment"
    | ContrastTreatment (SOME b) => "treatment, base=\"" ^ b ^ "\""
    | ContrastSum => "sum"
    | ContrastHelmert => "helmert"
    | ContrastPoly => "poly"
    | ContrastDiff => "diff"

  fun smoothKindToString (sk : smooth_kind) : string =
    case sk of
      SmoothBspline => "bs"
    | SmoothCubic => "cr"
    | SmoothNatural => "ns"
    | SmoothThinPlate => "tp"

  fun factorToString (f : term_factor) : string =
    case f of
      FactorVar v => v
    | FactorTransform (fnName, v) => fnName ^ "(" ^ v ^ ")"
    | FactorIdent (raw, _) => "I(" ^ raw ^ ")"
    | FactorContrast (v, ck) => "C(" ^ v ^ ", " ^ contrastToString ck ^ ")"
    | FactorPoly {var, degree, orthogonal} =>
        if orthogonal then "poly(" ^ var ^ ", " ^ Int.toString degree ^ ")"
        else "poly(" ^ var ^ ", " ^ Int.toString degree ^ ", raw=true)"
    | FactorBspline {var, df, degree} =>
        "bs(" ^ var ^ ", df=" ^ Int.toString df ^ ", degree=" ^ Int.toString degree ^ ")"
    | FactorNatSpline {var, df} =>
        "ns(" ^ var ^ ", df=" ^ Int.toString df ^ ")"
    | FactorSmooth {var, kind, df} =>
        "s(" ^ var ^ ", k=" ^ Int.toString df ^ ", bs=\"" ^ smoothKindToString kind ^ "\")"

  fun termToString (fs : term_factor list) : string =
    String.concatWith ":" (List.map factorToString fs)

  fun cmpFactor (a : term_factor, b : term_factor) : order =
    String.compare (factorToString a, factorToString b)

  fun sortDedupFactors (fs : term_factor list) : term_factor list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            case cmpFactor (x, y) of
              LESS => x :: y :: ys
            | EQUAL => y :: ys
            | GREATER => y :: insert (x, ys)
    in
      List.foldl insert [] fs
    end

  fun eqTerm (t1 : term_factor list, t2 : term_factor list) : bool =
    length t1 = length t2 andalso ListPair.all (fn (a, b) => cmpFactor (a, b) = EQUAL) (t1, t2)

  (* ---- LHS Parser ---- *)

  fun parseLhs (ts : tok list) : lhs =
    case ts of
      [] => LhsNone
    | [{kind = Ident v, ...}] =>
        if v = "." then StatsError.fail (StatsError.InvalidFormula, "'.' cannot appear on LHS")
        else LhsVar v
    | [{kind = Ident "Surv", ...}, {kind = LParen, ...},
       {kind = Ident t, ...}, {kind = Comma, ...},
       {kind = Ident e, ...}, {kind = RParen, ...}] =>
        LhsSurv {time = t, event = e}
    | [{kind = Ident "Surv", ...}, {kind = LParen, ...},
       {kind = Ident t1, ...}, {kind = Comma, ...},
       {kind = Ident t2, ...}, {kind = Comma, ...},
       {kind = Ident e, ...}, {kind = RParen, ...}] =>
        LhsSurvInterval {startCol = t1, stopCol = t2, event = e}
    | [{kind = Ident fnName, ...}, {kind = LParen, ...},
       {kind = Ident v, ...}, {kind = RParen, ...}] =>
        if fnName = "Surv" then
          StatsError.fail (StatsError.InvalidFormula, "Surv requires 2 or 3 variable arguments")
        else LhsTransform (fnName, v)
    | _ => StatsError.fail (StatsError.InvalidFormula, "invalid formula LHS")

  (* ---- `I(...)` Expression Parser ---- *)

  fun parseIdentExpr (lim : StatsError.limits) (src : string) (toks : tok list) : ident_expr * tok list =
    let
      val maxD = #maxFormulaDepth lim
      fun chkD d =
        if d > maxD then
          StatsError.fail (StatsError.LimitExceeded, "I(...) expression exceeds maxFormulaDepth")
        else ()
      fun pAdd (d, ts) =
        let
          val () = chkD d
          val (e0, rest0) = pMul (d + 1, ts)
          fun loop (acc, tsCur) =
            case tsCur of
              {kind = Plus, ...} :: r =>
                let val (rhs, r2) = pMul (d + 1, r)
                in loop (ExprAdd (acc, rhs), r2) end
            | {kind = Minus, ...} :: r =>
                let val (rhs, r2) = pMul (d + 1, r)
                in loop (ExprSub (acc, rhs), r2) end
            | _ => (acc, tsCur)
        in
          loop (e0, rest0)
        end
      and pMul (d, ts) =
        let
          val () = chkD d
          val (e0, rest0) = pPow (d + 1, ts)
          fun loop (acc, tsCur) =
            case tsCur of
              {kind = Star, ...} :: r =>
                let val (rhs, r2) = pPow (d + 1, r)
                in loop (ExprMul (acc, rhs), r2) end
            | {kind = Slash, ...} :: r =>
                let val (rhs, r2) = pPow (d + 1, r)
                in loop (ExprDiv (acc, rhs), r2) end
            | _ => (acc, tsCur)
        in
          loop (e0, rest0)
        end
      and pPow (d, ts) =
        let
          val () = chkD d
          val (base, rest) = pUnary (d + 1, ts)
        in
          case rest of
            {kind = Caret, ...} :: r =>
              let val (ex, r2) = pPow (d + 1, r)
              in (ExprPow (base, ex), r2) end
          | _ => (base, rest)
        end
      and pUnary (d, ts) =
        let val () = chkD d
        in
          case ts of
            {kind = Minus, ...} :: r =>
              let val (e, r2) = pUnary (d + 1, r)
              in (ExprNeg e, r2) end
          | {kind = Plus, ...} :: r => pUnary (d + 1, r)
          | _ => pAtom (d + 1, ts)
        end
      and pAtom (d, ts) =
        let val () = chkD d
        in
          case ts of
            {kind = Int iv, ...} :: r => (ExprConst (Real.fromInt iv), r)
          | {kind = Real rv, ...} :: r => (ExprConst rv, r)
          | {kind = Ident fnName, ...} :: {kind = LParen, ...} :: r =>
              let
                val (arg, r2) = pAdd (d + 1, r)
              in
                case r2 of
                  {kind = RParen, ...} :: r3 => (ExprCall (fnName, arg), r3)
                | _ => StatsError.fail (StatsError.InvalidFormula, "expected ')' after function call in I(...)")
              end
          | {kind = Ident v, ...} :: r =>
              if v = "." then StatsError.fail (StatsError.InvalidFormula, "'.' is not allowed inside I(...)")
              else (ExprVar v, r)
          | {kind = LParen, ...} :: r =>
              let val (e, r2) = pAdd (d + 1, r)
              in
                case r2 of
                  {kind = RParen, ...} :: r3 => (e, r3)
                | _ => StatsError.fail (StatsError.InvalidFormula, "expected ')' inside I(...)")
              end
          | _ => StatsError.fail (StatsError.InvalidFormula, "invalid expression inside I(...)")
        end
      val _ = src
    in
      pAdd (1, toks)
    end

  (* ---- RHS Wilkinson Algebra & Bomb-Bounded Expansion ---- *)

  type rhs_val = {
    intercept : bool option,
    terms : term_factor list list,
    excluded : term_factor list list,
    randoms : random_term list,
    smooths : {var : string, kind : smooth_kind, df : int} list,
    offset : string option
  }

  fun emptyRhs (ic : bool option) : rhs_val =
    {intercept = ic, terms = [], excluded = [], randoms = [], smooths = [], offset = NONE}

  fun addUniqueTerm (maxT : int, t : term_factor list, acc : term_factor list list, count : int)
    : term_factor list list * int =
    if List.exists (fn e => eqTerm (e, t)) acc then (acc, count)
    else if count + 1 > maxT then
      StatsError.fail (StatsError.LimitExceeded, "formula expanded term count exceeds maxFormulaTerms")
    else (t :: acc, count + 1)

  fun unionTerms (maxT : int, a : term_factor list list, b : term_factor list list)
    : term_factor list list =
    let
      val initCount = length a
      val () =
        if initCount > maxT then
          StatsError.fail (StatsError.LimitExceeded, "formula term count exceeds maxFormulaTerms")
        else ()
      val (revMerged, _) =
        List.foldl (fn (t, (acc, cnt)) => addUniqueTerm (maxT, t, acc, cnt))
                   (List.rev a, initCount) b
    in
      List.rev revMerged
    end

  fun removeTerms (a : term_factor list list, b : term_factor list list) : term_factor list list =
    List.filter (fn t => not (List.exists (fn rem => eqTerm (t, rem)) b)) a

  fun mergeOffset (o1 : string option, o2 : string option) : string option =
    case (o1, o2) of
      (NONE, x) => x
    | (x, NONE) => x
    | (SOME a, SOME b) =>
        if a = b then SOME a
        else StatsError.fail (StatsError.InvalidFormula, "multiple distinct offset(...) terms in formula")

  fun ensurePureFixed (opName : string, r : rhs_val) : unit =
    if not (null (#randoms r)) orelse not (null (#smooths r)) orelse Option.isSome (#offset r) then
      StatsError.fail (StatsError.InvalidFormula,
        "random, smooth, or offset terms cannot appear under '" ^ opName ^ "'")
    else ()

  fun interactRhs (maxT : int, a : rhs_val, b : rhs_val) : rhs_val =
    let
      val () = ensurePureFixed (":", a)
      val () = ensurePureFixed (":", b)
      val ta = #terms a
      val tb = #terms b
      val na = length ta
      val nb = length tb
      val maxI = IntInf.fromInt maxT
      val () =
        if IntInf.* (IntInf.fromInt na, IntInf.fromInt nb) > IntInf.* (maxI, IntInf.fromInt 16) then
          StatsError.fail (StatsError.LimitExceeded, "interaction expansion exceeds maxFormulaTerms")
        else ()
      fun pairLoop ([], acc, cnt) = (List.rev acc, cnt)
        | pairLoop (x :: xs, acc, cnt) =
            let
              fun inner ([], a2, c2) = (a2, c2)
                | inner (y :: ys, a2, c2) =
                    let
                      val merged = sortDedupFactors (x @ y)
                      val (a3, c3) = addUniqueTerm (maxT, merged, a2, c2)
                    in
                      inner (ys, a3, c3)
                    end
              val (acc', cnt') = inner (tb, acc, cnt)
            in
              pairLoop (xs, acc', cnt')
            end
      val (prodTerms, prodCnt) = pairLoop (ta, [], 0)
      (* 1 : B adds B when A has intercept SOME true; A : 1 adds A when B has intercept SOME true *)
      val extraA = if #intercept b = SOME true then ta else []
      val extraB = if #intercept a = SOME true then tb else []
      val t1 = unionTerms (maxT, extraA, extraB)
      val allT = unionTerms (maxT, t1, prodTerms)
      val _ = prodCnt
      val ic =
        case (#intercept a, #intercept b) of
          (SOME true, SOME true) => SOME true
        | (SOME false, _) => SOME false
        | (_, SOME false) => SOME false
        | _ => NONE
    in
      {intercept = ic, terms = allT, excluded = [], randoms = [], smooths = [], offset = NONE}
    end

  fun hasDotInTerms (ts : term_factor list list) : bool =
    List.exists (fn t => List.exists (fn FactorVar "." => true | _ => false) t) ts

  fun addRhs (maxT : int, a : rhs_val, b : rhs_val) : rhs_val =
    let
      val ic =
        case #intercept b of
          SOME v => SOME v
        | NONE => #intercept a
      val terms' = unionTerms (maxT, #terms a, #terms b)
      val exclA = removeTerms (#excluded a, #terms b)
      val exclB = removeTerms (#excluded b, #terms a)
      val excl' =
        if hasDotInTerms terms' then unionTerms (maxT, exclA, exclB)
        else []
    in
      {intercept = ic,
       terms = terms',
       excluded = excl',
       randoms = #randoms a @ #randoms b,
       smooths = #smooths a @ #smooths b,
       offset = mergeOffset (#offset a, #offset b)}
    end

  fun subRhs (maxT : int, a : rhs_val, b : rhs_val) : rhs_val =
    let
      val () = ensurePureFixed ("-", b)
      val ic =
        if #intercept b = SOME true then SOME false
        else #intercept a
      val terms' = removeTerms (#terms a, #terms b)
      val excl' =
        if hasDotInTerms terms' then
          let
            val notInA = List.filter (fn rem => not (List.exists (fn t => eqTerm (t, rem)) (#terms a))) (#terms b)
          in
            unionTerms (maxT, #excluded a, notInA)
          end
        else []
    in
      {intercept = ic,
       terms = terms',
       excluded = excl',
       randoms = #randoms a,
       smooths = #smooths a,
       offset = #offset a}
    end

  fun crossRhs (maxT : int, a : rhs_val, b : rhs_val) : rhs_val =
    let
      val () = ensurePureFixed ("*", a)
      val () = ensurePureFixed ("*", b)
      val na = IntInf.fromInt (length (#terms a))
      val nb = IntInf.fromInt (length (#terms b))
      val maxI = IntInf.fromInt maxT
      val () =
        if IntInf.+ (IntInf.+ (na, nb), IntInf.* (na, nb)) > IntInf.* (maxI, IntInf.fromInt 16) then
          StatsError.fail (StatsError.LimitExceeded, "crossing '*' expansion exceeds maxFormulaTerms")
        else ()
      val ab = interactRhs (maxT, a, b)
    in
      addRhs (maxT, addRhs (maxT, a, b), ab)
    end

  fun nestRhs (maxT : int, a : rhs_val, b : rhs_val) : rhs_val =
    let
      val () = ensurePureFixed ("/", a)
      val () = ensurePureFixed ("/", b)
      (* Wilkinson/R nesting `A / B`: expands to `A` plus the interaction of
         the single combined factor set of `A` with each term of `B`. *)
      val combinedFactors = sortDedupFactors (List.concat (#terms a))
      val abIc =
        case (#intercept a, #intercept b) of
          (SOME false, _) => SOME false
        | (_, SOME false) => SOME false
        | (_, SOME true) => SOME true
        | (SOME true, _) => SOME true
        | _ => NONE
      val ab =
        if null combinedFactors then
          {intercept = abIc, terms = [], excluded = [], randoms = [], smooths = [], offset = NONE}
        else
          let
            val aCombined : rhs_val =
              {intercept = NONE, terms = [combinedFactors], excluded = [], randoms = [], smooths = [], offset = NONE}
            val bPure : rhs_val =
              {intercept = NONE, terms = #terms b, excluded = [], randoms = [], smooths = [], offset = NONE}
            val inter = interactRhs (maxT, aCombined, bPure)
          in
            {intercept = abIc, terms = #terms inter, excluded = [], randoms = [], smooths = [], offset = NONE}
          end
    in
      addRhs (maxT, a, ab)
    end

  (* Pre-allocation combinatorial check for `(t1 + ... + tn)^k`. *)
  fun checkBinomSumLimit (n : int, k : int, maxT : int) : unit =
    let
      val maxI = IntInf.fromInt maxT
      val effK = Int.min (k, n)
      fun loop (r, curBinom, sumSoFar) =
        if r > effK then ()
        else
          let
            val nextB = IntInf.div (IntInf.* (curBinom, IntInf.fromInt (n - r + 1)),
                                    IntInf.fromInt r)
            val nextSum = IntInf.+ (sumSoFar, nextB)
          in
            if nextSum > maxI then
              StatsError.fail (StatsError.LimitExceeded,
                "formula interaction power exceeds maxFormulaTerms (" ^ Int.toString maxT ^ ")")
            else
              loop (r + 1, nextB, nextSum)
          end
    in
      loop (1, IntInf.fromInt 1, IntInf.fromInt 0)
    end

  fun powRhs (maxT : int, base : rhs_val, k : int) : rhs_val =
    let
      val () = ensurePureFixed ("^", base)
      val () =
        if k < 1 then
          StatsError.fail (StatsError.InvalidFormula, "formula interaction exponent '^' must be >= 1")
        else if k > maxT then
          StatsError.fail (StatsError.LimitExceeded, "formula interaction exponent exceeds maxFormulaTerms")
        else ()
    in
      if k = 1 then base
      else
        let
          val ts = #terms base
          val n = length ts
          val allSingletons = List.all (fn t => length t = 1) ts
          val () = if allSingletons andalso n > 0 then checkBinomSumLimit (n, k, maxT) else ()
          val effK = if allSingletons then Int.min (k, n) else k
          fun step (r, acc) =
            if r > effK then acc
            else
              let
                val next = interactRhs (maxT, acc, base)
                val combined = addRhs (maxT, acc, next)
              in
                step (r + 1, combined)
              end
        in
          step (2, base)
        end
    end

  (* ---- RHS Parser ---- *)

  fun splitTopLevelArgs (toks : tok list) : tok list list =
    let
      fun go ([], _, cur, acc) =
            if null cur andalso null acc then []
            else List.rev (List.rev cur :: acc)
        | go (t :: ts, d, cur, acc) =
            case #kind t of
              LParen => go (ts, d + 1, t :: cur, acc)
            | RParen => go (ts, d - 1, t :: cur, acc)
            | Comma =>
                if d = 0 then go (ts, 0, [], List.rev cur :: acc)
                else go (ts, d, t :: cur, acc)
            | _ => go (ts, d, t :: cur, acc)
    in
      go (toks, 0, [], [])
    end

  fun parseNamedArg (argToks : tok list) : string option * tok list =
    case argToks of
      {kind = Ident nm, ...} :: {kind = Eq, ...} :: rest => (SOME nm, rest)
    | _ => (NONE, argToks)

  fun parsePositiveIntArg (what : string, toks : tok list) : int =
    case toks of
      [{kind = Int v, ...}] =>
        if v < 1 then StatsError.fail (StatsError.InvalidFormula, what ^ " must be >= 1")
        else v
    | _ => StatsError.fail (StatsError.InvalidFormula, what ^ " expects an integer literal")

  fun parseBoolArg (what : string, toks : tok list) : bool =
    case toks of
      [{kind = Ident "true", ...}] => true
    | [{kind = Ident "TRUE", ...}] => true
    | [{kind = Ident "T", ...}] => true
    | [{kind = Ident "false", ...}] => false
    | [{kind = Ident "FALSE", ...}] => false
    | [{kind = Ident "F", ...}] => false
    | _ => StatsError.fail (StatsError.InvalidFormula, what ^ " expects boolean literal")

  fun parseStringOrIdent (what : string, toks : tok list) : string =
    case toks of
      [{kind = Str s, ...}] => s
    | [{kind = Ident s, ...}] => s
    | _ => StatsError.fail (StatsError.InvalidFormula, what ^ " expects string or identifier")

  fun parseContrastArg (s : string, baseOpt : string option) : contrast_kind =
    case s of
      "treatment" => ContrastTreatment baseOpt
    | "contr.treatment" => ContrastTreatment baseOpt
    | "sum" => ContrastSum
    | "contr.sum" => ContrastSum
    | "helmert" => ContrastHelmert
    | "contr.helmert" => ContrastHelmert
    | "poly" => ContrastPoly
    | "contr.poly" => ContrastPoly
    | "diff" => ContrastDiff
    | "contr.sdif" => ContrastDiff
    | _ => StatsError.fail (StatsError.InvalidFormula, "unknown contrast kind: " ^ s)

  fun parseSmoothKind (s : string) : smooth_kind =
    case s of
      "bs" => SmoothBspline
    | "ps" => SmoothBspline
    | "cr" => SmoothCubic
    | "cs" => SmoothCubic
    | "ns" => SmoothNatural
    | "tp" => SmoothThinPlate
    | "ts" => SmoothThinPlate
    | _ => StatsError.fail (StatsError.InvalidFormula, "unknown smooth basis kind: " ^ s)

  fun parseGroupList (toks : tok list) : string list =
    case toks of
      [] => StatsError.fail (StatsError.InvalidFormula, "empty random-effect grouping factor")
    | [{kind = Ident g, ...}] => [g]
    | {kind = Ident g, ...} :: {kind = Slash, ...} :: rest => g :: parseGroupList rest
    | {kind = Ident g, ...} :: {kind = Colon, ...} :: rest => [String.concatWith ":" (g :: parseGroupList rest)]
    | _ => StatsError.fail (StatsError.InvalidFormula, "invalid random-effect grouping expression")

  fun extractMatchingParen (toks : tok list) : tok list * tok list =
    let
      fun go ([], _, _) =
            StatsError.fail (StatsError.InvalidFormula, "unmatched '(' in formula")
        | go (t :: ts, d, acc) =
            case #kind t of
              LParen => go (ts, d + 1, t :: acc)
            | RParen =>
                if d = 0 then (List.rev acc, ts)
                else go (ts, d - 1, t :: acc)
            | _ => go (ts, d, t :: acc)
    in
      go (toks, 0, [])
    end

  fun splitRandomBar (toks : tok list) : (tok list * bool * tok list) option =
    let
      fun go ([], _, _) = NONE
        | go (t :: ts, d, acc) =
            case #kind t of
              LParen => go (ts, d + 1, t :: acc)
            | RParen => go (ts, d - 1, t :: acc)
            | Bar =>
                if d = 0 then SOME (List.rev acc, true, ts)
                else go (ts, d, t :: acc)
            | BarBar =>
                if d = 0 then SOME (List.rev acc, false, ts)
                else go (ts, d, t :: acc)
            | _ => go (ts, d, t :: acc)
    in
      go (toks, 0, [])
    end

  fun parseWithLimits (lim : StatsError.limits) (src : string) : formula =
    let
      val maxT = #maxFormulaTerms lim
      val maxD = #maxFormulaDepth lim
      val allToks = tokenize lim src
      fun splitTilde ([], _) = StatsError.fail (StatsError.InvalidFormula, "formula must contain '~'")
        | splitTilde ({kind = Tilde, ...} :: rest, leftRev) =
            if List.exists (fn t => case #kind t of Tilde => true | _ => false) rest then
              StatsError.fail (StatsError.InvalidFormula, "formula cannot contain multiple '~'")
            else (List.rev leftRev, rest)
        | splitTilde (t :: ts, leftRev) = splitTilde (ts, t :: leftRev)
      val (lhsToks, rhsToksRaw) = splitTilde (allToks, [])
      val lhsAst = parseLhs lhsToks

      fun chkD d =
        if d > maxD then
          StatsError.fail (StatsError.LimitExceeded, "formula nesting exceeds maxFormulaDepth")
        else ()

      fun parseRandomLhs (rToks : tok list) : bool * string list =
        let
          val () =
            if null rToks then
              StatsError.fail (StatsError.InvalidFormula, "empty random-effect LHS before '|'")
            else ()
          fun parseSeq (ts, ic, slopes) =
            case ts of
              [{kind = Int 1, ...}] => (true, List.rev slopes)
            | [{kind = Int 0, ...}] => (false, List.rev slopes)
            | [{kind = Ident v, ...}] =>
                if v = "." then
                  StatsError.fail (StatsError.InvalidFormula, "'.' is not allowed in random-effect LHS")
                else (ic, List.rev (v :: slopes))
            | {kind = Int 1, ...} :: {kind = Plus, ...} :: r => parseSeq (r, true, slopes)
            | {kind = Int 0, ...} :: {kind = Plus, ...} :: r => parseSeq (r, false, slopes)
            | {kind = Minus, ...} :: {kind = Int 1, ...} :: r =>
                (case r of
                   [] => (false, List.rev slopes)
                 | {kind = Plus, ...} :: r2 => parseSeq (r2, false, slopes)
                 | _ => StatsError.fail (StatsError.InvalidFormula, "invalid random-effect specification"))
            | {kind = Ident v, ...} :: {kind = Plus, ...} :: r =>
                if v = "." then
                  StatsError.fail (StatsError.InvalidFormula, "'.' is not allowed in random-effect LHS")
                else parseSeq (r, ic, v :: slopes)
            | {kind = Ident v, ...} :: {kind = Minus, ...} :: {kind = Int 1, ...} :: r =>
                if v = "." then
                  StatsError.fail (StatsError.InvalidFormula, "'.' is not allowed in random-effect LHS")
                else
                  (case r of
                     [] => (false, List.rev (v :: slopes))
                   | {kind = Plus, ...} :: r2 => parseSeq (r2, false, v :: slopes)
                   | _ => StatsError.fail (StatsError.InvalidFormula, "invalid random-effect specification"))
            | _ => StatsError.fail (StatsError.InvalidFormula, "unsupported random-effect LHS term")
        in
          parseSeq (rToks, true, [])
        end

      fun parseCall (fnName : string, argToks : tok list, d : int) : rhs_val =
        let
          val () = chkD d
          val args = splitTopLevelArgs argToks
        in
          case fnName of
            "I" =>
              let
                val () = if null argToks then StatsError.fail (StatsError.InvalidFormula, "empty I(...)") else ()
                val firstTok = hd argToks
                val lastTok = List.last argToks
                val raw = String.substring (src, #startPos firstTok, #endPos lastTok - #startPos firstTok)
                val (expr, rem) = parseIdentExpr lim src argToks
              in
                case rem of
                  [] => {intercept = NONE, terms = [[FactorIdent (raw, expr)]], excluded = [], randoms = [], smooths = [], offset = NONE}
                | _ => StatsError.fail (StatsError.InvalidFormula, "unexpected trailing tokens in I(...)")
              end
          | "offset" =>
              (case args of
                 [[{kind = Ident v, ...}]] =>
                   {intercept = NONE, terms = [], excluded = [], randoms = [], smooths = [], offset = SOME v}
               | _ => StatsError.fail (StatsError.InvalidFormula, "offset(...) expects a single variable name"))
          | "poly" =>
              (case args of
                 [{kind = Ident v, ...}] :: restArgs =>
                   let
                     fun parseOpts ([], degOpt, orth) = (degOpt, orth)
                       | parseOpts (a :: rest, degOpt, orth) =
                           case parseNamedArg a of
                             (NONE, valT) => parseOpts (rest, SOME (parsePositiveIntArg ("poly degree", valT)), orth)
                           | (SOME "degree", valT) => parseOpts (rest, SOME (parsePositiveIntArg ("poly degree", valT)), orth)
                           | (SOME "raw", valT) => parseOpts (rest, degOpt, not (parseBoolArg ("poly raw", valT)))
                           | (SOME k, _) => StatsError.fail (StatsError.InvalidFormula, "unknown poly() argument: " ^ k)
                     val (degOpt, orth) = parseOpts (restArgs, NONE, true)
                     val deg = Option.getOpt (degOpt, 1)
                   in
                     {intercept = NONE,
                      terms = [[FactorPoly {var = v, degree = deg, orthogonal = orth}]],
                      excluded = [], randoms = [], smooths = [], offset = NONE}
                   end
               | _ => StatsError.fail (StatsError.InvalidFormula, "poly(...) expects variable and degree"))
          | "bs" =>
              (case args of
                 [{kind = Ident v, ...}] :: restArgs =>
                   let
                     fun parseOpts ([], dfVal, degVal) = (dfVal, degVal)
                       | parseOpts (a :: rest, dfVal, degVal) =
                           case parseNamedArg a of
                             (NONE, valT) => parseOpts (rest, parsePositiveIntArg ("bs df", valT), degVal)
                           | (SOME "df", valT) => parseOpts (rest, parsePositiveIntArg ("bs df", valT), degVal)
                           | (SOME "degree", valT) => parseOpts (rest, dfVal, parsePositiveIntArg ("bs degree", valT))
                           | (SOME k, _) => StatsError.fail (StatsError.InvalidFormula, "unknown bs() argument: " ^ k)
                     val (dfVal, degVal) = parseOpts (restArgs, 3, 3)
                     val () =
                       if dfVal < degVal then
                         StatsError.fail (StatsError.InvalidFormula, "bs() requires df >= degree")
                       else ()
                   in
                     {intercept = NONE,
                      terms = [[FactorBspline {var = v, df = dfVal, degree = degVal}]],
                      excluded = [], randoms = [], smooths = [], offset = NONE}
                   end
               | _ => StatsError.fail (StatsError.InvalidFormula, "bs(...) expects variable and options"))
          | "ns" =>
              (case args of
                 [{kind = Ident v, ...}] :: restArgs =>
                   let
                     fun parseOpts ([], dfVal) = dfVal
                       | parseOpts (a :: rest, _) =
                           case parseNamedArg a of
                             (NONE, valT) => parseOpts (rest, parsePositiveIntArg ("ns df", valT))
                           | (SOME "df", valT) => parseOpts (rest, parsePositiveIntArg ("ns df", valT))
                           | (SOME k, _) => StatsError.fail (StatsError.InvalidFormula, "unknown ns() argument: " ^ k)
                     val dfVal = parseOpts (restArgs, 3)
                   in
                     {intercept = NONE,
                      terms = [[FactorNatSpline {var = v, df = dfVal}]],
                      excluded = [], randoms = [], smooths = [], offset = NONE}
                   end
               | _ => StatsError.fail (StatsError.InvalidFormula, "ns(...) expects variable and df"))
          | "s" =>
              (case args of
                 [{kind = Ident v, ...}] :: restArgs =>
                   let
                     fun parseOpts ([], kVal, skVal) = (kVal, skVal)
                       | parseOpts (a :: rest, kVal, skVal) =
                           case parseNamedArg a of
                             (NONE, valT) => parseOpts (rest, parsePositiveIntArg ("s() k", valT), skVal)
                           | (SOME "k", valT) => parseOpts (rest, parsePositiveIntArg ("s() k", valT), skVal)
                           | (SOME "df", valT) => parseOpts (rest, parsePositiveIntArg ("s() df", valT), skVal)
                           | (SOME "bs", valT) => parseOpts (rest, kVal, parseSmoothKind (parseStringOrIdent ("s() bs", valT)))
                           | (SOME k, _) => StatsError.fail (StatsError.InvalidFormula, "unknown s() argument: " ^ k)
                     val (kVal, skVal) = parseOpts (restArgs, 10, SmoothThinPlate)
                   in
                     {intercept = NONE, terms = [], excluded = [], randoms = [],
                      smooths = [{var = v, kind = skVal, df = kVal}], offset = NONE}
                   end
               | _ => StatsError.fail (StatsError.InvalidFormula, "s(...) expects variable and options"))
          | "C" =>
              (case args of
                 [{kind = Ident v, ...}] :: restArgs =>
                   let
                     fun parseOpts ([], kindOpt, baseOpt) = (kindOpt, baseOpt)
                       | parseOpts (a :: rest, kindOpt, baseOpt) =
                           case parseNamedArg a of
                             (NONE, valT) =>
                               let val s = parseStringOrIdent ("C() contrast", valT)
                               in parseOpts (rest, SOME s, baseOpt) end
                           | (SOME "contr", valT) =>
                               parseOpts (rest, SOME (parseStringOrIdent ("C() contr", valT)), baseOpt)
                           | (SOME "base", valT) =>
                               parseOpts (rest, kindOpt, SOME (parseStringOrIdent ("C() base", valT)))
                           | (SOME k, _) => StatsError.fail (StatsError.InvalidFormula, "unknown C() argument: " ^ k)
                     val (kindOpt, baseOpt) = parseOpts (restArgs, NONE, NONE)
                     val ck =
                       case kindOpt of
                         NONE => ContrastTreatment baseOpt
                       | SOME s => parseContrastArg (s, baseOpt)
                   in
                     {intercept = NONE, terms = [[FactorContrast (v, ck)]],
                      excluded = [], randoms = [], smooths = [], offset = NONE}
                   end
               | _ => StatsError.fail (StatsError.InvalidFormula, "C(...) expects variable and contrast"))
          | _ =>
              (case args of
                 [[{kind = Ident v, ...}]] =>
                   {intercept = NONE, terms = [[FactorTransform (fnName, v)]],
                    excluded = [], randoms = [], smooths = [], offset = NONE}
               | _ => StatsError.fail (StatsError.InvalidFormula, "unsupported function call in formula: " ^ fnName))
        end

      fun parseSum (d : int, ts : tok list) : rhs_val * tok list =
        let
          val () = chkD d
          val (firstVal, rest0) =
            case ts of
              {kind = Minus, ...} :: {kind = Int 1, ...} :: r =>
                (emptyRhs (SOME false), r)
            | {kind = Plus, ...} :: r => parseCross (d + 1, r)
            | _ => parseCross (d + 1, ts)
          fun loop (acc, tsCur) =
            case tsCur of
              {kind = Plus, ...} :: r =>
                let val (rhs, r2) = parseCross (d + 1, r)
                in loop (addRhs (maxT, acc, rhs), r2) end
            | {kind = Minus, ...} :: r =>
                let val (rhs, r2) = parseCross (d + 1, r)
                in loop (subRhs (maxT, acc, rhs), r2) end
            | _ => (acc, tsCur)
        in
          loop (firstVal, rest0)
        end

      and parseCross (d : int, ts : tok list) : rhs_val * tok list =
        let
          val () = chkD d
          val (firstVal, rest0) = parseInteract (d + 1, ts)
          fun loop (acc, tsCur) =
            case tsCur of
              {kind = Star, ...} :: r =>
                let val (rhs, r2) = parseInteract (d + 1, r)
                in loop (crossRhs (maxT, acc, rhs), r2) end
            | {kind = Slash, ...} :: r =>
                let val (rhs, r2) = parseInteract (d + 1, r)
                in loop (nestRhs (maxT, acc, rhs), r2) end
            | _ => (acc, tsCur)
        in
          loop (firstVal, rest0)
        end

      and parseInteract (d : int, ts : tok list) : rhs_val * tok list =
        let
          val () = chkD d
          val (firstVal, rest0) = parsePow (d + 1, ts)
          fun loop (acc, tsCur) =
            case tsCur of
              {kind = Colon, ...} :: r =>
                let val (rhs, r2) = parsePow (d + 1, r)
                in loop (interactRhs (maxT, acc, rhs), r2) end
            | _ => (acc, tsCur)
        in
          loop (firstVal, rest0)
        end

      and parsePow (d : int, ts : tok list) : rhs_val * tok list =
        let
          val () = chkD d
          val (baseVal, rest) = parseAtom (d + 1, ts)
        in
          case rest of
            {kind = Caret, ...} :: {kind = Int k, ...} :: r2 =>
              (powRhs (maxT, baseVal, k), r2)
          | {kind = Caret, ...} :: _ =>
              StatsError.fail (StatsError.InvalidFormula, "formula '^' requires a positive integer exponent")
          | _ => (baseVal, rest)
        end

      and parseAtom (d : int, ts : tok list) : rhs_val * tok list =
        let val () = chkD d
        in
          case ts of
            {kind = Int 1, ...} :: r => (emptyRhs (SOME true), r)
          | {kind = Int 0, ...} :: r => (emptyRhs (SOME false), r)
          | {kind = Int _, ...} :: _ =>
              StatsError.fail (StatsError.InvalidFormula, "unexpected integer literal in formula RHS")
          | {kind = Real _, ...} :: _ =>
              StatsError.fail (StatsError.InvalidFormula, "unexpected real literal in formula RHS")
          | {kind = Ident fnName, ...} :: {kind = LParen, ...} :: r =>
              let val (innerToks, afterParen) = extractMatchingParen r
              in (parseCall (fnName, innerToks, d + 1), afterParen) end
          | {kind = Ident v, ...} :: r =>
              ({intercept = NONE, terms = [[FactorVar v]], excluded = [], randoms = [], smooths = [], offset = NONE}, r)
          | {kind = LParen, ...} :: r =>
              let val (innerToks, afterParen) = extractMatchingParen r
              in
                case splitRandomBar innerToks of
                  SOME (rLhs, corr, rGrp) =>
                    let
                      val (ic, slopes) = parseRandomLhs rLhs
                      val grp = parseGroupList rGrp
                      val rt = RandomTerm {intercept = ic, slopes = slopes, group = grp, correlated = corr}
                    in
                      ({intercept = NONE, terms = [], excluded = [], randoms = [rt], smooths = [], offset = NONE}, afterParen)
                    end
                | NONE =>
                    let val (innerVal, rem) = parseSum (d + 1, innerToks)
                    in
                      case rem of
                        [] => (innerVal, afterParen)
                      | _ => StatsError.fail (StatsError.InvalidFormula, "unexpected tokens inside '(...)'")
                    end
              end
          | _ => StatsError.fail (StatsError.InvalidFormula, "expected term in formula RHS")
        end

      val (rhsVal, remToks) = parseSum (1, rhsToksRaw)
      val () =
        case remToks of
          [{kind = Eof, ...}] => ()
        | _ => StatsError.fail (StatsError.InvalidFormula, "unexpected trailing tokens in formula RHS")

      val finalIc = Option.getOpt (#intercept rhsVal, true)

      (* Sort terms by interaction order, preserving first-seen order within each order *)
      fun insertByOrder (t, []) = [t]
        | insertByOrder (t, x :: xs) =
            if length t < length x then t :: x :: xs
            else x :: insertByOrder (t, xs)
      val sortedTerms = List.foldl (fn (t, acc) => insertByOrder (t, acc)) [] (#terms rhsVal)
      val () =
        if length sortedTerms > maxT then
          StatsError.fail (StatsError.LimitExceeded, "formula term count exceeds maxFormulaTerms")
        else ()

      (* Collect contrast specifications from C(...) terms *)
      fun collectContrasts ([], acc) = List.rev acc
        | collectContrasts (t :: ts, acc) =
            let
              fun scanF ([], a) = a
                | scanF (FactorContrast (v, ck) :: fs, a) =
                    if List.exists (fn (vn, _) => vn = v) a then scanF (fs, a)
                    else scanF (fs, (v, ck) :: a)
                | scanF (_ :: fs, a) = scanF (fs, a)
            in
              collectContrasts (ts, scanF (t, acc))
            end
      val cSpecs = collectContrasts (sortedTerms, [])
      val dotPresent = hasDotInTerms sortedTerms
      val excludedTerms = if dotPresent then #excluded rhsVal else []
      val () =
        if length sortedTerms + length excludedTerms > maxT then
          StatsError.fail (StatsError.LimitExceeded, "formula term count exceeds maxFormulaTerms")
        else ()
    in
      Formula {
        lhs = lhsAst,
        intercept = finalIc,
        terms = sortedTerms,
        excluded = excludedTerms,
        randoms = #randoms rhsVal,
        smooths = #smooths rhsVal,
        offset = #offset rhsVal,
        contrasts = cSpecs,
        hasDot = dotPresent
      }
    end

  fun parse (s : string) : formula =
    parseWithLimits StatsError.defaultLimits s

  fun lhsToString (l : lhs) : string =
    case l of
      LhsVar v => v
    | LhsTransform (f, v) => f ^ "(" ^ v ^ ")"
    | LhsSurv {time, event} => "Surv(" ^ time ^ ", " ^ event ^ ")"
    | LhsSurvInterval {startCol, stopCol, event} => "Surv(" ^ startCol ^ ", " ^ stopCol ^ ", " ^ event ^ ")"
    | LhsNone => ""

  fun randomToString (RandomTerm {intercept, slopes, group, correlated}) : string =
    let
      val bar = if correlated then " | " else " || "
      val lhsStr =
        case (intercept, slopes) of
          (true, []) => "1"
        | (false, []) => "0"
        | (true, ss) => String.concatWith " + " ("1" :: ss)
        | (false, ss) => String.concatWith " + " ("0" :: ss)
      val grpStr = String.concatWith "/" group
    in
      "(" ^ lhsStr ^ bar ^ grpStr ^ ")"
    end

  fun smoothToString {var, kind, df} : string =
    "s(" ^ var ^ ", k=" ^ Int.toString df ^ ", bs=\"" ^ smoothKindToString kind ^ "\")"

  fun toString (Formula f) : string =
    let
      val fixedStrs = List.map termToString (#terms f)
      val smoothStrs = List.map smoothToString (#smooths f)
      val randStrs = List.map randomToString (#randoms f)
      val offStrs = case #offset f of SOME v => ["offset(" ^ v ^ ")"] | NONE => []
      val allBody = fixedStrs @ smoothStrs @ randStrs @ offStrs
      val rhsPieces =
        if #intercept f then
          if null allBody then ["1"] else allBody
        else
          "0" :: allBody
      val rhsBase = String.concatWith " + " rhsPieces
      val exclStr = String.concat (List.map (fn e => " - " ^ termToString e) (#excluded f))
      val rhsStr = rhsBase ^ exclStr
      val lhsStr = lhsToString (#lhs f)
    in
      if lhsStr = "" then "~ " ^ rhsStr else lhsStr ^ " ~ " ^ rhsStr
    end

  fun lhsOf (Formula f) = #lhs f
  fun hasIntercept (Formula f) = #intercept f
  fun fixedTermNames (Formula f) = List.map termToString (#terms f)
  fun fixedTerms (Formula f) = #terms f
  fun randomTerms (Formula f) = #randoms f
  fun smoothTerms (Formula f) = #smooths f
  fun offsetVar (Formula f) = #offset f
  fun contrastSpecs (Formula f) = #contrasts f
  fun hasDot (Formula f) = #hasDot f

  (* ---- Contrasts & Basis Builders ---- *)

  fun checkFinite1D (name : string, x : T.f64) : RealVector.vector =
    case T.shape x of
      [n] =>
        if n < 1 then StatsError.fail (StatsError.EmptyData, name ^ ": input vector must be non-empty")
        else
          let
            val xv = T.toRealVector x
            fun loop i =
              if i >= n then xv
              else if not (Real.isFinite (RealVector.sub (xv, i))) then
                StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite value in input")
              else loop (i + 1)
          in
            loop 0
          end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": expected 1-D tensor [n]")

  fun contrastMatrix (kind : contrast_kind) (k : int) : T.f64 =
    translateBoundary (fn () =>
      let
        val () =
          if k < 2 then
            StatsError.fail (StatsError.InvalidInput, "contrastMatrix requires k >= 2 levels")
          else if k > #maxFeatures StatsError.defaultLimits then
            StatsError.fail (StatsError.LimitExceeded, "contrastMatrix k exceeds maxFeatures")
          else ()
        val km1 = k - 1
      in
        case kind of
          ContrastTreatment baseOpt =>
            let
              val baseIdx =
                case baseOpt of
                  NONE => 0
                | SOME s =>
                    (case Int.fromString s of
                       SOME b =>
                         if b >= 0 andalso b < k then b
                         else StatsError.fail (StatsError.InvalidInput, "treatment base index out of range")
                     | NONE => 0)
            in
              T.tabulate D.f64 ([k, km1], fn [i, j] =>
                let val rowIdx = if i < baseIdx then i else if i = baseIdx then ~1 else i - 1
                in if rowIdx = j then 1.0 else 0.0 end
                | _ => 0.0)
            end
        | ContrastSum =>
            T.tabulate D.f64 ([k, km1], fn [i, j] =>
              if i = k - 1 then ~1.0 else if i = j then 1.0 else 0.0
              | _ => 0.0)
        | ContrastHelmert =>
            T.tabulate D.f64 ([k, km1], fn [i, j] =>
              if i <= j then ~1.0
              else if i = j + 1 then Real.fromInt (j + 1)
              else 0.0
              | _ => 0.0)
        | ContrastPoly =>
            let
              val fk = Real.fromInt k
              val meanX = 0.5 * Real.fromInt (k - 1)
              val cols = Array.array (km1, RealArray.array (k, 0.0))
              (* Orthonormal Gram-Schmidt on centered x^0, x^1, ..., x^(k-1) *)
              val p0 = RealVector.tabulate (k, fn _ => 1.0 / Math.sqrt fk)
              fun build (deg, prev2, prev1, accCols) =
                if deg > km1 then List.rev accCols
                else
                  let
                    val raw = RealVector.tabulate (k, fn i =>
                      (Real.fromInt i - meanX) * RealVector.sub (prev1, i))
                    val alpha = RealVector.foldli (fn (i, r, s) => s + r * RealVector.sub (prev1, i)) 0.0 raw
                    val beta =
                      if deg = 1 then 0.0
                      else RealVector.foldli (fn (i, r, s) => s + r * RealVector.sub (prev2, i)) 0.0 raw
                    val orth = RealVector.tabulate (k, fn i =>
                      RealVector.sub (raw, i) - alpha * RealVector.sub (prev1, i)
                      - beta * RealVector.sub (prev2, i))
                    val nrm = Math.sqrt (RealVector.foldl (fn (v, s) => s + v * v) 0.0 orth)
                    val unitV = RealVector.map (fn v => v / nrm) orth
                    val _ = cols
                  in
                    build (deg + 1, prev1, unitV, unitV :: accCols)
                  end
              val unitCols = build (1, p0, p0, [])
              val arr = RealArray.array (k * km1, 0.0)
              fun fillCol (j, []) = ()
                | fillCol (j, colV :: rest) =
                    (RealVector.appi (fn (i, v) => RealArray.update (arr, i * km1 + j, v)) colV;
                     fillCol (j + 1, rest))
              val () = fillCol (0, unitCols)
            in
              T.fromRealVector ([k, km1], RealArray.vector arr)
            end
        | ContrastDiff =>
            let val fk = Real.fromInt k
            in
              T.tabulate D.f64 ([k, km1], fn [i, j] =>
                if i <= j then ~(Real.fromInt (k - 1 - j)) / fk
                else Real.fromInt (j + 1) / fk
                | _ => 0.0)
            end
      end)

  fun polyBasis {degree : int, orthogonal : bool} (x : T.f64) : T.f64 =
    translateBoundary (fn () =>
      let
        val xv = checkFinite1D ("polyBasis", x)
        val n = RealVector.length xv
        val () =
          if degree < 1 then
            StatsError.fail (StatsError.InvalidInput, "polyBasis requires degree >= 1")
          else ()
        val arr = RealArray.array (n * degree, 0.0)
      in
        if not orthogonal then
          let
            fun fill (i, j, pwr) =
              if i >= n then ()
              else if j >= degree then fill (i + 1, 0, 1.0)
              else
                let val nxt = pwr * RealVector.sub (xv, i)
                in
                  RealArray.update (arr, i * degree + j, nxt);
                  fill (i, j + 1, nxt)
                end
            val () = fill (0, 0, 1.0)
          in
            T.fromRealVector ([n, degree], RealArray.vector arr)
          end
        else
          let
            val fnN = Real.fromInt n
            val meanX = RealVector.foldl (op +) 0.0 xv / fnN
            val p0 = RealVector.tabulate (n, fn _ => 1.0 / Math.sqrt fnN)
            fun build (deg, prev2, prev1) =
              if deg > degree then ()
              else
                let
                  val raw = RealVector.tabulate (n, fn i =>
                    (RealVector.sub (xv, i) - meanX) * RealVector.sub (prev1, i))
                  val alpha = RealVector.foldli (fn (i, r, s) => s + r * RealVector.sub (prev1, i)) 0.0 raw
                  val beta =
                    if deg = 1 then 0.0
                    else RealVector.foldli (fn (i, r, s) => s + r * RealVector.sub (prev2, i)) 0.0 raw
                  val orth = RealVector.tabulate (n, fn i =>
                    RealVector.sub (raw, i) - alpha * RealVector.sub (prev1, i)
                    - beta * RealVector.sub (prev2, i))
                  val nrm = Math.sqrt (RealVector.foldl (fn (v, s) => s + v * v) 0.0 orth)
                  val () =
                    if nrm <= 1.0e~12 orelse not (Real.isFinite nrm) then
                      StatsError.fail (StatsError.RankDeficient,
                        "polyBasis: degree exceeds number of distinct x values")
                    else ()
                  val unitV = RealVector.map (fn v => v / nrm) orth
                  val j = deg - 1
                  val () = RealVector.appi (fn (i, v) => RealArray.update (arr, i * degree + j, v)) unitV
                in
                  build (deg + 1, prev1, unitV)
                end
            val () = build (1, p0, p0)
          in
            T.fromRealVector ([n, degree], RealArray.vector arr)
          end
      end)

  (* ---- Spline Helpers ---- *)

  fun sortRealVec (v : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length v
    in
      if n <= 1 then v
      else
        let
          val a = RealArray.tabulate (n, fn i => RealVector.sub (v, i))
          val tmp = RealArray.array (n, 0.0)
          fun merge (lo, mid, hi) =
            let
              fun copy i =
                if i > hi then ()
                else (RealArray.update (tmp, i, RealArray.sub (a, i)); copy (i + 1))
              fun loop (i, j, k) =
                if i > mid andalso j > hi then ()
                else if i > mid then
                  (RealArray.update (a, k, RealArray.sub (tmp, j)); loop (i, j + 1, k + 1))
                else if j > hi then
                  (RealArray.update (a, k, RealArray.sub (tmp, i)); loop (i + 1, j, k + 1))
                else
                  let
                    val vi = RealArray.sub (tmp, i)
                    val vj = RealArray.sub (tmp, j)
                  in
                    if vi <= vj then
                      (RealArray.update (a, k, vi); loop (i + 1, j, k + 1))
                    else
                      (RealArray.update (a, k, vj); loop (i, j + 1, k + 1))
                  end
            in
              copy lo;
              loop (lo, mid + 1, lo)
            end
          fun msort (lo, hi) =
            if hi - lo <= 16 then
              let
                fun ins i =
                  if i > hi then ()
                  else
                    let
                      val key = RealArray.sub (a, i)
                      fun shift j =
                        if j >= lo andalso RealArray.sub (a, j) > key then
                          (RealArray.update (a, j + 1, RealArray.sub (a, j)); shift (j - 1))
                        else RealArray.update (a, j + 1, key)
                    in
                      shift (i - 1);
                      ins (i + 1)
                    end
              in
                ins (lo + 1)
              end
            else
              let val mid = lo + (hi - lo) div 2
              in
                msort (lo, mid);
                msort (mid + 1, hi);
                if RealArray.sub (a, mid) <= RealArray.sub (a, mid + 1) then ()
                else merge (lo, mid, hi)
              end
          val () = msort (0, n - 1)
        in
          RealArray.vector a
        end
    end

  fun sortedQuantile (sorted : RealVector.vector, p : real) : real =
    let
      val n = RealVector.length sorted
      val pos = p * Real.fromInt (n - 1)
      val lo = Real.floor pos
      val hi = Real.ceil pos
      val frac = pos - Real.fromInt lo
    in
      if lo = hi then RealVector.sub (sorted, lo)
      else (1.0 - frac) * RealVector.sub (sorted, lo) + frac * RealVector.sub (sorted, hi)
    end

  fun buildKnots (sorted : RealVector.vector, nInt : int, degree : int, knotsOpt : real vector option)
    : real * real * RealVector.vector =
    let
      val n = RealVector.length sorted
      val xMin = RealVector.sub (sorted, 0)
      val xMax = RealVector.sub (sorted, n - 1)
      val () =
        if xMin >= xMax then
          StatsError.fail (StatsError.InvalidInput, "spline basis requires non-constant x values")
        else ()
      val interior =
        case knotsOpt of
          NONE =>
            RealVector.tabulate (nInt, fn j =>
              sortedQuantile (sorted, Real.fromInt (j + 1) / Real.fromInt (nInt + 1)))
        | SOME ks =>
            let
              val lk = Vector.length ks
              val () =
                if lk <> nInt then
                  StatsError.fail (StatsError.InvalidInput, "knots length mismatches spline df")
                else ()
              fun chk (i, prev) =
                if i >= lk then ()
                else
                  let val ki = Vector.sub (ks, i)
                  in
                    if not (Real.isFinite ki) orelse ki < prev orelse ki < xMin orelse ki > xMax then
                      StatsError.fail (StatsError.InvalidInput, "knots must be finite, non-decreasing, and within [min(x), max(x)]")
                    else chk (i + 1, ki)
                  end
              val () = chk (0, Real.negInf)
            in
              RealVector.tabulate (lk, fn i => Vector.sub (ks, i))
            end
      val m = 2 * (degree + 1) + nInt
      val full = RealVector.tabulate (m, fn i =>
        if i <= degree then xMin
        else if i < degree + 1 + nInt then RealVector.sub (interior, i - degree - 1)
        else xMax)
    in
      (xMin, xMax, full)
    end

  (* Evaluate all B-spline basis functions of order `0 .. degree` at scalar `x`.
     Returns array of values for order `degree` (length `m - degree - 1`), and
     optionally order `degree - 1` and `degree - 2` if needed for derivatives. *)
  fun evalBsplineAt (knots : RealVector.vector, xMin : real, xMax : real, degree : int, xi : real)
    : RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val m = RealVector.length knots
      val n0 = m - 1 (* number of degree-0 intervals *)
      val b0 = RealArray.array (n0, 0.0)
      val () =
        if Real.== (xi, xMax) then
          let
            fun findLast j =
              if j < 0 then ()
              else if RealVector.sub (knots, j) < RealVector.sub (knots, j + 1) then
                RealArray.update (b0, j, 1.0)
              else findLast (j - 1)
          in
            findLast (n0 - 1)
          end
        else
          let
            fun findSpan j =
              if j >= n0 then ()
              else if xi >= RealVector.sub (knots, j) andalso xi < RealVector.sub (knots, j + 1) then
                RealArray.update (b0, j, 1.0)
              else findSpan (j + 1)
          in
            findSpan 0
          end
      val _ = xMin
      fun step (p, prevVec, prev2Vec, curVec) =
        if p > degree then (curVec, prevVec, prev2Vec)
        else
          let
            val np = m - p - 1
            val fp = Real.fromInt p
            val nextArr = RealArray.array (np, 0.0)
            fun fill j =
              if j >= np then ()
              else
                let
                  val d1 = RealVector.sub (knots, j + p) - RealVector.sub (knots, j)
                  val d2 = RealVector.sub (knots, j + p + 1) - RealVector.sub (knots, j + 1)
                  val t1 =
                    if d1 > 0.0 then ((xi - RealVector.sub (knots, j)) / d1) * RealVector.sub (curVec, j)
                    else 0.0
                  val t2 =
                    if d2 > 0.0 then ((RealVector.sub (knots, j + p + 1) - xi) / d2) * RealVector.sub (curVec, j + 1)
                    else 0.0
                  val _ = fp
                in
                  RealArray.update (nextArr, j, t1 + t2);
                  fill (j + 1)
                end
            val () = fill 0
          in
            step (p + 1, curVec, prevVec, RealArray.vector nextArr)
          end
      val init = RealArray.vector b0
    in
      step (1, init, init, init)
    end

  fun bsplineBasis {df : int, degree : int, knots : real vector option} (x : T.f64) : T.f64 =
    translateBoundary (fn () =>
      let
        val xv = checkFinite1D ("bsplineBasis", x)
        val n = RealVector.length xv
        val () =
          if degree < 1 then
            StatsError.fail (StatsError.InvalidInput, "bsplineBasis requires degree >= 1")
          else if df < degree then
            StatsError.fail (StatsError.InvalidInput, "bsplineBasis requires df >= degree")
          else ()
        val nInt = df - degree
        val sorted = sortRealVec xv
        val (xMin, xMax, fullKnots) = buildKnots (sorted, nInt, degree, knots)
        val arr = RealArray.array (n * df, 0.0)
        fun fillRow i =
          if i >= n then ()
          else
            let
              val (vals, _, _) = evalBsplineAt (fullKnots, xMin, xMax, degree, RealVector.sub (xv, i))
              fun fillCol j =
                if j >= df then ()
                else
                  (RealArray.update (arr, i * df + j, RealVector.sub (vals, j + 1));
                   fillCol (j + 1))
            in
              fillCol 0;
              fillRow (i + 1)
            end
        val () = fillRow 0
      in
        T.fromRealVector ([n, df], RealArray.vector arr)
      end)

  fun bsplineSecondDerivRow (knots : RealVector.vector, xMin : real, xMax : real, xi : real, nBasis : int)
    : RealVector.vector =
    let
      (* Evaluate B-spline of degree 3 and grab degree-1 values `b1` (via evalBsplineAt (_, _, _, 3, xi)) *)
      val (_, _, b1) = evalBsplineAt (knots, xMin, xMax, 3, xi)
      (* First derivative of degree-2 splines `d1[j] = 2 * (b1[j]/(t_{j+2}-t_j) - b1[j+1]/(t_{j+3}-t_{j+1}))` *)
      val n2 = nBasis + 1
      val d1 = RealVector.tabulate (n2, fn j =>
        let
          val da = RealVector.sub (knots, j + 2) - RealVector.sub (knots, j)
          val db = RealVector.sub (knots, j + 3) - RealVector.sub (knots, j + 1)
          val ta = if da > 0.0 then RealVector.sub (b1, j) / da else 0.0
          val tb = if db > 0.0 then RealVector.sub (b1, j + 1) / db else 0.0
        in
          2.0 * (ta - tb)
        end)
    in
      RealVector.tabulate (nBasis, fn j =>
        let
          val da = RealVector.sub (knots, j + 3) - RealVector.sub (knots, j)
          val db = RealVector.sub (knots, j + 4) - RealVector.sub (knots, j + 1)
          val ta = if da > 0.0 then RealVector.sub (d1, j) / da else 0.0
          val tb = if db > 0.0 then RealVector.sub (d1, j + 1) / db else 0.0
        in
          3.0 * (ta - tb)
        end)
    end

  fun naturalSplineBasis {df : int, knots : real vector option} (x : T.f64) : T.f64 =
    translateBoundary (fn () =>
      let
        val xv = checkFinite1D ("naturalSplineBasis", x)
        val n = RealVector.length xv
        val () =
          if df < 1 then
            StatsError.fail (StatsError.InvalidInput, "naturalSplineBasis requires df >= 1")
          else ()
        val nInt = df - 1
        val sorted = sortRealVec xv
        val (xMin, xMax, fullKnots) = buildKnots (sorted, nInt, 3, knots)
        val nFull = df + 3
        val nSub = df + 2 (* after dropping column 0 *)
        val bArr = RealArray.array (n * nSub, 0.0)
        fun fillRow i =
          if i >= n then ()
          else
            let
              val (vals, _, _) = evalBsplineAt (fullKnots, xMin, xMax, 3, RealVector.sub (xv, i))
              fun fillCol j =
                if j >= nSub then ()
                else
                  (RealArray.update (bArr, i * nSub + j, RealVector.sub (vals, j + 1));
                   fillCol (j + 1))
            in
              fillCol 0;
              fillRow (i + 1)
            end
        val () = fillRow 0
        val bSub = T.fromRealVector ([n, nSub], RealArray.vector bArr)
        (* Second derivative constraints at xMin and xMax for columns 1 .. nSub *)
        val d2Min = bsplineSecondDerivRow (fullKnots, xMin, xMax, xMin, nFull)
        val d2Max = bsplineSecondDerivRow (fullKnots, xMin, xMax, xMax, nFull)
        val ct = T.tabulate D.f64 ([nSub, 2], fn [j, c] =>
          if c = 0 then RealVector.sub (d2Min, j + 1)
          else RealVector.sub (d2Max, j + 1)
          | _ => 0.0)
        val {q, ...} = Lapack.qr {mode = Lapack.QrComplete} ct
        val qNull = T.slice (q, [T.All, T.Range {start = SOME 2, stop = NONE, step = NONE}])
      in
        Blas.matmul (bSub, qNull)
      end)
end
