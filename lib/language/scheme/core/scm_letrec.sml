(* Waddell-Sarkar-Dybvig (2005) `letrec*` / `letrec` fixer
   (docs/plans/language/scheme.md, M6).

   Partitions `LetrecStar` bindings into `Unreferenced`, `Simple`, `Lambda`,
   and `Complex`, dropping pure unreferenced bindings, converting non-recursive
   bindings to `Let`, grouping mutually recursive `Lam`s into pure `LetrecStar`
   SCCs, and guarding premature reads/writes of `Complex` bindings with
   `$uninit` and `$check-init`.

   Area: Languages *)
signature SCM_LETREC =
sig
  (* Binding classification produced by Waddell-Sarkar-Dybvig analysis. *)
  datatype binding_class =
      Unreferenced
    | Simple
    | Lambda
    | Complex

  (* `classify (bindings, body)` returns the classification of each binding in
     `LetrecStar (bindings, body)` in declaration order. *)
  val classify : (int * ScmCore.core_exp) list * ScmCore.core_exp -> (int * binding_class) list

  (* `fixLetrecStar (bindings, body)` lowers a single `letrec*` form after
     assuming subexpressions are already fixed. *)
  val fixLetrecStar : (int * ScmCore.core_exp) list * ScmCore.core_exp -> ScmCore.core_exp

  (* `fixLetrec (bindings, body)` lowers a `letrec` form using the same
     partitioning and `<uninitialized>` checks. *)
  val fixLetrec : (int * ScmCore.core_exp) list * ScmCore.core_exp -> ScmCore.core_exp

  (* `fixExp e` recursively fixes every `LetrecStar` in `e`. *)
  val fixExp : ScmCore.core_exp -> ScmCore.core_exp

  (* `fixProgram p` fixes every `LetrecStar` in `p`. *)
  val fixProgram : ScmCore.program -> ScmCore.program
end

