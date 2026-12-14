(* Reified expression and aggregate AST for V9Plan lazy query optimization
   and SQLite SQL pushdown (with local SML UDF fallback for hybrid plans). *)
structure V9Expr =
struct
  datatype col_type =
      TInt
    | TInt64
    | TReal
    | TBool
    | TStr
    | TDate

  datatype scalar =
      SNull
    | SInt of int
    | SInt64 of Int64.int
    | SReal of real
    | SBool of bool
    | SStr of string
    | SDate of int

  datatype lit =
      LNull
    | LInt of int
    | LInt64 of Int64.int
    | LReal of real
    | LBool of bool
    | LStr of string
    | LDate of int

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
    | UCast of col_type

  datatype bin_op =
      BAdd
    | BSub
    | BMul
    | BDiv
    | BMod
    | BGt
    | BLt
    | BGe
    | BLe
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

  datatype expr =
      Col of string
    | Lit of lit
    | UnOp of un_op * expr
    | BinOp of bin_op * expr * expr
    | FillNull of expr * expr
    | Coalesce of expr list
    | IfElse of expr * expr * expr
    | IsIn of expr * lit list
    | Between of expr * expr * expr
    | Alias of expr * string
    | Udf of {
        name : string,
        retTy : col_type,
        fnVal : scalar list -> scalar,
        args : expr list
      }

  datatype agg_op =
      AggCountAll
    | AggCountNonNull of expr
    | AggCountNull of expr
    | AggSum of expr
    | AggMean of expr
    | AggMin of expr
    | AggMax of expr
    | AggStd of expr
    | AggVar of expr
    | AggNUnique of expr

  type agg_spec = {
    outName : string,
    aggOp : agg_op
  }

  structure E =
  struct
    type t = expr

    fun col (name : string) : expr = Col name
    fun int (n : int) : expr = Lit (LInt n)
    fun int64 (n : Int64.int) : expr = Lit (LInt64 n)
    fun real (r : real) : expr = Lit (LReal r)
    fun str (s : string) : expr = Lit (LStr s)
    fun bool (b : bool) : expr = Lit (LBool b)
    fun date (d : CivilDate.t) : expr = Lit (LDate (CivilDate.toRataDie d))
    fun dateRd (rd : int) : expr = Lit (LDate rd)
    val null : expr = Lit LNull

    fun add (a : expr, b : expr) : expr = BinOp (BAdd, a, b)
    fun sub (a : expr, b : expr) : expr = BinOp (BSub, a, b)
    fun mul (a : expr, b : expr) : expr = BinOp (BMul, a, b)
    fun divide (a : expr, b : expr) : expr = BinOp (BDiv, a, b)
    fun modulo (a : expr, b : expr) : expr = BinOp (BMod, a, b)
    fun neg (a : expr) : expr = UnOp (UNeg, a)
    fun abs (a : expr) : expr = UnOp (UAbs, a)

    fun gt (a : expr, b : expr) : expr = BinOp (BGt, a, b)
    fun lt (a : expr, b : expr) : expr = BinOp (BLt, a, b)
    fun ge (a : expr, b : expr) : expr = BinOp (BGe, a, b)
    fun le (a : expr, b : expr) : expr = BinOp (BLe, a, b)
    fun eq (a : expr, b : expr) : expr = BinOp (BEq, a, b)
    fun neq (a : expr, b : expr) : expr = BinOp (BNeq, a, b)
    fun eqMissing (a : expr, b : expr) : expr = BinOp (BEqMissing, a, b)

    fun eq3 (a : expr, b : expr) : expr = BinOp (BEq3, a, b)
    fun neq3 (a : expr, b : expr) : expr = BinOp (BNeq3, a, b)
    fun and3 (a : expr, b : expr) : expr = BinOp (BAnd3, a, b)
    fun or3 (a : expr, b : expr) : expr = BinOp (BOr3, a, b)
    fun not3 (a : expr) : expr = UnOp (UNot3, a)

    fun andE (a : expr, b : expr) : expr = BinOp (BAnd, a, b)
    fun orE (a : expr, b : expr) : expr = BinOp (BOr, a, b)
    fun notE (a : expr) : expr = UnOp (UNot, a)

    fun isNull (a : expr) : expr = UnOp (UIsNull, a)
    fun isNotNull (a : expr) : expr = UnOp (UIsNotNull, a)
    fun fillNull (a : expr, d : expr) : expr = FillNull (a, d)
    fun coalesce (es : expr list) : expr = Coalesce es
    fun ifElse (c : expr, t : expr, f : expr) : expr = IfElse (c, t, f)
    fun isIn (e : expr, vs : lit list) : expr = IsIn (e, vs)
    fun between (e : expr, lo : expr, hi : expr) : expr = Between (e, lo, hi)
    fun alias (e : expr, name : string) : expr = Alias (e, name)

    fun strConcat (a : expr, b : expr) : expr = BinOp (BStrConcat, a, b)
    fun strContains (a : expr, pat : expr) : expr = BinOp (BStrContains, a, pat)
    fun toLower (a : expr) : expr = UnOp (UToLower, a)
    fun toUpper (a : expr) : expr = UnOp (UToUpper, a)
    fun strLen (a : expr) : expr = UnOp (UStrLen, a)
    fun cast (ty : col_type) (a : expr) : expr = UnOp (UCast ty, a)

    fun udf {name : string, retTy : col_type, fnVal : scalar list -> scalar}
            (args : expr list) : expr =
      Udf {name = name, retTy = retTy, fnVal = fnVal, args = args}

    val +~ = add
    val -~ = sub
    val *~ = mul
    val /~ = divide
    val >~ = gt
    val <~ = lt
    val >=~ = ge
    val <=~ = le
    val =~ = eq
    val <>~ = neq
    val &&~ = andE
    val ||~ = orE
    val !~ = notE
  end

  structure A =
  struct
    type t = agg_spec

    fun count (outName : string) : agg_spec =
      {outName = outName, aggOp = AggCountAll}

    fun countNonNull (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggCountNonNull e}

    fun countNull (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggCountNull e}

    fun sum (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggSum e}

    fun mean (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggMean e}

    fun min (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggMin e}

    fun max (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggMax e}

    fun std (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggStd e}

    fun var (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggVar e}

    fun nUnique (outName : string, e : expr) : agg_spec =
      {outName = outName, aggOp = AggNUnique e}
  end

  structure Ops =
  struct
    val +~ = E.add
    val -~ = E.sub
    val *~ = E.mul
    val /~ = E.divide
    val >~ = E.gt
    val <~ = E.lt
    val >=~ = E.ge
    val <=~ = E.le
    val =~ = E.eq
    val <>~ = E.neq
    val &&~ = E.andE
    val ||~ = E.orE
    val !~ = E.notE
  end

  fun dedupStrings (xs : string list) : string list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (x :: rest, seen, acc) =
            if StringSet.member (seen, x) then go (rest, seen, acc)
            else go (rest, StringSet.add (seen, x), x :: acc)
    in
      go (xs, StringSet.empty, [])
    end

  fun referencedColsRaw (e : expr) : string list =
    case e of
      Col s => [s]
    | Lit _ => []
    | UnOp (_, a) => referencedColsRaw a
    | BinOp (_, a, b) => referencedColsRaw a @ referencedColsRaw b
    | FillNull (a, b) => referencedColsRaw a @ referencedColsRaw b
    | Coalesce es => List.concat (List.map referencedColsRaw es)
    | IfElse (c, t, f) => referencedColsRaw c @ referencedColsRaw t @ referencedColsRaw f
    | IsIn (a, _) => referencedColsRaw a
    | Between (a, lo, hi) => referencedColsRaw a @ referencedColsRaw lo @ referencedColsRaw hi
    | Alias (a, _) => referencedColsRaw a
    | Udf {args, ...} => List.concat (List.map referencedColsRaw args)

  fun referencedCols (e : expr) : string list =
    dedupStrings (referencedColsRaw e)

  fun aggInnerExpr (op0 : agg_op) : expr option =
    case op0 of
      AggCountAll => NONE
    | AggCountNonNull e => SOME e
    | AggCountNull e => SOME e
    | AggSum e => SOME e
    | AggMean e => SOME e
    | AggMin e => SOME e
    | AggMax e => SOME e
    | AggStd e => SOME e
    | AggVar e => SOME e
    | AggNUnique e => SOME e

  fun referencedColsAgg ({aggOp, ...} : agg_spec) : string list =
    case aggInnerExpr aggOp of
      NONE => []
    | SOME e => referencedCols e

  fun substExpr (f : string -> expr option) (e : expr) : expr =
    case e of
      Col s => (case f s of SOME e' => e' | NONE => e)
    | Lit _ => e
    | UnOp (u, a) => UnOp (u, substExpr f a)
    | BinOp (b, a, x) => BinOp (b, substExpr f a, substExpr f x)
    | FillNull (a, d) => FillNull (substExpr f a, substExpr f d)
    | Coalesce es => Coalesce (List.map (substExpr f) es)
    | IfElse (c, t, fl) => IfElse (substExpr f c, substExpr f t, substExpr f fl)
    | IsIn (a, ls) => IsIn (substExpr f a, ls)
    | Between (a, lo, hi) => Between (substExpr f a, substExpr f lo, substExpr f hi)
    | Alias (a, n) => Alias (substExpr f a, n)
    | Udf {name, retTy, fnVal, args} =>
        Udf {name = name, retTy = retTy, fnVal = fnVal, args = List.map (substExpr f) args}

  fun renameExpr (mapping : (string * string) list) (e : expr) : expr =
    substExpr (fn s =>
      case List.find (fn (oldN, _) => oldN = s) mapping of
        SOME (_, newN) => SOME (Col newN)
      | NONE => NONE) e

  fun mapAggExpr (g : expr -> expr) ({outName, aggOp} : agg_spec) : agg_spec =
    let
      val op' =
        case aggOp of
          AggCountAll => AggCountAll
        | AggCountNonNull e => AggCountNonNull (g e)
        | AggCountNull e => AggCountNull (g e)
        | AggSum e => AggSum (g e)
        | AggMean e => AggMean (g e)
        | AggMin e => AggMin (g e)
        | AggMax e => AggMax (g e)
        | AggStd e => AggStd (g e)
        | AggVar e => AggVar (g e)
        | AggNUnique e => AggNUnique (g e)
    in
      {outName = outName, aggOp = op'}
    end

  fun containsUdf (e : expr) : bool =
    case e of
      Col _ => false
    | Lit _ => false
    | UnOp (_, a) => containsUdf a
    | BinOp (_, a, b) => containsUdf a orelse containsUdf b
    | FillNull (a, b) => containsUdf a orelse containsUdf b
    | Coalesce es => List.exists containsUdf es
    | IfElse (c, t, f) => containsUdf c orelse containsUdf t orelse containsUdf f
    | IsIn (a, _) => containsUdf a
    | Between (a, lo, hi) => containsUdf a orelse containsUdf lo orelse containsUdf hi
    | Alias (a, _) => containsUdf a
    | Udf _ => true

  fun splitConjuncts (e : expr) : expr list =
    case e of
      BinOp (BAnd, a, b) => splitConjuncts a @ splitConjuncts b
    | BinOp (BAnd3, a, b) => splitConjuncts a @ splitConjuncts b
    | Alias (a, _) => splitConjuncts a
    | _ => [e]

  fun combineConjuncts (es : expr list) : expr =
    case es of
      [] => Lit (LBool true)
    | [e] => e
    | e :: rest => List.foldl (fn (x, acc) => BinOp (BAnd, acc, x)) e rest

  fun isSqlTranslatable (e : expr) : bool =
    case e of
      Col _ => true
    | Lit (LReal r) => Real.isFinite r
    | Lit _ => true
    | UnOp (_, a) => isSqlTranslatable a
    | BinOp (_, a, b) => isSqlTranslatable a andalso isSqlTranslatable b
    | FillNull (a, b) => isSqlTranslatable a andalso isSqlTranslatable b
    | Coalesce es => List.all isSqlTranslatable es
    | IfElse (c, t, f) => isSqlTranslatable c andalso isSqlTranslatable t andalso isSqlTranslatable f
    | IsIn (a, ls) =>
        isSqlTranslatable a andalso
        List.all (fn LReal r => Real.isFinite r | _ => true) ls
    | Between (a, lo, hi) =>
        isSqlTranslatable a andalso isSqlTranslatable lo andalso isSqlTranslatable hi
    | Alias (a, _) => isSqlTranslatable a
    | Udf _ => false

  fun isAggSqlTranslatable ({aggOp, ...} : agg_spec) : bool =
    case aggOp of
      AggCountAll => true
    | AggCountNonNull e => isSqlTranslatable e
    | AggCountNull e => isSqlTranslatable e
    | AggSum e => isSqlTranslatable e
    | AggMean e => isSqlTranslatable e
    | AggMin e => isSqlTranslatable e
    | AggMax e => isSqlTranslatable e
    | AggNUnique e => isSqlTranslatable e
    | _ => false

  fun inferOutName (e : expr) : string =
    case e of
      Col s => s
    | Alias (_, n) => n
    | _ => "expr"

  fun showLit (l : lit) : string =
    case l of
      LNull => "null"
    | LInt n => Int.toString n
    | LInt64 n => Int64.toString n
    | LReal r => Real.toString r
    | LBool b => Bool.toString b
    | LStr s => "\"" ^ String.toString s ^ "\""
    | LDate rd => "date#" ^ Int.toString rd

  fun showExpr (e : expr) : string =
    case e of
      Col s => s
    | Lit l => showLit l
    | Alias (a, n) => showExpr a ^ " AS " ^ n
    | UnOp (u, a) =>
        let
          val opS =
            case u of
              UNeg => "-"
            | UAbs => "abs"
            | UNot => "not"
            | UNot3 => "not3"
            | UIsNull => "isNull"
            | UIsNotNull => "isNotNull"
            | UToLower => "lower"
            | UToUpper => "upper"
            | UStrLen => "strlen"
            | UCast _ => "cast"
        in
          opS ^ "(" ^ showExpr a ^ ")"
        end
    | BinOp (b, a, x) =>
        let
          val opS =
            case b of
              BAdd => "+" | BSub => "-" | BMul => "*" | BDiv => "/" | BMod => "%"
            | BGt => ">" | BLt => "<" | BGe => ">=" | BLe => "<="
            | BEq => "==" | BNeq => "!=" | BEqMissing => "==?" | BEq3 => "=3" | BNeq3 => "!=3"
            | BAnd => "&&" | BOr => "||" | BAnd3 => "&3" | BOr3 => "|3"
            | BStrConcat => "++" | BStrContains => "contains"
        in
          "(" ^ showExpr a ^ " " ^ opS ^ " " ^ showExpr x ^ ")"
        end
    | FillNull (a, d) => "fillNull(" ^ showExpr a ^ ", " ^ showExpr d ^ ")"
    | Coalesce es => "coalesce(" ^ String.concatWith ", " (List.map showExpr es) ^ ")"
    | IfElse (c, t, f) => "if(" ^ showExpr c ^ ", " ^ showExpr t ^ ", " ^ showExpr f ^ ")"
    | IsIn (a, ls) => showExpr a ^ " IN [" ^ String.concatWith ", " (List.map showLit ls) ^ "]"
    | Between (a, lo, hi) => showExpr a ^ " BETWEEN " ^ showExpr lo ^ " AND " ^ showExpr hi
    | Udf {name, args, ...} => name ^ "(" ^ String.concatWith ", " (List.map showExpr args) ^ ")"

  fun showAgg ({outName, aggOp} : agg_spec) : string =
    let
      val rhs =
        case aggOp of
          AggCountAll => "count(*)"
        | AggCountNonNull e => "count(" ^ showExpr e ^ ")"
        | AggCountNull e => "countNull(" ^ showExpr e ^ ")"
        | AggSum e => "sum(" ^ showExpr e ^ ")"
        | AggMean e => "mean(" ^ showExpr e ^ ")"
        | AggMin e => "min(" ^ showExpr e ^ ")"
        | AggMax e => "max(" ^ showExpr e ^ ")"
        | AggStd e => "std(" ^ showExpr e ^ ")"
        | AggVar e => "var(" ^ showExpr e ^ ")"
        | AggNUnique e => "nUnique(" ^ showExpr e ^ ")"
    in
      rhs ^ " AS " ^ outName
    end
end
