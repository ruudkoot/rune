(* V8Plan: Lazy logical/physical query plan AST, schema & FD inference,
   SQLite SQL codegen for SqliteScan pushdown, and Pretty.doc formatting
   for V8 (Pure SML '97, zero _prim). *)
structure V8Plan =
struct
  datatype join_how =
      Inner
    | Left
    | Right
    | Full
    | Semi
    | Anti
    | Cross

  datatype join_strategy =
      AutoJoin
    | HashJoinBuildLeft
    | HashJoinBuildRight
    | SortMergeJoin
    | CrossJoin

  datatype sort_dir = Asc | Desc

  type sort_spec = {
    colName : string,
    desc : bool,
    nullsLast : bool
  }

  datatype 'k asof_dir =
      Backward
    | Forward
    | Nearest of ('k * 'k -> real)

  datatype asof_dir_plan =
      AsofBackward
    | AsofForward
    | AsofNearest

  type proj_item = {
    outName : string,
    ast : V8Expr.ast,
    kind : V8Col.col_kind option,
    evalAst : V8Expr.ast -> (string -> V8Col.col_data) -> int -> V8Col.col_data,
    isOrig : bool
  }

  fun mkProjItemFromExpr (c : 'a V8Col.col, e : 'a V8Expr.expr) : proj_item =
    let
      val outNm = V8Col.name c
      val unboxFn = #unbox e
    in
      {outName = outNm,
       ast = V8Expr.astOf e,
       kind = SOME (V8Col.kind c),
       isOrig = true,
       evalAst = fn ast' => fn lookup => fn n =>
         let val ev = V8Expr.compileAstBox ast' lookup
         in V8Col.tabulateOpt (V8Col.rename (c, outNm)) n (fn i => Option.map unboxFn (ev i)) end}
    end

  fun mkProjItemFast (c : 'a V8Col.col, e : 'a V8Expr.expr) : proj_item =
    let
      val outNm = V8Col.name c
      val cRenamed = V8Col.rename (c, outNm)
      val unboxFn = #unbox e
    in
      {outName = outNm,
       ast = V8Expr.astOf e,
       kind = SOME (V8Col.kind c),
       isOrig = true,
       evalAst = fn ast' => fn lookup => fn n =>
         (* Fast path uses evalToCol when ast is original *)
         let val ev = V8Expr.compileAstBox ast' lookup
         in
           case V8Expr.evalRealFast (ast', lookup, n) of
             SOME rv =>
               (case V8Col.kind c of
                  V8Col.KReal => V8Col.ofRealVector outNm rv
                | _ => V8Col.tabulateOpt cRenamed n (fn i => Option.map unboxFn (ev i)))
           | NONE => V8Col.tabulateOpt cRenamed n (fn i => Option.map unboxFn (ev i))
         end}
    end

  fun mkColPassItem (nm : string, kdOpt : V8Col.col_kind option) : proj_item =
    {outName = nm,
     ast = V8Expr.ACol (nm, kdOpt),
     kind = kdOpt,
     isOrig = true,
     evalAst = fn ast' => fn lookup => fn n =>
       V8Expr.evalAstToCol (nm, ast', lookup, n)}

  fun evalProjItem (it : proj_item) (lookup : string -> V8Col.col_data) (n : int) : V8Col.col_data =
    (#evalAst it) (#ast it) lookup n

  fun substProjItem (f : string -> V8Expr.ast option) (it : proj_item) : proj_item =
    {outName = #outName it,
     ast = V8Expr.substAst f (#ast it),
     kind = #kind it,
     isOrig = false,
     evalAst = #evalAst it}

  fun renameProjItem (mapping : (string * string) list) (it : proj_item) : proj_item =
    {outName = #outName it,
     ast = V8Expr.renameAst mapping (#ast it),
     kind = #kind it,
     isOrig = false,
     evalAst = #evalAst it}

  structure Win =
  struct
    datatype rolling_op = RollMean | RollSum | RollMin | RollMax | RollStd

    type ctx = {
      lookup : string -> V8Col.col_data,
      nrows : int,
      partitions : int vector list,
      tied : int * int -> bool
    }

    type spec = {
      outName : string,
      deps : string list,
      kind : V8Col.col_kind,
      eval : ctx -> V8Col.col_data
    }

    fun rowNumber (out : int V8Col.col) : spec =
      {outName = V8Col.name out,
       deps = [],
       kind = V8Col.KInt,
       eval = fn ctx =>
         let
           val n = #nrows ctx
           val arr = Array.array (n, 0)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go k =
                 if k >= m then ()
                 else (Array.update (arr, Vector.sub (part, k), k + 1); go (k + 1))
             in
               go 0
             end) (#partitions ctx)
         in
           V8Col.ofIntVector (V8Col.name out) (Array.vector arr)
         end}

    fun rank (out : int V8Col.col) : spec =
      {outName = V8Col.name out,
       deps = [],
       kind = V8Col.KInt,
       eval = fn ctx =>
         let
           val n = #nrows ctx
           val arr = Array.array (n, 0)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, curRank) =
                 if k >= m then ()
                 else
                   let
                     val rowK = Vector.sub (part, k)
                     val rk =
                       if k = 0 then 1
                       else if (#tied ctx) (Vector.sub (part, k - 1), rowK) then curRank
                       else k + 1
                   in
                     Array.update (arr, rowK, rk);
                     go (k + 1, rk)
                   end
             in
               go (0, 1)
             end) (#partitions ctx)
         in
           V8Col.ofIntVector (V8Col.name out) (Array.vector arr)
         end}

    fun denseRank (out : int V8Col.col) : spec =
      {outName = V8Col.name out,
       deps = [],
       kind = V8Col.KInt,
       eval = fn ctx =>
         let
           val n = #nrows ctx
           val arr = Array.array (n, 0)
           val () = List.app (fn part =>
             let
               val m = Vector.length part
               fun go (k, curRank) =
                 if k >= m then ()
                 else
                   let
                     val rowK = Vector.sub (part, k)
                     val rk =
                       if k = 0 then 1
                       else if (#tied ctx) (Vector.sub (part, k - 1), rowK) then curRank
                       else curRank + 1
                   in
                     Array.update (arr, rowK, rk);
                     go (k + 1, rk)
                   end
             in
               go (0, 1)
             end) (#partitions ctx)
         in
           V8Col.ofIntVector (V8Col.name out) (Array.vector arr)
         end}

    fun lag {out : 'a V8Col.col, src : 'a V8Col.col, offset : int, default : 'a option} : spec =
      let val snm = V8Col.name src
      in
        {outName = V8Col.name out,
         deps = [snm],
         kind = V8Col.kind out,
         eval = fn ctx =>
           let
             val cd = (#lookup ctx) snm
             val n = #nrows ctx
             val arr = Array.array (n, NONE)
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
                 fun go k =
                   if k >= m then ()
                   else
                     let
                       val dstRow = Vector.sub (part, k)
                       val srcPos = k - offset
                       val vOpt =
                         if srcPos >= 0 andalso srcPos < m then
                           V8Col.getOpt src (cd, Vector.sub (part, srcPos))
                         else default
                     in
                       Array.update (arr, dstRow, vOpt);
                       go (k + 1)
                     end
               in
                 go 0
               end) (#partitions ctx)
           in
             V8Col.tabulateOpt out n (fn i => Array.sub (arr, i))
           end}
      end

    fun lead {out : 'a V8Col.col, src : 'a V8Col.col, offset : int, default : 'a option} : spec =
      lag {out = out, src = src, offset = ~offset, default = default}

    fun cumsum (out : real V8Col.col, src : real V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outName = V8Col.name out,
         deps = [snm],
         kind = V8Col.KReal,
         eval = fn ctx =>
           let
             val cd = (#lookup ctx) snm
             val n = #nrows ctx
             val arr = Array.array (n, NONE)
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
                 fun go (k, hasAny, acc) =
                   if k >= m then ()
                   else
                     let val rk = Vector.sub (part, k)
                     in
                       case V8Col.getOpt src (cd, rk) of
                         NONE =>
                           (Array.update (arr, rk, if hasAny then SOME acc else NONE);
                            go (k + 1, hasAny, acc))
                       | SOME x =>
                           let val acc' = acc + x
                           in Array.update (arr, rk, SOME acc'); go (k + 1, true, acc') end
                     end
               in
                 go (0, false, 0.0)
               end) (#partitions ctx)
           in
             V8Col.tabulateOpt out n (fn i => Array.sub (arr, i))
           end}
      end

    fun cumsumInt (out : int V8Col.col, src : int V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outName = V8Col.name out,
         deps = [snm],
         kind = V8Col.KInt,
         eval = fn ctx =>
           let
             val cd = (#lookup ctx) snm
             val n = #nrows ctx
             val arr = Array.array (n, NONE)
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
                 fun go (k, hasAny, acc) =
                   if k >= m then ()
                   else
                     let val rk = Vector.sub (part, k)
                     in
                       case V8Col.getOpt src (cd, rk) of
                         NONE =>
                           (Array.update (arr, rk, if hasAny then SOME acc else NONE);
                            go (k + 1, hasAny, acc))
                       | SOME x =>
                           let val acc' = acc + x
                           in Array.update (arr, rk, SOME acc'); go (k + 1, true, acc') end
                     end
               in
                 go (0, false, 0)
               end) (#partitions ctx)
           in
             V8Col.tabulateOpt out n (fn i => Array.sub (arr, i))
           end}
      end

    fun cumprod (out : real V8Col.col, src : real V8Col.col) : spec =
      let val snm = V8Col.name src
      in
        {outName = V8Col.name out,
         deps = [snm],
         kind = V8Col.KReal,
         eval = fn ctx =>
           let
             val cd = (#lookup ctx) snm
             val n = #nrows ctx
             val arr = Array.array (n, NONE)
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
                 fun go (k, hasAny, acc) =
                   if k >= m then ()
                   else
                     let val rk = Vector.sub (part, k)
                     in
                       case V8Col.getOpt src (cd, rk) of
                         NONE =>
                           (Array.update (arr, rk, if hasAny then SOME acc else NONE);
                            go (k + 1, hasAny, acc))
                       | SOME x =>
                           let val acc' = acc * x
                           in Array.update (arr, rk, SOME acc'); go (k + 1, true, acc') end
                     end
               in
                 go (0, false, 1.0)
               end) (#partitions ctx)
           in
             V8Col.tabulateOpt out n (fn i => Array.sub (arr, i))
           end}
      end

    fun cumExtremum (wantMax : bool) (out : 'a V8Col.col, src : 'a V8Col.col) : spec =
      let
        val snm = V8Col.name src
        val cmp = #compare (V8Col.ordHash src)
      in
        {outName = V8Col.name out,
         deps = [snm],
         kind = V8Col.kind out,
         eval = fn ctx =>
           let
             val cd = (#lookup ctx) snm
             val n = #nrows ctx
             val arr = Array.array (n, NONE)
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
                 fun go (k, bestOpt) =
                   if k >= m then ()
                   else
                     let val rk = Vector.sub (part, k)
                     in
                       case V8Col.getOpt src (cd, rk) of
                         NONE => (Array.update (arr, rk, bestOpt); go (k + 1, bestOpt))
                       | SOME x =>
                           let
                             val best' =
                               case bestOpt of
                                 NONE => SOME x
                               | SOME b =>
                                   let val ord = cmp (x, b)
                                   in if (if wantMax then ord = GREATER else ord = LESS) then SOME x else SOME b end
                           in
                             Array.update (arr, rk, best');
                             go (k + 1, best')
                           end
                     end
               in
                 go (0, NONE)
               end) (#partitions ctx)
           in
             V8Col.tabulateOpt out n (fn i => Array.sub (arr, i))
           end}
      end

    fun cummin p = cumExtremum false p
    fun cummax p = cumExtremum true p

    (* O(N) sliding window for RollSum / RollMean / RollStd, fast array scan for RollMin / RollMax *)
    fun rolling {out : real V8Col.col, src : real V8Col.col, windowSize : int,
                 minPeriods : int, aggOp : rolling_op} : spec =
      let val snm = V8Col.name src
      in
        {outName = V8Col.name out,
         deps = [snm],
         kind = V8Col.KReal,
         eval = fn ctx =>
           let
             val cd = (#lookup ctx) snm
             val n = #nrows ctx
             val mp = Int.max (1, minPeriods)
             val outArr = RealArray.array (n, 0.0)
             val validArr = Array.array (n, false)
             val hasAnyNull = V8Col.hasNulls cd
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
               in
                 if windowSize <= 0 orelse m = 0 then ()
                 else if not hasAnyNull andalso
                         (aggOp = RollSum orelse aggOp = RollMean orelse aggOp = RollStd) then
                   let
                     val rv = case V8Col.getRealVector cd of
                                SOME v => v
                              | NONE => RealVector.tabulate (n, fn i => V8Col.getRealAt (cd, i))
                     val pVals = RealArray.array (m, 0.0)
                     val () =
                       let fun fill k = if k >= m then () else (RealArray.update (pVals, k, RealVector.sub (rv, Vector.sub (part, k))); fill (k + 1))
                       in fill 0 end
                     fun go (k, sum, sumSq) =
                       if k >= m then ()
                       else
                         let
                           val x = RealArray.sub (pVals, k)
                           val dropIdx = k - windowSize
                           val (sum', sumSq') =
                             if dropIdx >= 0 then
                               let val old = RealArray.sub (pVals, dropIdx)
                               in (sum + x - old, sumSq + x * x - old * old) end
                             else
                               (sum + x, sumSq + x * x)
                           val cnt = Int.min (k + 1, windowSize)
                           val dst = Vector.sub (part, k)
                         in
                           if cnt >= mp then
                             case aggOp of
                               RollSum => (RealArray.update (outArr, dst, sum'); Array.update (validArr, dst, true))
                             | RollMean => (RealArray.update (outArr, dst, sum' / Real.fromInt cnt); Array.update (validArr, dst, true))
                             | RollStd =>
                                 if cnt >= 2 then
                                   let
                                     val mean = sum' / Real.fromInt cnt
                                     val varVal = Real.max (0.0, (sumSq' - Real.fromInt cnt * mean * mean) / Real.fromInt (cnt - 1))
                                   in
                                     RealArray.update (outArr, dst, Math.sqrt varVal);
                                     Array.update (validArr, dst, true)
                                   end
                                 else ()
                             | _ => ()
                           else ();
                           go (k + 1, sum', sumSq')
                         end
                   in
                     go (0, 0.0, 0.0)
                   end
                 else
                   let
                     fun go k =
                       if k >= m then ()
                       else
                         let
                           val lo = Int.max (0, k - windowSize + 1)
                           fun scan (j, cnt, sum, bestOpt) =
                             if j > k then (cnt, sum, bestOpt)
                             else
                               let val rj = Vector.sub (part, j)
                               in
                                 case V8Col.getOpt src (cd, rj) of
                                   NONE => scan (j + 1, cnt, sum, bestOpt)
                                 | SOME x =>
                                     let
                                       val best' =
                                         case bestOpt of
                                           NONE => SOME x
                                         | SOME b =>
                                             if aggOp = RollMin then
                                               SOME (if #compare OrdHash.realTotal (x, b) = LESS then x else b)
                                             else if aggOp = RollMax then
                                               SOME (if #compare OrdHash.realTotal (x, b) = GREATER then x else b)
                                             else bestOpt
                                     in
                                       scan (j + 1, cnt + 1, sum + x, best')
                                     end
                               end
                           val (cnt, sum, bestOpt) = scan (lo, 0, 0.0, NONE)
                           val dst = Vector.sub (part, k)
                         in
                           if cnt >= mp andalso cnt > 0 then
                             case aggOp of
                               RollSum => (RealArray.update (outArr, dst, sum); Array.update (validArr, dst, true))
                             | RollMean => (RealArray.update (outArr, dst, sum / Real.fromInt cnt); Array.update (validArr, dst, true))
                             | RollMin =>
                                 (case bestOpt of SOME b => (RealArray.update (outArr, dst, b); Array.update (validArr, dst, true)) | NONE => ())
                             | RollMax =>
                                 (case bestOpt of SOME b => (RealArray.update (outArr, dst, b); Array.update (validArr, dst, true)) | NONE => ())
                             | RollStd =>
                                 if cnt >= 2 then
                                   let
                                     val mu = sum / Real.fromInt cnt
                                     fun ssGo (j, acc) =
                                       if j > k then acc
                                       else case V8Col.getOpt src (cd, Vector.sub (part, j)) of
                                              NONE => ssGo (j + 1, acc)
                                            | SOME x => let val d = x - mu in ssGo (j + 1, acc + d * d) end
                                     val ss = ssGo (lo, 0.0)
                                   in
                                     RealArray.update (outArr, dst, Math.sqrt (ss / Real.fromInt (cnt - 1)));
                                     Array.update (validArr, dst, true)
                                   end
                                 else ()
                           else ();
                           go (k + 1)
                         end
                   in
                     go 0
                   end
               end) (#partitions ctx)
             val bm = V8Col.buildBitmap (n, fn i => Array.sub (validArr, i))
           in
             V8Col.makeRawData (V8Col.name out, V8Col.KReal, V8Col.prismReal, n, bm,
               V8Col.SReal (RealArray.vector outArr))
           end}
      end

    fun rollingRange {out : real V8Col.col, src : real V8Col.col, by : 'k V8Col.col,
                      inWindow : 'k * 'k -> bool, aggOp : rolling_op} : spec =
      let
        val snm = V8Col.name src
        val bnm = V8Col.name by
      in
        {outName = V8Col.name out,
         deps = [snm, bnm],
         kind = V8Col.KReal,
         eval = fn ctx =>
           let
             val srcCd = (#lookup ctx) snm
             val byCd = (#lookup ctx) bnm
             val n = #nrows ctx
             val arr = Array.array (n, NONE)
             val () = List.app (fn part =>
               let
                 val m = Vector.length part
                 fun go (k, lo) =
                   if k >= m then ()
                   else
                     let val rk = Vector.sub (part, k)
                     in
                       case V8Col.getOpt by (byCd, rk) of
                         NONE => (Array.update (arr, rk, NONE); go (k + 1, lo))
                       | SOME curK =>
                           let
                             fun advanceLo j =
                               if j >= k then k
                               else case V8Col.getOpt by (byCd, Vector.sub (part, j)) of
                                      NONE => advanceLo (j + 1)
                                    | SOME prevK => if inWindow (prevK, curK) then j else advanceLo (j + 1)
                             val lo' = advanceLo lo
                             fun collect (j, acc) =
                               if j > k then List.rev acc
                               else case V8Col.getOpt src (srcCd, Vector.sub (part, j)) of
                                      NONE => collect (j + 1, acc)
                                    | SOME x => collect (j + 1, x :: acc)
                             val xs = collect (lo', [])
                             val cnt = List.length xs
                             val res =
                               if cnt = 0 then NONE
                               else
                                 case aggOp of
                                   RollSum => SOME (List.foldl Real.+ 0.0 xs)
                                 | RollMean => SOME (List.foldl Real.+ 0.0 xs / Real.fromInt cnt)
                                 | RollMin => SOME (List.foldl (fn (x, m0) =>
                                     if #compare OrdHash.realTotal (x, m0) = LESS then x else m0) (List.hd xs) (List.tl xs))
                                 | RollMax => SOME (List.foldl (fn (x, m0) =>
                                     if #compare OrdHash.realTotal (x, m0) = GREATER then x else m0) (List.hd xs) (List.tl xs))
                                 | RollStd =>
                                     if cnt < 2 then NONE
                                     else
                                       let
                                         val mu = List.foldl Real.+ 0.0 xs / Real.fromInt cnt
                                         val ss = List.foldl (fn (x, s) => let val d = x - mu in s + d * d end) 0.0 xs
                                       in
                                         SOME (Math.sqrt (ss / Real.fromInt (cnt - 1)))
                                       end
                           in
                             Array.update (arr, rk, res);
                             go (k + 1, lo')
                           end
                     end
               in
                 go (0, 0)
               end) (#partitions ctx)
           in
             V8Col.tabulateOpt out n (fn i => Array.sub (arr, i))
           end}
      end
  end

  (* ---- Logical & Physical Plan AST ---- *)

  type scan_source = {
    id : string,
    schema : (string * V8Col.col_kind) list,
    nrows : int,
    columns : V8Col.col_data list,
    fds : FdSet.t,
    onReadCol : (string -> unit) option,
    rejectNaN : bool
  }

  type sqlite_join_clause = {
    how : join_how,
    rightTable : string,
    rightAlias : string,
    on : (string * string) list,
    onPreds : string list
  }

  type sqlite_scan = {
    db : Sqlite.db,
    table : string,
    alias : string,
    schema : (string * V8Col.col_kind option) list,
    tracker : SqliteBridge.step_counter option,
    colSql : (string * string) list,
    selectCols : (string * V8Expr.ast) list option,
    wherePreds : V8Expr.ast list,
    joins : sqlite_join_clause list,
    groupBy : string list option,
    aggs : V8Expr.Agg.spec list,
    orderBy : sort_spec list,
    limit : int option,
    offset : int option,
    distinct : bool,
    rejectNaN : bool
  }

  datatype plan =
      Scan of scan_source * string list option
    | SqliteScan of sqlite_scan
    | Filter of plan * bool V8Expr.expr
    | Project of plan * proj_item list
    | WithCols of plan * proj_item list
    | Join of {
        left : plan,
        right : plan,
        leftOn : string list,
        rightOn : string list,
        how : join_how,
        suffix : string,
        strategy : join_strategy
      }
    | GroupBy of {
        input : plan,
        keys : string list,
        aggs : V8Expr.Agg.spec list,
        maintainOrder : bool
      }
    | Sort of {
        input : plan,
        keys : sort_spec list
      }
    | Window of {
        input : plan,
        partitionBy : string list,
        orderBy : sort_spec list,
        specs : Win.spec list
      }
    | Limit of {
        input : plan,
        offset : int,
        len : int
      }
    | Union of {
        left : plan,
        right : plan,
        all : bool
      }
    | Distinct of {
        input : plan,
        subset : string list option,
        keepFirst : bool
      }
    | AsofJoin of {
        left : plan,
        right : plan,
        by : string list,
        leftOn : string,
        rightOn : string,
        direction : asof_dir_plan,
        tolerance : real option,
        suffix : string
      }
    | Explode of {
        input : plan,
        col : string,
        outer : bool
      }
    | Pivot of {
        input : plan,
        index : string list,
        columns : string,
        values : string,
        agg : string
      }
    | Melt of {
        input : plan,
        idVars : string list,
        valueVars : string list option,
        varName : string,
        valueName : string
      }

  fun dedupPairs (xs : (string * 'a) list) : (string * 'a) list =
    let
      fun go ([], _, acc) = List.rev acc
        | go ((k, v) :: rest, seen, acc) =
            if StringSet.member (seen, k) then go (rest, seen, acc)
            else go (rest, StringSet.add (seen, k), (k, v) :: acc)
    in
      go (xs, StringSet.empty, [])
    end

  fun joinHowStr (h : join_how) : string =
    case h of
      Inner => "Inner" | Left => "Left" | Right => "Right" | Full => "Full"
    | Semi => "Semi" | Anti => "Anti" | Cross => "Cross"

  fun joinStrategyStr (s : join_strategy) : string =
    case s of
      AutoJoin => "Auto"
    | HashJoinBuildLeft => "Hash[build=left]"
    | HashJoinBuildRight => "Hash[build=right]"
    | SortMergeJoin => "SortMerge"
    | CrossJoin => "Cross"

  fun inferAstKind (env : (string * V8Col.col_kind option) list) (a : V8Expr.ast) : V8Col.col_kind option =
    let
      fun lookup s = case List.find (fn (k, _) => k = s) env of SOME (_, kd) => kd | NONE => NONE
      fun numUnify (t1, t2) =
        case (t1, t2) of
          (SOME V8Col.KReal, _) => SOME V8Col.KReal
        | (_, SOME V8Col.KReal) => SOME V8Col.KReal
        | (SOME V8Col.KInt64, _) => SOME V8Col.KInt64
        | (_, SOME V8Col.KInt64) => SOME V8Col.KInt64
        | (SOME V8Col.KInt, SOME V8Col.KInt) => SOME V8Col.KInt
        | (SOME V8Col.KDate, SOME V8Col.KInt) => SOME V8Col.KDate
        | _ => NONE
    in
      case a of
        V8Expr.ACol (s, SOME kd) => (case lookup s of SOME k0 => SOME k0 | NONE => SOME kd)
      | V8Expr.ACol (s, NONE) => lookup s
      | V8Expr.ALit l =>
          (case l of
             V8Expr.LNull => NONE
           | V8Expr.LInt _ => SOME V8Col.KInt
           | V8Expr.LInt64 _ => SOME V8Col.KInt64
           | V8Expr.LReal _ => SOME V8Col.KReal
           | V8Expr.LBool _ => SOME V8Col.KBool
           | V8Expr.LStr _ => SOME V8Col.KString
           | V8Expr.LDate _ => SOME V8Col.KDate
           | V8Expr.LCustom _ => NONE)
      | V8Expr.AUnOp (u, x) =>
          (case u of
             V8Expr.UNeg => inferAstKind env x
           | V8Expr.UAbs => inferAstKind env x
           | V8Expr.UToReal => SOME V8Col.KReal
           | V8Expr.UInt64ToReal => SOME V8Col.KReal
           | V8Expr.URealToInt => SOME V8Col.KInt
           | V8Expr.UToLower => SOME V8Col.KString
           | V8Expr.UToUpper => SOME V8Col.KString
           | V8Expr.UStrLen => SOME V8Col.KInt
           | V8Expr.UDateYear => SOME V8Col.KInt
           | V8Expr.UDateMonth => SOME V8Col.KInt
           | V8Expr.UDateDay => SOME V8Col.KInt
           | _ => SOME V8Col.KBool)
      | V8Expr.ABinOp (b, x, y) =>
          (case b of
             V8Expr.BAdd => numUnify (inferAstKind env x, inferAstKind env y)
           | V8Expr.BSub => numUnify (inferAstKind env x, inferAstKind env y)
           | V8Expr.BMul => numUnify (inferAstKind env x, inferAstKind env y)
           | V8Expr.BDiv => SOME V8Col.KReal
           | V8Expr.BDivInt => SOME V8Col.KInt
           | V8Expr.BMod => SOME V8Col.KInt
           | V8Expr.BStrConcat => SOME V8Col.KString
           | _ => SOME V8Col.KBool)
      | V8Expr.AFillNull (x, d) =>
          (case inferAstKind env x of SOME k => SOME k | NONE => inferAstKind env d)
      | V8Expr.ACoalesce xs =>
          List.foldl (fn (x, acc) => case acc of SOME _ => acc | NONE => inferAstKind env x) NONE xs
      | V8Expr.AIfElse (_, t, f) =>
          (case inferAstKind env t of SOME k => SOME k | NONE => inferAstKind env f)
      | V8Expr.AIsIn _ => SOME V8Col.KBool
      | V8Expr.ABetween _ => SOME V8Col.KBool
      | V8Expr.AAlias (x, _) => inferAstKind env x
      | V8Expr.AUdf _ => NONE
    end

  fun inferSchema (p : plan) : (string * V8Col.col_kind option) list =
    case p of
      Scan (src, NONE) => List.map (fn (n, k) => (n, SOME k)) (#schema src)
    | Scan (src, SOME keep) =>
        List.mapPartial (fn (n, k) =>
          if List.exists (fn s => s = n) keep then SOME (n, SOME k) else NONE) (#schema src)
    | SqliteScan sq =>
        (case #groupBy sq of
           SOME ks =>
             let
               val keyCols = List.map (fn k =>
                 case List.find (fn (n, _) => n = k) (#schema sq) of
                   SOME pair => pair
                 | NONE => (k, NONE)) ks
               val aggCols = List.map (fn a =>
                 (V8Expr.Agg.outName a, SOME (V8Col.anyKind (V8Expr.Agg.outCol a)))) (#aggs sq)
             in
               keyCols @ aggCols
             end
         | NONE =>
             case #selectCols sq of
               NONE => #schema sq
             | SOME projs => List.map (fn (n, a) => (n, inferAstKind (#schema sq) a)) projs)
    | Filter (inp, _) => inferSchema inp
    | Project (inp, items) =>
        let val s0 = inferSchema inp
        in
          List.map (fn it =>
            case #kind it of
              SOME k => (#outName it, SOME k)
            | NONE => (#outName it, inferAstKind s0 (#ast it))) items
        end
    | WithCols (inp, defs) =>
        let
          val s0 = inferSchema inp
          fun applyOne (it, env) =
            let
              val kOpt = case #kind it of SOME k => SOME k | NONE => inferAstKind env (#ast it)
              val nm = #outName it
              fun rep [] = [(nm, kOpt)]
                | rep ((x, t) :: xs) = if x = nm then (nm, kOpt) :: xs else (x, t) :: rep xs
            in
              rep env
            end
        in
          List.foldl applyOne s0 defs
        end
    | Join {left, right, rightOn, how, suffix, ...} =>
        let
          val sl = inferSchema left
          val sr = inferSchema right
          val lNames = List.map #1 sl
        in
          case how of
            Semi => sl
          | Anti => sl
          | _ =>
              let
                val rCols = List.mapPartial (fn (rn, rt) =>
                  if (how = Inner orelse how = Left orelse how = Right)
                     andalso List.exists (fn k => k = rn) rightOn
                     andalso List.exists (fn ln => ln = rn) lNames then NONE
                  else
                    let val outN = if List.exists (fn ln => ln = rn) lNames then rn ^ suffix else rn
                    in SOME (outN, rt) end) sr
              in
                dedupPairs (sl @ rCols)
              end
        end
    | GroupBy {input, keys, aggs, ...} =>
        let
          val s0 = inferSchema input
          val keyCols = List.map (fn k =>
            case List.find (fn (n, _) => n = k) s0 of SOME p0 => p0 | NONE => (k, NONE)) keys
          val aggCols = List.map (fn a =>
            (V8Expr.Agg.outName a, SOME (V8Col.anyKind (V8Expr.Agg.outCol a)))) aggs
        in
          keyCols @ aggCols
        end
    | Sort {input, ...} => inferSchema input
    | Window {input, specs, ...} =>
        let
          val s0 = inferSchema input
          val wCols = List.map (fn sp => (#outName sp, SOME (#kind sp))) specs
        in
          dedupPairs (s0 @ wCols)
        end
    | Limit {input, ...} => inferSchema input
    | Union {left, ...} => inferSchema left
    | Distinct {input, ...} => inferSchema input
    | AsofJoin {left, right, by, rightOn, suffix, ...} =>
        let
          val sl = inferSchema left
          val sr = inferSchema right
          val lNames = List.map #1 sl
          val rCols = List.mapPartial (fn (rn, rt) =>
            if List.exists (fn b => b = rn) by orelse
               (rn = rightOn andalso List.exists (fn ln => ln = rn) lNames) then NONE
            else
              let val outN = if List.exists (fn ln => ln = rn) lNames then rn ^ suffix else rn
              in SOME (outN, rt) end) sr
        in
          dedupPairs (sl @ rCols)
        end
    | Explode {input, col, ...} =>
        List.map (fn (n, t) => if n = col then (n, NONE) else (n, t)) (inferSchema input)
    | Pivot {index, ...} => List.map (fn k => (k, NONE)) index
    | Melt {idVars, varName, valueName, ...} =>
        List.map (fn k => (k, NONE)) idVars @ [(varName, SOME V8Col.KString), (valueName, NONE)]

  fun estimateRows (p : plan) : int option =
    case p of
      Scan (src, _) => SOME (#nrows src)
    | SqliteScan sq => #limit sq
    | Filter (inp, _) => Option.map (fn n => Int.max (1, n div 4)) (estimateRows inp)
    | Project (inp, _) => estimateRows inp
    | WithCols (inp, _) => estimateRows inp
    | Join {left, right, how, ...} =>
        (case (estimateRows left, estimateRows right) of
           (SOME nl, SOME nr) =>
             (case how of
                Semi => SOME (Int.min (nl, nr))
              | Anti => SOME nl
              | Left => SOME nl
              | Right => SOME nr
              | Cross => SOME (nl * nr)
              | _ => SOME (Int.min (nl, nr)))
         | (SOME nl, NONE) => SOME nl
         | (NONE, SOME nr) => SOME nr
         | _ => NONE)
    | GroupBy {input, ...} => Option.map (fn n => Int.max (1, n div 4)) (estimateRows input)
    | Sort {input, ...} => estimateRows input
    | Window {input, ...} => estimateRows input
    | Limit {input, len, ...} =>
        (case estimateRows input of SOME n => SOME (Int.min (n, len)) | NONE => SOME len)
    | Union {left, right, ...} =>
        (case (estimateRows left, estimateRows right) of
           (SOME nl, SOME nr) => SOME (nl + nr)
         | _ => NONE)
    | Distinct {input, ...} => estimateRows input
    | AsofJoin {left, ...} => estimateRows left
    | Explode {input, ...} => estimateRows input
    | Pivot {input, ...} => estimateRows input
    | Melt {input, valueVars, ...} =>
        (case (estimateRows input, valueVars) of
           (SOME n, SOME vs) => SOME (n * List.length vs)
         | _ => NONE)

  (* ---- SQLite SQL Codegen for SqliteScan ---- *)

  fun sqlLit (l : V8Expr.lit) : string =
    case l of
      V8Expr.LNull => "NULL"
    | V8Expr.LInt n => SqliteValue.sqlQuote (SqliteValue.Int (Int64.fromInt n))
    | V8Expr.LInt64 n => SqliteValue.sqlQuote (SqliteValue.Int n)
    | V8Expr.LReal r => SqliteValue.sqlQuote (SqliteValue.Real r)
    | V8Expr.LBool b => if b then "1" else "0"
    | V8Expr.LStr s => SqliteValue.sqlQuote (SqliteValue.Text s)
    | V8Expr.LDate rd => Int.toString rd
    | V8Expr.LCustom _ => raise Fail "sqlLit: custom literal cannot be translated to SQL"

  fun sqlOfAst (colMap : (string * string) list) (a : V8Expr.ast) : string =
    let
      fun lookupCol s =
        case List.find (fn (k, _) => k = s) colMap of
          SOME (_, sqlRef) => sqlRef
        | NONE => SqliteBridge.quoteIdent s
      fun go ex =
        case ex of
          V8Expr.ACol (s, _) => lookupCol s
        | V8Expr.ALit l => sqlLit l
        | V8Expr.AAlias (x, _) => go x
        | V8Expr.AUnOp (u, x) =>
            (case u of
               V8Expr.UNeg => "(-(" ^ go x ^ "))"
             | V8Expr.UAbs => "ABS(" ^ go x ^ ")"
             | V8Expr.UNot => "(NOT COALESCE(" ^ go x ^ ", 0))"
             | V8Expr.UNot3 => "(NOT (" ^ go x ^ "))"
             | V8Expr.UIsNull => "((" ^ go x ^ ") IS NULL)"
             | V8Expr.UIsNotNull => "((" ^ go x ^ ") IS NOT NULL)"
             | V8Expr.UToLower => "LOWER(" ^ go x ^ ")"
             | V8Expr.UToUpper => "UPPER(" ^ go x ^ ")"
             | V8Expr.UStrLen => "LENGTH(" ^ go x ^ ")"
             | V8Expr.UToReal => "CAST(" ^ go x ^ " AS REAL)"
             | V8Expr.UInt64ToReal => "CAST(" ^ go x ^ " AS REAL)"
             | V8Expr.URealToInt => "CAST(" ^ go x ^ " AS INTEGER)"
             | _ => raise Fail "sqlOfAst: unsupported unary op for SQLite")
        | V8Expr.ABinOp (b, x, y) =>
            (case b of
               V8Expr.BAdd => "(" ^ go x ^ " + " ^ go y ^ ")"
             | V8Expr.BSub => "(" ^ go x ^ " - " ^ go y ^ ")"
             | V8Expr.BMul => "(" ^ go x ^ " * " ^ go y ^ ")"
             | V8Expr.BDiv => "(CAST(" ^ go x ^ " AS REAL) / " ^ go y ^ ")"
             | V8Expr.BDivInt => "(" ^ go x ^ " / " ^ go y ^ ")"
             | V8Expr.BMod => "(" ^ go x ^ " % " ^ go y ^ ")"
             | V8Expr.BGt => "(" ^ go x ^ " > " ^ go y ^ ")"
             | V8Expr.BLt => "(" ^ go x ^ " < " ^ go y ^ ")"
             | V8Expr.BGe => "(" ^ go x ^ " >= " ^ go y ^ ")"
             | V8Expr.BLe => "(" ^ go x ^ " <= " ^ go y ^ ")"
             | V8Expr.BGt3 => "(" ^ go x ^ " > " ^ go y ^ ")"
             | V8Expr.BLt3 => "(" ^ go x ^ " < " ^ go y ^ ")"
             | V8Expr.BGe3 => "(" ^ go x ^ " >= " ^ go y ^ ")"
             | V8Expr.BLe3 => "(" ^ go x ^ " <= " ^ go y ^ ")"
             | V8Expr.BEq => "(" ^ go x ^ " = " ^ go y ^ ")"
             | V8Expr.BNeq => "(" ^ go x ^ " <> " ^ go y ^ ")"
             | V8Expr.BEqMissing => "(" ^ go x ^ " IS " ^ go y ^ ")"
             | V8Expr.BEq3 => "(" ^ go x ^ " = " ^ go y ^ ")"
             | V8Expr.BNeq3 => "(" ^ go x ^ " <> " ^ go y ^ ")"
             | V8Expr.BAnd => "(COALESCE(" ^ go x ^ ", 0) AND COALESCE(" ^ go y ^ ", 0))"
             | V8Expr.BOr => "(COALESCE(" ^ go x ^ ", 0) OR COALESCE(" ^ go y ^ ", 0))"
             | V8Expr.BAnd3 => "(" ^ go x ^ " AND " ^ go y ^ ")"
             | V8Expr.BOr3 => "(" ^ go x ^ " OR " ^ go y ^ ")"
             | V8Expr.BStrConcat => "(" ^ go x ^ " || " ^ go y ^ ")"
             | V8Expr.BStrContains => "(INSTR(" ^ go x ^ ", " ^ go y ^ ") > 0)")
        | V8Expr.AFillNull (x, d) => "COALESCE(" ^ go x ^ ", " ^ go d ^ ")"
        | V8Expr.ACoalesce xs => "COALESCE(" ^ String.concatWith ", " (List.map go xs) ^ ")"
        | V8Expr.AIfElse (c, t, f) =>
            "(CASE WHEN " ^ go c ^ " THEN " ^ go t ^ " ELSE " ^ go f ^ " END)"
        | V8Expr.AIsIn (x, ls) =>
            (case ls of
               [] => "0"
             | _ => "(" ^ go x ^ " IN (" ^ String.concatWith ", " (List.map sqlLit ls) ^ "))")
        | V8Expr.ABetween (x, lo, hi) =>
            "(" ^ go x ^ " BETWEEN " ^ go lo ^ " AND " ^ go hi ^ ")"
        | V8Expr.AUdf _ => raise Fail "sqlOfAst: UDF cannot be translated to SQL"
    in
      go a
    end

  fun sqlOfAgg (colMap : (string * string) list) (sp : V8Expr.Agg.spec) : string =
    let
      val outName = V8Expr.Agg.outName sp
      val exprSql =
        case V8Expr.Agg.aggOpOf sp of
          V8Expr.Agg.AggCountAll => "COUNT(*)"
        | V8Expr.Agg.AggCountNonNull a => "COUNT(" ^ sqlOfAst colMap a ^ ")"
        | V8Expr.Agg.AggCountDistinct a => "COUNT(DISTINCT " ^ sqlOfAst colMap a ^ ")"
        | V8Expr.Agg.AggSum (a, _) => "SUM(" ^ sqlOfAst colMap a ^ ")"
        | V8Expr.Agg.AggMean a => "AVG(" ^ sqlOfAst colMap a ^ ")"
        | V8Expr.Agg.AggMin a => "MIN(" ^ sqlOfAst colMap a ^ ")"
        | V8Expr.Agg.AggMax a => "MAX(" ^ sqlOfAst colMap a ^ ")"
        | _ => raise Fail "sqlOfAgg: unsupported aggregate for SQLite pushdown"
    in
      exprSql ^ " AS " ^ SqliteBridge.quoteIdent outName
    end

  fun buildSqliteSql (sq : sqlite_scan) : string * (string * V8Col.col_kind option) list =
    let
      val outSchema = inferSchema (SqliteScan sq)
      val colMap = #colSql sq
      val selectItems =
        case #groupBy sq of
          SOME keys =>
            let
              val keyItems = List.map (fn k =>
                sqlOfAst colMap (V8Expr.ACol (k, NONE)) ^ " AS " ^ SqliteBridge.quoteIdent k) keys
              val aggItems = List.map (sqlOfAgg colMap) (#aggs sq)
            in
              keyItems @ aggItems
            end
        | NONE =>
            (case #selectCols sq of
               NONE =>
                 (case #schema sq of
                    [] => ["1"]
                  | cols => List.map (fn (n, _) =>
                      sqlOfAst colMap (V8Expr.ACol (n, NONE)) ^ " AS " ^ SqliteBridge.quoteIdent n) cols)
             | SOME [] => ["1"]
             | SOME projs =>
                 List.map (fn (outN, a) =>
                   sqlOfAst colMap a ^ " AS " ^ SqliteBridge.quoteIdent outN) projs)
      val distinctKw = if #distinct sq then "DISTINCT " else ""
      val fromClause =
        " FROM " ^ SqliteBridge.quoteIdent (#table sq) ^ " AS " ^ SqliteBridge.quoteIdent (#alias sq)
      val joinClauses =
        String.concat (List.map (fn jc =>
          let
            val kw = case #how jc of Left => " LEFT JOIN " | _ => " INNER JOIN "
            val eqParts = List.map (fn (l, r) => l ^ " = " ^ r) (#on jc)
            val allParts = eqParts @ (#onPreds jc)
            val onCond =
              case allParts of
                [] => "1 = 1"
              | ps => String.concatWith " AND " ps
          in
            kw ^ SqliteBridge.quoteIdent (#rightTable jc) ^ " AS "
            ^ SqliteBridge.quoteIdent (#rightAlias jc) ^ " ON " ^ onCond
          end) (#joins sq))
      val whereClause =
        case #wherePreds sq of
          [] => ""
        | ps => " WHERE " ^ String.concatWith " AND " (List.map (sqlOfAst colMap) ps)
      val groupClause =
        case #groupBy sq of
          NONE => ""
        | SOME [] => ""
        | SOME ks => " GROUP BY " ^ String.concatWith ", " (List.map (fn k =>
            sqlOfAst colMap (V8Expr.ACol (k, NONE))) ks)
      val orderClause =
        case #orderBy sq of
          [] => ""
        | ks =>
            " ORDER BY " ^ String.concatWith ", " (List.map (fn {colName, desc, nullsLast} =>
              let
                val kRef =
                  case (#groupBy sq, #selectCols sq) of
                    (SOME _, _) => SqliteBridge.quoteIdent colName
                  | (NONE, SOME _) => SqliteBridge.quoteIdent colName
                  | (NONE, NONE) => sqlOfAst colMap (V8Expr.ACol (colName, NONE))
              in
                kRef ^ (if desc then " DESC" else " ASC") ^
                (if nullsLast then " NULLS LAST" else " NULLS FIRST")
              end) ks)
      val limitClause =
        case (#limit sq, #offset sq) of
          (NONE, NONE) => ""
        | (SOME l, NONE) => " LIMIT " ^ Int.toString l
        | (SOME l, SOME off) => " LIMIT " ^ Int.toString l ^ " OFFSET " ^ Int.toString off
        | (NONE, SOME off) => " LIMIT -1 OFFSET " ^ Int.toString off
      val sql =
        "SELECT " ^ distinctKw ^ String.concatWith ", " selectItems
        ^ fromClause ^ joinClauses ^ whereClause ^ groupClause ^ orderClause ^ limitClause
    in
      (sql, outSchema)
    end

  fun toDoc (p : plan) : TableFmt.role Pretty.doc =
    let
      fun lineDoc (s : string, children : plan list) : TableFmt.role Pretty.doc =
        case children of
          [] => Pretty.annotate (TableFmt.RoleText, Pretty.text s)
        | _ =>
            Pretty.concat [
              Pretty.annotate (TableFmt.RoleHeader, Pretty.text s),
              Pretty.nest 2 (Pretty.concat (List.map (fn ch =>
                Pretty.concat [Pretty.hardline, Pretty.text "+- ", toDoc ch]) children))
            ]
    in
      case p of
        Scan (src, NONE) =>
          lineDoc ("Scan[" ^ #id src ^ "] cols=* (" ^ Int.toString (#nrows src) ^ " rows)", [])
      | Scan (src, SOME cols) =>
          lineDoc ("Scan[" ^ #id src ^ "] cols=[" ^ String.concatWith ", " cols ^ "] ("
                   ^ Int.toString (#nrows src) ^ " rows)", [])
      | SqliteScan sq =>
          let val (sql, _) = buildSqliteSql sq
          in lineDoc ("SqliteScan[" ^ #table sq ^ "] SQL=(" ^ sql ^ ")", []) end
      | Filter (inp, e) =>
          lineDoc ("Filter(" ^ V8Expr.showExpr e ^ ")", [inp])
      | Project (inp, items) =>
          lineDoc ("Project(" ^ String.concatWith ", " (List.map (fn it =>
            case #ast it of
              V8Expr.ACol (s, _) => if s = #outName it then s else s ^ " AS " ^ #outName it
            | _ => V8Expr.showAst (#ast it) ^ " AS " ^ #outName it) items) ^ ")", [inp])
      | WithCols (inp, defs) =>
          lineDoc ("WithCols(" ^ String.concatWith ", " (List.map (fn it =>
            #outName it ^ " = " ^ V8Expr.showAst (#ast it)) defs) ^ ")", [inp])
      | Join {left, right, leftOn, rightOn, how, strategy, ...} =>
          lineDoc ("Join[" ^ joinHowStr how ^ ", " ^ joinStrategyStr strategy
                   ^ "] on (" ^ String.concatWith ", " leftOn ^ ") = ("
                   ^ String.concatWith ", " rightOn ^ ")", [left, right])
      | GroupBy {input, keys, aggs, ...} =>
          lineDoc ("GroupBy([" ^ String.concatWith ", " keys ^ "], ["
                   ^ String.concatWith ", " (List.map V8Expr.Agg.showAgg aggs) ^ "])", [input])
      | Sort {input, keys} =>
          lineDoc ("Sort([" ^ String.concatWith ", " (List.map (fn sp =>
            #colName sp ^ (if #desc sp then " DESC" else " ASC")) keys) ^ "])", [input])
      | Window {input, partitionBy, orderBy, specs} =>
          lineDoc ("Window(over=[" ^ String.concatWith ", " partitionBy ^ "], order=["
                   ^ String.concatWith ", " (List.map (fn sp =>
                     #colName sp ^ (if #desc sp then " DESC" else " ASC")) orderBy)
                   ^ "], specs=" ^ Int.toString (List.length specs) ^ ")", [input])
      | Limit {input, offset, len} =>
          lineDoc ("Limit(offset=" ^ Int.toString offset ^ ", len=" ^ Int.toString len ^ ")", [input])
      | Union {left, right, all} =>
          lineDoc (if all then "UnionAll" else "UnionDistinct", [left, right])
      | Distinct {input, subset, ...} =>
          let val sub = case subset of NONE => "*" | SOME ks => "[" ^ String.concatWith ", " ks ^ "]"
          in lineDoc ("Distinct(" ^ sub ^ ")", [input]) end
      | AsofJoin {left, right, by, leftOn, rightOn, direction, ...} =>
          let val dirS = case direction of AsofBackward => "backward" | AsofForward => "forward" | AsofNearest => "nearest"
          in lineDoc ("AsofJoin[" ^ dirS ^ "] by=[" ^ String.concatWith ", " by ^ "] "
                      ^ leftOn ^ " ~ " ^ rightOn, [left, right])
          end
      | Explode {input, col, ...} => lineDoc ("Explode(" ^ col ^ ")", [input])
      | Pivot {input, index, columns, values, agg} =>
          lineDoc ("Pivot(index=[" ^ String.concatWith ", " index ^ "], cols=" ^ columns
                   ^ ", vals=" ^ values ^ ", agg=" ^ agg ^ ")", [input])
      | Melt {input, idVars, varName, valueName, ...} =>
          lineDoc ("Melt(id=[" ^ String.concatWith ", " idVars ^ "], " ^ varName ^ "/" ^ valueName ^ ")", [input])
    end

  fun toString (p : plan) : string = Pretty.render 100 (toDoc p)
end
