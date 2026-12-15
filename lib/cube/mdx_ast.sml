(* Reified SSAS 2005+ / Mondrian 3/4 MDX abstract syntax tree and lossless
   canonical formatter / Pretty document layout.

   Implements: MDX_AST *)
structure MdxAst :> MDX_AST =
struct
  (* ---- Identifiers, Axes & Operators ---- *)

  datatype mun_segment =
      SegName of string
    | SegKey of string list

  datatype axis_id =
      AxisColumns
    | AxisRows
    | AxisPages
    | AxisChapters
    | AxisSections
    | AxisNum of int

  datatype un_op =
      UnNeg
    | UnPos
    | UnNot

  datatype bin_op =
      BinAdd | BinSub | BinMul | BinDiv | BinPow
    | BinConcat
    | BinEq | BinNe | BinLt | BinLe | BinGt | BinGe | BinIs
    | BinAnd | BinOr | BinXor
    | BinCrossJoin
    | BinRange

  datatype alloc_mode =
      UseEqualAllocation
    | UseEqualIncrement
    | UseWeightedAllocation
    | UseWeightedIncrement

  (* ---- Expressions, Clauses & Statements ---- *)

  datatype expr =
      LitVal of CubeVal.cell_val
    | MunRef of mun_segment list
    | TupleExpr of expr list
    | SetExpr of expr list
    | UnOp of un_op * expr
    | BinOp of bin_op * expr * expr
    | DotProp of expr * string
    | MethodCall of expr * string * expr list
    | FuncCall of string * expr list
    | IIfExpr of expr * expr * expr
    | CaseSimple of expr * (expr * expr) list * expr option
    | CaseSearched of (expr * expr) list * expr option
    | ThisRef

  datatype with_item =
      WithMember of {
        mun : mun_segment list,
        expr : expr,
        solveOrder : int option,
        formatString : string option,
        nonEmptyBehavior : string list,
        props : (string * expr) list
      }
    | WithSet of {
        name : mun_segment list,
        expr : expr
      }
    | WithCellCalc of {
        name : string,
        subcube : expr list,
        expr : expr,
        solveOrder : int option,
        calcPassNumber : int option,
        calcPassDepth : int option,
        condition : expr option,
        formatString : string option
      }

  type axis_spec = {
    axis : axis_id,
    nonEmpty : bool,
    expr : expr,
    having : expr option,
    dimProps : mun_segment list list
  }

  datatype cube_source =
      FromCube of string
    | FromSubselect of select_query

  and select_query = SelectQuery of {
    withItems : with_item list,
    axes : axis_spec list,
    from : cube_source,
    whereSlicer : expr option,
    cellProps : string list
  }

  type writeback_assign = {
    tuple : expr,
    value : expr,
    alloc : alloc_mode,
    weightExpr : expr option
  }

  datatype statement =
      SelectStmt of select_query
    | DrillthroughStmt of {
        maxRows : int option,
        firstRowset : int option,
        query : select_query,
        returnCols : mun_segment list list
      }
    | UpdateCubeStmt of {
        cubeName : string,
        assignments : writeback_assign list
      }

  datatype script_stmt =
      CalculateStmt
    | ScopeStmt of {subcube : expr list, body : script_stmt list}
    | AssignStmt of {target : expr option, expr : expr}
    | FreezeStmt of expr list
    | CreateMemberStmt of {
        mun : mun_segment list,
        expr : expr,
        solveOrder : int option,
        formatString : string option
      }
    | CreateSetStmt of {
        name : mun_segment list,
        expr : expr
      }

  (* ---- Axis Ordinal Helpers ---- *)

  fun axisOrdinal (a : axis_id) : int =
    case a of
      AxisColumns => 0
    | AxisRows => 1
    | AxisPages => 2
    | AxisChapters => 3
    | AxisSections => 4
    | AxisNum n => n

  fun axisFromOrdinal (n : int) : axis_id =
    case n of
      0 => AxisColumns
    | 1 => AxisRows
    | 2 => AxisPages
    | 3 => AxisChapters
    | 4 => AxisSections
    | _ => AxisNum n

  fun axisToString (a : axis_id) : string =
    case a of
      AxisColumns => "COLUMNS"
    | AxisRows => "ROWS"
    | AxisPages => "PAGES"
    | AxisChapters => "CHAPTERS"
    | AxisSections => "SECTIONS"
    | AxisNum n => "AXIS(" ^ Int.toString n ^ ")"

  (* ---- Canonical Escaping & Formatting Helpers ---- *)

  fun tildeToMinus (s : string) : string =
    let
      val n = String.size s
      fun hasTilde i =
        if i >= n then false
        else if String.sub (s, i) = #"~" then true
        else hasTilde (i + 1)
    in
      if not (hasTilde 0) then s
      else String.translate (fn #"~" => "-" | c => String.str c) s
    end

  fun intToMdx (n : int) : string =
    tildeToMinus (Int.toString n)

  fun escapeBracket (s : string) : string =
    let
      val n = String.size s
      fun hasRBracket i =
        if i >= n then false
        else if String.sub (s, i) = #"]" then true
        else hasRBracket (i + 1)
    in
      if not (hasRBracket 0) then s
      else String.translate (fn #"]" => "]]" | c => String.str c) s
    end

  fun bracket (s : string) : string =
    "[" ^ escapeBracket s ^ "]"

  fun quoteSingle (s : string) : string =
    let
      val n = String.size s
      fun hasQuote i =
        if i >= n then false
        else if String.sub (s, i) = #"'" then true
        else hasQuote (i + 1)
      val body =
        if not (hasQuote 0) then s
        else String.translate (fn #"'" => "''" | c => String.str c) s
    in
      "'" ^ body ^ "'"
    end

  fun isIdentStart (c : char) : bool =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z") orelse c = #"_"

  fun isIdentCont (c : char) : bool =
    isIdentStart c orelse (c >= #"0" andalso c <= #"9") orelse c = #"$"

  fun isPlainIdent (s : string) : bool =
    let val n = String.size s
    in
      n > 0 andalso isIdentStart (String.sub (s, 0)) andalso
      let
        fun loop i =
          if i >= n then true
          else if isIdentCont (String.sub (s, i)) then loop (i + 1)
          else false
      in
        loop 1
      end
    end

  fun segToString (seg : mun_segment) : string =
    case seg of
      SegName s => bracket s
    | SegKey [] => "&[]"
    | SegKey ks => String.concat (List.map (fn k => "&" ^ bracket k) ks)

  fun munToString (segs : mun_segment list) : string =
    String.concatWith "." (List.map segToString segs)

  (* ---- Expression Formatting with Exact Precedence ---- *)

  fun formatLit (v : CubeVal.cell_val) : string * int =
    case v of
      CubeVal.Empty => ("NULL", 11)
    | CubeVal.VBool true => ("TRUE", 11)
    | CubeVal.VBool false => ("FALSE", 11)
    | CubeVal.VInt64 i =>
        let val s = tildeToMinus (Int64.toString i)
        in (s, if i < (0 : Int64.int) then 8 else 11)
        end
    | CubeVal.VRational q =>
        if Rational.isInt q then
          let
            val n = Rational.num q
            val s = tildeToMinus (IntInf.toString n)
          in
            (s, if Rational.sign q < 0 then 8 else 11)
          end
        else
          let
            val ns = tildeToMinus (IntInf.toString (Rational.num q))
            val ds = IntInf.toString (Rational.den q)
          in
            (ns ^ "/" ^ ds, 6)
          end
    | CubeVal.VReal r =>
        if Real.isNan r then ("NaN", 11)
        else if not (Real.isFinite r) then
          if Real.signBit r then ("-inf", 8) else ("inf", 11)
        else if Real.== (r, 0.0) then ("0.0", 11)
        else
          let val s = tildeToMinus (Real.toString r)
          in (s, if Real.signBit r then 8 else 11)
          end
    | CubeVal.VString s => (quoteSingle s, 11)
    | CubeVal.VDate d => (quoteSingle (CalendarFormat.toIsoDate d), 11)
    | CubeVal.VError e => (CubeVal.errorTag e, 11)

  fun isNegLitOrSignUnary (e : expr) : bool =
    case e of
      UnOp (UnNeg, _) => true
    | UnOp (UnPos, _) => true
    | LitVal (CubeVal.VInt64 i) => i < (0 : Int64.int)
    | LitVal (CubeVal.VRational q) => Rational.isInt q andalso Rational.sign q < 0
    | LitVal (CubeVal.VReal r) => Real.isFinite r andalso Real.signBit r andalso not (Real.== (r, 0.0))
    | _ => false

  fun binPrecAndSym (op_ : bin_op) : int * string =
    case op_ of
      BinOr => (1, " OR ")
    | BinXor => (1, " XOR ")
    | BinAnd => (2, " AND ")
    | BinEq => (4, " = ")
    | BinNe => (4, " <> ")
    | BinLt => (4, " < ")
    | BinLe => (4, " <= ")
    | BinGt => (4, " > ")
    | BinGe => (4, " >= ")
    | BinIs => (4, " IS ")
    | BinAdd => (5, " + ")
    | BinSub => (5, " - ")
    | BinConcat => (5, " || ")
    | BinMul => (6, " * ")
    | BinDiv => (6, " / ")
    | BinPow => (7, " ^ ")
    | BinRange => (9, " : ")
    | BinCrossJoin => (11, "")

  fun exprPrec (e : expr) : int =
    case e of
      LitVal v => #2 (formatLit v)
    | MunRef _ => 11
    | TupleExpr _ => 11
    | SetExpr _ => 11
    | ThisRef => 11
    | FuncCall _ => 11
    | IIfExpr _ => 11
    | CaseSimple _ => 11
    | CaseSearched _ => 11
    | DotProp _ => 10
    | MethodCall _ => 10
    | UnOp (UnNeg, _) => 8
    | UnOp (UnPos, _) => 8
    | UnOp (UnNot, _) => 3
    | BinOp (BinCrossJoin, _, _) => 11
    | BinOp (bop, _, _) => #1 (binPrecAndSym bop)

  fun pushExpr (buf : CharBuf.t, e : expr) : unit =
    let
      fun wrapIf (cond : bool, sub : expr) : unit =
        if cond then
          (CharBuf.pushChar (buf, #"("); pushExpr (buf, sub); CharBuf.pushChar (buf, #")"))
        else
          pushExpr (buf, sub)

      fun pushCommaList (es : expr list) : unit =
        case es of
          [] => ()
        | [x] => pushExpr (buf, x)
        | x :: rest =>
            (pushExpr (buf, x);
             List.app (fn y => (CharBuf.pushString (buf, ", "); pushExpr (buf, y))) rest)
    in
      case e of
        LitVal v => CharBuf.pushString (buf, #1 (formatLit v))
      | MunRef segs => CharBuf.pushString (buf, munToString segs)
      | TupleExpr es =>
          (CharBuf.pushChar (buf, #"(");
           pushCommaList es;
           CharBuf.pushChar (buf, #")"))
      | SetExpr es =>
          (CharBuf.pushChar (buf, #"{");
           pushCommaList es;
           CharBuf.pushChar (buf, #"}"))
      | ThisRef => CharBuf.pushString (buf, "THIS")
      | UnOp (UnNeg, sub) =>
          let
            val p = exprPrec sub
            val needParen = p < 8 orelse isNegLitOrSignUnary sub
          in
            CharBuf.pushChar (buf, #"-");
            wrapIf (needParen, sub)
          end
      | UnOp (UnPos, sub) =>
          let
            val p = exprPrec sub
            val needParen = p < 8 orelse isNegLitOrSignUnary sub
          in
            CharBuf.pushChar (buf, #"+");
            wrapIf (needParen, sub)
          end
      | UnOp (UnNot, sub) =>
          let val needParen = exprPrec sub < 3
          in
            CharBuf.pushString (buf, "NOT ");
            wrapIf (needParen, sub)
          end
      | BinOp (BinCrossJoin, a, b) =>
          (CharBuf.pushString (buf, "CrossJoin(");
           pushExpr (buf, a);
           CharBuf.pushString (buf, ", ");
           pushExpr (buf, b);
           CharBuf.pushChar (buf, #")"))
      | BinOp (BinPow, a, b) =>
          (wrapIf (exprPrec a <= 7, a);
           CharBuf.pushString (buf, " ^ ");
           wrapIf (exprPrec b < 7, b))
      | BinOp (bop, a, b) =>
          let val (p, sym) = binPrecAndSym bop
          in
            wrapIf (exprPrec a < p, a);
            CharBuf.pushString (buf, sym);
            wrapIf (exprPrec b <= p, b)
          end
      | DotProp (base, prop) =>
          (wrapIf (exprPrec base < 10, base);
           CharBuf.pushChar (buf, #".");
           CharBuf.pushString (buf, if isPlainIdent prop then prop else bracket prop))
      | MethodCall (base, meth, args) =>
          (wrapIf (exprPrec base < 10, base);
           CharBuf.pushChar (buf, #".");
           CharBuf.pushString (buf, if isPlainIdent meth then meth else bracket meth);
           CharBuf.pushChar (buf, #"(");
           pushCommaList args;
           CharBuf.pushChar (buf, #")"))
      | FuncCall (name, args) =>
          (CharBuf.pushString (buf, name);
           CharBuf.pushChar (buf, #"(");
           pushCommaList args;
           CharBuf.pushChar (buf, #")"))
      | IIfExpr (c, t, f) =>
          (CharBuf.pushString (buf, "IIf(");
           pushExpr (buf, c);
           CharBuf.pushString (buf, ", ");
           pushExpr (buf, t);
           CharBuf.pushString (buf, ", ");
           pushExpr (buf, f);
           CharBuf.pushChar (buf, #")"))
      | CaseSimple (scrut, branches, elseOpt) =>
          (CharBuf.pushString (buf, "CASE ");
           pushExpr (buf, scrut);
           List.app (fn (k, v) =>
             (CharBuf.pushString (buf, " WHEN ");
              pushExpr (buf, k);
              CharBuf.pushString (buf, " THEN ");
              pushExpr (buf, v))) branches;
           (case elseOpt of
              SOME d => (CharBuf.pushString (buf, " ELSE "); pushExpr (buf, d))
            | NONE => ());
           CharBuf.pushString (buf, " END"))
      | CaseSearched (branches, elseOpt) =>
          (CharBuf.pushString (buf, "CASE");
           List.app (fn (p, v) =>
             (CharBuf.pushString (buf, " WHEN ");
              pushExpr (buf, p);
              CharBuf.pushString (buf, " THEN ");
              pushExpr (buf, v))) branches;
           (case elseOpt of
              SOME d => (CharBuf.pushString (buf, " ELSE "); pushExpr (buf, d))
            | NONE => ());
           CharBuf.pushString (buf, " END"))
    end

  fun exprToString (e : expr) : string =
    let val buf = CharBuf.new 64
    in pushExpr (buf, e); CharBuf.contents buf
    end

  (* ---- Clauses, Queries, Statements & Scripts ---- *)

  fun upperAscii (s : string) : string = String.map Char.toUpper s

  fun isReservedMemberProp (k : string) : bool =
    let val u = upperAscii k
    in u = "SOLVE_ORDER" orelse u = "FORMAT_STRING" orelse u = "NON_EMPTY_BEHAVIOR"
    end

  fun pushWithItem (buf : CharBuf.t, w : with_item) : unit =
    case w of
      WithMember {mun, expr, solveOrder, formatString, nonEmptyBehavior, props} =>
        (CharBuf.pushString (buf, "MEMBER ");
         CharBuf.pushString (buf, munToString mun);
         CharBuf.pushString (buf, " AS ");
         pushExpr (buf, expr);
         (case solveOrder of
            SOME n => (CharBuf.pushString (buf, ", SOLVE_ORDER = "); CharBuf.pushString (buf, intToMdx n))
          | NONE => ());
         (case formatString of
            SOME fs => (CharBuf.pushString (buf, ", FORMAT_STRING = "); CharBuf.pushString (buf, quoteSingle fs))
          | NONE => ());
         (case nonEmptyBehavior of
            [] => ()
          | bs =>
              (CharBuf.pushString (buf, ", NON_EMPTY_BEHAVIOR = {");
               CharBuf.pushString (buf, String.concatWith ", " (List.map quoteSingle bs));
               CharBuf.pushChar (buf, #"}")));
         List.app (fn (k, v) =>
           (CharBuf.pushString (buf, ", ");
            CharBuf.pushString (buf,
              if isPlainIdent k andalso not (isReservedMemberProp k) then k else bracket k);
            CharBuf.pushString (buf, " = ");
            pushExpr (buf, v))) props)
    | WithSet {name, expr} =>
        (CharBuf.pushString (buf, "SET ");
         CharBuf.pushString (buf, munToString name);
         CharBuf.pushString (buf, " AS ");
         pushExpr (buf, expr))
    | WithCellCalc {name, subcube, expr, solveOrder, calcPassNumber, calcPassDepth, condition, formatString} =>
        (CharBuf.pushString (buf, "CELL CALCULATION ");
         CharBuf.pushString (buf, bracket name);
         CharBuf.pushString (buf, " FOR (");
         (case subcube of
            [] => ()
          | x :: rest =>
              (pushExpr (buf, x);
               List.app (fn y => (CharBuf.pushString (buf, ", "); pushExpr (buf, y))) rest));
         CharBuf.pushString (buf, ") AS ");
         pushExpr (buf, expr);
         (case solveOrder of
            SOME n => (CharBuf.pushString (buf, ", SOLVE_ORDER = "); CharBuf.pushString (buf, intToMdx n))
          | NONE => ());
         (case calcPassNumber of
            SOME n => (CharBuf.pushString (buf, ", CALCULATION_PASS_NUMBER = "); CharBuf.pushString (buf, intToMdx n))
          | NONE => ());
         (case calcPassDepth of
            SOME n => (CharBuf.pushString (buf, ", CALCULATION_PASS_DEPTH = "); CharBuf.pushString (buf, intToMdx n))
          | NONE => ());
         (case condition of
            SOME c => (CharBuf.pushString (buf, ", CONDITION = "); pushExpr (buf, c))
          | NONE => ());
         (case formatString of
            SOME fs => (CharBuf.pushString (buf, ", FORMAT_STRING = "); CharBuf.pushString (buf, quoteSingle fs))
          | NONE => ()))

  fun pushAxis (buf : CharBuf.t, {axis, nonEmpty, expr, having, dimProps} : axis_spec) : unit =
    (if nonEmpty then CharBuf.pushString (buf, "NON EMPTY ") else ();
     pushExpr (buf, expr);
     (case having of
        SOME h => (CharBuf.pushString (buf, " HAVING "); pushExpr (buf, h))
      | NONE => ());
     (case dimProps of
        [] => ()
      | ps =>
          (CharBuf.pushString (buf, " DIMENSION PROPERTIES ");
           CharBuf.pushString (buf, String.concatWith ", " (List.map munToString ps))));
     CharBuf.pushString (buf, " ON ");
     CharBuf.pushString (buf, axisToString axis))

  fun pushSelectQuery (buf : CharBuf.t, SelectQuery {withItems, axes, from, whereSlicer, cellProps}) : unit =
    (case withItems of
       [] => ()
     | ws =>
         (CharBuf.pushString (buf, "WITH ");
          case ws of
            [] => ()
          | w :: rest =>
              (pushWithItem (buf, w);
               List.app (fn w' => (CharBuf.pushChar (buf, #" "); pushWithItem (buf, w'))) rest);
          CharBuf.pushChar (buf, #" "));
     CharBuf.pushString (buf, "SELECT");
     (case axes of
        [] => ()
      | a :: rest =>
          (CharBuf.pushChar (buf, #" ");
           pushAxis (buf, a);
           List.app (fn a' => (CharBuf.pushString (buf, ", "); pushAxis (buf, a'))) rest));
     CharBuf.pushString (buf, " FROM ");
     (case from of
        FromCube c => CharBuf.pushString (buf, bracket c)
      | FromSubselect sub =>
          (CharBuf.pushChar (buf, #"(");
           pushSelectQuery (buf, sub);
           CharBuf.pushChar (buf, #")")));
     (case whereSlicer of
        SOME w => (CharBuf.pushString (buf, " WHERE "); pushExpr (buf, w))
      | NONE => ());
     (case cellProps of
        [] => ()
      | ps =>
          (CharBuf.pushString (buf, " CELL PROPERTIES ");
           CharBuf.pushString (buf,
             String.concatWith ", " (List.map (fn p => if isPlainIdent p then p else bracket p) ps)))))

  fun queryToString (q : select_query) : string =
    let val buf = CharBuf.new 128
    in pushSelectQuery (buf, q); CharBuf.contents buf
    end

  fun allocToString (a : alloc_mode) : string =
    case a of
      UseEqualAllocation => "USE_EQUAL_ALLOCATION"
    | UseEqualIncrement => "USE_EQUAL_INCREMENT"
    | UseWeightedAllocation => "USE_WEIGHTED_ALLOCATION"
    | UseWeightedIncrement => "USE_WEIGHTED_INCREMENT"

  fun pushAssign (buf : CharBuf.t, {tuple, value, alloc, weightExpr} : writeback_assign) : unit =
    (pushExpr (buf, tuple);
     CharBuf.pushString (buf, " = ");
     pushExpr (buf, value);
     CharBuf.pushChar (buf, #" ");
     CharBuf.pushString (buf, allocToString alloc);
     case weightExpr of
       SOME w => (CharBuf.pushString (buf, " BY "); pushExpr (buf, w))
     | NONE => ())

  fun pushStatement (buf : CharBuf.t, stmt : statement) : unit =
    case stmt of
      SelectStmt q => pushSelectQuery (buf, q)
    | DrillthroughStmt {maxRows, firstRowset, query, returnCols} =>
        (CharBuf.pushString (buf, "DRILLTHROUGH");
         (case maxRows of
            SOME n => (CharBuf.pushString (buf, " MAXROWS "); CharBuf.pushString (buf, intToMdx n))
          | NONE => ());
         (case firstRowset of
            SOME n => (CharBuf.pushString (buf, " FIRSTROWSET "); CharBuf.pushString (buf, intToMdx n))
          | NONE => ());
         CharBuf.pushChar (buf, #" ");
         pushSelectQuery (buf, query);
         case returnCols of
           [] => ()
         | cols =>
             (CharBuf.pushString (buf, " RETURN ");
              CharBuf.pushString (buf, String.concatWith ", " (List.map munToString cols))))
    | UpdateCubeStmt {cubeName, assignments} =>
        (CharBuf.pushString (buf, "UPDATE CUBE ");
         CharBuf.pushString (buf, bracket cubeName);
         CharBuf.pushString (buf, " SET ");
         case assignments of
           [] => ()
         | a :: rest =>
             (pushAssign (buf, a);
              List.app (fn a' => (CharBuf.pushString (buf, ", "); pushAssign (buf, a'))) rest))

  fun stmtToString (s : statement) : string =
    let val buf = CharBuf.new 128
    in pushStatement (buf, s); CharBuf.contents buf
    end

  fun pushScriptStmts (buf : CharBuf.t, stmts : script_stmt list) : unit =
    let
      fun pushOne st =
        case st of
          CalculateStmt => CharBuf.pushString (buf, "CALCULATE;")
        | ScopeStmt {subcube, body} =>
            (CharBuf.pushString (buf, "SCOPE(");
             (case subcube of
                [] => ()
              | x :: rest =>
                  (pushExpr (buf, x);
                   List.app (fn y => (CharBuf.pushString (buf, ", "); pushExpr (buf, y))) rest));
             CharBuf.pushString (buf, ");");
             (case body of
                [] => ()
              | _ => (CharBuf.pushChar (buf, #" "); pushScriptStmts (buf, body)));
             CharBuf.pushString (buf, " END SCOPE;"))
        | AssignStmt {target = NONE, expr} =>
            (CharBuf.pushString (buf, "THIS = ");
             pushExpr (buf, expr);
             CharBuf.pushChar (buf, #";"))
        | AssignStmt {target = SOME t, expr} =>
            (pushExpr (buf, t);
             CharBuf.pushString (buf, " = ");
             pushExpr (buf, expr);
             CharBuf.pushChar (buf, #";"))
        | FreezeStmt subcube =>
            (CharBuf.pushString (buf, "FREEZE(");
             (case subcube of
                [] => ()
              | x :: rest =>
                  (pushExpr (buf, x);
                   List.app (fn y => (CharBuf.pushString (buf, ", "); pushExpr (buf, y))) rest));
             CharBuf.pushString (buf, ");"))
        | CreateMemberStmt {mun, expr, solveOrder, formatString} =>
            (CharBuf.pushString (buf, "CREATE MEMBER ");
             CharBuf.pushString (buf, munToString mun);
             CharBuf.pushString (buf, " AS ");
             pushExpr (buf, expr);
             (case solveOrder of
                SOME n => (CharBuf.pushString (buf, ", SOLVE_ORDER = "); CharBuf.pushString (buf, intToMdx n))
              | NONE => ());
             (case formatString of
                SOME fs => (CharBuf.pushString (buf, ", FORMAT_STRING = "); CharBuf.pushString (buf, quoteSingle fs))
              | NONE => ());
             CharBuf.pushChar (buf, #";"))
        | CreateSetStmt {name, expr} =>
            (CharBuf.pushString (buf, "CREATE SET ");
             CharBuf.pushString (buf, munToString name);
             CharBuf.pushString (buf, " AS ");
             pushExpr (buf, expr);
             CharBuf.pushChar (buf, #";"))
    in
      case stmts of
        [] => ()
      | s :: rest =>
          (pushOne s;
           List.app (fn s' => (CharBuf.pushChar (buf, #" "); pushOne s')) rest)
    end

  fun scriptToString (stmts : script_stmt list) : string =
    let val buf = CharBuf.new 128
    in pushScriptStmts (buf, stmts); CharBuf.contents buf
    end

  (* ---- Pretty Document Layout ---- *)

  fun safeText (s : string) : unit Pretty.doc =
    let
      val parts = String.fields (fn c => c = #"\n") s
      fun interleave [] = []
        | interleave [x] = [Pretty.text x]
        | interleave (x :: xs) = Pretty.text x :: Pretty.hardline :: interleave xs
    in
      case parts of
        [one] => Pretty.text one
      | _ => Pretty.concat (interleave parts)
    end

  fun withItemDoc (w : with_item) : unit Pretty.doc =
    let val buf = CharBuf.new 64
    in pushWithItem (buf, w); safeText (CharBuf.contents buf)
    end

  fun axisDoc (a : axis_spec) : unit Pretty.doc =
    let val buf = CharBuf.new 64
    in pushAxis (buf, a); safeText (CharBuf.contents buf)
    end

  fun queryToDoc (SelectQuery {withItems, axes, from, whereSlicer, cellProps}) : unit Pretty.doc =
    let
      val withDocs =
        case withItems of
          [] => []
        | ws =>
            [Pretty.text "WITH",
             Pretty.nest 2 (Pretty.concat (List.map (fn w => Pretty.concat [Pretty.hardline, withItemDoc w]) ws)),
             Pretty.hardline]
      val selectDocs =
        case axes of
          [] => [Pretty.text "SELECT"]
        | a :: rest =>
            let
              fun sepAxes (x, xs) =
                case xs of
                  [] => [axisDoc x]
                | y :: ys => axisDoc x :: Pretty.text "," :: Pretty.line :: sepAxes (y, ys)
            in
              [Pretty.text "SELECT",
               Pretty.nest 2 (Pretty.group (Pretty.concat (Pretty.line :: sepAxes (a, rest))))]
            end
      val fromDoc =
        case from of
          FromCube c => Pretty.concat [Pretty.hardline, Pretty.text "FROM ", safeText (bracket c)]
        | FromSubselect sub =>
            Pretty.concat [
              Pretty.hardline,
              Pretty.text "FROM (",
              Pretty.nest 2 (Pretty.concat [Pretty.hardline, queryToDoc sub]),
              Pretty.hardline,
              Pretty.text ")"
            ]
      val whereDocs =
        case whereSlicer of
          NONE => []
        | SOME w => [Pretty.hardline, Pretty.text "WHERE ", safeText (exprToString w)]
      val cpDocs =
        case cellProps of
          [] => []
        | ps =>
            [Pretty.hardline,
             Pretty.text "CELL PROPERTIES ",
             safeText (String.concatWith ", " (List.map (fn p => if isPlainIdent p then p else bracket p) ps))]
    in
      Pretty.concat (withDocs @ selectDocs @ [fromDoc] @ whereDocs @ cpDocs)
    end

  fun stmtToDoc (stmt : statement) : unit Pretty.doc =
    case stmt of
      SelectStmt q => queryToDoc q
    | DrillthroughStmt {maxRows, firstRowset, query, returnCols} =>
        let
          val hdr =
            "DRILLTHROUGH"
            ^ (case maxRows of SOME n => " MAXROWS " ^ intToMdx n | NONE => "")
            ^ (case firstRowset of SOME n => " FIRSTROWSET " ^ intToMdx n | NONE => "")
          val retDocs =
            case returnCols of
              [] => []
            | cols =>
                [Pretty.hardline,
                 Pretty.text "RETURN ",
                 safeText (String.concatWith ", " (List.map munToString cols))]
        in
          Pretty.concat ([Pretty.text hdr, Pretty.hardline, queryToDoc query] @ retDocs)
        end
    | UpdateCubeStmt {cubeName, assignments} =>
        let
          fun assignDoc a =
            let val buf = CharBuf.new 64
            in pushAssign (buf, a); safeText (CharBuf.contents buf)
            end
          fun sepAssigns [] = []
            | sepAssigns [x] = [assignDoc x]
            | sepAssigns (x :: xs) = assignDoc x :: Pretty.text "," :: Pretty.hardline :: sepAssigns xs
        in
          Pretty.concat [
            Pretty.text "UPDATE CUBE ",
            safeText (bracket cubeName),
            Pretty.hardline,
            Pretty.text "SET ",
            Pretty.align (Pretty.concat (sepAssigns assignments))
          ]
        end
end
