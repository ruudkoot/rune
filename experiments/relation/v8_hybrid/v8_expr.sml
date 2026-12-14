(* V8Expr: Unified reified typed expression DSL and aggregate descriptors.
   Combines V2's compile-time typed 'a expr safety (including Expr.map /
   custom ADTs / 2-valued & 3-valued logic) with V3's reified AST for
   SQLite pushdown, predicate splitting, projection pruning, and vectorized
   unboxed evaluation (Pure SML '97, zero _prim). *)
structure V8Expr =
struct
  datatype lit =
      LNull
    | LInt of int
    | LInt64 of Int64.int
    | LReal of real
    | LBool of bool
    | LStr of string
    | LDate of int
    | LCustom of {show : string, value : exn}

  datatype un_op =
      UNeg
    | UAbs
    | UNot
    | UNot3
    | UIsNull
    | UIsNotNull
    | UToLower
    | UToUpper
    | UStrLen
    | UDateYear
    | UDateMonth
    | UDateDay
    | UToReal
    | UInt64ToReal
    | URealToInt

  datatype bin_op =
      BAdd
    | BSub
    | BMul
    | BDiv
    | BDivInt
    | BMod
    | BGt
    | BLt
    | BGe
    | BLe
    | BGt3
    | BLt3
    | BGe3
    | BLe3
    | BEq
    | BNeq
    | BEqMissing
    | BEq3
    | BNeq3
    | BAnd
    | BOr
    | BAnd3
    | BOr3
    | BStrConcat
    | BStrContains

  datatype ast =
      ACol of string * V8Col.col_kind option
    | ALit of lit
    | AUnOp of un_op * ast
    | ABinOp of bin_op * ast * ast
    | AFillNull of ast * ast
    | ACoalesce of ast list
    | AIfElse of ast * ast * ast
    | AIsIn of ast * lit list
    | ABetween of ast * ast * ast
    | AAlias of ast * string
    | AUdf of {
        name : string,
        args : ast list,
        applyAt : (exn option list) -> exn option
      }

  type 'a expr = {
    ast : ast,
    deps : string list,
    ordHash : 'a OrdHash.t option,
    box : 'a -> exn,
    unbox : exn -> 'a,
    compile : (string -> V8Col.col_data) -> (int -> 'a option)
  }

  type 'a t = 'a expr

  (* ---- String / AST utilities ---- *)

  fun dedupStrings (xs : string list) : string list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (x :: rest, seen, acc) =
            if StringSet.member (seen, x) then go (rest, seen, acc)
            else go (rest, StringSet.add (seen, x), x :: acc)
    in
      go (xs, StringSet.empty, [])
    end

  fun mergeDeps (a : string list, b : string list) : string list =
    dedupStrings (a @ b)

  fun astDepsRaw (a : ast) : string list =
    case a of
      ACol (s, _) => [s]
    | ALit _ => []
    | AUnOp (_, x) => astDepsRaw x
    | ABinOp (_, x, y) => astDepsRaw x @ astDepsRaw y
    | AFillNull (x, y) => astDepsRaw x @ astDepsRaw y
    | ACoalesce xs => List.concat (List.map astDepsRaw xs)
    | AIfElse (c, t, f) => astDepsRaw c @ astDepsRaw t @ astDepsRaw f
    | AIsIn (x, _) => astDepsRaw x
    | ABetween (x, lo, hi) => astDepsRaw x @ astDepsRaw lo @ astDepsRaw hi
    | AAlias (x, _) => astDepsRaw x
    | AUdf {args, ...} => List.concat (List.map astDepsRaw args)

  fun astDeps (a : ast) : string list = dedupStrings (astDepsRaw a)

  fun deps (e : 'a expr) : string list = #deps e
  fun astOf (e : 'a expr) : ast = #ast e

  fun substAst (f : string -> ast option) (a : ast) : ast =
    case a of
      ACol (s, _) => (case f s of SOME a' => a' | NONE => a)
    | ALit _ => a
    | AUnOp (u, x) => AUnOp (u, substAst f x)
    | ABinOp (b, x, y) => ABinOp (b, substAst f x, substAst f y)
    | AFillNull (x, y) => AFillNull (substAst f x, substAst f y)
    | ACoalesce xs => ACoalesce (List.map (substAst f) xs)
    | AIfElse (c, t, fl) => AIfElse (substAst f c, substAst f t, substAst f fl)
    | AIsIn (x, ls) => AIsIn (substAst f x, ls)
    | ABetween (x, lo, hi) => ABetween (substAst f x, substAst f lo, substAst f hi)
    | AAlias (x, n) => AAlias (substAst f x, n)
    | AUdf {name, args, applyAt} =>
        AUdf {name = name, args = List.map (substAst f) args, applyAt = applyAt}

  fun renameAst (mapping : (string * string) list) (a : ast) : ast =
    substAst (fn s =>
      case List.find (fn (oldN, _) => oldN = s) mapping of
        SOME (_, newN) => SOME (ACol (newN, NONE))
      | NONE => NONE) a

  fun astContainsUdf (a : ast) : bool =
    case a of
      ACol _ => false
    | ALit (LCustom _) => true
    | ALit _ => false
    | AUnOp (_, x) => astContainsUdf x
    | ABinOp (_, x, y) => astContainsUdf x orelse astContainsUdf y
    | AFillNull (x, y) => astContainsUdf x orelse astContainsUdf y
    | ACoalesce xs => List.exists astContainsUdf xs
    | AIfElse (c, t, f) => astContainsUdf c orelse astContainsUdf t orelse astContainsUdf f
    | AIsIn (x, ls) => astContainsUdf x orelse List.exists (fn LCustom _ => true | _ => false) ls
    | ABetween (x, lo, hi) => astContainsUdf x orelse astContainsUdf lo orelse astContainsUdf hi
    | AAlias (x, _) => astContainsUdf x
    | AUdf _ => true

  fun astIsSqlTranslatable (a : ast) : bool =
    case a of
      ACol _ => true
    | ALit (LCustom _) => false
    | ALit _ => true
    | AUnOp (UDateYear, _) => false
    | AUnOp (UDateMonth, _) => false
    | AUnOp (UDateDay, _) => false
    | AUnOp (_, x) => astIsSqlTranslatable x
    | ABinOp (_, x, y) => astIsSqlTranslatable x andalso astIsSqlTranslatable y
    | AFillNull (x, y) => astIsSqlTranslatable x andalso astIsSqlTranslatable y
    | ACoalesce xs => List.all astIsSqlTranslatable xs
    | AIfElse (c, t, f) =>
        astIsSqlTranslatable c andalso astIsSqlTranslatable t andalso astIsSqlTranslatable f
    | AIsIn (x, ls) =>
        astIsSqlTranslatable x andalso not (List.exists (fn LCustom _ => true | _ => false) ls)
    | ABetween (x, lo, hi) =>
        astIsSqlTranslatable x andalso astIsSqlTranslatable lo andalso astIsSqlTranslatable hi
    | AAlias (x, _) => astIsSqlTranslatable x
    | AUdf _ => false

  fun isSqlTranslatable (e : 'a expr) : bool = astIsSqlTranslatable (#ast e)
  fun containsUdf (e : 'a expr) : bool = astContainsUdf (#ast e)

  fun splitConjunctsAst (a : ast) : ast list =
    case a of
      ABinOp (BAnd, x, y) => splitConjunctsAst x @ splitConjunctsAst y
    | ABinOp (BAnd3, x, y) => splitConjunctsAst x @ splitConjunctsAst y
    | _ => [a]

  fun combineConjunctsAst (xs : ast list) : ast =
    case xs of
      [] => ALit (LBool true)
    | [x] => x
    | x :: rest => List.foldl (fn (y, acc) => ABinOp (BAnd, acc, y)) x rest

  fun selectHintsFromAst (a : ast) : FdSet.select_hint list =
    case a of
      ABinOp (BAnd, x, y) => selectHintsFromAst x @ selectHintsFromAst y
    | ABinOp (BEq, ACol (c, _), ALit LNull) => []
    | ABinOp (BEq, ALit LNull, ACol (c, _)) => []
    | ABinOp (BEq, ACol (c, _), ALit _) => [FdSet.ConstEq c]
    | ABinOp (BEq, ALit _, ACol (c, _)) => [FdSet.ConstEq c]
    | ABinOp (BEq, ACol (c1, _), ACol (c2, _)) => [FdSet.AttrEq (c1, c2)]
    | ABinOp (BEqMissing, ACol (c, _), ALit _) => [FdSet.ConstEq c]
    | ABinOp (BEqMissing, ALit _, ACol (c, _)) => [FdSet.ConstEq c]
    | ABinOp (BEqMissing, ACol (c1, _), ACol (c2, _)) => [FdSet.AttrEq (c1, c2)]
    | _ => []

  fun selectHints (e : bool expr) : FdSet.select_hint list =
    selectHintsFromAst (#ast e)

  (* ---- Pretty printing of ASTs ---- *)

  fun showLit (l : lit) : string =
    case l of
      LNull => "NULL"
    | LInt n => Int.toString n
    | LInt64 n => Int64.toString n
    | LReal r => Real.toString r
    | LBool b => Bool.toString b
    | LStr s => "'" ^ s ^ "'"
    | LDate rd => CalendarFormat.toIsoDate (CivilDate.fromRataDie rd)
    | LCustom {show, ...} => show

  fun showAst (a : ast) : string =
    case a of
      ACol (s, _) => s
    | ALit l => showLit l
    | AUnOp (u, x) =>
        (case u of
           UNeg => "-" ^ showAst x
         | UAbs => "abs(" ^ showAst x ^ ")"
         | UNot => "not(" ^ showAst x ^ ")"
         | UNot3 => "not3(" ^ showAst x ^ ")"
         | UIsNull => "isNull(" ^ showAst x ^ ")"
         | UIsNotNull => "isNotNull(" ^ showAst x ^ ")"
         | UToLower => "lower(" ^ showAst x ^ ")"
         | UToUpper => "upper(" ^ showAst x ^ ")"
         | UStrLen => "len(" ^ showAst x ^ ")"
         | UDateYear => "year(" ^ showAst x ^ ")"
         | UDateMonth => "month(" ^ showAst x ^ ")"
         | UDateDay => "day(" ^ showAst x ^ ")"
         | UToReal => "toReal(" ^ showAst x ^ ")"
         | UInt64ToReal => "int64ToReal(" ^ showAst x ^ ")"
         | URealToInt => "realToInt(" ^ showAst x ^ ")")
    | ABinOp (b, x, y) =>
        let
          val opS =
            case b of
              BAdd => "+" | BSub => "-" | BMul => "*" | BDiv => "/" | BDivInt => "div" | BMod => "%"
            | BGt => ">" | BLt => "<" | BGe => ">=" | BLe => "<="
            | BGt3 => ">3" | BLt3 => "<3" | BGe3 => ">=3" | BLe3 => "<=3"
            | BEq => "=" | BNeq => "<>" | BEqMissing => "is"
            | BEq3 => "=3" | BNeq3 => "<>3"
            | BAnd => "AND" | BOr => "OR" | BAnd3 => "AND3" | BOr3 => "OR3"
            | BStrConcat => "||" | BStrContains => "contains"
        in
          "(" ^ showAst x ^ " " ^ opS ^ " " ^ showAst y ^ ")"
        end
    | AFillNull (x, y) => "fillNull(" ^ showAst x ^ ", " ^ showAst y ^ ")"
    | ACoalesce xs => "coalesce(" ^ String.concatWith ", " (List.map showAst xs) ^ ")"
    | AIfElse (c, t, f) =>
        "if(" ^ showAst c ^ ", " ^ showAst t ^ ", " ^ showAst f ^ ")"
    | AIsIn (x, ls) =>
        showAst x ^ " in [" ^ String.concatWith ", " (List.map showLit ls) ^ "]"
    | ABetween (x, lo, hi) =>
        showAst x ^ " between " ^ showAst lo ^ " and " ^ showAst hi
    | AAlias (x, n) => showAst x ^ " AS " ^ n
    | AUdf {name, args, ...} =>
        "udf:" ^ name ^ "(" ^ String.concatWith ", " (List.map showAst args) ^ ")"

  fun showExpr (e : 'a expr) : string = showAst (#ast e)

  (* ---- Dynamic AST Evaluator (supports arbitrary substituted ASTs & AUdf) ---- *)

  fun unboxToReal (e : exn) : real option =
    case e of
      V8Col.BoxReal r => SOME r
    | V8Col.BoxInt n => SOME (Real.fromInt n)
    | V8Col.BoxInt64 n => SOME (Real.fromLargeInt (Int64.toLarge n))
    | V8Col.BoxBool b => SOME (if b then 1.0 else 0.0)
    | _ => NONE

  fun exnEq (a : exn, b : exn) : bool =
    case (a, b) of
      (V8Col.BoxInt x, V8Col.BoxInt y) => x = y
    | (V8Col.BoxInt64 x, V8Col.BoxInt64 y) => x = y
    | (V8Col.BoxReal x, V8Col.BoxReal y) => #compare OrdHash.realTotal (x, y) = EQUAL
    | (V8Col.BoxInt x, V8Col.BoxReal y) => #compare OrdHash.realTotal (Real.fromInt x, y) = EQUAL
    | (V8Col.BoxReal x, V8Col.BoxInt y) => #compare OrdHash.realTotal (x, Real.fromInt y) = EQUAL
    | (V8Col.BoxBool x, V8Col.BoxBool y) => x = y
    | (V8Col.BoxStr x, V8Col.BoxStr y) => x = y
    | (V8Col.BoxDate x, V8Col.BoxDate y) => CivilDate.compare (x, y) = EQUAL
    | _ => false

  fun exnCmp (a : exn, b : exn) : order option =
    case (a, b) of
      (V8Col.BoxInt x, V8Col.BoxInt y) => SOME (Int.compare (x, y))
    | (V8Col.BoxInt64 x, V8Col.BoxInt64 y) => SOME (Int64.compare (x, y))
    | (V8Col.BoxReal x, V8Col.BoxReal y) =>
        if Real.isNan x orelse Real.isNan y then NONE else SOME (Real.compare (x, y))
    | (V8Col.BoxInt x, V8Col.BoxReal y) =>
        if Real.isNan y then NONE else SOME (Real.compare (Real.fromInt x, y))
    | (V8Col.BoxReal x, V8Col.BoxInt y) =>
        if Real.isNan x then NONE else SOME (Real.compare (x, Real.fromInt y))
    | (V8Col.BoxBool x, V8Col.BoxBool y) => SOME (#compare OrdHash.bool (x, y))
    | (V8Col.BoxStr x, V8Col.BoxStr y) => SOME (String.compare (x, y))
    | (V8Col.BoxDate x, V8Col.BoxDate y) => SOME (CivilDate.compare (x, y))
    | _ => NONE

  fun boxOfLit (l : lit) : exn option =
    case l of
      LNull => NONE
    | LInt n => SOME (V8Col.BoxInt n)
    | LInt64 n => SOME (V8Col.BoxInt64 n)
    | LReal r => SOME (V8Col.BoxReal r)
    | LBool b => SOME (V8Col.BoxBool b)
    | LStr s => SOME (V8Col.BoxStr s)
    | LDate rd => SOME (V8Col.BoxDate (CivilDate.fromRataDie rd))
    | LCustom {value, ...} => SOME value

  fun strHasSub (s : string, pat : string) : bool = String.isSubstring pat s

  fun compileAstBox (a : ast) (lookup : string -> V8Col.col_data) : int -> exn option =
    case a of
      ACol (nm, _) =>
        let val cd = lookup nm
        in fn i => V8Col.getBoxAt (cd, i) end
    | ALit l =>
        let val v = boxOfLit l
        in fn _ => v end
    | AAlias (x, _) => compileAstBox x lookup
    | AUnOp (u, x) =>
        let val ex = compileAstBox x lookup
        in
          case u of
            UNeg => (fn i =>
              case ex i of
                NONE => NONE
              | SOME (V8Col.BoxInt n) => SOME (V8Col.BoxInt (~n))
              | SOME (V8Col.BoxInt64 n) => SOME (V8Col.BoxInt64 (Int64.~ n))
              | SOME (V8Col.BoxReal r) => SOME (V8Col.BoxReal (~r))
              | _ => NONE)
          | UAbs => (fn i =>
              case ex i of
                NONE => NONE
              | SOME (V8Col.BoxInt n) => SOME (V8Col.BoxInt (Int.abs n))
              | SOME (V8Col.BoxInt64 n) => SOME (V8Col.BoxInt64 (Int64.abs n))
              | SOME (V8Col.BoxReal r) => SOME (V8Col.BoxReal (Real.abs r))
              | _ => NONE)
          | UNot => (fn i =>
              case ex i of
                SOME (V8Col.BoxBool b) => SOME (V8Col.BoxBool (not b))
              | NONE => SOME (V8Col.BoxBool true)
              | _ => SOME (V8Col.BoxBool false))
          | UNot3 => (fn i =>
              case ex i of
                SOME (V8Col.BoxBool b) => SOME (V8Col.BoxBool (not b))
              | _ => NONE)
          | UIsNull => (fn i =>
              case ex i of NONE => SOME (V8Col.BoxBool true) | SOME _ => SOME (V8Col.BoxBool false))
          | UIsNotNull => (fn i =>
              case ex i of NONE => SOME (V8Col.BoxBool false) | SOME _ => SOME (V8Col.BoxBool true))
          | UToLower => (fn i =>
              case ex i of SOME (V8Col.BoxStr s) => SOME (V8Col.BoxStr (String.map Char.toLower s)) | _ => NONE)
          | UToUpper => (fn i =>
              case ex i of SOME (V8Col.BoxStr s) => SOME (V8Col.BoxStr (String.map Char.toUpper s)) | _ => NONE)
          | UStrLen => (fn i =>
              case ex i of SOME (V8Col.BoxStr s) => SOME (V8Col.BoxInt (String.size s)) | _ => NONE)
          | UDateYear => (fn i =>
              case ex i of SOME (V8Col.BoxDate d) => SOME (V8Col.BoxInt (#year (CivilDate.toYmd d))) | _ => NONE)
          | UDateMonth => (fn i =>
              case ex i of SOME (V8Col.BoxDate d) => SOME (V8Col.BoxInt (#month (CivilDate.toYmd d))) | _ => NONE)
          | UDateDay => (fn i =>
              case ex i of SOME (V8Col.BoxDate d) => SOME (V8Col.BoxInt (#day (CivilDate.toYmd d))) | _ => NONE)
          | UToReal => (fn i =>
              case ex i of SOME v => Option.map V8Col.BoxReal (unboxToReal v) | NONE => NONE)
          | UInt64ToReal => (fn i =>
              case ex i of SOME v => Option.map V8Col.BoxReal (unboxToReal v) | NONE => NONE)
          | URealToInt => (fn i =>
              case ex i of SOME (V8Col.BoxReal r) => SOME (V8Col.BoxInt (Real.floor r)) | _ => NONE)
        end
    | ABinOp (bop, x, y) =>
        let
          val ex = compileAstBox x lookup
          val ey = compileAstBox y lookup
        in
          case bop of
            BAnd => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxBool true), SOME (V8Col.BoxBool true)) => SOME (V8Col.BoxBool true)
              | _ => SOME (V8Col.BoxBool false))
          | BOr => (fn i =>
              case ex i of
                SOME (V8Col.BoxBool true) => SOME (V8Col.BoxBool true)
              | _ =>
                  case ey i of
                    SOME (V8Col.BoxBool true) => SOME (V8Col.BoxBool true)
                  | _ => SOME (V8Col.BoxBool false))
          | BAnd3 => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxBool false), _) => SOME (V8Col.BoxBool false)
              | (_, SOME (V8Col.BoxBool false)) => SOME (V8Col.BoxBool false)
              | (SOME (V8Col.BoxBool true), SOME (V8Col.BoxBool true)) => SOME (V8Col.BoxBool true)
              | _ => NONE)
          | BOr3 => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxBool true), _) => SOME (V8Col.BoxBool true)
              | (_, SOME (V8Col.BoxBool true)) => SOME (V8Col.BoxBool true)
              | (SOME (V8Col.BoxBool false), SOME (V8Col.BoxBool false)) => SOME (V8Col.BoxBool false)
              | _ => NONE)
          | BEqMissing => (fn i =>
              case (ex i, ey i) of
                (NONE, NONE) => SOME (V8Col.BoxBool true)
              | (SOME a, SOME b) => SOME (V8Col.BoxBool (exnEq (a, b)))
              | _ => SOME (V8Col.BoxBool false))
          | BEq => (fn i =>
              case (ex i, ey i) of
                (SOME a, SOME b) => SOME (V8Col.BoxBool (exnEq (a, b)))
              | _ => SOME (V8Col.BoxBool false))
          | BNeq => (fn i =>
              case (ex i, ey i) of
                (SOME a, SOME b) => SOME (V8Col.BoxBool (not (exnEq (a, b))))
              | _ => SOME (V8Col.BoxBool false))
          | BEq3 => (fn i =>
              case (ex i, ey i) of
                (NONE, _) => NONE
              | (_, NONE) => NONE
              | (SOME a, SOME b) => SOME (V8Col.BoxBool (exnEq (a, b))))
          | BNeq3 => (fn i =>
              case (ex i, ey i) of
                (NONE, _) => NONE
              | (_, NONE) => NONE
              | (SOME a, SOME b) => SOME (V8Col.BoxBool (not (exnEq (a, b)))))
          | BGt => (fn i =>
              case (ex i, ey i) of
                (SOME a, SOME b) =>
                  SOME (V8Col.BoxBool (case exnCmp (a, b) of SOME GREATER => true | _ => false))
              | _ => SOME (V8Col.BoxBool false))
          | BLt => (fn i =>
              case (ex i, ey i) of
                (SOME a, SOME b) =>
                  SOME (V8Col.BoxBool (case exnCmp (a, b) of SOME LESS => true | _ => false))
              | _ => SOME (V8Col.BoxBool false))
          | BGe => (fn i =>
              case (ex i, ey i) of
                (SOME a, SOME b) =>
                  SOME (V8Col.BoxBool (case exnCmp (a, b) of SOME GREATER => true | SOME EQUAL => true | _ => false))
              | _ => SOME (V8Col.BoxBool false))
          | BLe => (fn i =>
              case (ex i, ey i) of
                (SOME a, SOME b) =>
                  SOME (V8Col.BoxBool (case exnCmp (a, b) of SOME LESS => true | SOME EQUAL => true | _ => false))
              | _ => SOME (V8Col.BoxBool false))
          | BGt3 => (fn i =>
              case (ex i, ey i) of
                (NONE, _) => NONE
              | (_, NONE) => NONE
              | (SOME a, SOME b) =>
                  Option.map (fn ord => V8Col.BoxBool (ord = GREATER)) (exnCmp (a, b)))
          | BLt3 => (fn i =>
              case (ex i, ey i) of
                (NONE, _) => NONE
              | (_, NONE) => NONE
              | (SOME a, SOME b) =>
                  Option.map (fn ord => V8Col.BoxBool (ord = LESS)) (exnCmp (a, b)))
          | BGe3 => (fn i =>
              case (ex i, ey i) of
                (NONE, _) => NONE
              | (_, NONE) => NONE
              | (SOME a, SOME b) =>
                  Option.map (fn ord => V8Col.BoxBool (ord = GREATER orelse ord = EQUAL)) (exnCmp (a, b)))
          | BLe3 => (fn i =>
              case (ex i, ey i) of
                (NONE, _) => NONE
              | (_, NONE) => NONE
              | (SOME a, SOME b) =>
                  Option.map (fn ord => V8Col.BoxBool (ord = LESS orelse ord = EQUAL)) (exnCmp (a, b)))
          | BAdd => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxInt a), SOME (V8Col.BoxInt b)) => SOME (V8Col.BoxInt (a + b))
              | (SOME (V8Col.BoxInt64 a), SOME (V8Col.BoxInt64 b)) => SOME (V8Col.BoxInt64 (Int64.+ (a, b)))
              | (SOME a, SOME b) =>
                  (case (unboxToReal a, unboxToReal b) of
                     (SOME ra, SOME rb) => SOME (V8Col.BoxReal (ra + rb))
                   | _ => NONE)
              | _ => NONE)
          | BSub => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxInt a), SOME (V8Col.BoxInt b)) => SOME (V8Col.BoxInt (a - b))
              | (SOME (V8Col.BoxInt64 a), SOME (V8Col.BoxInt64 b)) => SOME (V8Col.BoxInt64 (Int64.- (a, b)))
              | (SOME a, SOME b) =>
                  (case (unboxToReal a, unboxToReal b) of
                     (SOME ra, SOME rb) => SOME (V8Col.BoxReal (ra - rb))
                   | _ => NONE)
              | _ => NONE)
          | BMul => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxInt a), SOME (V8Col.BoxInt b)) => SOME (V8Col.BoxInt (a * b))
              | (SOME (V8Col.BoxInt64 a), SOME (V8Col.BoxInt64 b)) => SOME (V8Col.BoxInt64 (Int64.* (a, b)))
              | (SOME a, SOME b) =>
                  (case (unboxToReal a, unboxToReal b) of
                     (SOME ra, SOME rb) => SOME (V8Col.BoxReal (ra * rb))
                   | _ => NONE)
              | _ => NONE)
          | BDiv => (fn i =>
              case (ex i, ey i) of
                (SOME a, SOME b) =>
                  (case (unboxToReal a, unboxToReal b) of
                     (SOME ra, SOME rb) => SOME (V8Col.BoxReal (ra / rb))
                   | _ => NONE)
              | _ => NONE)
          | BDivInt => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxInt a), SOME (V8Col.BoxInt b)) => SOME (V8Col.BoxInt (Int.div (a, b)))
              | (SOME (V8Col.BoxInt64 a), SOME (V8Col.BoxInt64 b)) => SOME (V8Col.BoxInt64 (Int64.div (a, b)))
              | _ => NONE)
          | BMod => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxInt a), SOME (V8Col.BoxInt b)) => SOME (V8Col.BoxInt (Int.mod (a, b)))
              | _ => NONE)
          | BStrConcat => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxStr a), SOME (V8Col.BoxStr b)) => SOME (V8Col.BoxStr (a ^ b))
              | _ => NONE)
          | BStrContains => (fn i =>
              case (ex i, ey i) of
                (SOME (V8Col.BoxStr a), SOME (V8Col.BoxStr b)) => SOME (V8Col.BoxBool (strHasSub (a, b)))
              | _ => SOME (V8Col.BoxBool false))
        end
    | AFillNull (x, d) =>
        let val ex = compileAstBox x lookup
            val ed = compileAstBox d lookup
        in fn i => case ex i of SOME v => SOME v | NONE => ed i end
    | ACoalesce xs =>
        let
          val evs = List.map (fn x => compileAstBox x lookup) xs
          fun pick ([], _) = NONE
            | pick (f :: rest, i) = case f i of SOME v => SOME v | NONE => pick (rest, i)
        in
          fn i => pick (evs, i)
        end
    | AIfElse (c, t, f) =>
        let
          val ec = compileAstBox c lookup
          val et = compileAstBox t lookup
          val ef = compileAstBox f lookup
        in
          fn i => case ec i of SOME (V8Col.BoxBool true) => et i | _ => ef i
        end
    | AIsIn (x, ls) =>
        let
          val ex = compileAstBox x lookup
          val lBoxes = List.mapPartial boxOfLit ls
        in
          fn i =>
            case ex i of
              NONE => SOME (V8Col.BoxBool false)
            | SOME v => SOME (V8Col.BoxBool (List.exists (fn lb => exnEq (v, lb)) lBoxes))
        end
    | ABetween (x, lo, hi) =>
        let
          val ex = compileAstBox x lookup
          val elo = compileAstBox lo lookup
          val ehi = compileAstBox hi lookup
        in
          fn i =>
            case (ex i, elo i, ehi i) of
              (SOME v, SOME l, SOME h) =>
                let
                  val okLo = case exnCmp (v, l) of SOME LESS => false | NONE => false | _ => true
                  val okHi = case exnCmp (v, h) of SOME GREATER => false | NONE => false | _ => true
                in
                  SOME (V8Col.BoxBool (okLo andalso okHi))
                end
            | _ => SOME (V8Col.BoxBool false)
        end
    | AUdf {args, applyAt, ...} =>
        let
          val argFns = List.map (fn arg => compileAstBox arg lookup) args
        in
          fn i => applyAt (List.map (fn f => f i) argFns)
        end

  (* ---- Fast Vectorized AST Evaluator for Unboxed Expressions & Masks ---- *)

  fun evalMaskFast (a : ast, lookup : string -> V8Col.col_data, nrows : int) : bool vector option =
    case a of
      ABinOp (BAnd, x, y) =>
        (case (evalMaskFast (x, lookup, nrows), evalMaskFast (y, lookup, nrows)) of
           (SOME mx, SOME my) =>
             SOME (Vector.tabulate (nrows, fn i => Vector.sub (mx, i) andalso Vector.sub (my, i)))
         | _ => NONE)
    | ABinOp (BOr, x, y) =>
        (case (evalMaskFast (x, lookup, nrows), evalMaskFast (y, lookup, nrows)) of
           (SOME mx, SOME my) =>
             SOME (Vector.tabulate (nrows, fn i => Vector.sub (mx, i) orelse Vector.sub (my, i)))
         | _ => NONE)
    | ABinOp (BEq, ABinOp (BMod, ACol (nm, _), ALit (LInt d)), ALit (LInt target)) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SInt v) =>
              SOME (Vector.tabulate (nrows, fn i => Int.mod (Vector.sub (v, i), d) = target))
          | _ => NONE
        end
    | ABinOp (BEq, ACol (nm, _), ALit (LInt target)) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SInt v) =>
              SOME (Vector.tabulate (nrows, fn i => Vector.sub (v, i) = target))
          | _ => NONE
        end
    | ABinOp (BEq, ACol (nm, _), ALit (LStr target)) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SStr v) =>
              SOME (Vector.tabulate (nrows, fn i => Vector.sub (v, i) = target))
          | (NONE, V8Col.SDictStr {codes, dict}) =>
              let
                val nD = Vector.length dict
                fun findCode k =
                  if k >= nD then ~1
                  else if Vector.sub (dict, k) = target then k
                  else findCode (k + 1)
                val targetCode = findCode 0
              in
                if targetCode < 0 then SOME (Vector.tabulate (nrows, fn _ => false))
                else SOME (Vector.tabulate (nrows, fn i => Vector.sub (codes, i) = targetCode))
              end
          | _ => NONE
        end
    | ABinOp (BGt, ACol (nm, _), ALit (LReal target)) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SReal v) =>
              SOME (Vector.tabulate (nrows, fn i => RealVector.sub (v, i) > target))
          | _ => NONE
        end
    | ABinOp (BGt, ACol (nm, _), ALit (LInt target)) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SInt v) =>
              SOME (Vector.tabulate (nrows, fn i => Vector.sub (v, i) > target))
          | _ => NONE
        end
    | ABinOp (BGe, ACol (nm, _), ALit (LInt target)) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SInt v) =>
              SOME (Vector.tabulate (nrows, fn i => Vector.sub (v, i) >= target))
          | _ => NONE
        end
    | ABinOp (BLt, ACol (nm, _), ALit (LInt target)) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SInt v) =>
              SOME (Vector.tabulate (nrows, fn i => Vector.sub (v, i) < target))
          | _ => NONE
        end
    | ACol (nm, _) =>
        let val cd = lookup nm
        in
          case (V8Col.dataValidity cd, V8Col.dataStore cd) of
            (NONE, V8Col.SBool {bits, ...}) =>
              SOME (Vector.tabulate (nrows, fn i => V8Col.bitGet (bits, i)))
          | _ => NONE
        end
    | _ => NONE

  fun evalRealFast (a : ast, lookup : string -> V8Col.col_data, nrows : int) : RealVector.vector option =
    case a of
      ACol (nm, _) =>
        let val cd = lookup nm
        in V8Col.getRealVector cd end
    | ALit (LReal r) => SOME (RealVector.tabulate (nrows, fn _ => r))
    | ALit (LInt n) => SOME (RealVector.tabulate (nrows, fn _ => Real.fromInt n))
    | ABinOp (BAdd, x, y) =>
        (case (evalRealFast (x, lookup, nrows), evalRealFast (y, lookup, nrows)) of
           (SOME vx, SOME vy) =>
             SOME (RealVector.tabulate (nrows, fn i => RealVector.sub (vx, i) + RealVector.sub (vy, i)))
         | _ => NONE)
    | ABinOp (BSub, x, y) =>
        (case (evalRealFast (x, lookup, nrows), evalRealFast (y, lookup, nrows)) of
           (SOME vx, SOME vy) =>
             SOME (RealVector.tabulate (nrows, fn i => RealVector.sub (vx, i) - RealVector.sub (vy, i)))
         | _ => NONE)
    | ABinOp (BMul, x, y) =>
        (case (evalRealFast (x, lookup, nrows), evalRealFast (y, lookup, nrows)) of
           (SOME vx, SOME vy) =>
             SOME (RealVector.tabulate (nrows, fn i => RealVector.sub (vx, i) * RealVector.sub (vy, i)))
         | _ => NONE)
    | ABinOp (BDiv, x, y) =>
        (case (evalRealFast (x, lookup, nrows), evalRealFast (y, lookup, nrows)) of
           (SOME vx, SOME vy) =>
             SOME (RealVector.tabulate (nrows, fn i => RealVector.sub (vx, i) / RealVector.sub (vy, i)))
         | _ => NONE)
    | _ => NONE

  fun filterIndices (pred : bool expr, lookup : string -> V8Col.col_data, nrows : int) : int vector =
    case evalMaskFast (#ast pred, lookup, nrows) of
      SOME maskVec =>
        let
          val arr = DynArray.new (Int.max (8, nrows div 4), 0)
          fun go i =
            if i >= nrows then ()
            else (if Vector.sub (maskVec, i) then DynArray.push (arr, i) else (); go (i + 1))
        in
          go 0;
          DynArray.toVector arr
        end
    | NONE =>
        let
          val ev = (#compile pred) lookup
          val arr = DynArray.new (Int.max (8, nrows div 4), 0)
          fun go i =
            if i >= nrows then ()
            else (
              case ev i of
                SOME true => DynArray.push (arr, i)
              | _ => ();
              go (i + 1)
            )
        in
          go 0;
          DynArray.toVector arr
        end

  fun evalToCol (c : 'a V8Col.col, e : 'a expr, lookup : string -> V8Col.col_data, nrows : int) : V8Col.col_data =
    let
      val nm = V8Col.name c
    in
      case V8Col.kind c of
        V8Col.KReal =>
          (case evalRealFast (#ast e, lookup, nrows) of
             SOME rv => V8Col.ofRealVector nm rv
           | NONE => V8Col.tabulateOpt c nrows ((#compile e) lookup))
      | _ => V8Col.tabulateOpt c nrows ((#compile e) lookup)
    end

  fun evalAstToCol (outName : string, a : ast, lookup : string -> V8Col.col_data, nrows : int) : V8Col.col_data =
    case evalRealFast (a, lookup, nrows) of
      SOME rv => V8Col.ofRealVector outName rv
    | NONE =>
        case a of
          ACol (nm, _) => V8Col.renameData (lookup nm, outName)
        | AAlias (x, _) => evalAstToCol (outName, x, lookup, nrows)
        | _ =>
            let
              val ev = compileAstBox a lookup
              val boxes = Vector.tabulate (nrows, ev)
              fun inferKind i =
                if i >= nrows then V8Col.KString
                else
                  case Vector.sub (boxes, i) of
                    NONE => inferKind (i + 1)
                  | SOME (V8Col.BoxInt _) => V8Col.KInt
                  | SOME (V8Col.BoxInt64 _) => V8Col.KInt64
                  | SOME (V8Col.BoxReal _) => V8Col.KReal
                  | SOME (V8Col.BoxBool _) => V8Col.KBool
                  | SOME (V8Col.BoxStr _) => V8Col.KString
                  | SOME (V8Col.BoxDate _) => V8Col.KDate
                  | SOME _ => V8Col.KString
            in
              case inferKind 0 of
                V8Col.KInt =>
                  V8Col.tabulateOpt (V8Col.int outName) nrows (fn i =>
                    case Vector.sub (boxes, i) of SOME (V8Col.BoxInt n) => SOME n | _ => NONE)
              | V8Col.KInt64 =>
                  V8Col.tabulateOpt (V8Col.int64 outName) nrows (fn i =>
                    case Vector.sub (boxes, i) of SOME (V8Col.BoxInt64 n) => SOME n | _ => NONE)
              | V8Col.KReal =>
                  V8Col.tabulateOpt (V8Col.real outName) nrows (fn i =>
                    case Vector.sub (boxes, i) of SOME v => unboxToReal v | NONE => NONE)
              | V8Col.KBool =>
                  V8Col.tabulateOpt (V8Col.bool outName) nrows (fn i =>
                    case Vector.sub (boxes, i) of SOME (V8Col.BoxBool b) => SOME b | _ => NONE)
              | V8Col.KDate =>
                  V8Col.tabulateOpt (V8Col.date outName) nrows (fn i =>
                    case Vector.sub (boxes, i) of SOME (V8Col.BoxDate d) => SOME d | _ => NONE)
              | _ =>
                  V8Col.tabulateOpt (V8Col.string outName) nrows (fn i =>
                    case Vector.sub (boxes, i) of SOME (V8Col.BoxStr s) => SOME s | _ => NONE)
            end

  fun substExpr (f : string -> ast option) (e : 'a expr) : 'a expr =
    let
      val ast' = substAst f (#ast e)
      val deps' = astDeps ast'
      val unboxFn = #unbox e
    in
      {ast = ast',
       deps = deps',
       ordHash = #ordHash e,
       box = #box e,
       unbox = unboxFn,
       compile = fn lookup =>
         let val ev = compileAstBox ast' lookup
         in fn i => Option.map unboxFn (ev i) end}
    end

  fun renameExpr (mapping : (string * string) list) (e : 'a expr) : 'a expr =
    let
      val ast' = renameAst mapping (#ast e)
      val deps' = astDeps ast'
      val revMap = List.map (fn (oldN, newN) => (newN, oldN)) mapping
      fun mapLookup (lookup : string -> V8Col.col_data) (origNm : string) : V8Col.col_data =
        case List.find (fn (oldN, _) => oldN = origNm) mapping of
          SOME (_, newN) => lookup newN
        | NONE => lookup origNm
      val _ = revMap
    in
      {ast = ast',
       deps = deps',
       ordHash = #ordHash e,
       box = #box e,
       unbox = #unbox e,
       compile = fn lookup => (#compile e) (mapLookup lookup)}
    end

  fun splitConjuncts (e : bool expr) : bool expr list =
    case #ast e of
      ABinOp (BAnd, _, _) =>
        List.map (fn a =>
          {ast = a,
           deps = astDeps a,
           ordHash = SOME OrdHash.bool,
           box = V8Col.BoxBool,
           unbox = fn V8Col.BoxBool b => b | _ => false,
           compile = fn lookup =>
             let val ev = compileAstBox a lookup
             in fn i => case ev i of SOME (V8Col.BoxBool b) => SOME b | _ => SOME false end})
          (splitConjunctsAst (#ast e))
    | _ => [e]

  fun combineConjuncts (es : bool expr list) : bool expr =
    case es of
      [] =>
        {ast = ALit (LBool true),
         deps = [],
         ordHash = SOME OrdHash.bool,
         box = V8Col.BoxBool,
         unbox = fn V8Col.BoxBool b => b | _ => true,
         compile = fn _ => fn _ => SOME true}
    | [e] => e
    | first :: rest =>
        List.foldl (fn (e, acc) =>
          {ast = ABinOp (BAnd, #ast acc, #ast e),
           deps = mergeDeps (#deps acc, #deps e),
           ordHash = SOME OrdHash.bool,
           box = V8Col.BoxBool,
           unbox = fn V8Col.BoxBool b => b | _ => false,
           compile = fn lookup =>
             let
               val e1 = (#compile acc) lookup
               val e2 = (#compile e) lookup
             in
               fn i =>
                 case (e1 i, e2 i) of
                   (SOME true, SOME true) => SOME true
                 | _ => SOME false
             end}) first rest

  (* ---- Typed Constructors ---- *)

  fun pickOrdHash (e1 : 'a expr, e2 : 'a expr) : 'a OrdHash.t =
    case #ordHash e1 of
      SOME oh => oh
    | NONE =>
        case #ordHash e2 of
          SOME oh => oh
        | NONE => raise Fail "V8Expr: comparison requires at least one col/typed-lit operand or cmpBy/eqBy"

  fun col (c : 'a V8Col.col) : 'a expr =
    let
      val nm = V8Col.name c
    in
      {ast = ACol (nm, SOME (V8Col.kind c)),
       deps = [nm],
       ordHash = SOME (V8Col.ordHash c),
       box = V8Col.boxExn c,
       unbox = V8Col.unboxExn c,
       compile = fn lookup =>
         let
           val cd = lookup nm
           val () =
             if V8Col.dataPrismId cd <> V8Col.prismId c then
               raise V8Col.TypeMismatch ("column '" ^ nm ^ "' witness mismatch (got "
                                         ^ V8Col.kindToString (V8Col.dataKind cd) ^ ")")
             else ()
         in
           if not (V8Col.hasNulls cd) then
             (fn i => SOME (V8Col.get c (cd, i)))
           else
             (fn i => V8Col.getOpt c (cd, i))
         end}
    end

  fun lit (x : 'a) : 'a expr =
    let
      exception LitExn of 'a
    in
      {ast = ALit (LCustom {show = "<lit>", value = LitExn x}),
       deps = [],
       ordHash = NONE,
       box = LitExn,
       unbox = fn LitExn v => v | _ => raise Fail "V8Expr.lit unbox mismatch",
       compile = fn _ => fn _ => SOME x}
    end

  fun litForCol (c : 'a V8Col.col, x : 'a) : 'a expr =
    let
      val oh = V8Col.ordHash c
      val bx = V8Col.boxExn c x
      val litAst =
        case bx of
          V8Col.BoxInt n => LInt n
        | V8Col.BoxInt64 n => LInt64 n
        | V8Col.BoxReal r => LReal r
        | V8Col.BoxBool b => LBool b
        | V8Col.BoxStr s => LStr s
        | V8Col.BoxDate d => LDate (CivilDate.toRataDie d)
        | _ => LCustom {show = #show oh x, value = bx}
    in
      {ast = ALit litAst,
       deps = [],
       ordHash = SOME oh,
       box = V8Col.boxExn c,
       unbox = V8Col.unboxExn c,
       compile = fn _ => fn _ => SOME x}
    end

  fun litTyped (oh : 'a OrdHash.t, x : 'a) : 'a expr =
    let
      exception LitExn of 'a
    in
      {ast = ALit (LCustom {show = #show oh x, value = LitExn x}),
       deps = [],
       ordHash = SOME oh,
       box = LitExn,
       unbox = fn LitExn v => v | _ => raise Fail "V8Expr.litTyped unbox mismatch",
       compile = fn _ => fn _ => SOME x}
    end

  fun litInt (n : int) : int expr =
    {ast = ALit (LInt n), deps = [], ordHash = SOME OrdHash.int,
     box = V8Col.BoxInt,
     unbox = fn V8Col.BoxInt v => v | _ => raise V8Col.TypeMismatch "expected int",
     compile = fn _ => fn _ => SOME n}

  fun litInt64 (n : Int64.int) : Int64.int expr =
    {ast = ALit (LInt64 n), deps = [], ordHash = SOME OrdHash.int64,
     box = V8Col.BoxInt64,
     unbox = fn V8Col.BoxInt64 v => v | _ => raise V8Col.TypeMismatch "expected int64",
     compile = fn _ => fn _ => SOME n}

  fun litReal (r : real) : real expr =
    {ast = ALit (LReal r), deps = [], ordHash = SOME OrdHash.realTotal,
     box = V8Col.BoxReal,
     unbox = fn V8Col.BoxReal v => v | _ => raise V8Col.TypeMismatch "expected real",
     compile = fn _ => fn _ => SOME r}

  fun litBool (b : bool) : bool expr =
    {ast = ALit (LBool b), deps = [], ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn _ => fn _ => SOME b}

  fun litStr (s : string) : string expr =
    {ast = ALit (LStr s), deps = [], ordHash = SOME OrdHash.string,
     box = V8Col.BoxStr,
     unbox = fn V8Col.BoxStr v => v | _ => raise V8Col.TypeMismatch "expected string",
     compile = fn _ => fn _ => SOME s}

  fun litDate (d : CivilDate.t) : CivilDate.t expr =
    {ast = ALit (LDate (CivilDate.toRataDie d)), deps = [], ordHash = SOME OrdHash.civilDate,
     box = V8Col.BoxDate,
     unbox = fn V8Col.BoxDate v => v | _ => raise V8Col.TypeMismatch "expected date",
     compile = fn _ => fn _ => SOME d}

  fun litNull () : 'a expr =
    let
      exception NullExn of 'a
    in
      {ast = ALit LNull, deps = [], ordHash = NONE,
       box = NullExn,
       unbox = fn NullExn v => v | _ => raise Fail "V8Expr.litNull unbox",
       compile = fn _ => fn _ => NONE}
    end

  (* ---- Lifting SML functions ---- *)

  fun mapWithNamed (nm : string) (oh : 'b OrdHash.t option) (f : 'a -> 'b) (e : 'a expr) : 'b expr =
    let
      exception MapBox of 'b
      val boxB = MapBox
      val unboxB = fn MapBox v => v | _ => raise Fail ("V8Expr.map unbox mismatch: " ^ nm)
      val unboxA = #unbox e
    in
      {ast = AUdf {
         name = nm,
         args = [#ast e],
         applyAt = fn [SOME ex] => SOME (boxB (f (unboxA ex))) | _ => NONE
       },
       deps = #deps e,
       ordHash = oh,
       box = boxB,
       unbox = unboxB,
       compile = fn lookup =>
         let val ev = (#compile e) lookup
         in fn i => case ev i of NONE => NONE | SOME x => SOME (f x) end}
    end

  fun mapWith (oh : 'b OrdHash.t) (f : 'a -> 'b) (e : 'a expr) : 'b expr =
    mapWithNamed "map" (SOME oh) f e

  fun map (f : 'a -> 'b) (e : 'a expr) : 'b expr =
    mapWithNamed "map" NONE f e

  fun map2With (oh : 'c OrdHash.t) (f : 'a * 'b -> 'c) (e1 : 'a expr, e2 : 'b expr) : 'c expr =
    let
      exception Map2Box of 'c
      val boxC = Map2Box
      val unboxC = fn Map2Box v => v | _ => raise Fail "V8Expr.map2 unbox mismatch"
      val unboxA = #unbox e1
      val unboxB = #unbox e2
    in
      {ast = AUdf {
         name = "map2",
         args = [#ast e1, #ast e2],
         applyAt = fn [SOME ex1, SOME ex2] => SOME (boxC (f (unboxA ex1, unboxB ex2))) | _ => NONE
       },
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME oh,
       box = boxC,
       unbox = unboxC,
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME x, SOME y) => SOME (f (x, y)) | _ => NONE end}
    end

  fun map2 (f : 'a * 'b -> 'c) (e1 : 'a expr, e2 : 'b expr) : 'c expr =
    let
      exception Map2Box of 'c
      val boxC = Map2Box
      val unboxC = fn Map2Box v => v | _ => raise Fail "V8Expr.map2 unbox mismatch"
      val unboxA = #unbox e1
      val unboxB = #unbox e2
    in
      {ast = AUdf {
         name = "map2",
         args = [#ast e1, #ast e2],
         applyAt = fn [SOME ex1, SOME ex2] => SOME (boxC (f (unboxA ex1, unboxB ex2))) | _ => NONE
       },
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = NONE,
       box = boxC,
       unbox = unboxC,
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME x, SOME y) => SOME (f (x, y)) | _ => NONE end}
    end

  fun mapOpt (f : 'a option -> 'b option) (e : 'a expr) : 'b expr =
    let
      exception MapOptBox of 'b
      val boxB = MapOptBox
      val unboxB = fn MapOptBox v => v | _ => raise Fail "V8Expr.mapOpt unbox mismatch"
      val unboxA = #unbox e
    in
      {ast = AUdf {
         name = "mapOpt",
         args = [#ast e],
         applyAt = fn [opt] => Option.map boxB (f (Option.map unboxA opt)) | _ => NONE
       },
       deps = #deps e,
       ordHash = NONE,
       box = boxB,
       unbox = unboxB,
       compile = fn lookup =>
         let val ev = (#compile e) lookup
         in fn i => f (ev i) end}
    end

  fun map2Opt (f : 'a option * 'b option -> 'c option) (e1 : 'a expr, e2 : 'b expr) : 'c expr =
    let
      exception Map2OptBox of 'c
      val boxC = Map2OptBox
      val unboxC = fn Map2OptBox v => v | _ => raise Fail "V8Expr.map2Opt unbox mismatch"
      val unboxA = #unbox e1
      val unboxB = #unbox e2
    in
      {ast = AUdf {
         name = "map2Opt",
         args = [#ast e1, #ast e2],
         applyAt = fn [o1, o2] =>
           Option.map boxC (f (Option.map unboxA o1, Option.map unboxB o2)) | _ => NONE
       },
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = NONE,
       box = boxC,
       unbox = unboxC,
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => f (ev1 i, ev2 i) end}
    end

  fun ensureBoxBoolAst (e : bool expr) : ast =
    case #ast e of
      AUdf {name, args, applyAt} =>
        let val u = #unbox e
        in
          AUdf {
            name = name,
            args = args,
            applyAt = fn xs => Option.map (fn ex => V8Col.BoxBool (u ex)) (applyAt xs)
          }
        end
    | ALit (LCustom {value, ...}) => ALit (LBool ((#unbox e) value))
    | a => a

  fun ensureBoxBool (e : bool expr) : bool expr =
    {ast = ensureBoxBoolAst e,
     deps = #deps e,
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = #compile e}

  fun isPreferredBoxAst (a : ast) : bool =
    case a of
      ALit LNull => false
    | ALit (LCustom _) => false
    | AUdf _ => false
    | _ => true

  fun reboxAst (targetBox : 'a -> exn, srcUnbox : exn -> 'a) (a : ast) : ast =
    case a of
      ALit (LCustom {show, value}) => ALit (LCustom {show = show, value = targetBox (srcUnbox value)})
    | AUdf {name, args, applyAt} =>
        AUdf {name = name, args = args,
              applyAt = fn xs => Option.map (fn ex => targetBox (srcUnbox ex)) (applyAt xs)}
    | AIfElse (c, t, f) =>
        AIfElse (c, reboxAst (targetBox, srcUnbox) t, reboxAst (targetBox, srcUnbox) f)
    | AFillNull (x, y) =>
        AFillNull (reboxAst (targetBox, srcUnbox) x, reboxAst (targetBox, srcUnbox) y)
    | ACoalesce xs => ACoalesce (List.map (reboxAst (targetBox, srcUnbox)) xs)
    | _ => a

  fun ifThenElse (cond : bool expr, thn : 'a expr, els : 'a expr) : 'a expr =
    let
      val (bx, ubx, tAst, eAst) =
        if isPreferredBoxAst (#ast thn) orelse not (isPreferredBoxAst (#ast els)) then
          (#box thn, #unbox thn, #ast thn, reboxAst (#box thn, #unbox els) (#ast els))
        else
          (#box els, #unbox els, reboxAst (#box els, #unbox thn) (#ast thn), #ast els)
    in
      {ast = AIfElse (ensureBoxBoolAst cond, tAst, eAst),
       deps = mergeDeps (#deps cond, mergeDeps (#deps thn, #deps els)),
       ordHash = (case #ordHash thn of SOME oh => SOME oh | NONE => #ordHash els),
       box = bx,
       unbox = ubx,
       compile = fn lookup =>
         let
           val ec = (#compile cond) lookup
           val et = (#compile thn) lookup
           val ee = (#compile els) lookup
         in
           fn i => case ec i of SOME true => et i | _ => ee i
         end}
    end

  (* ---- Reified SQL-Translatable Arithmetic, String, Date & Logic Ops ---- *)

  fun mkRealBin (bop : bin_op, f : real * real -> real) (a : real expr, b : real expr) : real expr =
    {ast = ABinOp (bop, #ast a, #ast b),
     deps = mergeDeps (#deps a, #deps b),
     ordHash = SOME OrdHash.realTotal,
     box = V8Col.BoxReal,
     unbox = fn V8Col.BoxReal v => v | _ => raise V8Col.TypeMismatch "expected real",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
           val eb = (#compile b) lookup
       in fn i => case (ea i, eb i) of (SOME x, SOME y) => SOME (f (x, y)) | _ => NONE end}

  fun mkRealUn (uop : un_op, f : real -> real) (a : real expr) : real expr =
    {ast = AUnOp (uop, #ast a),
     deps = #deps a,
     ordHash = SOME OrdHash.realTotal,
     box = V8Col.BoxReal,
     unbox = fn V8Col.BoxReal v => v | _ => raise V8Col.TypeMismatch "expected real",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => case ea i of SOME x => SOME (f x) | NONE => NONE end}

  fun mkIntBin (bop : bin_op, f : int * int -> int) (a : int expr, b : int expr) : int expr =
    {ast = ABinOp (bop, #ast a, #ast b),
     deps = mergeDeps (#deps a, #deps b),
     ordHash = SOME OrdHash.int,
     box = V8Col.BoxInt,
     unbox = fn V8Col.BoxInt v => v | _ => raise V8Col.TypeMismatch "expected int",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
           val eb = (#compile b) lookup
       in fn i => case (ea i, eb i) of (SOME x, SOME y) => SOME (f (x, y)) | _ => NONE end}

  fun mkIntUn (uop : un_op, f : int -> int) (a : int expr) : int expr =
    {ast = AUnOp (uop, #ast a),
     deps = #deps a,
     ordHash = SOME OrdHash.int,
     box = V8Col.BoxInt,
     unbox = fn V8Col.BoxInt v => v | _ => raise V8Col.TypeMismatch "expected int",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => case ea i of SOME x => SOME (f x) | NONE => NONE end}

  fun mkInt64Bin (bop : bin_op, f : Int64.int * Int64.int -> Int64.int)
                 (a : Int64.int expr, b : Int64.int expr) : Int64.int expr =
    {ast = ABinOp (bop, #ast a, #ast b),
     deps = mergeDeps (#deps a, #deps b),
     ordHash = SOME OrdHash.int64,
     box = V8Col.BoxInt64,
     unbox = fn V8Col.BoxInt64 v => v | _ => raise V8Col.TypeMismatch "expected int64",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
           val eb = (#compile b) lookup
       in fn i => case (ea i, eb i) of (SOME x, SOME y) => SOME (f (x, y)) | _ => NONE end}

  val add = mkRealBin (BAdd, Real.+)
  val sub = mkRealBin (BSub, Real.-)
  val mul = mkRealBin (BMul, Real.*)
  fun op div (a : real expr, b : real expr) : real expr = mkRealBin (BDiv, Real./) (a, b)
  val divReal = op div
  val neg = mkRealUn (UNeg, Real.~)
  val abs = mkRealUn (UAbs, Real.abs)

  val addInt = mkIntBin (BAdd, Int.+)
  val subInt = mkIntBin (BSub, Int.-)
  val mulInt = mkIntBin (BMul, Int.*)
  val divInt = mkIntBin (BDivInt, Int.div)
  val modInt = mkIntBin (BMod, Int.mod)
  val negInt = mkIntUn (UNeg, Int.~)
  val absInt = mkIntUn (UAbs, Int.abs)

  val addInt64 = mkInt64Bin (BAdd, Int64.+)
  val subInt64 = mkInt64Bin (BSub, Int64.-)
  val mulInt64 = mkInt64Bin (BMul, Int64.*)
  val divInt64 = mkInt64Bin (BDivInt, Int64.div)

  fun toReal (a : int expr) : real expr =
    {ast = AUnOp (UToReal, #ast a), deps = #deps a, ordHash = SOME OrdHash.realTotal,
     box = V8Col.BoxReal,
     unbox = fn V8Col.BoxReal v => v | _ => raise V8Col.TypeMismatch "expected real",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => Option.map Real.fromInt (ea i) end}

  fun int64ToReal (a : Int64.int expr) : real expr =
    {ast = AUnOp (UInt64ToReal, #ast a), deps = #deps a, ordHash = SOME OrdHash.realTotal,
     box = V8Col.BoxReal,
     unbox = fn V8Col.BoxReal v => v | _ => raise V8Col.TypeMismatch "expected real",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => Option.map (Real.fromLargeInt o Int64.toLarge) (ea i) end}

  fun realToInt (a : real expr) : int expr =
    {ast = AUnOp (URealToInt, #ast a), deps = #deps a, ordHash = SOME OrdHash.int,
     box = V8Col.BoxInt,
     unbox = fn V8Col.BoxInt v => v | _ => raise V8Col.TypeMismatch "expected int",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => Option.map Real.floor (ea i) end}

  fun strConcat (a : string expr, b : string expr) : string expr =
    {ast = ABinOp (BStrConcat, #ast a, #ast b),
     deps = mergeDeps (#deps a, #deps b),
     ordHash = SOME OrdHash.string,
     box = V8Col.BoxStr,
     unbox = fn V8Col.BoxStr v => v | _ => raise V8Col.TypeMismatch "expected string",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
           val eb = (#compile b) lookup
       in fn i => case (ea i, eb i) of (SOME x, SOME y) => SOME (x ^ y) | _ => NONE end}

  fun strLen (a : string expr) : int expr =
    {ast = AUnOp (UStrLen, #ast a), deps = #deps a, ordHash = SOME OrdHash.int,
     box = V8Col.BoxInt,
     unbox = fn V8Col.BoxInt v => v | _ => raise V8Col.TypeMismatch "expected int",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => Option.map String.size (ea i) end}

  fun strUpper (a : string expr) : string expr =
    {ast = AUnOp (UToUpper, #ast a), deps = #deps a, ordHash = SOME OrdHash.string,
     box = V8Col.BoxStr,
     unbox = fn V8Col.BoxStr v => v | _ => raise V8Col.TypeMismatch "expected string",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => Option.map (String.map Char.toUpper) (ea i) end}

  fun strLower (a : string expr) : string expr =
    {ast = AUnOp (UToLower, #ast a), deps = #deps a, ordHash = SOME OrdHash.string,
     box = V8Col.BoxStr,
     unbox = fn V8Col.BoxStr v => v | _ => raise V8Col.TypeMismatch "expected string",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => Option.map (String.map Char.toLower) (ea i) end}

  fun strContains (a : string expr, needle : string) : bool expr =
    {ast = ABinOp (BStrContains, #ast a, ALit (LStr needle)),
     deps = #deps a, ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ea = (#compile a) lookup
       in fn i => Option.map (fn s => String.isSubstring needle s) (ea i) end}

  (* ---- 2-valued & 3-valued Comparisons ---- *)

  fun cmpBy (cmp : 'a * 'a -> order) (e1 : 'a expr, e2 : 'a expr) : order expr =
    let
      exception OrdBox of order
    in
      {ast = AUdf {
         name = "cmpBy",
         args = [#ast e1, #ast e2],
         applyAt = fn [SOME a, SOME b] => SOME (OrdBox (cmp (#unbox e1 a, #unbox e2 b))) | _ => NONE
       },
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = NONE,
       box = OrdBox,
       unbox = fn OrdBox v => v | _ => raise Fail "cmpBy unbox",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (cmp (a, b)) | _ => NONE end}
    end

  fun eqBy (eqFn : 'a * 'a -> bool) (e1 : 'a expr, e2 : 'a expr) : bool expr =
    {ast = AUdf {
       name = "eqBy",
       args = [#ast e1, #ast e2],
       applyAt = fn [SOME a, SOME b] => SOME (V8Col.BoxBool (eqFn (#unbox e1 a, #unbox e2 b)))
                  | _ => SOME (V8Col.BoxBool false)
     },
     deps = mergeDeps (#deps e1, #deps e2),
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev1 = (#compile e1) lookup
           val ev2 = (#compile e2) lookup
       in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (eqFn (a, b)) | _ => SOME false end}

  fun eq (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {ast = ABinOp (BEq, #ast e1, #ast e2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (OrdHash.equal oh (a, b)) | _ => SOME false end}
    end

  fun ne (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {ast = ABinOp (BNeq, #ast e1, #ast e2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (not (OrdHash.equal oh (a, b))) | _ => SOME false end}
    end

  fun cmpPred (bop : bin_op, want : order -> bool) (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {ast = ABinOp (bop, #ast e1, #ast e2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (want (#compare oh (a, b))) | _ => SOME false end}
    end

  fun lt p = cmpPred (BLt, fn LESS => true | _ => false) p
  fun le p = cmpPred (BLe, fn LESS => true | EQUAL => true | _ => false) p
  fun gt p = cmpPred (BGt, fn GREATER => true | _ => false) p
  fun ge p = cmpPred (BGe, fn GREATER => true | EQUAL => true | _ => false) p

  fun eqMissing (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {ast = ABinOp (BEqMissing, #ast e1, #ast e2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (NONE, NONE) => SOME true | (SOME a, SOME b) => SOME (OrdHash.equal oh (a, b)) | _ => SOME false end}
    end

  fun andb (e1 : bool expr, e2 : bool expr) : bool expr =
    {ast = ABinOp (BAnd, ensureBoxBoolAst e1, ensureBoxBoolAst e2),
     deps = mergeDeps (#deps e1, #deps e2),
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev1 = (#compile e1) lookup
           val ev2 = (#compile e2) lookup
       in fn i => case (ev1 i, ev2 i) of (SOME true, SOME true) => SOME true | _ => SOME false end}

  fun orb (e1 : bool expr, e2 : bool expr) : bool expr =
    {ast = ABinOp (BOr, ensureBoxBoolAst e1, ensureBoxBoolAst e2),
     deps = mergeDeps (#deps e1, #deps e2),
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev1 = (#compile e1) lookup
           val ev2 = (#compile e2) lookup
       in fn i => case ev1 i of SOME true => SOME true | _ => (case ev2 i of SOME true => SOME true | _ => SOME false) end}

  fun notb (e : bool expr) : bool expr =
    {ast = AUnOp (UNot, ensureBoxBoolAst e),
     deps = #deps e,
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev = (#compile e) lookup
       in fn i => case ev i of SOME true => SOME false | _ => SOME true end}

  fun isNull (e : 'a expr) : bool expr =
    {ast = AUnOp (UIsNull, #ast e),
     deps = #deps e,
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev = (#compile e) lookup
       in fn i => SOME (not (Option.isSome (ev i))) end}

  fun isNotNull (e : 'a expr) : bool expr =
    {ast = AUnOp (UIsNotNull, #ast e),
     deps = #deps e,
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev = (#compile e) lookup
       in fn i => SOME (Option.isSome (ev i)) end}

  fun coalesce (e1 : 'a expr, e2 : 'a expr) : 'a expr =
    let
      val (bx, ubx, a1, a2) =
        if isPreferredBoxAst (#ast e1) orelse not (isPreferredBoxAst (#ast e2)) then
          (#box e1, #unbox e1, #ast e1, reboxAst (#box e1, #unbox e2) (#ast e2))
        else
          (#box e2, #unbox e2, reboxAst (#box e2, #unbox e1) (#ast e1), #ast e2)
    in
      {ast = AFillNull (a1, a2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = (case #ordHash e1 of SOME oh => SOME oh | NONE => #ordHash e2),
       box = bx,
       unbox = ubx,
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case ev1 i of SOME v => SOME v | NONE => ev2 i end}
    end

  fun coalesceList (es : 'a expr list) : 'a expr =
    case es of
      [] => litNull ()
    | [e] => e
    | first :: _ =>
        let
          val canon =
            case List.find (fn e => isPreferredBoxAst (#ast e)) es of
              SOME e => e
            | NONE => first
          val bx = #box canon
          val ubx = #unbox canon
          val asts = List.map (fn e => reboxAst (bx, #unbox e) (#ast e)) es
        in
          {ast = ACoalesce asts,
           deps = List.foldl (fn (e, acc) => mergeDeps (acc, #deps e)) [] es,
           ordHash = List.foldl (fn (e, acc) => case acc of SOME _ => acc | NONE => #ordHash e) NONE es,
           box = bx,
           unbox = ubx,
           compile = fn lookup =>
             let
               val evs = List.map (fn e => (#compile e) lookup) es
               fun go ([], _) = NONE
                 | go (ev :: rest, i) = case ev i of SOME v => SOME v | NONE => go (rest, i)
             in
               fn i => go (evs, i)
             end}
        end

  fun isIn (e : 'a expr, xs : 'a list) : bool expr =
    let
      val oh = case #ordHash e of SOME o0 => o0 | NONE => raise Fail "V8Expr.isIn requires typed operand"
      val lits = List.map (fn x => LCustom {show = #show oh x, value = (#box e) x}) xs
    in
      {ast = AIsIn (#ast e, lits),
       deps = #deps e,
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev = (#compile e) lookup
         in fn i => case ev i of NONE => SOME false | SOME v => SOME (List.exists (fn x => OrdHash.equal oh (v, x)) xs) end}
    end

  fun between (e : 'a expr, lo : 'a expr, hi : 'a expr) : bool expr =
    let
      val oh = case #ordHash e of SOME o0 => o0 | NONE => pickOrdHash (lo, hi)
    in
      {ast = ABetween (#ast e, #ast lo, #ast hi),
       deps = mergeDeps (#deps e, mergeDeps (#deps lo, #deps hi)),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev = (#compile e) lookup
             val elo = (#compile lo) lookup
             val ehi = (#compile hi) lookup
         in fn i =>
              case (ev i, elo i, ehi i) of
                (SOME v, SOME l, SOME h) =>
                  SOME (#compare oh (v, l) <> LESS andalso #compare oh (v, h) <> GREATER)
              | _ => SOME false
         end}
    end

  (* ---- 3-valued Kleene Logic ---- *)

  fun eq3 (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {ast = ABinOp (BEq3, #ast e1, #ast e2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (OrdHash.equal oh (a, b)) | _ => NONE end}
    end

  fun ne3 (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {ast = ABinOp (BNeq3, #ast e1, #ast e2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (not (OrdHash.equal oh (a, b))) | _ => NONE end}
    end

  fun cmp3Pred (bop : bin_op, want : order -> bool) (e1 : 'a expr, e2 : 'a expr) : bool expr =
    let val oh = pickOrdHash (e1, e2)
    in
      {ast = ABinOp (bop, #ast e1, #ast e2),
       deps = mergeDeps (#deps e1, #deps e2),
       ordHash = SOME OrdHash.bool,
       box = V8Col.BoxBool,
       unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
       compile = fn lookup =>
         let val ev1 = (#compile e1) lookup
             val ev2 = (#compile e2) lookup
         in fn i => case (ev1 i, ev2 i) of (SOME a, SOME b) => SOME (want (#compare oh (a, b))) | _ => NONE end}
    end

  fun lt3 p = cmp3Pred (BLt3, fn LESS => true | _ => false) p
  fun le3 p = cmp3Pred (BLe3, fn LESS => true | EQUAL => true | _ => false) p
  fun gt3 p = cmp3Pred (BGt3, fn GREATER => true | _ => false) p
  fun ge3 p = cmp3Pred (BGe3, fn GREATER => true | EQUAL => true | _ => false) p

  fun and3 (e1 : bool expr, e2 : bool expr) : bool expr =
    {ast = ABinOp (BAnd3, ensureBoxBoolAst e1, ensureBoxBoolAst e2),
     deps = mergeDeps (#deps e1, #deps e2),
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev1 = (#compile e1) lookup
           val ev2 = (#compile e2) lookup
       in fn i =>
            case (ev1 i, ev2 i) of
              (SOME false, _) => SOME false
            | (_, SOME false) => SOME false
            | (SOME true, SOME true) => SOME true
            | _ => NONE
       end}

  fun or3 (e1 : bool expr, e2 : bool expr) : bool expr =
    {ast = ABinOp (BOr3, ensureBoxBoolAst e1, ensureBoxBoolAst e2),
     deps = mergeDeps (#deps e1, #deps e2),
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev1 = (#compile e1) lookup
           val ev2 = (#compile e2) lookup
       in fn i =>
            case (ev1 i, ev2 i) of
              (SOME true, _) => SOME true
            | (_, SOME true) => SOME true
            | (SOME false, SOME false) => SOME false
            | _ => NONE
       end}

  fun not3 (e : bool expr) : bool expr =
    {ast = AUnOp (UNot3, ensureBoxBoolAst e),
     deps = #deps e,
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev = (#compile e) lookup
       in fn i => case ev i of SOME b => SOME (not b) | NONE => NONE end}

  fun isTrue (e : bool expr) : bool expr =
    {ast = ensureBoxBoolAst e,
     deps = #deps e,
     ordHash = SOME OrdHash.bool,
     box = V8Col.BoxBool,
     unbox = fn V8Col.BoxBool v => v | _ => raise V8Col.TypeMismatch "expected bool",
     compile = fn lookup =>
       let val ev = (#compile e) lookup
       in fn i => case ev i of SOME true => SOME true | _ => SOME false end}

  structure Ops =
  struct
    val +~ = add
    val -~ = sub
    val *~ = mul
    val /~ = op div
    val >~ = gt
    val <~ = lt
    val >=~ = ge
    val <=~ = le
    val =~ = eq
    val <>~ = ne
    val &&~ = andb
    val ||~ = orb
    val !~ = notb
  end

  (* ---- Aggregate Specifications (Reified + Typed) ---- *)

  structure Agg =
  struct
    datatype agg_op =
        AggCountAll
      | AggCountNonNull of ast
      | AggCountDistinct of ast
      | AggSum of ast * V8Col.col_kind
      | AggMean of ast
      | AggMin of ast
      | AggMax of ast
      | AggStd of ast
      | AggVar of ast
      | AggMedian of ast
      | AggQuantile of ast * real
      | AggFirst of ast
      | AggLast of ast
      | AggCollect of ast
      | AggThe of ast
      | AggCustom

    type spec = {
      outCol : V8Col.any_col,
      deps : string list,
      aggOp : agg_op,
      compute : (string -> V8Col.col_data) -> int vector list -> V8Col.col_data
    }

    fun outCol (sp : spec) : V8Col.any_col = #outCol sp
    fun deps (sp : spec) : string list = #deps sp
    fun aggOpOf (sp : spec) : agg_op = #aggOp sp
    fun outName (sp : spec) : string = V8Col.anyName (#outCol sp)

    fun mapAggAst (g : ast -> ast) (sp : spec) : spec =
      let
        val op' =
          case #aggOp sp of
            AggCountAll => AggCountAll
          | AggCountNonNull a => AggCountNonNull (g a)
          | AggCountDistinct a => AggCountDistinct (g a)
          | AggSum (a, k) => AggSum (g a, k)
          | AggMean a => AggMean (g a)
          | AggMin a => AggMin (g a)
          | AggMax a => AggMax (g a)
          | AggStd a => AggStd (g a)
          | AggVar a => AggVar (g a)
          | AggMedian a => AggMedian (g a)
          | AggQuantile (a, q) => AggQuantile (g a, q)
          | AggFirst a => AggFirst (g a)
          | AggLast a => AggLast (g a)
          | AggCollect a => AggCollect (g a)
          | AggThe a => AggThe (g a)
          | AggCustom => AggCustom
        val deps' =
          case op' of
            AggCountAll => []
          | AggCountNonNull a => astDeps a
          | AggCountDistinct a => astDeps a
          | AggSum (a, _) => astDeps a
          | AggMean a => astDeps a
          | AggMin a => astDeps a
          | AggMax a => astDeps a
          | AggStd a => astDeps a
          | AggVar a => astDeps a
          | AggMedian a => astDeps a
          | AggQuantile (a, _) => astDeps a
          | AggFirst a => astDeps a
          | AggLast a => astDeps a
          | AggCollect a => astDeps a
          | AggThe a => astDeps a
          | AggCustom => #deps sp
      in
        {outCol = #outCol sp, deps = deps', aggOp = op', compute = #compute sp}
      end

    fun isSqlTranslatableAgg (sp : spec) : bool =
      case #aggOp sp of
        AggCountAll => true
      | AggCountNonNull a => astIsSqlTranslatable a
      | AggCountDistinct a => astIsSqlTranslatable a
      | AggSum (a, _) => astIsSqlTranslatable a
      | AggMean a => astIsSqlTranslatable a
      | AggMin a => astIsSqlTranslatable a
      | AggMax a => astIsSqlTranslatable a
      | _ => false

    fun showAgg (sp : spec) : string =
      let val nm = outName sp
      in
        case #aggOp sp of
          AggCountAll => "count(*) AS " ^ nm
        | AggCountNonNull a => "count(" ^ showAst a ^ ") AS " ^ nm
        | AggCountDistinct a => "countDistinct(" ^ showAst a ^ ") AS " ^ nm
        | AggSum (a, _) => "sum(" ^ showAst a ^ ") AS " ^ nm
        | AggMean a => "mean(" ^ showAst a ^ ") AS " ^ nm
        | AggMin a => "min(" ^ showAst a ^ ") AS " ^ nm
        | AggMax a => "max(" ^ showAst a ^ ") AS " ^ nm
        | AggStd a => "std(" ^ showAst a ^ ") AS " ^ nm
        | AggVar a => "var(" ^ showAst a ^ ") AS " ^ nm
        | AggMedian a => "median(" ^ showAst a ^ ") AS " ^ nm
        | AggQuantile (a, q) => "quantile(" ^ showAst a ^ ", " ^ Real.toString q ^ ") AS " ^ nm
        | AggFirst a => "first(" ^ showAst a ^ ") AS " ^ nm
        | AggLast a => "last(" ^ showAst a ^ ") AS " ^ nm
        | AggCollect a => "collect(" ^ showAst a ^ ") AS " ^ nm
        | AggThe a => "the(" ^ showAst a ^ ") AS " ^ nm
        | AggCustom => "fold(...) AS " ^ nm
      end

    fun count (out : int V8Col.col) : spec =
      {outCol = V8Col.any out, deps = [], aggOp = AggCountAll,
       compute = fn _ => fn grps =>
         let val v = Vector.fromList (List.map Vector.length grps)
         in V8Col.ofIntVector (V8Col.name out) v end}

    fun countNonNull (out : int V8Col.col, src : V8Col.any_col) : spec =
      let val snm = V8Col.anyName src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggCountNonNull (ACol (snm, SOME (V8Col.anyKind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             fun cntGrp idxs =
               let
                 val m = Vector.length idxs
                 fun go (k, acc) =
                   if k >= m then acc
                   else go (k + 1, if V8Col.isNullAt (cd, Vector.sub (idxs, k)) then acc else acc + 1)
               in
                 go (0, 0)
               end
           in
             V8Col.ofIntVector (V8Col.name out) (Vector.fromList (List.map cntGrp grps))
           end}
      end

    fun countDistinct (out : int V8Col.col, src : V8Col.any_col) : spec =
      let val snm = V8Col.anyName src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggCountDistinct (ACol (snm, SOME (V8Col.anyKind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             fun cntGrp idxs =
               let
                 val m = Vector.length idxs
                 val cap = V8Col.nextPow2 (Int.max (16, m * 2))
                 val mask = Word.fromInt (cap - 1)
                 val buckets = Array.array (cap, [])
                 val cnt = ref 0
                 fun go k =
                   if k >= m then ()
                   else
                     let val r = Vector.sub (idxs, k)
                     in
                       if V8Col.isNullAt (cd, r) then go (k + 1)
                       else
                         let
                           val h = V8Col.hashAt (cd, r)
                           val b = Word.toInt (Word.andb (h, mask))
                           val cs = Array.sub (buckets, b)
                           val dup = List.exists (fn r0 => V8Col.compareAt (cd, r0, r) = EQUAL) cs
                         in
                           if not dup then (Array.update (buckets, b, r :: cs); cnt := !cnt + 1) else ();
                           go (k + 1)
                         end
                     end
               in
                 go 0;
                 !cnt
               end
           in
             V8Col.ofIntVector (V8Col.name out) (Vector.fromList (List.map cntGrp grps))
           end}
      end

    fun sum (out : real V8Col.col, src : real V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggSum (ACol (snm, SOME V8Col.KReal), V8Col.KReal),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val ng = List.length grps
             val grpArr = Array.fromList grps
             fun sumGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, hasAny, acc) =
                   if k >= m then if hasAny then SOME acc else NONE
                   else
                     let val r = Vector.sub (idxs, k)
                     in case V8Col.getOpt src (cd, r) of
                          NONE => go (k + 1, hasAny, acc)
                        | SOME x => go (k + 1, true, acc + x)
                     end
               in
                 go (0, false, 0.0)
               end
           in
             V8Col.tabulateOpt out ng sumGrp
           end}
      end

    fun sumInt (out : int V8Col.col, src : int V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggSum (ACol (snm, SOME V8Col.KInt), V8Col.KInt),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun sumGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, hasAny, acc) =
                   if k >= m then if hasAny then SOME acc else NONE
                   else
                     let val r = Vector.sub (idxs, k)
                     in case V8Col.getOpt src (cd, r) of
                          NONE => go (k + 1, hasAny, acc)
                        | SOME x => go (k + 1, true, acc + x)
                     end
               in
                 go (0, false, 0)
               end
           in
             V8Col.tabulateOpt out (List.length grps) sumGrp
           end}
      end

    fun sumInt64 (out : Int64.int V8Col.col, src : Int64.int V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggSum (ACol (snm, SOME V8Col.KInt64), V8Col.KInt64),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             val z = Int64.fromInt 0
             fun sumGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, hasAny, acc) =
                   if k >= m then if hasAny then SOME acc else NONE
                   else
                     let val r = Vector.sub (idxs, k)
                     in case V8Col.getOpt src (cd, r) of
                          NONE => go (k + 1, hasAny, acc)
                        | SOME x => go (k + 1, true, Int64.+ (acc, x))
                     end
               in
                 go (0, false, z)
               end
           in
             V8Col.tabulateOpt out (List.length grps) sumGrp
           end}
      end

    fun sumExpr (out : real V8Col.col) (e : real expr) : spec =
      {outCol = V8Col.any out, deps = #deps e,
       aggOp = AggSum (#ast e, V8Col.KReal),
       compute = fn lookup => fn grps =>
         let
           val ev = (#compile e) lookup
           val grpArr = Array.fromList grps
           fun sumGrp gi =
             let
               val idxs = Array.sub (grpArr, gi)
               val m = Vector.length idxs
               fun go (k, hasAny, acc) =
                 if k >= m then if hasAny then SOME acc else NONE
                 else case ev (Vector.sub (idxs, k)) of
                        NONE => go (k + 1, hasAny, acc)
                      | SOME x => go (k + 1, true, acc + x)
             in
               go (0, false, 0.0)
             end
         in
           V8Col.tabulateOpt out (List.length grps) sumGrp
         end}

    fun sumIntExpr (out : int V8Col.col) (e : int expr) : spec =
      {outCol = V8Col.any out, deps = #deps e,
       aggOp = AggSum (#ast e, V8Col.KInt),
       compute = fn lookup => fn grps =>
         let
           val ev = (#compile e) lookup
           val grpArr = Array.fromList grps
           fun sumGrp gi =
             let
               val idxs = Array.sub (grpArr, gi)
               val m = Vector.length idxs
               fun go (k, hasAny, acc) =
                 if k >= m then if hasAny then SOME acc else NONE
                 else case ev (Vector.sub (idxs, k)) of
                        NONE => go (k + 1, hasAny, acc)
                      | SOME x => go (k + 1, true, acc + x)
             in
               go (0, false, 0)
             end
         in
           V8Col.tabulateOpt out (List.length grps) sumGrp
         end}

    fun mean (out : real V8Col.col, src : real V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggMean (ACol (snm, SOME V8Col.KReal)),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun meanGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, cnt, acc) =
                   if k >= m then if cnt = 0 then NONE else SOME (acc / Real.fromInt cnt)
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => go (k + 1, cnt, acc)
                        | SOME x => go (k + 1, cnt + 1, acc + x)
               in
                 go (0, 0, 0.0)
               end
           in
             V8Col.tabulateOpt out (List.length grps) meanGrp
           end}
      end

    fun meanExpr (out : real V8Col.col) (e : real expr) : spec =
      {outCol = V8Col.any out, deps = #deps e,
       aggOp = AggMean (#ast e),
       compute = fn lookup => fn grps =>
         let
           val ev = (#compile e) lookup
           val grpArr = Array.fromList grps
           fun meanGrp gi =
             let
               val idxs = Array.sub (grpArr, gi)
               val m = Vector.length idxs
               fun go (k, cnt, acc) =
                 if k >= m then if cnt = 0 then NONE else SOME (acc / Real.fromInt cnt)
                 else case ev (Vector.sub (idxs, k)) of
                        NONE => go (k + 1, cnt, acc)
                      | SOME x => go (k + 1, cnt + 1, acc + x)
             in
               go (0, 0, 0.0)
             end
         in
           V8Col.tabulateOpt out (List.length grps) meanGrp
         end}

    fun min (out : 'a V8Col.col, src : 'a V8Col.col) : spec =
      let
        val snm = V8Col.name src
        val cmp = #compare (V8Col.ordHash src)
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggMin (ACol (snm, SOME (V8Col.kind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun minGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, bestOpt) =
                   if k >= m then bestOpt
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => go (k + 1, bestOpt)
                        | SOME x =>
                            case bestOpt of
                              NONE => go (k + 1, SOME x)
                            | SOME b => go (k + 1, if cmp (x, b) = LESS then SOME x else SOME b)
               in
                 go (0, NONE)
               end
           in
             V8Col.tabulateOpt out (List.length grps) minGrp
           end}
      end

    fun max (out : 'a V8Col.col, src : 'a V8Col.col) : spec =
      let
        val snm = V8Col.name src
        val cmp = #compare (V8Col.ordHash src)
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggMax (ACol (snm, SOME (V8Col.kind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun maxGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, bestOpt) =
                   if k >= m then bestOpt
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => go (k + 1, bestOpt)
                        | SOME x =>
                            case bestOpt of
                              NONE => go (k + 1, SOME x)
                            | SOME b => go (k + 1, if cmp (x, b) = GREATER then SOME x else SOME b)
               in
                 go (0, NONE)
               end
           in
             V8Col.tabulateOpt out (List.length grps) maxGrp
           end}
      end

    fun varianceImpl (isStd : bool) (out : real V8Col.col, src : real V8Col.col) : spec =
      let val snm = V8Col.name src
          val astNode = ACol (snm, SOME V8Col.KReal)
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = if isStd then AggStd astNode else AggVar astNode,
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun calc gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun welford (k, n, mean, m2) =
                   if k >= m then
                     if n < 2 then NONE
                     else
                       let val v = m2 / Real.fromInt (n - 1)
                       in SOME (if isStd then Math.sqrt v else v) end
                   else
                     case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                       NONE => welford (k + 1, n, mean, m2)
                     | SOME x =>
                         let
                           val n' = n + 1
                           val d1 = x - mean
                           val mean' = mean + d1 / Real.fromInt n'
                           val d2 = x - mean'
                         in
                           welford (k + 1, n', mean', m2 + d1 * d2)
                         end
               in
                 welford (0, 0, 0.0, 0.0)
               end
           in
             V8Col.tabulateOpt out (List.length grps) calc
           end}
      end

    fun var (out : real V8Col.col, src : real V8Col.col) : spec = varianceImpl false (out, src)
    fun std (out : real V8Col.col, src : real V8Col.col) : spec = varianceImpl true (out, src)

    fun quantile (out : real V8Col.col, src : real V8Col.col, p : real) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggQuantile (ACol (snm, SOME V8Col.KReal), p),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun qGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun collect (k, acc) =
                   if k >= m then acc
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => collect (k + 1, acc)
                        | SOME x => collect (k + 1, x :: acc)
                 val xs = collect (0, [])
               in
                 if List.null xs then NONE
                 else SOME (Stats.quantile Stats.R7 (Vector.fromList xs, p))
               end
           in
             V8Col.tabulateOpt out (List.length grps) qGrp
           end}
      end

    fun median (out : real V8Col.col, src : real V8Col.col) : spec =
      let val snm = V8Col.name src
          val q = quantile (out, src, 0.5)
      in
        {outCol = #outCol q, deps = #deps q,
         aggOp = AggMedian (ACol (snm, SOME V8Col.KReal)),
         compute = #compute q}
      end

    fun first (out : 'a V8Col.col, src : 'a V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggFirst (ACol (snm, SOME (V8Col.kind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun fstGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go k =
                   if k >= m then NONE
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => go (k + 1)
                        | SOME x => SOME x
               in
                 go 0
               end
           in
             V8Col.tabulateOpt out (List.length grps) fstGrp
           end}
      end

    fun last (out : 'a V8Col.col, src : 'a V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggLast (ACol (snm, SOME (V8Col.kind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun lstGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 fun go k =
                   if k < 0 then NONE
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => go (k - 1)
                        | SOME x => SOME x
               in
                 go (Vector.length idxs - 1)
               end
           in
             V8Col.tabulateOpt out (List.length grps) lstGrp
           end}
      end

    fun collect (out : 'a list V8Col.col, src : 'a V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggCollect (ACol (snm, SOME (V8Col.kind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun collGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, acc) =
                   if k >= m then List.rev acc
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => go (k + 1, acc)
                        | SOME x => go (k + 1, x :: acc)
               in
                 go (0, [])
               end
           in
             V8Col.tabulate out (List.length grps) collGrp
           end}
      end

    fun the (out : 'a V8Col.col, src : 'a V8Col.col) : spec =
      let
        val snm = V8Col.name src
        val eqFn = OrdHash.equal (V8Col.ordHash src)
      in
        {outCol = V8Col.any out, deps = [snm],
         aggOp = AggThe (ACol (snm, SOME (V8Col.kind src))),
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun theGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun findFirst k =
                   if k >= m then NONE
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => findFirst (k + 1)
                        | SOME v => SOME (k + 1, v)
               in
                 case findFirst 0 of
                   NONE => NONE
                 | SOME (startK, v0) =>
                     let
                       fun checkRest k =
                         if k >= m then SOME v0
                         else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                                NONE => checkRest (k + 1)
                              | SOME v =>
                                  if eqFn (v0, v) then checkRest (k + 1)
                                  else raise Fail ("Agg.the: non-unique values in group for '" ^ snm ^ "'")
                     in
                       checkRest startK
                     end
               end
           in
             V8Col.tabulateOpt out (List.length grps) theGrp
           end}
      end

    fun fold {out : 'b V8Col.col, src : 'a V8Col.col, init : 'b, step : 'a * 'b -> 'b} : spec =
      let val snm = V8Col.name src
      in
        {outCol = V8Col.any out, deps = [snm], aggOp = AggCustom,
         compute = fn lookup => fn grps =>
           let
             val cd = lookup snm
             val grpArr = Array.fromList grps
             fun foldGrp gi =
               let
                 val idxs = Array.sub (grpArr, gi)
                 val m = Vector.length idxs
                 fun go (k, acc) =
                   if k >= m then acc
                   else case V8Col.getOpt src (cd, Vector.sub (idxs, k)) of
                          NONE => go (k + 1, acc)
                        | SOME x => go (k + 1, step (x, acc))
               in
                 go (0, init)
               end
           in
             V8Col.tabulate out (List.length grps) foldGrp
           end}
      end

    fun foldExpr {out : 'b V8Col.col, expr = e : 'a expr, init : 'b, step : 'a * 'b -> 'b} : spec =
      {outCol = V8Col.any out, deps = #deps e, aggOp = AggCustom,
       compute = fn lookup => fn grps =>
         let
           val ev = (#compile e) lookup
           val grpArr = Array.fromList grps
           fun foldGrp gi =
             let
               val idxs = Array.sub (grpArr, gi)
               val m = Vector.length idxs
               fun go (k, acc) =
                 if k >= m then acc
                 else case ev (Vector.sub (idxs, k)) of
                        NONE => go (k + 1, acc)
                      | SOME x => go (k + 1, step (x, acc))
             in
               go (0, init)
             end
         in
           V8Col.tabulate out (List.length grps) foldGrp
         end}
  end
end