(* Implements: SCM_LETREC *)
structure ScmLetrec :> SCM_LETREC =
struct
  structure C = ScmCore

  datatype binding_class =
      Unreferenced
    | Simple
    | Lambda
    | Complex

  (* Returns `true` iff evaluating `e` directly (not inside a `Lam` body) can
     invoke an arbitrary closure or capture a continuation. *)
  fun canInvokeClosure (e : C.core_exp) : bool =
    case e of
      C.Lit _ => false
    | C.Var _ => false
    | C.Global _ => false
    | C.SetVar (_, rhs) => canInvokeClosure rhs
    | C.SetGlobal (_, _, rhs) => canInvokeClosure rhs
    | C.Lam _ => false
    | C.App _ => true
    | C.If (c, t, f) => canInvokeClosure c orelse canInvokeClosure t orelse canInvokeClosure f
    | C.Begin es => List.exists canInvokeClosure es
    | C.Let (bs, body) =>
        List.exists (fn (_, rhs) => canInvokeClosure rhs) bs orelse canInvokeClosure body
    | C.LetrecStar (bs, body) =>
        List.exists (fn (_, rhs) => canInvokeClosure rhs) bs orelse canInvokeClosure body
    | C.PrimOp (nm, args, _) =>
        nm = "apply" orelse nm = "$apply" orelse List.exists canInvokeClosure args
    | C.CallCC _ => true
    | C.Values es => List.exists canInvokeClosure es
    | C.CallWithValues _ => true
    | C.DynamicWind _ => true
    | C.WithExnHandler _ => true
    | C.Raise _ => true
    | C.RaiseContinuable _ => true

  (* Returns `true` iff evaluating `e` has no observable side effects, no
     mutations, no exceptions, and no closure calls. *)
  fun isPureExp (e : C.core_exp) : bool =
    case e of
      C.Lit _ => true
    | C.Var _ => true
    | C.Global _ => false (* global might be uninitialized or mutated later *)
    | C.SetVar _ => false
    | C.SetGlobal _ => false
    | C.Lam _ => true
    | C.App _ => false
    | C.If (c, t, f) => isPureExp c andalso isPureExp t andalso isPureExp f
    | C.Begin es => List.all isPureExp es
    | C.Let (bs, body) =>
        List.all (fn (_, rhs) => isPureExp rhs) bs andalso isPureExp body
    | C.LetrecStar (bs, body) =>
        List.all (fn (_, rhs) => isPureExp rhs) bs andalso isPureExp body
    | C.PrimOp (nm, args, _) =>
        C.isTotalPrimOp nm andalso List.all isPureExp args
    | C.CallCC _ => false
    | C.Values es => List.all isPureExp es
    | C.CallWithValues _ => false
    | C.DynamicWind _ => false
    | C.WithExnHandler _ => false
    | C.Raise _ => false
    | C.RaiseContinuable _ => false

  (* Free variables of `e` occurring outside any `Lam` body (eagerly read). *)
  fun directFreeVars (e : C.core_exp) : IntSet.set =
    let
      fun removeAll (s, xs) = List.foldl (fn (x, acc) => IntSet.delete (acc, x)) s xs
      fun unionList ss = List.foldl IntSet.union IntSet.empty ss
    in
      case e of
        C.Lit _ => IntSet.empty
      | C.Var v => IntSet.singleton v
      | C.Global _ => IntSet.empty
      | C.SetVar (v, rhs) => IntSet.add (directFreeVars rhs, v)
      | C.SetGlobal (_, _, rhs) => directFreeVars rhs
      | C.Lam _ => IntSet.empty
      | C.App (f, args, _) =>
          IntSet.union (directFreeVars f, unionList (List.map directFreeVars args))
      | C.If (c, t, f) =>
          IntSet.union (directFreeVars c, IntSet.union (directFreeVars t, directFreeVars f))
      | C.Begin es => unionList (List.map directFreeVars es)
      | C.Let (bs, body) =>
          let
            val rhs = unionList (List.map (fn (_, r) => directFreeVars r) bs)
            val bound = List.map #1 bs
          in
            IntSet.union (rhs, removeAll (directFreeVars body, bound))
          end
      | C.LetrecStar (bs, body) =>
          let
            val bound = List.map #1 bs
            val all = unionList (directFreeVars body :: List.map (fn (_, r) => directFreeVars r) bs)
          in
            removeAll (all, bound)
          end
      | C.PrimOp (_, args, _) => unionList (List.map directFreeVars args)
      | C.CallCC (f, _) => directFreeVars f
      | C.Values es => unionList (List.map directFreeVars es)
      | C.CallWithValues (p, c, _) => IntSet.union (directFreeVars p, directFreeVars c)
      | C.DynamicWind (b, t, a, _) =>
          IntSet.union (directFreeVars b, IntSet.union (directFreeVars t, directFreeVars a))
      | C.WithExnHandler (h, t, _) => IntSet.union (directFreeVars h, directFreeVars t)
      | C.Raise (ex, _) => directFreeVars ex
      | C.RaiseContinuable (ex, _) => directFreeVars ex
    end

  fun isLam (C.Lam _) = true
    | isLam _ = false

  fun analyze (ordered : bool, bindings : (int * C.core_exp) list, body : C.core_exp) =
    let
      val n = List.length bindings
      val vars = Vector.fromList (List.map #1 bindings)
      val rhss = Vector.fromList (List.map #2 bindings)

      val varToIdx : int IntMap.map =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, IntMap.insert (acc, Vector.sub (vars, i), i))
        in
          loop (0, IntMap.empty)
        end

      fun filterV (s : IntSet.set) : IntSet.set =
        IntSet.filter (fn v => IntMap.member (varToIdx, v)) s

      val fvAll = Vector.tabulate (n, fn i => filterV (C.freeVars (Vector.sub (rhss, i))))
      val fvDir = Vector.tabulate (n, fn i => filterV (directFreeVars (Vector.sub (rhss, i))))
      val avAll = Vector.tabulate (n, fn i => filterV (C.assignedVars (Vector.sub (rhss, i))))
      val pureArr = Vector.tabulate (n, fn i => isPureExp (Vector.sub (rhss, i)))
      val callArr = Vector.tabulate (n, fn i => canInvokeClosure (Vector.sub (rhss, i)))
      val lamArr = Vector.tabulate (n, fn i => isLam (Vector.sub (rhss, i)))

      val fvBody = filterV (C.freeVars body)
      val avBody = filterV (C.assignedVars body)

      val avTotal =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, IntSet.union (acc, Vector.sub (avAll, i)))
        in
          loop (0, avBody)
        end

      (* Step 1: fixed-point unreferenced detection (only pure bindings can be
         dropped without running their rhs). *)
      val cls = Array.array (n, Simple)

      fun findUnreferenced () =
        let
          val changed = ref true
          fun isLive i =
            Array.sub (cls, i) <> Unreferenced orelse not (Vector.sub (pureArr, i))
          fun computeLiveSet () =
            let
              fun loop (i, acc) =
                if i >= n then acc
                else if isLive i then
                  loop (i + 1, IntSet.union (acc, IntSet.union (Vector.sub (fvAll, i), Vector.sub (avAll, i))))
                else
                  loop (i + 1, acc)
            in
              loop (0, IntSet.union (fvBody, avBody))
            end
        in
          while !changed do (
            changed := false;
            let
              val live = computeLiveSet ()
              fun loop i =
                if i >= n then ()
                else (
                  if Array.sub (cls, i) <> Unreferenced andalso not (IntSet.member (live, Vector.sub (vars, i))) then (
                    Array.update (cls, i, Unreferenced);
                    changed := true
                  ) else ();
                  loop (i + 1)
                )
            in
              loop 0
            end
          )
        end

      val () = findUnreferenced ()

      (* Step 2: initial Complex / Lambda / Simple assignment *)
      val () =
        let
          fun loop i =
            if i >= n then ()
            else (
              if Array.sub (cls, i) = Unreferenced then ()
              else if IntSet.member (avTotal, Vector.sub (vars, i)) then
                Array.update (cls, i, Complex)
              else if Vector.sub (lamArr, i) then
                Array.update (cls, i, Lambda)
              else
                Array.update (cls, i, Simple);
              loop (i + 1)
            )
        in
          loop 0
        end

      (* Step 3: promote any Simple binding that can be observed uninitialized
         or participates in a non-Lambda cycle / effect-ordering cycle. *)
      val () =
        let
          fun run () =
            let
              val changed = ref true
              fun step () =
                if not (!changed) then ()
                else (
                  changed := false;
                  let
                    fun promote i =
                      if Array.sub (cls, i) = Simple then (
                        Array.update (cls, i, Complex);
                        changed := true
                      ) else ()

                    fun checkDirect i =
                      IntSet.app (fn v =>
                        case IntMap.find (varToIdx, v) of
                          SOME j =>
                            if (not ordered andalso j <> i) orelse j >= i then promote j else ()
                        | NONE => ()
                      ) (Vector.sub (fvDir, i))

                    fun reachableFrom i =
                      let
                        val visited = Array.array (n, false)
                        fun dfs j =
                          if Array.sub (visited, j) then ()
                          else (
                            Array.update (visited, j, true);
                            IntSet.app (fn v =>
                              case IntMap.find (varToIdx, v) of
                                SOME k => dfs k
                              | NONE => ()
                            ) (Vector.sub (fvAll, j))
                          )
                      in
                        IntSet.app (fn v =>
                          case IntMap.find (varToIdx, v) of
                            SOME k => dfs k
                          | NONE => ()
                        ) (Vector.sub (fvAll, i));
                        let
                          fun loop j =
                            if j >= n then ()
                            else (
                              if Array.sub (visited, j) andalso (not ordered orelse j >= i) then
                                promote j
                              else ();
                              loop (j + 1)
                            )
                        in
                          loop 0
                        end
                      end

                    val impureIndices =
                      let
                        fun loop (i, acc) =
                          if i >= n then List.rev acc
                          else if (Array.sub (cls, i) = Unreferenced andalso not (Vector.sub (pureArr, i)))
                                  orelse (Array.sub (cls, i) = Simple andalso not (Vector.sub (pureArr, i)))
                                  orelse Array.sub (cls, i) = Complex
                          then loop (i + 1, i :: acc)
                          else loop (i + 1, acc)
                      in
                        loop (0, [])
                      end

                    fun prevImpureEdge i =
                      let
                        fun findPrev ([], _) = NONE
                          | findPrev (x :: xs, prev) =
                              if x = i then prev else findPrev (xs, SOME x)
                      in
                        findPrev (impureIndices, NONE)
                      end

                    fun neighbors i =
                      if Array.sub (cls, i) = Complex then []
                      else if Array.sub (cls, i) = Unreferenced andalso Vector.sub (pureArr, i) then []
                      else
                        let
                          val dataDeps =
                            IntSet.foldl (fn (v, acc) =>
                              case IntMap.find (varToIdx, v) of
                                SOME j =>
                                  if Array.sub (cls, j) = Complex then acc
                                  else if Array.sub (cls, j) = Unreferenced andalso Vector.sub (pureArr, j) then acc
                                  else j :: acc
                              | NONE => acc
                            ) [] (Vector.sub (fvAll, i))
                          val ordDeps =
                            case prevImpureEdge i of
                              SOME prev => [prev]
                            | NONE => []
                        in
                          dataDeps @ ordDeps
                        end

                    val (_, compOf) = Graph.sccInt (n, neighbors)
                    val compCounts = Array.array (n, 0)
                    val () =
                      let
                        fun loop i =
                          if i >= n then ()
                          else (
                            let val c = Array.sub (compOf, i) in
                              Array.update (compCounts, c, Array.sub (compCounts, c) + 1)
                            end;
                            loop (i + 1)
                          )
                      in
                        loop 0
                      end
                    fun hasSelfLoop i = List.exists (fn j => j = i) (neighbors i)

                    fun loopPass i =
                      if i >= n then ()
                      else (
                        if Array.sub (cls, i) <> Unreferenced orelse not (Vector.sub (pureArr, i)) then (
                          checkDirect i;
                          if Vector.sub (callArr, i) then reachableFrom i else ()
                        ) else ();
                        if Array.sub (cls, i) = Simple then
                          let val c = Array.sub (compOf, i) in
                            if Array.sub (compCounts, c) > 1 orelse hasSelfLoop i then
                              promote i
                            else ()
                          end
                        else ();
                        loopPass (i + 1)
                      )
                  in
                    loopPass 0;
                    step ()
                  end
                )
            in
              step ()
            end
        in
          run ()
        end

      val classes = Vector.tabulate (n, fn i => Array.sub (cls, i))
    in
      {vars = vars, rhss = rhss, fvAll = fvAll, pureArr = pureArr, classes = classes}
    end

  fun classify (bindings : (int * C.core_exp) list, body : C.core_exp) : (int * binding_class) list =
    let
      val {vars, classes, ...} = analyze (true, bindings, body)
    in
      List.tabulate (Vector.length vars, fn i => (Vector.sub (vars, i), Vector.sub (classes, i)))
    end

  (* Wrap reads (and premature assignments) of uninitialized `Complex` variables
     with `PrimOp ("$check-init", [Var c, Lit (CSym ...)], noSpan)`. *)
  fun guardUninit (unguarded : IntSet.set) (e : C.core_exp) : C.core_exp =
    if IntSet.isEmpty unguarded then e
    else
      case e of
        C.Lit _ => e
      | C.Var v =>
          if IntSet.member (unguarded, v) then
            C.PrimOp ("$check-init", [C.Var v, C.Lit (C.CSym ("v" ^ Int.toString v))], C.noSpan)
          else e
      | C.Global _ => e
      | C.SetVar (v, rhs) =>
          let
            val rhs' = guardUninit unguarded rhs
          in
            if IntSet.member (unguarded, v) then
              C.Begin [
                C.PrimOp ("$check-init", [C.Var v, C.Lit (C.CSym ("v" ^ Int.toString v))], C.noSpan),
                C.SetVar (v, rhs')
              ]
            else
              C.SetVar (v, rhs')
          end
      | C.SetGlobal (l, s, rhs) => C.SetGlobal (l, s, guardUninit unguarded rhs)
      | C.Lam {id, name, clauses, span} =>
          C.Lam {
            id = id,
            name = name,
            clauses = List.map (fn (a, ps, b) =>
              let
                val ug' = List.foldl (fn (p, s) => IntSet.delete (s, p)) unguarded ps
              in
                (a, ps, guardUninit ug' b)
              end) clauses,
            span = span
          }
      | C.Let (bs, b) =>
          let
            val bs' = List.map (fn (v, rhs) => (v, guardUninit unguarded rhs)) bs
            val ug' = List.foldl (fn ((v, _), s) => IntSet.delete (s, v)) unguarded bs
          in
            C.Let (bs', guardUninit ug' b)
          end
      | C.LetrecStar (bs, b) =>
          let
            val ug' = List.foldl (fn ((v, _), s) => IntSet.delete (s, v)) unguarded bs
          in
            C.LetrecStar (List.map (fn (v, rhs) => (v, guardUninit ug' rhs)) bs,
                          guardUninit ug' b)
          end
      | _ => C.mapChildren (guardUninit unguarded) e

  fun mkBegin [] = C.Lit C.CVoid
    | mkBegin [e] = e
    | mkBegin es =
        let
          fun flatten [] = []
            | flatten (C.Begin xs :: rest) = flatten xs @ flatten rest
            | flatten (x :: rest) = x :: flatten rest
        in
          case flatten es of
            [] => C.Lit C.CVoid
          | [x] => x
          | xs => C.Begin xs
        end

  fun emitFixed (ordered : bool, bindings : (int * C.core_exp) list, body : C.core_exp) : C.core_exp =
    if null bindings then body
    else
      let
        val n = List.length bindings
        val {vars, rhss, fvAll, pureArr, classes} = analyze (ordered, bindings, body)

        val complexIndices =
          let
            fun loop (i, acc) =
              if i >= n then List.rev acc
              else if Vector.sub (classes, i) = Complex then loop (i + 1, i :: acc)
              else loop (i + 1, acc)
          in
            loop (0, [])
          end

        val complexSet =
          List.foldl (fn (i, s) => IntSet.add (s, Vector.sub (vars, i))) IntSet.empty complexIndices

        (* Compute Lambda SCCs in topological dependency order (dependencies first). *)
        val lamIndices =
          let
            fun loop (i, acc) =
              if i >= n then List.rev acc
              else if Vector.sub (classes, i) = Lambda then loop (i + 1, i :: acc)
              else loop (i + 1, acc)
          in
            loop (0, [])
          end

        val varToIdx =
          let
            fun loop (i, m) =
              if i >= n then m
              else loop (i + 1, IntMap.insert (m, Vector.sub (vars, i), i))
          in
            loop (0, IntMap.empty)
          end

        (* For each Lambda binding, find Simple bindings it depends on *)
        val lamSimpleDeps = Vector.tabulate (n, fn i =>
          if Vector.sub (classes, i) <> Lambda then IntSet.empty
          else
            IntSet.foldl (fn (v, s) =>
              case IntMap.find (varToIdx, v) of
                SOME j => if Vector.sub (classes, j) = Simple then IntSet.add (s, j) else s
              | NONE => s
            ) IntSet.empty (Vector.sub (fvAll, i))
        )

        (* SCCs over Lambda bindings alone; Graph.sccs returns reverse topological order
           (if u -> v crosses components, v comes BEFORE u? Wait: Graph.sccs says:
           "strongly connected components in reverse topological order" i.e. sinks first!
           Let's verify: if u calls v, u depends on v, u -> v, sinks (callees) come first!). *)
        val lamSccs : int list list =
          if null lamIndices then []
          else
            let
              fun lamNeighbors i =
                IntSet.foldl (fn (v, acc) =>
                  case IntMap.find (varToIdx, v) of
                    SOME j => if Vector.sub (classes, j) = Lambda then j :: acc else acc
                  | NONE => acc
                ) [] (Vector.sub (fvAll, i))
            in
              Graph.sccs Int.compare (lamIndices, lamNeighbors)
            end

        (* Each Lambda SCC waits until all Simple indices in its transitive deps are bound *)
        val sccDeps : (int list * IntSet.set) list =
          let
            (* Propagate Simple deps across Lambda edges *)
            val fullSimpleDeps = Array.array (n, IntSet.empty)
            val () = List.app (fn i => Array.update (fullSimpleDeps, i, Vector.sub (lamSimpleDeps, i))) lamIndices
            val changed = ref true
            val () =
              while !changed do (
                changed := false;
                List.app (fn i =>
                  IntSet.app (fn v =>
                    case IntMap.find (varToIdx, v) of
                      SOME j =>
                        if Vector.sub (classes, j) = Lambda then
                          let
                            val cur = Array.sub (fullSimpleDeps, i)
                            val merged = IntSet.union (cur, Array.sub (fullSimpleDeps, j))
                          in
                            if IntSet.numItems merged > IntSet.numItems cur then (
                              Array.update (fullSimpleDeps, i, merged);
                              changed := true
                            ) else ()
                          end
                        else ()
                    | NONE => ()
                  ) (Vector.sub (fvAll, i))
                ) lamIndices
              )
          in
            List.map (fn scc =>
              let
                val deps = List.foldl (fn (i, s) => IntSet.union (s, Array.sub (fullSimpleDeps, i)))
                                      IntSet.empty scc
              in
                (scc, deps)
              end) lamSccs
          end

        (* Guard reads of Complex vars not yet definitely initialized *)
        fun guardAt (unguarded : IntSet.set, i : int) : C.core_exp =
          guardUninit unguarded (Vector.sub (rhss, i))

        (* Build inner expression starting from step `i` with `boundSimple` and `unguarded` *)
        fun emitReadyLams (boundSimple : IntSet.set, emittedSccs : bool array, unguarded : IntSet.set, mkCont : unit -> C.core_exp) : C.core_exp =
          let
            fun loop ([], _) = mkCont ()
              | loop ((scc, deps) :: rest, idx) =
                  if not (Array.sub (emittedSccs, idx)) andalso IntSet.isSubset (deps, boundSimple) then (
                    Array.update (emittedSccs, idx, true);
                    let
                      val lamBindings =
                        List.map (fn k => (Vector.sub (vars, k), guardAt (unguarded, k))) scc
                      val inner = loop (rest, idx + 1)
                    in
                      C.LetrecStar (lamBindings, inner)
                    end
                  ) else
                    loop (rest, idx + 1)
          in
            loop (sccDeps, 0)
          end

        val emittedSccs = Array.array (List.length sccDeps, false)

        fun buildSeq (i : int, boundSimple : IntSet.set, unguarded : IntSet.set) : C.core_exp =
          if i >= n then
            emitReadyLams (boundSimple, emittedSccs, unguarded, fn () => body)
          else
            let
              val c = Vector.sub (classes, i)
              val v = Vector.sub (vars, i)
              val pure = Vector.sub (pureArr, i)
            in
              case c of
                Unreferenced =>
                  if pure then
                    buildSeq (i + 1, boundSimple, unguarded)
                  else
                    mkBegin [guardAt (unguarded, i), buildSeq (i + 1, boundSimple, unguarded)]
              | Lambda =>
                  (* Emitted as part of its SCC as soon as Simple deps are bound *)
                  buildSeq (i + 1, boundSimple, unguarded)
              | Simple =>
                  let
                    val rhs' = guardAt (unguarded, i)
                    val bound' = IntSet.add (boundSimple, i)
                    val inner = emitReadyLams (bound', emittedSccs, unguarded,
                                               fn () => buildSeq (i + 1, bound', unguarded))
                  in
                    C.Let ([(v, rhs')], inner)
                  end
              | Complex =>
                  let
                    val rhs' = guardAt (unguarded, i)
                    val unguarded' = IntSet.delete (unguarded, v)
                    val rest = buildSeq (i + 1, boundSimple, unguarded')
                  in
                    mkBegin [C.SetVar (v, rhs'), rest]
                  end
            end

        val innerInit =
          emitReadyLams (IntSet.empty, emittedSccs, complexSet,
                         fn () => buildSeq (0, IntSet.empty, complexSet))
      in
        if null complexIndices then innerInit
        else
          let
            val allocs =
              List.map (fn i => (Vector.sub (vars, i), C.PrimOp ("$uninit", [], C.noSpan)))
                       complexIndices
          in
            C.Let (allocs, innerInit)
          end
      end

  fun fixLetrecStar (bindings, body) = emitFixed (true, bindings, body)

  fun fixLetrec (bindings, body) = emitFixed (false, bindings, body)

  fun fixExp (e : C.core_exp) : C.core_exp =
    case e of
      C.LetrecStar (bs, body) =>
        let
          val bs' = List.map (fn (v, rhs) => (v, fixExp rhs)) bs
          val body' = fixExp body
        in
          fixLetrecStar (bs', body')
        end
    | _ => C.mapChildren fixExp e

  fun fixProgram ({globals, init} : C.program) : C.program =
    {globals = globals, init = fixExp init}
end
