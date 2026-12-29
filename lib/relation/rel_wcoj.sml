(* CSR-flat sorted multi-column tries, Veldhuizen Leapfrog Triejoin (WCOJ) for
   AGM-optimal cyclic multi-way joins, and stratified semi-naive Datalog
   fixpoint evaluation.

   Implements: REL_WCOJ *)
structure RelWcoj :> REL_WCOJ =
struct
  type 'v trie = 'v RelWcojCore.trie
  type 'v atom = 'v RelWcojCore.atom

  datatype 'v term =
      Var of string
    | Const of 'v

  datatype 'v literal =
      Pos of string * 'v term list
    | Neg of string * 'v term list

  type 'v rule = {
    headPred : string,
    headArgs : 'v term list,
    body : 'v literal list
  }

  type datalog_stats = {
    strata : int,
    iterations : int,
    ruleEvals : int
  }

  exception DatalogError of string

  (* ---- CSR-Flat Multi-Column Tries & Leapfrog Triejoin ---- *)

  val fromTuples = RelWcojCore.fromTuples
  val toTuples = RelWcojCore.toTuples
  val trieSize = RelWcojCore.trieSize
  val trieArity = RelWcojCore.trieArity
  val permute = RelWcojCore.permute

  val atom = RelWcojCore.atom
  val wcoj = RelWcojCore.wcoj
  val wcojCount = RelWcojCore.wcojCount

  (* ---- Columnar WCOJ over Rel.t ---- *)

  fun mergeTelemetry (t1 : RelPlan.exec_telemetry, t2 : RelPlan.exec_telemetry) : RelPlan.exec_telemetry =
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

  fun wcojRel {atoms : (string list * Rel.t) list, varOrder : string list} : Rel.t =
    let
      val varSet =
        let
          val tbl = StringTable.new (List.length varOrder * 2 + 4)
          val () =
            List.app (fn v =>
              if StringTable.member (tbl, v) then
                raise Rel.SchemaError ("RelWcoj.wcojRel: duplicate variable '" ^ v ^ "' in varOrder")
              else
                StringTable.insert (tbl, v, ())) varOrder
        in
          tbl
        end
    in
      if List.null atoms then
        if List.null varOrder then Rel.empty []
        else raise Rel.SchemaError ("RelWcoj.wcojRel: variable '" ^ hd varOrder ^ "' appears in no atom")
      else
        let
          val matAtoms =
            List.map (fn (atomVars, rel) =>
              let
                val cols = RelInternal.columnsOf rel
                val () =
                  if List.length atomVars <> List.length cols then
                    raise Rel.SchemaError
                      ("RelWcoj.wcojRel: variable count (" ^ Int.toString (List.length atomVars)
                       ^ ") does not match column count (" ^ Int.toString (List.length cols) ^ ")")
                  else ()
                val rej = RelInternal.rejectNaNOf rel
                val tel = RelInternal.telemetryOf rel
              in
                (atomVars, cols, rej, tel)
              end) atoms

          val anyRejectNaN = List.exists (fn (_, _, rej, _) => rej) matAtoms
          val mergedTel =
            List.foldl (fn ((_, _, _, tel), acc) => mergeTelemetry (acc, tel))
              RelPlanInternal.emptyTelemetry matAtoms

          val () =
            if anyRejectNaN then
              List.app (fn (atomVars, cols, _, _) =>
                ListPair.app (fn (v, c) =>
                  if StringTable.member (varSet, v) andalso RelColInternal.hasNan c then
                    raise Rel.NaNKey ("RelWcoj.wcojRel: NaN key for variable '" ^ v ^ "'")
                  else ()) (atomVars, cols)) matAtoms
            else ()

          (* Verify every variable in varOrder appears in at least one atom, and any variable
             outside varOrder appears at most once (otherwise it is an unjoined shared variable). *)
          val covered = StringTable.new (List.length varOrder * 2 + 4)
          val extraSeen = StringTable.new 16
          val () =
            List.app (fn (atomVars, _, _, _) =>
              List.app (fn v =>
                if StringTable.member (varSet, v) then StringTable.insert (covered, v, ())
                else if StringTable.member (extraSeen, v) then
                  raise Rel.SchemaError ("RelWcoj.wcojRel: variable '" ^ v
                                         ^ "' appears in multiple positions and must be included in varOrder")
                else StringTable.insert (extraSeen, v, ())) atomVars) matAtoms
          val () =
            List.app (fn v =>
              if StringTable.member (covered, v) then ()
              else raise Rel.SchemaError ("RelWcoj.wcojRel: variable '" ^ v ^ "' appears in no atom")) varOrder

          (* Split atoms into those participating in varOrder vs zero-overlap payload atoms *)
          val (joinAtoms, extraAtoms) =
            List.partition (fn (atomVars, _, _, _) =>
              List.exists (fn v => StringTable.member (varSet, v)) atomVars) matAtoms

          fun renameColsToVars (atomVars, cols) =
            ListPair.map (fn (v, c) => RelColInternal.renameData (c, v)) (atomVars, cols)

          fun cartesianJoinRels rels =
            case rels of
              [] => RelInternal.fromMaterialized {cols = [], fds = FdSet.empty,
                                                  rejectNaN = anyRejectNaN, telemetry = mergedTel}
            | r0 :: rest =>
                List.foldl (fn (r, acc) => Rel.product (acc, r)) r0 rest
        in
          if List.null joinAtoms then
            let
              val extraRels =
                List.map (fn (av, cs, rej, tel) =>
                  RelInternal.fromMaterialized {cols = renameColsToVars (av, cs),
                                                fds = FdSet.empty,
                                                rejectNaN = rej,
                                                telemetry = tel}) extraAtoms
            in
              cartesianJoinRels extraRels
            end
          else if List.null extraAtoms then
            let
              val colAtoms = List.map (fn (av, cs, _, _) => (av, cs)) joinAtoms
              val outCols = RelWcojCore.wcojCols {atoms = colAtoms, varOrder = varOrder}
            in
              RelInternal.fromMaterialized {cols = outCols, fds = FdSet.empty,
                                            rejectNaN = anyRejectNaN, telemetry = mergedTel}
            end
          else
            let
              val colAtoms = List.map (fn (av, cs, _, _) => (av, cs)) joinAtoms
              val joinedCols = RelWcojCore.wcojCols {atoms = colAtoms, varOrder = varOrder}
              val joinedRel =
                RelInternal.fromMaterialized {cols = joinedCols, fds = FdSet.empty,
                                              rejectNaN = anyRejectNaN, telemetry = mergedTel}
              val extraRels =
                List.map (fn (av, cs, rej, tel) =>
                  RelInternal.fromMaterialized {cols = renameColsToVars (av, cs),
                                                fds = FdSet.empty,
                                                rejectNaN = rej,
                                                telemetry = tel}) extraAtoms
            in
              cartesianJoinRels (joinedRel :: extraRels)
            end
        end
    end

  (* ---- Sorted Tuple Vector Helpers for Semi-Naive Datalog ---- *)

  fun cmpVec (cmp : 'v * 'v -> order) (a : 'v vector, b : 'v vector) : order =
    let
      val n = Vector.length a
      fun loop i =
        if i >= n then EQUAL
        else
          case cmp (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun sortUniqueTuples (cmp : 'v * 'v -> order) (ts : 'v vector list) : 'v vector list =
    case ts of
      [] => []
    | [_] => ts
    | _ => ListSort.sortUnique (cmpVec cmp) ts

  (* Both inputs strictly ascending; returns strictly ascending union. *)
  fun mergeSorted (cmp : 'v * 'v -> order) (xs : 'v vector list, ys : 'v vector list) : 'v vector list =
    let
      val cv = cmpVec cmp
      fun loop (a, b, acc) =
        case (a, b) of
          ([], []) => List.rev acc
        | ([], y :: ys') => loop ([], ys', y :: acc)
        | (x :: xs', []) => loop (xs', [], x :: acc)
        | (x :: xs', y :: ys') =>
            case cv (x, y) of
              LESS => loop (xs', b, x :: acc)
            | GREATER => loop (a, ys', y :: acc)
            | EQUAL => loop (xs', ys', x :: acc)
    in
      loop (xs, ys, [])
    end

  (* Both inputs strictly ascending; returns elements of xs absent from ys. *)
  fun diffSorted (cmp : 'v * 'v -> order) (xs : 'v vector list, ys : 'v vector list) : 'v vector list =
    let
      val cv = cmpVec cmp
      fun loop (a, b, acc) =
        case (a, b) of
          ([], _) => List.rev acc
        | (x :: xs', []) => loop (xs', [], x :: acc)
        | (x :: xs', y :: ys') =>
            case cv (x, y) of
              LESS => loop (xs', b, x :: acc)
            | GREATER => loop (a, ys', acc)
            | EQUAL => loop (xs', ys', acc)
    in
      loop (xs, ys, [])
    end

  fun memberSortedVec (cmp : 'v * 'v -> order) (vec : 'v vector vector, key : 'v vector) : bool =
    Option.isSome (BinarySearch.find (cmpVec cmp) (vec, key))

  (* ---- Stratified Semi-Naive Datalog ---- *)

  fun evalSemiNaive {ord : 'v OrdHash.t, edb : (string * 'v trie) list,
                     rules : 'v rule list, maxIters : int}
                    : (string * 'v trie) list * datalog_stats =
    let
      val () =
        if maxIters < 0 then
          raise DatalogError ("evalSemiNaive: negative maxIters (" ^ Int.toString maxIters ^ ")")
        else ()

      val cmp = #compare ord
      val arityTbl : int StringTable.table = StringTable.new 32
      val allKnownRev = ref ([] : string list)

      fun registerArity (pred : string, ar : int) : unit =
        case StringTable.find (arityTbl, pred) of
          NONE =>
            (StringTable.insert (arityTbl, pred, ar);
             allKnownRev := pred :: !allKnownRev)
        | SOME a0 =>
            if a0 <> ar then
              raise DatalogError
                ("Arity mismatch for predicate '" ^ pred ^ "': expected "
                 ^ Int.toString a0 ^ ", got " ^ Int.toString ar)
            else ()

      val () =
        List.app (fn (pred, tr) => registerArity (pred, RelWcojCore.trieArity tr)) edb

      val () =
        List.app (fn {headPred, headArgs, body} =>
          (registerArity (headPred, List.length headArgs);
           List.app (fn Pos (p, args) => registerArity (p, List.length args)
                      | Neg (p, args) => registerArity (p, List.length args)) body)) rules

      fun arityOf pred = StringTable.lookup (arityTbl, pred)

      (* Safety check: every head variable and every negated literal variable must appear in >= 1 Pos literal *)
      val () =
        List.app (fn {headPred, headArgs, body} =>
          let
            val posVars =
              List.foldl (fn (lit, acc) =>
                case lit of
                  Neg _ => acc
                | Pos (_, args) =>
                    List.foldl (fn (Var v, s) => StringSet.add (s, v)
                                 | (Const _, s) => s) acc args)
                StringSet.empty body
            val () =
              List.app (fn Var v =>
                if StringSet.member (posVars, v) then ()
                else raise DatalogError
                  ("Unsafe rule for '" ^ headPred ^ "': head variable '" ^ v
                   ^ "' does not appear in any positive body literal")
                         | Const _ => ()) headArgs
            val () =
              List.app (fn Pos _ => ()
                         | Neg (np, args) =>
                             List.app (fn Var v =>
                               if StringSet.member (posVars, v) then ()
                               else raise DatalogError
                                 ("Unsafe rule for '" ^ headPred ^ "': negated variable '" ^ v
                                  ^ "' in not " ^ np ^ " does not appear in any positive body literal")
                                        | Const _ => ()) args) body
          in
            ()
          end) rules

      val allKnownPreds = ListSort.sortUnique String.compare (!allKnownRev)
      val idbPreds = ListSort.sortUnique String.compare (List.map #headPred rules)
      val idbSet = StringSet.fromList idbPreds
      val edbPreds = ListSort.sortUnique String.compare (List.map #1 edb)
      val modelPreds = ListSort.sortUnique String.compare (edbPreds @ idbPreds)

      (* Current relation map for all predicates *)
      val relTbl : 'v trie StringTable.table = StringTable.new (List.length allKnownPreds * 2 + 8)
      val () =
        List.app (fn p =>
          StringTable.insert (relTbl, p,
            RelWcojCore.fromTuples {arity = arityOf p, ord = ord, tuples = []})) allKnownPreds

      val () =
        List.app (fn (p, tr) =>
          let
            val cur = StringTable.lookup (relTbl, p)
          in
            if RelWcojCore.trieSize cur = 0 then
              StringTable.insert (relTbl, p, tr)
            else if RelWcojCore.trieSize tr = 0 then
              ()
            else
              let
                val merged = mergeSorted cmp (RelWcojCore.toTuples cur, RelWcojCore.toTuples tr)
              in
                StringTable.insert (relTbl, p,
                  RelWcojCore.fromTuples {arity = arityOf p, ord = ord, tuples = merged})
              end
          end) edb

      fun getRel p = StringTable.lookup (relTbl, p)
      fun setRel (p, tr) = StringTable.insert (relTbl, p, tr)
    in
      if List.null rules then
        (List.map (fn p => (p, getRel p)) modelPreds,
         {strata = 0, iterations = 0, ruleEvals = 0})
      else
        let
          (* Build IDB dependency graph: headPred -> bodyIdbPred *)
          val posDepsTbl : string list StringTable.table = StringTable.new (List.length idbPreds * 2 + 4)
          val negDepsTbl : string list StringTable.table = StringTable.new (List.length idbPreds * 2 + 4)
          val allDepsTbl : string list StringTable.table = StringTable.new (List.length idbPreds * 2 + 4)
          val () =
            List.app (fn p =>
              (StringTable.insert (posDepsTbl, p, []);
               StringTable.insert (negDepsTbl, p, []);
               StringTable.insert (allDepsTbl, p, []))) idbPreds

          val () =
            List.app (fn {headPred, body, ...} =>
              List.app (fn lit =>
                case lit of
                  Pos (b, _) =>
                    if StringSet.member (idbSet, b) then
                      (StringTable.insert (posDepsTbl, headPred, b :: StringTable.lookup (posDepsTbl, headPred));
                       StringTable.insert (allDepsTbl, headPred, b :: StringTable.lookup (allDepsTbl, headPred)))
                    else ()
                | Neg (b, _) =>
                    if StringSet.member (idbSet, b) then
                      (StringTable.insert (negDepsTbl, headPred, b :: StringTable.lookup (negDepsTbl, headPred));
                       StringTable.insert (allDepsTbl, headPred, b :: StringTable.lookup (allDepsTbl, headPred)))
                    else ()) body) rules

          val sccs =
            DigraphOrder.sccs String.compare (idbPreds, fn p => StringTable.lookup (allDepsTbl, p))
          val sccVec = Vector.fromList sccs
          val numSccs = Vector.length sccVec

          val sccOfTbl : int StringTable.table = StringTable.new (List.length idbPreds * 2 + 4)
          val () =
            Vector.appi (fn (sccIdx, preds) =>
              List.app (fn p => StringTable.insert (sccOfTbl, p, sccIdx)) preds) sccVec

          (* Check unstratifiable negative recursion (any Neg edge within same SCC) *)
          val () =
            List.app (fn {headPred, body, ...} =>
              let
                val hScc = StringTable.lookup (sccOfTbl, headPred)
              in
                List.app (fn Pos _ => ()
                           | Neg (b, _) =>
                               if StringSet.member (idbSet, b) andalso
                                  StringTable.lookup (sccOfTbl, b) = hScc then
                                 raise DatalogError
                                   ("Unstratifiable negative cycle involving '" ^ headPred
                                    ^ "' and '" ^ b ^ "'")
                               else ()) body
              end) rules

          (* Compute minimal stratification layer per SCC *)
          val layerArr = Array.array (numSccs, 0)
          val () =
            Vector.appi (fn (k, preds) =>
              let
                val l = ref 0
                val () =
                  List.app (fn p =>
                    (List.app (fn b =>
                       let val bScc = StringTable.lookup (sccOfTbl, b)
                       in
                         if bScc <> k then l := Int.max (!l, Array.sub (layerArr, bScc))
                         else ()
                       end) (StringTable.lookup (posDepsTbl, p));
                     List.app (fn b =>
                       let val bScc = StringTable.lookup (sccOfTbl, b)
                       in
                         l := Int.max (!l, Array.sub (layerArr, bScc) + 1)
                       end) (StringTable.lookup (negDepsTbl, p)))) preds
              in
                Array.update (layerArr, k, !l)
              end) sccVec

          val numStrata =
            let
              val mx = Array.foldl Int.max 0 layerArr
            in
              mx + 1
            end

          (* Group rules by SCC index *)
          val sccRulesArr = Array.array (numSccs, [] : 'v rule list)
          val () =
            List.app (fn r =>
              let val k = StringTable.lookup (sccOfTbl, #headPred r)
              in Array.update (sccRulesArr, k, r :: Array.sub (sccRulesArr, k)) end) (List.rev rules)

          val iterations = ref 0
          val ruleEvals = ref 0

          fun freshConstPrefix (usedVars : StringSet.set) : string =
            let
              val usedList = StringSet.toList usedVars
              fun try p =
                if List.exists (fn v => String.isPrefix p v) usedList then
                  try (p ^ "_")
                else p
            in
              try "__c"
            end

          fun evalRule (r : 'v rule, posOverrideOpt : (int * 'v trie) option,
                        negCache : 'v vector vector StringTable.table) : 'v vector list =
            let
              val indexedBody =
                let
                  fun go (_, [], acc) = List.rev acc
                    | go (i, lit :: rest, acc) = go (i + 1, rest, (i, lit) :: acc)
                in
                  go (0, #body r, [])
                end
              val posLits =
                List.mapPartial (fn (i, Pos (p, args)) => SOME (i, p, args) | _ => NONE) indexedBody
              val negLits =
                List.mapPartial (fn (_, Neg (p, args)) => SOME (p, args) | _ => NONE) indexedBody

              fun getNegSortedVec (p : string) : 'v vector vector =
                case StringTable.find (negCache, p) of
                  SOME v => v
                | NONE =>
                    let val v = Vector.fromList (RelWcojCore.toTuples (getRel p))
                    in
                      StringTable.insert (negCache, p, v);
                      v
                    end

              (* Fast empty-check on all positive literals before building WCOJ atoms *)
              val anyPosEmpty =
                List.exists (fn (idx, p, _) =>
                  let
                    val tr =
                      case posOverrideOpt of
                        SOME (j, dTr) => if j = idx then dTr else getRel p
                      | NONE => getRel p
                  in
                    RelWcojCore.trieSize tr = 0
                  end) posLits
            in
              if anyPosEmpty then []
              else
                let
                  val userVars =
                    List.foldl (fn ((_, _, args), acc) =>
                      List.foldl (fn (Var v, s) => StringSet.add (s, v)
                                   | (Const _, s) => s) acc args)
                      StringSet.empty posLits
                  val cPrefix = freshConstPrefix userVars
                  val constCounter = ref 0
                  val constVarsRev = ref ([] : string list)
                  val wcojAtomsRev = ref ([] : 'v atom list)
                  val varAppearIdx = StringTable.new 16
                  val varTotalDeg = StringTable.new 16
                  val varDeltaDeg = StringTable.new 16
                  val nextAppIdx = ref 0

                  fun bumpTbl (tbl, k, d) =
                    let val cur = case StringTable.find (tbl, k) of SOME n => n | NONE => 0
                    in StringTable.insert (tbl, k, cur + d) end

                  fun processPosLit (idx, p, args) =
                    let
                      val isDelta =
                        case posOverrideOpt of
                          SOME (j, _) => j = idx
                        | NONE => false
                      val tr =
                        case posOverrideOpt of
                          SOME (j, dTr) => if j = idx then dTr else getRel p
                        | NONE => getRel p
                    in
                      if List.null args then
                        (* 0-arity satisfied since trieSize > 0 *)
                        ()
                      else
                        let
                          val argVars =
                            List.map (fn Var v =>
                              (case StringTable.find (varAppearIdx, v) of
                                 SOME _ => ()
                               | NONE =>
                                   let val a = !nextAppIdx
                                   in
                                     nextAppIdx := a + 1;
                                     StringTable.insert (varAppearIdx, v, a)
                                   end;
                               bumpTbl (varTotalDeg, v, 1);
                               if isDelta then bumpTbl (varDeltaDeg, v, 1) else ();
                               v)
                                       | Const c =>
                              let
                                val cid = !constCounter
                                val cv = cPrefix ^ Int.toString cid
                                val () = constCounter := cid + 1
                                val singleton =
                                  RelWcojCore.fromTuples
                                    {arity = 1, ord = ord, tuples = [Vector.fromList [c]]}
                              in
                                constVarsRev := cv :: !constVarsRev;
                                wcojAtomsRev := RelWcojCore.atom (singleton, [cv]) :: !wcojAtomsRev;
                                cv
                              end) args
                        in
                          wcojAtomsRev := RelWcojCore.atom (tr, argVars) :: !wcojAtomsRev
                        end
                    end

                  val () = List.app processPosLit posLits
                  val constVars = List.rev (!constVarsRev)
                  val wcojAtoms = List.rev (!wcojAtomsRev)
                in
                  if List.null wcojAtoms then
                    (* Zero body variables: check ground Neg literals and emit single ground head *)
                    let
                      val negOk =
                        List.all (fn (np, nargs) =>
                          let
                            val nVec = getNegSortedVec np
                          in
                            if Vector.length nVec = 0 then true
                            else
                              let
                                val tup =
                                  Vector.fromList
                                    (List.map (fn Const c => c
                                                | Var v => raise DatalogError ("Unbound variable '" ^ v ^ "'")) nargs)
                              in
                                not (memberSortedVec cmp (nVec, tup))
                              end
                          end) negLits
                    in
                      if not negOk then []
                      else
                        let
                          val headTup =
                            Vector.fromList
                              (List.map (fn Const c => c
                                          | Var v => raise DatalogError ("Unbound head variable '" ^ v ^ "'"))
                                 (#headArgs r))
                        in
                          [headTup]
                        end
                    end
                  else
                    let
                      val userVarList = StringSet.toList userVars
                      fun degOf tbl v = case StringTable.find (tbl, v) of SOME n => n | NONE => 0
                      val sortedUserVars =
                        ListSort.sort (fn (v1, v2) =>
                          case Int.compare (degOf varDeltaDeg v2, degOf varDeltaDeg v1) of
                            EQUAL =>
                              (case Int.compare (degOf varTotalDeg v2, degOf varTotalDeg v1) of
                                 EQUAL =>
                                   Int.compare (degOf varAppearIdx v1, degOf varAppearIdx v2)
                               | c => c)
                          | c => c) userVarList

                      val varOrder = constVars @ sortedUserVars
                      val candTrie = RelWcojCore.wcoj {vars = varOrder, atoms = wcojAtoms}
                    in
                      if RelWcojCore.trieSize candTrie = 0 then []
                      else
                        let
                          val varRankTbl = StringTable.new (List.length varOrder * 2 + 4)
                          val () =
                            let
                              fun idxLoop (_, []) = ()
                                | idxLoop (i, v :: vs) =
                                    (StringTable.insert (varRankTbl, v, i); idxLoop (i + 1, vs))
                            in
                              idxLoop (0, varOrder)
                            end

                          fun compileTerms (ts : 'v term list) : ('v vector -> 'v) vector =
                            Vector.fromList
                              (List.map (fn Const c => (fn _ => c)
                                          | Var v =>
                                              let val rk = StringTable.lookup (varRankTbl, v)
                                              in fn row => Vector.sub (row, rk) end) ts)

                          val negChecks =
                            List.mapPartial (fn (np, nargs) =>
                              let val nVec = getNegSortedVec np
                              in
                                if Vector.length nVec = 0 then NONE
                                else SOME (nVec, compileTerms nargs)
                              end) negLits

                          val headGetters = compileTerms (#headArgs r)
                          val headArity = Vector.length headGetters
                          val candRows = RelWcojCore.toTuples candTrie

                          fun rowPassesNegs (row : 'v vector) : bool =
                            List.all (fn (nVec, getters) =>
                              let
                                val nAr = Vector.length getters
                                val probe = Vector.tabulate (nAr, fn i => (Vector.sub (getters, i)) row)
                              in
                                not (memberSortedVec cmp (nVec, probe))
                              end) negChecks

                          val projected =
                            List.foldl (fn (row, acc) =>
                              if rowPassesNegs row then
                                Vector.tabulate (headArity, fn i => (Vector.sub (headGetters, i)) row) :: acc
                              else acc) [] candRows
                        in
                          sortUniqueTuples cmp projected
                        end
                    end
                end
            end

          fun evalScc (sccIdx : int) : unit =
            let
              val sccPreds = Vector.sub (sccVec, sccIdx)
              val sccPredSet = StringSet.fromList sccPreds
              val sccRules = Array.sub (sccRulesArr, sccIdx)
              val negCache : 'v vector vector StringTable.table = StringTable.new 16

              fun recLitIndices (r : 'v rule) : (int * string) list =
                let
                  fun go (_, [], acc) = List.rev acc
                    | go (i, lit :: rest, acc) =
                        case lit of
                          Pos (p, _) =>
                            if StringSet.member (sccPredSet, p) then
                              go (i + 1, rest, (i, p) :: acc)
                            else go (i + 1, rest, acc)
                        | Neg _ => go (i + 1, rest, acc)
                in
                  go (0, #body r, [])
                end

              val (recRulesWithIdxs, nonRecRules) =
                List.foldr (fn (r, (recs, nonRecs)) =>
                  let val idxs = recLitIndices r
                  in
                    if List.null idxs then (recs, r :: nonRecs)
                    else ((r, idxs) :: recs, nonRecs)
                  end) ([], []) sccRules

              val deltaTbl : 'v vector list StringTable.table =
                StringTable.new (List.length sccPreds * 2 + 4)
              val () =
                List.app (fn p =>
                  StringTable.insert (deltaTbl, p, RelWcojCore.toTuples (getRel p))) sccPreds

              val () =
                if not (List.null nonRecRules) then
                  let
                    val () = iterations := !iterations + 1
                    val () =
                      if !iterations > maxIters then
                        raise DatalogError
                          ("evalSemiNaive: maxIters (" ^ Int.toString maxIters ^ ") exceeded")
                      else ()
                    val accTbl : 'v vector list StringTable.table =
                      StringTable.new (List.length sccPreds * 2 + 4)
                    val () = List.app (fn p => StringTable.insert (accTbl, p, [])) sccPreds
                    val () =
                      List.app (fn r =>
                        let
                          val () = ruleEvals := !ruleEvals + 1
                          val derived = evalRule (r, NONE, negCache)
                          val hp = #headPred r
                          val prev = StringTable.lookup (accTbl, hp)
                        in
                          StringTable.insert (accTbl, hp, mergeSorted cmp (prev, derived))
                        end) nonRecRules
                  in
                    List.app (fn p =>
                      let
                        val fullSorted = RelWcojCore.toTuples (getRel p)
                        val derived = StringTable.lookup (accTbl, p)
                        val newOnly = diffSorted cmp (derived, fullSorted)
                      in
                        if List.null newOnly then ()
                        else
                          (StringTable.insert (deltaTbl, p,
                             mergeSorted cmp (StringTable.lookup (deltaTbl, p), newOnly));
                           setRel (p,
                             RelWcojCore.fromTuples
                               {arity = arityOf p, ord = ord,
                                tuples = mergeSorted cmp (fullSorted, newOnly)}))
                      end) sccPreds
                  end
                else ()

              fun fixpointLoop () =
                if List.all (fn p => List.null (StringTable.lookup (deltaTbl, p))) sccPreds then
                  ()
                else
                  let
                    val () = iterations := !iterations + 1
                    val () =
                      if !iterations > maxIters then
                        raise DatalogError
                          ("evalSemiNaive: maxIters (" ^ Int.toString maxIters ^ ") exceeded")
                      else ()

                    val deltaTries : 'v trie StringTable.table =
                      StringTable.new (List.length sccPreds * 2 + 4)
                    val nextAccTbl : 'v vector list StringTable.table =
                      StringTable.new (List.length sccPreds * 2 + 4)
                    val () =
                      List.app (fn p =>
                        let val dList = StringTable.lookup (deltaTbl, p)
                        in
                          StringTable.insert (nextAccTbl, p, []);
                          if List.null dList then ()
                          else
                            StringTable.insert (deltaTries, p,
                              RelWcojCore.fromTuples {arity = arityOf p, ord = ord, tuples = dList})
                        end) sccPreds

                    val () =
                      List.app (fn (r, recIdxs) =>
                        List.app (fn (litIdx, bPred) =>
                          case StringTable.find (deltaTries, bPred) of
                            NONE => ()
                          | SOME dTr =>
                              let
                                val () = ruleEvals := !ruleEvals + 1
                                val derived = evalRule (r, SOME (litIdx, dTr), negCache)
                                val hp = #headPred r
                                val prev = StringTable.lookup (nextAccTbl, hp)
                              in
                                StringTable.insert (nextAccTbl, hp, mergeSorted cmp (prev, derived))
                              end) recIdxs) recRulesWithIdxs

                    val () =
                      List.app (fn p =>
                        let
                          val fullSorted = RelWcojCore.toTuples (getRel p)
                          val cand = StringTable.lookup (nextAccTbl, p)
                          val newOnly = diffSorted cmp (cand, fullSorted)
                        in
                          StringTable.insert (deltaTbl, p, newOnly);
                          if List.null newOnly then ()
                          else
                            setRel (p,
                              RelWcojCore.fromTuples
                                {arity = arityOf p, ord = ord,
                                 tuples = mergeSorted cmp (fullSorted, newOnly)})
                        end) sccPreds
                  in
                    fixpointLoop ()
                  end
            in
              if List.null recRulesWithIdxs then ()
              else fixpointLoop ()
            end

          fun runSccs k =
            if k >= numSccs then ()
            else (evalScc k; runSccs (k + 1))

          val () = runSccs 0
        in
          (List.map (fn p => (p, getRel p)) modelPreds,
           {strata = numStrata, iterations = !iterations, ruleEvals = !ruleEvals})
        end
    end

  (* ---- Transitive Closure directly over Rel.t ---- *)

  fun runDenseBfs (nVerts : int, adj : int vector vector, maxIters : int)
        : int vector * int vector =
    let
      val visited = Array.array (nVerts, ~1)
      val outSrc = DynArray.new (Int.max (16, nVerts * 2), 0)
      val outDst = DynArray.new (Int.max (16, nVerts * 2), 0)
      val qVerts = DynArray.new (64, 0)
      val qDists = DynArray.new (64, 0)

      fun bfsFrom (src : int) : unit =
        let
          val nbrs = Vector.sub (adj, src)
        in
          if Vector.length nbrs = 0 then ()
          else if maxIters < 1 then
            raise DatalogError ("transitiveClosure: maxIters (" ^ Int.toString maxIters ^ ") exceeded")
          else
            let
              val () = DynArray.clear qVerts
              val () = DynArray.clear qDists
              val () =
                Vector.app (fn dst =>
                  if Array.sub (visited, dst) = src then ()
                  else
                    (Array.update (visited, dst, src);
                     DynArray.push (outSrc, src);
                     DynArray.push (outDst, dst);
                     DynArray.push (qVerts, dst);
                     DynArray.push (qDists, 1))) nbrs

              fun drain head =
                if head >= DynArray.length qVerts then ()
                else
                  let
                    val w = DynArray.sub (qVerts, head)
                    val d = DynArray.sub (qDists, head)
                    val wNbrs = Vector.sub (adj, w)
                    val nLen = Vector.length wNbrs
                    fun visitNbr i =
                      if i >= nLen then ()
                      else
                        let val nxt = Vector.sub (wNbrs, i)
                        in
                          if Array.sub (visited, nxt) = src then ()
                          else if d + 1 > maxIters then
                            raise DatalogError
                              ("transitiveClosure: maxIters (" ^ Int.toString maxIters ^ ") exceeded")
                          else
                            (Array.update (visited, nxt, src);
                             DynArray.push (outSrc, src);
                             DynArray.push (outDst, nxt);
                             DynArray.push (qVerts, nxt);
                             DynArray.push (qDists, d + 1));
                          visitNbr (i + 1)
                        end
                  in
                    visitNbr 0;
                    drain (head + 1)
                  end
            in
              drain 0
            end
        end

      fun loopSrc s =
        if s >= nVerts then ()
        else (bfsFrom s; loopSrc (s + 1))
      val () = loopSrc 0
    in
      (DynArray.toVector outSrc, DynArray.toVector outDst)
    end

  fun transitiveClosure {edges : Rel.t, srcCol : 'v RelCol.col,
                         dstCol : 'v RelCol.col, maxIters : int} : Rel.t =
    let
      val () =
        if maxIters < 0 then
          raise DatalogError ("transitiveClosure: negative maxIters (" ^ Int.toString maxIters ^ ")")
        else ()
      val srcName = RelCol.name srcCol
      val dstName = RelCol.name dstCol
      val () =
        if srcName = dstName then
          raise Rel.SchemaError ("transitiveClosure: srcCol and dstCol must have distinct names ('" ^ srcName ^ "')")
        else ()

      val mat = Rel.materialize edges
      val srcData = Rel.colData (mat, srcName)
      val dstData = Rel.colData (mat, dstName)

      val () =
        if RelCol.prismId srcCol <> RelColInternal.dataPrismId srcData then
          raise RelCol.TypeMismatch ("transitiveClosure: TypeMismatch on '" ^ srcName ^ "'")
        else ()
      val () =
        if RelCol.prismId dstCol <> RelColInternal.dataPrismId dstData then
          raise RelCol.TypeMismatch ("transitiveClosure: TypeMismatch on '" ^ dstName ^ "'")
        else ()

      val rej = Rel.rejectNaN mat
      val () =
        if rej then
          (if RelColInternal.hasNan srcData then
             raise Rel.NaNKey ("transitiveClosure: NaN key in '" ^ srcName ^ "'")
           else ();
           if RelColInternal.hasNan dstData then
             raise Rel.NaNKey ("transitiveClosure: NaN key in '" ^ dstName ^ "'")
           else ())
        else ()

      val nr = Rel.nrows mat
      val tel = Rel.lastTelemetry mat
    in
      if nr = 0 orelse RelCol.nullCount srcData = nr orelse RelCol.nullCount dstData = nr then
        let
          val c1 = RelColInternal.makeEmptyLike (srcData, srcName)
          val c2 = RelColInternal.makeEmptyLike (dstData, dstName)
        in
          RelInternal.fromMaterialized {cols = [c1, c2], fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
        end
      else
        case (#repr (RelColInternal.inspect srcData), #repr (RelColInternal.inspect dstData)) of
          (RelColInternal.RInt sVec, RelColInternal.RInt dVec) =>
            let
              val noNulls = RelCol.nullCount srcData = 0 andalso RelCol.nullCount dstData = 0
              val idTbl : int IntTable.table = IntTable.new (Int.min (nr * 2, 65536) + 8)
              val idToVal = DynArray.new (Int.min (nr * 2, 1024), 0)
              fun intern v =
                case IntTable.find (idTbl, v) of
                  SOME id => id
                | NONE =>
                    let val id = DynArray.length idToVal
                    in
                      IntTable.insert (idTbl, v, id);
                      DynArray.push (idToVal, v);
                      id
                    end

              val edgeSrcs = DynArray.new (nr, 0)
              val edgeDsts = DynArray.new (nr, 0)
              fun collect i =
                if i >= nr then ()
                else
                  (if noNulls orelse
                      (not (RelCol.isNullAt (srcData, i)) andalso not (RelCol.isNullAt (dstData, i))) then
                     (DynArray.push (edgeSrcs, intern (Vector.sub (sVec, i)));
                      DynArray.push (edgeDsts, intern (Vector.sub (dVec, i))))
                   else ();
                   collect (i + 1))
              val () = collect 0
              val nEdges = DynArray.length edgeSrcs
            in
              if nEdges = 0 then
                let
                  val c1 = RelColInternal.makeEmptyLike (srcData, srcName)
                  val c2 = RelColInternal.makeEmptyLike (dstData, dstName)
                in
                  RelInternal.fromMaterialized {cols = [c1, c2], fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
              else
                let
                  val nVerts = DynArray.length idToVal
                  val adjLists = Array.array (nVerts, [] : int list)
                  fun fillAdj i =
                    if i >= nEdges then ()
                    else
                      let
                        val u = DynArray.sub (edgeSrcs, i)
                        val v = DynArray.sub (edgeDsts, i)
                      in
                        Array.update (adjLists, u, v :: Array.sub (adjLists, u));
                        fillAdj (i + 1)
                      end
                  val () = fillAdj 0
                  val adj = Vector.tabulate (nVerts, fn u => Vector.fromList (Array.sub (adjLists, u)))
                  val (resSrcIds, resDstIds) = runDenseBfs (nVerts, adj, maxIters)
                  val valVec = DynArray.toVector idToVal
                  val outSrcRaw = Vector.map (fn id => Vector.sub (valVec, id)) resSrcIds
                  val outDstRaw = Vector.map (fn id => Vector.sub (valVec, id)) resDstIds
                  val c1 = RelColInternal.fromIntVecOpt (srcName, outSrcRaw, NONE, 0)
                  val c2 = RelColInternal.fromIntVecOpt (dstName, outDstRaw, NONE, 0)
                in
                  RelInternal.fromMaterialized {cols = [c1, c2], fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
            end
        | (RelColInternal.RDate sVec, RelColInternal.RDate dVec) =>
            let
              val noNulls = RelCol.nullCount srcData = 0 andalso RelCol.nullCount dstData = 0
              val idTbl : int IntTable.table = IntTable.new (Int.min (nr * 2, 65536) + 8)
              val idToVal = DynArray.new (Int.min (nr * 2, 1024), 0)
              fun intern v =
                case IntTable.find (idTbl, v) of
                  SOME id => id
                | NONE =>
                    let val id = DynArray.length idToVal
                    in
                      IntTable.insert (idTbl, v, id);
                      DynArray.push (idToVal, v);
                      id
                    end

              val edgeSrcs = DynArray.new (nr, 0)
              val edgeDsts = DynArray.new (nr, 0)
              fun collect i =
                if i >= nr then ()
                else
                  (if noNulls orelse
                      (not (RelCol.isNullAt (srcData, i)) andalso not (RelCol.isNullAt (dstData, i))) then
                     (DynArray.push (edgeSrcs, intern (Vector.sub (sVec, i)));
                      DynArray.push (edgeDsts, intern (Vector.sub (dVec, i))))
                   else ();
                   collect (i + 1))
              val () = collect 0
              val nEdges = DynArray.length edgeSrcs
            in
              if nEdges = 0 then
                let
                  val c1 = RelColInternal.makeEmptyLike (srcData, srcName)
                  val c2 = RelColInternal.makeEmptyLike (dstData, dstName)
                in
                  RelInternal.fromMaterialized {cols = [c1, c2], fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
              else
                let
                  val nVerts = DynArray.length idToVal
                  val adjLists = Array.array (nVerts, [] : int list)
                  fun fillAdj i =
                    if i >= nEdges then ()
                    else
                      let
                        val u = DynArray.sub (edgeSrcs, i)
                        val v = DynArray.sub (edgeDsts, i)
                      in
                        Array.update (adjLists, u, v :: Array.sub (adjLists, u));
                        fillAdj (i + 1)
                      end
                  val () = fillAdj 0
                  val adj = Vector.tabulate (nVerts, fn u => Vector.fromList (Array.sub (adjLists, u)))
                  val (resSrcIds, resDstIds) = runDenseBfs (nVerts, adj, maxIters)
                  val valVec = DynArray.toVector idToVal
                  val outSrcRaw = Vector.map (fn id => Vector.sub (valVec, id)) resSrcIds
                  val outDstRaw = Vector.map (fn id => Vector.sub (valVec, id)) resDstIds
                  val c1 = RelColInternal.fromDateVecOpt (srcName, outSrcRaw, NONE, 0)
                  val c2 = RelColInternal.fromDateVecOpt (dstName, outDstRaw, NONE, 0)
                in
                  RelInternal.fromMaterialized {cols = [c1, c2], fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
            end
        | _ =>
            let
              val oh = RelCol.ordHash srcCol
              val cmp = #compare oh
              val hashFn = #hash oh
              val sGet = RelColInternal.fastGetOpt srcCol srcData
              val dGet = RelColInternal.fastGetOpt dstCol dstData

              (* Hash buckets storing dense vertex IDs, backed by OrdHash *)
              val valTbl : int list IntTable.table = IntTable.new (Int.min (nr * 2, 65536) + 8)
              val nextId = ref 0
              val valArrOpt : 'v DynArray.t option ref = ref NONE

              fun intern (v : 'v) : int =
                let
                  val h = Word.toIntX (hashFn v)
                  val bucket = case IntTable.find (valTbl, h) of SOME b => b | NONE => []
                in
                  case !valArrOpt of
                    NONE =>
                      let
                        val arr = DynArray.new (Int.min (nr * 2, 1024), v)
                        val () = valArrOpt := SOME arr
                        val id = !nextId
                      in
                        nextId := id + 1;
                        DynArray.push (arr, v);
                        IntTable.insert (valTbl, h, [id]);
                        id
                      end
                  | SOME arr =>
                      let
                        fun findMatch [] = NONE
                          | findMatch (id :: rest) =
                              if cmp (DynArray.sub (arr, id), v) = EQUAL then SOME id
                              else findMatch rest
                      in
                        case findMatch bucket of
                          SOME id => id
                        | NONE =>
                            let val id = !nextId
                            in
                              nextId := id + 1;
                              DynArray.push (arr, v);
                              IntTable.insert (valTbl, h, id :: bucket);
                              id
                            end
                      end
                end

              val edgeSrcs = DynArray.new (nr, 0)
              val edgeDsts = DynArray.new (nr, 0)
              fun collect i =
                if i >= nr then ()
                else
                  (case (sGet i, dGet i) of
                     (SOME u, SOME v) =>
                       (DynArray.push (edgeSrcs, intern u);
                        DynArray.push (edgeDsts, intern v))
                   | _ => ();
                   collect (i + 1))
              val () = collect 0
              val nEdges = DynArray.length edgeSrcs
            in
              if nEdges = 0 then
                let
                  val c1 = RelColInternal.makeEmptyLike (srcData, srcName)
                  val c2 = RelColInternal.makeEmptyLike (dstData, dstName)
                in
                  RelInternal.fromMaterialized {cols = [c1, c2], fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
              else
                let
                  val valArr =
                    case !valArrOpt of
                      SOME a => a
                    | NONE => raise Fail "RelWcoj.transitiveClosure: internal empty vertex array"
                  val nVerts = DynArray.length valArr
                  val adjLists = Array.array (nVerts, [] : int list)
                  fun fillAdj i =
                    if i >= nEdges then ()
                    else
                      let
                        val u = DynArray.sub (edgeSrcs, i)
                        val v = DynArray.sub (edgeDsts, i)
                      in
                        Array.update (adjLists, u, v :: Array.sub (adjLists, u));
                        fillAdj (i + 1)
                      end
                  val () = fillAdj 0
                  val adj = Vector.tabulate (nVerts, fn u => Vector.fromList (Array.sub (adjLists, u)))
                  val (resSrcIds, resDstIds) = runDenseBfs (nVerts, adj, maxIters)
                  val outLen = Vector.length resSrcIds
                  val c1 = RelCol.tabulate srcCol outLen (fn i => DynArray.sub (valArr, Vector.sub (resSrcIds, i)))
                  val c2 = RelCol.tabulate dstCol outLen (fn i => DynArray.sub (valArr, Vector.sub (resDstIds, i)))
                in
                  RelInternal.fromMaterialized {cols = [c1, c2], fds = FdSet.empty, rejectNaN = rej, telemetry = tel}
                end
            end
    end
end
