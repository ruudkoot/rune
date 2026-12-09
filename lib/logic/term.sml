(* Binder-free many-sorted first-order terms, positions, equations, and
   persistent simultaneous substitutions with DoS depth/node guards
   (docs/plans/lib/logic.md, M1). *)

(* Implements: TERM *)
structure Term :> TERM =
struct
  type var = {name : string, index : int, sort : Signature.sort_id}

  datatype t =
      Var of var
    | App of Signature.symbol_id * t list

  type equation = t * t
  type pos = int list

  val maxTermDepth : int = 512
  val maxTermNodes : int = 200000

  (* ---- Internal Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      Empty
    | Node of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight Empty = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun avlMk (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      Node (1 + (if hl >= hr then hl else hr), l, k, v, r)
    end

  fun avlBalance (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, ll, lk, lv, lr) =>
             if avlHeight ll >= avlHeight lr then
               avlMk (ll, lk, lv, avlMk (lr, k, v, r))
             else
               (case lr of
                  Node (_, lrl, lrk, lrv, lrr) =>
                    avlMk (avlMk (ll, lk, lv, lrl), lrk, lrv, avlMk (lrr, k, v, r))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rl, rk, rv, rr) =>
             if avlHeight rr >= avlHeight rl then
               avlMk (avlMk (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  Node (_, rll, rlk, rlv, rlr) =>
                    avlMk (avlMk (l, k, v, rll), rlk, rlv, avlMk (rlr, rk, rv, rr))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else
        avlMk (l, k, v, r)
    end

  fun avlLookup (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : 'v option =
    case tree of
      Empty => NONE
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlLookup cmp (l, key)
         | GREATER => avlLookup cmp (r, key)
         | EQUAL => SOME v)

  fun avlInsert (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case tree of
      Empty => Node (1, Empty, key, value, Empty)
    | Node (h, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value))
         | EQUAL => Node (h, l, key, value, r))

  fun avlFoldr (f : 'k * 'v * 'a -> 'a) (acc : 'a) (tree : ('k, 'v) avl) : 'a =
    case tree of
      Empty => acc
    | Node (_, l, k, v, r) =>
        let
          val accR = avlFoldr f acc r
          val accM = f (k, v, accR)
        in
          avlFoldr f accM l
        end

  type subst = (var, t) avl

  (* ---- Constructors, Ordering & Structural Equality ---- *)

  fun mkVar (name : string, sort : Signature.sort_id) : var =
    {name = name, index = 0, sort = sort}

  fun mkConst (sym : Signature.symbol_id) : t =
    App (sym, [])

  fun compareVar (a : var, b : var) : order =
    case String.compare (#name a, #name b) of
      EQUAL =>
        (case Int.compare (#index a, #index b) of
           EQUAL => Signature.compareSort (#sort a, #sort b)
         | ord => ord)
    | ord => ord

  fun equalVar (a : var, b : var) : bool =
    #index a = #index b andalso #sort a = #sort b andalso #name a = #name b

  fun compareList ([], []) = EQUAL
    | compareList ([], _ :: _) = LESS
    | compareList (_ :: _, []) = GREATER
    | compareList (x :: xs, y :: ys) =
        (case compare (x, y) of
           EQUAL => compareList (xs, ys)
         | ord => ord)

  and compare (Var v1, Var v2) = compareVar (v1, v2)
    | compare (Var _, App _) = LESS
    | compare (App _, Var _) = GREATER
    | compare (App (f1, args1), App (f2, args2)) =
        (case Signature.compareSymbol (f1, f2) of
           EQUAL => compareList (args1, args2)
         | ord => ord)

  fun equalList ([], []) = true
    | equalList (x :: xs, y :: ys) = equal (x, y) andalso equalList (xs, ys)
    | equalList _ = false

  and equal (Var v1, Var v2) = equalVar (v1, v2)
    | equal (App (f1, args1), App (f2, args2)) =
        f1 = f2 andalso equalList (args1, args2)
    | equal _ = false

  (* ---- Bomb-Safe Sort Checking & Validation ---- *)

  fun sameLength ([], []) = true
    | sameLength (_ :: xs, _ :: ys) = sameLength (xs, ys)
    | sameLength _ = false

  fun sortOf (sig0 : Signature.t, tm : t) : Signature.sort_id =
    let
      val nodes : int ref = ref 0
      fun check (curDepth : int, node : t) : Signature.sort_id =
        let
          val n = !nodes + 1
          val () =
            if n > maxTermNodes then
              raise Signature.LogicError "Term.sortOf: maximum term node count exceeded"
            else
              nodes := n
          val () =
            if curDepth > maxTermDepth then
              raise Signature.LogicError "Term.sortOf: maximum term depth exceeded"
            else ()
        in
          case node of
            Var v =>
              let
                val s = #sort v
                val _ = Signature.sortName (sig0, s)
              in
                s
              end
          | App (sym, args) =>
              let
                val info = Signature.symbolInfo (sig0, sym)
                val expected = #argSorts info
                val () =
                  if sameLength (args, expected) then ()
                  else
                    raise Signature.LogicError
                      ("Term.sortOf: arity mismatch for symbol \"" ^ #name info ^ "\"")
                fun checkArgs ([], []) = ()
                  | checkArgs (a :: aRest, expS :: sRest) =
                      let
                        val actualS = check (curDepth + 1, a)
                      in
                        if actualS = expS then checkArgs (aRest, sRest)
                        else
                          raise Signature.LogicError
                            ("Term.sortOf: argument sort mismatch for symbol \""
                             ^ #name info ^ "\"")
                      end
                  | checkArgs _ =
                      raise Signature.LogicError
                        ("Term.sortOf: arity mismatch for symbol \"" ^ #name info ^ "\"")
              in
                checkArgs (args, expected);
                #resultSort info
              end
        end
    in
      check (0, tm)
    end

  fun validate (sig0 : Signature.t, tm : t) : unit =
    ignore (sortOf (sig0, tm))

  (* ---- Structural Metrics & Variable Queries ---- *)

  fun size (tm : t) : int =
    let
      fun loop ([], acc) = acc
        | loop ([] :: stack, acc) = loop (stack, acc)
        | loop ((Var _ :: xs) :: stack, acc) = loop (xs :: stack, acc + 1)
        | loop ((App (_, args) :: xs) :: stack, acc) = loop (args :: xs :: stack, acc + 1)
    in
      loop ([[tm]], 0)
    end

  fun depth (tm : t) : int =
    let
      fun loop ([], best) = best
        | loop ((_, []) :: stack, best) = loop (stack, best)
        | loop ((d, Var _ :: xs) :: stack, best) =
            loop ((d, xs) :: stack, if d > best then d else best)
        | loop ((d, App (_, []) :: xs) :: stack, best) =
            loop ((d, xs) :: stack, if d > best then d else best)
        | loop ((d, App (_, args) :: xs) :: stack, best) =
            loop ((d + 1, args) :: (d, xs) :: stack, if d > best then d else best)
    in
      loop ([(0, [tm])], 0)
    end

  fun vars (tm : t) : var list =
    let
      fun loop ([], seen) = seen
        | loop ([] :: stack, seen) = loop (stack, seen)
        | loop ((Var v :: xs) :: stack, seen) =
            loop (xs :: stack, avlInsert compareVar (seen, v, ()))
        | loop ((App (_, args) :: xs) :: stack, seen) =
            loop (args :: xs :: stack, seen)
      val seen = loop ([[tm]], Empty)
    in
      avlFoldr (fn (v, (), acc) => v :: acc) [] seen
    end

  fun isGround (tm : t) : bool =
    let
      fun loop [] = true
        | loop ([] :: stack) = loop stack
        | loop ((Var _ :: _) :: _) = false
        | loop ((App (_, args) :: xs) :: stack) = loop (args :: xs :: stack)
    in
      loop [[tm]]
    end

  fun occurs (v : var, tm : t) : bool =
    let
      fun loop [] = false
        | loop ([] :: stack) = loop stack
        | loop ((Var u :: xs) :: stack) =
            if equalVar (v, u) then true else loop (xs :: stack)
        | loop ((App (_, args) :: xs) :: stack) = loop (args :: xs :: stack)
    in
      loop [[tm]]
    end

  (* ---- Positions, Subterm Access & Replacement ---- *)

  fun positions (tm : t) : pos list =
    let
      fun go (Var _, revPath, acc) = List.rev revPath :: acc
        | go (App (_, args), revPath, acc) =
            let
              val acc0 = List.rev revPath :: acc
              fun goArgs ([], _, a) = a
                | goArgs (arg :: rest, i, a) =
                    goArgs (rest, i + 1, go (arg, i :: revPath, a))
            in
              goArgs (args, 0, acc0)
            end
    in
      List.rev (go (tm, [], []))
    end

  fun nonVarPositions (tm : t) : pos list =
    let
      fun go (Var _, _, acc) = acc
        | go (App (_, args), revPath, acc) =
            let
              val acc0 = List.rev revPath :: acc
              fun goArgs ([], _, a) = a
                | goArgs (arg :: rest, i, a) =
                    goArgs (rest, i + 1, go (arg, i :: revPath, a))
            in
              goArgs (args, 0, acc0)
            end
    in
      List.rev (go (tm, [], []))
    end

  fun nthArg (args : t list, idx : int) : t option =
    if idx < 0 then NONE
    else
      let
        fun go ([], _) = NONE
          | go (x :: _, 0) = SOME x
          | go (_ :: rest, k) = go (rest, k - 1)
      in
        go (args, idx)
      end

  fun subtermAt (tm : t, p : pos) : t =
    case p of
      [] => tm
    | idx :: rest =>
        (case tm of
           Var _ =>
             raise Signature.LogicError "Term.subtermAt: position extends past variable"
         | App (_, args) =>
             (case nthArg (args, idx) of
                NONE =>
                  raise Signature.LogicError
                    ("Term.subtermAt: position index " ^ Int.toString idx ^ " out of bounds")
              | SOME child => subtermAt (child, rest)))

  fun replaceAt (tm : t, p : pos, replacement : t) : t =
    case p of
      [] => replacement
    | idx :: rest =>
        (case tm of
           Var _ =>
             raise Signature.LogicError "Term.replaceAt: position extends past variable"
         | App (sym, args) =>
             if idx < 0 then
               raise Signature.LogicError
                 ("Term.replaceAt: position index " ^ Int.toString idx ^ " out of bounds")
             else
               let
                 fun repl ([], _, _) =
                       raise Signature.LogicError
                         ("Term.replaceAt: position index " ^ Int.toString idx ^ " out of bounds")
                   | repl (x :: xs, 0, revPrefix) =
                       List.revAppend (revPrefix, replaceAt (x, rest, replacement) :: xs)
                   | repl (x :: xs, k, revPrefix) =
                       repl (xs, k - 1, x :: revPrefix)
               in
                 App (sym, repl (args, idx, []))
               end)

  (* ---- Substitutions ---- *)

  val emptySubst : subst = Empty

  fun singletonSubst (v : var, tm : t) : subst =
    avlInsert compareVar (Empty, v, tm)

  fun lookupSubst (sub : subst, v : var) : t option =
    avlLookup compareVar (sub, v)

  fun extendSubst (sub : subst, v : var, tm : t) : subst =
    avlInsert compareVar (sub, v, tm)

  fun substFromList (bindings : (var * t) list) : subst =
    List.foldl
      (fn ((v, tm), acc) =>
         case avlLookup compareVar (acc, v) of
           NONE => avlInsert compareVar (acc, v, tm)
         | SOME existing =>
             if equal (existing, tm) then acc
             else
               raise Signature.LogicError
                 ("Term.substFromList: conflicting bindings for variable \"" ^ #name v ^ "\""))
      Empty
      bindings

  fun substToList (sub : subst) : (var * t) list =
    avlFoldr (fn (v, tm, acc) => (v, tm) :: acc) [] sub

  fun substDomain (sub : subst) : var list =
    avlFoldr (fn (v, _, acc) => v :: acc) [] sub

  fun checkBoundsOnly (tm : t) : unit =
    let
      val nodes : int ref = ref 0
      fun go (d : int, node : t) : unit =
        let
          val n = !nodes + 1
          val () =
            if n > maxTermNodes then
              raise Signature.LogicError "Term.applySubst: maximum term node count exceeded"
            else
              nodes := n
          val () =
            if d > maxTermDepth then
              raise Signature.LogicError "Term.applySubst: maximum term depth exceeded"
            else ()
        in
          case node of
            Var _ => ()
          | App (_, args) => List.app (fn a => go (d + 1, a)) args
        end
    in
      go (0, tm)
    end

  fun measureBounded (maxNodes : int, maxDepth : int, node : t) : int * int =
    let
      fun go (d : int, t0 : t, nAcc : int, dMax : int) : int * int =
        let
          val n1 = nAcc + 1
          val () =
            if n1 > maxNodes then
              raise Signature.LogicError "Term.applySubst: maximum term node count exceeded"
            else ()
          val () =
            if d > maxDepth then
              raise Signature.LogicError "Term.applySubst: maximum term depth exceeded"
            else ()
          val dMax1 = if d > dMax then d else dMax
        in
          case t0 of
            Var _ => (n1, dMax1)
          | App (_, args) =>
              List.foldl
                (fn (arg, (na, dm)) => go (d + 1, arg, na, dm))
                (n1, dMax1)
                args
        end
    in
      go (0, node, 0, 0)
    end

  fun applySubst (sub : subst, tm : t) : t =
    case sub of
      Empty => (checkBoundsOnly tm; tm)
    | _ =>
        let
          val nodes : int ref = ref 0
          val rhsCache : (var, int * int) avl ref = ref Empty
          fun go (curDepth : int, node : t) : t =
            let
              val () =
                if curDepth > maxTermDepth then
                  raise Signature.LogicError "Term.applySubst: maximum term depth exceeded"
                else ()
            in
              case node of
                Var v =>
                  (case avlLookup compareVar (sub, v) of
                     NONE =>
                       let
                         val n = !nodes + 1
                       in
                         if n > maxTermNodes then
                           raise Signature.LogicError
                             "Term.applySubst: maximum term node count exceeded"
                         else
                           (nodes := n; node)
                       end
                   | SOME rhs =>
                       (case avlLookup compareVar (!rhsCache, v) of
                          SOME (rhsNodes, rhsDepth) =>
                            let
                              val n = !nodes + rhsNodes
                            in
                              if n > maxTermNodes then
                                raise Signature.LogicError
                                  "Term.applySubst: maximum term node count exceeded"
                              else if curDepth + rhsDepth > maxTermDepth then
                                raise Signature.LogicError
                                  "Term.applySubst: maximum term depth exceeded"
                              else
                                (nodes := n; rhs)
                            end
                        | NONE =>
                            let
                              val remNodes = maxTermNodes - !nodes
                              val remDepth = maxTermDepth - curDepth
                              val (rhsNodes, rhsDepth) = measureBounded (remNodes, remDepth, rhs)
                            in
                              rhsCache := avlInsert compareVar (!rhsCache, v, (rhsNodes, rhsDepth));
                              nodes := !nodes + rhsNodes;
                              rhs
                            end))
              | App (sym, args) =>
                  let
                    val n = !nodes + 1
                    val () =
                      if n > maxTermNodes then
                        raise Signature.LogicError
                          "Term.applySubst: maximum term node count exceeded"
                      else
                        nodes := n
                    val args' = List.map (fn a => go (curDepth + 1, a)) args
                  in
                    App (sym, args')
                  end
            end
        in
          go (0, tm)
        end

  fun composeSubst (s2 : subst, s1 : subst) : subst =
    let
      val afterS1 =
        avlFoldr
          (fn (v, tm, acc) =>
             let
               val tm' = applySubst (s2, tm)
             in
               if equal (tm', Var v) then acc
               else avlInsert compareVar (acc, v, tm')
             end)
          Empty
          s1
    in
      avlFoldr
        (fn (v, tm, acc) =>
           case avlLookup compareVar (s1, v) of
             SOME _ => acc
           | NONE =>
               if equal (tm, Var v) then acc
               else avlInsert compareVar (acc, v, tm))
        afterS1
        s2
    end

  fun restrictSubst (sub : subst, vs : var list) : subst =
    List.foldl
      (fn (v, acc) =>
         case avlLookup compareVar (sub, v) of
           NONE => acc
         | SOME tm => avlInsert compareVar (acc, v, tm))
      Empty
      vs

  fun renameApart (avoidVars : var list, tm : t) : t * subst =
    let
      val tmVars = vars tm
    in
      case tmVars of
        [] => (tm, Empty)
      | _ =>
          let
            val maxAvoid =
              List.foldl (fn (v, m) => Int.max (#index v, m)) 0 avoidVars
            val maxAll =
              List.foldl (fn (v, m) => Int.max (#index v, m)) maxAvoid tmVars
            val (renSub, _) =
              List.foldl
                (fn (v, (subAcc, nextIdx)) =>
                   let
                     val fresh : var = {name = #name v, index = nextIdx, sort = #sort v}
                   in
                     (avlInsert compareVar (subAcc, v, Var fresh), nextIdx + 1)
                   end)
                (Empty, maxAll + 1)
                tmVars
          in
            (applySubst (renSub, tm), renSub)
          end
    end

  fun isRenaming (sub : subst) : bool =
    let
      fun go (Empty, seen) = SOME seen
        | go (Node (_, l, v, tm, r), seen) =
            (case go (l, seen) of
               NONE => NONE
             | SOME seen1 =>
                 (case tm of
                    Var w =>
                      if #sort v <> #sort w then NONE
                      else
                        (case avlLookup compareVar (seen1, w) of
                           SOME () => NONE
                         | NONE => go (r, avlInsert compareVar (seen1, w, ())))
                  | App _ => NONE))
    in
      Option.isSome (go (sub, Empty))
    end

  fun variant (a : t, b : t) : bool =
    let
      fun goList ([], [], maps) = SOME maps
        | goList (x :: xs, y :: ys, maps) =
            (case go (x, y, maps) of
               NONE => NONE
             | SOME maps' => goList (xs, ys, maps'))
        | goList _ = NONE

      and go (Var v1, Var v2, (fwd, bwd)) =
            if #sort v1 <> #sort v2 then NONE
            else
              (case (avlLookup compareVar (fwd, v1), avlLookup compareVar (bwd, v2)) of
                 (NONE, NONE) =>
                   SOME (avlInsert compareVar (fwd, v1, v2),
                         avlInsert compareVar (bwd, v2, v1))
               | (SOME u2, SOME u1) =>
                   if equalVar (u2, v2) andalso equalVar (u1, v1) then SOME (fwd, bwd)
                   else NONE
               | _ => NONE)
        | go (App (f1, args1), App (f2, args2), maps) =
            if f1 = f2 then goList (args1, args2, maps)
            else NONE
        | go _ = NONE
    in
      Option.isSome (go (a, b, (Empty, Empty)))
    end
end
