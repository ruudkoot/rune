(* Internal algebraic and physical query optimizer (`fuseFilters`,
   `pushPredicates`, hybrid SQL/UDF splitting, `pruneProjections`,
   `pushToBackends`, Agarwal single-pass `latticeRollup`, and Umbra-style
   GYO cyclic hypergraph -> `WcojNode` rewrite). *)
structure RelOptInternal =
struct
  open RelPlanInternal

  (* ---- Helpers ---- *)

  fun attrSetIsEmpty (s : FdSet.attr_set) : bool = List.null (FdSet.setToList s)
  fun attrSetSize (s : FdSet.attr_set) : int = List.length (FdSet.setToList s)

  fun schemaNames (p : plan) : string list =
    List.map #1 (inferSchema p)

  fun schemaSet (p : plan) : FdSet.attr_set =
    FdSet.setFromList (schemaNames p)

  fun splitPushablePred (pred : bool RelExpr.t) : bool RelExpr.t option * bool RelExpr.t option =
    let
      val parts = RelExprInternal.splitAnd pred
      val (pushParts, resParts) = List.partition RelExprInternal.isPushable parts
      val pushOpt =
        if List.null pushParts then NONE
        else SOME (RelExprInternal.joinAnd pushParts)
      val resOpt =
        if List.null resParts then NONE
        else SOME (RelExprInternal.joinAnd resParts)
    in
      (pushOpt, resOpt)
    end

  (* ---- Pass 1: Fuse Adjacent Filters & Projections ---- *)

  fun canFuseProject (outerNames : string list, innerNames : string list,
                      outerDrop : bool, innerDrop : bool) : bool =
    if outerDrop orelse not innerDrop then true
    else FdSet.setEqual (FdSet.setFromList outerNames, FdSet.setFromList innerNames)

  fun fuseFiltersPass (p : plan) : plan =
    case p of
      Scan _ => p
    | ExternalScan _ => p
    | Select (pred, inp) =>
        (case fuseFiltersPass inp of
           Select (pred0, grand) => Select (RelExprInternal.andb (pred0, pred), grand)
         | inp' => Select (pred, inp'))
    | Project {cols, dropKeys, input} =>
        (case fuseFiltersPass input of
           Project {cols = cols2, dropKeys = d2, input = grand} =>
             let
               val ok =
                 List.all (fn c1 =>
                   List.exists (fn c2 =>
                     RelCol.anyName c1 = RelCol.anyName c2
                     andalso RelCol.anyPrismId c1 = RelCol.anyPrismId c2) cols2) cols
                 andalso canFuseProject (List.map RelCol.anyName cols, List.map RelCol.anyName cols2, dropKeys, d2)
             in
               if ok then Project {cols = cols, dropKeys = dropKeys orelse d2, input = grand}
               else Project {cols = cols, dropKeys = dropKeys, input = Project {cols = cols2, dropKeys = d2, input = grand}}
             end
         | ProjectNames {names = names2, dropKeys = d2, input = grand} =>
             let
               val ok =
                 List.all (fn c1 => List.exists (fn n => n = RelCol.anyName c1) names2) cols
                 andalso canFuseProject (List.map RelCol.anyName cols, names2, dropKeys, d2)
             in
               if ok then Project {cols = cols, dropKeys = dropKeys orelse d2, input = grand}
               else Project {cols = cols, dropKeys = dropKeys, input = ProjectNames {names = names2, dropKeys = d2, input = grand}}
             end
         | inp' => Project {cols = cols, dropKeys = dropKeys, input = inp'})
    | ProjectNames {names, dropKeys, input} =>
        (case fuseFiltersPass input of
           ProjectNames {names = names2, dropKeys = d2, input = grand} =>
             let
               val ok =
                 List.all (fn n1 => List.exists (fn n2 => n1 = n2) names2) names
                 andalso canFuseProject (names, names2, dropKeys, d2)
             in
               if ok then ProjectNames {names = names, dropKeys = dropKeys orelse d2, input = grand}
               else ProjectNames {names = names, dropKeys = dropKeys, input = ProjectNames {names = names2, dropKeys = d2, input = grand}}
             end
         | Project {cols = cols2, dropKeys = d2, input = grand} =>
             let
               fun findCol nm = List.find (fn c => RelCol.anyName c = nm) cols2
               val resolved = List.map findCol names
               val ok =
                 List.all Option.isSome resolved
                 andalso canFuseProject (names, List.map RelCol.anyName cols2, dropKeys, d2)
             in
               if ok then
                 Project {cols = List.map Option.valOf resolved, dropKeys = dropKeys orelse d2, input = grand}
               else
                 ProjectNames {names = names, dropKeys = dropKeys, input = Project {cols = cols2, dropKeys = d2, input = grand}}
             end
         | inp' => ProjectNames {names = names, dropKeys = dropKeys, input = inp'})
    | DropCols {names, dropKeys, input} =>
        DropCols {names = names, dropKeys = dropKeys, input = fuseFiltersPass input}
    | Rename (m, inp) => Rename (m, fuseFiltersPass inp)
    | Extend {item, input} => Extend {item = item, input = fuseFiltersPass input}
    | WithCols {items, input} =>
        (case fuseFiltersPass input of
           WithCols {items = items1, input = grand} =>
             let
               val written1 = FdSet.setFromList (List.map (fn ProjItem r => RelCol.anyName (#outCol r)) items1)
               val deps2 = List.foldl (fn (ProjItem r, acc) => FdSet.setUnion (#deps r, acc)) FdSet.setEmpty items
             in
               if attrSetIsEmpty (FdSet.setInter (written1, deps2)) then
                 let
                   val overTbl = StringTable.new (List.length items * 2 + 4)
                   val () = List.app (fn it as ProjItem r => StringTable.insert (overTbl, RelCol.anyName (#outCol r), it)) items
                   val replaced1 =
                     List.map (fn it as ProjItem r =>
                       case StringTable.find (overTbl, RelCol.anyName (#outCol r)) of
                         SOME it' => it'
                       | NONE => it) items1
                   val written1Tbl = StringTable.new (List.length items1 * 2 + 4)
                   val () = List.app (fn ProjItem r => StringTable.insert (written1Tbl, RelCol.anyName (#outCol r), ())) items1
                   val extra2 =
                     List.filter (fn ProjItem r => not (StringTable.member (written1Tbl, RelCol.anyName (#outCol r)))) items
                 in
                   WithCols {items = replaced1 @ extra2, input = grand}
                 end
               else
                 WithCols {items = items, input = WithCols {items = items1, input = grand}}
             end
         | inp' => WithCols {items = items, input = inp'})
    | Join {kind, on, left, right} =>
        Join {kind = kind, on = on, left = fuseFiltersPass left, right = fuseFiltersPass right}
    | ThetaJoin {pred, left, right} =>
        ThetaJoin {pred = pred, left = fuseFiltersPass left, right = fuseFiltersPass right}
    | Product {left, right} =>
        Product {left = fuseFiltersPass left, right = fuseFiltersPass right}
    | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
        CrossJoinWithSuffix {leftSuffix = leftSuffix, rightSuffix = rightSuffix,
                             left = fuseFiltersPass left, right = fuseFiltersPass right}
    | Divide {left, right} =>
        Divide {left = fuseFiltersPass left, right = fuseFiltersPass right}
    | SetOp {setOp = opS, left, right} =>
        SetOp {setOp = opS, left = fuseFiltersPass left, right = fuseFiltersPass right}
    | Distinct inp => Distinct (fuseFiltersPass inp)
    | DistinctOn (cs, inp) => DistinctOn (cs, fuseFiltersPass inp)
    | Limit (n, inp) => Limit (n, fuseFiltersPass inp)
    | Sort (specs, inp) => Sort (specs, fuseFiltersPass inp)
    | GroupBy {by, aggs, input} => GroupBy {by = by, aggs = aggs, input = fuseFiltersPass input}
    | AggAll {aggs, input} => AggAll {aggs = aggs, input = fuseFiltersPass input}
    | GroupingSets {sets, aggs, isCube, lattice, input} =>
        GroupingSets {sets = sets, aggs = aggs, isCube = isCube, lattice = lattice, input = fuseFiltersPass input}
    | WcojNode {vars, atoms, outCols, residual} =>
        WcojNode {vars = vars,
                  atoms = List.map (fn a => {plan = fuseFiltersPass (#plan a), colVars = #colVars a}) atoms,
                  outCols = outCols,
                  residual = residual}

  (* ---- Pass 2: Predicate Pushdown & Hybrid SQL/UDF Splitting ---- *)

  fun bijectiveRenameInv (mapping : (string * string) list, inNames : string list)
        : (string * string) list option =
    let
      val inSet = FdSet.setFromList inNames
      val srcs = List.map #1 mapping
      val uniqSrcs = FdSet.setFromList srcs
      val allSrcsIn = List.all (fn s => FdSet.setMember (inSet, s)) srcs
    in
      if not allSrcsIn orelse attrSetSize uniqSrcs <> List.length srcs then NONE
      else
        let
          val fwd = StringTable.new (List.length mapping * 2 + 4)
          val () = List.app (fn (a, b) => StringTable.insert (fwd, a, b)) mapping
          val outNames =
            List.map (fn nm => case StringTable.find (fwd, nm) of SOME b => b | NONE => nm) inNames
          val outSet = FdSet.setFromList outNames
        in
          if attrSetSize outSet = List.length inNames then
            SOME (List.map (fn (a, b) => (b, a)) mapping)
          else
            NONE
        end
    end

  fun wrapSelectOpt (preds : bool RelExpr.t list, p : plan) : plan =
    case preds of
      [] => p
    | _ => Select (RelExprInternal.joinAnd preds, p)

  fun pushPredList (preds : bool RelExpr.t list, child : plan) : plan =
    if List.null preds then child
    else
      case child of
        Select (p0, grand) =>
          pushPredList (RelExprInternal.splitAnd p0 @ preds, grand)
      | Project {cols, dropKeys, input} =>
          let
            val colSet = FdSet.setFromList (List.map RelCol.anyName cols)
            val (pushable, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, colSet)) preds
          in
            wrapSelectOpt (stay, Project {cols = cols, dropKeys = dropKeys, input = pushPredList (pushable, input)})
          end
      | ProjectNames {names, dropKeys, input} =>
          let
            val colSet = FdSet.setFromList names
            val (pushable, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, colSet)) preds
          in
            wrapSelectOpt (stay, ProjectNames {names = names, dropKeys = dropKeys, input = pushPredList (pushable, input)})
          end
      | DropCols {names, dropKeys, input} =>
          let
            val dropSet = FdSet.setFromList names
            val inSet = schemaSet input
            val keepSet = FdSet.setDiff (inSet, dropSet)
            val (pushable, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, keepSet)) preds
          in
            wrapSelectOpt (stay, DropCols {names = names, dropKeys = dropKeys, input = pushPredList (pushable, input)})
          end
      | Rename (mapping, input) =>
          let
            val inNames = schemaNames input
            val inSet = FdSet.setFromList inNames
            val mappedOut = schemaSet child
          in
            case bijectiveRenameInv (mapping, inNames) of
              SOME inv =>
                let
                  val (pushable, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, mappedOut)) preds
                  val renamedPush = List.map (RelExprInternal.renameExpr inv) pushable
                  val allValidIn = List.all (fn pr => FdSet.setSubset (RelExprInternal.deps pr, inSet)) renamedPush
                in
                  if allValidIn then
                    wrapSelectOpt (stay, Rename (mapping, pushPredList (renamedPush, input)))
                  else
                    wrapSelectOpt (preds, child)
                end
            | NONE =>
                wrapSelectOpt (preds, child)
          end
      | Extend {item as ProjItem r, input} =>
          let
            val outNm = RelCol.anyName (#outCol r)
            val inSet = schemaSet input
          in
            if FdSet.setMember (inSet, outNm) then
              wrapSelectOpt (preds, child)
            else
              let
                val (pushable, stay) =
                  List.partition (fn pr =>
                    let val ds = RelExprInternal.deps pr
                    in not (FdSet.setMember (ds, outNm)) andalso FdSet.setSubset (ds, inSet) end) preds
              in
                wrapSelectOpt (stay, Extend {item = item, input = pushPredList (pushable, input)})
              end
          end
      | WithCols {items, input} =>
          let
            val written = FdSet.setFromList (List.map (fn ProjItem r => RelCol.anyName (#outCol r)) items)
            val inSet = schemaSet input
            val (pushable, stay) =
              List.partition (fn pr =>
                let val ds = RelExprInternal.deps pr
                in attrSetIsEmpty (FdSet.setInter (ds, written)) andalso FdSet.setSubset (ds, inSet) end) preds
          in
            wrapSelectOpt (stay, WithCols {items = items, input = pushPredList (pushable, input)})
          end
      | Join {kind, on, left, right} =>
          let
            val lSet = schemaSet left
            val rSet = schemaSet right
            val droppedRight =
              FdSet.setFromList (List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on)
            val rOutOnly = FdSet.setDiff (rSet, droppedRight)
            val rDisjointL = FdSet.setDiff (rOutOnly, lSet)
          in
            case kind of
              JoinInner =>
                let
                  fun classify ([], lAcc, rAcc, sAcc) = (List.rev lAcc, List.rev rAcc, List.rev sAcc)
                    | classify (pr :: rest, lAcc, rAcc, sAcc) =
                        let val ds = RelExprInternal.deps pr
                        in
                          if FdSet.setSubset (ds, lSet) then classify (rest, pr :: lAcc, rAcc, sAcc)
                          else if FdSet.setSubset (ds, rDisjointL) then classify (rest, lAcc, pr :: rAcc, sAcc)
                          else classify (rest, lAcc, rAcc, pr :: sAcc)
                        end
                  val (lPreds, rPreds, stay) = classify (preds, [], [], [])
                in
                  wrapSelectOpt (stay,
                    Join {kind = kind, on = on,
                          left = pushPredList (lPreds, left),
                          right = pushPredList (rPreds, right)})
                end
            | JoinLeft =>
                let
                  val (lPreds, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, lSet)) preds
                in
                  wrapSelectOpt (stay, Join {kind = kind, on = on, left = pushPredList (lPreds, left), right = right})
                end
            | JoinSemi =>
                let
                  val (lPreds, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, lSet)) preds
                in
                  wrapSelectOpt (stay, Join {kind = kind, on = on, left = pushPredList (lPreds, left), right = right})
                end
            | JoinAnti =>
                let
                  val (lPreds, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, lSet)) preds
                in
                  wrapSelectOpt (stay, Join {kind = kind, on = on, left = pushPredList (lPreds, left), right = right})
                end
            | JoinRight =>
                let
                  val (rPreds, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, rDisjointL)) preds
                in
                  wrapSelectOpt (stay, Join {kind = kind, on = on, left = left, right = pushPredList (rPreds, right)})
                end
            | JoinFull =>
                wrapSelectOpt (preds, child)
          end
      | Product {left, right} =>
          let
            val lSet = schemaSet left
            val rSet = schemaSet right
          in
            if not (attrSetIsEmpty (FdSet.setInter (lSet, rSet))) then
              wrapSelectOpt (preds, child)
            else
              let
                fun classify ([], lAcc, rAcc, sAcc) = (List.rev lAcc, List.rev rAcc, List.rev sAcc)
                  | classify (pr :: rest, lAcc, rAcc, sAcc) =
                      let val ds = RelExprInternal.deps pr
                      in
                        if FdSet.setSubset (ds, lSet) then classify (rest, pr :: lAcc, rAcc, sAcc)
                        else if FdSet.setSubset (ds, rSet) then classify (rest, lAcc, pr :: rAcc, sAcc)
                        else classify (rest, lAcc, rAcc, pr :: sAcc)
                      end
                val (lPreds, rPreds, stay) = classify (preds, [], [], [])
              in
                wrapSelectOpt (stay, Product {left = pushPredList (lPreds, left), right = pushPredList (rPreds, right)})
              end
          end
      | ThetaJoin {pred = jPred, left, right} =>
          let
            val lSet = schemaSet left
            val rSet = schemaSet right
          in
            if not (attrSetIsEmpty (FdSet.setInter (lSet, rSet))) then
              wrapSelectOpt (preds, child)
            else
              let
                fun classify ([], lAcc, rAcc, sAcc) = (List.rev lAcc, List.rev rAcc, List.rev sAcc)
                  | classify (pr :: rest, lAcc, rAcc, sAcc) =
                      let val ds = RelExprInternal.deps pr
                      in
                        if FdSet.setSubset (ds, lSet) then classify (rest, pr :: lAcc, rAcc, sAcc)
                        else if FdSet.setSubset (ds, rSet) then classify (rest, lAcc, pr :: rAcc, sAcc)
                        else classify (rest, lAcc, rAcc, pr :: sAcc)
                      end
                val (lPreds, rPreds, stay) = classify (preds, [], [], [])
              in
                wrapSelectOpt (stay,
                  ThetaJoin {pred = jPred,
                             left = pushPredList (lPreds, left),
                             right = pushPredList (rPreds, right)})
              end
          end
      | Distinct inp =>
          Distinct (pushPredList (preds, inp))
      | GroupBy {by, aggs, input} =>
          if List.null by then
            wrapSelectOpt (preds, child)
          else
            let
              val bySet = FdSet.setFromList (List.map RelCol.anyName by)
              val (pushable, stay) = List.partition (fn pr => FdSet.setSubset (RelExprInternal.deps pr, bySet)) preds
            in
              wrapSelectOpt (stay, GroupBy {by = by, aggs = aggs, input = pushPredList (pushable, input)})
            end
      | _ => wrapSelectOpt (preds, child)

  fun pushPredicatesPass (p : plan) : plan =
    case p of
      Scan _ => p
    | ExternalScan _ => p
    | Select (pred, inp) =>
        let val inp' = pushPredicatesPass inp
        in pushPredList (RelExprInternal.splitAnd pred, inp') end
    | Project {cols, dropKeys, input} =>
        Project {cols = cols, dropKeys = dropKeys, input = pushPredicatesPass input}
    | ProjectNames {names, dropKeys, input} =>
        ProjectNames {names = names, dropKeys = dropKeys, input = pushPredicatesPass input}
    | DropCols {names, dropKeys, input} =>
        DropCols {names = names, dropKeys = dropKeys, input = pushPredicatesPass input}
    | Rename (m, inp) => Rename (m, pushPredicatesPass inp)
    | Extend {item, input} => Extend {item = item, input = pushPredicatesPass input}
    | WithCols {items, input} => WithCols {items = items, input = pushPredicatesPass input}
    | Join {kind, on, left, right} =>
        Join {kind = kind, on = on, left = pushPredicatesPass left, right = pushPredicatesPass right}
    | ThetaJoin {pred, left, right} =>
        let
          val l' = pushPredicatesPass left
          val r' = pushPredicatesPass right
          val lSet = schemaSet l'
          val rSet = schemaSet r'
        in
          if not (attrSetIsEmpty (FdSet.setInter (lSet, rSet))) then
            ThetaJoin {pred = pred, left = l', right = r'}
          else
            let
              val parts = RelExprInternal.splitAnd pred
              fun classify ([], lAcc, rAcc, cAcc) = (List.rev lAcc, List.rev rAcc, List.rev cAcc)
                | classify (pr :: rest, lAcc, rAcc, cAcc) =
                    let val ds = RelExprInternal.deps pr
                    in
                      if FdSet.setSubset (ds, lSet) then classify (rest, pr :: lAcc, rAcc, cAcc)
                      else if FdSet.setSubset (ds, rSet) then classify (rest, lAcc, pr :: rAcc, cAcc)
                      else classify (rest, lAcc, rAcc, pr :: cAcc)
                    end
              val (lPreds, rPreds, cross) = classify (parts, [], [], [])
              val l'' = pushPredList (lPreds, l')
              val r'' = pushPredList (rPreds, r')
            in
              if List.null cross then Product {left = l'', right = r''}
              else ThetaJoin {pred = RelExprInternal.joinAnd cross, left = l'', right = r''}
            end
        end
    | Product {left, right} =>
        Product {left = pushPredicatesPass left, right = pushPredicatesPass right}
    | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
        CrossJoinWithSuffix {leftSuffix = leftSuffix, rightSuffix = rightSuffix,
                             left = pushPredicatesPass left, right = pushPredicatesPass right}
    | Divide {left, right} =>
        Divide {left = pushPredicatesPass left, right = pushPredicatesPass right}
    | SetOp {setOp = opS, left, right} =>
        SetOp {setOp = opS, left = pushPredicatesPass left, right = pushPredicatesPass right}
    | Distinct inp => Distinct (pushPredicatesPass inp)
    | DistinctOn (cs, inp) => DistinctOn (cs, pushPredicatesPass inp)
    | Limit (n, inp) => Limit (n, pushPredicatesPass inp)
    | Sort (specs, inp) => Sort (specs, pushPredicatesPass inp)
    | GroupBy {by, aggs, input} => GroupBy {by = by, aggs = aggs, input = pushPredicatesPass input}
    | AggAll {aggs, input} => AggAll {aggs = aggs, input = pushPredicatesPass input}
    | GroupingSets {sets, aggs, isCube, lattice, input} =>
        GroupingSets {sets = sets, aggs = aggs, isCube = isCube, lattice = lattice, input = pushPredicatesPass input}
    | WcojNode {vars, atoms, outCols, residual} =>
        WcojNode {vars = vars,
                  atoms = List.map (fn a => {plan = pushPredicatesPass (#plan a), colVars = #colVars a}) atoms,
                  outCols = outCols,
                  residual = residual}

  (* ---- Pass 3: Top-Down Projection Pruning ---- *)

  fun prunePass (neededOpt : FdSet.attr_set option, p : plan) : plan =
    case p of
      Scan {cols, fds, rejectNaN} =>
        (case neededOpt of
           NONE => p
         | SOME req =>
             if not (FdSet.isEmpty fds) then p
             else
               let
                 val kept = List.filter (fn c => FdSet.setMember (req, RelCol.dataName c)) cols
               in
                 if List.null kept then
                   case cols of
                     [] => p
                   | c0 :: _ => Scan {cols = [c0], fds = fds, rejectNaN = rejectNaN}
                 else if List.length kept < List.length cols then
                   Scan {cols = kept, fds = fds, rejectNaN = rejectNaN}
                 else
                   p
               end)
    | ExternalScan (BackendSource s) =>
        (case neededOpt of
           NONE => p
         | SOME req =>
             if not (#pushProject (#caps s)) then p
             else
               let
                 val allNames = List.map #1 (#schema s)
                 val kept = List.filter (fn nm => FdSet.setMember (req, nm)) allNames
                 val kept' =
                   if List.null kept then
                     case allNames of [] => [] | x :: _ => [x]
                   else kept
               in
                 if List.length kept' < List.length allNames andalso not (List.null kept') then
                   ProjectNames {names = kept', dropKeys = false, input = p}
                 else
                   p
               end)
    | Select (pred, inp) =>
        let
          val need' =
            Option.map (fn req => FdSet.setUnion (req, RelExprInternal.deps pred)) neededOpt
        in
          Select (pred, prunePass (need', inp))
        end
    | Project {cols, dropKeys, input} =>
        let
          val need' = SOME (FdSet.setFromList (List.map RelCol.anyName cols))
        in
          Project {cols = cols, dropKeys = dropKeys, input = prunePass (need', input)}
        end
    | ProjectNames {names, dropKeys, input} =>
        let
          val need' = SOME (FdSet.setFromList names)
        in
          ProjectNames {names = names, dropKeys = dropKeys, input = prunePass (need', input)}
        end
    | DropCols {names, dropKeys, input} =>
        let
          val inNames = schemaNames input
          val inSet = FdSet.setFromList inNames
          val allPresent = List.all (fn nm => FdSet.setMember (inSet, nm)) names
        in
          if not allPresent then
            DropCols {names = names, dropKeys = dropKeys, input = prunePass (NONE, input)}
          else
            let
              val dropSet = FdSet.setFromList names
              val keptOrdered = List.filter (fn n => not (FdSet.setMember (dropSet, n))) inNames
            in
              if List.null keptOrdered then
                DropCols {names = names, dropKeys = dropKeys, input = prunePass (NONE, input)}
              else
                let val need' = SOME (FdSet.setFromList keptOrdered)
                in
                  ProjectNames {names = keptOrdered, dropKeys = dropKeys, input = prunePass (need', input)}
                end
            end
        end
    | Rename (mapping, inp) =>
        (case neededOpt of
           NONE => Rename (mapping, prunePass (NONE, inp))
         | SOME req =>
             (case bijectiveRenameInv (mapping, schemaNames inp) of
                NONE => Rename (mapping, prunePass (NONE, inp))
              | SOME inv =>
                  let
                    val tbl = StringTable.new (List.length inv * 2 + 4)
                    val () = List.app (fn (newN, oldN) => StringTable.insert (tbl, newN, oldN)) inv
                    fun mapBack nm = case StringTable.find (tbl, nm) of SOME x => x | NONE => nm
                    val need' = SOME (FdSet.setFromList (List.map mapBack (FdSet.setToList req)))
                    val inp' = prunePass (need', inp)
                    val in'Set = schemaSet inp'
                    val mapping' = List.filter (fn (oldN, _) => FdSet.setMember (in'Set, oldN)) mapping
                  in
                    if List.null mapping' then inp'
                    else Rename (mapping', inp')
                  end))
    | Extend {item as ProjItem r, input} =>
        let
          val outNm = RelCol.anyName (#outCol r)
          val inSch = schemaSet input
        in
          if FdSet.setMember (inSch, outNm) then
            (* Leave C5 duplicate-extend error intact *)
            Extend {item = item, input = prunePass (NONE, input)}
          else
            case neededOpt of
              NONE => Extend {item = item, input = prunePass (NONE, input)}
            | SOME req =>
                if not (FdSet.setMember (req, outNm)) then
                  prunePass (SOME req, input)
                else
                  let
                    val need' = FdSet.setUnion (FdSet.setDiff (req, FdSet.setFromList [outNm]), #deps r)
                  in
                    Extend {item = item, input = prunePass (SOME need', input)}
                  end
        end
    | WithCols {items, input} =>
        let
          val targetNames = List.map (fn ProjItem r => RelCol.anyName (#outCol r)) items
          val hasDupTargets = attrSetSize (FdSet.setFromList targetNames) <> List.length targetNames
          fun needFor (req, its) =
            let
              val written = FdSet.setFromList (List.map (fn ProjItem r => RelCol.anyName (#outCol r)) its)
              val itemDeps = List.foldl (fn (ProjItem r, acc) => FdSet.setUnion (#deps r, acc)) FdSet.setEmpty its
            in
              FdSet.setUnion (FdSet.setDiff (req, written), itemDeps)
            end
        in
          if hasDupTargets then
            WithCols {items = items, input = prunePass (NONE, input)}
          else
            case neededOpt of
              NONE => WithCols {items = items, input = prunePass (NONE, input)}
            | SOME req =>
                let
                  val inSch = schemaSet input
                  val keylessScan =
                    case input of
                      Scan {fds, ...} => FdSet.isEmpty fds
                    | _ => false
                  val (keptItems, droppedItems) =
                    List.partition (fn ProjItem r =>
                      let val nm = RelCol.anyName (#outCol r)
                      in
                        FdSet.setMember (req, nm)
                        orelse (FdSet.setMember (inSch, nm) andalso not keylessScan)
                      end) items
                  val need0 = needFor (req, keptItems)
                  val droppedInInput =
                    List.exists (fn ProjItem r =>
                      let val nm = RelCol.anyName (#outCol r)
                      in
                        FdSet.setMember (inSch, nm)
                        andalso (FdSet.setMember (need0, nm)
                                 orelse attrSetIsEmpty (FdSet.setInter (need0, inSch)))
                      end) droppedItems
                in
                  if droppedInInput then
                    WithCols {items = items, input = prunePass (SOME (needFor (req, items)), input)}
                  else if List.null keptItems then
                    prunePass (SOME need0, input)
                  else
                    WithCols {items = keptItems, input = prunePass (SOME need0, input)}
                end
        end
    | Join {kind, on, left, right} =>
        (case neededOpt of
           NONE =>
             Join {kind = kind, on = on, left = prunePass (NONE, left), right = prunePass (NONE, right)}
         | SOME req =>
             let
               val lSch = schemaSet left
               val rSch = schemaSet right
               val droppedRight =
                 FdSet.setFromList (List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on)
               val hasIllegalOverlap =
                 kind <> JoinSemi andalso kind <> JoinAnti
                 andalso not (attrSetIsEmpty (FdSet.setInter (lSch, FdSet.setDiff (rSch, droppedRight))))
             in
               if hasIllegalOverlap then
                 Join {kind = kind, on = on, left = prunePass (NONE, left), right = prunePass (NONE, right)}
               else
                 let
                   val lKeys = FdSet.setFromList (List.map #1 on)
                   val rKeys = FdSet.setFromList (List.map #2 on)
                   val lNeed = FdSet.setUnion (FdSet.setInter (req, lSch), lKeys)
                   val rNeed = FdSet.setUnion (FdSet.setInter (req, rSch), rKeys)
                 in
                   Join {kind = kind, on = on,
                         left = prunePass (SOME lNeed, left),
                         right = prunePass (SOME rNeed, right)}
                 end
             end)
    | ThetaJoin {pred, left, right} =>
        (case neededOpt of
           NONE => ThetaJoin {pred = pred, left = prunePass (NONE, left), right = prunePass (NONE, right)}
         | SOME req =>
             let
               val lSch = schemaSet left
               val rSch = schemaSet right
             in
               if not (attrSetIsEmpty (FdSet.setInter (lSch, rSch))) then
                 ThetaJoin {pred = pred, left = prunePass (NONE, left), right = prunePass (NONE, right)}
               else
                 let
                   val needAll = FdSet.setUnion (req, RelExprInternal.deps pred)
                   val lNeed = FdSet.setInter (needAll, lSch)
                   val rNeed = FdSet.setInter (needAll, rSch)
                 in
                   ThetaJoin {pred = pred, left = prunePass (SOME lNeed, left), right = prunePass (SOME rNeed, right)}
                 end
             end)
    | Product {left, right} =>
        (case neededOpt of
           NONE => Product {left = prunePass (NONE, left), right = prunePass (NONE, right)}
         | SOME req =>
             let
               val lSch = schemaSet left
               val rSch = schemaSet right
             in
               if not (attrSetIsEmpty (FdSet.setInter (lSch, rSch))) then
                 Product {left = prunePass (NONE, left), right = prunePass (NONE, right)}
               else
                 Product {left = prunePass (SOME (FdSet.setInter (req, lSch)), left),
                          right = prunePass (SOME (FdSet.setInter (req, rSch)), right)}
             end)
    | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
        CrossJoinWithSuffix {leftSuffix = leftSuffix, rightSuffix = rightSuffix,
                             left = prunePass (NONE, left), right = prunePass (NONE, right)}
    | Divide {left, right} =>
        Divide {left = prunePass (NONE, left), right = prunePass (NONE, right)}
    | SetOp {setOp = opS, left, right} =>
        SetOp {setOp = opS, left = prunePass (NONE, left), right = prunePass (NONE, right)}
    | Distinct inp =>
        Distinct (prunePass (NONE, inp))
    | DistinctOn (cs, inp) =>
        let
          val need' =
            Option.map (fn req =>
              FdSet.setUnion (req, FdSet.setFromList (List.map RelCol.anyName cs))) neededOpt
        in
          DistinctOn (cs, prunePass (need', inp))
        end
    | Limit (n, inp) => Limit (n, prunePass (neededOpt, inp))
    | Sort (specs, inp) =>
        let
          val sortCols = FdSet.setFromList (List.map (fn s => RelCol.anyName (#col (RelExprInternal.sortInfo s))) specs)
          val need' = Option.map (fn req => FdSet.setUnion (req, sortCols)) neededOpt
        in
          Sort (specs, prunePass (need', inp))
        end
    | GroupBy {by, aggs, input} =>
        let
          val keptAggs =
            case neededOpt of
              NONE => aggs
            | SOME req =>
                let val f = List.filter (fn a => FdSet.setMember (req, RelCol.anyName (RelExprInternal.Agg.outCol a))) aggs
                in if List.null f then aggs else f end
          val bySet = FdSet.setFromList (List.map RelCol.anyName by)
          val aggDepSet =
            List.foldl (fn (a, acc) => FdSet.setUnion (RelExprInternal.aggDeps a, acc)) FdSet.setEmpty keptAggs
          val need' = FdSet.setUnion (bySet, aggDepSet)
        in
          GroupBy {by = by, aggs = keptAggs, input = prunePass (SOME need', input)}
        end
    | AggAll {aggs, input} =>
        let
          val aggDepSet =
            List.foldl (fn (a, acc) => FdSet.setUnion (RelExprInternal.aggDeps a, acc)) FdSet.setEmpty aggs
        in
          AggAll {aggs = aggs, input = prunePass (SOME aggDepSet, input)}
        end
    | GroupingSets {sets, aggs, isCube, lattice, input} =>
        let
          val setCols =
            List.foldl (fn (s, acc) =>
              FdSet.setUnion (FdSet.setFromList (List.map RelCol.anyName s), acc)) FdSet.setEmpty sets
          val aggDepSet =
            List.foldl (fn (a, acc) => FdSet.setUnion (RelExprInternal.aggDeps a, acc)) FdSet.setEmpty aggs
          val need' = FdSet.setUnion (setCols, aggDepSet)
        in
          GroupingSets {sets = sets, aggs = aggs, isCube = isCube, lattice = lattice,
                        input = prunePass (SOME need', input)}
        end
    | WcojNode {vars, atoms, outCols, residual} =>
        let
          val nAtoms = List.length atoms
          val atomNeeds = Array.array (nAtoms, FdSet.setEmpty)
          val () =
            let
              fun loop (_, []) = ()
                | loop (i, a :: rest) =
                    (Array.update (atomNeeds, i, FdSet.setFromList (List.map #1 (#colVars a)));
                     loop (i + 1, rest))
            in
              loop (0, atoms)
            end
          val () =
            List.app (fn {atomIdx, srcCol, ...} =>
              Array.update (atomNeeds, atomIdx,
                FdSet.setUnion (Array.sub (atomNeeds, atomIdx), FdSet.setFromList [srcCol]))) outCols
          val atoms' =
            let
              fun mapLoop (_, []) = []
                | mapLoop (i, a :: rest) =
                    {plan = prunePass (SOME (Array.sub (atomNeeds, i)), #plan a), colVars = #colVars a}
                    :: mapLoop (i + 1, rest)
            in
              mapLoop (0, atoms)
            end
        in
          WcojNode {vars = vars, atoms = atoms', outCols = outCols, residual = residual}
        end

  (* ---- Pass 4: External Backend Negotiation (`tryPush`) ---- *)

  fun pushToBackendsPass (p : plan) : plan =
    case p of
      Scan _ => p
    | ExternalScan _ => p
    | Select (pred, inp) =>
        (case pushToBackendsPass inp of
           ExternalScan (src as BackendSource s) =>
             if not (#pushFilter (#caps s)) then
               Select (pred, ExternalScan src)
             else
               let
                 val (pushOpt, resOpt) = splitPushablePred pred
               in
                 case pushOpt of
                   NONE => Select (pred, ExternalScan src)
                 | SOME pushPred =>
                     (case #tryPush s (PushFilter pushPred) of
                        NONE => Select (pred, ExternalScan src)
                      | SOME src' =>
                          (case resOpt of
                             NONE => ExternalScan src'
                           | SOME resPred => Select (resPred, ExternalScan src')))
               end
         | inp' => Select (pred, inp'))
    | Project {cols, dropKeys, input} =>
        let
          fun finishWithSrc (src as BackendSource s, wrapSelectOptFn) =
            if not (#pushProject (#caps s)) then
              Project {cols = cols, dropKeys = dropKeys, input = wrapSelectOptFn (ExternalScan src)}
            else
              let
                val pNames = List.map RelCol.anyName cols
                val noDups = attrSetSize (FdSet.setFromList pNames) = List.length pNames
                val ok =
                  noDups andalso not (List.null pNames) andalso
                  List.all (fn c =>
                    case List.find (fn (sn, _) => sn = RelCol.anyName c) (#schema s) of
                      SOME (_, sk) => sk = RelCol.anyKind c
                    | NONE => false) cols
              in
                if not ok then
                  Project {cols = cols, dropKeys = dropKeys, input = wrapSelectOptFn (ExternalScan src)}
                else
                  let
                    val allNeed =
                      case wrapSelectOptFn (ExternalScan src) of
                        Select (rp, _) =>
                          List.map #1 (List.filter (fn (sn, _) =>
                            List.exists (fn n => n = sn) pNames
                            orelse FdSet.setMember (RelExprInternal.deps rp, sn)) (#schema s))
                      | _ => pNames
                    val extraNeeded =
                      List.exists (fn sn => not (List.exists (fn n => n = sn) pNames)) allNeed
                    val pushNames = if extraNeeded then allNeed else pNames
                  in
                    case #tryPush s (PushProject pushNames) of
                      NONE => Project {cols = cols, dropKeys = dropKeys, input = wrapSelectOptFn (ExternalScan src)}
                    | SOME src' =>
                        let
                          val base = wrapSelectOptFn (ExternalScan src')
                          val projOrBase =
                            if extraNeeded then Project {cols = cols, dropKeys = false, input = base}
                            else base
                        in
                          if dropKeys then
                            (case projOrBase of
                               ExternalScan (BackendSource s') =>
                                 if #pushDistinct (#caps s') then
                                   (case #tryPush s' PushDistinct of
                                      SOME s'' => ExternalScan s''
                                    | NONE => Distinct (ExternalScan (BackendSource s')))
                                 else Distinct (ExternalScan (BackendSource s'))
                             | _ => Distinct projOrBase)
                          else projOrBase
                        end
                  end
              end
        in
          case pushToBackendsPass input of
            ExternalScan src => finishWithSrc (src, fn x => x)
          | Select (rp, ExternalScan src) => finishWithSrc (src, fn x => Select (rp, x))
          | inp' => Project {cols = cols, dropKeys = dropKeys, input = inp'}
        end
    | ProjectNames {names, dropKeys, input} =>
        let
          fun finishWithSrc (src as BackendSource s, wrapSelectOptFn) =
            if not (#pushProject (#caps s)) then
              ProjectNames {names = names, dropKeys = dropKeys, input = wrapSelectOptFn (ExternalScan src)}
            else
              let
                val noDups = attrSetSize (FdSet.setFromList names) = List.length names
                val ok =
                  noDups andalso not (List.null names) andalso
                  List.all (fn nm => List.exists (fn (sn, _) => sn = nm) (#schema s)) names
              in
                if not ok then
                  ProjectNames {names = names, dropKeys = dropKeys, input = wrapSelectOptFn (ExternalScan src)}
                else
                  let
                    val allNeed =
                      case wrapSelectOptFn (ExternalScan src) of
                        Select (rp, _) =>
                          List.map #1 (List.filter (fn (sn, _) =>
                            List.exists (fn n => n = sn) names
                            orelse FdSet.setMember (RelExprInternal.deps rp, sn)) (#schema s))
                      | _ => names
                    val extraNeeded =
                      List.exists (fn sn => not (List.exists (fn n => n = sn) names)) allNeed
                    val pushNames = if extraNeeded then allNeed else names
                  in
                    case #tryPush s (PushProject pushNames) of
                      NONE => ProjectNames {names = names, dropKeys = dropKeys, input = wrapSelectOptFn (ExternalScan src)}
                    | SOME src' =>
                        let
                          val base = wrapSelectOptFn (ExternalScan src')
                          val projOrBase =
                            if extraNeeded then ProjectNames {names = names, dropKeys = false, input = base}
                            else base
                        in
                          if dropKeys then
                            (case projOrBase of
                               ExternalScan (BackendSource s') =>
                                 if #pushDistinct (#caps s') then
                                   (case #tryPush s' PushDistinct of
                                      SOME s'' => ExternalScan s''
                                    | NONE => Distinct (ExternalScan (BackendSource s')))
                                 else Distinct (ExternalScan (BackendSource s'))
                             | _ => Distinct projOrBase)
                          else projOrBase
                        end
                  end
              end
        in
          case pushToBackendsPass input of
            ExternalScan src => finishWithSrc (src, fn x => x)
          | Select (rp, ExternalScan src) => finishWithSrc (src, fn x => Select (rp, x))
          | inp' => ProjectNames {names = names, dropKeys = dropKeys, input = inp'}
        end
    | DropCols {names, dropKeys, input} =>
        (case pushToBackendsPass input of
           ExternalScan (src as BackendSource s) =>
             if not (#pushProject (#caps s)) then
               DropCols {names = names, dropKeys = dropKeys, input = ExternalScan src}
             else
               let
                 val ok = List.all (fn nm => List.exists (fn (sn, _) => sn = nm) (#schema s)) names
                 val kept = List.foldr (fn ((sn, _), acc) =>
                   if List.exists (fn d => d = sn) names then acc else sn :: acc) [] (#schema s)
               in
                 if not ok orelse List.null kept then
                   DropCols {names = names, dropKeys = dropKeys, input = ExternalScan src}
                 else
                   case #tryPush s (PushProject kept) of
                     SOME (src' as BackendSource s') =>
                       if dropKeys then
                         if #pushDistinct (#caps s') then
                           (case #tryPush s' PushDistinct of
                              SOME s'' => ExternalScan s''
                            | NONE => Distinct (ExternalScan src'))
                         else Distinct (ExternalScan src')
                       else ExternalScan src'
                   | NONE => DropCols {names = names, dropKeys = dropKeys, input = ExternalScan src}
               end
         | inp' => DropCols {names = names, dropKeys = dropKeys, input = inp'})
    | Rename (m, inp) => Rename (m, pushToBackendsPass inp)
    | Extend {item, input} => Extend {item = item, input = pushToBackendsPass input}
    | WithCols {items, input} => WithCols {items = items, input = pushToBackendsPass input}
    | Join {kind, on, left, right} =>
        let
          val l' = pushToBackendsPass left
          val r' = pushToBackendsPass right
        in
          case (l', r') of
            (ExternalScan (s1 as BackendSource bs1), ExternalScan (s2 as BackendSource bs2)) =>
              if #pushJoin (#caps bs1)
                 andalso #backendId bs1 = #backendId bs2
                 andalso (kind = JoinInner orelse kind = JoinLeft) then
                (case #tryPush bs1 (PushJoin {kind = kind, right = s2, on = on}) of
                   SOME s' => ExternalScan s'
                 | NONE => Join {kind = kind, on = on, left = l', right = r'})
              else
                Join {kind = kind, on = on, left = l', right = r'}
          | _ => Join {kind = kind, on = on, left = l', right = r'}
        end
    | ThetaJoin {pred, left, right} =>
        ThetaJoin {pred = pred, left = pushToBackendsPass left, right = pushToBackendsPass right}
    | Product {left, right} =>
        Product {left = pushToBackendsPass left, right = pushToBackendsPass right}
    | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
        CrossJoinWithSuffix {leftSuffix = leftSuffix, rightSuffix = rightSuffix,
                             left = pushToBackendsPass left, right = pushToBackendsPass right}
    | Divide {left, right} =>
        Divide {left = pushToBackendsPass left, right = pushToBackendsPass right}
    | SetOp {setOp = opS, left, right} =>
        SetOp {setOp = opS, left = pushToBackendsPass left, right = pushToBackendsPass right}
    | Distinct inp =>
        (case pushToBackendsPass inp of
           ExternalScan (src as BackendSource s) =>
             if #pushDistinct (#caps s) then
               (case #tryPush s PushDistinct of
                  SOME s' => ExternalScan s'
                | NONE => Distinct (ExternalScan src))
             else Distinct (ExternalScan src)
         | inp' => Distinct inp')
    | DistinctOn (cs, inp) => DistinctOn (cs, pushToBackendsPass inp)
    | Limit (n, inp) =>
        (case pushToBackendsPass inp of
           ExternalScan (src as BackendSource s) =>
             if n >= 0 andalso #pushLimit (#caps s) then
               (case #tryPush s (PushLimit n) of
                  SOME s' => ExternalScan s'
                | NONE => Limit (n, ExternalScan src))
             else Limit (n, ExternalScan src)
         | inp' => Limit (n, inp'))
    | Sort (specs, inp) =>
        (case pushToBackendsPass inp of
           ExternalScan (src as BackendSource s) =>
             if #pushSort (#caps s) then
               (case #tryPush s (PushSort specs) of
                  SOME s' => ExternalScan s'
                | NONE => Sort (specs, ExternalScan src))
             else Sort (specs, ExternalScan src)
         | inp' => Sort (specs, inp'))
    | GroupBy {by, aggs, input} =>
        (case pushToBackendsPass input of
           ExternalScan (src as BackendSource s) =>
             if not (List.null by) andalso #pushGroupBy (#caps s)
                andalso List.all RelExprInternal.aggIsPushable aggs then
               (case #tryPush s (PushGroupBy {by = by, aggs = aggs}) of
                  SOME s' => ExternalScan s'
                | NONE => GroupBy {by = by, aggs = aggs, input = ExternalScan src})
             else GroupBy {by = by, aggs = aggs, input = ExternalScan src}
         | inp' => GroupBy {by = by, aggs = aggs, input = inp'})
    | AggAll {aggs, input} =>
        (case pushToBackendsPass input of
           ExternalScan (src as BackendSource s) =>
             if #pushGroupBy (#caps s) andalso List.all RelExprInternal.aggIsPushable aggs then
               (case #tryPush s (PushGroupBy {by = [], aggs = aggs}) of
                  SOME s' => ExternalScan s'
                | NONE => AggAll {aggs = aggs, input = ExternalScan src})
             else AggAll {aggs = aggs, input = ExternalScan src}
         | inp' => AggAll {aggs = aggs, input = inp'})
    | GroupingSets {sets, aggs, isCube, lattice, input} =>
        GroupingSets {sets = sets, aggs = aggs, isCube = isCube, lattice = lattice,
                      input = pushToBackendsPass input}
    | WcojNode {vars, atoms, outCols, residual} =>
        WcojNode {vars = vars,
                  atoms = List.map (fn a => {plan = pushToBackendsPass (#plan a), colVars = #colVars a}) atoms,
                  outCols = outCols,
                  residual = residual}

  (* ---- Pass 5: Agarwal Single-Pass Lattice Rollup (`D9`) ---- *)

  fun isDecomposableForLattice (a : RelExpr.agg) : bool =
    case RelExprInternal.aggKind a of
      RelExprInternal.AggCount => true
    | RelExprInternal.AggCountNonNull _ => true
    | RelExprInternal.AggSum _ => true
    | RelExprInternal.AggSumInt _ => true
    | RelExprInternal.AggSumInt64 _ => true
    | RelExprInternal.AggSumExpr _ => true
    | RelExprInternal.AggSumIntExpr _ => true
    | RelExprInternal.AggMean _ => true
    | RelExprInternal.AggMeanExpr _ => true
    | RelExprInternal.AggMin _ => true
    | RelExprInternal.AggMax _ => true
    | RelExprInternal.AggGrouping _ => true
    | RelExprInternal.AggFilter (_, inner) => isDecomposableForLattice inner
    | _ => false

  fun isPrefixList ([], _) = true
    | isPrefixList (_, []) = false
    | isPrefixList (x :: xr, y :: yr) =
        RelCol.anyName x = RelCol.anyName y andalso isPrefixList (xr, yr)

  fun buildLatticePlan (sets : RelCol.any_col list list) : lattice_plan =
    let
      val allKeyCols = collectUniqueGroupingCols sets
      val m = List.length sets
      val setsVec = Vector.fromList sets
      val activeSets =
        Vector.map (fn s => FdSet.setFromList (List.map RelCol.anyName s)) setsVec
      val sizes = Vector.map attrSetSize activeSets

      fun findBestParent i =
        let
          val ai = Vector.sub (activeSets, i)
          val si = Vector.sub (sizes, i)
          val colsI = Vector.sub (setsVec, i)
          fun better (j, bestOpt) =
            let
              val aj = Vector.sub (activeSets, j)
              val sj = Vector.sub (sizes, j)
              val colsJ = Vector.sub (setsVec, j)
              val isSup =
                (sj > si orelse (sj = si andalso j < i))
                andalso FdSet.setSubset (ai, aj)
            in
              if not isSup then bestOpt
              else
                let val pref = if isPrefixList (colsI, colsJ) then 0 else 1
                in
                  case bestOpt of
                    NONE => SOME (j, sj, pref)
                  | SOME (bj, bsj, bpref) =>
                      if sj < bsj
                         orelse (sj = bsj andalso pref < bpref)
                         orelse (sj = bsj andalso pref = bpref andalso j < bj) then
                        SOME (j, sj, pref)
                      else bestOpt
                end
            end
          fun loop (j, acc) =
            if j >= m then acc
            else if j = i then loop (j + 1, acc)
            else loop (j + 1, better (j, acc))
        in
          case loop (0, NONE) of
            NONE => NONE
          | SOME (j, _, _) => SOME j
        end

      val nodes =
        Vector.tabulate (m, fn i =>
          LatticeNode {
            cuboidIdx = i,
            cols = Vector.sub (setsVec, i),
            activeSet = Vector.sub (activeSets, i),
            parentIdx = findBestParent i
          })

      val evalOrder =
        ListSort.sort (fn (i, j) =>
          case Int.compare (Vector.sub (sizes, j), Vector.sub (sizes, i)) of
            EQUAL => Int.compare (i, j)
          | ord => ord) (List.tabulate (m, fn i => i))
    in
      {allKeyCols = allKeyCols, nodes = nodes, evalOrder = evalOrder}
    end

  fun latticeRollupPass (p : plan) : plan =
    case p of
      Scan _ => p
    | ExternalScan _ => p
    | Select (pred, inp) => Select (pred, latticeRollupPass inp)
    | Project {cols, dropKeys, input} => Project {cols = cols, dropKeys = dropKeys, input = latticeRollupPass input}
    | ProjectNames {names, dropKeys, input} => ProjectNames {names = names, dropKeys = dropKeys, input = latticeRollupPass input}
    | DropCols {names, dropKeys, input} => DropCols {names = names, dropKeys = dropKeys, input = latticeRollupPass input}
    | Rename (m, inp) => Rename (m, latticeRollupPass inp)
    | Extend {item, input} => Extend {item = item, input = latticeRollupPass input}
    | WithCols {items, input} => WithCols {items = items, input = latticeRollupPass input}
    | Join {kind, on, left, right} =>
        Join {kind = kind, on = on, left = latticeRollupPass left, right = latticeRollupPass right}
    | ThetaJoin {pred, left, right} =>
        ThetaJoin {pred = pred, left = latticeRollupPass left, right = latticeRollupPass right}
    | Product {left, right} => Product {left = latticeRollupPass left, right = latticeRollupPass right}
    | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
        CrossJoinWithSuffix {leftSuffix = leftSuffix, rightSuffix = rightSuffix,
                             left = latticeRollupPass left, right = latticeRollupPass right}
    | Divide {left, right} => Divide {left = latticeRollupPass left, right = latticeRollupPass right}
    | SetOp {setOp = opS, left, right} => SetOp {setOp = opS, left = latticeRollupPass left, right = latticeRollupPass right}
    | Distinct inp => Distinct (latticeRollupPass inp)
    | DistinctOn (cs, inp) => DistinctOn (cs, latticeRollupPass inp)
    | Limit (n, inp) => Limit (n, latticeRollupPass inp)
    | Sort (specs, inp) => Sort (specs, latticeRollupPass inp)
    | GroupBy {by, aggs, input} => GroupBy {by = by, aggs = aggs, input = latticeRollupPass input}
    | AggAll {aggs, input} => AggAll {aggs = aggs, input = latticeRollupPass input}
    | GroupingSets {sets, aggs, isCube, lattice = _, input} =>
        let
          val inp' = latticeRollupPass input
          val allKeyCols = collectUniqueGroupingCols sets
          val _ =
            if List.length sets > maxCubeCuboids then
              raise ExecViolation ("RelOpt: GroupingSets cuboid count " ^ Int.toString (List.length sets)
                                   ^ " exceeds maxCubeCuboids = " ^ Int.toString maxCubeCuboids)
            else if isCube andalso List.length allKeyCols > maxCubeDims then
              raise ExecViolation ("RelOpt: cube dimension count " ^ Int.toString (List.length allKeyCols)
                                   ^ " exceeds maxCubeDims = " ^ Int.toString maxCubeDims)
            else ()
          val latOpt =
            if not (List.null sets) andalso List.all isDecomposableForLattice aggs then
              SOME (buildLatticePlan sets)
            else
              NONE
        in
          GroupingSets {sets = sets, aggs = aggs, isCube = isCube, lattice = latOpt, input = inp'}
        end
    | WcojNode {vars, atoms, outCols, residual} =>
        WcojNode {vars = vars,
                  atoms = List.map (fn a => {plan = latticeRollupPass (#plan a), colVars = #colVars a}) atoms,
                  outCols = outCols,
                  residual = residual}

  (* ---- Pass 6: Umbra-Style Automatic Cyclic Multi-Way Join -> `WcojNode` (`D8`) ---- *)

  fun flattenInnerJoins (p : plan) =
    case p of
      Join {kind = JoinInner, on, left, right} =>
        let
          val (atomsL, origL, eqsL, okL) = flattenInnerJoins left
          val (atomsR, origR, eqsR, okR) = flattenInnerJoins right
          val offset = List.length atomsL
          val origRShifted = List.map (fn {name, atomIdx, srcCol} => {name = name, atomIdx = atomIdx + offset, srcCol = srcCol}) origR
          val eqsRShifted =
            List.map (fn ((a1, c1), (a2, c2)) => ((a1 + offset, c1), (a2 + offset, c2))) eqsR
          fun findOrig (origs, colNm) =
            case List.find (fn {name, ...} => name = colNm) origs of
              SOME r => SOME (#atomIdx r, #srcCol r)
            | NONE => NONE
          val (newEqs, okOn) =
            List.foldr (fn ((lc, rc), (acc, ok)) =>
              case (findOrig (origL, lc), findOrig (origRShifted, rc)) of
                (SOME x, SOME y) => ((x, y) :: acc, ok)
              | _ => (acc, false)) ([], true) on
          val droppedRight =
            List.foldl (fn ((lc, rc), acc) => if lc = rc then rc :: acc else acc) [] on
          val origRKept =
            List.filter (fn {name, ...} => not (List.exists (fn d => d = name) droppedRight)) origRShifted
        in
          (atomsL @ atomsR, origL @ origRKept, eqsL @ eqsRShifted @ newEqs, okL andalso okR andalso okOn)
        end
    | _ =>
        let
          val sch = inferSchema p
          val orig = List.map (fn (nm, _) => {name = nm, atomIdx = 0, srcCol = nm}) sch
        in
          ([p], orig, [], true)
        end

  fun rewriteJoinTreeCyclic (optLeaf : plan -> plan) (p : plan) : plan option =
    let
      val (atomsRaw, outCols, eqs, allOnValid) = flattenInnerJoins p
      val m = List.length atomsRaw
    in
      if not allOnValid orelse m < 3 orelse List.null eqs then NONE
      else
        let
          val atomSchemas = Vector.fromList (List.map inferSchema atomsRaw)
          fun kindOf (aIdx, colNm) =
            case List.find (fn (n, _) => n = colNm) (Vector.sub (atomSchemas, aIdx)) of
              SOME (_, SOME k) => SOME k
            | _ => NONE

          (* Union-Find over (atomIdx, srcCol) pairs appearing in eqs *)
          val keyTbl = StringTable.new (List.length eqs * 4 + 8)
          val nodesDyn = DynArray.new (32, (0, ""))
          val parentDyn = DynArray.new (32, 0)

          fun keyStr (a, c) = Int.toString a ^ "\000" ^ c
          fun internNode (a, c) =
            let val ks = keyStr (a, c)
            in
              case StringTable.find (keyTbl, ks) of
                SOME id => id
              | NONE =>
                  let val id = DynArray.length nodesDyn
                  in
                    DynArray.push (nodesDyn, (a, c));
                    DynArray.push (parentDyn, id);
                    StringTable.insert (keyTbl, ks, id);
                    id
                  end
            end

          fun findRoot x =
            let val px = DynArray.sub (parentDyn, x)
            in
              if px = x then x
              else
                let val r = findRoot px
                in DynArray.update (parentDyn, x, r); r end
            end

          fun unionNodes (x, y) =
            let
              val rx = findRoot x
              val ry = findRoot y
            in
              if rx <> ry then DynArray.update (parentDyn, ry, rx) else ()
            end

          val () =
            List.app (fn (p1, p2) =>
              unionNodes (internNode p1, internNode p2)) eqs

          val nNodes = DynArray.length nodesDyn
          val rootToVar = Array.array (nNodes, ~1)
          val varRootsDyn = DynArray.new (nNodes, 0)
          val () =
            let
              fun assign i =
                if i >= nNodes then ()
                else
                  let val r = findRoot i
                  in
                    if Array.sub (rootToVar, r) < 0 then
                      (Array.update (rootToVar, r, DynArray.length varRootsDyn);
                       DynArray.push (varRootsDyn, r))
                    else ();
                    assign (i + 1)
                  end
            in
              assign 0
            end

          val nVars = DynArray.length varRootsDyn
          val varKinds = Array.array (nVars, NONE : RelCol.col_kind option)
          val kindsConsistent = ref true
          val atomColVars = Array.array (m, [] : (string * int) list)

          val () =
            let
              fun collect i =
                if i >= nNodes then ()
                else
                  let
                    val (aIdx, colNm) = DynArray.sub (nodesDyn, i)
                    val vId = Array.sub (rootToVar, findRoot i)
                    val () =
                      case kindOf (aIdx, colNm) of
                        NONE => kindsConsistent := false
                      | SOME k =>
                          (case Array.sub (varKinds, vId) of
                             NONE => Array.update (varKinds, vId, SOME k)
                           | SOME k0 => if k0 <> k then kindsConsistent := false else ())
                    val prev = Array.sub (atomColVars, aIdx)
                  in
                    Array.update (atomColVars, aIdx, (colNm, vId) :: prev);
                    collect (i + 1)
                  end
            in
              collect 0
            end
        in
          if not (!kindsConsistent) then NONE
          else
            let
              (* Build hypergraph H = (V, E) and run GYO ear removal *)
              val edgeVars =
                Array.tabulate (m, fn i =>
                  ListSort.sortUnique Int.compare (List.map #2 (Array.sub (atomColVars, i))))
              val edgeAlive = Array.array (m, true)
              val varAlive = Array.array (nVars, true)

              fun activeVarsOfEdge i =
                List.filter (fn v => Array.sub (varAlive, v)) (Array.sub (edgeVars, i))

              fun isSubsetInt ([], _) = true
                | isSubsetInt (_, []) = false
                | isSubsetInt (xs as x :: xr, ys as y :: yr) =
                    case Int.compare (x, y) of
                      LESS => false
                    | EQUAL => isSubsetInt (xr, yr)
                    | GREATER => isSubsetInt (xs, yr)

              fun gyoLoop () =
                let
                  val changed = ref false
                  (* 1. Remove vertices occurring in <= 1 active edge *)
                  val vCounts = Array.array (nVars, 0)
                  val () =
                    let
                      fun countE i =
                        if i >= m then ()
                        else
                          (if Array.sub (edgeAlive, i) then
                             List.app (fn v =>
                               if Array.sub (varAlive, v) then
                                 Array.update (vCounts, v, Array.sub (vCounts, v) + 1)
                               else ()) (Array.sub (edgeVars, i))
                           else ();
                           countE (i + 1))
                    in
                      countE 0
                    end
                  val () =
                    Array.appi (fn (v, c) =>
                      if Array.sub (varAlive, v) andalso c <= 1 then
                        (Array.update (varAlive, v, false); changed := true)
                      else ()) vCounts

                  (* 2. Remove empty edges or ear edges subsumed by another active edge *)
                  fun checkEars i =
                    if i >= m then ()
                    else if not (Array.sub (edgeAlive, i)) then checkEars (i + 1)
                    else
                      let
                        val vsI = activeVarsOfEdge i
                      in
                        if List.null vsI then
                          (Array.update (edgeAlive, i, false); changed := true; checkEars (i + 1))
                        else
                          let
                            fun hasSuperset j =
                              if j >= m then false
                              else if j <> i andalso Array.sub (edgeAlive, j)
                                      andalso isSubsetInt (vsI, activeVarsOfEdge j) then
                                true
                              else hasSuperset (j + 1)
                          in
                            if hasSuperset 0 then
                              (Array.update (edgeAlive, i, false); changed := true)
                            else ();
                            checkEars (i + 1)
                          end
                      end
                  val () = checkEars 0
                in
                  if !changed then gyoLoop () else ()
                end

              val () = gyoLoop ()

              val coreAtoms =
                let
                  fun collect (i, acc) =
                    if i < 0 then acc
                    else if Array.sub (edgeAlive, i) then collect (i - 1, i :: acc)
                    else collect (i - 1, acc)
                in
                  collect (m - 1, [])
                end
            in
              if List.length coreAtoms < 3 then NONE
              else
                let
                  val atoms = List.map optLeaf atomsRaw
                  val coreSet = Array.array (m, false)
                  val () = List.app (fn i => Array.update (coreSet, i, true)) coreAtoms

                  (* Variables participating in coreAtoms *)
                  val coreVarTouchCount = Array.array (nVars, 0)
                  val () =
                    List.app (fn aIdx =>
                      List.app (fn v =>
                        Array.update (coreVarTouchCount, v, Array.sub (coreVarTouchCount, v) + 1))
                        (Array.sub (edgeVars, aIdx))) coreAtoms

                  val coreVars =
                    let
                      fun collect (v, acc) =
                        if v < 0 then acc
                        else if Array.sub (coreVarTouchCount, v) > 0 then collect (v - 1, v :: acc)
                        else collect (v - 1, acc)
                    in
                      collect (nVars - 1, [])
                    end

                  (* Greedy min-degree variable ordering over coreVars, preferring adjacency to chosen vars *)
                  val coreVarOrder =
                    let
                      val nCoreV = List.length coreVars
                      val chosenAtom = Array.array (m, false)
                      fun pickNext (rem, acc) =
                        case rem of
                          [] => List.rev acc
                        | _ =>
                            let
                              fun score v =
                                let
                                  val deg = Array.sub (coreVarTouchCount, v)
                                  val adj =
                                    if List.exists (fn a =>
                                         Array.sub (coreSet, a) andalso Array.sub (chosenAtom, a)
                                         andalso List.exists (fn u => u = v) (Array.sub (edgeVars, a))) coreAtoms
                                    then 0 else 1
                                in
                                  (adj, deg, v)
                                end
                              fun cmpScore ((a1, d1, v1), (a2, d2, v2)) =
                                case Int.compare (a1, a2) of
                                  EQUAL => (case Int.compare (d1, d2) of EQUAL => Int.compare (v1, v2) | o2 => o2)
                                | o1 => o1
                              val best =
                                List.foldl (fn (v, b) =>
                                  if cmpScore (score v, score b) = LESS then v else b) (hd rem) (tl rem)
                              val () =
                                List.app (fn a =>
                                  if Array.sub (coreSet, a)
                                     andalso List.exists (fn u => u = best) (Array.sub (edgeVars, a)) then
                                    Array.update (chosenAtom, a, true)
                                  else ()) coreAtoms
                              val rem' = List.filter (fn v => v <> best) rem
                            in
                              if nCoreV = 0 then []
                              else pickNext (rem', best :: acc)
                            end
                    in
                      pickNext (coreVars, [])
                    end

                  fun varName v = "v" ^ Int.toString v
                  val varsStr = List.map varName coreVarOrder

                  val coreAtomIndexMap = Array.array (m, ~1)
                  val () =
                    let
                      fun loop (_, []) = ()
                        | loop (newIdx, oldIdx :: rest) =
                            (Array.update (coreAtomIndexMap, oldIdx, newIdx);
                             loop (newIdx + 1, rest))
                    in
                      loop (0, coreAtoms)
                    end

                  val coreAtomPlans =
                    List.map (fn oldIdx =>
                      let
                        val cvs =
                          List.foldr (fn ((colNm, vId), acc) =>
                            if Array.sub (coreVarTouchCount, vId) > 0 then (colNm, varName vId) :: acc
                            else acc) [] (Array.sub (atomColVars, oldIdx))
                      in
                        {plan = List.nth (atoms, oldIdx), colVars = cvs}
                      end) coreAtoms

                  val earAtoms =
                    let
                      fun collect (i, acc) =
                        if i < 0 then acc
                        else if not (Array.sub (coreSet, i)) then collect (i - 1, i :: acc)
                        else collect (i - 1, acc)
                    in
                      collect (m - 1, [])
                    end
                in
                  if List.null earAtoms then
                    let
                      val coreOutCols =
                        List.map (fn {name, atomIdx, srcCol} =>
                          {name = name, atomIdx = Array.sub (coreAtomIndexMap, atomIdx), srcCol = srcCol}) outCols
                    in
                      SOME (WcojNode {vars = varsStr, atoms = coreAtomPlans, outCols = coreOutCols, residual = NONE})
                    end
                  else
                    (* Emit core WcojNode with all columns needed by outCols or ear joins, then attach ears via JoinInner *)
                    let
                      val neededCoreColsRev = ref ([] : {name : string, atomIdx : int, srcCol : string, origAtom : int} list)
                      val usedNames = StringTable.new 16
                      val origToWcojName = StringTable.new 16

                      fun ensureCoreCol (origA, srcCol, preferredName) =
                        let val key = keyStr (origA, srcCol)
                        in
                          case StringTable.find (origToWcojName, key) of
                            SOME nm => nm
                          | NONE =>
                              let
                                fun fresh base k =
                                  let val cand = if k = 0 then base else base ^ "_" ^ Int.toString k
                                  in
                                    if StringTable.member (usedNames, cand) then fresh base (k + 1)
                                    else cand
                                  end
                                val nm = fresh preferredName 0
                              in
                                StringTable.insert (usedNames, nm, ());
                                StringTable.insert (origToWcojName, key, nm);
                                neededCoreColsRev :=
                                  {name = nm, atomIdx = Array.sub (coreAtomIndexMap, origA), srcCol = srcCol, origAtom = origA}
                                  :: !neededCoreColsRev;
                                nm
                              end
                        end

                      val () =
                        List.app (fn {name, atomIdx, srcCol} =>
                          if Array.sub (coreSet, atomIdx) then
                            ignore (ensureCoreCol (atomIdx, srcCol, name))
                          else ()) outCols

                      val () =
                        List.app (fn (p1 as (a1, c1), p2 as (a2, c2)) =>
                          (if Array.sub (coreSet, a1) then ignore (ensureCoreCol (a1, c1, c1)) else ();
                           if Array.sub (coreSet, a2) then ignore (ensureCoreCol (a2, c2, c2)) else ())) eqs

                      val wcojOutCols =
                        List.map (fn {name, atomIdx, srcCol, ...} =>
                          {name = name, atomIdx = atomIdx, srcCol = srcCol}) (List.rev (!neededCoreColsRev))

                      val baseWcoj =
                        WcojNode {vars = varsStr, atoms = coreAtomPlans, outCols = wcojOutCols, residual = NONE}

                      (* Attach ears iteratively *)
                      val joinedAtoms = Array.array (m, false)
                      val () = List.app (fn a => Array.update (joinedAtoms, a, true)) coreAtoms

                      fun findColInJoined (a, c) =
                        StringTable.find (origToWcojName, keyStr (a, c))

                      fun attachEars (curPlan, remEars) =
                        case remEars of
                          [] => curPlan
                        | _ =>
                            let
                              (* Find an ear connected to curPlan via eqs *)
                              fun eqsForEar earIdx =
                                List.foldr (fn (((a1, c1), (a2, c2)), acc) =>
                                  if a1 = earIdx andalso Array.sub (joinedAtoms, a2) then
                                    (case findColInJoined (a2, c2) of
                                       SOME jc => (jc, c1) :: acc
                                     | NONE => acc)
                                  else if a2 = earIdx andalso Array.sub (joinedAtoms, a1) then
                                    (case findColInJoined (a1, c1) of
                                       SOME jc => (jc, c2) :: acc
                                     | NONE => acc)
                                  else acc) [] eqs

                              val picked =
                                case List.find (fn e => not (List.null (eqsForEar e))) remEars of
                                  SOME e => (e, eqsForEar e)
                                | NONE => (hd remEars, [])
                              val (earIdx, onPairs) = picked
                              val earPlan = List.nth (atoms, earIdx)
                              val curSch = schemaNames curPlan
                              val earSch = schemaNames earPlan

                              (* Avoid colliding non-unified column names on ear before joining *)
                              val droppedOnEar =
                                List.foldl (fn ((l, r), acc) => if l = r then r :: acc else acc) [] onPairs
                              val renamePairs =
                                List.foldr (fn (ec, acc) =>
                                  if List.exists (fn d => d = ec) droppedOnEar then acc
                                  else if List.exists (fn lc => lc = ec) curSch then
                                    let
                                      fun fresh base k =
                                        let val cand = base ^ "_ear" ^ Int.toString k
                                        in
                                          if List.exists (fn lc => lc = cand) curSch
                                             orelse List.exists (fn ec2 => ec2 = cand) earSch
                                             orelse List.exists (fn (_, n) => n = cand) acc then
                                            fresh base (k + 1)
                                          else cand
                                        end
                                      val newEc = fresh ec 0
                                    in
                                      (ec, newEc) :: acc
                                    end
                                  else acc) [] earSch

                              val earPlan' =
                                if List.null renamePairs then earPlan
                                else Rename (renamePairs, earPlan)

                              val onPairs' =
                                List.map (fn (l, r) =>
                                  case List.find (fn (oN, _) => oN = r) renamePairs of
                                    SOME (_, nN) => (l, nN)
                                  | NONE => (l, r)) onPairs

                              val () =
                                List.app (fn ec =>
                                  let
                                    val finalNm =
                                      case List.find (fn (oN, _) => oN = ec) renamePairs of
                                        SOME (_, nN) => nN
                                      | NONE =>
                                          (case List.find (fn (l, r) => l = r andalso r = ec) onPairs' of
                                             SOME (l, _) => l
                                           | NONE => ec)
                                  in
                                    StringTable.insert (origToWcojName, keyStr (earIdx, ec), finalNm)
                                  end) earSch

                              val () = Array.update (joinedAtoms, earIdx, true)
                              val nextPlan = Join {kind = JoinInner, on = onPairs', left = curPlan, right = earPlan'}
                            in
                              attachEars (nextPlan, List.filter (fn e => e <> earIdx) remEars)
                            end

                      val joinedPlan = attachEars (baseWcoj, earAtoms)
                      val finalNames =
                        List.map (fn {name = _, atomIdx, srcCol} =>
                          case findColInJoined (atomIdx, srcCol) of
                            SOME nm => nm
                          | NONE => srcCol) outCols
                      val projected =
                        ProjectNames {names = finalNames, dropKeys = false, input = joinedPlan}
                      val renPairs =
                        ListPair.foldr (fn ({name, ...}, curNm, acc) =>
                          if name = curNm then acc else (curNm, name) :: acc) [] (outCols, finalNames)
                      val finalPlan =
                        if List.null renPairs then projected
                        else Rename (renPairs, projected)
                    in
                      SOME finalPlan
                    end
                end
            end
        end
    end

  fun autoCyclicWcojPass (p : plan) : plan =
    case p of
      Scan _ => p
    | ExternalScan _ => p
    | Select (pred, inp) => Select (pred, autoCyclicWcojPass inp)
    | Project {cols, dropKeys, input} => Project {cols = cols, dropKeys = dropKeys, input = autoCyclicWcojPass input}
    | ProjectNames {names, dropKeys, input} => ProjectNames {names = names, dropKeys = dropKeys, input = autoCyclicWcojPass input}
    | DropCols {names, dropKeys, input} => DropCols {names = names, dropKeys = dropKeys, input = autoCyclicWcojPass input}
    | Rename (m, inp) => Rename (m, autoCyclicWcojPass inp)
    | Extend {item, input} => Extend {item = item, input = autoCyclicWcojPass input}
    | WithCols {items, input} => WithCols {items = items, input = autoCyclicWcojPass input}
    | Join {kind = JoinInner, on, left, right} =>
        (case rewriteJoinTreeCyclic autoCyclicWcojPass p of
           SOME w => w
         | NONE =>
             Join {kind = JoinInner, on = on,
                   left = autoCyclicWcojPass left,
                   right = autoCyclicWcojPass right})
    | Join {kind, on, left, right} =>
        Join {kind = kind, on = on, left = autoCyclicWcojPass left, right = autoCyclicWcojPass right}
    | ThetaJoin {pred, left, right} =>
        ThetaJoin {pred = pred, left = autoCyclicWcojPass left, right = autoCyclicWcojPass right}
    | Product {left, right} =>
        Product {left = autoCyclicWcojPass left, right = autoCyclicWcojPass right}
    | CrossJoinWithSuffix {leftSuffix, rightSuffix, left, right} =>
        CrossJoinWithSuffix {leftSuffix = leftSuffix, rightSuffix = rightSuffix,
                             left = autoCyclicWcojPass left, right = autoCyclicWcojPass right}
    | Divide {left, right} =>
        Divide {left = autoCyclicWcojPass left, right = autoCyclicWcojPass right}
    | SetOp {setOp = opS, left, right} =>
        SetOp {setOp = opS, left = autoCyclicWcojPass left, right = autoCyclicWcojPass right}
    | Distinct inp => Distinct (autoCyclicWcojPass inp)
    | DistinctOn (cs, inp) => DistinctOn (cs, autoCyclicWcojPass inp)
    | Limit (n, inp) => Limit (n, autoCyclicWcojPass inp)
    | Sort (specs, inp) => Sort (specs, autoCyclicWcojPass inp)
    | GroupBy {by, aggs, input} => GroupBy {by = by, aggs = aggs, input = autoCyclicWcojPass input}
    | AggAll {aggs, input} => AggAll {aggs = aggs, input = autoCyclicWcojPass input}
    | GroupingSets {sets, aggs, isCube, lattice, input} =>
        GroupingSets {sets = sets, aggs = aggs, isCube = isCube, lattice = lattice,
                      input = autoCyclicWcojPass input}
    | WcojNode {vars, atoms, outCols, residual} =>
        WcojNode {vars = vars,
                  atoms = List.map (fn a => {plan = autoCyclicWcojPass (#plan a), colVars = #colVars a}) atoms,
                  outCols = outCols,
                  residual = residual}

  (* ---- Main Optimizer Driver ---- *)

  fun optimizeWith (cfg : opt_config) (p : plan) : plan =
    let
      val () = checkDepths p
      val p1 = if #fuseFilters cfg then fuseFiltersPass p else p
      val p2 = if #pushPredicates cfg then pushPredicatesPass p1 else p1
      val p3 = if #pruneProjections cfg then prunePass (NONE, p2) else p2
      val p4 = if #pushPredicates cfg andalso #pruneProjections cfg then pushPredicatesPass p3 else p3
      val p5 = if #fuseFilters cfg then fuseFiltersPass p4 else p4
      val p6 = if #pushToBackends cfg then pushToBackendsPass p5 else p5
      val p7 = if #latticeRollup cfg then latticeRollupPass p6 else p6
      val p8 = if #autoCyclicWcoj cfg then autoCyclicWcojPass p7 else p7
    in
      p8
    end

  fun optimize (p : plan) : plan = optimizeWith defaultConfig p
end

(* Pluggable external database/storage backend protocol, lazy relational-algebra
   query plans, algebraic and physical query optimizer (projection pruning,
   predicate/join pushdown, hybrid SQL/UDF splitting, lattice rollup, and
   automatic cyclic multi-way WCOJ dispatch), and plan explainers.

   Implements: REL_PLAN *)
structure RelPlan : REL_PLAN =
struct
  type backend_caps = RelPlanInternal.backend_caps
  type exec_telemetry = RelPlanInternal.exec_telemetry
  datatype join_kind = datatype RelPlanInternal.join_kind
  datatype push_op = datatype RelPlanInternal.push_op
  datatype backend_source = datatype RelPlanInternal.backend_source
  type opt_config = RelPlanInternal.opt_config
  type proj_item = RelPlanInternal.proj_item
  type plan = RelPlanInternal.plan

  val defaultConfig = RelPlanInternal.defaultConfig
  val emptyTelemetry = RelPlanInternal.emptyTelemetry
  val colAssign = RelPlanInternal.colAssign
  val externalScan = RelPlanInternal.externalScan
  val optimize = RelOptInternal.optimize
  val optimizeWith = RelOptInternal.optimizeWith
  val inferSchema = RelPlanInternal.inferSchema
  val usesCyclicWcoj = RelPlanInternal.usesCyclicWcoj
  val toString = RelPlanInternal.toString
  val toDoc = RelPlanInternal.toDoc
end
