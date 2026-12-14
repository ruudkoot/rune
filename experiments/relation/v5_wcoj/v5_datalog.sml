(* Stratified semi-naive (and naive) recursive Datalog fixpoint engine directly
   over TrieRel and Lftj.wcoj (M6 / V5). *)
structure Datalog =
struct
  exception DatalogError of string
  exception StratificationError of string

  datatype 'v term =
      Var of string
    | Const of 'v
    | Wildcard

  type 'v literal = {
    pred : string,
    args : 'v term list
  }

  type 'v rule = {
    head : {pred : string, args : 'v term list},
    pos : 'v literal list,
    neg : 'v literal list,
    filters : ((string -> 'v) -> bool) list
  }

  type 'v program = {
    edbs : (string * 'v TrieRel.t) list,
    idbSchemas : (string * (string * 'v OrdHash.t) list) list,
    rules : 'v rule list
  }

  type eval_stats = {
    strata : int,
    iterations : int,
    ruleEvals : int
  }

  type 'v eval_result = {
    relations : (string * 'v TrieRel.t) list,
    stats : eval_stats
  }

  fun rule (head : {pred : string, args : 'v term list}) (pos : 'v literal list) : 'v rule =
    {head = head, pos = pos, neg = [], filters = []}

  fun ruleWith (r : {head : {pred : string, args : 'v term list},
                     pos : 'v literal list,
                     neg : 'v literal list,
                     filters : ((string -> 'v) -> bool) list}) : 'v rule =
    r

  fun findRel (name : string, rels : (string * 'v TrieRel.t) list) : 'v TrieRel.t option =
    case List.find (fn (n, _) => n = name) rels of
      SOME (_, r) => SOME r
    | NONE => NONE

  fun setRel (name : string, rel : 'v TrieRel.t, rels : (string * 'v TrieRel.t) list)
             : (string * 'v TrieRel.t) list =
    let
      fun go [] = [(name, rel)]
        | go ((n, r) :: rest) =
            if n = name then (n, rel) :: rest
            else (n, r) :: go rest
    in
      go rels
    end

  fun dedupStrings (xs : string list) : string list =
    let
      fun go (_, []) = []
        | go (seen, x :: rest) =
            if List.exists (fn s => s = x) seen then go (seen, rest)
            else x :: go (x :: seen, rest)
    in
      go ([], xs)
    end

  (* ---- Stratification via Tarjan's SCC on IDB dependency graph ---- *)

  fun stratify (idbNames : string list) (rules : 'v rule list) : string list list =
    let
      val n = List.length idbNames
      val nameVec = Vector.fromList idbNames
      fun idOf (s : string) : int option =
        let
          fun go i =
            if i >= n then NONE
            else if Vector.sub (nameVec, i) = s then SOME i
            else go (i + 1)
        in
          go 0
        end
      (* Adjacency: u -> (v, isNeg) meaning predicate u depends on v *)
      val adj = Array.array (n, ([] : (int * bool) list))
      val () =
        List.app (fn r =>
          case idOf (#pred (#head r)) of
            NONE => ()
          | SOME hi =>
              let
                fun addDep (predName, isNeg) =
                  case idOf predName of
                    NONE => ()
                  | SOME bi =>
                      let
                        val cur = Array.sub (adj, hi)
                      in
                        if List.exists (fn (x, neg) => x = bi andalso neg = isNeg) cur then ()
                        else Array.update (adj, hi, (bi, isNeg) :: cur)
                      end
              in
                List.app (fn l => addDep (#pred l, false)) (#pos r);
                List.app (fn l => addDep (#pred l, true)) (#neg r)
              end) rules
      val indexRef = ref 0
      val indices = Array.array (n, ~1)
      val lowlink = Array.array (n, 0)
      val onStack = Array.array (n, false)
      val stackRef = ref ([] : int list)
      val sccsRef = ref ([] : int list list)
      fun strongConnect (v : int) : unit =
        let
          val idx = !indexRef
          val () = indexRef := idx + 1
          val () = Array.update (indices, v, idx)
          val () = Array.update (lowlink, v, idx)
          val () = stackRef := v :: !stackRef
          val () = Array.update (onStack, v, true)
          val () =
            List.app (fn (w, _) =>
              if Array.sub (indices, w) = ~1 then
                (strongConnect w;
                 Array.update (lowlink, v, Int.min (Array.sub (lowlink, v), Array.sub (lowlink, w))))
              else if Array.sub (onStack, w) then
                Array.update (lowlink, v, Int.min (Array.sub (lowlink, v), Array.sub (indices, w)))
              else ()) (Array.sub (adj, v))
          fun popScc acc =
            case !stackRef of
              [] => acc
            | w :: rest =>
                (stackRef := rest;
                 Array.update (onStack, w, false);
                 if w = v then w :: acc else popScc (w :: acc))
        in
          if Array.sub (lowlink, v) = Array.sub (indices, v) then
            sccsRef := popScc [] :: !sccsRef
          else ()
        end
      val () =
        let
          fun go i =
            if i >= n then ()
            else (if Array.sub (indices, i) = ~1 then strongConnect i else (); go (i + 1))
        in
          go 0
        end
      (* Tarjan pushes sink SCCs (no outgoing IDB dependencies) first onto sccsRef,
         so List.rev sccsRef gives dependency-first topological order. *)
      val sccs = List.rev (!sccsRef)
      (* Verify no negative edge inside any SCC *)
      val () =
        List.app (fn scc =>
          List.app (fn u =>
            List.app (fn (w, isNeg) =>
              if isNeg andalso List.exists (fn x => x = w) scc then
                raise StratificationError
                  ("Datalog: negative recursion between "
                   ^ Vector.sub (nameVec, u) ^ " and " ^ Vector.sub (nameVec, w))
              else ()) (Array.sub (adj, u))) scc) sccs
    in
      List.map (List.map (fn i => Vector.sub (nameVec, i))) sccs
    end

  (* ---- Rule Evaluation over TrieRel & Lftj.wcoj ---- *)

  fun literalIsSimple (args : 'v term list) : bool =
    let
      fun go (_, []) = true
        | go (seen, Var v :: rest) =
            if List.exists (fn s => s = v) seen then false
            else go (v :: seen, rest)
        | go (_, _ :: _) = false
    in
      go ([], args)
    end

  (* Prepare a positive literal as either a boolean guard (when 0 distinct Vars)
     or a Lftj.atom over a filtered/projected TrieRel.t *)
  datatype 'v prepared_lit =
      LitBool of bool
    | LitAtom of 'v Lftj.atom

  fun preparePosLit (lit : 'v literal) (rel : 'v TrieRel.t) : 'v prepared_lit =
    let
      val args = #args lit
      val ar = TrieRel.relArity rel
      val () =
        if List.length args <> ar then
          raise DatalogError ("Datalog: arity mismatch on predicate " ^ #pred lit)
        else ()
    in
      if literalIsSimple args then
        LitAtom (Lftj.atom (rel, List.map (fn Var v => v | _ => "") args))
      else if TrieRel.isEmpty rel then
        LitBool false
      else
        let
          val ords = TrieRel.colOrds rel
          val indexed = List.tabulate (ar, fn i => (i, List.nth (args, i)))
          val constChecks =
            List.mapPartial (fn (i, Const c) => SOME (i, c) | _ => NONE) indexed
          (* Group same-named Var columns for equality check *)
          val varGroups =
            let
              fun add (i, v, []) = [(v, [i])]
                | add (i, v, (v', cis) :: rest) =
                    if v = v' then (v', i :: cis) :: rest
                    else (v', cis) :: add (i, v, rest)
            in
              List.foldl (fn ((i, Var v), acc) => add (i, v, acc)
                           | (_, acc) => acc) [] indexed
            end
          val distinctVarCols =
            List.map (fn (v, cis) => (v, hd (List.rev cis))) varGroups
          fun rowOk (r : 'v vector) : bool =
            List.all (fn (i, c) =>
              #compare (Vector.sub (ords, i)) (Vector.sub (r, i), c) = EQUAL) constChecks
            andalso
            List.all (fn (_, cis) =>
              case cis of
                [] => true
              | [_] => true
              | c0 :: cs =>
                  let
                    val cmp = #compare (Vector.sub (ords, c0))
                    val v0 = Vector.sub (r, c0)
                  in
                    List.all (fn c => cmp (v0, Vector.sub (r, c)) = EQUAL) cs
                  end) varGroups
          val rows = List.filter rowOk (TrieRel.toVectors rel)
        in
          case distinctVarCols of
            [] => LitBool (not (List.null rows))
          | _ =>
              let
                val schema =
                  List.map (fn (v, ci) => (v, Vector.sub (ords, ci))) distinctVarCols
                val colIdxs = Vector.fromList (List.map #2 distinctVarCols)
                val m = Vector.length colIdxs
                val projRows =
                  List.map (fn r =>
                    Vector.tabulate (m, fn i => Vector.sub (r, Vector.sub (colIdxs, i)))) rows
              in
                LitAtom (Lftj.atom (TrieRel.fromRows schema projRows, List.map #1 distinctVarCols))
              end
        end
    end

  fun checkNegLit (negLit : 'v literal)
                  (negRel : 'v TrieRel.t)
                  (lookupVar : string -> 'v) : bool =
    let
      val args = #args negLit
      val ar = TrieRel.relArity negRel
      val () =
        if List.length args <> ar then
          raise DatalogError ("Datalog: arity mismatch on negated predicate " ^ #pred negLit)
        else ()
    in
      if TrieRel.isEmpty negRel then true
      else
        let
          val hasWildcard = List.exists (fn Wildcard => true | _ => false) args
        in
          if not hasWildcard then
            let
              val tuple = Vector.fromList (List.map (fn Var v => lookupVar v
                                                      | Const c => c
                                                      | Wildcard => raise DatalogError "unreachable") args)
            in
              not (TrieRel.member (negRel, tuple))
            end
          else
            let
              val indexed = List.tabulate (ar, fn i => (i, List.nth (args, i)))
              val boundPairs =
                List.mapPartial (fn (i, Var v) => SOME (i, lookupVar v)
                                  | (i, Const c) => SOME (i, c)
                                  | (_, Wildcard) => NONE) indexed
              val cols = List.map #1 boundPairs
              val vals = List.map #2 boundPairs
              val matches = TrieRel.lookupPrefix (negRel, cols, vals)
            in
              List.null matches
            end
        end
    end

  datatype ('a, 'b) either = EitherLeft of 'a | EitherRight of 'b

  fun evalSingleRule (r : 'v rule)
                     (posRels : 'v TrieRel.t list)
                     (allRels : (string * 'v TrieRel.t) list)
                     (headSchema : (string * 'v OrdHash.t) list) : 'v TrieRel.t =
    let
      val headArgs = #args (#head r)
      val headAr = List.length headArgs
      val prepared =
        ListPair.map (fn (lit, rel) => preparePosLit lit rel) (#pos r, posRels)
    in
      if List.exists (fn LitBool false => true | _ => false) prepared then
        TrieRel.empty headSchema
      else
        let
          val atoms = List.mapPartial (fn LitAtom a => SOME a | LitBool _ => NONE) prepared
          val negRels =
            List.map (fn nl =>
              case findRel (#pred nl, allRels) of
                SOME nr => (nl, nr)
              | NONE => raise DatalogError ("Datalog: unknown negated predicate " ^ #pred nl)) (#neg r)
          fun buildHeadRow (lookupVar : string -> 'v) : 'v vector =
            Vector.fromList (List.map (fn Var v => lookupVar v
                                        | Const c => c
                                        | Wildcard => raise DatalogError "Datalog: wildcard not allowed in rule head")
                              headArgs)
        in
          case atoms of
            [] =>
              let
                fun noVar v = raise DatalogError ("Datalog: unbound variable in rule: " ^ v)
                val negOk = List.all (fn (nl, nr) => checkNegLit nl nr noVar) negRels
                val fltOk = List.all (fn f => f noVar) (#filters r)
              in
                if negOk andalso fltOk andalso headAr = List.length headSchema then
                  TrieRel.fromRows headSchema [buildHeadRow noVar]
                else
                  TrieRel.empty headSchema
              end
          | _ =>
              let
                val joinVars = Lftj.planVarOrder atoms
                val m = List.length joinVars
                val varVec = Vector.fromList joinVars
                fun idxOf v =
                  let
                    fun go i =
                      if i >= m then NONE
                      else if Vector.sub (varVec, i) = v then SOME i
                      else go (i + 1)
                  in
                    go 0
                  end
                val headPositions =
                  List.map (fn Var v =>
                               (case idxOf v of
                                  SOME i => EitherLeft i
                                | NONE => raise DatalogError ("Datalog: unsafe head variable " ^ v))
                             | Const c => EitherRight c
                             | Wildcard => raise DatalogError "Datalog: wildcard in head") headArgs
                val acc = ref []
                val () =
                  Lftj.wcojFold {vars = joinVars, atoms = atoms} (fn (row, ()) =>
                    let
                      fun lookupVar v =
                        case idxOf v of
                          SOME i => Vector.sub (row, i)
                        | NONE => raise DatalogError ("Datalog: unbound variable " ^ v)
                      val negOk = List.all (fn (nl, nr) => checkNegLit nl nr lookupVar) negRels
                      val fltOk =
                        if negOk then List.all (fn f => f lookupVar) (#filters r)
                        else false
                    in
                      if negOk andalso fltOk then
                        let
                          val outRow =
                            Vector.fromList (List.map (fn EitherLeft i => Vector.sub (row, i)
                                                        | EitherRight c => c) headPositions)
                        in
                          acc := outRow :: !acc
                        end
                      else ()
                    end) ()
              in
                TrieRel.fromRows headSchema (List.rev (!acc))
              end
        end
    end

  fun inferIdbSchemas (prog : 'v program) (allIdbNames : string list)
                      : (string * (string * 'v OrdHash.t) list) list =
    let
      fun findRuleHeadSchema (pred : string, curRels : (string * 'v TrieRel.t) list)
                             : (string * 'v OrdHash.t) list option =
        case List.find (fn (n, _) => n = pred) (#idbSchemas prog) of
          SOME (_, s) => SOME s
        | NONE =>
            case findRel (pred, curRels) of
              SOME r => SOME (ListPair.zip (TrieRel.colNames r,
                                            Vector.foldr (op ::) [] (TrieRel.colOrds r)))
            | NONE =>
                let
                  val rulesForP = List.filter (fn r => #pred (#head r) = pred) (#rules prog)
                  fun inferFromRule (r : 'v rule) : (string * 'v OrdHash.t) list option =
                    let
                      (* Map each positive literal variable to its OrdHash from curRels *)
                      val varOrdPairs = ref []
                      val ok = ref true
                      val () =
                        List.app (fn lit =>
                          case findRel (#pred lit, curRels) of
                            NONE => ok := false
                          | SOME rel =>
                              let
                                val ords = TrieRel.colOrds rel
                                val args = #args lit
                              in
                                if List.length args <> Vector.length ords then ()
                                else
                                  List.app (fn (i, arg) =>
                                    case arg of
                                      Var v => varOrdPairs := (v, Vector.sub (ords, i)) :: !varOrdPairs
                                    | _ => ()) (List.tabulate (List.length args, fn i => (i, List.nth (args, i))))
                              end) (#pos r)
                    in
                      if not (!ok) then NONE
                      else
                        let
                          val headArgs = #args (#head r)
                          fun colOf (i, Var v) =
                                (case List.find (fn (vn, _) => vn = v) (!varOrdPairs) of
                                   SOME (_, oh) => SOME ("c" ^ Int.toString i, oh)
                                 | NONE => NONE)
                            | colOf _ = NONE
                          val cols = List.mapPartial colOf
                            (List.tabulate (List.length headArgs, fn i => (i, List.nth (headArgs, i))))
                        in
                          if List.length cols = List.length headArgs then SOME cols else NONE
                        end
                    end
                  fun tryRules [] = NONE
                    | tryRules (r :: rs) =
                        case inferFromRule r of
                          SOME s => SOME s
                        | NONE => tryRules rs
                in
                  tryRules rulesForP
                end
      fun loop (pending : string list, schemas : (string * (string * 'v OrdHash.t) list) list,
                dummyRels : (string * 'v TrieRel.t) list, fuel : int) =
        if List.null pending orelse fuel <= 0 then schemas
        else
          let
            val (resolved, stillPending, sch', rels') =
              List.foldl (fn (p, (res, pend, sc, dr)) =>
                case findRuleHeadSchema (p, dr) of
                  SOME s => (p :: res, pend, (p, s) :: sc, (p, TrieRel.empty s) :: dr)
                | NONE => (res, p :: pend, sc, dr))
                ([], [], schemas, dummyRels) pending
          in
            if List.null resolved then
              raise DatalogError ("Datalog: cannot infer schema for IDB predicate(s): "
                                  ^ String.concatWith ", " stillPending)
            else
              loop (List.rev stillPending, sch', rels', fuel - 1)
          end
      val initSchemas = #idbSchemas prog
      val initDummy =
        #edbs prog @ List.map (fn (p, s) => (p, TrieRel.empty s)) initSchemas
      val pending =
        List.filter (fn p => not (List.exists (fn (q, _) => q = p) initSchemas)) allIdbNames
    in
      loop (pending, initSchemas, initDummy, List.length allIdbNames + 2)
    end

  fun evalWithMode (semiNaive : bool) (prog : 'v program) : 'v eval_result =
    let
      val ruleHeads = dedupStrings (List.map (fn r => #pred (#head r)) (#rules prog))
      val idbNames = dedupStrings (ruleHeads @ List.map #1 (#idbSchemas prog))
      val schemas = inferIdbSchemas prog idbNames
      fun schemaOf p =
        case List.find (fn (n, _) => n = p) schemas of
          SOME (_, s) => s
        | NONE => raise DatalogError ("Datalog: missing schema for " ^ p)
      val initRels =
        List.foldl (fn (p, acc) =>
          case findRel (p, acc) of
            SOME _ => acc
          | NONE => (p, TrieRel.empty (schemaOf p)) :: acc) (#edbs prog) idbNames
      val strata = stratify idbNames (#rules prog)
      val totalIters = ref 0
      val totalRuleEvals = ref 0
      fun getRel (p, rels) =
        case findRel (p, rels) of
          SOME r => r
        | NONE => raise DatalogError ("Datalog: unknown predicate " ^ p)
      fun evalStratum (scc : string list, curRels : (string * 'v TrieRel.t) list)
                      : (string * 'v TrieRel.t) list =
        let
          val sccRules =
            List.filter (fn r => List.exists (fn p => p = #pred (#head r)) scc) (#rules prog)
          val isRecursive =
            List.exists (fn r =>
              List.exists (fn lit =>
                List.exists (fn p => p = #pred lit) scc) (#pos r)) sccRules
        in
          if not isRecursive then
            let
              val () = totalIters := !totalIters + 1
              val nextRels = ref curRels
              val () =
                List.app (fn r =>
                  let
                    val hp = #pred (#head r)
                    val posRs = List.map (fn l => getRel (#pred l, curRels)) (#pos r)
                    val derived = evalSingleRule r posRs curRels (schemaOf hp)
                    val () = totalRuleEvals := !totalRuleEvals + 1
                    val merged = TrieRel.union (getRel (hp, !nextRels), derived)
                  in
                    nextRels := setRel (hp, merged, !nextRels)
                  end) sccRules
            in
              !nextRels
            end
          else if not semiNaive then
            (* Naive fixpoint *)
            let
              fun loopNaive rels =
                let
                  val () = totalIters := !totalIters + 1
                  val nextRels = ref rels
                  val changed = ref false
                  val () =
                    List.app (fn r =>
                      let
                        val hp = #pred (#head r)
                        val posRs = List.map (fn l => getRel (#pred l, rels)) (#pos r)
                        val derived = evalSingleRule r posRs rels (schemaOf hp)
                        val () = totalRuleEvals := !totalRuleEvals + 1
                        val prev = getRel (hp, !nextRels)
                        val merged = TrieRel.union (prev, derived)
                      in
                        if TrieRel.size merged > TrieRel.size prev then changed := true else ();
                        nextRels := setRel (hp, merged, !nextRels)
                      end) sccRules
                in
                  if !changed then loopNaive (!nextRels) else !nextRels
                end
            in
              loopNaive curRels
            end
          else
            (* Semi-naive fixpoint *)
            let
              val () = totalIters := !totalIters + 1
              val initDerived = ref curRels
              val deltas0 = ref (List.map (fn p => (p, TrieRel.empty (schemaOf p))) scc)
              val () =
                List.app (fn r =>
                  let
                    val hp = #pred (#head r)
                    val posRs = List.map (fn l => getRel (#pred l, curRels)) (#pos r)
                    val derived = evalSingleRule r posRs curRels (schemaOf hp)
                    val () = totalRuleEvals := !totalRuleEvals + 1
                    val prev = getRel (hp, !initDerived)
                    val diffNew = TrieRel.diff (derived, prev)
                  in
                    initDerived := setRel (hp, TrieRel.union (prev, diffNew), !initDerived);
                    deltas0 := setRel (hp, TrieRel.union (getRel (hp, !deltas0), diffNew), !deltas0)
                  end) sccRules
              fun loopSemi (rels, deltas) =
                if List.all (fn (_, d) => TrieRel.isEmpty d) deltas then rels
                else
                  let
                    val () = totalIters := !totalIters + 1
                    val accumNew = ref (List.map (fn p => (p, TrieRel.empty (schemaOf p))) scc)
                    val () =
                      List.app (fn r =>
                        let
                          val hp = #pred (#head r)
                          val posLits = #pos r
                          val k = List.length posLits
                          fun evalSlot i =
                            if i >= k then ()
                            else
                              let
                                val litI = List.nth (posLits, i)
                                val predI = #pred litI
                              in
                                if List.exists (fn p => p = predI) scc then
                                  let
                                    val dRel = getRel (predI, deltas)
                                  in
                                    if TrieRel.isEmpty dRel then ()
                                    else
                                      let
                                        val posRs =
                                          List.tabulate (k, fn j =>
                                            if j = i then dRel
                                            else getRel (#pred (List.nth (posLits, j)), rels))
                                        val derived = evalSingleRule r posRs rels (schemaOf hp)
                                        val () = totalRuleEvals := !totalRuleEvals + 1
                                      in
                                        accumNew := setRel (hp, TrieRel.union (getRel (hp, !accumNew), derived), !accumNew)
                                      end
                                  end
                                else ();
                                evalSlot (i + 1)
                              end
                        in
                          evalSlot 0
                        end) sccRules
                    val nextRels = ref rels
                    val nextDeltas = ref []
                    val () =
                      List.app (fn p =>
                        let
                          val prev = getRel (p, !nextRels)
                          val cand = getRel (p, !accumNew)
                          val d = TrieRel.diff (cand, prev)
                        in
                          nextRels := setRel (p, TrieRel.union (prev, d), !nextRels);
                          nextDeltas := (p, d) :: !nextDeltas
                        end) scc
                  in
                    loopSemi (!nextRels, !nextDeltas)
                  end
            in
              loopSemi (!initDerived, !deltas0)
            end
        end
      val finalRels = List.foldl evalStratum initRels strata
    in
      {relations = finalRels,
       stats = {strata = List.length strata,
                iterations = !totalIters,
                ruleEvals = !totalRuleEvals}}
    end

  fun evalSemiNaive (prog : 'v program) : 'v eval_result = evalWithMode true prog
  fun evalNaive (prog : 'v program) : 'v eval_result = evalWithMode false prog
  fun eval (prog : 'v program) : 'v eval_result = evalWithMode true prog

  fun lookupResult (name : string) (res : 'v eval_result) : 'v TrieRel.t =
    case findRel (name, #relations res) of
      SOME r => r
    | NONE => raise DatalogError ("Datalog: predicate not found in result: " ^ name)
end
