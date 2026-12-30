(* Internal execution engine evaluating `RelPlanInternal.plan` over
   unboxed `RelCol` columns with specialized hash joins, WCOJ dispatch,
   Agarwal single-pass lattice rollups, and strict `C5`/`C6`/`C9` safety checks. *)
structure RelExec :>
sig
  type exec_result = {
    cols : RelCol.col_data list,
    fds : FdSet.t,
    rejectNaN : bool,
    telemetry : RelPlanInternal.exec_telemetry
  }

  val exec : RelPlanInternal.plan -> exec_result
end =
struct
  open RelPlanInternal

  type exec_result = {
    cols : RelCol.col_data list,
    fds : FdSet.t,
    rejectNaN : bool,
    telemetry : exec_telemetry
  }

  (* ---- Column & Telemetry Helpers ---- *)

  fun attrSetIsEmpty (s : FdSet.attr_set) : bool = List.null (FdSet.setToList s)

  fun nrowsOfCols (cols : RelCol.col_data list) : int =
    case cols of
      [] => 0
    | c :: _ => RelCol.dataLen c

  fun validateColumns (cols : RelCol.col_data list) : int =
    let
      val seen = StringTable.new (List.length cols * 2 + 4)
      val lenOpt = ref (NONE : int option)
      val () =
        List.app (fn c =>
          let
            val nm = RelCol.dataName c
            val n = RelCol.dataLen c
          in
            if StringTable.member (seen, nm) then
              raise SchemaViolation ("Duplicate column name '" ^ nm ^ "'")
            else
              StringTable.insert (seen, nm, ());
            case !lenOpt of
              NONE => lenOpt := SOME n
            | SOME n0 =>
                if n <> n0 then
                  raise LengthMismatch ("Column '" ^ nm ^ "' length " ^ Int.toString n
                                        ^ " differs from expected " ^ Int.toString n0)
                else ()
          end) cols
    in
      case !lenOpt of NONE => 0 | SOME n => n
    end

  fun makeColLookup (cols : RelCol.col_data list) : string -> RelCol.col_data =
    let
      val tbl = StringTable.new (List.length cols * 2 + 4)
      val () = List.app (fn c => StringTable.insert (tbl, RelCol.dataName c, c)) cols
    in
      fn nm =>
        case StringTable.find (tbl, nm) of
          SOME c => c
        | NONE => raise ColumnNotFound ("Column '" ^ nm ^ "' not found")
    end

  fun mergeTelemetry (t1 : exec_telemetry, t2 : exec_telemetry) : exec_telemetry =
    let
      val colsMerged =
        if List.null (#pushedCols t2) then #pushedCols t1
        else if List.null (#pushedCols t1) then #pushedCols t2
        else #pushedCols t1 @ #pushedCols t2
      val limMerged =
        case (#pushedLimit t1, #pushedLimit t2) of
          (NONE, x) => x
        | (x, NONE) => x
        | (SOME a, SOME b) => SOME (Int.min (a, b))
      val detMerged =
        case (#backendDetail t1, #backendDetail t2) of
          ("", s) => s
        | (s, "") => s
        | (s1, s2) => s1 ^ "; " ^ s2
    in
      {
        rowsFetched = #rowsFetched t1 + #rowsFetched t2,
        pushedFilter = #pushedFilter t1 orelse #pushedFilter t2,
        pushedJoin = #pushedJoin t1 orelse #pushedJoin t2,
        pushedGroupBy = #pushedGroupBy t1 orelse #pushedGroupBy t2,
        pushedCols = colsMerged,
        pushedLimit = limMerged,
        backendDetail = detMerged
      }
    end

  fun gatherAll (cols : RelCol.col_data list, idxs : int vector) : RelCol.col_data list =
    List.map (fn c => RelColInternal.gather (c, idxs)) cols

  (* ---- Row Hashing & Grouping / Deduplication Helpers ---- *)

  fun mixCombine64 (h1 : Word64.word, h2 : Word64.word) : Word64.word =
    let
      val s = Word64.+ (h1, 0wx9E3779B97F4A7C15)
      val s = Word64.+ (s, Word64.<< (h2, 0w6))
      val s = Word64.+ (s, Word64.>> (h2, 0w2))
    in
      Random.hash (Word64.xorb (h1, s))
    end

  fun rowHash (cols : RelCol.col_data vector, r : int) : int =
    let
      val nc = Vector.length cols
      fun loop (k, acc : Word64.word) =
        if k >= nc then
          Word.toIntX (Word.fromLarge (Word64.xorb (acc, Word64.>> (acc, 0w63))))
        else
          let val hw = Word.toLarge (RelColInternal.hashAt (Vector.sub (cols, k), r))
          in loop (k + 1, mixCombine64 (acc, hw)) end
    in
      loop (0, 0wx9E3779B97F4A7C15)
    end

  fun rowsEqual (cols : RelCol.col_data vector, r1 : int, r2 : int) : bool =
    let
      val nc = Vector.length cols
      fun loop k =
        if k >= nc then true
        else
          let val c = Vector.sub (cols, k)
          in
            if RelColInternal.cmpAt (c, r1, r2) = EQUAL then loop (k + 1)
            else false
          end
    in
      loop 0
    end

  fun rowsEqualCross (colsA : RelCol.col_data vector, rA : int, colsB : RelCol.col_data vector, rB : int) : bool =
    let
      val nc = Vector.length colsA
      fun loop k =
        if k >= nc then true
        else
          if RelColInternal.equalAt (Vector.sub (colsA, k), rA, Vector.sub (colsB, k), rB) then
            loop (k + 1)
          else false
    in
      loop 0
    end

  fun distinctIndicesOn (keyCols : RelCol.col_data list, nrows : int) : int vector =
    if nrows = 0 then Vector.fromList []
    else if List.null keyCols then Vector.fromList [0]
    else
      let
        val kv = Vector.fromList keyCols
        val tbl : int list IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
        val out = DynArray.new (Int.min (nrows, 64), 0)
        fun loop r =
          if r >= nrows then ()
          else
            let
              val h = rowHash (kv, r)
              val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
              val seen = List.exists (fn r0 => rowsEqual (kv, r0, r)) bucket
            in
              if seen then ()
              else (IntTable.insert (tbl, h, r :: bucket); DynArray.push (out, r));
              loop (r + 1)
            end
        val () = loop 0
      in
        DynArray.toVector out
      end

  fun groupRowIndices (keyCols : RelCol.col_data list, nrows : int, emptyZeroGroup : bool)
        : int vector vector * int vector =
    if List.null keyCols then
      if nrows = 0 then
        if emptyZeroGroup then (Vector.fromList [Vector.fromList []], Vector.fromList [])
        else (Vector.fromList [], Vector.fromList [])
      else
        (Vector.fromList [Vector.tabulate (nrows, fn i => i)], Vector.fromList [0])
    else if nrows = 0 then
      (Vector.fromList [], Vector.fromList [])
    else if List.length keyCols = 1 then
      let
        val kc = hd keyCols
        val reps = DynArray.new (Int.min (nrows, 64), 0)
        val groupLists = DynArray.new (Int.min (nrows, 64), [] : int list)

        fun finish () =
          let
            val ng = DynArray.length groupLists
            val groups =
              Vector.tabulate (ng, fn g => Vector.fromList (List.rev (DynArray.sub (groupLists, g))))
          in
            (groups, DynArray.toVector reps)
          end
      in
        case (#repr (RelColInternal.inspect kc), RelCol.nullCount kc) of
          (RelColInternal.RInt v, 0) =>
            let
              val tbl : int IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
              fun loop r =
                if r >= nrows then ()
                else
                  let val k = Vector.sub (v, r)
                  in
                    (case IntTable.find (tbl, k) of
                       SOME gid =>
                         DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                     | NONE =>
                         let val gid = DynArray.length reps
                         in
                           IntTable.insert (tbl, k, gid);
                           DynArray.push (reps, r);
                           DynArray.push (groupLists, [r])
                         end);
                    loop (r + 1)
                  end
              val () = loop 0
            in
              finish ()
            end
        | (RelColInternal.RDate v, 0) =>
            let
              val tbl : int IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
              fun loop r =
                if r >= nrows then ()
                else
                  let val k = Vector.sub (v, r)
                  in
                    (case IntTable.find (tbl, k) of
                       SOME gid =>
                         DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                     | NONE =>
                         let val gid = DynArray.length reps
                         in
                           IntTable.insert (tbl, k, gid);
                           DynArray.push (reps, r);
                           DynArray.push (groupLists, [r])
                         end);
                    loop (r + 1)
                  end
              val () = loop 0
            in
              finish ()
            end
        | (RelColInternal.RStrFlat v, 0) =>
            let
              val tbl : int StringTable.table = StringTable.new (Int.min (nrows * 2, 65536) + 8)
              fun loop r =
                if r >= nrows then ()
                else
                  let val s = Vector.sub (v, r)
                  in
                    (case StringTable.find (tbl, s) of
                       SOME gid =>
                         DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                     | NONE =>
                         let val gid = DynArray.length reps
                         in
                           StringTable.insert (tbl, s, gid);
                           DynArray.push (reps, r);
                           DynArray.push (groupLists, [r])
                         end);
                    loop (r + 1)
                  end
              val () = loop 0
            in
              finish ()
            end
        | _ =>
            let
              val kv = Vector.fromList [kc]
              val tbl : (int * int) list IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
              fun loop r =
                if r >= nrows then ()
                else
                  let
                    val h = rowHash (kv, r)
                    val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
                  in
                    (case List.find (fn (r0, _) => rowsEqual (kv, r0, r)) bucket of
                       SOME (_, gid) =>
                         DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
                     | NONE =>
                         let val gid = DynArray.length reps
                         in
                           IntTable.insert (tbl, h, (r, gid) :: bucket);
                           DynArray.push (reps, r);
                           DynArray.push (groupLists, [r])
                         end);
                    loop (r + 1)
                  end
              val () = loop 0
            in
              finish ()
            end
      end
    else
      let
        val kv = Vector.fromList keyCols
        val tbl : (int * int) list IntTable.table = IntTable.new (Int.min (nrows * 2, 65536) + 8)
        val reps = DynArray.new (Int.min (nrows, 64), 0)
        val groupLists = DynArray.new (Int.min (nrows, 64), [] : int list)
        fun loop r =
          if r >= nrows then ()
          else
            let
              val h = rowHash (kv, r)
              val bucket = case IntTable.find (tbl, h) of SOME b => b | NONE => []
            in
              (case List.find (fn (r0, _) => rowsEqual (kv, r0, r)) bucket of
                 SOME (_, gid) =>
                   DynArray.update (groupLists, gid, r :: DynArray.sub (groupLists, gid))
               | NONE =>
                   let val gid = DynArray.length reps
                   in
                     IntTable.insert (tbl, h, (r, gid) :: bucket);
                     DynArray.push (reps, r);
                     DynArray.push (groupLists, [r])
                   end);
              loop (r + 1)
            end
        val () = loop 0
        val ng = DynArray.length groupLists
        val groups =
          Vector.tabulate (ng, fn g => Vector.fromList (List.rev (DynArray.sub (groupLists, g))))
      in
        (groups, DynArray.toVector reps)
      end

  (* ---- Unboxed Specialized Hash Joins ---- *)

  fun checkJoinNan (cols : RelCol.col_data list, rejectNaN : bool) : unit =
    if not rejectNaN then ()
    else
      List.app (fn c =>
        if RelColInternal.hasNan c then
          raise NaNKey ("NaN key encountered in join column '" ^ RelCol.dataName c ^ "' with rejectNaN=true")
        else ()) cols

  fun mergeJoinKeyCol (lCol : RelCol.col_data, rCol : RelCol.col_data,
                       lIdxs : int vector, rIdxs : int vector) : RelCol.col_data =
    let
      val n = Vector.length lIdxs
      val lGathered = RelColInternal.gather (lCol, lIdxs)
      val rGathered = RelColInternal.gather (rCol, rIdxs)
      val outName = RelCol.dataName lCol
    in
      case (RelCol.dataKind lCol) of
        RelCol.KInt =>
          let
            val lOpt = RelCol.toOptVector (RelCol.int outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.int outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.int outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | RelCol.KInt64 =>
          let
            val lOpt = RelCol.toOptVector (RelCol.int64 outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.int64 outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.int64 outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | RelCol.KReal =>
          let
            val lOpt = RelCol.toOptVector (RelCol.real outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.real outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.real outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | RelCol.KBool =>
          let
            val lOpt = RelCol.toOptVector (RelCol.bool outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.bool outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.bool outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | RelCol.KString =>
          let
            val lOpt = RelCol.toOptVector (RelCol.string outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.string outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.string outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | RelCol.KDate =>
          let
            val lOpt = RelCol.toOptVector (RelCol.date outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.date outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.date outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | RelCol.KInstant =>
          let
            val lOpt = RelCol.toOptVector (RelCol.instant outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.instant outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.instant outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | RelCol.KRational =>
          let
            val lOpt = RelCol.toOptVector (RelCol.rational outName) (RelColInternal.renameData (lGathered, outName))
            val rOpt = RelCol.toOptVector (RelCol.rational outName) (RelColInternal.renameData (rGathered, outName))
          in
            RelCol.tabulateOpt (RelCol.rational outName) n (fn i =>
              if Vector.sub (lIdxs, i) >= 0 then Vector.sub (lOpt, i) else Vector.sub (rOpt, i))
          end
      | _ =>
          (* Generic fallback via unified concat + gather on index mapping *)
          let
            val nl = RelCol.dataLen lCol
            val combined = RelColInternal.concat (outName, [lCol, RelColInternal.renameData (rCol, outName)])
            val muxIdxs =
              Vector.tabulate (n, fn i =>
                let val li = Vector.sub (lIdxs, i)
                in
                  if li >= 0 then li
                  else
                    let val ri = Vector.sub (rIdxs, i)
                    in if ri >= 0 then nl + ri else ~1 end
                end)
          in
            RelColInternal.gather (combined, muxIdxs)
          end
    end

  fun execJoin (kind : join_kind, on : (string * string) list,
                leftRes : exec_result, rightRes : exec_result) : exec_result =
    let
      val lCols = #cols leftRes
      val rCols = #cols rightRes
      val lN = nrowsOfCols lCols
      val rN = nrowsOfCols rCols
      val lLookup = makeColLookup lCols
      val rLookup = makeColLookup rCols

      val lKeyCols = List.map (fn (lc, _) => lLookup lc) on
      val rKeyCols = List.map (fn (_, rc) => rLookup rc) on
      val () =
        ListPair.app (fn (lc, rc) =>
          if RelColInternal.dataMatches (lc, rc) then ()
          else raise RelCol.TypeMismatch ("Join key type mismatch between '"
                                          ^ RelCol.dataName lc ^ "' and '" ^ RelCol.dataName rc ^ "'"))
          (lKeyCols, rKeyCols)
      val rejectNaN = #rejectNaN leftRes orelse #rejectNaN rightRes
      val () = checkJoinNan (lKeyCols @ rKeyCols, rejectNaN)

      (* Check output schema collisions before allocating join buffers *)
      val droppedRight =
        List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on
      val rKeptCols =
        List.filter (fn c => not (List.exists (fn d => d = RelCol.dataName c) droppedRight)) rCols
      val () =
        case kind of
          JoinSemi => ()
        | JoinAnti => ()
        | _ =>
            List.app (fn rc =>
              let val rn = RelCol.dataName rc
              in
                if List.exists (fn lc => RelCol.dataName lc = rn) lCols then
                  raise SchemaViolation ("join: duplicate non-unified column '" ^ rn ^ "'")
                else ()
              end) rKeptCols

      (* Build probe function: leftRowIdx -> int list of matching rightRowIdxs *)
      val probeRight : int -> int list =
        if List.null on then
          let val allR = List.tabulate (rN, fn i => i)
          in fn _ => allR end
        else if List.length on = 1 then
          let
            val lk = hd lKeyCols
            val rk = hd rKeyCols
          in
            case (#repr (RelColInternal.inspect lk), #repr (RelColInternal.inspect rk)) of
              (RelColInternal.RInt lv, RelColInternal.RInt rv) =>
                let
                  val tbl : int list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                  val rHasNulls = RelCol.nullCount rk > 0
                  val lHasNulls = RelCol.nullCount lk > 0
                  fun build r =
                    if r < 0 then ()
                    else
                      (if rHasNulls andalso RelCol.isNullAt (rk, r) then ()
                       else
                         let
                           val k = Vector.sub (rv, r)
                           val prev = case IntTable.find (tbl, k) of SOME xs => xs | NONE => []
                         in
                           IntTable.insert (tbl, k, r :: prev)
                         end;
                       build (r - 1))
                  val () = build (rN - 1)
                in
                  fn l =>
                    if lHasNulls andalso RelCol.isNullAt (lk, l) then []
                    else
                      case IntTable.find (tbl, Vector.sub (lv, l)) of
                        SOME xs => xs
                      | NONE => []
                end
            | (RelColInternal.RDate lv, RelColInternal.RDate rv) =>
                let
                  val tbl : int list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                  val rHasNulls = RelCol.nullCount rk > 0
                  val lHasNulls = RelCol.nullCount lk > 0
                  fun build r =
                    if r < 0 then ()
                    else
                      (if rHasNulls andalso RelCol.isNullAt (rk, r) then ()
                       else
                         let
                           val k = Vector.sub (rv, r)
                           val prev = case IntTable.find (tbl, k) of SOME xs => xs | NONE => []
                         in
                           IntTable.insert (tbl, k, r :: prev)
                         end;
                       build (r - 1))
                  val () = build (rN - 1)
                in
                  fn l =>
                    if lHasNulls andalso RelCol.isNullAt (lk, l) then []
                    else
                      case IntTable.find (tbl, Vector.sub (lv, l)) of
                        SOME xs => xs
                      | NONE => []
                end
            | (RelColInternal.RStrFlat lv, RelColInternal.RStrFlat rv) =>
                let
                  val tbl : int list StringTable.table = StringTable.new (Int.min (rN * 2, 65536) + 8)
                  val rHasNulls = RelCol.nullCount rk > 0
                  val lHasNulls = RelCol.nullCount lk > 0
                  fun build r =
                    if r < 0 then ()
                    else
                      (if rHasNulls andalso RelCol.isNullAt (rk, r) then ()
                       else
                         let
                           val s = Vector.sub (rv, r)
                           val prev = case StringTable.find (tbl, s) of SOME xs => xs | NONE => []
                         in
                           StringTable.insert (tbl, s, r :: prev)
                         end;
                       build (r - 1))
                  val () = build (rN - 1)
                in
                  fn l =>
                    if lHasNulls andalso RelCol.isNullAt (lk, l) then []
                    else
                      case StringTable.find (tbl, Vector.sub (lv, l)) of
                        SOME xs => xs
                      | NONE => []
                end
            | (RelColInternal.RStrDict {dict = ld, codes = lc},
               RelColInternal.RStrDict {dict = rd, codes = rc}) =>
                let
                  val tbl : int list StringTable.table = StringTable.new (Int.min (rN * 2, 65536) + 8)
                  val rHasNulls = RelCol.nullCount rk > 0
                  val lHasNulls = RelCol.nullCount lk > 0
                  fun build r =
                    if r < 0 then ()
                    else
                      (if rHasNulls andalso RelCol.isNullAt (rk, r) then ()
                       else
                         let
                           val s = Vector.sub (rd, Vector.sub (rc, r))
                           val prev = case StringTable.find (tbl, s) of SOME xs => xs | NONE => []
                         in
                           StringTable.insert (tbl, s, r :: prev)
                         end;
                       build (r - 1))
                  val () = build (rN - 1)
                in
                  fn l =>
                    if lHasNulls andalso RelCol.isNullAt (lk, l) then []
                    else
                      case StringTable.find (tbl, Vector.sub (ld, Vector.sub (lc, l))) of
                        SOME xs => xs
                      | NONE => []
                end
            | (RelColInternal.RReal lv, RelColInternal.RReal rv) =>
                let
                  val tbl : (real * int list) list IntTable.table =
                    IntTable.new (Int.min (rN * 2, 65536) + 8)
                  val rHasNulls = RelCol.nullCount rk > 0
                  val lHasNulls = RelCol.nullCount lk > 0
                  val cmpR = #compare OrdHash.realTotal
                  val hashR = #hash OrdHash.realTotal
                  fun insertBucket (x, r, []) = [(x, [r])]
                    | insertBucket (x, r, (y, rs) :: rest) =
                        if cmpR (x, y) = EQUAL then (y, r :: rs) :: rest
                        else (y, rs) :: insertBucket (x, r, rest)
                  fun build r =
                    if r < 0 then ()
                    else
                      (if rHasNulls andalso RelCol.isNullAt (rk, r) then ()
                       else
                         let
                           val x = RealVector.sub (rv, r)
                           val h = Word.toIntX (hashR x)
                           val b = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                         in
                           IntTable.insert (tbl, h, insertBucket (x, r, b))
                         end;
                       build (r - 1))
                  val () = build (rN - 1)
                in
                  fn l =>
                    if lHasNulls andalso RelCol.isNullAt (lk, l) then []
                    else
                      let
                        val x = RealVector.sub (lv, l)
                        val h = Word.toIntX (hashR x)
                      in
                        case IntTable.find (tbl, h) of
                          NONE => []
                        | SOME b =>
                            (case List.find (fn (y, _) => cmpR (x, y) = EQUAL) b of
                               SOME (_, rs) => rs
                             | NONE => [])
                      end
                end
            | _ =>
                let
                  val tbl : int list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                  val rHasNulls = RelCol.nullCount rk > 0
                  val lHasNulls = RelCol.nullCount lk > 0
                  fun build r =
                    if r < 0 then ()
                    else
                      (if rHasNulls andalso RelCol.isNullAt (rk, r) then ()
                       else
                         let
                           val h = Word.toIntX (RelColInternal.hashAt (rk, r))
                           val prev = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                         in
                           IntTable.insert (tbl, h, r :: prev)
                         end;
                       build (r - 1))
                  val () = build (rN - 1)
                in
                  fn l =>
                    if lHasNulls andalso RelCol.isNullAt (lk, l) then []
                    else
                      let val h = Word.toIntX (RelColInternal.hashAt (lk, l))
                      in
                        case IntTable.find (tbl, h) of
                          NONE => []
                        | SOME b =>
                            List.filter (fn r => RelColInternal.equalAt2v (lk, l, rk, r)) b
                      end
                end
          end
        else
          (* Composite multi-key hash *)
          let
            val lkv = Vector.fromList lKeyCols
            val rkv = Vector.fromList rKeyCols
            val nKeys = Vector.length lkv
            val tbl : int list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
            fun hasNullRow (kv, idx) =
              let
                fun loop k =
                  if k >= nKeys then false
                  else if RelCol.isNullAt (Vector.sub (kv, k), idx) then true
                  else loop (k + 1)
              in
                loop 0
              end
            fun build r =
              if r < 0 then ()
              else
                (if hasNullRow (rkv, r) then ()
                 else
                   let
                     val h = rowHash (rkv, r)
                     val prev = case IntTable.find (tbl, h) of SOME xs => xs | NONE => []
                   in
                     IntTable.insert (tbl, h, r :: prev)
                   end;
                 build (r - 1))
            val () = build (rN - 1)
            fun matchKeys (l, r) =
              let
                fun loop k =
                  if k >= nKeys then true
                  else if RelColInternal.equalAt2v (Vector.sub (lkv, k), l, Vector.sub (rkv, k), r) then
                    loop (k + 1)
                  else false
              in
                loop 0
              end
          in
            fn l =>
              if hasNullRow (lkv, l) then []
              else
                let val h = rowHash (lkv, l)
                in
                  case IntTable.find (tbl, h) of
                    NONE => []
                  | SOME b => List.filter (fn r => matchKeys (l, r)) b
                end
          end

      val tel = mergeTelemetry (#telemetry leftRes, #telemetry rightRes)
    in
      case kind of
        JoinSemi =>
          let
            val lDyn = DynArray.new (Int.min (lN, 64), 0)
            fun loop l =
              if l >= lN then ()
              else
                (case probeRight l of
                   [] => ()
                 | _ :: _ => DynArray.push (lDyn, l);
                 loop (l + 1))
            val () = loop 0
          in
            {
              cols = gatherAll (lCols, DynArray.toVector lDyn),
              fds = #fds leftRes,
              rejectNaN = rejectNaN,
              telemetry = tel
            }
          end
      | JoinAnti =>
          let
            val lDyn = DynArray.new (Int.min (lN, 64), 0)
            fun loop l =
              if l >= lN then ()
              else
                (case probeRight l of
                   [] => DynArray.push (lDyn, l)
                 | _ :: _ => ();
                 loop (l + 1))
            val () = loop 0
          in
            {
              cols = gatherAll (lCols, DynArray.toVector lDyn),
              fds = #fds leftRes,
              rejectNaN = rejectNaN,
              telemetry = tel
            }
          end
      | JoinInner =>
          let
            val lDyn = DynArray.new (Int.min (lN, 64), 0)
            val rDyn = DynArray.new (Int.min (lN, 64), 0)
            fun loop l =
              if l >= lN then ()
              else
                (List.app (fn r => (DynArray.push (lDyn, l); DynArray.push (rDyn, r))) (probeRight l);
                 loop (l + 1))
            val () = loop 0
            val lIdxs = DynArray.toVector lDyn
            val rIdxs = DynArray.toVector rDyn
            val outCols = gatherAll (lCols, lIdxs) @ gatherAll (rKeptCols, rIdxs)
            val outNames = FdSet.setFromList (List.map RelCol.dataName outCols)
            val joinedFds = FdSet.propagateJoin {left = #fds leftRes, right = #fds rightRes, eqPairs = on}
            val outFds =
              FdSet.propagateProject {
                universe = FdSet.setUnion (outNames, FdSet.setFromList (List.map RelCol.dataName rCols)),
                keep = outNames,
                fds = joinedFds
              }
          in
            {cols = outCols, fds = outFds, rejectNaN = rejectNaN, telemetry = tel}
          end
      | JoinLeft =>
          let
            val lDyn = DynArray.new (Int.min (lN, 64), 0)
            val rDyn = DynArray.new (Int.min (lN, 64), 0)
            fun loop l =
              if l >= lN then ()
              else
                (case probeRight l of
                   [] => (DynArray.push (lDyn, l); DynArray.push (rDyn, ~1))
                 | rs => List.app (fn r => (DynArray.push (lDyn, l); DynArray.push (rDyn, r))) rs;
                 loop (l + 1))
            val () = loop 0
            val lIdxs = DynArray.toVector lDyn
            val rIdxs = DynArray.toVector rDyn
            val outCols = gatherAll (lCols, lIdxs) @ gatherAll (rKeptCols, rIdxs)
            val lAttrSet = FdSet.setFromList (List.map RelCol.dataName lCols)
            val outFds = FdSet.propagateLeftJoin {left = #fds leftRes, leftAttrs = lAttrSet}
          in
            {cols = outCols, fds = outFds, rejectNaN = rejectNaN, telemetry = tel}
          end
      | JoinRight =>
          let
            val lDyn = DynArray.new (Int.min (rN, 64), 0)
            val rDyn = DynArray.new (Int.min (rN, 64), 0)
            val rMatched = Array.array (rN, false)
            fun loop l =
              if l >= lN then ()
              else
                (List.app (fn r =>
                   (Array.update (rMatched, r, true);
                    DynArray.push (lDyn, l);
                    DynArray.push (rDyn, r))) (probeRight l);
                 loop (l + 1))
            val () = loop 0
            fun emitUnmatched r =
              if r >= rN then ()
              else
                (if not (Array.sub (rMatched, r)) then
                   (DynArray.push (lDyn, ~1); DynArray.push (rDyn, r))
                 else ();
                 emitUnmatched (r + 1))
            val () = emitUnmatched 0
            val lIdxs = DynArray.toVector lDyn
            val rIdxs = DynArray.toVector rDyn
            val mergedLCols =
              List.map (fn lc =>
                let val ln = RelCol.dataName lc
                in
                  case List.find (fn (a, b) => a = b andalso a = ln) on of
                    SOME (_, rcName) => mergeJoinKeyCol (lc, rLookup rcName, lIdxs, rIdxs)
                  | NONE => RelColInternal.gather (lc, lIdxs)
                end) lCols
            val outCols = mergedLCols @ gatherAll (rKeptCols, rIdxs)
            val rKeptNames = FdSet.setFromList (List.map RelCol.dataName rKeptCols)
            val outFds = FdSet.propagateLeftJoin {left = #fds rightRes, leftAttrs = rKeptNames}
          in
            {cols = outCols, fds = outFds, rejectNaN = rejectNaN, telemetry = tel}
          end
      | JoinFull =>
          let
            val lDyn = DynArray.new (Int.min (lN + rN, 64), 0)
            val rDyn = DynArray.new (Int.min (lN + rN, 64), 0)
            val rMatched = Array.array (rN, false)
            fun loop l =
              if l >= lN then ()
              else
                (case probeRight l of
                   [] => (DynArray.push (lDyn, l); DynArray.push (rDyn, ~1))
                 | rs =>
                     List.app (fn r =>
                       (Array.update (rMatched, r, true);
                        DynArray.push (lDyn, l);
                        DynArray.push (rDyn, r))) rs;
                 loop (l + 1))
            val () = loop 0
            fun emitUnmatched r =
              if r >= rN then ()
              else
                (if not (Array.sub (rMatched, r)) then
                   (DynArray.push (lDyn, ~1); DynArray.push (rDyn, r))
                 else ();
                 emitUnmatched (r + 1))
            val () = emitUnmatched 0
            val lIdxs = DynArray.toVector lDyn
            val rIdxs = DynArray.toVector rDyn
            val mergedLCols =
              List.map (fn lc =>
                let val ln = RelCol.dataName lc
                in
                  case List.find (fn (a, b) => a = b andalso a = ln) on of
                    SOME (_, rcName) => mergeJoinKeyCol (lc, rLookup rcName, lIdxs, rIdxs)
                  | NONE => RelColInternal.gather (lc, lIdxs)
                end) lCols
            val outCols = mergedLCols @ gatherAll (rKeptCols, rIdxs)
          in
            {cols = outCols, fds = FdSet.empty, rejectNaN = rejectNaN, telemetry = tel}
          end
    end

  (* ---- Agarwal Single-Pass Lattice Rollup Executor ---- *)

  datatype partial_state =
      PCount of int array
    | PSumReal of RealArray.array * int array * bool (* isMean *)
    | PSumInt of int array * int array
    | PSumInt64 of Int64.int array * int array
    | PExtremum of RelCol.col_data * bool (* isMax *)
    | PGroupingCol of int RelCol.col * RelCol.any_col list

  fun unwrapFilter (a : RelExpr.agg) : bool RelExpr.t list * RelExpr.agg =
    case RelExprInternal.aggKind a of
      RelExprInternal.AggFilter (p, inner) =>
        let val (ps, base) = unwrapFilter inner
        in (p :: ps, base) end
    | _ => ([], a)

  fun evalLatticeRollup (lp : lattice_plan, aggs : RelExpr.agg list, inRes : exec_result) : exec_result =
    let
      val inCols = #cols inRes
      val inN = nrowsOfCols inCols
      val inLookup = makeColLookup inCols
      val allKeyCols = #allKeyCols lp
      val nodes = #nodes lp
      val m = Vector.length nodes
      val evalOrder = #evalOrder lp

      val () =
        List.app (fn c =>
          let val d = inLookup (RelCol.anyName c)
          in
            if RelColInternal.anyMatchesData (c, d) then ()
            else raise RelCol.TypeMismatch ("GroupingSets: column '" ^ RelCol.anyName c ^ "' type mismatch")
          end) allKeyCols

      val outAggCols = List.map RelExprInternal.Agg.outCol aggs
      val () =
        let
          val seen = StringTable.new 16
          val () = List.app (fn c => StringTable.insert (seen, RelCol.anyName c, ())) allKeyCols
          val () =
            List.app (fn c =>
              let val nm = RelCol.anyName c
              in
                if StringTable.member (seen, nm) then
                  raise SchemaViolation ("GroupingSets: duplicate output column '" ^ nm ^ "'")
                else StringTable.insert (seen, nm, ())
              end) outAggCols
        in
          ()
        end

      val aggInfoVec =
        Vector.fromList (List.map (fn a =>
          let
            val (preds, baseAgg) = unwrapFilter a
            val maskOpt =
              if List.null preds then NONE
              else SOME (RelExprInternal.evalBoolVec (RelExprInternal.joinAnd preds) inLookup inN)
          in
            (a, baseAgg, maskOpt)
          end) aggs)
      val nAggs = Vector.length aggInfoVec

      val cuboidData : (RelCol.col_data list * int * partial_state vector) option array = Array.array (m, NONE)

      fun computeBasePartial (groups : int vector vector) (origAgg, baseAgg, maskOpt) : partial_state =
        let
          val ng = Vector.length groups
          val outCol = RelExprInternal.Agg.outCol origAgg
          val outName = RelCol.anyName outCol
          fun rowPasses r =
            case maskOpt of
              NONE => true
            | SOME mv => Vector.sub (mv, r)
        in
          case RelExprInternal.aggKind baseAgg of
            RelExprInternal.AggCount =>
              let
                val arr = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      val cnt =
                        case maskOpt of
                          NONE => len
                        | SOME mv =>
                            let
                              fun cntLoop (k, acc) =
                                if k >= len then acc
                                else if Vector.sub (mv, Vector.sub (idxs, k)) then cntLoop (k + 1, acc + 1)
                                else cntLoop (k + 1, acc)
                            in
                              cntLoop (0, 0)
                            end
                    in
                      Array.update (arr, g, cnt);
                      go (g + 1)
                    end
                val () = go 0
              in
                PCount arr
              end
          | RelExprInternal.AggCountNonNull src =>
              let
                val d = inLookup (RelCol.anyName src)
                val _ =
                  if RelColInternal.anyMatchesData (src, d) then ()
                  else raise RelCol.TypeMismatch ("TypeMismatch in countNonNull on '" ^ RelCol.anyName src ^ "'")
                val arr = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun cntLoop (k, acc) =
                        if k >= len then acc
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if rowPasses r andalso not (RelCol.isNullAt (d, r)) then cntLoop (k + 1, acc + 1)
                            else cntLoop (k + 1, acc)
                          end
                    in
                      Array.update (arr, g, cntLoop (0, 0));
                      go (g + 1)
                    end
                val () = go 0
              in
                PCount arr
              end
          | RelExprInternal.AggSum src =>
              let
                val d = inLookup (RelCol.anyName src)
                val rc = RelCol.real (RelCol.anyName src)
                val getR = RelColInternal.fastGetOpt rc d
                val sums = RealArray.array (ng, 0.0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun sumLoop (k, acc, c) =
                        if k >= len then (acc, c)
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if not (rowPasses r) then sumLoop (k + 1, acc, c)
                            else
                              case getR r of
                                NONE => sumLoop (k + 1, acc, c)
                              | SOME x => sumLoop (k + 1, acc + x, c + 1)
                          end
                      val (s, c) = sumLoop (0, 0.0, 0)
                    in
                      RealArray.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumReal (sums, cnts, false)
              end
          | RelExprInternal.AggMean src =>
              let
                val d = inLookup (RelCol.anyName src)
                val rc = RelCol.real (RelCol.anyName src)
                val getR = RelColInternal.fastGetOpt rc d
                val sums = RealArray.array (ng, 0.0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun sumLoop (k, acc, c) =
                        if k >= len then (acc, c)
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if not (rowPasses r) then sumLoop (k + 1, acc, c)
                            else
                              case getR r of
                                NONE => sumLoop (k + 1, acc, c)
                              | SOME x => sumLoop (k + 1, acc + x, c + 1)
                          end
                      val (s, c) = sumLoop (0, 0.0, 0)
                    in
                      RealArray.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumReal (sums, cnts, true)
              end
          | RelExprInternal.AggSumExpr e =>
              let
                val ev = RelExprInternal.bind e inLookup
                val sums = RealArray.array (ng, 0.0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun sumLoop (k, acc, c) =
                        if k >= len then (acc, c)
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if not (rowPasses r) then sumLoop (k + 1, acc, c)
                            else
                              case ev r of
                                NONE => sumLoop (k + 1, acc, c)
                              | SOME x => sumLoop (k + 1, acc + x, c + 1)
                          end
                      val (s, c) = sumLoop (0, 0.0, 0)
                    in
                      RealArray.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumReal (sums, cnts, false)
              end
          | RelExprInternal.AggMeanExpr e =>
              let
                val ev = RelExprInternal.bind e inLookup
                val sums = RealArray.array (ng, 0.0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun sumLoop (k, acc, c) =
                        if k >= len then (acc, c)
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if not (rowPasses r) then sumLoop (k + 1, acc, c)
                            else
                              case ev r of
                                NONE => sumLoop (k + 1, acc, c)
                              | SOME x => sumLoop (k + 1, acc + x, c + 1)
                          end
                      val (s, c) = sumLoop (0, 0.0, 0)
                    in
                      RealArray.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumReal (sums, cnts, true)
              end
          | RelExprInternal.AggSumInt src =>
              let
                val d = inLookup (RelCol.anyName src)
                val ic = RelCol.int (RelCol.anyName src)
                val getI = RelColInternal.fastGetOpt ic d
                val sums = Array.array (ng, 0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun sumLoop (k, acc, c) =
                        if k >= len then (acc, c)
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if not (rowPasses r) then sumLoop (k + 1, acc, c)
                            else
                              case getI r of
                                NONE => sumLoop (k + 1, acc, c)
                              | SOME x => sumLoop (k + 1, acc + x, c + 1)
                          end
                      val (s, c) = sumLoop (0, 0, 0)
                    in
                      Array.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumInt (sums, cnts)
              end
          | RelExprInternal.AggSumIntExpr e =>
              let
                val ev = RelExprInternal.bind e inLookup
                val sums = Array.array (ng, 0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun sumLoop (k, acc, c) =
                        if k >= len then (acc, c)
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if not (rowPasses r) then sumLoop (k + 1, acc, c)
                            else
                              case ev r of
                                NONE => sumLoop (k + 1, acc, c)
                              | SOME x => sumLoop (k + 1, acc + x, c + 1)
                          end
                      val (s, c) = sumLoop (0, 0, 0)
                    in
                      Array.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumInt (sums, cnts)
              end
          | RelExprInternal.AggSumInt64 src =>
              let
                val d = inLookup (RelCol.anyName src)
                val ic = RelCol.int64 (RelCol.anyName src)
                val getI = RelColInternal.fastGetOpt ic d
                val sums = Array.array (ng, 0 : Int64.int)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun sumLoop (k, acc : Int64.int, c) =
                        if k >= len then (acc, c)
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if not (rowPasses r) then sumLoop (k + 1, acc, c)
                            else
                              case getI r of
                                NONE => sumLoop (k + 1, acc, c)
                              | SOME x => sumLoop (k + 1, Int64.+ (acc, x), c + 1)
                          end
                      val (s, c) = sumLoop (0, 0 : Int64.int, 0)
                    in
                      Array.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumInt64 (sums, cnts)
              end
          | RelExprInternal.AggMin src =>
              let
                val d = inLookup (RelCol.anyName src)
                val _ =
                  if RelColInternal.anyMatchesData (src, d) then ()
                  else raise RelCol.TypeMismatch ("TypeMismatch in min on '" ^ RelCol.anyName src ^ "'")
                val picks =
                  Vector.tabulate (ng, fn g =>
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun findFirst k =
                        if k >= len then ~1
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if rowPasses r andalso not (RelCol.isNullAt (d, r)) then r
                            else findFirst (k + 1)
                          end
                      val b0 = findFirst 0
                    in
                      if b0 < 0 then ~1
                      else
                        let
                          fun scan (k, best) =
                            if k >= len then best
                            else
                              let val r = Vector.sub (idxs, k)
                              in
                                if not (rowPasses r) orelse RelCol.isNullAt (d, r) then scan (k + 1, best)
                                else if RelColInternal.cmpAt (d, r, best) = LESS then scan (k + 1, r)
                                else scan (k + 1, best)
                              end
                        in
                          scan (0, b0)
                        end
                    end)
                val colD = RelColInternal.renameData (RelColInternal.gather (d, picks), outName)
              in
                PExtremum (colD, false)
              end
          | RelExprInternal.AggMax src =>
              let
                val d = inLookup (RelCol.anyName src)
                val _ =
                  if RelColInternal.anyMatchesData (src, d) then ()
                  else raise RelCol.TypeMismatch ("TypeMismatch in max on '" ^ RelCol.anyName src ^ "'")
                val picks =
                  Vector.tabulate (ng, fn g =>
                    let
                      val idxs = Vector.sub (groups, g)
                      val len = Vector.length idxs
                      fun findFirst k =
                        if k >= len then ~1
                        else
                          let val r = Vector.sub (idxs, k)
                          in
                            if rowPasses r andalso not (RelCol.isNullAt (d, r)) then r
                            else findFirst (k + 1)
                          end
                      val b0 = findFirst 0
                    in
                      if b0 < 0 then ~1
                      else
                        let
                          fun scan (k, best) =
                            if k >= len then best
                            else
                              let val r = Vector.sub (idxs, k)
                              in
                                if not (rowPasses r) orelse RelCol.isNullAt (d, r) then scan (k + 1, best)
                                else if RelColInternal.cmpAt (d, r, best) = GREATER then scan (k + 1, r)
                                else scan (k + 1, best)
                              end
                        in
                          scan (0, b0)
                        end
                    end)
                val colD = RelColInternal.renameData (RelColInternal.gather (d, picks), outName)
              in
                PExtremum (colD, true)
              end
          | RelExprInternal.AggGrouping cols =>
              PGroupingCol (RelCol.int outName, cols)
          | _ => raise ExecViolation ("Non-decomposable aggregate inside latticeRollup")
        end

      fun rollupPartial (childGroups : int vector vector) (parentP : partial_state) : partial_state =
        let val ng = Vector.length childGroups
        in
          case parentP of
            PCount pArr =>
              let
                val arr = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val ps = Vector.sub (childGroups, g)
                      val len = Vector.length ps
                      fun sum (k, acc) =
                        if k >= len then acc
                        else sum (k + 1, acc + Array.sub (pArr, Vector.sub (ps, k)))
                    in
                      Array.update (arr, g, sum (0, 0));
                      go (g + 1)
                    end
                val () = go 0
              in
                PCount arr
              end
          | PSumReal (pSums, pCnts, isMean) =>
              let
                val sums = RealArray.array (ng, 0.0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val ps = Vector.sub (childGroups, g)
                      val len = Vector.length ps
                      fun sum (k, sAcc, cAcc) =
                        if k >= len then (sAcc, cAcc)
                        else
                          let val pg = Vector.sub (ps, k)
                          in sum (k + 1, sAcc + RealArray.sub (pSums, pg), cAcc + Array.sub (pCnts, pg)) end
                      val (s, c) = sum (0, 0.0, 0)
                    in
                      RealArray.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumReal (sums, cnts, isMean)
              end
          | PSumInt (pSums, pCnts) =>
              let
                val sums = Array.array (ng, 0)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val ps = Vector.sub (childGroups, g)
                      val len = Vector.length ps
                      fun sum (k, sAcc, cAcc) =
                        if k >= len then (sAcc, cAcc)
                        else
                          let val pg = Vector.sub (ps, k)
                          in sum (k + 1, sAcc + Array.sub (pSums, pg), cAcc + Array.sub (pCnts, pg)) end
                      val (s, c) = sum (0, 0, 0)
                    in
                      Array.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumInt (sums, cnts)
              end
          | PSumInt64 (pSums, pCnts) =>
              let
                val sums = Array.array (ng, 0 : Int64.int)
                val cnts = Array.array (ng, 0)
                fun go g =
                  if g >= ng then ()
                  else
                    let
                      val ps = Vector.sub (childGroups, g)
                      val len = Vector.length ps
                      fun sum (k, sAcc : Int64.int, cAcc) =
                        if k >= len then (sAcc, cAcc)
                        else
                          let val pg = Vector.sub (ps, k)
                          in sum (k + 1, Int64.+ (sAcc, Array.sub (pSums, pg)), cAcc + Array.sub (pCnts, pg)) end
                      val (s, c) = sum (0, 0 : Int64.int, 0)
                    in
                      Array.update (sums, g, s);
                      Array.update (cnts, g, c);
                      go (g + 1)
                    end
                val () = go 0
              in
                PSumInt64 (sums, cnts)
              end
          | PExtremum (pCol, isMax) =>
              let
                val picks =
                  Vector.tabulate (ng, fn g =>
                    let
                      val ps = Vector.sub (childGroups, g)
                      val len = Vector.length ps
                      fun findFirst k =
                        if k >= len then ~1
                        else
                          let val r = Vector.sub (ps, k)
                          in if RelCol.isNullAt (pCol, r) then findFirst (k + 1) else r end
                      val b0 = findFirst 0
                    in
                      if b0 < 0 then ~1
                      else
                        let
                          fun scan (k, best) =
                            if k >= len then best
                            else
                              let val r = Vector.sub (ps, k)
                              in
                                if RelCol.isNullAt (pCol, r) then scan (k + 1, best)
                                else
                                  let val ord = RelColInternal.cmpAt (pCol, r, best)
                                  in
                                    if (isMax andalso ord = GREATER) orelse (not isMax andalso ord = LESS) then
                                      scan (k + 1, r)
                                    else scan (k + 1, best)
                                  end
                              end
                        in
                          scan (0, b0)
                        end
                    end)
              in
                PExtremum (RelColInternal.gather (pCol, picks), isMax)
              end
          | PGroupingCol (oc, cols) => PGroupingCol (oc, cols)
        end

      fun finalizePartial (activeSet : FdSet.attr_set, ng : int, outAny : RelCol.any_col, ps : partial_state)
            : RelCol.col_data =
        let val outNm = RelCol.anyName outAny
        in
          case ps of
            PCount arr =>
              RelCol.tabulate (RelCol.int outNm) ng (fn g => Array.sub (arr, g))
          | PSumReal (sums, cnts, isMean) =>
              RelCol.tabulateOpt (RelCol.real outNm) ng (fn g =>
                let val c = Array.sub (cnts, g)
                in
                  if c = 0 then NONE
                  else if isMean then SOME (RealArray.sub (sums, g) / Real.fromInt c)
                  else SOME (RealArray.sub (sums, g))
                end)
          | PSumInt (sums, cnts) =>
              RelCol.tabulateOpt (RelCol.int outNm) ng (fn g =>
                if Array.sub (cnts, g) = 0 then NONE else SOME (Array.sub (sums, g)))
          | PSumInt64 (sums, cnts) =>
              RelCol.tabulateOpt (RelCol.int64 outNm) ng (fn g =>
                if Array.sub (cnts, g) = 0 then NONE else SOME (Array.sub (sums, g)))
          | PExtremum (d, _) => d
          | PGroupingCol (oc, cols) =>
              let val bm = RelExprInternal.evalGroupingBitmask (cols, activeSet)
              in RelCol.tabulate oc ng (fn _ => bm) end
        end

      val () =
        List.app (fn idx =>
          let
            val LatticeNode {cols, parentIdx, ...} = Vector.sub (nodes, idx)
          in
            case parentIdx of
              NONE =>
                let
                  val keyData = List.map (fn c => inLookup (RelCol.anyName c)) cols
                  val (groups, reps) = groupRowIndices (keyData, inN, List.null cols)
                  val ng = Vector.length groups
                  val outKeys = List.map (fn c => RelColInternal.gather (c, reps)) keyData
                  val partials = Vector.tabulate (nAggs, fn a => computeBasePartial groups (Vector.sub (aggInfoVec, a)))
                in
                  Array.update (cuboidData, idx, SOME (outKeys, ng, partials))
                end
            | SOME pIdx =>
                let
                  val (pKeyCols, pNg, pPartials) =
                    case Array.sub (cuboidData, pIdx) of
                      SOME x => x
                    | NONE => raise ExecViolation "Internal error: parent cuboid not yet evaluated"
                  val pLookup = makeColLookup pKeyCols
                  val keyData = List.map (fn c => pLookup (RelCol.anyName c)) cols
                  val (childGroups, reps) = groupRowIndices (keyData, pNg, List.null cols)
                  val ng = Vector.length childGroups
                  val outKeys = List.map (fn c => RelColInternal.gather (c, reps)) keyData
                  val partials = Vector.tabulate (nAggs, fn a => rollupPartial childGroups (Vector.sub (pPartials, a)))
                in
                  Array.update (cuboidData, idx, SOME (outKeys, ng, partials))
                end
          end) evalOrder

      val perCuboidCols =
        List.tabulate (m, fn idx =>
          let
            val LatticeNode {activeSet, ...} = Vector.sub (nodes, idx)
            val (cKeyCols, ng, partials) =
              case Array.sub (cuboidData, idx) of
                SOME x => x
              | NONE => raise ExecViolation "Internal error: missing cuboid result"
            val cKeyLookup = makeColLookup cKeyCols
            val keyOut =
              List.map (fn c =>
                let val nm = RelCol.anyName c
                in
                  if FdSet.setMember (activeSet, nm) then cKeyLookup nm
                  else RelColInternal.makeAllNull (c, ng)
                end) allKeyCols
            val aggOut =
              List.tabulate (nAggs, fn a =>
                finalizePartial (activeSet, ng, RelExprInternal.Agg.outCol (#1 (Vector.sub (aggInfoVec, a))),
                                 Vector.sub (partials, a)))
          in
            keyOut @ aggOut
          end)

      val outCols =
        case perCuboidCols of
          [] =>
            List.map (fn c => RelColInternal.makeAllNull (c, 0)) (allKeyCols @ outAggCols)
        | firstCols :: _ =>
            List.tabulate (List.length firstCols, fn colIdx =>
              RelColInternal.concat (RelCol.dataName (List.nth (firstCols, colIdx)),
                                     List.map (fn cs => List.nth (cs, colIdx)) perCuboidCols))
    in
      {cols = outCols, fds = FdSet.empty, rejectNaN = #rejectNaN inRes, telemetry = #telemetry inRes}
    end

  (* ---- Main Plan Executor ---- *)

  val maxIntVal : int =
    case Int.maxInt of
      SOME m => m
    | NONE => 1073741823

  fun safeMulPairCount (opName : string, lN : int, rN : int) : int =
    if lN = 0 orelse rN = 0 then 0
    else if lN > maxIntVal div rN then
      raise ExecViolation (opName ^ ": Cartesian product row count overflows int")
    else
      lN * rN

  datatype div_b_set =
      DivSmall of int list
    | DivHash of unit IntTable.table * int ref

  fun exec (p : plan) : exec_result =
    let
      val () = checkDepths p
    in
      case p of
        Scan {cols, fds, rejectNaN} =>
          let val _ = validateColumns cols
          in {cols = cols, fds = fds, rejectNaN = rejectNaN, telemetry = emptyTelemetry} end
      | ExternalScan (BackendSource s) =>
          let
            val (cols, nrows, tel) = #execute s ()
            val actualN = validateColumns cols
            val _ =
              if actualN <> nrows then
                raise LengthMismatch ("ExternalScan row count mismatch: reported "
                                      ^ Int.toString nrows ^ ", got " ^ Int.toString actualN)
              else ()
          in
            {cols = cols, fds = FdSet.empty, rejectNaN = false, telemetry = tel}
          end
      | Select (pred, inp) =>
          let
            val res = exec inp
            val cols = #cols res
            val nrows = nrowsOfCols cols
            val lookup = makeColLookup cols
            val idxs = RelExprInternal.evalFilterIdxs pred lookup nrows
            val outCols = gatherAll (cols, idxs)
            val outFds = FdSet.propagateSelect (#fds res, RelExprInternal.selectHints pred)
          in
            {cols = outCols, fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | Project {cols = projCols, dropKeys, input} =>
          let
            val res = exec input
            val inCols = #cols res
            val lookup = makeColLookup inCols
            val seenOut = StringTable.new 16
            val outColsRaw =
              List.map (fn c =>
                let
                  val nm = RelCol.anyName c
                  val () =
                    if StringTable.member (seenOut, nm) then
                      raise SchemaViolation ("project: duplicate column '" ^ nm ^ "'")
                    else StringTable.insert (seenOut, nm, ())
                  val d = lookup nm
                in
                  if RelColInternal.anyMatchesData (c, d) then d
                  else raise RelCol.TypeMismatch ("project: type mismatch on column '" ^ nm ^ "'")
                end) projCols
            val universe = FdSet.setFromList (List.map RelCol.dataName inCols)
            val keep = FdSet.setFromList (List.map RelCol.anyName projCols)
            val () =
              if not dropKeys andalso not (FdSet.isEmpty (#fds res)) then
                if not (FdSet.isSuperkey ({universe = universe, fds = #fds res}, keep)) then
                  raise SchemaViolation ("project: projection drops all candidate keys without an implied surviving key (use projectDroppingKeys)")
                else ()
              else ()
            val (finalCols, outFds) =
              if dropKeys then
                let
                  val nrows = nrowsOfCols outColsRaw
                  val idxs = distinctIndicesOn (outColsRaw, nrows)
                in
                  (gatherAll (outColsRaw, idxs), FdSet.empty)
                end
              else
                (outColsRaw, FdSet.propagateProject {universe = universe, keep = keep, fds = #fds res})
          in
            {cols = finalCols, fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | ProjectNames {names, dropKeys, input} =>
          let
            val res = exec input
            val inCols = #cols res
            val lookup = makeColLookup inCols
            val seenOut = StringTable.new 16
            val outColsRaw =
              List.map (fn nm =>
                let
                  val () =
                    if StringTable.member (seenOut, nm) then
                      raise SchemaViolation ("projectNames: duplicate column '" ^ nm ^ "'")
                    else StringTable.insert (seenOut, nm, ())
                in
                  lookup nm
                end) names
            val universe = FdSet.setFromList (List.map RelCol.dataName inCols)
            val keep = FdSet.setFromList names
            val () =
              if not dropKeys andalso not (FdSet.isEmpty (#fds res)) then
                if not (FdSet.isSuperkey ({universe = universe, fds = #fds res}, keep)) then
                  raise SchemaViolation ("projectNames: projection drops all candidate keys without an implied surviving key (use projectDroppingKeys)")
                else ()
              else ()
            val (finalCols, outFds) =
              if dropKeys then
                let
                  val nrows = nrowsOfCols outColsRaw
                  val idxs = distinctIndicesOn (outColsRaw, nrows)
                in
                  (gatherAll (outColsRaw, idxs), FdSet.empty)
                end
              else
                (outColsRaw, FdSet.propagateProject {universe = universe, keep = keep, fds = #fds res})
          in
            {cols = finalCols, fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | DropCols {names, dropKeys, input} =>
          let
            val res = exec input
            val inCols = #cols res
            val _ = List.app (fn nm => ignore (makeColLookup inCols nm)) names
            val dropSet = FdSet.setFromList names
            val keptCols = List.filter (fn c => not (FdSet.setMember (dropSet, RelCol.dataName c))) inCols
            val universe = FdSet.setFromList (List.map RelCol.dataName inCols)
            val keep = FdSet.setFromList (List.map RelCol.dataName keptCols)
            val () =
              if not dropKeys andalso not (FdSet.isEmpty (#fds res)) then
                if not (FdSet.isSuperkey ({universe = universe, fds = #fds res}, keep)) then
                  raise SchemaViolation ("dropCols: dropping columns removes all candidate keys without an implied surviving key (use projectDroppingKeys)")
                else ()
              else ()
            val (finalCols, outFds) =
              if dropKeys then
                let
                  val nrows = nrowsOfCols keptCols
                  val idxs = distinctIndicesOn (keptCols, nrows)
                in
                  (gatherAll (keptCols, idxs), FdSet.empty)
                end
              else
                (keptCols, FdSet.propagateProject {universe = universe, keep = keep, fds = #fds res})
          in
            {cols = finalCols, fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | Rename (mapping, inp) =>
          let
            val res = exec inp
            val inCols = #cols res
            val _ = List.app (fn (oldN, _) => ignore (makeColLookup inCols oldN)) mapping
            val tbl = StringTable.new (List.length mapping * 2 + 4)
            val () = List.app (fn (oldN, newN) => StringTable.insert (tbl, oldN, newN)) mapping
            val outCols =
              List.map (fn c =>
                case StringTable.find (tbl, RelCol.dataName c) of
                  SOME newN => RelColInternal.renameData (c, newN)
                | NONE => c) inCols
            val _ = validateColumns outCols
            val outFds = FdSet.propagateRename {fds = #fds res, mapping = mapping}
          in
            {cols = outCols, fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | Extend {item = ProjItem r, input} =>
          let
            val res = exec input
            val inCols = #cols res
            val nrows = nrowsOfCols inCols
            val outNm = RelCol.anyName (#outCol r)
            val () =
              if List.exists (fn c => RelCol.dataName c = outNm) inCols then
                raise SchemaViolation ("extend: column '" ^ outNm ^ "' already exists (use withCol to overwrite)")
              else ()
            val lookup = makeColLookup inCols
            val newCol = #eval r lookup nrows
            val outFds = FdSet.propagateExtend {fds = #fds res, deps = #deps r, newAttr = outNm}
          in
            {cols = inCols @ [newCol], fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | WithCols {items, input} =>
          let
            val res = exec input
            val inCols = #cols res
            val nrows = nrowsOfCols inCols
            val lookup = makeColLookup inCols
            val itemTbl = StringTable.new (List.length items * 2 + 4)
            val evaled =
              List.map (fn ProjItem r =>
                let
                  val nm = RelCol.anyName (#outCol r)
                  val () =
                    if StringTable.member (itemTbl, nm) then
                      raise SchemaViolation ("withCols: duplicate target column '" ^ nm ^ "'")
                    else ()
                  val colD = #eval r lookup nrows
                in
                  StringTable.insert (itemTbl, nm, (colD, #deps r));
                  (nm, colD, #deps r)
                end) items
            val updatedCols =
              List.map (fn c =>
                case StringTable.find (itemTbl, RelCol.dataName c) of
                  SOME (c', _) => c'
                | NONE => c) inCols
            val addedCols =
              List.foldr (fn ((nm, colD, _), acc) =>
                if List.exists (fn c => RelCol.dataName c = nm) inCols then acc
                else colD :: acc) [] evaled
            val overwrittenSet = FdSet.setFromList (List.map #1 evaled)
            val survivingFds =
              List.foldr (fn ({lhs, rhs}, acc) =>
                if not (attrSetIsEmpty (FdSet.setInter (lhs, overwrittenSet))) then acc
                else
                  let val rhs' = FdSet.setDiff (rhs, overwrittenSet)
                  in if attrSetIsEmpty rhs' then acc else {lhs = lhs, rhs = rhs'} :: acc end)
                [] (FdSet.toList (#fds res))
            val addedFds =
              List.foldr (fn ((nm, _, ds), acc) =>
                if attrSetIsEmpty (FdSet.setInter (ds, overwrittenSet)) then {lhs = ds, rhs = FdSet.setFromList [nm]} :: acc
                else acc) [] evaled
            val outFds = FdSet.fromList (survivingFds @ addedFds)
          in
            {cols = updatedCols @ addedCols, fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | Join {kind, on, left, right} =>
          execJoin (kind, on, exec left, exec right)
      | ThetaJoin {pred, left, right} =>
          let
            val lRes = exec left
            val rRes = exec right
            val lCols = #cols lRes
            val rCols = #cols rRes
            val lN = nrowsOfCols lCols
            val rN = nrowsOfCols rCols
            val () =
              List.app (fn rc =>
                let val rn = RelCol.dataName rc
                in
                  if List.exists (fn lc => RelCol.dataName lc = rn) lCols then
                    raise SchemaViolation ("thetaJoin: duplicate column '" ^ rn ^ "'")
                  else ()
                end) rCols
            val tel = mergeTelemetry (#telemetry lRes, #telemetry rRes)
            val rejectNaN = #rejectNaN lRes orelse #rejectNaN rRes
            val totalPairs = safeMulPairCount ("thetaJoin", lN, rN)
          in
            if totalPairs = 0 then
              let
                val emptyL = gatherAll (lCols, Vector.fromList [])
                val emptyR = gatherAll (rCols, Vector.fromList [])
                val _ = RelExprInternal.bind pred (makeColLookup (emptyL @ emptyR))
              in
                {cols = emptyL @ emptyR, fds = FdSet.empty, rejectNaN = rejectNaN, telemetry = tel}
              end
            else
              let
                val predDeps = RelExprInternal.deps pred
                val lPredCols = List.filter (fn c => FdSet.setMember (predDeps, RelCol.dataName c)) lCols
                val rPredCols = List.filter (fn c => FdSet.setMember (predDeps, RelCol.dataName c)) rCols
                val chunkL = Int.max (1, 16384 div rN)
                val lOutDyn = DynArray.new (Int.min (totalPairs, 64), 0)
                val rOutDyn = DynArray.new (Int.min (totalPairs, 64), 0)
                fun runChunk lStart =
                  if lStart >= lN then ()
                  else
                    let
                      val lEnd = Int.min (lN, lStart + chunkL)
                      val nLChunk = lEnd - lStart
                      val cPairs = nLChunk * rN
                      val lPicks = Vector.tabulate (cPairs, fn k => lStart + (k div rN))
                      val rPicks = Vector.tabulate (cPairs, fn k => k mod rN)
                      val chunkCols = gatherAll (lPredCols, lPicks) @ gatherAll (rPredCols, rPicks)
                      val lookup = makeColLookup chunkCols
                      val hits = RelExprInternal.evalFilterIdxs pred lookup cPairs
                    in
                      Vector.app (fn k =>
                        (DynArray.push (lOutDyn, lStart + (k div rN));
                         DynArray.push (rOutDyn, k mod rN))) hits;
                      runChunk lEnd
                    end
                val () = runChunk 0
                val outCols =
                  gatherAll (lCols, DynArray.toVector lOutDyn)
                  @ gatherAll (rCols, DynArray.toVector rOutDyn)
                val baseFds = FdSet.propagateJoin {left = #fds lRes, right = #fds rRes, eqPairs = []}
                val outFds = FdSet.propagateSelect (baseFds, RelExprInternal.selectHints pred)
              in
                {cols = outCols, fds = outFds, rejectNaN = rejectNaN, telemetry = tel}
              end
          end
      | Product {left, right} =>
          let
            val lRes = exec left
            val rRes = exec right
            val lCols = #cols lRes
            val rCols = #cols rRes
            val lN = nrowsOfCols lCols
            val rN = nrowsOfCols rCols
            val () =
              List.app (fn rc =>
                let val rn = RelCol.dataName rc
                in
                  if List.exists (fn lc => RelCol.dataName lc = rn) lCols then
                    raise SchemaViolation ("product: overlapping column '" ^ rn ^ "' (use crossJoinWithSuffix)")
                  else ()
                end) rCols
            val total = safeMulPairCount ("product", lN, rN)
            val lPicks = Vector.tabulate (total, fn k => k div rN)
            val rPicks = Vector.tabulate (total, fn k => k mod rN)
            val outCols = gatherAll (lCols, lPicks) @ gatherAll (rCols, rPicks)
            val outFds = FdSet.propagateJoin {left = #fds lRes, right = #fds rRes, eqPairs = []}
          in
            {
              cols = outCols,
              fds = outFds,
              rejectNaN = #rejectNaN lRes orelse #rejectNaN rRes,
              telemetry = mergeTelemetry (#telemetry lRes, #telemetry rRes)
            }
          end
      | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
          let
            val lRes = exec left
            val rRes = exec right
            val lCols = #cols lRes
            val rCols = #cols rRes
            val lN = nrowsOfCols lCols
            val rN = nrowsOfCols rCols
            val lNames = FdSet.setFromList (List.map RelCol.dataName lCols)
            val rNames = FdSet.setFromList (List.map RelCol.dataName rCols)
            val lMap =
              List.foldr (fn (c, acc) =>
                let val nm = RelCol.dataName c
                in if FdSet.setMember (rNames, nm) then (nm, nm ^ leftSuffix) :: acc else acc end) [] lCols
            val rMap =
              List.foldr (fn (c, acc) =>
                let val nm = RelCol.dataName c
                in if FdSet.setMember (lNames, nm) then (nm, nm ^ rightSuffix) :: acc else acc end) [] rCols
            val lCols' =
              List.map (fn c =>
                let val nm = RelCol.dataName c
                in if FdSet.setMember (rNames, nm) then RelColInternal.renameData (c, nm ^ leftSuffix) else c end) lCols
            val rCols' =
              List.map (fn c =>
                let val nm = RelCol.dataName c
                in if FdSet.setMember (lNames, nm) then RelColInternal.renameData (c, nm ^ rightSuffix) else c end) rCols
            val () =
              let
                val seen = StringTable.new ((List.length lCols' + List.length rCols') * 2 + 4)
              in
                List.app (fn c =>
                  let val nm = RelCol.dataName c
                  in
                    if StringTable.member (seen, nm) then
                      raise SchemaViolation ("crossJoinWithSuffix: column collision '" ^ nm ^ "' after suffixing")
                    else
                      StringTable.insert (seen, nm, ())
                  end) (lCols' @ rCols')
              end
            val total = safeMulPairCount ("crossJoinWithSuffix", lN, rN)
            val lPicks = Vector.tabulate (total, fn k => k div rN)
            val rPicks = Vector.tabulate (total, fn k => k mod rN)
            val outCols = gatherAll (lCols', lPicks) @ gatherAll (rCols', rPicks)
            val fdsL' = FdSet.propagateRename {fds = #fds lRes, mapping = lMap}
            val fdsR' = FdSet.propagateRename {fds = #fds rRes, mapping = rMap}
            val outFds = FdSet.propagateJoin {left = fdsL', right = fdsR', eqPairs = []}
          in
            {
              cols = outCols,
              fds = outFds,
              rejectNaN = #rejectNaN lRes orelse #rejectNaN rRes,
              telemetry = mergeTelemetry (#telemetry lRes, #telemetry rRes)
            }
          end
      | Divide {left, right} =>
          let
            val lRes = exec left
            val rRes = exec right
            val lCols = #cols lRes
            val rCols = #cols rRes
            val lLookup = makeColLookup lCols
            val () =
              List.app (fn rc =>
                let val lc = lLookup (RelCol.dataName rc)
                in
                  if RelColInternal.dataMatches (lc, rc) then ()
                  else raise RelCol.TypeMismatch ("divide: column type mismatch on '" ^ RelCol.dataName rc ^ "'")
                end) rCols
            val rNames = FdSet.setFromList (List.map RelCol.dataName rCols)
            val aCols = List.filter (fn c => not (FdSet.setMember (rNames, RelCol.dataName c))) lCols
            val bColsInL = List.map (fn rc => lLookup (RelCol.dataName rc)) rCols
            val () =
              if List.null aCols then
                raise SchemaViolation "divide: left relation has no attributes outside right relation"
              else ()
            val lN = nrowsOfCols lCols
            val rN = nrowsOfCols rCols
            val tel = mergeTelemetry (#telemetry lRes, #telemetry rRes)
          in
            if List.null rCols orelse rN = 0 then
              (* Vacuously every distinct A-tuple matches empty S *)
              let val aIdxs = distinctIndicesOn (aCols, lN)
              in {cols = gatherAll (aCols, aIdxs), fds = FdSet.empty, rejectNaN = #rejectNaN lRes, telemetry = tel} end
            else if lN = 0 then
              {cols = gatherAll (aCols, Vector.fromList []), fds = FdSet.empty, rejectNaN = #rejectNaN lRes, telemetry = tel}
            else
              let
                val sUniq = distinctIndicesOn (rCols, rN)
                val m = Vector.length sUniq
                val rVec = Vector.fromList rCols
                val sTbl : (int * int) list IntTable.table = IntTable.new (Int.min (m * 2, 65536) + 8)
                val () =
                  Vector.appi (fn (bId, rRow) =>
                    let
                      val h = rowHash (rVec, rRow)
                      val prev = case IntTable.find (sTbl, h) of SOME x => x | NONE => []
                    in
                      IntTable.insert (sTbl, h, (rRow, bId) :: prev)
                    end) sUniq

                val bInLVec = Vector.fromList bColsInL
                fun lookupBId lRow =
                  let val h = rowHash (bInLVec, lRow)
                  in
                    case IntTable.find (sTbl, h) of
                      NONE => NONE
                    | SOME bucket =>
                        (case List.find (fn (sRow, _) => rowsEqualCross (bInLVec, lRow, rVec, sRow)) bucket of
                           SOME (_, bId) => SOME bId
                         | NONE => NONE)
                  end

                val aVec = Vector.fromList aCols
                val aTbl : (int * int) list IntTable.table = IntTable.new (Int.min (lN * 2, 65536) + 8)
                val aReps = DynArray.new (Int.min (lN, 64), 0)
                val aMatchedB = DynArray.new (Int.min (lN, 64), DivSmall [])
                val useHashSet = m > 8

                fun makeBSet (bId : int) : div_b_set =
                  if useHashSet then
                    let val t = IntTable.new 16
                    in IntTable.insert (t, bId, ()); DivHash (t, ref 1) end
                  else DivSmall [bId]

                fun addBSet (aId : int, bId : int) : unit =
                  case DynArray.sub (aMatchedB, aId) of
                    DivSmall prev =>
                      if List.exists (fn x => x = bId) prev then ()
                      else DynArray.update (aMatchedB, aId, DivSmall (bId :: prev))
                  | DivHash (t, cntR) =>
                      if IntTable.member (t, bId) then ()
                      else (IntTable.insert (t, bId, ()); cntR := !cntR + 1)

                fun sizeBSet (bs : div_b_set) : int =
                  case bs of
                    DivSmall xs => List.length xs
                  | DivHash (_, cntR) => !cntR

                fun scanL lRow =
                  if lRow >= lN then ()
                  else
                    (case lookupBId lRow of
                       NONE => ()
                     | SOME bId =>
                         let
                           val h = rowHash (aVec, lRow)
                           val bucket = case IntTable.find (aTbl, h) of SOME b => b | NONE => []
                         in
                           case List.find (fn (a0, _) => rowsEqual (aVec, a0, lRow)) bucket of
                             SOME (_, aId) => addBSet (aId, bId)
                           | NONE =>
                               let val aId = DynArray.length aReps
                               in
                                 IntTable.insert (aTbl, h, (lRow, aId) :: bucket);
                                 DynArray.push (aReps, lRow);
                                 DynArray.push (aMatchedB, makeBSet bId)
                               end
                         end;
                     scanL (lRow + 1))
                val () = scanL 0

                val outDyn = DynArray.new (DynArray.length aReps, 0)
                fun collect aId =
                  if aId >= DynArray.length aReps then ()
                  else
                    (if sizeBSet (DynArray.sub (aMatchedB, aId)) = m then
                       DynArray.push (outDyn, DynArray.sub (aReps, aId))
                     else ();
                     collect (aId + 1))
                val () = collect 0
              in
                {
                  cols = gatherAll (aCols, DynArray.toVector outDyn),
                  fds = FdSet.empty,
                  rejectNaN = #rejectNaN lRes,
                  telemetry = tel
                }
              end
          end
      | SetOp {setOp = opS, left, right} =>
          let
            val lRes = exec left
            val rRes = exec right
            val lCols = #cols lRes
            val rCols = #cols rRes
            val rLookup = makeColLookup rCols
            val () =
              if List.length lCols <> List.length rCols then
                raise SchemaViolation "SetOp: left and right schemas have different column counts"
              else ()
            val rAligned =
              List.map (fn lc =>
                let val rc = rLookup (RelCol.dataName lc)
                in
                  if RelColInternal.dataMatches (lc, rc) then rc
                  else raise RelCol.TypeMismatch ("SetOp: type mismatch on column '" ^ RelCol.dataName lc ^ "'")
                end) lCols
            val lN = nrowsOfCols lCols
            val rN = nrowsOfCols rAligned
            val tel = mergeTelemetry (#telemetry lRes, #telemetry rRes)
            val rej = #rejectNaN lRes orelse #rejectNaN rRes
          in
            case opS of
              SetUnionAll =>
                let
                  val outCols =
                    ListPair.map (fn (lc, rc) =>
                      RelColInternal.concat (RelCol.dataName lc, [lc, rc])) (lCols, rAligned)
                in
                  {cols = outCols, fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
            | SetUnion =>
                let
                  val catCols =
                    ListPair.map (fn (lc, rc) =>
                      RelColInternal.concat (RelCol.dataName lc, [lc, rc])) (lCols, rAligned)
                  val idxs = distinctIndicesOn (catCols, lN + rN)
                in
                  {cols = gatherAll (catCols, idxs), fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
            | SetIntersect =>
                let
                  val lVec = Vector.fromList lCols
                  val rVec = Vector.fromList rAligned
                  val rTbl : int list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                  fun buildR r =
                    if r >= rN then ()
                    else
                      let
                        val h = rowHash (rVec, r)
                        val prev = case IntTable.find (rTbl, h) of SOME b => b | NONE => []
                      in
                        IntTable.insert (rTbl, h, r :: prev);
                        buildR (r + 1)
                      end
                  val () = buildR 0
                  val lTbl : int list IntTable.table = IntTable.new (Int.min (lN * 2, 65536) + 8)
                  val outDyn = DynArray.new (Int.min (lN, 64), 0)
                  fun probeL l =
                    if l >= lN then ()
                    else
                      let
                        val h = rowHash (lVec, l)
                        val inR =
                          case IntTable.find (rTbl, h) of
                            NONE => false
                          | SOME rb => List.exists (fn r => rowsEqualCross (lVec, l, rVec, r)) rb
                      in
                        if inR then
                          let
                            val lb = case IntTable.find (lTbl, h) of SOME b => b | NONE => []
                          in
                            if List.exists (fn l0 => rowsEqual (lVec, l0, l)) lb then ()
                            else (IntTable.insert (lTbl, h, l :: lb); DynArray.push (outDyn, l))
                          end
                        else ();
                        probeL (l + 1)
                      end
                  val () = probeL 0
                in
                  {cols = gatherAll (lCols, DynArray.toVector outDyn), fds = #fds lRes, rejectNaN = rej, telemetry = tel}
                end
            | SetDiff =>
                let
                  val lVec = Vector.fromList lCols
                  val rVec = Vector.fromList rAligned
                  val rTbl : int list IntTable.table = IntTable.new (Int.min (rN * 2, 65536) + 8)
                  fun buildR r =
                    if r >= rN then ()
                    else
                      let
                        val h = rowHash (rVec, r)
                        val prev = case IntTable.find (rTbl, h) of SOME b => b | NONE => []
                      in
                        IntTable.insert (rTbl, h, r :: prev);
                        buildR (r + 1)
                      end
                  val () = buildR 0
                  val lTbl : int list IntTable.table = IntTable.new (Int.min (lN * 2, 65536) + 8)
                  val outDyn = DynArray.new (Int.min (lN, 64), 0)
                  fun probeL l =
                    if l >= lN then ()
                    else
                      let
                        val h = rowHash (lVec, l)
                        val inR =
                          case IntTable.find (rTbl, h) of
                            NONE => false
                          | SOME rb => List.exists (fn r => rowsEqualCross (lVec, l, rVec, r)) rb
                      in
                        if not inR then
                          let
                            val lb = case IntTable.find (lTbl, h) of SOME b => b | NONE => []
                          in
                            if List.exists (fn l0 => rowsEqual (lVec, l0, l)) lb then ()
                            else (IntTable.insert (lTbl, h, l :: lb); DynArray.push (outDyn, l))
                          end
                        else ();
                        probeL (l + 1)
                      end
                  val () = probeL 0
                in
                  {cols = gatherAll (lCols, DynArray.toVector outDyn), fds = #fds lRes, rejectNaN = rej, telemetry = tel}
                end
          end
      | Distinct inp =>
          let
            val res = exec inp
            val cols = #cols res
            val nrows = nrowsOfCols cols
            val idxs = distinctIndicesOn (cols, nrows)
          in
            {cols = gatherAll (cols, idxs), fds = #fds res, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | DistinctOn (cs, inp) =>
          let
            val res = exec inp
            val cols = #cols res
            val nrows = nrowsOfCols cols
            val lookup = makeColLookup cols
            val keyCols =
              List.map (fn c =>
                let val d = lookup (RelCol.anyName c)
                in
                  if RelColInternal.anyMatchesData (c, d) then d
                  else raise RelCol.TypeMismatch ("distinctOn: type mismatch on '" ^ RelCol.anyName c ^ "'")
                end) cs
            val idxs = distinctIndicesOn (keyCols, nrows)
          in
            {cols = gatherAll (cols, idxs), fds = FdSet.empty, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | Limit (n, inp) =>
          let
            val _ = if n < 0 then raise ExecViolation ("limit: negative limit " ^ Int.toString n) else ()
            val res = exec inp
            val cols = #cols res
            val nrows = nrowsOfCols cols
            val k = Int.min (n, nrows)
            val outCols = List.map (fn c => RelColInternal.slice (c, 0, k)) cols
          in
            {cols = outCols, fds = #fds res, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | Sort (specs, inp) =>
          let
            val res = exec inp
            val cols = #cols res
            val nrows = nrowsOfCols cols
            val lookup = makeColLookup cols
            val specCols =
              List.map (fn sp =>
                let
                  val info = RelExprInternal.sortInfo sp
                  val d = lookup (RelCol.anyName (#col info))
                  val _ =
                    if RelColInternal.anyMatchesData (#col info, d) then ()
                    else raise RelCol.TypeMismatch ("sort: type mismatch on '" ^ RelCol.anyName (#col info) ^ "'")
                in
                  (d, #dir info, #nulls info)
                end) specs
            val idxsArr = Array.tabulate (nrows, fn i => i)
            fun cmpRow (r1, r2) =
              let
                fun loop [] = Int.compare (r1, r2)
                  | loop ((d, dir, nulls) :: rest) =
                      let
                        val n1 = RelCol.isNullAt (d, r1)
                        val n2 = RelCol.isNullAt (d, r2)
                        val ord =
                          case (n1, n2) of
                            (true, true) => EQUAL
                          | (true, false) =>
                              (case nulls of RelExprInternal.NullsFirst => LESS | RelExprInternal.NullsLast => GREATER)
                          | (false, true) =>
                              (case nulls of RelExprInternal.NullsFirst => GREATER | RelExprInternal.NullsLast => LESS)
                          | (false, false) =>
                              let val c = RelColInternal.cmpAt (d, r1, r2)
                              in
                                case dir of
                                  RelExprInternal.Asc => c
                                | RelExprInternal.Desc => (case c of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
                              end
                      in
                        case ord of EQUAL => loop rest | _ => ord
                      end
              in
                loop specCols
              end
            val () = if nrows > 1 andalso not (List.null specCols) then ArraySort.sort cmpRow idxsArr else ()
          in
            {cols = gatherAll (cols, Array.vector idxsArr), fds = #fds res, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | GroupBy {by, aggs, input} =>
          let
            val res = exec input
            val inCols = #cols res
            val inN = nrowsOfCols inCols
            val lookup = makeColLookup inCols
            val keyCols =
              List.map (fn c =>
                let val d = lookup (RelCol.anyName c)
                in
                  if RelColInternal.anyMatchesData (c, d) then d
                  else raise RelCol.TypeMismatch ("groupBy: type mismatch on '" ^ RelCol.anyName c ^ "'")
                end) by
            val seenOut = StringTable.new 16
            val () = List.app (fn c => StringTable.insert (seenOut, RelCol.anyName c, ())) by
            val () =
              List.app (fn a =>
                let val nm = RelCol.anyName (RelExprInternal.Agg.outCol a)
                in
                  if StringTable.member (seenOut, nm) then
                    raise SchemaViolation ("groupBy: duplicate output column '" ^ nm ^ "'")
                  else StringTable.insert (seenOut, nm, ())
                end) aggs
            val (groups, reps) = groupRowIndices (keyCols, inN, false)
            val outKeys = gatherAll (keyCols, reps)
            val outAggs = List.map (fn a => RelExprInternal.evalAgg a lookup inN groups NONE) aggs
            val byNames = FdSet.setFromList (List.map RelCol.anyName by)
            val aggNames = FdSet.setFromList (List.map (fn a => RelCol.anyName (RelExprInternal.Agg.outCol a)) aggs)
            val universe = FdSet.setFromList (List.map RelCol.dataName inCols)
            val outFds = FdSet.propagateGroup {universe = universe, by = byNames, aggs = aggNames, fds = #fds res}
          in
            {cols = outKeys @ outAggs, fds = outFds, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | AggAll {aggs, input} =>
          let
            val res = exec input
            val inCols = #cols res
            val inN = nrowsOfCols inCols
            val lookup = makeColLookup inCols
            val seenOut = StringTable.new 16
            val () =
              List.app (fn a =>
                let val nm = RelCol.anyName (RelExprInternal.Agg.outCol a)
                in
                  if StringTable.member (seenOut, nm) then
                    raise SchemaViolation ("aggAll: duplicate output column '" ^ nm ^ "'")
                  else StringTable.insert (seenOut, nm, ())
                end) aggs
            val allGroup = Vector.fromList [Vector.tabulate (inN, fn i => i)]
            val outAggs = List.map (fn a => RelExprInternal.evalAgg a lookup inN allGroup NONE) aggs
          in
            {cols = outAggs, fds = FdSet.empty, rejectNaN = #rejectNaN res, telemetry = #telemetry res}
          end
      | GroupingSets {sets, aggs, isCube, lattice, input} =>
          let
            val allKeyCols = collectUniqueGroupingCols sets
            val _ =
              if List.length sets > maxCubeCuboids then
                raise ExecViolation ("GroupingSets: cuboid count " ^ Int.toString (List.length sets)
                                     ^ " exceeds maxCubeCuboids = " ^ Int.toString maxCubeCuboids)
              else if isCube andalso List.length allKeyCols > maxCubeDims then
                raise ExecViolation ("cube: dimension count " ^ Int.toString (List.length allKeyCols)
                                     ^ " exceeds maxCubeDims = " ^ Int.toString maxCubeDims)
              else ()
            val inRes = exec input
          in
            case lattice of
              SOME lp => evalLatticeRollup (lp, aggs, inRes)
            | NONE =>
                let
                  val inCols = #cols inRes
                  val inN = nrowsOfCols inCols
                  val lookup = makeColLookup inCols
                  val () =
                    List.app (fn c =>
                      let val d = lookup (RelCol.anyName c)
                      in
                        if RelColInternal.anyMatchesData (c, d) then ()
                        else raise RelCol.TypeMismatch ("GroupingSets: type mismatch on '" ^ RelCol.anyName c ^ "'")
                      end) allKeyCols
                  val seenOut = StringTable.new 16
                  val () = List.app (fn c => StringTable.insert (seenOut, RelCol.anyName c, ())) allKeyCols
                  val () =
                    List.app (fn a =>
                      let val nm = RelCol.anyName (RelExprInternal.Agg.outCol a)
                      in
                        if StringTable.member (seenOut, nm) then
                          raise SchemaViolation ("GroupingSets: duplicate output column '" ^ nm ^ "'")
                        else StringTable.insert (seenOut, nm, ())
                      end) aggs

                  val perSetCols =
                    List.map (fn setCols =>
                      let
                        val activeSet = FdSet.setFromList (List.map RelCol.anyName setCols)
                        val keyData = List.map (fn c => lookup (RelCol.anyName c)) setCols
                        val (groups, reps) = groupRowIndices (keyData, inN, List.null setCols)
                        val ng = Vector.length groups
                        val activeVec = SOME (Vector.tabulate (ng, fn _ => activeSet))
                        val cLookup = makeColLookup (gatherAll (keyData, reps))
                        val keyOut =
                          List.map (fn c =>
                            let val nm = RelCol.anyName c
                            in
                              if FdSet.setMember (activeSet, nm) then cLookup nm
                              else RelColInternal.makeAllNull (c, ng)
                            end) allKeyCols
                        val aggOut =
                          List.map (fn a => RelExprInternal.evalAgg a lookup inN groups activeVec) aggs
                      in
                        keyOut @ aggOut
                      end) sets

                  val outAggCols = List.map RelExprInternal.Agg.outCol aggs
                  val outCols =
                    case perSetCols of
                      [] => List.map (fn c => RelColInternal.makeAllNull (c, 0)) (allKeyCols @ outAggCols)
                    | firstCols :: _ =>
                        List.tabulate (List.length firstCols, fn colIdx =>
                          RelColInternal.concat (RelCol.dataName (List.nth (firstCols, colIdx)),
                                                 List.map (fn cs => List.nth (cs, colIdx)) perSetCols))
                in
                  {cols = outCols, fds = FdSet.empty, rejectNaN = #rejectNaN inRes, telemetry = #telemetry inRes}
                end
          end
      | WcojNode {vars, atoms, outCols, residual} =>
          let
            val atomResults = List.map (fn a => (exec (#plan a), #colVars a)) atoms
            val anyRejectNaN = List.exists (fn (r, _) => #rejectNaN r) atomResults
            val () =
              if anyRejectNaN then
                List.app (fn (r, cvs) =>
                  let val lk = makeColLookup (#cols r)
                  in
                    List.app (fn (colNm, _) =>
                      let val c = lk colNm
                      in
                        if RelColInternal.hasNan c then
                          raise NaNKey ("NaN key in WcojNode column '" ^ colNm ^ "' with rejectNaN=true")
                        else ()
                      end) cvs
                  end) atomResults
              else ()
            val tel =
              List.foldl (fn ((r, _), acc) => mergeTelemetry (acc, #telemetry r)) emptyTelemetry atomResults
            val execAtoms =
              List.map (fn (r, cvs) => {cols = #cols r, colVars = cvs}) atomResults
            val joinedCols = RelWcojCore.wcojExec {vars = vars, atoms = execAtoms, outCols = outCols}
            val finalCols =
              case residual of
                NONE => joinedCols
              | SOME pred =>
                  let
                    val nrows = nrowsOfCols joinedCols
                    val lookup = makeColLookup joinedCols
                    val idxs = RelExprInternal.evalFilterIdxs pred lookup nrows
                  in
                    gatherAll (joinedCols, idxs)
                  end
          in
            {cols = finalCols, fds = FdSet.empty, rejectNaN = anyRejectNaN, telemetry = tel}
          end
    end
end
