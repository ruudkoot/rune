(* V8Exec: Vectorized columnar execution engine for V8 plans and streaming
   zero-intermediate-row-list SQLite ingestion (Pure SML '97, zero _prim). *)
structure V8Exec =
struct
  exception ExecError of string

  type frame_data = {
    columns : V8Col.col_data vector,
    nrows : int,
    fds : FdSet.t,
    colIndex : int StringMap.map,
    rejectNaN : bool
  }

  fun buildColIndex (cols : V8Col.col_data vector) : int StringMap.map =
    let
      val n = Vector.length cols
      fun go (i, m) =
        if i >= n then m
        else
          let val nm = V8Col.dataName (Vector.sub (cols, i))
          in
            if StringMap.member (m, nm) then
              raise V8Col.SchemaError ("duplicate column name: '" ^ nm ^ "'")
            else go (i + 1, StringMap.insert (m, nm, i))
          end
    in
      go (0, StringMap.empty)
    end

  fun makeFrame (cols : V8Col.col_data list, nrows : int, fds : FdSet.t, rejectNaN : bool) : frame_data =
    let
      val vec = Vector.fromList cols
      val () = Vector.app (fn cd =>
        if V8Col.dataLen cd <> nrows then
          raise V8Col.LengthMismatch ("column '" ^ V8Col.dataName cd ^ "' length "
                                      ^ Int.toString (V8Col.dataLen cd)
                                      ^ " <> nrows " ^ Int.toString nrows)
        else ()) vec
    in
      {columns = vec,
       nrows = nrows,
       fds = fds,
       colIndex = buildColIndex vec,
       rejectNaN = rejectNaN}
    end

  fun findCol (f : frame_data, nm : string) : V8Col.col_data =
    case StringMap.find (#colIndex f, nm) of
      SOME idx => Vector.sub (#columns f, idx)
    | NONE => raise V8Col.ColumnNotFound ("column '" ^ nm ^ "' not found")

  fun lookupCol (f : frame_data) (nm : string) : V8Col.col_data = findCol (f, nm)

  fun colNames (f : frame_data) : string list =
    List.tabulate (Vector.length (#columns f), fn i =>
      V8Col.dataName (Vector.sub (#columns f, i)))

  fun takeFrame (f : frame_data, idxs : int vector, newFds : FdSet.t) : frame_data =
    {columns = Vector.map (fn cd => V8Col.take (cd, idxs)) (#columns f),
     nrows = Vector.length idxs,
     fds = newFds,
     colIndex = #colIndex f,
     rejectNaN = #rejectNaN f}

  (* ---- Streaming Zero-Boxed-List SQLite Execution ---- *)

  datatype col_acc =
      AccUnknown of {
        name : string,
        rows : SqliteValue.value DynArray.t
      }
    | AccInt of {
        name : string,
        vals : int DynArray.t,
        nulls : int DynArray.t
      }
    | AccInt64 of {
        name : string,
        vals : Int64.int DynArray.t,
        nulls : int DynArray.t
      }
    | AccReal of {
        name : string,
        vals : real DynArray.t,
        nulls : int DynArray.t
      }
    | AccBool of {
        name : string,
        vals : bool DynArray.t,
        nulls : int DynArray.t
      }
    | AccDate of {
        name : string,
        vals : int DynArray.t,
        nulls : int DynArray.t
      }
    | AccStr of {
        name : string,
        vals : string DynArray.t,
        nulls : int DynArray.t
      }

  fun initAcc (nm : string, kdOpt : V8Col.col_kind option) : col_acc =
    case kdOpt of
      SOME V8Col.KInt => AccInt {name = nm, vals = DynArray.new (64, 0), nulls = DynArray.new (4, 0)}
    | SOME V8Col.KInt64 => AccInt64 {name = nm, vals = DynArray.new (64, Int64.fromInt 0), nulls = DynArray.new (4, 0)}
    | SOME V8Col.KReal => AccReal {name = nm, vals = DynArray.new (64, 0.0), nulls = DynArray.new (4, 0)}
    | SOME V8Col.KBool => AccBool {name = nm, vals = DynArray.new (64, false), nulls = DynArray.new (4, 0)}
    | SOME V8Col.KDate => AccDate {name = nm, vals = DynArray.new (64, 0), nulls = DynArray.new (4, 0)}
    | SOME V8Col.KString => AccStr {name = nm, vals = DynArray.new (64, ""), nulls = DynArray.new (4, 0)}
    | _ => AccUnknown {name = nm, rows = DynArray.new (64, SqliteValue.Null)}

  fun pushNullsBitmap (n : int, nulls : int DynArray.t) : Word8Vector.vector option =
    let val m = DynArray.length nulls
    in
      if m = 0 orelse n = 0 then NONE
      else
        let
          val nb = Int.quot (n + 7, 8)
          val arr = Word8Array.array (nb, 0wxFF)
          fun clearBit i =
            let
              val byteIdx = Int.quot (i, 8)
              val mask = Word8.notb (Word8.<< (0w1, Word.fromInt (Int.mod (i, 8))))
            in
              Word8Array.update (arr, byteIdx, Word8.andb (Word8Array.sub (arr, byteIdx), mask))
            end
          fun go k =
            if k >= m then ()
            else (clearBit (DynArray.sub (nulls, k)); go (k + 1))
        in
          go 0;
          SOME (Word8Array.vector arr)
        end
    end

  fun pushSqlVal (acc : col_acc, rowIdx : int, v : SqliteValue.value) : col_acc =
    case acc of
      AccInt {name, vals, nulls} =>
        (case v of
           SqliteValue.Null => (DynArray.push (vals, 0); DynArray.push (nulls, rowIdx); acc)
         | SqliteValue.Int n => (DynArray.push (vals, Int64.toInt n); acc)
         | SqliteValue.Real r =>
             (* Promote Int -> Real on the fly if SQLite returns a float (e.g. AVG/SUM) *)
             let
               val rvals = DynArray.new (Int.max (64, rowIdx + 1), 0.0)
               fun copy i = if i >= rowIdx then () else (DynArray.push (rvals, Real.fromInt (DynArray.sub (vals, i))); copy (i + 1))
             in
               copy 0;
               DynArray.push (rvals, r);
               AccReal {name = name, vals = rvals, nulls = nulls}
             end
         | SqliteValue.Text s =>
             (case Int.fromString s of
                SOME n => (DynArray.push (vals, n); acc)
              | NONE => (DynArray.push (vals, 0); DynArray.push (nulls, rowIdx); acc))
         | _ => (DynArray.push (vals, 0); DynArray.push (nulls, rowIdx); acc))
    | AccInt64 {name, vals, nulls} =>
        (case v of
           SqliteValue.Null => (DynArray.push (vals, Int64.fromInt 0); DynArray.push (nulls, rowIdx); acc)
         | SqliteValue.Int n => (DynArray.push (vals, n); acc)
         | SqliteValue.Real r => (DynArray.push (vals, Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)); acc)
         | _ => (DynArray.push (vals, Int64.fromInt 0); DynArray.push (nulls, rowIdx); acc))
    | AccReal {name, vals, nulls} =>
        (case v of
           SqliteValue.Null => (DynArray.push (vals, 0.0); DynArray.push (nulls, rowIdx); acc)
         | SqliteValue.Real r => (DynArray.push (vals, r); acc)
         | SqliteValue.Int n => (DynArray.push (vals, Real.fromLargeInt (Int64.toLarge n)); acc)
         | SqliteValue.Text s =>
             (case Real.fromString s of
                SOME r => (DynArray.push (vals, r); acc)
              | NONE => (DynArray.push (vals, 0.0); DynArray.push (nulls, rowIdx); acc))
         | _ => (DynArray.push (vals, 0.0); DynArray.push (nulls, rowIdx); acc))
    | AccBool {name, vals, nulls} =>
        (case v of
           SqliteValue.Null => (DynArray.push (vals, false); DynArray.push (nulls, rowIdx); acc)
         | SqliteValue.Int n => (DynArray.push (vals, n <> Int64.fromInt 0); acc)
         | SqliteValue.Text s => (DynArray.push (vals, s = "true" orelse s = "TRUE" orelse s = "1"); acc)
         | _ => (DynArray.push (vals, false); DynArray.push (nulls, rowIdx); acc))
    | AccDate {name, vals, nulls} =>
        (case v of
           SqliteValue.Null => (DynArray.push (vals, 0); DynArray.push (nulls, rowIdx); acc)
         | SqliteValue.Int n => (DynArray.push (vals, Int64.toInt n); acc)
         | SqliteValue.Text s => (DynArray.push (vals, CivilDate.toRataDie (CalendarFormat.fromIsoDate s)); acc)
         | _ => (DynArray.push (vals, 0); DynArray.push (nulls, rowIdx); acc))
    | AccStr {name, vals, nulls} =>
        (case v of
           SqliteValue.Null => (DynArray.push (vals, ""); DynArray.push (nulls, rowIdx); acc)
         | SqliteValue.Text s => (DynArray.push (vals, s); acc)
         | SqliteValue.Int n => (DynArray.push (vals, Int64.toString n); acc)
         | SqliteValue.Real r => (DynArray.push (vals, #show OrdHash.realTotal r); acc)
         | SqliteValue.Blob b => (DynArray.push (vals, Byte.bytesToString b); acc))
    | AccUnknown {name, rows} =>
        (case v of
           SqliteValue.Null => (DynArray.push (rows, v); acc)
         | SqliteValue.Int _ =>
             let
               val vals = DynArray.new (Int.max (64, rowIdx + 1), 0)
               val nulls = DynArray.new (4, 0)
               fun copy i = if i >= rowIdx then () else (DynArray.push (vals, 0); DynArray.push (nulls, i); copy (i + 1))
             in
               copy 0;
               pushSqlVal (AccInt {name = name, vals = vals, nulls = nulls}, rowIdx, v)
             end
         | SqliteValue.Real _ =>
             let
               val vals = DynArray.new (Int.max (64, rowIdx + 1), 0.0)
               val nulls = DynArray.new (4, 0)
               fun copy i = if i >= rowIdx then () else (DynArray.push (vals, 0.0); DynArray.push (nulls, i); copy (i + 1))
             in
               copy 0;
               pushSqlVal (AccReal {name = name, vals = vals, nulls = nulls}, rowIdx, v)
             end
         | SqliteValue.Text _ =>
             let
               val vals = DynArray.new (Int.max (64, rowIdx + 1), "")
               val nulls = DynArray.new (4, 0)
               fun copy i = if i >= rowIdx then () else (DynArray.push (vals, ""); DynArray.push (nulls, i); copy (i + 1))
             in
               copy 0;
               pushSqlVal (AccStr {name = name, vals = vals, nulls = nulls}, rowIdx, v)
             end
         | SqliteValue.Blob _ =>
             let
               val vals = DynArray.new (Int.max (64, rowIdx + 1), "")
               val nulls = DynArray.new (4, 0)
               fun copy i = if i >= rowIdx then () else (DynArray.push (vals, ""); DynArray.push (nulls, i); copy (i + 1))
             in
               copy 0;
               pushSqlVal (AccStr {name = name, vals = vals, nulls = nulls}, rowIdx, v)
             end)

  fun finishAcc (nrows : int, acc : col_acc) : V8Col.col_data =
    case acc of
      AccInt {name, vals, nulls} =>
        let
          val vec = DynArray.toVector vals
          val bm = pushNullsBitmap (nrows, nulls)
        in
          V8Col.makeRawData (name, V8Col.KInt, V8Col.prismInt, nrows, bm, V8Col.SInt vec)
        end
    | AccInt64 {name, vals, nulls} =>
        let
          val vec = Int64Vector.tabulate (nrows, fn i => DynArray.sub (vals, i))
          val bm = pushNullsBitmap (nrows, nulls)
        in
          V8Col.makeRawData (name, V8Col.KInt64, V8Col.prismInt64, nrows, bm, V8Col.SInt64 vec)
        end
    | AccReal {name, vals, nulls} =>
        let
          val vec = RealVector.tabulate (nrows, fn i => DynArray.sub (vals, i))
          val bm = pushNullsBitmap (nrows, nulls)
        in
          V8Col.makeRawData (name, V8Col.KReal, V8Col.prismReal, nrows, bm, V8Col.SReal vec)
        end
    | AccBool {name, vals, nulls} =>
        let
          val bits = V8Col.buildBoolBits (nrows, fn i => DynArray.sub (vals, i))
          val bm = pushNullsBitmap (nrows, nulls)
        in
          V8Col.makeRawData (name, V8Col.KBool, V8Col.prismBool, nrows, bm,
            V8Col.SBool {len = nrows, bits = bits})
        end
    | AccDate {name, vals, nulls} =>
        let
          val vec = DynArray.toVector vals
          val bm = pushNullsBitmap (nrows, nulls)
        in
          V8Col.makeRawData (name, V8Col.KDate, V8Col.prismDate, nrows, bm, V8Col.SDate vec)
        end
    | AccStr {name, vals, nulls} =>
        let
          val bm = pushNullsBitmap (nrows, nulls)
          val store = V8Col.encodeStrings (nrows,
            fn i => case bm of NONE => true | SOME b => V8Col.bitGet (b, i),
            fn i => DynArray.sub (vals, i))
        in
          V8Col.makeRawData (name, V8Col.KString, V8Col.prismString, nrows, bm, store)
        end
    | AccUnknown {name, rows} =>
        let
          val _ = rows
        in
          V8Col.makeNull (V8Col.emptyOfKind (name, V8Col.KString), nrows)
        end

  fun querySqliteDirect {db : Sqlite.db, sql : string, params : SqliteValue.value list,
                         tracker : SqliteBridge.step_counter option,
                         schemaHints : (string * V8Col.col_kind option) list,
                         rejectNaN : bool} : frame_data =
    Sqlite.withStmt (db, sql) (fn st =>
      let
        val () = Sqlite.bindAll (st, params)
        val nc = Sqlite.columnCount st
        val names = List.tabulate (nc, fn i => Sqlite.columnName (st, i))
        fun hintOf nm =
          case List.find (fn (n, _) => n = nm) schemaHints of
            SOME (_, kOpt) => kOpt
          | NONE => NONE
        val accs = Array.fromList (List.map (fn nm => initAcc (nm, hintOf nm)) names)
        fun stepOne () =
          case tracker of
            SOME tr => SqliteBridge.stepCounted tr st
          | NONE => Sqlite.step st
        fun loop ri =
          case stepOne () of
            NONE => ri
          | SOME row =>
              let
                fun pushCol ci =
                  if ci >= nc then ()
                  else (
                    Array.update (accs, ci, pushSqlVal (Array.sub (accs, ci), ri, Sqlite.colValue (row, ci)));
                    pushCol (ci + 1)
                  )
              in
                pushCol 0;
                loop (ri + 1)
              end
        val nrows = loop 0
        val cols = List.tabulate (nc, fn ci => finishAcc (nrows, Array.sub (accs, ci)))
      in
        makeFrame (cols, nrows, FdSet.empty, rejectNaN)
      end)

  fun execAsofJoin (fl : frame_data, fr : frame_data, by : string list,
                    leftOn : string, rightOn : string,
                    direction : 'k V8Plan.asof_dir,
                    tolerance : real option, suffix : string) : frame_data =
    let
      val nl = #nrows fl
      val nr = #nrows fr
      val rejectNaN = #rejectNaN fl orelse #rejectNaN fr
      val lByCols = List.map (fn k => findCol (fl, k)) by
      val rByCols = List.map (fn k => findCol (fr, k)) by
      val lOnCol = findCol (fl, leftOn)
      val rOnCol = findCol (fr, rightOn)
      val () =
        if V8Col.dataPrismId lOnCol <> V8Col.dataPrismId rOnCol then
          raise V8Col.TypeMismatch "asofJoin key columns have incompatible types"
        else ()
      val (_, rGroups) = V8Col.groupBuckets rejectNaN rByCols nr
      val cap = V8Col.nextPow2 (Int.max (16, List.length rGroups * 2))
      val mask = Word.fromInt (cap - 1)
      val gBuckets : (int * int vector) list array = Array.array (cap, [])
      val rByVec = Vector.fromList rByCols
      val lByVec = Vector.fromList lByCols
      val rOnCmp = V8Col.mkColCmp (rOnCol, false, true)
      val () = List.app (fn rVec =>
        let
          val m = Vector.length rVec
          val rep = Vector.sub (rVec, 0)
          val validRows = List.filter (fn r => not (V8Col.isNullAt (rOnCol, r)))
                            (List.tabulate (m, fn k => Vector.sub (rVec, k)))
          val arr = Array.fromList validRows
          val () = ArraySort.sort (fn (i, j) =>
            case rOnCmp (i, j) of EQUAL => Int.compare (i, j) | ord => ord) arr
          val h = if List.null by then 0w1 else V8Col.hashRowVec (rByVec, rep)
          val bk = Word.toInt (Word.andb (h, mask))
        in
          Array.update (gBuckets, bk, (rep, Array.vector arr) :: Array.sub (gBuckets, bk))
        end) rGroups
      fun findRightPart (rowA : int) : int vector option =
        let
          val h = if List.null by then 0w1 else V8Col.hashRowVec (lByVec, rowA)
          val bk = Word.toInt (Word.andb (h, mask))
          fun go [] = NONE
            | go ((rep, vec) :: rest) =
                if List.null by orelse V8Col.compareRowsVec (lByVec, rowA, rByVec, rep) = EQUAL then
                  SOME vec
                else go rest
        in
          go (Array.sub (gBuckets, bk))
        end
      fun withinTol (li : int, ri : int) : bool =
        case tolerance of
          NONE => true
        | SOME tol =>
            case (V8Col.toRealOptAt (lOnCol, li), V8Col.toRealOptAt (rOnCol, ri)) of
              (SOME a, SOME b) => Real.abs (a - b) <= tol
            | _ => true
      fun distOf (li : int, ri : int) : real =
        case (V8Col.toRealOptAt (lOnCol, li), V8Col.toRealOptAt (rOnCol, ri)) of
          (SOME a, SOME b) => Real.abs (a - b)
        | _ => 0.0
      fun matchRow (li : int) : int =
        if V8Col.isNullAt (lOnCol, li) then ~1
        else
          case findRightPart li of
            NONE => ~1
          | SOME rVec =>
              let
                val m = Vector.length rVec
                fun bsearchLastLe (lo, hi, best) =
                  if lo > hi then best
                  else
                    let val mid = Int.quot (lo + hi, 2)
                        val rj = Vector.sub (rVec, mid)
                    in case V8Col.compareCross (rOnCol, rj, lOnCol, li) of
                         GREATER => bsearchLastLe (lo, mid - 1, best)
                       | _ => bsearchLastLe (mid + 1, hi, SOME mid)
                    end
                fun bsearchFirstGe (lo, hi, best) =
                  if lo > hi then best
                  else
                    let val mid = Int.quot (lo + hi, 2)
                        val rj = Vector.sub (rVec, mid)
                    in case V8Col.compareCross (rOnCol, rj, lOnCol, li) of
                         LESS => bsearchFirstGe (mid + 1, hi, best)
                       | _ => bsearchFirstGe (lo, mid - 1, SOME mid)
                    end
                val posOpt =
                  if m = 0 then NONE
                  else
                    case direction of
                      V8Plan.Backward => bsearchLastLe (0, m - 1, NONE)
                    | V8Plan.Forward => bsearchFirstGe (0, m - 1, NONE)
                    | V8Plan.Nearest _ =>
                        let
                          val bOpt = bsearchLastLe (0, m - 1, NONE)
                          val fOpt = bsearchFirstGe (0, m - 1, NONE)
                        in
                          case (bOpt, fOpt) of
                            (NONE, x) => x
                          | (x, NONE) => x
                          | (SOME bi, SOME fi) =>
                              if distOf (li, Vector.sub (rVec, bi)) <= distOf (li, Vector.sub (rVec, fi))
                              then SOME bi else SOME fi
                        end
              in
                case posOpt of
                  NONE => ~1
                | SOME pos =>
                    let val rj = Vector.sub (rVec, pos)
                    in if withinTol (li, rj) then rj else ~1 end
              end
      val rTake = Vector.tabulate (nl, matchRow)
      val leftNames = colNames fl
      val rOutCols =
        List.mapPartial (fn i =>
          let
            val rc = Vector.sub (#columns fr, i)
            val rn = V8Col.dataName rc
          in
            if List.exists (fn b => b = rn) by orelse
               (rn = rightOn andalso List.exists (fn ln => ln = rn) leftNames) then NONE
            else
              let val outN = if List.exists (fn ln => ln = rn) leftNames then rn ^ suffix else rn
              in SOME (V8Col.renameData (V8Col.takeOptRaw (rc, rTake), outN)) end
          end) (List.tabulate (Vector.length (#columns fr), fn i => i))
      val lCols = List.tabulate (Vector.length (#columns fl), fn i => Vector.sub (#columns fl, i))
      val outFds = FdSet.propagateLeftJoin {left = #fds fl, leftAttrs = FdSet.setFromList leftNames}
    in
      makeFrame (lCols @ rOutCols, nl, outFds, rejectNaN)
    end

  (* ---- Plan Execution ---- *)

  fun exec (p : V8Plan.plan) : frame_data =
    case p of
      V8Plan.Scan (src, keepOpt) =>
        let
          val keptCols =
            case keepOpt of
              NONE => #columns src
            | SOME ks => List.filter (fn cd => List.exists (fn k => k = V8Col.dataName cd) ks) (#columns src)
          val () =
            case #onReadCol src of
              NONE => ()
            | SOME cb => List.app (fn cd => cb (V8Col.dataName cd)) keptCols
          val fds' =
            case keepOpt of
              NONE => #fds src
            | SOME ks =>
                FdSet.propagateProject {
                  universe = FdSet.setFromList (List.map #1 (#schema src)),
                  keep = FdSet.setFromList ks,
                  fds = #fds src
                }
        in
          makeFrame (keptCols, #nrows src, fds', #rejectNaN src)
        end
    | V8Plan.SqliteScan sq =>
        let
          val (sql, outSchema) = V8Plan.buildSqliteSql sq
          val fOut = querySqliteDirect {
            db = #db sq, sql = sql, params = [],
            tracker = #tracker sq,
            schemaHints = outSchema,
            rejectNaN = #rejectNaN sq
          }
        in
          if List.null outSchema then
            makeFrame ([], #nrows fOut, FdSet.empty, #rejectNaN fOut)
          else fOut
        end
    | V8Plan.Filter (inp, pred) =>
        let
          val f0 = exec inp
          val idxs = V8Expr.filterIndices (pred, lookupCol f0, #nrows f0)
          val fds' = FdSet.propagateSelect (#fds f0, V8Expr.selectHints pred)
        in
          takeFrame (f0, idxs, fds')
        end
    | V8Plan.Project (inp, items) =>
        let
          val f0 = exec inp
          val lu = lookupCol f0
          val n = #nrows f0
          val cols' = List.map (fn it => V8Plan.evalProjItem it lu n) items
          val u = FdSet.setFromList (colNames f0)
          val keepSet = FdSet.setFromList (List.mapPartial (fn it =>
            case #ast it of
              V8Expr.ACol (s, _) => if s = #outName it then SOME s else NONE
            | _ => NONE) items)
          val fds0 = FdSet.propagateProject {universe = u, keep = keepSet, fds = #fds f0}
          val fds' =
            List.foldl (fn (it, acc) =>
              case #ast it of
                V8Expr.ACol (s, _) =>
                  if s = #outName it then acc
                  else FdSet.propagateExtend {fds = acc, deps = FdSet.setFromList [s], newAttr = #outName it}
              | a => FdSet.propagateExtend {fds = acc, deps = FdSet.setFromList (V8Expr.astDeps a), newAttr = #outName it})
              fds0 items
        in
          makeFrame (cols', n, fds', #rejectNaN f0)
        end
    | V8Plan.WithCols (inp, defs) =>
        let
          val f0 = exec inp
          val n = #nrows f0
          fun applyOne (it, curF) =
            let
              val nm = #outName it
              val c = V8Plan.evalProjItem it (lookupCol curF) n
              val depsSet = FdSet.setFromList (V8Expr.astDeps (#ast it))
              val oldCols = List.tabulate (Vector.length (#columns curF), fn i =>
                Vector.sub (#columns curF, i))
              val existed = StringMap.member (#colIndex curF, nm)
              val cols' =
                if existed then
                  List.map (fn cd => if V8Col.dataName cd = nm then c else cd) oldCols
                else
                  oldCols @ [c]
              val fds' =
                if existed then
                  let
                    val u = FdSet.setFromList (colNames curF)
                    val keepOld = FdSet.setDiff (u, FdSet.setFromList [nm])
                    val clean = FdSet.propagateProject {universe = u, keep = keepOld, fds = #fds curF}
                  in
                    FdSet.propagateExtend {fds = clean, deps = depsSet, newAttr = nm}
                  end
                else
                  FdSet.propagateExtend {fds = #fds curF, deps = depsSet, newAttr = nm}
            in
              makeFrame (cols', n, fds', #rejectNaN curF)
            end
        in
          List.foldl applyOne f0 defs
        end
    | V8Plan.Join {left, right, leftOn, rightOn, how, suffix, strategy} =>
        execJoin (exec left, exec right, leftOn, rightOn, how, suffix, strategy)
    | V8Plan.GroupBy {input, keys, aggs, maintainOrder = _} =>
        execGroupBy (exec input, keys, aggs)
    | V8Plan.Sort {input, keys} =>
        execSort (exec input, keys)
    | V8Plan.Window {input, partitionBy, orderBy, specs} =>
        execWindow (exec input, partitionBy, orderBy, specs)
    | V8Plan.Limit {input, offset, len} =>
        let
          val f0 = exec input
          val n = #nrows f0
          val off = Int.max (0, Int.min (n, offset))
          val actual = Int.max (0, Int.min (len, n - off))
          val cols' = Vector.map (fn cd => V8Col.slice (cd, off, actual)) (#columns f0)
        in
          {columns = cols', nrows = actual, fds = #fds f0, colIndex = #colIndex f0, rejectNaN = #rejectNaN f0}
        end
    | V8Plan.Union {left, right, all} =>
        let
          val fl = exec left
          val fr = exec right
          val nlCols = Vector.length (#columns fl)
          val nrCols = Vector.length (#columns fr)
          val () = if nlCols <> nrCols then raise ExecError "union column count mismatch" else ()
          val cols' = List.tabulate (nlCols, fn ci =>
            V8Col.concat [Vector.sub (#columns fl, ci), Vector.sub (#columns fr, ci)])
          val u = FdSet.setFromList (colNames fl)
          val outFds = FdSet.propagateUnion {universe = u, left = #fds fl, right = #fds fr}
          val combined = makeFrame (cols', #nrows fl + #nrows fr, outFds, #rejectNaN fl orelse #rejectNaN fr)
        in
          if all then combined else execDistinct (combined, NONE, true)
        end
    | V8Plan.Distinct {input, subset, keepFirst} =>
        execDistinct (exec input, subset, keepFirst)
    | V8Plan.AsofJoin {left, right, by, leftOn, rightOn, direction, tolerance, suffix} =>
        let
          val dir = case direction of
                      V8Plan.AsofBackward => V8Plan.Backward
                    | V8Plan.AsofForward => V8Plan.Forward
                    | V8Plan.AsofNearest =>
                        V8Plan.Nearest (fn (x, y) => Real.abs (x - y))
        in
          execAsofJoin (exec left, exec right, by, leftOn, rightOn, dir, tolerance, suffix)
        end
    | V8Plan.Explode {input, col, outer} =>
        execExplode (exec input, col, outer)
    | V8Plan.Pivot {input, index, columns, values, agg} =>
        execPivot (exec input, index, columns, values, agg)
    | V8Plan.Melt {input, idVars, valueVars, varName, valueName} =>
        execMelt (exec input, idVars, valueVars, varName, valueName)

  and execJoin (fl : frame_data, fr : frame_data,
                leftOn : string list, rightOn : string list,
                how : V8Plan.join_how, suffix : string,
                strategy : V8Plan.join_strategy) : frame_data =
    let
      val rejectNaN = #rejectNaN fl orelse #rejectNaN fr
      val nl = #nrows fl
      val nr = #nrows fr
      val lKeyCols = List.map (fn k => findCol (fl, k)) leftOn
      val rKeyCols = List.map (fn k => findCol (fr, k)) rightOn
      val leftNames = colNames fl
      val nRCols = Vector.length (#columns fr)
      val keptRightMeta =
        case how of
          V8Plan.Semi => []
        | V8Plan.Anti => []
        | _ =>
            let
              fun go (i, acc) =
                if i >= nRCols then List.rev acc
                else
                  let
                    val rc = Vector.sub (#columns fr, i)
                    val rn = V8Col.dataName rc
                  in
                    if (how = V8Plan.Inner orelse how = V8Plan.Left orelse how = V8Plan.Right)
                       andalso List.exists (fn k => k = rn) rightOn
                       andalso List.exists (fn ln => ln = rn) leftNames then
                      go (i + 1, acc)
                    else
                      let val outN = if List.exists (fn ln => ln = rn) leftNames then rn ^ suffix else rn
                      in go (i + 1, (rc, outN) :: acc) end
                  end
            in
              go (0, [])
            end
      val pairs = ListPair.zip (leftOn, rightOn)
      val outFds =
        case how of
          V8Plan.Inner => FdSet.propagateJoin {left = #fds fl, right = #fds fr, eqPairs = pairs}
        | V8Plan.Left => FdSet.propagateLeftJoin {left = #fds fl, leftAttrs = FdSet.setFromList leftNames}
        | V8Plan.Semi => #fds fl
        | V8Plan.Anti => #fds fl
        | V8Plan.Cross => FdSet.propagateJoin {left = #fds fl, right = #fds fr, eqPairs = []}
        | _ => FdSet.empty
      fun emitTaken (lTake : int vector, rTake : int vector, useOpt : bool) : frame_data =
        let
          val lOut = List.tabulate (Vector.length (#columns fl), fn i =>
            let val lc = Vector.sub (#columns fl, i)
            in if useOpt then V8Col.takeOptRaw (lc, lTake) else V8Col.take (lc, lTake) end)
          val rOut = List.map (fn (rc, outN) =>
            let val taken = if useOpt then V8Col.takeOptRaw (rc, rTake) else V8Col.take (rc, rTake)
            in V8Col.renameData (taken, outN) end) keptRightMeta
        in
          makeFrame (lOut @ rOut, Vector.length lTake, outFds, rejectNaN)
        end
    in
      case how of
        V8Plan.Cross =>
          let
            val total = nl * nr
            val lTake = Vector.tabulate (total, fn k => Int.quot (k, nr))
            val rTake = Vector.tabulate (total, fn k => Int.mod (k, nr))
          in
            emitTaken (lTake, rTake, false)
          end
      | V8Plan.Semi =>
          let
            val keep = V8Col.semiOrAntiIdxs {rejectNaN = rejectNaN, skipNulls = true, keepMatched = true}
                         (lKeyCols, nl, rKeyCols, nr)
          in
            takeFrame (fl, keep, outFds)
          end
      | V8Plan.Anti =>
          let
            val keep = V8Col.semiOrAntiIdxs {rejectNaN = rejectNaN, skipNulls = true, keepMatched = false}
                         (lKeyCols, nl, rKeyCols, nr)
          in
            takeFrame (fl, keep, outFds)
          end
      | V8Plan.Inner =>
          (case strategy of
             V8Plan.SortMergeJoin =>
               let
                 val lVec = Vector.fromList lKeyCols
                 val rVec = Vector.fromList rKeyCols
                 val lOut = DynArray.new (Int.max (16, nl), 0)
                 val rOut = DynArray.new (Int.max (16, nl), 0)
                 fun advL (li, ri) =
                   if li >= nl orelse ri >= nr then ()
                   else if V8Col.rowHasNullVec (lVec, li) then advL (li + 1, ri)
                   else if V8Col.rowHasNullVec (rVec, ri) then advL (li, ri + 1)
                   else
                     case V8Col.compareRowsVec (lVec, li, rVec, ri) of
                       LESS => advL (li + 1, ri)
                     | GREATER => advL (li, ri + 1)
                     | EQUAL =>
                         let
                           fun spanL k =
                             if k < nl andalso not (V8Col.rowHasNullVec (lVec, k)) andalso
                                V8Col.compareSameVec (lVec, li, k) = EQUAL then spanL (k + 1)
                             else k
                           fun spanR k =
                             if k < nr andalso not (V8Col.rowHasNullVec (rVec, k)) andalso
                                V8Col.compareSameVec (rVec, ri, k) = EQUAL then spanR (k + 1)
                             else k
                           val liEnd = spanL (li + 1)
                           val riEnd = spanR (ri + 1)
                           fun emitL i =
                             if i >= liEnd then ()
                             else
                               let fun emitR j =
                                     if j >= riEnd then ()
                                     else (DynArray.push (lOut, i); DynArray.push (rOut, j); emitR (j + 1))
                               in emitR ri; emitL (i + 1) end
                         in
                           emitL li;
                           advL (liEnd, riEnd)
                         end
               in
                 advL (0, 0);
                 emitTaken (DynArray.toVector lOut, DynArray.toVector rOut, false)
               end
           | V8Plan.HashJoinBuildLeft =>
               let
                 val (rTake, lTake) =
                   V8Col.equijoinIdxs {rejectNaN = rejectNaN, skipNulls = true}
                     (rKeyCols, nr, lKeyCols, nl)
               in
                 emitTaken (lTake, rTake, false)
               end
           | _ =>
               let
                 val (lTake, rTake) =
                   V8Col.equijoinIdxs {rejectNaN = rejectNaN, skipNulls = true}
                     (lKeyCols, nl, rKeyCols, nr)
               in
                 emitTaken (lTake, rTake, false)
               end)
      | V8Plan.Left =>
          let
            val (lTake, rTake) =
              V8Col.leftJoinIdxs {rejectNaN = rejectNaN, skipNulls = true}
                (lKeyCols, nl, rKeyCols, nr)
          in
            emitTaken (lTake, rTake, true)
          end
      | V8Plan.Right =>
          let
            val (rTake, lTake) =
              V8Col.leftJoinIdxs {rejectNaN = rejectNaN, skipNulls = true}
                (rKeyCols, nr, lKeyCols, nl)
            val m = Vector.length lTake
            val lOut = List.tabulate (Vector.length (#columns fl), fn i =>
              let
                val lc = Vector.sub (#columns fl, i)
                val ln = V8Col.dataName lc
                fun findRk ([], []) = NONE
                  | findRk (lk :: lks, rk :: rks) = if lk = ln then SOME (findCol (fr, rk)) else findRk (lks, rks)
                  | findRk _ = NONE
              in
                case findRk (leftOn, rightOn) of
                  NONE => V8Col.takeOptRaw (lc, lTake)
                | SOME rkc =>
                    let
                      val combined = V8Col.concat [lc, V8Col.renameData (rkc, ln)]
                      val idxs = Vector.tabulate (m, fn k =>
                        let val li = Vector.sub (lTake, k)
                        in if li >= 0 then li else nl + Vector.sub (rTake, k) end)
                    in
                      V8Col.take (combined, idxs)
                    end
              end)
            val rOut = List.map (fn (rc, outN) =>
              V8Col.renameData (V8Col.takeOptRaw (rc, rTake), outN)) keptRightMeta
          in
            makeFrame (lOut @ rOut, m, outFds, rejectNaN)
          end
      | V8Plan.Full =>
          let
            val (lTake, rTake) =
              V8Col.fullJoinIdxs {rejectNaN = rejectNaN, skipNulls = true}
                (lKeyCols, nl, rKeyCols, nr)
            val m = Vector.length lTake
            val samePairs = List.filter (fn (lc, rc) => lc = rc) pairs
            val lOut = List.tabulate (Vector.length (#columns fl), fn i =>
              let
                val lc = Vector.sub (#columns fl, i)
                val ln = V8Col.dataName lc
              in
                if List.exists (fn (k, _) => k = ln) samePairs then
                  let
                    val rkc = findCol (fr, ln)
                    val combined = V8Col.concat [lc, rkc]
                    val idxs = Vector.tabulate (m, fn k =>
                      let val li = Vector.sub (lTake, k)
                          val ri = Vector.sub (rTake, k)
                      in if li >= 0 then li else if ri >= 0 then nl + ri else ~1 end)
                  in
                    V8Col.takeOptRaw (combined, idxs)
                  end
                else
                  V8Col.takeOptRaw (lc, lTake)
              end)
            val rOut = List.map (fn (rc, outN) =>
              V8Col.renameData (V8Col.takeOptRaw (rc, rTake), outN)) keptRightMeta
          in
            makeFrame (lOut @ rOut, m, outFds, rejectNaN)
          end
    end

  (* Fast streaming group-by aggregate execution for common unboxed aggregates *)
  and tryFastStreamingAgg (f0 : frame_data, rowToGid : int array, ng : int)
                          (sp : V8Expr.Agg.spec) : V8Col.col_data option =
    let
      val n = #nrows f0
      val outName = V8Expr.Agg.outName sp
    in
      case V8Expr.Agg.aggOpOf sp of
        V8Expr.Agg.AggCountAll =>
          let
            val cnts = Array.array (ng, 0)
            fun go r =
              if r >= n then ()
              else (let val g = Array.sub (rowToGid, r)
                    in Array.update (cnts, g, Array.sub (cnts, g) + 1) end;
                    go (r + 1))
          in
            go 0;
            SOME (V8Col.ofIntVector outName (Vector.tabulate (ng, fn g => Array.sub (cnts, g))))
          end
      | V8Expr.Agg.AggSum (V8Expr.ACol (srcNm, _), _) =>
          let val cd = findCol (f0, srcNm)
          in
            case (V8Col.dataValidity cd, V8Col.dataStore cd) of
              (NONE, V8Col.SReal rv) =>
                let
                  val sums = RealArray.array (ng, 0.0)
                  fun go r =
                    if r >= n then ()
                    else (let val g = Array.sub (rowToGid, r)
                          in RealArray.update (sums, g, RealArray.sub (sums, g) + RealVector.sub (rv, r)) end;
                          go (r + 1))
                in
                  go 0;
                  SOME (V8Col.ofRealVector outName (RealArray.vector sums))
                end
            | (NONE, V8Col.SInt iv) =>
                let
                  val sums = Array.array (ng, 0)
                  fun go r =
                    if r >= n then ()
                    else (let val g = Array.sub (rowToGid, r)
                          in Array.update (sums, g, Array.sub (sums, g) + Vector.sub (iv, r)) end;
                          go (r + 1))
                in
                  go 0;
                  SOME (V8Col.ofIntVector outName (Array.vector sums))
                end
            | _ => NONE
          end
      | V8Expr.Agg.AggMean (V8Expr.ACol (srcNm, _)) =>
          let val cd = findCol (f0, srcNm)
          in
            case (V8Col.dataValidity cd, V8Col.dataStore cd) of
              (NONE, V8Col.SReal rv) =>
                let
                  val sums = RealArray.array (ng, 0.0)
                  val cnts = Array.array (ng, 0)
                  fun go r =
                    if r >= n then ()
                    else (let val g = Array.sub (rowToGid, r)
                          in RealArray.update (sums, g, RealArray.sub (sums, g) + RealVector.sub (rv, r));
                             Array.update (cnts, g, Array.sub (cnts, g) + 1) end;
                          go (r + 1))
                in
                  go 0;
                  SOME (V8Col.ofRealVector outName (RealVector.tabulate (ng, fn g =>
                    RealArray.sub (sums, g) / Real.fromInt (Array.sub (cnts, g)))))
                end
            | _ => NONE
          end
      | V8Expr.Agg.AggStd (V8Expr.ACol (srcNm, _)) =>
          let val cd = findCol (f0, srcNm)
          in
            case (V8Col.dataValidity cd, V8Col.dataStore cd) of
              (NONE, V8Col.SReal rv) =>
                let
                  val cnts = Array.array (ng, 0)
                  val means = RealArray.array (ng, 0.0)
                  val m2s = RealArray.array (ng, 0.0)
                  fun go r =
                    if r >= n then ()
                    else
                      let
                        val g = Array.sub (rowToGid, r)
                        val x = RealVector.sub (rv, r)
                        val k = Array.sub (cnts, g) + 1
                        val mu = RealArray.sub (means, g)
                        val d1 = x - mu
                        val mu' = mu + d1 / Real.fromInt k
                        val d2 = x - mu'
                      in
                        Array.update (cnts, g, k);
                        RealArray.update (means, g, mu');
                        RealArray.update (m2s, g, RealArray.sub (m2s, g) + d1 * d2);
                        go (r + 1)
                      end
                in
                  go 0;
                  SOME (V8Col.tabulateOpt (V8Col.real outName) ng (fn g =>
                    let val k = Array.sub (cnts, g)
                    in if k < 2 then NONE else SOME (Math.sqrt (RealArray.sub (m2s, g) / Real.fromInt (k - 1))) end))
                end
            | _ => NONE
          end
      | _ => NONE
    end

  and execGroupBy (f0 : frame_data, keys : string list, aggs : V8Expr.Agg.spec list) : frame_data =
    let
      val n = #nrows f0
      val rejectNaN = #rejectNaN f0
      val keyCols = List.map (fn k => findCol (f0, k)) keys
      val u = FdSet.setFromList (colNames f0)
      val bySet = FdSet.setFromList keys
      val aggSet = FdSet.setFromList (List.map V8Expr.Agg.outName aggs)
      val outFds = FdSet.propagateGroup {universe = u, by = bySet, aggs = aggSet, fds = #fds f0}
      val lu = lookupCol f0
    in
      if List.null keys then
        let
          val allIdxs = Vector.tabulate (n, fn i => i)
          val aggCols = List.map (fn a => (#compute a) lu [allIdxs]) aggs
        in
          makeFrame (aggCols, 1, outFds, rejectNaN)
        end
      else if n = 0 then
        let
          val emptyKeys = List.map (fn cd => V8Col.take (cd, Vector.fromList [])) keyCols
          val emptyAggs = List.map (fn a => (#compute a) lu []) aggs
        in
          makeFrame (emptyKeys @ emptyAggs, 0, outFds, rejectNaN)
        end
      else
        let
          val (repVec, rowToGid, ng) = V8Col.groupRowsSpecialized rejectNaN keyCols n
          val outKeyCols = List.map (fn cd => V8Col.take (cd, repVec)) keyCols
          val fastResults = List.map (tryFastStreamingAgg (f0, rowToGid, ng)) aggs
          val needBuckets = List.exists (fn opt => not (Option.isSome opt)) fastResults
          val bucketsOpt =
            if not needBuckets then NONE
            else
              let
                val counts = Array.array (ng, 0)
                val () =
                  let fun cGo r = if r >= n then () else (let val g = Array.sub (rowToGid, r) in Array.update (counts, g, Array.sub (counts, g) + 1) end; cGo (r + 1))
                  in cGo 0 end
                val bs = Array.tabulate (ng, fn g => Array.array (Array.sub (counts, g), 0))
                val curs = Array.array (ng, 0)
                val () =
                  let fun fGo r = if r >= n then () else (let val g = Array.sub (rowToGid, r) val p = Array.sub (curs, g) in Array.update (Array.sub (bs, g), p, r); Array.update (curs, g, p + 1) end; fGo (r + 1))
                  in fGo 0 end
              in
                SOME (List.tabulate (ng, fn g => Array.vector (Array.sub (bs, g))))
              end
          val outAggCols =
            ListPair.map (fn (sp, fastOpt) =>
              case fastOpt of
                SOME cd => cd
              | NONE => (#compute sp) lu (Option.valOf bucketsOpt)) (aggs, fastResults)
        in
          makeFrame (outKeyCols @ outAggCols, ng, outFds, rejectNaN)
        end
    end

  and execSort (f0 : frame_data, keys : V8Plan.sort_spec list) : frame_data =
    let
      val keySpecs = List.map (fn sp =>
        (findCol (f0, #colName sp), #desc sp, #nullsLast sp)) keys
      val idxs = V8Col.sortIdxs (#rejectNaN f0) keySpecs (#nrows f0) true
    in
      takeFrame (f0, idxs, #fds f0)
    end

  and execDistinct (f0 : frame_data, subset : string list option, keepFirst : bool) : frame_data =
    let
      val keyCols =
        case subset of
          NONE => List.tabulate (Vector.length (#columns f0), fn i => Vector.sub (#columns f0, i))
        | SOME ks => List.map (fn k => findCol (f0, k)) ks
      val idxs = V8Col.distinctIdxs (#rejectNaN f0) keyCols (#nrows f0) keepFirst
      val fds' =
        case subset of
          NONE => #fds f0
        | SOME ks =>
            let val u = FdSet.setFromList (colNames f0)
            in FdSet.canonicalCover (FdSet.fromList ({lhs = FdSet.setFromList ks, rhs = u} :: FdSet.toList (#fds f0))) end
    in
      takeFrame (f0, idxs, fds')
    end

  and execWindow (f0 : frame_data, partitionBy : string list,
                  orderBy : V8Plan.sort_spec list, specs : V8Plan.Win.spec list) : frame_data =
    let
      val n = #nrows f0
      val rejectNaN = #rejectNaN f0
      val partCols = List.map (fn k => findCol (f0, k)) partitionBy
      val orderSpecs = List.map (fn sp => (findCol (f0, #colName sp), #desc sp, #nullsLast sp)) orderBy
      val (_, groups) =
        if List.null partCols then
          (Vector.fromList [0], if n = 0 then [] else [Vector.tabulate (n, fn i => i)])
        else
          V8Col.groupBuckets rejectNaN partCols n
      val orderCmps = List.map V8Col.mkColCmp orderSpecs
      fun cmpRows (i, j) =
        let
          fun go [] = Int.compare (i, j)
            | go (c :: rest) = case c (i, j) of EQUAL => go rest | ord => ord
        in
          go orderCmps
        end
      val sortedParts =
        List.map (fn gVec =>
          if List.null orderSpecs then gVec
          else
            let
              val arr = Array.tabulate (Vector.length gVec, fn k => Vector.sub (gVec, k))
            in
              ArraySort.sort cmpRows arr;
              Array.vector arr
            end) groups
      val concatOrder = Vector.concat sortedParts
      val baseFrame = takeFrame (f0, concatOrder, #fds f0)
      val baseOrderSpecs = List.map (fn sp => (findCol (baseFrame, #colName sp), #desc sp, #nullsLast sp)) orderBy
      val baseOrderCmps = List.map V8Col.mkColCmp baseOrderSpecs
      fun tied (i, j) =
        let fun go [] = true | go (c :: rest) = case c (i, j) of EQUAL => go rest | _ => false
        in go baseOrderCmps end
      val (_, newPartitionsRev) =
        List.foldl (fn (g, (off, acc)) =>
          let val len = Vector.length g
          in (off + len, Vector.tabulate (len, fn k => off + k) :: acc) end)
          (0, []) sortedParts
      val ctx : V8Plan.Win.ctx = {
        lookup = lookupCol baseFrame,
        nrows = Vector.length concatOrder,
        partitions = List.rev newPartitionsRev,
        tied = tied
      }
      val winCols = List.map (fn sp => (#eval sp) ctx) specs
      val baseColsList = List.tabulate (Vector.length (#columns baseFrame), fn i =>
        Vector.sub (#columns baseFrame, i))
      fun mergeCols ([], newCs) = newCs
        | mergeCols (c :: cs, newCs) =
            let val nm = V8Col.dataName c
            in
              case List.find (fn nc => V8Col.dataName nc = nm) newCs of
                SOME nc => nc :: mergeCols (cs, List.filter (fn x => V8Col.dataName x <> nm) newCs)
              | NONE => c :: mergeCols (cs, newCs)
            end
    in
      makeFrame (mergeCols (baseColsList, winCols), Vector.length concatOrder, #fds f0, rejectNaN)
    end

  and execExplode (f0 : frame_data, col : string, outer : bool) : frame_data =
    let
      val _ = (f0, col, outer)
    in
      raise ExecError "Plan.Explode: use V8.explode (listCol, elemCol) for typed list columns"
    end

  and execPivot (f0 : frame_data, index : string list, columns : string, values : string, agg : string) : frame_data =
    let
      val n = #nrows f0
      val rejectNaN = #rejectNaN f0
      val idxCols = List.map (fn k => findCol (f0, k)) index
      val pivCd = findCol (f0, columns)
      val valCd = findCol (f0, values)
      val (pivReps, _) = V8Col.groupBuckets rejectNaN [pivCd] n
      val nonNullPiv = List.filter (fn r => not (V8Col.isNullAt (pivCd, r)))
                         (List.tabulate (Vector.length pivReps, fn k => Vector.sub (pivReps, k)))
      val sortedPiv = ListSort.sort (fn (r1, r2) => V8Col.compareAt (pivCd, r1, r2)) nonNullPiv
      val pivNames = List.map (fn r => V8Col.showAt (pivCd, r)) sortedPiv
      val nPiv = List.length pivNames
      val pivTbl =
        let fun go (_, [], m) = m | go (k, nm :: rest, m) = go (k + 1, rest, StringMap.insert (m, nm, k))
        in go (0, pivNames, StringMap.empty) end
      val (repVec, idxGroups) = V8Col.groupBuckets rejectNaN idxCols n
      val nGroups = List.length idxGroups
      val outIdxCols = List.map (fn cd => V8Col.take (cd, repVec)) idxCols
      val cellGrid : int list array = Array.array (nGroups * nPiv, [])
      val () =
        let
          fun fillGrp (_, []) = ()
            | fillGrp (gi, rowVec :: rest) =
                let
                  val m = Vector.length rowVec
                  fun go k =
                    if k >= m then ()
                    else
                      let val rk = Vector.sub (rowVec, k)
                      in
                        if V8Col.isNullAt (pivCd, rk) then ()
                        else
                          (case StringMap.find (pivTbl, V8Col.showAt (pivCd, rk)) of
                             NONE => ()
                           | SOME pi =>
                               let val slot = gi * nPiv + pi
                               in Array.update (cellGrid, slot, rk :: Array.sub (cellGrid, slot)) end);
                        go (k + 1)
                      end
                in
                  go 0; fillGrp (gi + 1, rest)
                end
        in
          fillGrp (0, idxGroups)
        end
      fun buildPivCol (pi, pNm) =
        case agg of
          "first" =>
            let val rowOpts = Vector.tabulate (nGroups, fn gi =>
                  List.find (fn rk => not (V8Col.isNullAt (valCd, rk))) (List.rev (Array.sub (cellGrid, gi * nPiv + pi))))
            in V8Col.renameData (V8Col.takeOpt (valCd, rowOpts), pNm) end
        | "min" =>
            let val rowOpts = Vector.tabulate (nGroups, fn gi =>
                  case List.filter (fn rk => not (V8Col.isNullAt (valCd, rk))) (Array.sub (cellGrid, gi * nPiv + pi)) of
                    [] => NONE
                  | r0 :: rest => SOME (List.foldl (fn (rk, b) => if V8Col.compareAt (valCd, rk, b) = LESS then rk else b) r0 rest))
            in V8Col.renameData (V8Col.takeOpt (valCd, rowOpts), pNm) end
        | "max" =>
            let val rowOpts = Vector.tabulate (nGroups, fn gi =>
                  case List.filter (fn rk => not (V8Col.isNullAt (valCd, rk))) (Array.sub (cellGrid, gi * nPiv + pi)) of
                    [] => NONE
                  | r0 :: rest => SOME (List.foldl (fn (rk, b) => if V8Col.compareAt (valCd, rk, b) = GREATER then rk else b) r0 rest))
            in V8Col.renameData (V8Col.takeOpt (valCd, rowOpts), pNm) end
        | "count" =>
            V8Col.tabulate (V8Col.int pNm) nGroups (fn gi =>
              List.length (List.filter (fn rk => not (V8Col.isNullAt (valCd, rk))) (Array.sub (cellGrid, gi * nPiv + pi))))
        | "sum" =>
            (case V8Col.dataKind valCd of
               V8Col.KInt =>
                 V8Col.tabulateOpt (V8Col.int pNm) nGroups (fn gi =>
                   let val rs = List.filter (fn rk => not (V8Col.isNullAt (valCd, rk))) (Array.sub (cellGrid, gi * nPiv + pi))
                   in if List.null rs then NONE else SOME (List.foldl (fn (rk, a) => a + V8Col.getIntAt (valCd, rk)) 0 rs) end)
             | _ =>
                 V8Col.tabulateOpt (V8Col.real pNm) nGroups (fn gi =>
                   let val rs = List.mapPartial (fn rk => V8Col.toRealOptAt (valCd, rk)) (Array.sub (cellGrid, gi * nPiv + pi))
                   in if List.null rs then NONE else SOME (List.foldl Real.+ 0.0 rs) end))
        | "mean" =>
            V8Col.tabulateOpt (V8Col.real pNm) nGroups (fn gi =>
              let val rs = List.mapPartial (fn rk => V8Col.toRealOptAt (valCd, rk)) (Array.sub (cellGrid, gi * nPiv + pi))
                  val cnt = List.length rs
              in if cnt = 0 then NONE else SOME (List.foldl Real.+ 0.0 rs / Real.fromInt cnt) end)
        | _ => raise ExecError ("unsupported pivot agg: " ^ agg)
      fun buildAll (_, [], acc) = List.rev acc
        | buildAll (pi, nm :: rest, acc) = buildAll (pi + 1, rest, buildPivCol (pi, nm) :: acc)
      val pivCols = buildAll (0, pivNames, [])
      val allCols = outIdxCols @ pivCols
      val u = FdSet.setFromList (List.map V8Col.dataName allCols)
      val fds' = FdSet.fromKeys {universe = u, keys = [FdSet.setFromList index]}
    in
      makeFrame (allCols, nGroups, fds', rejectNaN)
    end

  and execMelt (f0 : frame_data, idVars : string list, valueVarsOpt : string list option,
                varName : string, valueName : string) : frame_data =
    let
      val n = #nrows f0
      val valVars =
        case valueVarsOpt of
          SOME vs => vs
        | NONE => List.filter (fn c => not (List.exists (fn k => k = c) idVars)) (colNames f0)
      val () = if List.null valVars then raise V8Col.SchemaError "melt: valueVars cannot be empty" else ()
      val k = List.length valVars
      val total = n * k
      val idTake = Vector.tabulate (total, fn idx => Int.quot (idx, k))
      val idCols' = List.map (fn nm => V8Col.take (findCol (f0, nm), idTake)) idVars
      val varVec = Vector.fromList valVars
      val varCol' = V8Col.tabulate (V8Col.string varName) total (fn idx => Vector.sub (varVec, Int.mod (idx, k)))
      val valCds = List.map (fn nm => findCol (f0, nm)) valVars
      val firstPrism = V8Col.dataPrismId (List.hd valCds)
      val allSamePrism = List.all (fn cd => V8Col.dataPrismId cd = firstPrism) valCds
      val allNumeric = List.all (fn cd =>
        case V8Col.dataKind cd of V8Col.KInt => true | V8Col.KReal => true | _ => false) valCds
      val valCdsVec = Vector.fromList valCds
      val valCol' =
        if allSamePrism then
          let
            val combined = V8Col.concat (List.map (fn cd => V8Col.renameData (cd, valueName)) valCds)
            val gather = Vector.tabulate (total, fn idx =>
              let val rowI = Int.quot (idx, k) val colJ = Int.mod (idx, k)
              in colJ * n + rowI end)
          in
            V8Col.take (combined, gather)
          end
        else if allNumeric then
          V8Col.tabulateOpt (V8Col.real valueName) total (fn idx =>
            V8Col.toRealOptAt (Vector.sub (valCdsVec, Int.mod (idx, k)), Int.quot (idx, k)))
        else
          V8Col.tabulateOpt (V8Col.string valueName) total (fn idx =>
            V8Col.showOptAt (Vector.sub (valCdsVec, Int.mod (idx, k)), Int.quot (idx, k)))
    in
      makeFrame (idCols' @ [varCol', valCol'], total, FdSet.empty, #rejectNaN f0)
    end
end
