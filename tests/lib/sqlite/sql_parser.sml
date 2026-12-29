(* libraries: test/unit sqlite pretty *)
(* Unit tests for lib/sqlite M7: SqliteSql lexer, parser, AST, and Pretty formatter. *)
structure SqliteSqlTest =
struct
  val check = Expect.that

  fun optEq (eq : 'a * 'a -> bool) (a : 'a option, b : 'a option) : bool =
    case (a, b) of
      (NONE, NONE) => true
    | (SOME x, SOME y) => eq (x, y)
    | _ => false

  fun listEq (eq : 'a * 'a -> bool) (xs : 'a list, ys : 'a list) : bool =
    ListPair.allEq eq (xs, ys)

  fun valEq (a : SqliteValue.value, b : SqliteValue.value) : bool =
    case (a, b) of
      (SqliteValue.Null, SqliteValue.Null) => true
    | (SqliteValue.Int x, SqliteValue.Int y) => x = y
    | (SqliteValue.Real x, SqliteValue.Real y) =>
        (Real.isNan x andalso Real.isNan y) orelse Real.== (x, y)
    | (SqliteValue.Text x, SqliteValue.Text y) => x = y
    | (SqliteValue.Blob x, SqliteValue.Blob y) => x = y
    | _ => false

  fun paramEq (a : SqliteSql.bind_param, b : SqliteSql.bind_param) : bool =
    case (a, b) of
      (SqliteSql.ParamAnon x, SqliteSql.ParamAnon y) => x = y
    | (SqliteSql.ParamNumbered x, SqliteSql.ParamNumbered y) => x = y
    | (SqliteSql.ParamNamed x, SqliteSql.ParamNamed y) => x = y
    | _ => false

  fun strEq (a : string, b : string) : bool = a = b

  fun exprEq (a : SqliteSql.expr, b : SqliteSql.expr) : bool =
    case (a, b) of
      (SqliteSql.ELiteral x, SqliteSql.ELiteral y) => valEq (x, y)
    | (SqliteSql.EParam x, SqliteSql.EParam y) => paramEq (x, y)
    | (SqliteSql.EColumn x, SqliteSql.EColumn y) =>
        #schema x = #schema y andalso #table x = #table y andalso #column x = #column y
    | (SqliteSql.EUnary (op1, e1), SqliteSql.EUnary (op2, e2)) =>
        op1 = op2 andalso exprEq (e1, e2)
    | (SqliteSql.EBinary (op1, l1, r1), SqliteSql.EBinary (op2, l2, r2)) =>
        op1 = op2 andalso exprEq (l1, l2) andalso exprEq (r1, r2)
    | (SqliteSql.ECollate (e1, c1), SqliteSql.ECollate (e2, c2)) =>
        c1 = c2 andalso exprEq (e1, e2)
    | (SqliteSql.EBetween x, SqliteSql.EBetween y) =>
        #negated x = #negated y
        andalso exprEq (#value x, #value y)
        andalso exprEq (#low x, #low y)
        andalso exprEq (#high x, #high y)
    | (SqliteSql.EInList x, SqliteSql.EInList y) =>
        #negated x = #negated y
        andalso exprEq (#value x, #value y)
        andalso listEq exprEq (#items x, #items y)
    | (SqliteSql.EInSelect x, SqliteSql.EInSelect y) =>
        #negated x = #negated y
        andalso exprEq (#value x, #value y)
        andalso selectEq (#query x, #query y)
    | (SqliteSql.EInTable x, SqliteSql.EInTable y) =>
        #negated x = #negated y
        andalso #schema x = #schema y
        andalso #table x = #table y
        andalso exprEq (#value x, #value y)
        andalso optEq (listEq exprEq) (#args x, #args y)
    | (SqliteSql.ELike x, SqliteSql.ELike y) =>
        #negated x = #negated y
        andalso #isGlob x = #isGlob y
        andalso exprEq (#value x, #value y)
        andalso exprEq (#pattern x, #pattern y)
        andalso optEq exprEq (#escape x, #escape y)
    | (SqliteSql.EMatch x, SqliteSql.EMatch y) =>
        #negated x = #negated y
        andalso #matchOp x = #matchOp y
        andalso exprEq (#value x, #value y)
        andalso exprEq (#pattern x, #pattern y)
    | (SqliteSql.EIsNull x, SqliteSql.EIsNull y) =>
        #negated x = #negated y andalso exprEq (#value x, #value y)
    | (SqliteSql.ECast (e1, t1), SqliteSql.ECast (e2, t2)) =>
        t1 = t2 andalso exprEq (e1, e2)
    | (SqliteSql.ECase x, SqliteSql.ECase y) =>
        optEq exprEq (#operand x, #operand y)
        andalso listEq (fn ((w1, t1), (w2, t2)) => exprEq (w1, w2) andalso exprEq (t1, t2)) (#whens x, #whens y)
        andalso optEq exprEq (#elseExpr x, #elseExpr y)
    | (SqliteSql.ECall x, SqliteSql.ECall y) =>
        #name x = #name y
        andalso #distinct x = #distinct y
        andalso #star x = #star y
        andalso listEq exprEq (#args x, #args y)
        andalso optEq exprEq (#filter x, #filter y)
        andalso optEq windowEq (#over x, #over y)
    | (SqliteSql.ESubquery x, SqliteSql.ESubquery y) => selectEq (x, y)
    | (SqliteSql.EExists x, SqliteSql.EExists y) =>
        #negated x = #negated y andalso selectEq (#query x, #query y)
    | (SqliteSql.ERaise x, SqliteSql.ERaise y) =>
        #action x = #action y andalso #message x = #message y
    | (SqliteSql.ETuple xs, SqliteSql.ETuple ys) => listEq exprEq (xs, ys)
    | _ => false

  and frameBoundEq (a : SqliteSql.frame_bound, b : SqliteSql.frame_bound) : bool =
    case (a, b) of
      (SqliteSql.UnboundedPreceding, SqliteSql.UnboundedPreceding) => true
    | (SqliteSql.Preceding x, SqliteSql.Preceding y) => exprEq (x, y)
    | (SqliteSql.CurrentRow, SqliteSql.CurrentRow) => true
    | (SqliteSql.Following x, SqliteSql.Following y) => exprEq (x, y)
    | (SqliteSql.UnboundedFollowing, SqliteSql.UnboundedFollowing) => true
    | _ => false

  and windowEq (SqliteSql.WindowSpec x, SqliteSql.WindowSpec y) : bool =
    #baseName x = #baseName y
    andalso listEq exprEq (#partitionBy x, #partitionBy y)
    andalso listEq orderTermEq (#orderBy x, #orderBy y)
    andalso optEq (fn (f1, f2) =>
      #frameUnit f1 = #frameUnit f2
      andalso frameBoundEq (#start f1, #start f2)
      andalso optEq frameBoundEq (#finish f1, #finish f2)
      andalso #exclude f1 = #exclude f2) (#frame x, #frame y)

  and orderTermEq (SqliteSql.OrderTerm x, SqliteSql.OrderTerm y) : bool =
    exprEq (#expr x, #expr y)
    andalso #order x = #order y
    andalso #nulls x = #nulls y

  and resColEq (a : SqliteSql.result_column, b : SqliteSql.result_column) : bool =
    case (a, b) of
      (SqliteSql.ResAll, SqliteSql.ResAll) => true
    | (SqliteSql.ResTableAll x, SqliteSql.ResTableAll y) => x = y
    | (SqliteSql.ResExpr (e1, a1), SqliteSql.ResExpr (e2, a2)) =>
        a1 = a2 andalso exprEq (e1, e2)
    | _ => false

  and tableRefEq (a : SqliteSql.table_ref, b : SqliteSql.table_ref) : bool =
    case (a, b) of
      (SqliteSql.FromTable x, SqliteSql.FromTable y) =>
        #schema x = #schema y
        andalso #name x = #name y
        andalso optEq (listEq exprEq) (#args x, #args y)
        andalso #alias x = #alias y
        andalso #indexedBy x = #indexedBy y
        andalso #notIndexed x = #notIndexed y
    | (SqliteSql.FromSubquery x, SqliteSql.FromSubquery y) =>
        #alias x = #alias y andalso selectEq (#query x, #query y)
    | (SqliteSql.FromJoin x, SqliteSql.FromJoin y) =>
        tableRefEq (#left x, #left y)
        andalso #kind x = #kind y
        andalso #natural x = #natural y
        andalso tableRefEq (#right x, #right y)
        andalso optEq exprEq (#on x, #on y)
        andalso optEq (listEq strEq) (#using x, #using y)
    | _ => false

  and cteEq (SqliteSql.Cte x, SqliteSql.Cte y) : bool =
    #name x = #name y
    andalso #columns x = #columns y
    andalso #materialized x = #materialized y
    andalso selectEq (#query x, #query y)

  and selectCoreEq (a : SqliteSql.select_core, b : SqliteSql.select_core) : bool =
    case (a, b) of
      (SqliteSql.SelectCore x, SqliteSql.SelectCore y) =>
        #distinct x = #distinct y
        andalso listEq resColEq (#columns x, #columns y)
        andalso optEq tableRefEq (#from x, #from y)
        andalso optEq exprEq (#whereExpr x, #whereExpr y)
        andalso listEq exprEq (#groupBy x, #groupBy y)
        andalso optEq exprEq (#having x, #having y)
        andalso listEq (fn ((n1, w1), (n2, w2)) => n1 = n2 andalso windowEq (w1, w2)) (#windows x, #windows y)
    | (SqliteSql.ValuesCore xs, SqliteSql.ValuesCore ys) =>
        listEq (listEq exprEq) (xs, ys)
    | _ => false

  and limitEq (a : {count : SqliteSql.expr, offset : SqliteSql.expr option} option,
               b : {count : SqliteSql.expr, offset : SqliteSql.expr option} option) : bool =
    optEq (fn (x, y) => exprEq (#count x, #count y) andalso optEq exprEq (#offset x, #offset y)) (a, b)

  and selectEq (SqliteSql.SelectStmt x, SqliteSql.SelectStmt y) : bool =
    #recursive x = #recursive y
    andalso listEq cteEq (#ctes x, #ctes y)
    andalso selectCoreEq (#head x, #head y)
    andalso listEq (fn ((o1, c1), (o2, c2)) => o1 = o2 andalso selectCoreEq (c1, c2)) (#compounds x, #compounds y)
    andalso listEq orderTermEq (#orderBy x, #orderBy y)
    andalso limitEq (#limit x, #limit y)

  fun fkEq (SqliteSql.FkClause x, SqliteSql.FkClause y) : bool =
    #table x = #table y
    andalso #columns x = #columns y
    andalso #onDelete x = #onDelete y
    andalso #onUpdate x = #onUpdate y
    andalso #deferrable x = #deferrable y
    andalso #initiallyDeferred x = #initiallyDeferred y

  fun colConEq (a : SqliteSql.col_constraint, b : SqliteSql.col_constraint) : bool =
    case (a, b) of
      (SqliteSql.ColPrimaryKey x, SqliteSql.ColPrimaryKey y) => x = y
    | (SqliteSql.ColNotNull x, SqliteSql.ColNotNull y) => x = y
    | (SqliteSql.ColUnique x, SqliteSql.ColUnique y) => x = y
    | (SqliteSql.ColCheck x, SqliteSql.ColCheck y) => exprEq (x, y)
    | (SqliteSql.ColDefault x, SqliteSql.ColDefault y) => exprEq (x, y)
    | (SqliteSql.ColCollate x, SqliteSql.ColCollate y) => x = y
    | (SqliteSql.ColForeignKey x, SqliteSql.ColForeignKey y) => fkEq (x, y)
    | (SqliteSql.ColGenerated x, SqliteSql.ColGenerated y) =>
        #stored x = #stored y andalso exprEq (#expr x, #expr y)
    | _ => false

  fun colDefEq (SqliteSql.ColDef x, SqliteSql.ColDef y) : bool =
    #name x = #name y
    andalso #typeName x = #typeName y
    andalso listEq colConEq (#constraints x, #constraints y)

  fun tblConEq (a : SqliteSql.table_constraint, b : SqliteSql.table_constraint) : bool =
    case (a, b) of
      (SqliteSql.TblPrimaryKey x, SqliteSql.TblPrimaryKey y) =>
        #conflict x = #conflict y andalso listEq orderTermEq (#cols x, #cols y)
    | (SqliteSql.TblUnique x, SqliteSql.TblUnique y) =>
        #conflict x = #conflict y andalso listEq orderTermEq (#cols x, #cols y)
    | (SqliteSql.TblCheck x, SqliteSql.TblCheck y) => exprEq (x, y)
    | (SqliteSql.TblForeignKey x, SqliteSql.TblForeignKey y) =>
        #columns x = #columns y andalso fkEq (#fkRef x, #fkRef y)
    | _ => false

  fun setPairEq ((c1 : string list, e1 : SqliteSql.expr), (c2 : string list, e2 : SqliteSql.expr)) : bool =
    c1 = c2 andalso exprEq (e1, e2)

  fun upsertEq (SqliteSql.Upsert x, SqliteSql.Upsert y) : bool =
    optEq (listEq orderTermEq) (#targetCols x, #targetCols y)
    andalso optEq exprEq (#targetWhere x, #targetWhere y)
    andalso optEq (fn (u1, u2) =>
      listEq setPairEq (#sets u1, #sets u2)
      andalso optEq exprEq (#whereExpr u1, #whereExpr u2)) (#doUpdate x, #doUpdate y)

  fun alterEq (a : SqliteSql.alter_action, b : SqliteSql.alter_action) : bool =
    case (a, b) of
      (SqliteSql.AlterRenameTable x, SqliteSql.AlterRenameTable y) => x = y
    | (SqliteSql.AlterRenameColumn x, SqliteSql.AlterRenameColumn y) => x = y
    | (SqliteSql.AlterAddColumn x, SqliteSql.AlterAddColumn y) => colDefEq (x, y)
    | (SqliteSql.AlterDropColumn x, SqliteSql.AlterDropColumn y) => x = y
    | _ => false

  fun pragmaValEq (a : SqliteSql.pragma_value, b : SqliteSql.pragma_value) : bool =
    case (a, b) of
      (SqliteSql.PragmaIdent x, SqliteSql.PragmaIdent y) => x = y
    | (SqliteSql.PragmaLiteral x, SqliteSql.PragmaLiteral y) => valEq (x, y)
    | _ => false

  fun stmtEq (a : SqliteSql.stmt, b : SqliteSql.stmt) : bool =
    case (a, b) of
      (SqliteSql.SSelect x, SqliteSql.SSelect y) => selectEq (x, y)
    | (SqliteSql.SInsert x, SqliteSql.SInsert y) =>
        #recursive x = #recursive y
        andalso listEq cteEq (#ctes x, #ctes y)
        andalso #conflict x = #conflict y
        andalso #schema x = #schema y
        andalso #table x = #table y
        andalso #alias x = #alias y
        andalso #columns x = #columns y
        andalso optEq selectEq (#source x, #source y)
        andalso listEq upsertEq (#upserts x, #upserts y)
        andalso listEq resColEq (#returning x, #returning y)
    | (SqliteSql.SUpdate x, SqliteSql.SUpdate y) =>
        #recursive x = #recursive y
        andalso listEq cteEq (#ctes x, #ctes y)
        andalso #conflict x = #conflict y
        andalso #schema x = #schema y
        andalso #table x = #table y
        andalso #alias x = #alias y
        andalso listEq setPairEq (#sets x, #sets y)
        andalso optEq tableRefEq (#from x, #from y)
        andalso optEq exprEq (#whereExpr x, #whereExpr y)
        andalso listEq resColEq (#returning x, #returning y)
        andalso listEq orderTermEq (#orderBy x, #orderBy y)
        andalso limitEq (#limit x, #limit y)
    | (SqliteSql.SDelete x, SqliteSql.SDelete y) =>
        #recursive x = #recursive y
        andalso listEq cteEq (#ctes x, #ctes y)
        andalso #schema x = #schema y
        andalso #table x = #table y
        andalso #alias x = #alias y
        andalso optEq exprEq (#whereExpr x, #whereExpr y)
        andalso listEq resColEq (#returning x, #returning y)
        andalso listEq orderTermEq (#orderBy x, #orderBy y)
        andalso limitEq (#limit x, #limit y)
    | (SqliteSql.SCreateTable x, SqliteSql.SCreateTable y) =>
        #temp x = #temp y
        andalso #ifNotExists x = #ifNotExists y
        andalso #schema x = #schema y
        andalso #name x = #name y
        andalso listEq colDefEq (#columns x, #columns y)
        andalso listEq tblConEq (#constraints x, #constraints y)
        andalso #withoutRowid x = #withoutRowid y
        andalso #strict x = #strict y
        andalso optEq selectEq (#asSelect x, #asSelect y)
    | (SqliteSql.SCreateIndex x, SqliteSql.SCreateIndex y) =>
        #unique x = #unique y
        andalso #ifNotExists x = #ifNotExists y
        andalso #schema x = #schema y
        andalso #name x = #name y
        andalso #table x = #table y
        andalso listEq orderTermEq (#columns x, #columns y)
        andalso optEq exprEq (#whereExpr x, #whereExpr y)
    | (SqliteSql.SCreateView x, SqliteSql.SCreateView y) =>
        #temp x = #temp y
        andalso #ifNotExists x = #ifNotExists y
        andalso #schema x = #schema y
        andalso #name x = #name y
        andalso #columns x = #columns y
        andalso selectEq (#query x, #query y)
    | (SqliteSql.SCreateTrigger x, SqliteSql.SCreateTrigger y) =>
        #temp x = #temp y
        andalso #ifNotExists x = #ifNotExists y
        andalso #schema x = #schema y
        andalso #name x = #name y
        andalso #timing x = #timing y
        andalso #event x = #event y
        andalso #table x = #table y
        andalso optEq exprEq (#whenExpr x, #whenExpr y)
        andalso listEq stmtEq (#body x, #body y)
    | (SqliteSql.SCreateVirtualTable x, SqliteSql.SCreateVirtualTable y) =>
        #ifNotExists x = #ifNotExists y
        andalso #schema x = #schema y
        andalso #name x = #name y
        andalso #moduleName x = #moduleName y
        andalso #moduleArgs x = #moduleArgs y
    | (SqliteSql.SAlterTable x, SqliteSql.SAlterTable y) =>
        #schema x = #schema y
        andalso #table x = #table y
        andalso alterEq (#action x, #action y)
    | (SqliteSql.SDrop x, SqliteSql.SDrop y) => x = y
    | (SqliteSql.SBegin x, SqliteSql.SBegin y) => x = y
    | (SqliteSql.SCommit, SqliteSql.SCommit) => true
    | (SqliteSql.SRollback x, SqliteSql.SRollback y) => x = y
    | (SqliteSql.SSavepoint x, SqliteSql.SSavepoint y) => x = y
    | (SqliteSql.SRelease x, SqliteSql.SRelease y) => x = y
    | (SqliteSql.SPragma x, SqliteSql.SPragma y) =>
        #schema x = #schema y
        andalso #name x = #name y
        andalso optEq pragmaValEq (#value x, #value y)
    | (SqliteSql.SAttach x, SqliteSql.SAttach y) =>
        #schema x = #schema y andalso exprEq (#expr x, #expr y)
    | (SqliteSql.SDetach x, SqliteSql.SDetach y) => x = y
    | (SqliteSql.SVacuum x, SqliteSql.SVacuum y) =>
        #schema x = #schema y andalso optEq exprEq (#into x, #into y)
    | (SqliteSql.SAnalyze x, SqliteSql.SAnalyze y) => x = y
    | (SqliteSql.SReindex x, SqliteSql.SReindex y) => x = y
    | (SqliteSql.SExplain x, SqliteSql.SExplain y) =>
        #queryPlan x = #queryPlan y andalso stmtEq (#stmt x, #stmt y)
    | _ => false

  fun roundTripOne (sql : string) : bool =
    let
      val s1 = SqliteSql.parseOne sql
      val txt1 = SqliteSql.formatStmt s1
      val s2 = SqliteSql.parseOne txt1
      val txt2 = SqliteSql.formatStmt s2
    in
      stmtEq (s1, s2) andalso txt1 = txt2
    end

  fun checkBatch (groupName : string, stmts : string list) : unit =
    let
      fun go (_, []) = ()
        | go (i, sql :: rest) =
            let
              val label = groupName ^ "#" ^ Int.toString i ^ ": " ^ sql
              val ok = roundTripOne sql
            in
              check (label, ok);
              go (i + 1, rest)
            end
    in
      go (1, stmts)
    end

  fun testLexerAndLiterals () =
    let
      val stmts =
        ["SELECT 0",
         "SELECT 42",
         "SELECT -42",
         "SELECT +42",
         "SELECT 9223372036854775807",
         "SELECT -9223372036854775808",
         "SELECT 9223372036854775808",
         "SELECT 0x0",
         "SELECT 0xdeadBEEF",
         "SELECT 0x8000000000000000",
         "SELECT 0xFFFFFFFFFFFFFFFF",
         "SELECT 0.0, 1., .5, 1.25e-3, 2E+10, 3.141592653589793",
         "SELECT 1.0000000000000002",
         "SELECT '', 'hello', 'it''s a ''test'''",
         "SELECT X'', x'00', X'DEADBEEF0123'",
         "SELECT NULL, TRUE, FALSE",
         "SELECT CURRENT_TIME, CURRENT_DATE, CURRENT_TIMESTAMP",
         "SELECT \"col\", \"a\"\"b\", [my col], `back``tick` FROM \"select\"",
         "SELECT col$1, _x_2 FROM tbl_9",
         "SELECT -- line comment\n 1 /* block */ + /* outer /* inner */ 2",
         "SELECT ?, ?1, ?42, :alpha, @beta_1, $gamma::sub",
         "SELECT ?3, ?, ?, ?10, ?"]
    in
      checkBatch ("lexer", stmts)
    end

  fun testExpressions () =
    let
      val stmts =
        ["SELECT 1 + 2 * 3 - 4 / 2 % 2",
         "SELECT (1 + 2) * (3 - 4)",
         "SELECT 1 - (2 - 3), 1 / (2 * 3)",
         "SELECT ~0, -(-5), +(+5), -(+5), ~(~1)",
         "SELECT (1 << 4) >> 2, 6 & 3 | 8",
         "SELECT 'a' || 'b' || 'c'",
         "SELECT doc -> '$.a' ->> '$.b'",
         "SELECT doc -> ('$.a' ->> '$.b')",
         "SELECT a < b, a <= b, a > b, a >= b, a = b, a == b, a != b, a <> b",
         "SELECT a IS b, a IS NOT b, a IS DISTINCT FROM b, a IS NOT DISTINCT FROM b",
         "SELECT a IS NULL, a IS NOT NULL, a ISNULL, a NOTNULL, a NOT NULL",
         "SELECT a AND b OR c, a AND (b OR c), NOT a AND b, NOT (a OR b)",
         "SELECT a COLLATE NOCASE = 'x' COLLATE RTRIM",
         "SELECT -(a COLLATE NOCASE)",
         "SELECT x BETWEEN 1 AND 10, x NOT BETWEEN 2 + 1 AND 8 * 2",
         "SELECT x IN (), x IN (1), x IN (1, 2, 3), x NOT IN (4, 5)",
         "SELECT x IN (SELECT y FROM t), x NOT IN (VALUES (1), (2))",
         "SELECT x IN my_table, x NOT IN main.my_table",
         "SELECT x IN json_each('[1,2]'), x NOT IN main.json_each('[1,2]')",
         "SELECT a LIKE '%foo%', a NOT LIKE '%bar%' ESCAPE '\\'",
         "SELECT a GLOB '*[0-9]*', a NOT GLOB '?a*'",
         "SELECT a MATCH 'hello', a NOT MATCH 'world'",
         "SELECT a REGEXP '^a.*z$', a NOT REGEXP '[0-9]+'",
         "SELECT CAST(x AS INTEGER), CAST(y AS VARCHAR(64)), CAST(z AS DECIMAL(10, 2))",
         "SELECT CASE WHEN a = 1 THEN 'one' WHEN a = 2 THEN 'two' ELSE 'other' END",
         "SELECT CASE x WHEN 1 THEN 10 WHEN 2 THEN 20 END",
         "SELECT EXISTS (SELECT 1 FROM t), NOT EXISTS (SELECT 1 FROM u)",
         "SELECT NOT (EXISTS (SELECT 1 FROM t))",
         "SELECT (SELECT max(v) FROM t WHERE t.k = outer_k)",
         "SELECT (a, b) < (1, 2), (a, b, c) = (1, 2, 3)",
         "SELECT (a, b) IN (SELECT x, y FROM t)",
         "SELECT COUNT(*), COUNT(DISTINCT x), SUM(x) FILTER (WHERE x > 0)",
         "SELECT \"abs\"(-5), replace('abc', 'a', 'z'), left('abcd', 2)",
         "SELECT coalesce(a, b, c), iif(a > 0, 'pos', 'nonpos')"]
    in
      checkBatch ("expr", stmts)
    end

  fun testSelectQueries () =
    let
      val stmts =
        ["SELECT 1",
         "SELECT DISTINCT a, b AS alias_b, c implicit_alias FROM t",
         "SELECT ALL *, t.* FROM t",
         "SELECT 1 AS \"from\", 2 AS 'str alias' FROM t AS t1",
         "VALUES (1, 'a'), (2, 'b'), (3, 'c')",
         "SELECT a FROM main.users AS u INDEXED BY idx_u",
         "SELECT a FROM users u NOT INDEXED WHERE u.active = 1",
         "SELECT * FROM json_each('[1, 2, 3]') AS j WHERE j.value > 1",
         "SELECT * FROM a JOIN b ON a.id = b.aid",
         "SELECT * FROM a INNER JOIN b USING (id)",
         "SELECT * FROM a LEFT JOIN b ON a.id = b.id",
         "SELECT * FROM a LEFT OUTER JOIN b ON a.id = b.id",
         "SELECT * FROM a RIGHT OUTER JOIN b ON a.id = b.id",
         "SELECT * FROM a FULL OUTER JOIN b ON a.id = b.id",
         "SELECT * FROM a CROSS JOIN b",
         "SELECT * FROM a NATURAL LEFT JOIN b",
         "SELECT * FROM a, b, c WHERE a.id = b.id AND b.id = c.id",
         "SELECT * FROM a JOIN (b JOIN c ON b.id = c.id) ON a.id = b.id",
         "SELECT * FROM (SELECT x, y FROM t WHERE x > 0) AS sub",
         "SELECT k, COUNT(*) FROM t WHERE v > 0 GROUP BY k HAVING COUNT(*) >= 2",
         "SELECT a, SUM(b) OVER () FROM t",
         "SELECT a, ROW_NUMBER() OVER (PARTITION BY dept ORDER BY sal DESC NULLS LAST) FROM emp",
         "SELECT a, SUM(b) OVER (ORDER BY a ROWS UNBOUNDED PRECEDING) FROM t",
         "SELECT a, SUM(b) OVER (ORDER BY a ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING EXCLUDE TIES) FROM t",
         "SELECT a, AVG(b) OVER (ORDER BY a RANGE BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING EXCLUDE CURRENT ROW) FROM t",
         "SELECT a, COUNT(*) OVER (ORDER BY a GROUPS BETWEEN 2 PRECEDING AND CURRENT ROW EXCLUDE GROUP) FROM t",
         "SELECT a, SUM(b) OVER (w1 ORDER BY a ROWS BETWEEN 1 PRECEDING AND CURRENT ROW EXCLUDE NO OTHERS) FROM t WINDOW w1 AS (PARTITION BY grp)",
         "SELECT a, SUM(b) OVER w1 FROM t WINDOW w1 AS (PARTITION BY grp ORDER BY a)",
         "WITH c AS (SELECT 1 AS x) SELECT * FROM c",
         "WITH c(a, b) AS MATERIALIZED (SELECT 1, 2) SELECT a, b FROM c",
         "WITH c AS NOT MATERIALIZED (SELECT * FROM t) SELECT * FROM c",
         "WITH RECURSIVE cnt(x) AS (VALUES (1) UNION ALL SELECT x + 1 FROM cnt WHERE x < 10) SELECT x FROM cnt",
         "SELECT a FROM t1 UNION SELECT a FROM t2",
         "SELECT a FROM t1 UNION ALL SELECT a FROM t2 INTERSECT SELECT a FROM t3 EXCEPT SELECT a FROM t4",
         "SELECT a, b FROM t ORDER BY a ASC NULLS FIRST, b DESC NULLS LAST",
         "SELECT a FROM t ORDER BY a LIMIT 10",
         "SELECT a FROM t ORDER BY a LIMIT 10 OFFSET 20",
         "SELECT a FROM t ORDER BY a LIMIT 20, 10"]
    in
      checkBatch ("select", stmts)
    end

  fun testDmlStatements () =
    let
      val stmts =
        ["INSERT INTO t VALUES (1, 'a')",
         "INSERT INTO main.t (a, b) VALUES (1, 'a'), (2, 'b')",
         "INSERT INTO t AS target (id, val) VALUES (1, 10)",
         "INSERT INTO t DEFAULT VALUES",
         "INSERT OR ABORT INTO t VALUES (1)",
         "INSERT OR FAIL INTO t VALUES (1)",
         "INSERT OR IGNORE INTO t VALUES (1)",
         "INSERT OR REPLACE INTO t VALUES (1)",
         "INSERT OR ROLLBACK INTO t VALUES (1)",
         "REPLACE INTO t (id, name) VALUES (1, 'alice')",
         "INSERT INTO t SELECT a, b FROM u WHERE a > 0",
         "INSERT INTO t VALUES (1, 'a') ON CONFLICT DO NOTHING",
         "INSERT INTO t VALUES (1, 'a') ON CONFLICT (id) DO NOTHING",
         "INSERT INTO t VALUES (1, 'a') ON CONFLICT (id COLLATE NOCASE DESC) WHERE active = 1 DO UPDATE SET name = excluded.name WHERE t.locked = 0",
         "INSERT INTO t (a, b, c) VALUES (1, 2, 3) ON CONFLICT (a) DO UPDATE SET (b, c) = (excluded.b, excluded.c) ON CONFLICT DO NOTHING",
         "INSERT INTO t (a) VALUES (10) RETURNING id, a * 2 AS doubled, *",
         "WITH src AS (SELECT 1 AS a, 2 AS b) INSERT INTO t SELECT * FROM src RETURNING *",
         "UPDATE t SET a = 1",
         "UPDATE OR IGNORE main.t AS tbl SET a = a + 1, (b, c) = (10, 20) WHERE id = 5",
         "UPDATE t SET v = u.v FROM u WHERE t.id = u.id RETURNING t.id, t.v",
         "UPDATE t SET a = 0 WHERE x > 10 ORDER BY y DESC LIMIT 5 OFFSET 1",
         "WITH cte AS (SELECT id FROM u) UPDATE t SET flag = 1 WHERE id IN (SELECT id FROM cte)",
         "DELETE FROM t",
         "DELETE FROM main.t WHERE id = 42",
         "DELETE FROM t AS d WHERE d.x < 0 RETURNING d.*",
         "DELETE FROM t WHERE expired = 1 ORDER BY created_at LIMIT 100",
         "WITH dead AS (SELECT id FROM logs) DELETE FROM logs WHERE id IN (SELECT id FROM dead) RETURNING id"]
    in
      checkBatch ("dml", stmts)
    end

  fun testDdlStatements () =
    let
      val stmts =
        ["CREATE TABLE t (a)",
         "CREATE TABLE 'docs_data'(id INTEGER PRIMARY KEY, block BLOB)",
         "CREATE TABLE main.'my table' ('col 1' TEXT, 'col 2' INTEGER)",
         "CREATE INDEX 'idx_docs' ON 'docs_data' (id)",
         "CREATE TABLE t (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)",
         "CREATE TEMP TABLE IF NOT EXISTS main.t (id INT PRIMARY KEY DESC ON CONFLICT REPLACE)",
         "CREATE TEMPORARY TABLE t (a VARCHAR(64) UNIQUE ON CONFLICT IGNORE, b DECIMAL(10, 2) CHECK (b >= 0))",
         "CREATE TABLE t (a INT DEFAULT 0, b INT DEFAULT -5, c INT DEFAULT (1 + 2), d TEXT DEFAULT CURRENT_TIMESTAMP)",
         "CREATE TABLE t (a TEXT COLLATE NOCASE, b INT NULL, c INT GENERATED ALWAYS AS (b * 2) STORED, d INT AS (b + 1) VIRTUAL)",
         "CREATE TABLE child (id INT, pid INT REFERENCES parent(id) ON DELETE CASCADE ON UPDATE SET NULL DEFERRABLE INITIALLY DEFERRED)",
         "CREATE TABLE child2 (pid INT REFERENCES parent ON DELETE RESTRICT ON UPDATE SET DEFAULT NOT DEFERRABLE INITIALLY IMMEDIATE)",
         "CREATE TABLE t (a DOUBLE PRECISION, b INT, CONSTRAINT pk PRIMARY KEY (a, b DESC) ON CONFLICT ABORT, CONSTRAINT uq UNIQUE (b COLLATE BINARY), CHECK (a <> 0), FOREIGN KEY (b) REFERENCES p(id) ON DELETE NO ACTION)",
         "CREATE TABLE kv (k TEXT PRIMARY KEY, v BLOB) WITHOUT ROWID",
         "CREATE TABLE s (id INT PRIMARY KEY, x ANY) STRICT",
         "CREATE TABLE ws (k TEXT PRIMARY KEY, v INT) WITHOUT ROWID, STRICT",
         "CREATE TABLE copy AS SELECT * FROM orig WHERE ok = 1",
         "CREATE INDEX idx1 ON t (a)",
         "CREATE UNIQUE INDEX IF NOT EXISTS main.idx2 ON t (a COLLATE NOCASE DESC NULLS LAST, (b + 1) ASC) WHERE deleted = 0",
         "CREATE VIEW v1 AS SELECT a, b FROM t",
         "CREATE TEMP VIEW IF NOT EXISTS main.v2 (x, y) AS SELECT a, b FROM t WHERE a > 0",
         "CREATE TRIGGER tr1 BEFORE INSERT ON t BEGIN INSERT INTO log VALUES (NEW.id); END",
         "CREATE TEMP TRIGGER IF NOT EXISTS main.tr2 AFTER UPDATE OF a, b ON t FOR EACH ROW WHEN OLD.a <> NEW.a BEGIN UPDATE stats SET n = n + 1; SELECT RAISE(ABORT, 'bad'); END",
         "CREATE TRIGGER tr3 INSTEAD OF DELETE ON my_view BEGIN DELETE FROM base WHERE id = OLD.id; SELECT RAISE(IGNORE); END",
         "CREATE TRIGGER tr4 AFTER DELETE ON t BEGIN SELECT RAISE(ROLLBACK, 'no'); SELECT RAISE(FAIL, 'fail'); END",
         "CREATE VIRTUAL TABLE docs USING fts5(title, body, tokenize='unicode61 remove_diacritics 0')",
         "CREATE VIRTUAL TABLE IF NOT EXISTS main.geo USING rtree(id, minX, maxX, minY, maxY)",
         "CREATE VIRTUAL TABLE simple_vt USING custom_mod",
         "ALTER TABLE main.t RENAME TO t2",
         "ALTER TABLE t RENAME COLUMN old_c TO new_c",
         "ALTER TABLE t RENAME old_c TO new_c",
         "ALTER TABLE t ADD COLUMN extra TEXT DEFAULT 'hi'",
         "ALTER TABLE t ADD z INTEGER NOT NULL DEFAULT 0",
         "ALTER TABLE t DROP COLUMN extra",
         "ALTER TABLE t DROP z",
         "DROP TABLE t",
         "DROP TABLE IF EXISTS main.t",
         "DROP INDEX IF EXISTS idx1",
         "DROP VIEW IF EXISTS main.v1",
         "DROP TRIGGER IF EXISTS tr1"]
    in
      checkBatch ("ddl", stmts)
    end

  fun testTxAdminAndPragmas () =
    let
      val stmts =
        ["BEGIN",
         "BEGIN DEFERRED TRANSACTION",
         "BEGIN IMMEDIATE",
         "BEGIN EXCLUSIVE TRANSACTION",
         "COMMIT",
         "END TRANSACTION",
         "ROLLBACK",
         "ROLLBACK TRANSACTION",
         "ROLLBACK TO sp1",
         "ROLLBACK TRANSACTION TO SAVEPOINT sp1",
         "SAVEPOINT sp_outer",
         "RELEASE sp_outer",
         "RELEASE SAVEPOINT sp_outer",
         "PRAGMA page_size",
         "PRAGMA main.journal_mode = WAL",
         "PRAGMA cache_size = -2000",
         "PRAGMA synchronous(FULL)",
         "PRAGMA user_version = 42",
         "PRAGMA table_info('users')",
         "PRAGMA foreign_keys = TRUE",
         "PRAGMA temp_store = 2",
         "ATTACH DATABASE 'other.db' AS aux",
         "ATTACH ':memory:' AS memdb",
         "DETACH DATABASE aux",
         "DETACH memdb",
         "VACUUM",
         "VACUUM main",
         "VACUUM INTO 'backup.db'",
         "VACUUM main INTO 'backup2.db'",
         "ANALYZE",
         "ANALYZE main",
         "ANALYZE main.users",
         "REINDEX",
         "REINDEX NOCASE",
         "REINDEX main.idx1",
         "EXPLAIN SELECT 1 + 2",
         "EXPLAIN QUERY PLAN SELECT * FROM t WHERE a = 1"]
    in
      checkBatch ("admin", stmts)
    end

  fun testMoreCorpusStatements () =
    let
      (* Additional statements bringing total distinct round-trip corpus well past 200 *)
      val stmts =
        ["SELECT 1 + 2 + 3 + 4",
         "SELECT 1 - 2 + 3 - 4",
         "SELECT 2 * 3 / 4 % 5",
         "SELECT (1 << 2) | (3 << 4) & 255",
         "SELECT CASE a WHEN 1 THEN 'x' ELSE 'y' END",
         "SELECT CAST(123 AS TEXT), CAST('3.5' AS REAL), CAST(1 AS BLOB)",
         "SELECT coalesce(NULL, NULL, 7)",
         "SELECT nullif(a, b), ifnull(a, 0)",
         "SELECT json_extract(doc, '$.items[0].name')",
         "SELECT doc ->> '$.a' || ':' || (doc ->> '$.b')",
         "SELECT a FROM t WHERE a IS NOT NULL AND b IS NULL",
         "SELECT a FROM t WHERE a BETWEEN 10 AND 20 AND b NOT BETWEEN 1 AND 5",
         "SELECT a FROM t WHERE a IN (1, 2, 3) OR b NOT IN ('x', 'y')",
         "SELECT a FROM t WHERE name LIKE 'a_c%' ESCAPE '!'",
         "SELECT a FROM t WHERE path GLOB '/usr/*'",
         "SELECT a FROM t WHERE body MATCH '\"exact phrase\" AND prefix*'",
         "SELECT a FROM t WHERE col REGEXP '^[A-Z]+$'",
         "SELECT DISTINCT dept FROM emp ORDER BY dept ASC",
         "SELECT dept, AVG(sal) FROM emp GROUP BY dept HAVING AVG(sal) > 50000",
         "SELECT e.name, d.name FROM emp e INNER JOIN dept d ON e.dept_id = d.id",
         "SELECT * FROM a LEFT JOIN b ON a.id = b.id LEFT JOIN c ON b.id = c.id",
         "SELECT * FROM a CROSS JOIN b CROSS JOIN c",
         "SELECT * FROM t1 NATURAL JOIN t2",
         "SELECT * FROM t1 JOIN t2 USING (a, b)",
         "SELECT * FROM (VALUES (1, 2), (3, 4)) AS v",
         "SELECT * FROM (SELECT 1 AS a UNION ALL SELECT 2) ORDER BY a DESC",
         "SELECT a FROM t ORDER BY a NULLS FIRST",
         "SELECT a FROM t ORDER BY a DESC NULLS LAST LIMIT 5",
         "SELECT x, COUNT(*) OVER (PARTITION BY g) FROM t",
         "SELECT x, RANK() OVER (ORDER BY score DESC) FROM players",
         "SELECT x, DENSE_RANK() OVER (ORDER BY score DESC) FROM players",
         "SELECT x, NTILE(4) OVER (ORDER BY score) FROM players",
         "SELECT x, LAG(v, 1, 0) OVER (ORDER BY id) FROM series",
         "SELECT x, LEAD(v, 2) OVER (PARTITION BY k ORDER BY id) FROM series",
         "SELECT x, FIRST_VALUE(v) OVER (ORDER BY id ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) FROM s",
         "SELECT x, LAST_VALUE(v) OVER (ORDER BY id RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) FROM s",
         "SELECT x, NTH_VALUE(v, 2) OVER (ORDER BY id GROUPS BETWEEN 1 PRECEDING AND 1 FOLLOWING EXCLUDE NO OTHERS) FROM s",
         "WITH a AS (SELECT 1), b AS (SELECT 2) SELECT * FROM a, b",
         "WITH RECURSIVE tree(id, lvl) AS (SELECT id, 0 FROM nodes WHERE parent IS NULL UNION SELECT n.id, t.lvl + 1 FROM nodes n JOIN tree t ON n.parent = t.id) SELECT * FROM tree",
         "INSERT INTO log(msg) VALUES ('started')",
         "INSERT INTO kv VALUES ('k1', X'0102'), ('k2', NULL)",
         "INSERT INTO items(name, price) SELECT title, cost FROM staging WHERE valid = 1",
         "INSERT INTO users(id, email) VALUES (1, 'a@b.c') ON CONFLICT (id) DO UPDATE SET email = excluded.email",
         "UPDATE accounts SET balance = balance - 100 WHERE id = 1",
         "UPDATE accounts SET balance = balance + 100 WHERE id = 2 RETURNING balance",
         "DELETE FROM sessions WHERE expires_at < 1000",
         "CREATE TABLE t_all (c1 INT, c2 REAL, c3 TEXT, c4 BLOB, c5 NUMERIC)",
         "CREATE TABLE t_fk (id INTEGER PRIMARY KEY, p INT, FOREIGN KEY (p) REFERENCES parents(id) ON DELETE CASCADE)",
         "CREATE TABLE t_uq (a INT, b INT, UNIQUE (a, b) ON CONFLICT FAIL)",
         "CREATE INDEX idx_expr ON t ((lower(name)), created_at DESC)",
         "CREATE INDEX idx_partial ON orders (customer_id) WHERE status = 'open'",
         "CREATE VIEW active_users AS SELECT id, name FROM users WHERE active = 1",
         "CREATE TRIGGER audit_ins AFTER INSERT ON items BEGIN INSERT INTO audit(op, item_id) VALUES ('I', NEW.id); END",
         "ALTER TABLE items RENAME COLUMN price TO unit_price",
         "ALTER TABLE items ADD COLUMN sku TEXT",
         "DROP TABLE IF EXISTS staging",
         "PRAGMA integrity_check",
         "PRAGMA quick_check(10)",
         "PRAGMA wal_checkpoint(TRUNCATE)",
         "PRAGMA foreign_key_check(orders)"]
    in
      checkBatch ("corpus", stmts)
    end

  fun testAstStructure () =
    let
      (* Sequential parameter numbering across ?, ?NNN, :name, @name, $name *)
      val pStmt = SqliteSql.parseOne "SELECT ?3, ?, ?, :named, @at, $dollar, ?1, ?"
      val expectedParamsOk =
        case pStmt of
          SqliteSql.SSelect (SqliteSql.SelectStmt {head = SqliteSql.SelectCore {columns, ...}, ...}) =>
            listEq resColEq
              (columns,
               [SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamNumbered 3), NONE),
                SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamAnon 4), NONE),
                SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamAnon 5), NONE),
                SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamNamed ":named"), NONE),
                SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamNamed "@at"), NONE),
                SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamNamed "$dollar"), NONE),
                SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamNumbered 1), NONE),
                SqliteSql.ResExpr (SqliteSql.EParam (SqliteSql.ParamAnon 6), NONE)])
        | _ => false

      (* Operator precedence: a + b * c -> a + (b * c) *)
      val precExpr = SqliteSql.parseExpr "a + b * c"
      val precOk =
        exprEq
          (precExpr,
           SqliteSql.EBinary
             (SqliteSql.OpAdd,
              SqliteSql.EColumn {schema = NONE, table = NONE, column = "a"},
              SqliteSql.EBinary
                (SqliteSql.OpMul,
                 SqliteSql.EColumn {schema = NONE, table = NONE, column = "b"},
                 SqliteSql.EColumn {schema = NONE, table = NONE, column = "c"})))

      (* LIMIT offset, count ordering *)
      val limStmt = SqliteSql.parseOne "SELECT 1 LIMIT 20, 10"
      val limOk =
        case limStmt of
          SqliteSql.SSelect (SqliteSql.SelectStmt {limit = SOME {count, offset = SOME off}, ...}) =>
            exprEq (count, SqliteSql.ELiteral (SqliteValue.Int 10))
            andalso exprEq (off, SqliteSql.ELiteral (SqliteValue.Int 20))
        | _ => false

      (* Int64 boundary: -9223372036854775808 is Int64.minInt, +9223372036854775808 is Real *)
      val minInt64Val : Int64.int =
        case Int64.minInt of
          SOME v => v
        | NONE => ~9223372036854775808 : Int64.int
      val minIntExpr = SqliteSql.parseExpr "-9223372036854775808"
      val overIntExpr = SqliteSql.parseExpr "9223372036854775808"
      val intBoundaryOk =
        exprEq (minIntExpr, SqliteSql.ELiteral (SqliteValue.Int minInt64Val))
        andalso (case overIntExpr of
                   SqliteSql.ELiteral (SqliteValue.Real r) => Real.isFinite r andalso r > 9.0e18
                 | _ => false)

      (* Pretty rendering at narrow width *)
      val doc = SqliteSql.prettyStmt (SqliteSql.parseOne "SELECT a, b, c FROM my_table WHERE a = 1 AND b = 2")
      val renderedNarrow = Pretty.render 30 doc
      val renderedWide = SqliteSql.formatStmt (SqliteSql.parseOne "SELECT a, b, c FROM my_table WHERE a = 1 AND b = 2")
      val prettyOk =
        stmtEq (SqliteSql.parseOne renderedNarrow, SqliteSql.parseOne renderedWide)
        andalso String.isSubstring "\n" renderedNarrow
      val quoteOk =
        SqliteSql.quoteIdent "users" = "\"users\""
        andalso SqliteSql.quoteIdent "" = "\"\""
        andalso SqliteSql.quoteIdent "a\"b" = "\"a\"\"b\""
        andalso SqliteSql.quoteIdent "my table; DROP TABLE x" = "\"my table; DROP TABLE x\""
    in
      check ("bind parameter numbering", expectedParamsOk);
      check ("operator precedence", precOk);
      check ("LIMIT offset, count swap", limOk);
      check ("Int64 minInt vs Real promotion", intBoundaryOk);
      check ("Pretty narrow width round-trip", prettyOk);
      check ("SqliteSql.quoteIdent escaping", quoteOk)
    end

  fun checkErrorAt (label : string, expectedLine : int, expectedCol : int, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle SqliteSql.ParseError {line, col, ...} =>
          line = expectedLine andalso col = expectedCol
    in
      check (label, ok)
    end

  fun testParseErrors () =
    let
      fun nestedExpr (depth : int) : string =
        let
          fun wrap (0, acc) = acc
            | wrap (k, acc) = wrap (k - 1, "(" ^ acc ^ ")")
        in
          wrap (depth, "1")
        end
      fun chainAdd (count : int) : string =
        let
          fun go (0, acc) = String.concat (List.rev acc)
            | go (k, acc) = go (k - 1, " + 1" :: acc)
        in
          "1" ^ go (count, [])
        end
      val depth999Ok =
        (ignore (SqliteSql.parseExpr (nestedExpr 999)); true)
        handle SqliteSql.ParseError _ => false
      val chain999Ok =
        (ignore (SqliteSql.parseExpr (chainAdd 999)); true)
        handle SqliteSql.ParseError _ => false
    in
      checkErrorAt ("unterminated string line 2 col 8", 2, 8,
        fn () => SqliteSql.parse "SELECT 1;\nSELECT 'unclosed");
      checkErrorAt ("unterminated double-quoted ident", 1, 8,
        fn () => SqliteSql.parse "SELECT \"oops");
      checkErrorAt ("unterminated bracket ident", 1, 8,
        fn () => SqliteSql.parse "SELECT [oops");
      checkErrorAt ("odd hex blob literal", 1, 8,
        fn () => SqliteSql.parse "SELECT X'abc'");
      checkErrorAt ("invalid hex char in blob", 1, 11,
        fn () => SqliteSql.parse "SELECT X'0g'");
      checkErrorAt ("malformed exponent", 1, 8,
        fn () => SqliteSql.parse "SELECT 1e+");
      checkErrorAt ("invalid number trailer", 1, 11,
        fn () => SqliteSql.parse "SELECT 123abc");
      checkErrorAt ("hex integer too big", 1, 8,
        fn () => SqliteSql.parse "SELECT 0x10000000000000000");
      checkErrorAt ("parameter index ?0 rejected", 1, 8,
        fn () => SqliteSql.parse "SELECT ?0");
      checkErrorAt ("empty named parameter :", 1, 8,
        fn () => SqliteSql.parse "SELECT :");
      checkErrorAt ("unexpected token line 3 col 3", 3, 3,
        fn () => SqliteSql.parse "SELECT 1\nFROM\n  );");
      checkErrorAt ("parseOne rejects empty input", 1, 1,
        fn () => SqliteSql.parseOne "   ;  ");
      checkErrorAt ("parseOne rejects multiple statements", 1, 1,
        fn () => SqliteSql.parseOne "SELECT 1; SELECT 2");
      checkErrorAt ("parseExpr rejects trailing tokens", 1, 7,
        fn () => SqliteSql.parseExpr "1 + 2 3");
      check ("nested parens 999 allowed at default maxExprDepth 1000", depth999Ok);
      check ("chained additions 999 allowed at default maxExprDepth 1000", chain999Ok);
      Expect.raises ("maxExprDepth exceeded by nested parens",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parseExpr (nestedExpr 1005));
      Expect.raises ("maxExprDepth exceeded by SELECT nested parens",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parseOne ("SELECT " ^ nestedExpr 1005));
      Expect.raises ("maxExprDepth exceeded by chained additions",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parseExpr (chainAdd 1005))
    end

  fun testAuditRegressions () =
    let
      fun repeatStr (s : string, n : int) : string =
        let
          fun go (0, acc) = String.concat acc
            | go (k, acc) = go (k - 1, s :: acc)
        in
          go (n, [])
        end
      val explainBomb = repeatStr ("EXPLAIN ", 1005) ^ "SELECT 1"
      val nestedCteBomb =
        let
          fun wrap (0, inner) = inner
            | wrap (k, inner) = wrap (k - 1, "WITH a AS (" ^ inner ^ ") SELECT * FROM a")
        in
          wrap (1005, "SELECT 1")
        end
      val giantIntSql = "SELECT " ^ repeatStr ("9", 5000)
      val giantIntOk =
        case SqliteSql.parseOne giantIntSql of
          SqliteSql.SSelect (SqliteSql.SelectStmt
            {head = SqliteSql.SelectCore
              {columns = [SqliteSql.ResExpr (SqliteSql.ELiteral (SqliteValue.Real _), NONE)], ...}, ...}) => true
        | _ => false

      (* IS NULL / IS NOT NULL binds at comparison precedence (lower than + and ||) *)
      val isNullAdd = SqliteSql.parseExpr "1 IS NULL + 1"
      val isNullAddOk =
        case isNullAdd of
          SqliteSql.EBinary (SqliteSql.OpIs,
            SqliteSql.ELiteral (SqliteValue.Int 1),
            SqliteSql.EBinary (SqliteSql.OpAdd,
              SqliteSql.ELiteral SqliteValue.Null,
              SqliteSql.ELiteral (SqliteValue.Int 1))) => true
        | _ => false
      val isNotNullAdd = SqliteSql.parseExpr "1 IS NOT NULL + 1"
      val isNotNullAddOk =
        case isNotNullAdd of
          SqliteSql.EBinary (SqliteSql.OpIsNot,
            SqliteSql.ELiteral (SqliteValue.Int 1),
            SqliteSql.EBinary (SqliteSql.OpAdd,
              SqliteSql.ELiteral SqliteValue.Null,
              SqliteSql.ELiteral (SqliteValue.Int 1))) => true
        | _ => false
      val isNullConcat = SqliteSql.parseExpr "1 IS NULL || 'a'"
      val isNullConcatOk =
        case isNullConcat of
          SqliteSql.EBinary (SqliteSql.OpIs,
            SqliteSql.ELiteral (SqliteValue.Int 1),
            SqliteSql.EBinary (SqliteSql.OpConcat,
              SqliteSql.ELiteral SqliteValue.Null,
              SqliteSql.ELiteral (SqliteValue.Text "a"))) => true
        | _ => false

      (* BETWEEN low bound permits comparison and NOT expressions *)
      val betweenCmpOk =
        case SqliteSql.parseExpr "1 BETWEEN 0 = 0 AND 2" of
          SqliteSql.EBetween {low = SqliteSql.EBinary (SqliteSql.OpEq, _, _), ...} => true
        | _ => false
      val betweenNotOk =
        case SqliteSql.parseExpr "1 BETWEEN NOT 0 AND 2" of
          SqliteSql.EBetween {low = SqliteSql.EUnary (SqliteSql.OpNot, _), ...} => true
        | _ => false

      (* count(ALL x) accepted *)
      val countAllOk =
        case SqliteSql.parseExpr "count(ALL x)" of
          SqliteSql.ECall {name, distinct = false, args = [_], ...} =>
            String.map Char.toLower name = "count"
        | _ => false

      (* Pretty-printing negated -0.0 must not emit SQL line comment '--0.0' *)
      val negNegZeroStr =
        Pretty.render 80
          (SqliteSql.prettyExpr
            (SqliteSql.EUnary (SqliteSql.OpNeg, SqliteSql.ELiteral (SqliteValue.Real ~0.0))))
      val negNegZeroOk =
        not (String.isPrefix "--" negNegZeroStr) andalso
        (ignore (SqliteSql.parseExpr negNegZeroStr); true)
    in
      Expect.raises ("huge bind param ?999... raises ParseError not Overflow",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse "SELECT ?9999999999999999999999999");
      Expect.raises ("anon ? past ?32766 raises ParseError",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse "SELECT ?32766, ?");
      Expect.raises ("chained EXPLAIN depth bomb rejected",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse explainBomb);
      Expect.raises ("nested WITH CTE depth bomb rejected",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse nestedCteBomb);
      check ("5000-digit integer literal parses to Real quickly", giantIntOk);
      Expect.raises ("-0x8000000000000000 rejected in expr",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse "SELECT -0x8000000000000000");
      Expect.raises ("-0x8000000000000000 rejected in PRAGMA",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse "PRAGMA user_version = -0x8000000000000000");
      check ("1 IS NULL + 1 parses as 1 IS (NULL + 1)", isNullAddOk);
      check ("1 IS NOT NULL + 1 parses as 1 IS NOT (NULL + 1)", isNotNullAddOk);
      check ("1 IS NULL || 'a' parses as 1 IS (NULL || 'a')", isNullConcatOk);
      check ("1 BETWEEN 0 = 0 AND 2 parses", betweenCmpOk);
      check ("1 BETWEEN NOT 0 AND 2 parses", betweenNotOk);
      check ("count(ALL x) parses", countAllOk);
      Expect.raises ("CREATE TEMP INDEX rejected",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse "CREATE TEMP INDEX idx ON t(a)");
      Expect.raises ("table options missing comma rejected",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse "CREATE TABLE t (a INT PRIMARY KEY) WITHOUT ROWID STRICT");
      Expect.raises ("table options trailing comma rejected",
        fn SqliteSql.ParseError _ => true | _ => false,
        fn () => SqliteSql.parse "CREATE TABLE t (a INT PRIMARY KEY) WITHOUT ROWID,");
      check ("formatExpr -(~0.0) avoids '--' comment and re-parses", negNegZeroOk)
    end

  val tests =
    Test.describe "sqlite-sql"
      [Test.it "lexer-literals-and-comments" testLexerAndLiterals,
       Test.it "expressions-and-precedence" testExpressions,
       Test.it "select-queries" testSelectQueries,
       Test.it "dml-statements" testDmlStatements,
       Test.it "ddl-statements" testDdlStatements,
       Test.it "transactions-pragmas-admin" testTxAdminAndPragmas,
       Test.it "more-corpus-statements" testMoreCorpusStatements,
       Test.it "ast-structure-and-params" testAstStructure,
       Test.it "parse-errors-and-depth" testParseErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SqliteSqlMain = Main (struct val name = "sqlite-sql" val tests = SqliteSqlTest.tests end)
val () = SqliteSqlMain.main ()
