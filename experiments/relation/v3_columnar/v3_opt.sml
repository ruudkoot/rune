(* Lazy relational-algebra query optimizer for V3:
   1. Filter & map fusion
   2. Predicate pushdown (including Join, Project, WithCols, GroupBy, Sort, SqliteScan)
   3. SqliteScan SQL pushdown (WHERE, JOIN, PROJECT, GROUP BY, ORDER BY, LIMIT, DISTINCT)
   4. Top-down projection pruning down to Scan and SqliteScan
   5. Join strategy & build-side selection
   Plus Pretty.doc explain comparing logical vs. optimized physical plans. *)
structure V3Opt =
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

  fun sameSqliteDb (l : V3Plan.sqlite_scan, r : V3Plan.sqlite_scan) : bool =
    case (#tracker l, #tracker r) of
      (SOME t1, SOME t2) => t1 = t2
    | _ =>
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
          String.size p1 > 0 andalso p1 = p2
        end

  (* ---- 1. Filter and Map Fusion ---- *)

  fun fuse (p : V3Plan.plan) : V3Plan.plan =
    case p of
      V3Plan.Scan _ => p
    | V3Plan.SqliteScan _ => p
    | V3Plan.Filter (inp, e) =>
        (case fuse inp of
           V3Plan.Filter (gchild, e1) =>
             V3Plan.Filter (gchild, V3Expr.E.andE (e1, e))
         | child' =>
             (case e of
                V3Expr.Lit (V3Expr.LBool true) => child'
              | _ => V3Plan.Filter (child', e)))
    | V3Plan.Project (inp, projs) =>
        (case fuse inp of
           V3Plan.Project (gchild, p1s) =>
             let
               val noUdf = List.all (fn (_, e) => not (V3Expr.containsUdf e)) p1s
             in
               if not noUdf then V3Plan.Project (V3Plan.Project (gchild, p1s), projs)
               else
                 let
                   fun lookupP s =
                     case List.find (fn (n, _) => n = s) p1s of
                       SOME (_, e) => SOME e
                     | NONE => NONE
                   val projs' =
                     List.map (fn (n, e) => (n, V3Expr.substExpr lookupP e)) projs
                 in
                   V3Plan.Project (gchild, projs')
                 end
             end
         | child' => V3Plan.Project (child', projs))
    | V3Plan.WithCols (inp, defs) =>
        (case fuse inp of
           V3Plan.WithCols (gchild, d1s) =>
             V3Plan.WithCols (gchild, d1s @ defs)
         | child' => V3Plan.WithCols (child', defs))
    | V3Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        V3Plan.Join {
          left = fuse left, right = fuse right,
          leftOn = leftOn, rightOn = rightOn,
          how = how, suffix = suffix, strategy = strategy
        }
    | V3Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        V3Plan.GroupBy {
          input = fuse input, keys = keys, aggs = aggs, maintainOrder = maintainOrder
        }
    | V3Plan.Sort {input, keys, nullsLast} =>
        V3Plan.Sort {input = fuse input, keys = keys, nullsLast = nullsLast}
    | V3Plan.Window {input, partitionBy, orderBy, specs} =>
        V3Plan.Window {
          input = fuse input, partitionBy = partitionBy, orderBy = orderBy, specs = specs
        }
    | V3Plan.Limit {input, offset, len} =>
        (case fuse input of
           V3Plan.Limit {input = gchild, offset = o1, len = l1} =>
             let
               val off' = o1 + offset
               val rem = Int.max (0, l1 - offset)
               val len' = Int.min (len, rem)
             in
               V3Plan.Limit {input = gchild, offset = off', len = len'}
             end
         | child' => V3Plan.Limit {input = child', offset = offset, len = len})
    | V3Plan.Union {left, right, all} =>
        V3Plan.Union {left = fuse left, right = fuse right, all = all}
    | V3Plan.Distinct {input, subset, keepFirst} =>
        V3Plan.Distinct {input = fuse input, subset = subset, keepFirst = keepFirst}
    | V3Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V3Plan.AsofJoin {
          left = fuse left, right = fuse right, by = by,
          leftOn = leftOn, rightOn = rightOn, direction = direction,
          tolerance = tolerance, suffix = suffix
        }
    | V3Plan.Explode {input, col} => V3Plan.Explode {input = fuse input, col = col}
    | V3Plan.Pivot {input, index, columns, values, agg} =>
        V3Plan.Pivot {input = fuse input, index = index, columns = columns, values = values, agg = agg}
    | V3Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V3Plan.Melt {
          input = fuse input, idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  (* ---- 2. Predicate Pushdown ---- *)

  fun wrapFilter (p : V3Plan.plan, cs : V3Expr.expr list) : V3Plan.plan =
    case cs of
      [] => p
    | _ => V3Plan.Filter (p, V3Expr.combineConjuncts cs)

  fun pushPredsDown (cs : V3Expr.expr list) (p : V3Plan.plan) : V3Plan.plan =
    if List.null cs then pushPredicates p
    else
      case p of
        V3Plan.Scan _ => wrapFilter (p, cs)
      | V3Plan.SqliteScan sq =>
          if Option.isSome (#limit sq) orelse Option.isSome (#offset sq) orelse
             Option.isSome (#groupBy sq) orelse (#distinct sq) then
            wrapFilter (p, cs)
          else
            let
              val (sqlCs, smlCs) = List.partition V3Expr.isSqlTranslatable cs
              val (pushable, residual) =
                case #selectCols sq of
                  NONE => (sqlCs, smlCs)
                | SOME projs =>
                    let
                      fun lookupProj s =
                        case List.find (fn (n, _) => n = s) projs of
                          SOME (_, e) => SOME e
                        | NONE => NONE
                      val canSubst =
                        List.all (fn (_, e) => V3Expr.isSqlTranslatable e) projs
                    in
                      if canSubst then
                        (List.map (V3Expr.substExpr lookupProj) sqlCs, smlCs)
                      else
                        ([], cs)
                    end
              val sq' = {
                db = #db sq,
                table = #table sq,
                alias = #alias sq,
                schema = #schema sq,
                tracker = #tracker sq,
                colSql = #colSql sq,
                selectCols = #selectCols sq,
                wherePreds = #wherePreds sq @ pushable,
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
              wrapFilter (V3Plan.SqliteScan sq', residual)
            end
      | V3Plan.Filter (inp, e) =>
          pushPredsDown (V3Expr.splitConjuncts e @ cs) inp
      | V3Plan.Sort {input, keys, nullsLast} =>
          V3Plan.Sort {
            input = pushPredsDown cs input,
            keys = keys,
            nullsLast = nullsLast
          }
      | V3Plan.Project (inp, projs) =>
          let
            val projNames = List.map #1 projs
            fun lookupProj s =
              case List.find (fn (n, e) => n = s andalso not (V3Expr.containsUdf e)) projs of
                SOME (_, e) => SOME e
              | NONE => NONE
            fun canPush e =
              List.all (fn c =>
                case List.find (fn (n, _) => n = c) projs of
                  SOME (_, pe) => not (V3Expr.containsUdf pe)
                | NONE => false) (V3Expr.referencedCols e)
            val (pushable, keepAbove) = List.partition canPush cs
            val _ = projNames
            val pushedExprs = List.map (V3Expr.substExpr lookupProj) pushable
            val inp' = pushPredsDown pushedExprs inp
          in
            wrapFilter (V3Plan.Project (inp', projs), keepAbove)
          end
      | V3Plan.WithCols (inp, defs) =>
          let
            val defNames = List.map #1 defs
            fun indep e =
              List.all (fn c => not (memStr (c, defNames))) (V3Expr.referencedCols e)
            val (indepCs, depCs) = List.partition indep cs
            fun substSeq e =
              List.foldr (fn ((n, de), curE) =>
                if memStr (n, V3Expr.referencedCols curE) then
                  if V3Expr.containsUdf de then raise Fail "udf_dep"
                  else V3Expr.substExpr (fn s => if s = n then SOME de else NONE) curE
                else curE) e defs
            val (subCsRev, stayAboveRev) =
              List.foldl (fn (e, (subAcc, stayAcc)) =>
                (substSeq e :: subAcc, stayAcc)
                handle Fail "udf_dep" => (subAcc, e :: stayAcc)) ([], []) depCs
            val inp' = pushPredsDown (indepCs @ List.rev subCsRev) inp
          in
            wrapFilter (V3Plan.WithCols (inp', defs), List.rev stayAboveRev)
          end
      | V3Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
          let
            val sl = List.map #1 (V3Plan.inferSchema left)
            val srRaw = List.map #1 (V3Plan.inferSchema right)
            (* Map output column names from right back to right's internal names. *)
            val rightOutToRaw =
              case how of
                V3Plan.Semi => []
              | V3Plan.Anti => []
              | _ =>
                  List.mapPartial (fn rn =>
                    if (how = V3Plan.Inner orelse how = V3Plan.Left orelse how = V3Plan.Right)
                       andalso memStr (rn, rightOn) andalso memStr (rn, sl) then
                      NONE
                    else
                      let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                      in SOME (outN, rn)
                      end) srRaw
            val rightOutNames = List.map #1 rightOutToRaw
            fun onlyLeft e =
              List.all (fn c => memStr (c, sl) andalso not (memStr (c, rightOutNames)))
                (V3Expr.referencedCols e)
            fun onlyRight e =
              List.all (fn c => memStr (c, rightOutNames) andalso not (memStr (c, sl)))
                (V3Expr.referencedCols e)
            val (lCs, rCs, topCs) =
              case how of
                V3Plan.Inner =>
                  let
                    val (lOnly, rest1) = List.partition onlyLeft cs
                    val (rOnly, both) = List.partition onlyRight rest1
                  in
                    (lOnly, List.map (V3Expr.renameExpr rightOutToRaw) rOnly, both)
                  end
              | V3Plan.Cross =>
                  let
                    val (lOnly, rest1) = List.partition onlyLeft cs
                    val (rOnly, both) = List.partition onlyRight rest1
                  in
                    (lOnly, List.map (V3Expr.renameExpr rightOutToRaw) rOnly, both)
                  end
              | V3Plan.Left =>
                  let
                    val (lOnly, rest1) = List.partition onlyLeft cs
                  in
                    (lOnly, [], rest1)
                  end
              | V3Plan.Right =>
                  let
                    val (rOnly, rest1) = List.partition onlyRight cs
                  in
                    ([], List.map (V3Expr.renameExpr rightOutToRaw) rOnly, rest1)
                  end
              | V3Plan.Semi => (cs, [], [])
              | V3Plan.Anti => (cs, [], [])
              | V3Plan.Full => ([], [], cs)
            val left' = pushPredsDown lCs left
            val right' = pushPredsDown rCs right
          in
            wrapFilter (V3Plan.Join {
              left = left', right = right',
              leftOn = leftOn, rightOn = rightOn,
              how = how, suffix = suffix, strategy = strategy
            }, topCs)
          end
      | V3Plan.GroupBy {input, keys, aggs, maintainOrder} =>
          let
            fun onlyKeys e = List.all (fn c => memStr (c, keys)) (V3Expr.referencedCols e)
            val (keyCs, aggCs) = List.partition onlyKeys cs
          in
            wrapFilter (V3Plan.GroupBy {
              input = pushPredsDown keyCs input,
              keys = keys, aggs = aggs, maintainOrder = maintainOrder
            }, aggCs)
          end
      | V3Plan.Window {input, partitionBy, orderBy, specs} =>
          let
            fun onlyPart e = List.all (fn c => memStr (c, partitionBy)) (V3Expr.referencedCols e)
            val (partCs, winCs) = List.partition onlyPart cs
          in
            wrapFilter (V3Plan.Window {
              input = pushPredsDown partCs input,
              partitionBy = partitionBy, orderBy = orderBy, specs = specs
            }, winCs)
          end
      | V3Plan.Union {left, right, all} =>
          V3Plan.Union {
            left = pushPredsDown cs left,
            right = pushPredsDown cs right,
            all = all
          }
      | V3Plan.Distinct {input, subset, keepFirst} =>
          (case subset of
             NONE =>
               V3Plan.Distinct {
                 input = pushPredsDown cs input,
                 subset = NONE,
                 keepFirst = keepFirst
               }
           | SOME ks =>
               let
                 fun onlyKs e = List.all (fn c => memStr (c, ks)) (V3Expr.referencedCols e)
                 val (kCs, restCs) = List.partition onlyKs cs
               in
                 wrapFilter (V3Plan.Distinct {
                   input = pushPredsDown kCs input,
                   subset = SOME ks,
                   keepFirst = keepFirst
                 }, restCs)
               end)
      | V3Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
          let
            val sl = List.map #1 (V3Plan.inferSchema left)
            val sr = List.map #1 (V3Plan.inferSchema right)
            val rightOutNames =
              List.map (fn rn => if memStr (rn, sl) then rn ^ suffix else rn) sr
            fun onlyLeft e =
              List.all (fn c => memStr (c, sl) andalso not (memStr (c, rightOutNames)))
                (V3Expr.referencedCols e)
            val (lCs, topCs) = List.partition onlyLeft cs
          in
            wrapFilter (V3Plan.AsofJoin {
              left = pushPredsDown lCs left,
              right = pushPredicates right,
              by = by, leftOn = leftOn, rightOn = rightOn,
              direction = direction, tolerance = tolerance, suffix = suffix
            }, topCs)
          end
      | _ => wrapFilter (pushPredicates p, cs)

  and pushPredicates (p : V3Plan.plan) : V3Plan.plan =
    case p of
      V3Plan.Scan _ => p
    | V3Plan.SqliteScan _ => p
    | V3Plan.Filter (inp, e) => pushPredsDown (V3Expr.splitConjuncts e) inp
    | V3Plan.Project (inp, projs) => V3Plan.Project (pushPredicates inp, projs)
    | V3Plan.WithCols (inp, defs) => V3Plan.WithCols (pushPredicates inp, defs)
    | V3Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        V3Plan.Join {
          left = pushPredicates left, right = pushPredicates right,
          leftOn = leftOn, rightOn = rightOn,
          how = how, suffix = suffix, strategy = strategy
        }
    | V3Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        V3Plan.GroupBy {
          input = pushPredicates input, keys = keys, aggs = aggs, maintainOrder = maintainOrder
        }
    | V3Plan.Sort {input, keys, nullsLast} =>
        V3Plan.Sort {input = pushPredicates input, keys = keys, nullsLast = nullsLast}
    | V3Plan.Window {input, partitionBy, orderBy, specs} =>
        V3Plan.Window {
          input = pushPredicates input,
          partitionBy = partitionBy, orderBy = orderBy, specs = specs
        }
    | V3Plan.Limit {input, offset, len} =>
        V3Plan.Limit {input = pushPredicates input, offset = offset, len = len}
    | V3Plan.Union {left, right, all} =>
        V3Plan.Union {left = pushPredicates left, right = pushPredicates right, all = all}
    | V3Plan.Distinct {input, subset, keepFirst} =>
        V3Plan.Distinct {input = pushPredicates input, subset = subset, keepFirst = keepFirst}
    | V3Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V3Plan.AsofJoin {
          left = pushPredicates left, right = pushPredicates right,
          by = by, leftOn = leftOn, rightOn = rightOn,
          direction = direction, tolerance = tolerance, suffix = suffix
        }
    | V3Plan.Explode {input, col} => V3Plan.Explode {input = pushPredicates input, col = col}
    | V3Plan.Pivot {input, index, columns, values, agg} =>
        V3Plan.Pivot {input = pushPredicates input, index = index, columns = columns, values = values, agg = agg}
    | V3Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V3Plan.Melt {
          input = pushPredicates input, idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  (* ---- 3. SqliteScan SQL Pushdown ---- *)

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

  fun pushToSqlite (underSort : bool) (p : V3Plan.plan) : V3Plan.plan =
    case p of
      V3Plan.Scan _ => p
    | V3Plan.SqliteScan _ => p
    | V3Plan.Filter (inp, e) =>
        (case pushToSqlite false inp of
           V3Plan.SqliteScan sq =>
             pushPredsDown (V3Expr.splitConjuncts e) (V3Plan.SqliteScan sq)
         | child' => V3Plan.Filter (child', e))
    | V3Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        let
          val l' = pushToSqlite false left
          val r' = pushToSqlite false right
        in
          case (l', r') of
            (V3Plan.SqliteScan lsq, V3Plan.SqliteScan rsq) =>
              if (how = V3Plan.Inner orelse how = V3Plan.Left) andalso
                 sameSqliteDb (lsq, rsq) andalso
                 isNone (#groupBy lsq) andalso isNone (#groupBy rsq) andalso
                 isNone (#limit lsq) andalso isNone (#limit rsq) andalso
                 isNone (#offset lsq) andalso isNone (#offset rsq) andalso
                 not (#distinct lsq) andalso not (#distinct rsq) andalso
                 List.null (#orderBy lsq) andalso List.null (#orderBy rsq) andalso
                 isNone (#selectCols lsq) andalso isNone (#selectCols rsq) andalso
                 List.null (#joins rsq) then
                let
                  val newRightAlias = "t" ^ Int.toString (1 + List.length (#joins lsq))
                  val rColSql' =
                    List.map (fn (n, refS) =>
                      (n, reAliasSqlRef (#alias rsq, newRightAlias) refS)) (#colSql rsq)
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
                        in SOME (rn, outN, rt)
                        end) (#schema rsq)
                  val rightOutRename =
                    List.map (fn (rn, outN, _) => (rn, outN)) rightRenamePairs
                  val mergedSchema =
                    #schema lsq @ List.map (fn (_, outN, rt) => (outN, rt)) rightRenamePairs
                  val mergedColSql =
                    #colSql lsq @
                    List.map (fn (rn, outN, _) =>
                      (outN, lookupSql (rColSql', rn))) rightRenamePairs
                  val renameRightRef =
                    V3Expr.substExpr (fn s =>
                      SOME (V3Expr.Col (
                        case List.find (fn (oldN, _) => oldN = s) rightOutRename of
                          SOME (_, newN) => newN
                        | NONE =>
                            (* Joined key column maps to leftOn counterpart! *)
                            let
                              fun findLeftKey ([], []) = s
                                | findLeftKey (lk :: lks, rk :: rks) =
                                    if rk = s then lk else findLeftKey (lks, rks)
                                | findLeftKey _ = s
                            in
                              findLeftKey (leftOn, rightOn)
                            end)))
                  val (onPreds, rOuterWhere) =
                    case how of
                      V3Plan.Left =>
                        (List.map (V3Plan.sqlOfExpr rColSql') (#wherePreds rsq), [])
                    | _ =>
                        ([], List.map renameRightRef (#wherePreds rsq))
                  val joinClause : V3Plan.sqlite_join_clause = {
                    how = how,
                    rightTable = #table rsq,
                    rightAlias = newRightAlias,
                    on = onPairs,
                    onPreds = onPreds
                  }
                  val mergedSq : V3Plan.sqlite_scan = {
                    db = #db lsq,
                    table = #table lsq,
                    alias = #alias lsq,
                    schema = mergedSchema,
                    tracker = case #tracker lsq of SOME _ => #tracker lsq | NONE => #tracker rsq,
                    colSql = mergedColSql,
                    selectCols = NONE,
                    wherePreds = #wherePreds lsq @ rOuterWhere,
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
                  V3Plan.SqliteScan mergedSq
                end
              else
                V3Plan.Join {
                  left = l', right = r',
                  leftOn = leftOn, rightOn = rightOn,
                  how = how, suffix = suffix, strategy = strategy
                }
          | _ =>
              V3Plan.Join {
                left = l', right = r',
                leftOn = leftOn, rightOn = rightOn,
                how = how, suffix = suffix, strategy = strategy
              }
        end
    | V3Plan.Project (inp, projs) =>
        (case pushToSqlite underSort inp of
           V3Plan.SqliteScan sq =>
             if isNone (#groupBy sq) andalso
                isNone (#limit sq) andalso
                isNone (#offset sq) andalso
                List.null (#orderBy sq) andalso
                List.all (fn (_, e) => V3Expr.isSqlTranslatable e) projs then
               let
                 val projs' =
                   case #selectCols sq of
                     NONE => projs
                   | SOME prev =>
                       let
                         fun lookupPrev s =
                           case List.find (fn (n, _) => n = s) prev of
                             SOME (_, e) => SOME e
                           | NONE => NONE
                       in
                         List.map (fn (n, e) => (n, V3Expr.substExpr lookupPrev e)) projs
                       end
               in
                 V3Plan.SqliteScan {
                   db = #db sq, table = #table sq, alias = #alias sq,
                   schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                   selectCols = SOME projs',
                   wherePreds = #wherePreds sq, joins = #joins sq,
                   groupBy = #groupBy sq, aggs = #aggs sq,
                   orderBy = #orderBy sq, limit = #limit sq, offset = #offset sq,
                   distinct = #distinct sq, rejectNaN = #rejectNaN sq
                 }
               end
             else V3Plan.Project (V3Plan.SqliteScan sq, projs)
         | child' => V3Plan.Project (child', projs))
    | V3Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        (case pushToSqlite false input of
           V3Plan.SqliteScan sq =>
             let
               val orderSafe = (not maintainOrder) orelse underSort
               val canPush =
                 orderSafe andalso
                 isNone (#groupBy sq) andalso
                 isNone (#limit sq) andalso
                 isNone (#offset sq) andalso
                 not (#distinct sq) andalso
                 List.null (#orderBy sq) andalso
                 List.all V3Expr.isAggSqlTranslatable aggs
               val (keysOk, keys', aggs') =
                 case #selectCols sq of
                   NONE => (true, keys, aggs)
                 | SOME prev =>
                     let
                       val allKeysSimple =
                         List.all (fn k =>
                           case List.find (fn (n, _) => n = k) prev of
                             SOME (_, V3Expr.Col _) => true
                           | _ => false) keys
                       fun lookupPrev s =
                         case List.find (fn (n, _) => n = s) prev of
                           SOME (_, e) => SOME e
                         | NONE => NONE
                       val ks = List.map (fn k =>
                         case lookupPrev k of
                           SOME (V3Expr.Col orig) => orig
                         | _ => k) keys
                       val ags = List.map (V3Expr.mapAggExpr (V3Expr.substExpr lookupPrev)) aggs
                     in
                       (allKeysSimple, ks, ags)
                     end
             in
               if canPush andalso keysOk then
                 V3Plan.SqliteScan {
                   db = #db sq, table = #table sq, alias = #alias sq,
                   schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                   selectCols = NONE,
                   wherePreds = #wherePreds sq, joins = #joins sq,
                   groupBy = SOME keys', aggs = aggs',
                   orderBy = [], limit = NONE, offset = NONE,
                   distinct = false, rejectNaN = #rejectNaN sq
                 }
               else
                 V3Plan.GroupBy {
                   input = V3Plan.SqliteScan sq,
                   keys = keys, aggs = aggs, maintainOrder = maintainOrder
                 }
             end
         | child' =>
             V3Plan.GroupBy {
               input = child', keys = keys, aggs = aggs, maintainOrder = maintainOrder
             })
    | V3Plan.Sort {input, keys, nullsLast} =>
        (case pushToSqlite true input of
           V3Plan.SqliteScan sq =>
             if isNone (#limit sq) andalso
                isNone (#offset sq) andalso
                List.null (#orderBy sq) then
               V3Plan.SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq,
                 wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq,
                 orderBy = List.map (fn k => (k, nullsLast)) keys,
                 limit = #limit sq, offset = #offset sq,
                 distinct = #distinct sq, rejectNaN = #rejectNaN sq
               }
             else
               V3Plan.Sort {input = V3Plan.SqliteScan sq, keys = keys, nullsLast = nullsLast}
         | child' => V3Plan.Sort {input = child', keys = keys, nullsLast = nullsLast})
    | V3Plan.Limit {input, offset, len} =>
        (case pushToSqlite underSort input of
           V3Plan.SqliteScan sq =>
             if isNone (#limit sq) andalso isNone (#offset sq) then
               V3Plan.SqliteScan {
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
             else
               V3Plan.Limit {input = V3Plan.SqliteScan sq, offset = offset, len = len}
         | child' => V3Plan.Limit {input = child', offset = offset, len = len})
    | V3Plan.Distinct {input, subset = NONE, keepFirst} =>
        (case pushToSqlite false input of
           V3Plan.SqliteScan sq =>
             if isNone (#limit sq) andalso
                isNone (#offset sq) andalso
                isNone (#groupBy sq) then
               V3Plan.SqliteScan {
                 db = #db sq, table = #table sq, alias = #alias sq,
                 schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                 selectCols = #selectCols sq,
                 wherePreds = #wherePreds sq, joins = #joins sq,
                 groupBy = #groupBy sq, aggs = #aggs sq,
                 orderBy = #orderBy sq,
                 limit = #limit sq, offset = #offset sq,
                 distinct = true, rejectNaN = #rejectNaN sq
               }
             else
               V3Plan.Distinct {input = V3Plan.SqliteScan sq, subset = NONE, keepFirst = keepFirst}
         | child' => V3Plan.Distinct {input = child', subset = NONE, keepFirst = keepFirst})
    | V3Plan.Distinct {input, subset, keepFirst} =>
        V3Plan.Distinct {input = pushToSqlite false input, subset = subset, keepFirst = keepFirst}
    | V3Plan.WithCols (inp, defs) =>
        V3Plan.WithCols (pushToSqlite false inp, defs)
    | V3Plan.Window {input, partitionBy, orderBy, specs} =>
        V3Plan.Window {
          input = pushToSqlite false input,
          partitionBy = partitionBy, orderBy = orderBy, specs = specs
        }
    | V3Plan.Union {left, right, all} =>
        V3Plan.Union {
          left = pushToSqlite false left,
          right = pushToSqlite false right,
          all = all
        }
    | V3Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V3Plan.AsofJoin {
          left = pushToSqlite false left, right = pushToSqlite false right,
          by = by, leftOn = leftOn, rightOn = rightOn,
          direction = direction, tolerance = tolerance, suffix = suffix
        }
    | V3Plan.Explode {input, col} =>
        V3Plan.Explode {input = pushToSqlite false input, col = col}
    | V3Plan.Pivot {input, index, columns, values, agg} =>
        V3Plan.Pivot {
          input = pushToSqlite false input,
          index = index, columns = columns, values = values, agg = agg
        }
    | V3Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V3Plan.Melt {
          input = pushToSqlite false input,
          idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  (* ---- 4. Top-Down Projection Pruning ---- *)

  fun prune (neededOpt : string list option) (p : V3Plan.plan) : V3Plan.plan =
    let
      fun allColsOf pl = List.map #1 (V3Plan.inferSchema pl)
      fun keepCols needed allNames =
        List.filter (fn n => memStr (n, needed)) allNames
    in
      case p of
        V3Plan.Scan (src, oldKeep) =>
          (case neededOpt of
             NONE => V3Plan.Scan (src, oldKeep)
           | SOME needed =>
               let
                 val schemaNames = List.map #1 (#schema src)
                 val baseNames =
                   case oldKeep of
                     NONE => schemaNames
                   | SOME ks => List.filter (fn n => memStr (n, ks)) schemaNames
               in
                 V3Plan.Scan (src, SOME (keepCols needed baseNames))
               end)
      | V3Plan.SqliteScan sq =>
          (case neededOpt of
             NONE => p
           | SOME needed =>
               if Option.isSome (#groupBy sq) orelse (#distinct sq) orelse
                  List.exists (fn ((k, _), _) => not (memStr (k, needed))) (#orderBy sq) then
                 p
               else
                 let
                   val newSelect =
                     case #selectCols sq of
                       NONE =>
                         let
                           val kept = List.filter (fn (n, _) => memStr (n, needed)) (#schema sq)
                         in
                           SOME (List.map (fn (n, _) => (n, V3Expr.Col n)) kept)
                         end
                     | SOME projs =>
                         SOME (List.filter (fn (n, _) => memStr (n, needed)) projs)
                 in
                   V3Plan.SqliteScan {
                     db = #db sq, table = #table sq, alias = #alias sq,
                     schema = #schema sq, tracker = #tracker sq, colSql = #colSql sq,
                     selectCols = newSelect,
                     wherePreds = #wherePreds sq, joins = #joins sq,
                     groupBy = #groupBy sq, aggs = #aggs sq,
                     orderBy = #orderBy sq, limit = #limit sq, offset = #offset sq,
                     distinct = #distinct sq, rejectNaN = #rejectNaN sq
                   }
                 end)
      | V3Plan.Filter (inp, e) =>
          let
            val inpNeed =
              case neededOpt of
                NONE => NONE
              | SOME needed => SOME (unionStrs (needed, V3Expr.referencedCols e))
          in
            V3Plan.Filter (prune inpNeed inp, e)
          end
      | V3Plan.Project (inp, projs) =>
          let
            val keptProjs =
              case neededOpt of
                NONE => projs
              | SOME needed => List.filter (fn (n, _) => memStr (n, needed)) projs
            val req =
              List.foldl (fn ((_, e), acc) => unionStrs (acc, V3Expr.referencedCols e))
                [] keptProjs
          in
            V3Plan.Project (prune (SOME req) inp, keptProjs)
          end
      | V3Plan.WithCols (inp, defs) =>
          let
            val initLive =
              case neededOpt of
                SOME needed => needed
              | NONE => allColsOf (V3Plan.WithCols (inp, defs))
            val (inpNeed, keptDefs) =
              List.foldr (fn ((n, e), (live, acc)) =>
                if memStr (n, live) then
                  let
                    val live' = unionStrs (diffStrs (live, [n]), V3Expr.referencedCols e)
                  in
                    (live', (n, e) :: acc)
                  end
                else (live, acc)) (initLive, []) defs
            val inp' = prune (SOME inpNeed) inp
          in
            if List.null keptDefs then inp'
            else V3Plan.WithCols (inp', keptDefs)
          end
      | V3Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
          (case neededOpt of
             NONE =>
               V3Plan.Join {
                 left = prune NONE left, right = prune NONE right,
                 leftOn = leftOn, rightOn = rightOn,
                 how = how, suffix = suffix, strategy = strategy
               }
           | SOME needed =>
               let
                 val sl = allColsOf left
                 val sr = allColsOf right
                 val lUsed = List.filter (fn ln => memStr (ln, needed)) sl
                 val lNeed = unionStrs (lUsed, leftOn)
                 val rUsed =
                   case how of
                     V3Plan.Semi => []
                   | V3Plan.Anti => []
                   | _ =>
                       List.mapPartial (fn rn =>
                         if (how = V3Plan.Inner orelse how = V3Plan.Left orelse how = V3Plan.Right)
                            andalso memStr (rn, rightOn) andalso memStr (rn, sl) then
                           if memStr (rn, needed) then SOME rn else NONE
                         else
                           let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                           in if memStr (outN, needed) then SOME rn else NONE
                           end) sr
                 val rNeed = unionStrs (rUsed, rightOn)
               in
                 V3Plan.Join {
                   left = prune (SOME lNeed) left,
                   right = prune (SOME rNeed) right,
                   leftOn = leftOn, rightOn = rightOn,
                   how = how, suffix = suffix, strategy = strategy
                 }
               end)
      | V3Plan.GroupBy {input, keys, aggs, maintainOrder} =>
          let
            val keptAggs =
              case neededOpt of
                NONE => aggs
              | SOME needed => List.filter (fn a => memStr (#outName a, needed)) aggs
            val aggDeps =
              List.foldl (fn (a, acc) => unionStrs (acc, V3Expr.referencedColsAgg a)) [] keptAggs
            val inpNeed = unionStrs (keys, aggDeps)
          in
            V3Plan.GroupBy {
              input = prune (SOME inpNeed) input,
              keys = keys, aggs = keptAggs, maintainOrder = maintainOrder
            }
          end
      | V3Plan.Sort {input, keys, nullsLast} =>
          let
            val inpNeed =
              case neededOpt of
                NONE => NONE
              | SOME needed => SOME (unionStrs (needed, List.map #1 keys))
          in
            V3Plan.Sort {input = prune inpNeed input, keys = keys, nullsLast = nullsLast}
          end
      | V3Plan.Window {input, partitionBy, orderBy, specs} =>
          let
            fun winCols (sp : V3Plan.window_spec) =
              case #winOp sp of
                V3Plan.WinRowNumber => []
              | V3Plan.WinRank => []
              | V3Plan.WinDenseRank => []
              | V3Plan.WinLag {col, ...} => [col]
              | V3Plan.WinLead {col, ...} => [col]
              | V3Plan.WinCumSum col => [col]
              | V3Plan.WinCumMax col => [col]
              | V3Plan.WinCumMin col => [col]
              | V3Plan.WinRollingMean {col, ...} => [col]
              | V3Plan.WinRollingSum {col, ...} => [col]
              | V3Plan.WinRollingStd {col, ...} => [col]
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
                    val specDeps =
                      List.foldl (fn (s, acc) => unionStrs (acc, winCols s)) [] keptSpecs
                  in
                    SOME (unionStrs (unionStrs (passthrough, partitionBy),
                                     unionStrs (List.map #1 orderBy, specDeps)))
                  end
            val inp' = prune inpNeed input
          in
            if List.null keptSpecs then inp'
            else V3Plan.Window {
              input = inp', partitionBy = partitionBy, orderBy = orderBy, specs = keptSpecs
            }
          end
      | V3Plan.Limit {input, offset, len} =>
          V3Plan.Limit {input = prune neededOpt input, offset = offset, len = len}
      | V3Plan.Union {left, right, all} =>
          V3Plan.Union {
            left = prune neededOpt left,
            right = prune neededOpt right,
            all = all
          }
      | V3Plan.Distinct {input, subset, keepFirst} =>
          let
            val inpNeed =
              case (neededOpt, subset) of
                (NONE, _) => NONE
              | (SOME _, NONE) => NONE
              | (SOME needed, SOME ks) => SOME (unionStrs (needed, ks))
          in
            V3Plan.Distinct {
              input = prune inpNeed input,
              subset = subset, keepFirst = keepFirst
            }
          end
      | V3Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
          (case neededOpt of
             NONE =>
               V3Plan.AsofJoin {
                 left = prune NONE left, right = prune NONE right,
                 by = by, leftOn = leftOn, rightOn = rightOn,
                 direction = direction, tolerance = tolerance, suffix = suffix
               }
           | SOME needed =>
               let
                 val sl = allColsOf left
                 val sr = allColsOf right
                 val lUsed = List.filter (fn ln => memStr (ln, needed)) sl
                 val lNeed = unionStrs (lUsed, leftOn :: by)
                 val rUsed =
                   List.mapPartial (fn rn =>
                     let val outN = if memStr (rn, sl) then rn ^ suffix else rn
                     in if memStr (outN, needed) then SOME rn else NONE
                     end) sr
                 val rNeed = unionStrs (rUsed, rightOn :: by)
               in
                 V3Plan.AsofJoin {
                   left = prune (SOME lNeed) left,
                   right = prune (SOME rNeed) right,
                   by = by, leftOn = leftOn, rightOn = rightOn,
                   direction = direction, tolerance = tolerance, suffix = suffix
                 }
               end)
      | V3Plan.Explode {input, col} =>
          let
            val inpNeed =
              case neededOpt of
                NONE => NONE
              | SOME needed => SOME (unionStrs (needed, [col]))
          in
            V3Plan.Explode {input = prune inpNeed input, col = col}
          end
      | V3Plan.Pivot {input, index, columns, values, agg} =>
          V3Plan.Pivot {
            input = prune (SOME (unionStrs (index, [columns, values]))) input,
            index = index, columns = columns, values = values, agg = agg
          }
      | V3Plan.Melt {input, idVars, valueVars, varName, valueName} =>
          let
            val inpNeed =
              case valueVars of
                NONE => NONE
              | SOME vs => SOME (unionStrs (idVars, vs))
          in
            V3Plan.Melt {
              input = prune inpNeed input,
              idVars = idVars, valueVars = valueVars,
              varName = varName, valueName = valueName
            }
          end
    end

  (* ---- 5. Join Strategy & Build-Side Selection ---- *)

  fun isSortedOn (keys : string list) (p : V3Plan.plan) : bool =
    case p of
      V3Plan.Sort {keys = sks, ...} =>
        let
          fun matchKeys ([], _) = true
            | matchKeys (k :: ks, (sk, V3Plan.Asc) :: sks') = k = sk andalso matchKeys (ks, sks')
            | matchKeys _ = false
        in
          matchKeys (keys, sks)
        end
    | _ => false

  fun chooseJoin (orderMatters : bool) (p : V3Plan.plan) : V3Plan.plan =
    case p of
      V3Plan.Scan _ => p
    | V3Plan.SqliteScan _ => p
    | V3Plan.Filter (inp, e) => V3Plan.Filter (chooseJoin orderMatters inp, e)
    | V3Plan.Project (inp, projs) => V3Plan.Project (chooseJoin orderMatters inp, projs)
    | V3Plan.WithCols (inp, defs) => V3Plan.WithCols (chooseJoin orderMatters inp, defs)
    | V3Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        let
          val l' = chooseJoin orderMatters left
          val r' = chooseJoin false right
          val strat' =
            case strategy of
              V3Plan.AutoJoin =>
                if how = V3Plan.Cross then V3Plan.CrossJoin
                else if how = V3Plan.Inner andalso
                        isSortedOn leftOn l' andalso isSortedOn rightOn r' then
                  V3Plan.SortMergeJoin
                else
                  (case (V3Plan.estimateRows l', V3Plan.estimateRows r') of
                     (SOME nl, SOME nr) =>
                       if how = V3Plan.Inner andalso nl < nr andalso not orderMatters then
                         V3Plan.HashJoinBuildLeft
                       else if how = V3Plan.Right then
                         V3Plan.HashJoinBuildLeft
                       else
                         V3Plan.HashJoinBuildRight
                   | _ =>
                       if how = V3Plan.Right then V3Plan.HashJoinBuildLeft
                       else V3Plan.HashJoinBuildRight)
            | other => other
        in
          V3Plan.Join {
            left = l', right = r',
            leftOn = leftOn, rightOn = rightOn,
            how = how, suffix = suffix, strategy = strat'
          }
        end
    | V3Plan.GroupBy {input, keys, aggs, maintainOrder} =>
        V3Plan.GroupBy {
          input = chooseJoin maintainOrder input,
          keys = keys, aggs = aggs, maintainOrder = maintainOrder
        }
    | V3Plan.Sort {input, keys, nullsLast} =>
        V3Plan.Sort {input = chooseJoin false input, keys = keys, nullsLast = nullsLast}
    | V3Plan.Window {input, partitionBy, orderBy, specs} =>
        V3Plan.Window {
          input = chooseJoin true input,
          partitionBy = partitionBy, orderBy = orderBy, specs = specs
        }
    | V3Plan.Limit {input, offset, len} =>
        V3Plan.Limit {input = chooseJoin true input, offset = offset, len = len}
    | V3Plan.Union {left, right, all} =>
        V3Plan.Union {
          left = chooseJoin all left,
          right = chooseJoin all right,
          all = all
        }
    | V3Plan.Distinct {input, subset, keepFirst} =>
        V3Plan.Distinct {
          input = chooseJoin keepFirst input,
          subset = subset, keepFirst = keepFirst
        }
    | V3Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        V3Plan.AsofJoin {
          left = chooseJoin true left, right = chooseJoin false right,
          by = by, leftOn = leftOn, rightOn = rightOn,
          direction = direction, tolerance = tolerance, suffix = suffix
        }
    | V3Plan.Explode {input, col} =>
        V3Plan.Explode {input = chooseJoin orderMatters input, col = col}
    | V3Plan.Pivot {input, index, columns, values, agg} =>
        V3Plan.Pivot {
          input = chooseJoin false input,
          index = index, columns = columns, values = values, agg = agg
        }
    | V3Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        V3Plan.Melt {
          input = chooseJoin orderMatters input,
          idVars = idVars, valueVars = valueVars,
          varName = varName, valueName = valueName
        }

  fun optimize (p : V3Plan.plan) : V3Plan.plan =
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

  fun explain (p : V3Plan.plan) : TableFmt.role Pretty.doc =
    let
      val optP = optimize p
    in
      Pretty.concat [
        Pretty.annotate (TableFmt.RoleBanner, Pretty.text "=== Logical Plan ==="),
        Pretty.hardline,
        V3Plan.toDoc p,
        Pretty.hardline,
        Pretty.hardline,
        Pretty.annotate (TableFmt.RoleBanner, Pretty.text "=== Optimized Physical Plan ==="),
        Pretty.hardline,
        V3Plan.toDoc optP
      ]
    end
end
