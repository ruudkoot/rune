(* V8Opt: Lazy relational-algebra optimizer for V8:
   1. Filter & map/project/limit fusion
   2. Predicate splitting & pushdown (splitting SQL predicates from SML closures)
   3. Full SqliteScan SQL pushdown (WHERE, JOIN across residual filters, PROJECT,
      GROUP BY, ORDER BY, LIMIT, DISTINCT)
   4. Top-down projection pruning down to Scan and SqliteScan
   5. Join strategy & build-side selection + Pretty.doc explain (Pure SML '97). *)
structure V8Opt =
struct
  fun memStr (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun unionStrs (a : string list, b : string list) : string list =
    let
      fun add (x, (seen, acc)) =
        if StringSet.member (seen, x) then (seen, acc)
        else (StringSet.add (seen, x), x :: acc)
      val (s1, acc1) = List.foldl add (StringSet.empty, []) a
      val (_, acc2) = List.foldl add (s1, acc1) b
    in
      List.rev acc2
    end

  fun diffStrs (a : string list, b : string list) : string list =
    List.filter (fn x => not (memStr (x, b))) a

  fun isNone opt = not (Option.isSome opt)

  val nextDbTagId = ref 0

  fun sameSqliteDb (l : V8Plan.sqlite_scan, r : V8Plan.sqlite_scan) : bool =
    let
      val sameTracker =
        case (#tracker l, #tracker r) of
          (SOME t1, SOME t2) => t1 = t2
        | _ => false
    in
      if sameTracker then true
      else
        let
          fun dbMainPath db =
            case Sqlite.query (db, "PRAGMA database_list", []) of
              row :: _ =>
                (case Sqlite.columnValues row of
                   _ :: _ :: SqliteValue.Text p :: _ => p
                 | _ => "")
            | [] => ""
          val p1 = dbMainPath (#db l)
          val p2 = dbMainPath (#db r)
        in
          if String.size p1 > 0 andalso p1 = p2 then true
          else
            let
              fun readTag db =
                (case Sqlite.query (db, "SELECT tag FROM temp._v8_conn_tag LIMIT 1", []) of
                   row :: _ =>
                     (case Sqlite.columnValues row of
                        SqliteValue.Text t :: _ => SOME t
                      | _ => NONE)
                 | [] => NONE)
                handle Sqlite.SqliteError _ => NONE
              fun ensureTag db =
                case readTag db of
                  SOME t => SOME t
                | NONE =>
                    let
                      val id = !nextDbTagId + 1
                      val _ = nextDbTagId := id
                      val t = "v8db_" ^ Int.toString id
                    in
                      (Sqlite.exec (db, "CREATE TEMP TABLE IF NOT EXISTS _v8_conn_tag (tag TEXT); " ^
                                        "INSERT INTO temp._v8_conn_tag VALUES ('" ^ t ^ "');");
                       SOME t)
                      handle Sqlite.SqliteError _ => NONE
                    end
            in
              case (ensureTag (#db l), readTag (#db r)) of
                (SOME t1, SOME t2) => t1 = t2
              | _ => false
            end
        end
    end

  (* ---- 1. Filter, Project, WithCols & Limit Fusion ---- *)

  fun fuse (p : V8Plan.plan) : V8Plan.plan =
    case p of
      V8Plan.Scan _ => p
    | V8Plan.SqliteScan _ => p
    | V8Plan.Filter (inp, e) =>
        (case fuse inp of
           V8Plan.Filter (gchild, e1) =>
             V8Plan.Filter (gchild, V8Expr.andb (e1, e))
         | child' =>
             (case V8Expr.astOf e of
                V8Expr.ALit (V8Expr.LBool true) => child'
              | _ => V8Plan.Filter (child', e)))
    | V8Plan.Project (inp, projs) =>
        (case fuse inp of
           V8Plan.Project (gchild, p1s) =>
             let
               val noUdf = List.all (fn it => not (V8Expr.astContainsUdf (#ast it))) p1s
             in
               if not noUdf then V8Plan.Project (V8Plan.Project (gchild, p1s), projs)
               else
                 let
                   fun lookupP s =
                     case List.find (fn it => #outName it = s) p1s of
                       SOME it => SOME (#ast it)
                     | NONE => NONE
                   val projs' = List.map (V8Plan.substProjItem lookupP) projs
                 in
                   V8Plan.Project (gchild, projs')
                 end
             end
         | child' => V8Plan.Project (child', projs))
    | V8Plan.WithCols (inp, defs) =>
        (case fuse inp of
           V8Plan.WithCols (gchild, d1s) =>
             let
               val noUdf = List.all (fn it => not (V8Expr.astContainsUdf (#ast it))) d1s
             in
               if not noUdf then V8Plan.WithCols (V8Plan.WithCols (gchild, d1s), defs)
               else
                 let
                   fun lookupD s =
                     case List.find (fn it => #outName it = s) d1s of
                       SOME it => SOME (#ast it)
                     | NONE => NONE
                   val defs' = List.map (V8Plan.substProjItem lookupD) defs
                   val overridden = List.map #outName defs'
                   val keptD1 = List.filter (fn it => not (memStr (#outName it, overridden))) d1s
                 in
                   V8Plan.WithCols (gchild, keptD1 @ defs')
                 end
             end
         | child' => V8Plan.WithCols (child', defs))
    | V8Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        V8Plan.Join {
          left = fuse left, right = fuse right,
          leftOn = leftOn, rightOn = rightOn,
          how = how, suffix = suffix, strategy = strategy
        }
    | V8Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        V8Plan.GroupBy {input = fuse input, keys = keys, aggs = aggs, maintainOrder = maintainOrder}
    | V8Plan.Sort {input, keys} =>
        V8Plan.Sort {input = fuse input, keys = keys}
    | V8Plan.Window {input, partitionBy, orderBy, specs} =>
        V8Plan.Window {input = fuse input, partitionBy = partitionBy, orderBy = orderBy, specs = specs}
    | V8Plan.Limit {input, offset, len} =>
        (case fuse input of
           V8Plan.Limit {input = gchild, offset = o1, len = l1} =>
             let
               val off' = o1 + offset
               val rem = Int.max (0, l1 - offset)
               val len' = Int.min (len, rem)
             in
               V8Plan.Limit {input = gchild, offset = off', len = len'}
             end
         | child' => V8Plan.Limit {input = child', offset = offset, len = len})
    | V8Plan.Union {left, right, all} =>
        V8Plan.Union {left = fuse left, right = fuse right, all = all}
    | V8Plan.Distinct {input, subset, keepFirst} =>
        V8Plan.Distinct {input = fuse input, subset = subset, keepFirst = keepFirst}
    | V8Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V8Plan.AsofJoin {
          left = fuse left, right = fuse right, by = by,
          leftOn = leftOn, rightOn = rightOn, direction = direction,
          tolerance = tolerance, suffix = suffix
        }
    | V8Plan.Explode {input, col, outer} =>
        V8Plan.Explode {input = fuse input, col = col, outer = outer}
    | V8Plan.Pivot {input, index, columns, values, agg} =>
        V8Plan.Pivot {input = fuse input, index = index, columns = columns, values = values, agg = agg}
    | V8Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V8Plan.Melt {
          input = fuse input, idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  (* ---- 2. Predicate Pushdown ---- *)

  fun wrapFilter (p : V8Plan.plan, cs : bool V8Expr.expr list) : V8Plan.plan =
    case cs of
      [] => p
    | _ => V8Plan.Filter (p, V8Expr.combineConjuncts cs)

  fun pushPredsDown (cs : bool V8Expr.expr list) (p : V8Plan.plan) : V8Plan.plan =
    if List.null cs then pushPredicates p
    else
      case p of
        V8Plan.Scan _ => wrapFilter (p, cs)
      | V8Plan.SqliteScan sq =>
          if Option.isSome (#limit sq) orelse Option.isSome (#offset sq) orelse
             Option.isSome (#groupBy sq) orelse (#distinct sq) then
            wrapFilter (p, cs)
          else
            let
              val (sqlCs, smlCs) = List.partition V8Expr.isSqlTranslatable cs
              val (pushAsts, residual) =
                case #selectCols sq of
                  NONE => (List.map V8Expr.astOf sqlCs, smlCs)
                | SOME projs =>
                    let
                      fun lookupProj s =
                        case List.find (fn (n, _) => n = s) projs of
                          SOME (_, a) => SOME a
                        | NONE => NONE
                      val canSubst = List.all (fn (_, a) => V8Expr.astIsSqlTranslatable a) projs
                    in
                      if canSubst then
                        (List.map (fn e => V8Expr.substAst lookupProj (V8Expr.astOf e)) sqlCs, smlCs)
                      else
                        ([], cs)
                    end
              val sq' : V8Plan.sqlite_scan = {
                db = #db sq,
                table = #table sq,
                alias = #alias sq,
                schema = #schema sq,
                tracker = #tracker sq,
                colSql = #colSql sq,
                selectCols = #selectCols sq,
                wherePreds = #wherePreds sq @ pushAsts,
                joins = #joins sq,
                groupBy = #groupBy sq,
                aggs = #aggs sq,
                orderBy = #orderBy sq,
                limit = #limit sq,
                offset = #offset sq,
                distinct = #distinct sq,
                rejectNaN = #rejectNaN sq
              }
            in
              wrapFilter (V8Plan.SqliteScan sq', residual)
            end
      | V8Plan.Filter (inp, e) =>
          pushPredsDown (V8Expr.splitConjuncts e @ cs) inp
      | V8Plan.Sort {input, keys} =>
          V8Plan.Sort {input = pushPredsDown cs input, keys = keys}
      | V8Plan.Project (inp, projs) =>
          let
            fun lookupProj s =
              case List.find (fn it => #outName it = s andalso not (V8Expr.astContainsUdf (#ast it))) projs of
                SOME it => SOME (#ast it)
              | NONE => NONE
            fun canPush e =
              List.all (fn c =>
                case List.find (fn it => #outName it = c) projs of
                  SOME it => not (V8Expr.astContainsUdf (#ast it))
                | NONE => false) (V8Expr.deps e)
            val (pushable, keepAbove) = List.partition canPush cs
            val pushedExprs = List.map (V8Expr.substExpr lookupProj) pushable
            val inp' = pushPredsDown pushedExprs inp
          in
            wrapFilter (V8Plan.Project (inp', projs), keepAbove)
          end
      | V8Plan.WithCols (inp, defs) =>
          let
            val defNames = List.map #outName defs
            fun indep e = List.all (fn c => not (memStr (c, defNames))) (V8Expr.deps e)
            val (indepCs, depCs) = List.partition indep cs
            fun canSubstDep e =
              List.all (fn c =>
                case List.find (fn it => #outName it = c) defs of
                  SOME it => not (V8Expr.astContainsUdf (#ast it))
                | NONE => true) (V8Expr.deps e)
            fun lookupDef s =
              case List.find (fn it => #outName it = s) defs of
                SOME it => SOME (#ast it)
              | NONE => NONE
            val (substable, stayAbove) = List.partition canSubstDep depCs
            val subCs = List.map (V8Expr.substExpr lookupDef) substable
            val inp' = pushPredsDown (indepCs @ subCs) inp
          in
            wrapFilter (V8Plan.WithCols (inp', defs), stayAbove)
          end
      | V8Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
          let
            val sl = List.map #1 (V8Plan.inferSchema left)
            val srRaw = List.map #1 (V8Plan.inferSchema right)
            val rightOutToRaw =
              case how of
                V8Plan.Semi => []
              | V8Plan.Anti => []
              | _ =>
                  List.mapPartial (fn rn =>
                    if (how = V8Plan.Inner orelse how = V8Plan.Left orelse how = V8Plan.Right)
                       andalso memStr (rn, rightOn) andalso memStr (rn, sl) then NONE
                    else
                      let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                      in SOME (outN, rn) end) srRaw
            val rightOutNames = List.map #1 rightOutToRaw
            fun onlyLeft e =
              List.all (fn c => memStr (c, sl) andalso not (memStr (c, rightOutNames))) (V8Expr.deps e)
            fun onlyRight e =
              List.all (fn c => memStr (c, rightOutNames) andalso not (memStr (c, sl))) (V8Expr.deps e)
            val (lCs, rCs, topCs) =
              case how of
                V8Plan.Inner =>
                  let val (lOnly, rest1) = List.partition onlyLeft cs
                      val (rOnly, both) = List.partition onlyRight rest1
                  in (lOnly, List.map (V8Expr.renameExpr rightOutToRaw) rOnly, both) end
              | V8Plan.Cross =>
                  let val (lOnly, rest1) = List.partition onlyLeft cs
                      val (rOnly, both) = List.partition onlyRight rest1
                  in (lOnly, List.map (V8Expr.renameExpr rightOutToRaw) rOnly, both) end
              | V8Plan.Left =>
                  let val (lOnly, rest1) = List.partition onlyLeft cs
                  in (lOnly, [], rest1) end
              | V8Plan.Right =>
                  let val (rOnly, rest1) = List.partition onlyRight cs
                  in ([], List.map (V8Expr.renameExpr rightOutToRaw) rOnly, rest1) end
              | V8Plan.Semi => (cs, [], [])
              | V8Plan.Anti => (cs, [], [])
              | V8Plan.Full => ([], [], cs)
            val left' = pushPredsDown lCs left
            val right' = pushPredsDown rCs right
          in
            wrapFilter (V8Plan.Join {
              left = left', right = right',
              leftOn = leftOn, rightOn = rightOn,
              how = how, suffix = suffix, strategy = strategy
            }, topCs)
          end
      | V8Plan.GroupBy {input, keys, aggs, maintainOrder} =>
          let
            fun onlyKeys e = List.all (fn c => memStr (c, keys)) (V8Expr.deps e)
            val (keyCs, aggCs) = List.partition onlyKeys cs
          in
            wrapFilter (V8Plan.GroupBy {
              input = pushPredsDown keyCs input,
              keys = keys, aggs = aggs, maintainOrder = maintainOrder
            }, aggCs)
          end
      | V8Plan.Window {input, partitionBy, orderBy, specs} =>
          let
            fun onlyPart e = List.all (fn c => memStr (c, partitionBy)) (V8Expr.deps e)
            val (partCs, winCs) = List.partition onlyPart cs
          in
            wrapFilter (V8Plan.Window {
              input = pushPredsDown partCs input,
              partitionBy = partitionBy, orderBy = orderBy, specs = specs
            }, winCs)
          end
      | V8Plan.Union {left, right, all} =>
          V8Plan.Union {left = pushPredsDown cs left, right = pushPredsDown cs right, all = all}
      | V8Plan.Distinct {input, subset, keepFirst} =>
          (case subset of
             NONE =>
               V8Plan.Distinct {input = pushPredsDown cs input, subset = NONE, keepFirst = keepFirst}
           | SOME ks =>
               let
                 fun onlyKs e = List.all (fn c => memStr (c, ks)) (V8Expr.deps e)
                 val (kCs, restCs) = List.partition onlyKs cs
               in
                 wrapFilter (V8Plan.Distinct {
                   input = pushPredsDown kCs input, subset = SOME ks, keepFirst = keepFirst
                 }, restCs)
               end)
      | V8Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
          let
            val sl = List.map #1 (V8Plan.inferSchema left)
            val sr = List.map #1 (V8Plan.inferSchema right)
            val rightOutNames = List.map (fn rn => if memStr (rn, sl) then rn ^ suffix else rn) sr
            fun onlyLeft e =
              List.all (fn c => memStr (c, sl) andalso not (memStr (c, rightOutNames))) (V8Expr.deps e)
            val (lCs, topCs) = List.partition onlyLeft cs
          in
            wrapFilter (V8Plan.AsofJoin {
              left = pushPredsDown lCs left, right = pushPredicates right,
              by = by, leftOn = leftOn, rightOn = rightOn,
              direction = direction, tolerance = tolerance, suffix = suffix
            }, topCs)
          end
      | _ => wrapFilter (pushPredicates p, cs)

  and pushPredicates (p : V8Plan.plan) : V8Plan.plan =
    case p of
      V8Plan.Scan _ => p
    | V8Plan.SqliteScan _ => p
    | V8Plan.Filter (inp, e) => pushPredsDown (V8Expr.splitConjuncts e) inp
    | V8Plan.Project (inp, projs) => V8Plan.Project (pushPredicates inp, projs)
    | V8Plan.WithCols (inp, defs) => V8Plan.WithCols (pushPredicates inp, defs)
    | V8Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        V8Plan.Join {
          left = pushPredicates left, right = pushPredicates right,
          leftOn = leftOn, rightOn = rightOn,
          how = how, suffix = suffix, strategy = strategy
        }
    | V8Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        V8Plan.GroupBy {input = pushPredicates input, keys = keys, aggs = aggs, maintainOrder = maintainOrder}
    | V8Plan.Sort {input, keys} => V8Plan.Sort {input = pushPredicates input, keys = keys}
    | V8Plan.Window {input, partitionBy, orderBy, specs} =>
        V8Plan.Window {input = pushPredicates input, partitionBy = partitionBy, orderBy = orderBy, specs = specs}
    | V8Plan.Limit {input, offset, len} =>
        V8Plan.Limit {input = pushPredicates input, offset = offset, len = len}
    | V8Plan.Union {left, right, all} =>
        V8Plan.Union {left = pushPredicates left, right = pushPredicates right, all = all}
    | V8Plan.Distinct {input, subset, keepFirst} =>
        V8Plan.Distinct {input = pushPredicates input, subset = subset, keepFirst = keepFirst}
    | V8Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V8Plan.AsofJoin {
          left = pushPredicates left, right = pushPredicates right,
          by = by, leftOn = leftOn, rightOn = rightOn,
          direction = direction, tolerance = tolerance, suffix = suffix
        }
    | V8Plan.Explode {input, col, outer} => V8Plan.Explode {input = pushPredicates input, col = col, outer = outer}
    | V8Plan.Pivot {input, index, columns, values, agg} =>
        V8Plan.Pivot {input = pushPredicates input, index = index, columns = columns, values = values, agg = agg}
    | V8Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V8Plan.Melt {
          input = pushPredicates input, idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  (* ---- 3. Full SqliteScan SQL Pushdown (including JOIN across residual Filter) ---- *)

  fun reAliasSqlRef (oldPrefix : string, newPrefix : string) (sqlRef : string) : string =
    let
      val qOld = SqliteBridge.quoteIdent oldPrefix ^ "."
      val qNew = SqliteBridge.quoteIdent newPrefix ^ "."
      val nOld = String.size qOld
    in
      if String.size sqlRef >= nOld andalso String.substring (sqlRef, 0, nOld) = qOld then
        qNew ^ String.extract (sqlRef, nOld, NONE)
      else sqlRef
    end

  fun unwrapSqliteForJoin (allowRes : bool) (p : V8Plan.plan)
                          : (V8Plan.sqlite_scan * bool V8Expr.expr list) option =
    case p of
      V8Plan.SqliteScan sq => SOME (sq, [])
    | V8Plan.Filter (V8Plan.SqliteScan sq, e) =>
        if allowRes then SOME (sq, [e]) else NONE
    | _ => NONE

  fun canMergeSqliteScan (sq : V8Plan.sqlite_scan) : bool =
    isNone (#groupBy sq) andalso
    isNone (#limit sq) andalso
    isNone (#offset sq) andalso
    not (#distinct sq) andalso
    List.null (#orderBy sq) andalso
    isNone (#selectCols sq)

  fun pushToSqlite (underSort : bool) (p : V8Plan.plan) : V8Plan.plan =
    case p of
      V8Plan.Scan _ => p
    | V8Plan.SqliteScan _ => p
    | V8Plan.Filter (inp, e) =>
        (case pushToSqlite false inp of
           V8Plan.SqliteScan sq =>
             pushPredsDown (V8Expr.splitConjuncts e) (V8Plan.SqliteScan sq)
         | V8Plan.Filter (V8Plan.SqliteScan sq, e0) =>
             pushPredsDown (V8Expr.splitConjuncts e0 @ V8Expr.splitConjuncts e) (V8Plan.SqliteScan sq)
         | child' => V8Plan.Filter (child', e))
    | V8Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        let
          val l' = pushToSqlite false left
          val r' = pushToSqlite false right
          val allowL = (how = V8Plan.Inner orelse how = V8Plan.Left)
          val allowR = (how = V8Plan.Inner)
        in
          case (unwrapSqliteForJoin allowL l', unwrapSqliteForJoin allowR r') of
            (SOME (lsq, lRes), SOME (rsq, rRes)) =>
              if (how = V8Plan.Inner orelse how = V8Plan.Left) andalso
                 sameSqliteDb (lsq, rsq) andalso
                 canMergeSqliteScan lsq andalso canMergeSqliteScan rsq andalso
                 List.null (#joins rsq) then
                let
                  val newRightAlias = "t" ^ Int.toString (1 + List.length (#joins lsq))
                  val rColSql' =
                    List.map (fn (n, refS) => (n, reAliasSqlRef (#alias rsq, newRightAlias) refS)) (#colSql rsq)
                  fun lookupSql (m, name) =
                    case List.find (fn (k, _) => k = name) m of
                      SOME (_, refS) => refS
                    | NONE => SqliteBridge.quoteIdent name
                  val onPairs =
                    ListPair.map (fn (ln, rn) =>
                      (lookupSql (#colSql lsq, ln), lookupSql (rColSql', rn)))
                      (leftOn, rightOn)
                  val leftNames = List.map #1 (#schema lsq)
                  val rightRenamePairs =
                    List.mapPartial (fn (rn, rt) =>
                      if memStr (rn, rightOn) andalso memStr (rn, leftNames) then NONE
                      else
                        let val outN = if memStr (rn, leftNames) then rn ^ suffix else rn
                        in SOME (rn, outN, rt) end) (#schema rsq)
                  val rightOutRename = List.map (fn (rn, outN, _) => (rn, outN)) rightRenamePairs
                  val mergedSchema =
                    #schema lsq @ List.map (fn (_, outN, rt) => (outN, rt)) rightRenamePairs
                  val mergedColSql =
                    #colSql lsq @
                    List.map (fn (rn, outN, _) => (outN, lookupSql (rColSql', rn))) rightRenamePairs
                  fun mapRightColName s =
                    case List.find (fn (oldN, _) => oldN = s) rightOutRename of
                      SOME (_, newN) => newN
                    | NONE =>
                        let
                          fun findLeftKey ([], []) = s
                            | findLeftKey (lk :: lks, rk :: rks) =
                                if rk = s then lk else findLeftKey (lks, rks)
                            | findLeftKey _ = s
                        in
                          findLeftKey (leftOn, rightOn)
                        end
                  val renameRightAst =
                    V8Expr.substAst (fn s => SOME (V8Expr.ACol (mapRightColName s, NONE)))
                  val rWhereRenamed = List.map renameRightAst (#wherePreds rsq)
                  val rResRenamed =
                    List.map (V8Expr.renameExpr
                      (List.map (fn (rn, _) => (rn, mapRightColName rn)) (#schema rsq))) rRes
                  val (onExtra, whereOut) =
                    case how of
                      V8Plan.Left =>
                        (List.map (V8Plan.sqlOfAst rColSql') (#wherePreds rsq),
                         #wherePreds lsq)
                    | _ =>
                        ([], #wherePreds lsq @ rWhereRenamed)
                  val joinClause : V8Plan.sqlite_join_clause = {
                    how = how,
                    rightTable = #table rsq,
                    rightAlias = newRightAlias,
                    on = onPairs,
                    onPreds = onExtra
                  }
                  val mergedSq : V8Plan.sqlite_scan = {
                    db = #db lsq,
                    table = #table lsq,
                    alias = #alias lsq,
                    schema = mergedSchema,
                    tracker = case #tracker lsq of SOME _ => #tracker lsq | NONE => #tracker rsq,
                    colSql = mergedColSql,
                    selectCols = NONE,
                    wherePreds = whereOut,
                    joins = #joins lsq @ [joinClause],
                    groupBy = NONE,
                    aggs = [],
                    orderBy = [],
                    limit = NONE,
                    offset = NONE,
                    distinct = false,
                    rejectNaN = #rejectNaN lsq orelse #rejectNaN rsq
                  }
                in
                  wrapFilter (V8Plan.SqliteScan mergedSq, lRes @ rResRenamed)
                end
              else
                V8Plan.Join {
                  left = l', right = r',
                  leftOn = leftOn, rightOn = rightOn,
                  how = how, suffix = suffix, strategy = strategy
                }
          | _ =>
              V8Plan.Join {
                left = l', right = r',
                leftOn = leftOn, rightOn = rightOn,
                how = how, suffix = suffix, strategy = strategy
              }
        end
    | V8Plan.Project (inp, projs) =>
        (case pushToSqlite underSort inp of
           V8Plan.SqliteScan sq =>
             if isNone (#groupBy sq) andalso
                isNone (#limit sq) andalso
                isNone (#offset sq) andalso
                List.null (#orderBy sq) andalso
                List.all (fn it => V8Expr.astIsSqlTranslatable (#ast it)) projs then
               let
                 val projPairs = List.map (fn it => (#outName it, #ast it)) projs
                 val projs' =
                   case #selectCols sq of
                     NONE => projPairs
                   | SOME prev =>
                       let
                         fun lookupPrev s =
                           case List.find (fn (n, _) => n = s) prev of
                             SOME (_, a) => SOME a
                           | NONE => NONE
                       in
                         List.map (fn (n, a) => (n, V8Expr.substAst lookupPrev a)) projPairs
                       end
               in
                 V8Plan.SqliteScan {
                   db = #db sq, table = #table sq, alias = #alias sq,
                   schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                   selectCols = SOME projs',
                   wherePreds = #wherePreds sq, joins = #joins sq,
                   groupBy = #groupBy sq, aggs = #aggs sq,
                   orderBy = #orderBy sq, limit = #limit sq, offset = #offset sq,
                   distinct = #distinct sq, rejectNaN = #rejectNaN sq
                 }
               end
             else V8Plan.Project (V8Plan.SqliteScan sq, projs)
         | child' => V8Plan.Project (child', projs))
    | V8Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        (case pushToSqlite false input of
           V8Plan.SqliteScan sq =>
             let
               val orderSafe = (not maintainOrder) orelse underSort
               val canPush =
                 orderSafe andalso
                 isNone (#groupBy sq) andalso
                 isNone (#limit sq) andalso
                 isNone (#offset sq) andalso
                 not (#distinct sq) andalso
                 List.null (#orderBy sq) andalso
                 List.all V8Expr.Agg.isSqlTranslatableAgg aggs
               val (keysOk, keys', aggs') =
                 case #selectCols sq of
                   NONE => (true, keys, aggs)
                 | SOME prev =>
                     let
                       val allKeysSimple =
                         List.all (fn k =>
                           case List.find (fn (n, _) => n = k) prev of
                             SOME (_, V8Expr.ACol _) => true
                           | _ => false) keys
                       fun lookupPrev s =
                         case List.find (fn (n, _) => n = s) prev of
                           SOME (_, a) => SOME a
                         | NONE => NONE
                       val ks = List.map (fn k =>
                         case lookupPrev k of
                           SOME (V8Expr.ACol (orig, _)) => orig
                         | _ => k) keys
                       val ags = List.map (V8Expr.Agg.mapAggAst (V8Expr.substAst lookupPrev)) aggs
                     in
                       (allKeysSimple, ks, ags)
                     end
             in
               if canPush andalso keysOk then
                 V8Plan.SqliteScan {
                   db = #db sq, table = #table sq, alias = #alias sq,
                   schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                   selectCols = NONE,
                   wherePreds = #wherePreds sq, joins = #joins sq,
                   groupBy = SOME keys', aggs = aggs',
                   orderBy = [], limit = NONE, offset = NONE,
                   distinct = false, rejectNaN = #rejectNaN sq
                 }
               else
                 V8Plan.GroupBy {
                   input = V8Plan.SqliteScan sq,
                   keys = keys, aggs = aggs, maintainOrder = maintainOrder
                 }
             end
         | child' =>
             V8Plan.GroupBy {
               input = child', keys = keys, aggs = aggs, maintainOrder = maintainOrder
             })
    | V8Plan.Sort {input, keys} =>
        (case pushToSqlite true input of
           V8Plan.SqliteScan sq =>
             if isNone (#limit sq) andalso isNone (#offset sq) andalso List.null (#orderBy sq) then
               V8Plan.SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq,
                 wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq,
                 orderBy = keys,
                 limit = #limit sq, offset = #offset sq,
                 distinct = #distinct sq, rejectNaN = #rejectNaN sq
               }
             else V8Plan.Sort {input = V8Plan.SqliteScan sq, keys = keys}
         | child' => V8Plan.Sort {input = child', keys = keys})
    | V8Plan.Limit {input, offset, len} =>
        (case pushToSqlite underSort input of
           V8Plan.SqliteScan sq =>
             if isNone (#limit sq) andalso isNone (#offset sq) then
               V8Plan.SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq,
                 wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq,
                 orderBy = #orderBy sq,
                 limit = SOME len,
                 offset = if offset <= 0 then NONE else SOME offset,
                 distinct = #distinct sq, rejectNaN = #rejectNaN sq
               }
             else V8Plan.Limit {input = V8Plan.SqliteScan sq, offset = offset, len = len}
         | child' => V8Plan.Limit {input = child', offset = offset, len = len})
    | V8Plan.Distinct {input, subset = NONE, keepFirst} =>
        (case pushToSqlite false input of
           V8Plan.SqliteScan sq =>
             if isNone (#limit sq) andalso isNone (#offset sq) andalso isNone (#groupBy sq) then
               V8Plan.SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq,
                 wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq,
                 orderBy = #orderBy sq,
                 limit = #limit sq, offset = #offset sq,
                 distinct = true, rejectNaN = #rejectNaN sq
               }
             else V8Plan.Distinct {input = V8Plan.SqliteScan sq, subset = NONE, keepFirst = keepFirst}
         | child' => V8Plan.Distinct {input = child', subset = NONE, keepFirst = keepFirst})
    | V8Plan.Distinct {input, subset, keepFirst} =>
        V8Plan.Distinct {input = pushToSqlite false input, subset = subset, keepFirst = keepFirst}
    | V8Plan.WithCols (inp, defs) =>
        V8Plan.WithCols (pushToSqlite false inp, defs)
    | V8Plan.Window {input, partitionBy, orderBy, specs} =>
        V8Plan.Window {
          input = pushToSqlite false input,
          partitionBy = partitionBy, orderBy = orderBy, specs = specs
        }
    | V8Plan.Union {left, right, all} =>
        V8Plan.Union {left = pushToSqlite false left, right = pushToSqlite false right, all = all}
    | V8Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V8Plan.AsofJoin {
          left = pushToSqlite false left, right = pushToSqlite false right,
          by = by, leftOn = leftOn, rightOn = rightOn,
          direction = direction, tolerance = tolerance, suffix = suffix
        }
    | V8Plan.Explode {input, col, outer} =>
        V8Plan.Explode {input = pushToSqlite false input, col = col, outer = outer}
    | V8Plan.Pivot {input, index, columns, values, agg} =>
        V8Plan.Pivot {input = pushToSqlite false input, index = index, columns = columns, values = values, agg = agg}
    | V8Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V8Plan.Melt {
          input = pushToSqlite false input, idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  (* ---- 4. Top-Down Projection Pruning ---- *)

  fun prune (neededOpt : string list option) (p : V8Plan.plan) : V8Plan.plan =
    let
      fun allColsOf pl = List.map #1 (V8Plan.inferSchema pl)
      fun keepCols needed allNames = List.filter (fn n => memStr (n, needed)) allNames
    in
      case p of
        V8Plan.Scan (src, oldKeep) =>
          (case neededOpt of
             NONE => V8Plan.Scan (src, oldKeep)
           | SOME needed =>
               let
                 val schemaNames = List.map #1 (#schema src)
                 val baseNames =
                   case oldKeep of
                     NONE => schemaNames
                   | SOME ks => List.filter (fn n => memStr (n, ks)) schemaNames
               in
                 V8Plan.Scan (src, SOME (keepCols needed baseNames))
               end)
      | V8Plan.SqliteScan sq =>
          (case neededOpt of
             NONE => p
           | SOME needed =>
               if Option.isSome (#groupBy sq) orelse (#distinct sq) orelse
                  List.exists (fn sp => not (memStr (#colName sp, needed))) (#orderBy sq) then
                 p
               else
                 let
                   val newSelect =
                     case #selectCols sq of
                       NONE =>
                         let val kept = List.filter (fn (n, _) => memStr (n, needed)) (#schema sq)
                         in SOME (List.map (fn (n, _) => (n, V8Expr.ACol (n, NONE))) kept) end
                     | SOME projs =>
                         SOME (List.filter (fn (n, _) => memStr (n, needed)) projs)
                 in
                   V8Plan.SqliteScan {
                     db = #db sq, table = #table sq, alias = #alias sq,
                     schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                     selectCols = newSelect,
                     wherePreds = #wherePreds sq, joins = #joins sq,
                     groupBy = #groupBy sq, aggs = #aggs sq,
                     orderBy = #orderBy sq, limit = #limit sq, offset = #offset sq,
                     distinct = #distinct sq, rejectNaN = #rejectNaN sq
                   }
                 end)
      | V8Plan.Filter (inp, e) =>
          let
            val inpNeed =
              case neededOpt of
                NONE => NONE
              | SOME needed => SOME (unionStrs (needed, V8Expr.deps e))
          in
            V8Plan.Filter (prune inpNeed inp, e)
          end
      | V8Plan.Project (inp, projs) =>
          let
            val keptProjs =
              case neededOpt of
                NONE => projs
              | SOME needed => List.filter (fn it => memStr (#outName it, needed)) projs
            val req =
              List.foldl (fn (it, acc) => unionStrs (acc, V8Expr.astDeps (#ast it))) [] keptProjs
          in
            V8Plan.Project (prune (SOME req) inp, keptProjs)
          end
      | V8Plan.WithCols (inp, defs) =>
          (case neededOpt of
             NONE =>
               let
                 val allInp = allColsOf inp
                 val defDeps = List.foldl (fn (it, acc) => unionStrs (acc, V8Expr.astDeps (#ast it))) [] defs
               in
                 V8Plan.WithCols (prune (SOME (unionStrs (allInp, defDeps))) inp, defs)
               end
           | SOME needed =>
               let
                 val keptDefs = List.filter (fn it => memStr (#outName it, needed)) defs
                 val keptNames = List.map #outName keptDefs
                 val passthrough = diffStrs (needed, keptNames)
                 val defDeps = List.foldl (fn (it, acc) => unionStrs (acc, V8Expr.astDeps (#ast it))) [] keptDefs
                 val inpNeed = unionStrs (passthrough, defDeps)
                 val inp' = prune (SOME inpNeed) inp
               in
                 if List.null keptDefs then inp'
                 else V8Plan.WithCols (inp', keptDefs)
               end)
      | V8Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
          (case neededOpt of
             NONE =>
               V8Plan.Join {
                 left = prune NONE left, right = prune NONE right,
                 leftOn = leftOn, rightOn = rightOn,
                 how = how, suffix = suffix, strategy = strategy
               }
           | SOME needed =>
               let
                 val sl = allColsOf left
                 val sr = allColsOf right
                 val lUsed = List.filter (fn ln => memStr (ln, needed)) sl
                 val lNeedForSuffix =
                   case how of
                     V8Plan.Semi => []
                   | V8Plan.Anti => []
                   | _ =>
                       List.filter (fn rn =>
                         memStr (rn, sl) andalso
                         not ((how = V8Plan.Inner orelse how = V8Plan.Left orelse how = V8Plan.Right)
                              andalso memStr (rn, rightOn)) andalso
                         memStr (rn ^ suffix, needed)) sr
                 val lNeed = unionStrs (unionStrs (lUsed, leftOn), lNeedForSuffix)
                 val rUsed =
                   case how of
                     V8Plan.Semi => []
                   | V8Plan.Anti => []
                   | _ =>
                       List.mapPartial (fn rn =>
                         if (how = V8Plan.Inner orelse how = V8Plan.Left orelse how = V8Plan.Right)
                            andalso memStr (rn, rightOn) andalso memStr (rn, sl) then
                           if memStr (rn, needed) then SOME rn else NONE
                         else
                           let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                           in if memStr (outN, needed) then SOME rn else NONE end) sr
                 val rNeed = unionStrs (rUsed, rightOn)
               in
                 V8Plan.Join {
                   left = prune (SOME lNeed) left,
                   right = prune (SOME rNeed) right,
                   leftOn = leftOn, rightOn = rightOn,
                   how = how, suffix = suffix, strategy = strategy
                 }
               end)
      | V8Plan.GroupBy {input, keys, aggs, maintainOrder} =>
          let
            val keptAggs =
              case neededOpt of
                NONE => aggs
              | SOME needed => List.filter (fn a => memStr (V8Expr.Agg.outName a, needed)) aggs
            val aggDeps =
              List.foldl (fn (a, acc) => unionStrs (acc, V8Expr.Agg.deps a)) [] keptAggs
            val inpNeed = unionStrs (keys, aggDeps)
          in
            V8Plan.GroupBy {
              input = prune (SOME inpNeed) input,
              keys = keys, aggs = keptAggs, maintainOrder = maintainOrder
            }
          end
      | V8Plan.Sort {input, keys} =>
          let
            val inpNeed =
              case neededOpt of
                NONE => NONE
              | SOME needed => SOME (unionStrs (needed, List.map #colName keys))
          in
            V8Plan.Sort {input = prune inpNeed input, keys = keys}
          end
      | V8Plan.Window {input, partitionBy, orderBy, specs} =>
          let
            val keptSpecs =
              case neededOpt of
                NONE => specs
              | SOME needed => List.filter (fn s => memStr (#outName s, needed)) specs
            val inpNeed =
              case neededOpt of
                NONE => NONE
              | SOME needed =>
                  let
                    val specNames = List.map #outName keptSpecs
                    val passthrough = diffStrs (needed, specNames)
                    val specDeps = List.foldl (fn (s, acc) => unionStrs (acc, #deps s)) [] keptSpecs
                  in
                    SOME (unionStrs (unionStrs (passthrough, partitionBy),
                                     unionStrs (List.map #colName orderBy, specDeps)))
                  end
            val inp' = prune inpNeed input
          in
            if List.null keptSpecs then inp'
            else V8Plan.Window {input = inp', partitionBy = partitionBy, orderBy = orderBy, specs = keptSpecs}
          end
      | V8Plan.Limit {input, offset, len} =>
          V8Plan.Limit {input = prune neededOpt input, offset = offset, len = len}
      | V8Plan.Union {left, right, all} =>
          V8Plan.Union {left = prune neededOpt left, right = prune neededOpt right, all = all}
      | V8Plan.Distinct {input, subset, keepFirst} =>
          let
            val inpNeed =
              case (neededOpt, subset) of
                (NONE, _) => NONE
              | (SOME _, NONE) => NONE
              | (SOME needed, SOME ks) => SOME (unionStrs (needed, ks))
          in
            V8Plan.Distinct {input = prune inpNeed input, subset = subset, keepFirst = keepFirst}
          end
      | V8Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
          (case neededOpt of
             NONE =>
               V8Plan.AsofJoin {
                 left = prune NONE left, right = prune NONE right,
                 by = by, leftOn = leftOn, rightOn = rightOn,
                 direction = direction, tolerance = tolerance, suffix = suffix
               }
           | SOME needed =>
               let
                 val sl = allColsOf left
                 val sr = allColsOf right
                 val lUsed = List.filter (fn ln => memStr (ln, needed)) sl
                 val lNeedForSuffix =
                   List.filter (fn rn =>
                     not (memStr (rn, by) orelse (rn = rightOn andalso memStr (rn, sl)))
                     andalso memStr (rn, sl) andalso memStr (rn ^ suffix, needed)) sr
                 val lNeed = unionStrs (unionStrs (lUsed, leftOn :: by), lNeedForSuffix)
                 val rUsed =
                   List.mapPartial (fn rn =>
                     let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                     in if memStr (outN, needed) then SOME rn else NONE end) sr
                 val rNeed = unionStrs (rUsed, rightOn :: by)
               in
                 V8Plan.AsofJoin {
                   left = prune (SOME lNeed) left, right = prune (SOME rNeed) right,
                   by = by, leftOn = leftOn, rightOn = rightOn,
                   direction = direction, tolerance = tolerance, suffix = suffix
                 }
               end)
      | V8Plan.Explode {input, col, outer} =>
          let
            val inpNeed =
              case neededOpt of NONE => NONE | SOME needed => SOME (unionStrs (needed, [col]))
          in
            V8Plan.Explode {input = prune inpNeed input, col = col, outer = outer}
          end
      | V8Plan.Pivot {input, index, columns, values, agg} =>
          V8Plan.Pivot {
            input = prune (SOME (unionStrs (index, [columns, values]))) input,
            index = index, columns = columns, values = values, agg = agg
          }
      | V8Plan.Melt {input, idVars, valueVars, varName, valueName} =>
          let
            val inpNeed =
              case valueVars of NONE => NONE | SOME vs => SOME (unionStrs (idVars, vs))
          in
            V8Plan.Melt {
              input = prune inpNeed input,
              idVars = idVars, valueVars = valueVars,
              varName = varName, valueName = valueName
            }
          end
    end

  (* ---- 5. Join Strategy Selection & Explain ---- *)

  fun isSortedOn (keys : string list) (p : V8Plan.plan) : bool =
    case p of
      V8Plan.Sort {keys = sks, ...} =>
        let
          fun matchKeys ([], _) = true
            | matchKeys (k :: ks, sp :: sks') =
                k = #colName sp andalso not (#desc sp) andalso matchKeys (ks, sks')
            | matchKeys _ = false
        in
          matchKeys (keys, sks)
        end
    | _ => false

  fun chooseJoin (orderMatters : bool) (p : V8Plan.plan) : V8Plan.plan =
    case p of
      V8Plan.Scan _ => p
    | V8Plan.SqliteScan _ => p
    | V8Plan.Filter (inp, e) => V8Plan.Filter (chooseJoin orderMatters inp, e)
    | V8Plan.Project (inp, projs) => V8Plan.Project (chooseJoin orderMatters inp, projs)
    | V8Plan.WithCols (inp, defs) => V8Plan.WithCols (chooseJoin orderMatters inp, defs)
    | V8Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        let
          val l' = chooseJoin orderMatters left
          val r' = chooseJoin false right
          val strat' =
            case strategy of
              V8Plan.AutoJoin =>
                if how = V8Plan.Cross then V8Plan.CrossJoin
                else if how = V8Plan.Inner andalso
                        isSortedOn leftOn l' andalso isSortedOn rightOn r' then
                  V8Plan.SortMergeJoin
                else
                  (case (V8Plan.estimateRows l', V8Plan.estimateRows r') of
                     (SOME nl, SOME nr) =>
                       if how = V8Plan.Inner andalso nl < nr andalso not orderMatters then
                         V8Plan.HashJoinBuildLeft
                       else if how = V8Plan.Right then
                         V8Plan.HashJoinBuildLeft
                       else
                         V8Plan.HashJoinBuildRight
                   | _ =>
                       if how = V8Plan.Right then V8Plan.HashJoinBuildLeft
                       else V8Plan.HashJoinBuildRight)
            | other => other
        in
          V8Plan.Join {
            left = l', right = r',
            leftOn = leftOn, rightOn = rightOn,
            how = how, suffix = suffix, strategy = strat'
          }
        end
    | V8Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        V8Plan.GroupBy {
          input = chooseJoin maintainOrder input, keys = keys, aggs = aggs, maintainOrder = maintainOrder
        }
    | V8Plan.Sort {input, keys} => V8Plan.Sort {input = chooseJoin false input, keys = keys}
    | V8Plan.Window {input, partitionBy, orderBy, specs} =>
        V8Plan.Window {input = chooseJoin true input, partitionBy = partitionBy, orderBy = orderBy, specs = specs}
    | V8Plan.Limit {input, offset, len} =>
        V8Plan.Limit {input = chooseJoin true input, offset = offset, len = len}
    | V8Plan.Union {left, right, all} =>
        V8Plan.Union {left = chooseJoin all left, right = chooseJoin all right, all = all}
    | V8Plan.Distinct {input, subset, keepFirst} =>
        V8Plan.Distinct {input = chooseJoin keepFirst input, subset = subset, keepFirst = keepFirst}
    | V8Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V8Plan.AsofJoin {
          left = chooseJoin true left, right = chooseJoin false right,
          by = by, leftOn = leftOn, rightOn = rightOn,
          direction = direction, tolerance = tolerance, suffix = suffix
        }
    | V8Plan.Explode {input, col, outer} =>
        V8Plan.Explode {input = chooseJoin orderMatters input, col = col, outer = outer}
    | V8Plan.Pivot {input, index, columns, values, agg} =>
        V8Plan.Pivot {input = chooseJoin false input, index = index, columns = columns, values = values, agg = agg}
    | V8Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V8Plan.Melt {
          input = chooseJoin orderMatters input,
          idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  fun optimize (p : V8Plan.plan) : V8Plan.plan =
    let
      val p1 = fuse p
      val p2 = pushPredicates p1
      val p3 = pushToSqlite false p2
      val p4 = pushPredicates p3
      val p5 = prune NONE p4
      val p6 = fuse p5
      val p7 = chooseJoin true p6
    in
      p7
    end

  fun explain (p : V8Plan.plan) : TableFmt.role Pretty.doc =
    let val optP = optimize p
    in
      Pretty.concat [
        Pretty.annotate (TableFmt.RoleBanner, Pretty.text "=== Logical Plan ==="),
        Pretty.hardline,
        V8Plan.toDoc p,
        Pretty.hardline,
        Pretty.hardline,
        Pretty.annotate (TableFmt.RoleBanner, Pretty.text "=== Optimized Physical Plan ==="),
        Pretty.hardline,
        V8Plan.toDoc optP
      ]
    end

  fun explainStr (p : V8Plan.plan) : string =
    Pretty.render 100 (explain p)
end
