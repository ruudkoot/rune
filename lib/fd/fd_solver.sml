(* Trail-reversible finite-domain constraint solver with event-driven
   propagation, global propagators, and branch-and-bound search. *)

(* Implements: FD_SOLVER *)
structure FdSolver :> FD_SOLVER =
struct
  structure D = FdDomain

  type var = int

  datatype rel = Eq | Neq | Lt | Le | Gt | Ge
  datatype var_sel = Leftmost | FirstFail | FirstFailConstrained | MinBound | MaxBound
  datatype val_ord = Up | Down | Bisect
  datatype obj = NoObj | Minimize of var | Maximize of var

  datatype prop_status = Keep | Entailed | Failed
  datatype narrow_res = NarrowFailed | NarrowUnchanged | NarrowChanged

  datatype trail_entry =
      SetDom of int * D.t * int
    | SetActive of int * bool
    | SetDegree of int * int
    | PopWatcher of int
    | SetNumVars of int
    | SetNumProps of int
    | SetFailed of bool
    | CustomUndo of unit -> unit

  type int_queue = int Queue.t ref

  type budget = {maxPropSteps : int, maxSearchNodes : int}

  val defaultBudget : budget =
    {maxPropSteps = 1000000, maxSearchNodes = 1000000}

  exception BudgetExceeded of string

  fun validateBudget ({maxPropSteps, maxSearchNodes} : budget) : unit =
    if maxPropSteps < 0 orelse maxSearchNodes < 0 then raise Domain else ()

  type store =
    {numVars : int ref,
     doms : D.t array ref,
     domEpoch : int array ref,
     watchers : int list array ref,
     varDegree : int array ref,
     numProps : int ref,
     propFns : (unit -> prop_status) array ref,
     propVars : int list array ref,
     propActive : bool array ref,
     propInQueue : bool array ref,
     propIsSlow : bool array ref,
     fastQ : int_queue,
     slowQ : int_queue,
     trail : trail_entry DynArray.t,
     epoch : int ref,
     failed : bool ref,
     inPropagate : bool ref,
     unboundedShifts : int ref,
     propStepsRemaining : int ref option ref}

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val two : IntInf.int = IntInf.fromInt 2
  val negOne : IntInf.int = IntInf.fromInt ~1
  val boolDom : D.t = D.interval (D.Finite zero, D.Finite one)
  val maxUnboundedShifts : int = 1024
  val reginEdgeBudget : IntInf.int = IntInf.fromInt 50000
  val reginVarDomCap : IntInf.int = IntInf.fromInt 5000

  (* ---- General deterministic utilities ---- *)

  fun uniqInts (xs : int list) : int list = ListSort.sortUnique Int.compare xs

  fun hasDupInts (xs : int list) : bool =
    let
      val sorted = ListSort.sort Int.compare xs
      fun check (a :: (rest as b :: _)) = (a : int) = b orelse check rest
        | check _ = false
    in
      check sorted
    end

  (* Ceiling division ceil(a / b) for b > 0. *)
  fun ceilDiv (a : IntInf.int, b : IntInf.int) : IntInf.int =
    IntInf.~ (IntInf.div (IntInf.~ a, b))

  fun gcd (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zero then x else go (y, IntInf.mod (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun isqrt (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, zero) then zero
    else if IntInf.< (n, IntInf.fromInt 4) then one
    else
      let
        val bits = IntInf.log2 n
        val x0 = IntInf.pow (two, (bits div 2) + 1)
        fun loop x =
          let val y = IntInf.div (IntInf.+ (x, IntInf.div (n, x)), two)
          in if IntInf.>= (y, x) then x else loop y end
      in
        loop x0
      end

  fun ceilIsqrt (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, zero) then zero
    else
      let val s = isqrt n
      in if IntInf.* (s, s) = n then s else IntInf.+ (s, one) end

  fun growArray (arrRef : 'a array ref, minLen : int, default : 'a) : unit =
    let
      val cur = !arrRef
      val curLen = Array.length cur
    in
      if minLen <= curLen then ()
      else
        let
          fun nextCap c = if c >= minLen then c else nextCap (c * 2)
          val cap = nextCap (if curLen < 8 then 8 else curLen)
          val arr = Array.array (cap, default)
          val () = Array.copy {src = cur, dst = arr, di = 0}
        in
          arrRef := arr
        end
    end

  (* ---- Queue helpers ---- *)

  fun newQueue () : int_queue = ref Queue.empty

  fun qPush (q : int_queue, x : int) : unit =
    q := Queue.enqueue (!q, x)

  fun qPop (q : int_queue) : int option =
    case Queue.dequeue (!q) of
      NONE => NONE
    | SOME (x, q') => (q := q'; SOME x)

  fun qDrainToList (q : int_queue) : int list =
    let
      val xs = Queue.toList (!q)
    in
      q := Queue.empty;
      xs
    end

  (* ---- Store & Trail ---- *)

  fun dummyProp () : prop_status = Entailed

  val dummyTrail : trail_entry = SetNumVars 0

  fun create () : store =
    {numVars = ref 0,
     doms = ref (Array.array (16, D.empty)),
     domEpoch = ref (Array.array (16, 0)),
     watchers = ref (Array.array (16, [])),
     varDegree = ref (Array.array (16, 0)),
     numProps = ref 0,
     propFns = ref (Array.array (16, dummyProp)),
     propVars = ref (Array.array (16, [])),
     propActive = ref (Array.array (16, false)),
     propInQueue = ref (Array.array (16, false)),
     propIsSlow = ref (Array.array (16, false)),
     fastQ = newQueue (),
     slowQ = newQueue (),
     trail = DynArray.new (64, dummyTrail),
     epoch = ref 0,
     failed = ref false,
     inPropagate = ref false,
     unboundedShifts = ref 0,
     propStepsRemaining = ref NONE}

  fun pushTrail (st : store, entry : trail_entry) : unit =
    DynArray.push (#trail st, entry)

  fun clearQueues (st : store) : unit =
    let
      val inQ = !(#propInQueue st)
      fun clearOne q =
        case qPop q of
          NONE => ()
        | SOME p =>
            (if p < Array.length inQ then Array.update (inQ, p, false) else ();
             clearOne q)
    in
      clearOne (#fastQ st);
      clearOne (#slowQ st)
    end

  fun failStore (st : store) : unit =
    (if not (!(#failed st)) then
       (pushTrail (st, SetFailed false);
        #failed st := true)
     else ();
     clearQueues st)

  fun checkpoint (st : store) : int =
    (#epoch st := !(#epoch st) + 1;
     DynArray.length (#trail st))

  fun restore (st : store, mark : int) : unit =
    let
      val tr = #trail st
      val len = DynArray.length tr
    in
      if mark < 0 orelse mark > len then raise Domain
      else
        let
          val () = clearQueues st
          fun undo i =
            if i < mark then ()
            else
              (case DynArray.sub (tr, i) of
                 SetDom (v, oldDom, oldEp) =>
                   (Array.update (!(#doms st), v, oldDom);
                    Array.update (!(#domEpoch st), v, oldEp))
               | SetActive (p, oldAct) =>
                   Array.update (!(#propActive st), p, oldAct)
               | SetDegree (v, oldDeg) =>
                   Array.update (!(#varDegree st), v, oldDeg)
               | PopWatcher v =>
                   (case Array.sub (!(#watchers st), v) of
                      _ :: rest => Array.update (!(#watchers st), v, rest)
                    | [] => ())
               | SetNumVars n =>
                   #numVars st := n
               | SetNumProps n =>
                   #numProps st := n
               | SetFailed f =>
                   #failed st := f
               | CustomUndo f => f ();
               undo (i - 1))
        in
          undo (len - 1);
          DynArray.truncate (tr, mark)
        end
    end

  fun checkVar (st : store, v : var) : unit =
    if v < 0 orelse v >= !(#numVars st) then raise Subscript else ()

  fun freshVar (st : store, dom : D.t) : var =
    let
      val v = !(#numVars st)
      val () = pushTrail (st, SetNumVars v)
      val () = growArray (#doms st, v + 1, D.empty)
      val () = growArray (#domEpoch st, v + 1, 0)
      val () = growArray (#watchers st, v + 1, [])
      val () = growArray (#varDegree st, v + 1, 0)
    in
      Array.update (!(#doms st), v, dom);
      Array.update (!(#domEpoch st), v, 0);
      Array.update (!(#watchers st), v, []);
      Array.update (!(#varDegree st), v, 0);
      #numVars st := v + 1;
      if D.isEmpty dom then failStore st else ();
      v
    end

  fun domain (st : store, v : var) : D.t =
    (checkVar (st, v);
     Array.sub (!(#doms st), v))

  fun degree (st : store, v : var) : int =
    (checkVar (st, v);
     Array.sub (!(#varDegree st), v))

  fun enqueueProp (st : store, p : int) : unit =
    if Array.sub (!(#propActive st), p) andalso not (Array.sub (!(#propInQueue st), p)) then
      (Array.update (!(#propInQueue st), p, true);
       if Array.sub (!(#propIsSlow st), p) then qPush (#slowQ st, p)
       else qPush (#fastQ st, p))
    else ()

  fun wakeVar (st : store, v : var) : unit =
    List.app (fn p => enqueueProp (st, p)) (Array.sub (!(#watchers st), v))

  fun addPropagator (st : store, isSlow : bool, vars : var list, step : store -> prop_status) : unit =
    let
      val uvars = uniqInts vars
      val () = List.app (fn v => checkVar (st, v)) uvars
      val p = !(#numProps st)
      val () = pushTrail (st, SetNumProps p)
      val () = growArray (#propFns st, p + 1, dummyProp)
      val () = growArray (#propVars st, p + 1, [])
      val () = growArray (#propActive st, p + 1, false)
      val () = growArray (#propInQueue st, p + 1, false)
      val () = growArray (#propIsSlow st, p + 1, false)
    in
      Array.update (!(#propFns st), p, fn () => step st);
      Array.update (!(#propVars st), p, uvars);
      Array.update (!(#propActive st), p, true);
      Array.update (!(#propInQueue st), p, false);
      Array.update (!(#propIsSlow st), p, isSlow);
      #numProps st := p + 1;
      List.app
        (fn v =>
           let
             val ws = Array.sub (!(#watchers st), v)
             val deg = Array.sub (!(#varDegree st), v)
           in
             pushTrail (st, PopWatcher v);
             Array.update (!(#watchers st), v, p :: ws);
             pushTrail (st, SetDegree (v, deg));
             Array.update (!(#varDegree st), v, deg + 1)
           end)
        uvars;
      enqueueProp (st, p)
    end

  fun deactivateProp (st : store, p : int) : unit =
    if Array.sub (!(#propActive st), p) then
      (pushTrail (st, SetActive (p, true));
       Array.update (!(#propActive st), p, false);
       List.app
         (fn v =>
            let val deg = Array.sub (!(#varDegree st), v)
            in
              pushTrail (st, SetDegree (v, deg));
              Array.update (!(#varDegree st), v, deg - 1)
            end)
         (Array.sub (!(#propVars st), p)))
    else ()

  fun narrowDom (st : store, v : var, mask : D.t) : narrow_res =
    if !(#failed st) then NarrowFailed
    else
      let
        val doms = !(#doms st)
        val oldDom = Array.sub (doms, v)
        val newDom = D.inter (oldDom, mask)
      in
        if D.isEmpty newDom then
          let
            val ep = !(#epoch st)
            val domEp = !(#domEpoch st)
            val oldEp = Array.sub (domEp, v)
          in
            if oldEp <> ep then
              (pushTrail (st, SetDom (v, oldDom, oldEp));
               Array.update (domEp, v, ep))
            else ();
            Array.update (doms, v, D.empty);
            failStore st;
            NarrowFailed
          end
        else if D.equal (newDom, oldDom) then
          NarrowUnchanged
        else
          let
            val ep = !(#epoch st)
            val domEp = !(#domEpoch st)
            val oldEp = Array.sub (domEp, v)
            val () =
              if oldEp <> ep then
                (pushTrail (st, SetDom (v, oldDom, oldEp));
                 Array.update (domEp, v, ep))
              else ()
            val () = Array.update (doms, v, newDom)
            val shouldWake =
              if D.isBounded newDom then true
              else
                let val c = !(#unboundedShifts st) + 1
                in #unboundedShifts st := c; c <= maxUnboundedShifts end
          in
            if shouldWake then wakeVar (st, v) else ();
            NarrowChanged
          end
      end

  fun narrowOk (st : store, v : var, mask : D.t) : bool =
    case narrowDom (st, v, mask) of
      NarrowFailed => false
    | _ => true

  fun narrowBelow (st : store, v : var, lo : IntInf.int) : bool =
    narrowOk (st, v, D.interval (D.Finite lo, D.PosInf))

  fun narrowAbove (st : store, v : var, hi : IntInf.int) : bool =
    narrowOk (st, v, D.interval (D.NegInf, D.Finite hi))

  fun narrowEq (st : store, v : var, x : IntInf.int) : bool =
    narrowOk (st, v, D.singleton x)

  fun narrowNeq (st : store, v : var, x : IntInf.int) : bool =
    let val d = Array.sub (!(#doms st), v)
    in if D.member (d, x) then narrowOk (st, v, D.delElement (d, x)) else not (!(#failed st)) end

  fun popNextProp (st : store) : int option =
    case qPop (#fastQ st) of
      SOME p => SOME p
    | NONE => qPop (#slowQ st)

  fun propagate (st : store) : bool =
    if !(#failed st) then false
    else if !(#inPropagate st) then true
    else
      let
        val limitRef =
          case !(#propStepsRemaining st) of
            SOME r => r
          | NONE => ref (#maxPropSteps defaultBudget)
        val () = #inPropagate st := true
        val () = #unboundedShifts st := 0
        fun loop () =
          if !(#failed st) then false
          else
            case popNextProp st of
              NONE => true
            | SOME p =>
                let
                  val () = Array.update (!(#propInQueue st), p, false)
                in
                  if not (Array.sub (!(#propActive st), p)) then loop ()
                  else if !limitRef <= 0 then
                    (enqueueProp (st, p);
                     raise BudgetExceeded "FdSolver: propagation step budget exceeded")
                  else
                    let
                      val () = limitRef := !limitRef - 1
                    in
                      case Array.sub (!(#propFns st), p) () of
                        Failed => (failStore st; false)
                      | Entailed => (deactivateProp (st, p); loop ())
                      | Keep => loop ()
                    end
                end
        val res = loop ()
          handle e => (#inPropagate st := false; raise e)
      in
        #inPropagate st := false;
        res
      end

  fun propagateWithBudget (budget : budget) (st : store) : bool =
    let
      val () = validateBudget budget
      val savedRem = !(#propStepsRemaining st)
      val () = #propStepsRemaining st := SOME (ref (#maxPropSteps budget))
      val res = propagate st
        handle e => (#propStepsRemaining st := savedRem; raise e)
    in
      #propStepsRemaining st := savedRem;
      res
    end

  fun constrainDomain (st : store, v : var, dom : D.t) : bool =
    (checkVar (st, v);
     if !(#failed st) then false
     else if narrowOk (st, v, dom) then propagate st
     else false)

  (* ---- Linear arithmetic ---- *)

  fun normalizeTerms (terms : (IntInf.int * var) list) : (IntInf.int * var) list =
    let
      val sorted = ListSort.sort (fn ((_, v1), (_, v2)) => Int.compare (v1, v2)) terms
      fun combine ([], acc) = List.rev acc
        | combine ((c, v) :: rest, []) =
            if c = zero then combine (rest, []) else combine (rest, [(c, v)])
        | combine ((c, v) :: rest, (c0, v0) :: acc) =
            if (v : var) = v0 then
              let val c' = IntInf.+ (c0, c)
              in if c' = zero then combine (rest, acc) else combine (rest, (c', v0) :: acc) end
            else if c = zero then
              combine (rest, (c0, v0) :: acc)
            else
              combine (rest, (c, v) :: (c0, v0) :: acc)
    in
      combine (sorted, [])
    end

  fun scaleBound (c : IntInf.int, b : D.bound) : D.bound =
    case b of
      D.Finite x => D.Finite (IntInf.* (c, x))
    | D.NegInf => if IntInf.> (c, zero) then D.NegInf else D.PosInf
    | D.PosInf => if IntInf.> (c, zero) then D.PosInf else D.NegInf

  fun termMin (st : store, c : IntInf.int, v : var) : D.bound =
    let val d = Array.sub (!(#doms st), v)
    in if IntInf.> (c, zero) then scaleBound (c, D.min d) else scaleBound (c, D.max d) end

  fun termMax (st : store, c : IntInf.int, v : var) : D.bound =
    let val d = Array.sub (!(#doms st), v)
    in if IntInf.> (c, zero) then scaleBound (c, D.max d) else scaleBound (c, D.min d) end

  fun narrowTermUpper (st : store, c : IntInf.int, v : var, upper : IntInf.int) : bool =
    if IntInf.> (c, zero) then
      narrowAbove (st, v, IntInf.div (upper, c))
    else
      narrowBelow (st, v, ceilDiv (IntInf.~ upper, IntInf.~ c))

  fun narrowTermLower (st : store, c : IntInf.int, v : var, lower : IntInf.int) : bool =
    if IntInf.> (c, zero) then
      narrowBelow (st, v, ceilDiv (lower, c))
    else
      narrowAbove (st, v, IntInf.div (IntInf.~ lower, IntInf.~ c))

  fun evalConstRel (r : rel, rhs : IntInf.int) : bool =
    case r of
      Eq => zero = rhs
    | Neq => zero <> rhs
    | Lt => IntInf.< (zero, rhs)
    | Le => IntInf.<= (zero, rhs)
    | Gt => IntInf.> (zero, rhs)
    | Ge => IntInf.>= (zero, rhs)

  fun postLinearLe (st : store, terms : (IntInf.int * var) list, rhs : IntInf.int) : bool =
    case terms of
      [] =>
        if IntInf.<= (zero, rhs) then true else (failStore st; false)
    | [(c, v)] =>
        if narrowTermUpper (st, c, v, rhs) then propagate st else false
    | _ =>
        let
          val vec = Vector.fromList terms
          val n = Vector.length vec
          val vars = List.map #2 terms
          fun step st =
            let
              val negInfCnt = ref 0
              val finMin = ref zero
              val posInfCnt = ref 0
              val finMax = ref zero
              val los = Array.array (n, D.NegInf)
              fun gather i =
                if i >= n then ()
                else
                  let
                    val (c, v) = Vector.sub (vec, i)
                    val lo = termMin (st, c, v)
                    val hi = termMax (st, c, v)
                  in
                    Array.update (los, i, lo);
                    (case lo of
                       D.NegInf => negInfCnt := !negInfCnt + 1
                     | D.Finite x => finMin := IntInf.+ (!finMin, x)
                     | D.PosInf => ());
                    (case hi of
                       D.PosInf => posInfCnt := !posInfCnt + 1
                     | D.Finite x => finMax := IntInf.+ (!finMax, x)
                     | D.NegInf => ());
                    gather (i + 1)
                  end
              val () = gather 0
            in
              if !negInfCnt = 0 andalso IntInf.> (!finMin, rhs) then Failed
              else if !posInfCnt = 0 andalso IntInf.<= (!finMax, rhs) then Entailed
              else
                let
                  val totNegInf = !negInfCnt
                  val totMin = !finMin
                  fun prune i =
                    if i >= n then Keep
                    else
                      let
                        val (c, v) = Vector.sub (vec, i)
                        val lo = Array.sub (los, i)
                        val otherInf = totNegInf - (case lo of D.NegInf => 1 | _ => 0)
                      in
                        if otherInf > 0 then prune (i + 1)
                        else
                          let
                            val myLo = case lo of D.Finite x => x | _ => zero
                            val upper = IntInf.- (rhs, IntInf.- (totMin, myLo))
                          in
                            if narrowTermUpper (st, c, v, upper) then prune (i + 1)
                            else Failed
                          end
                      end
                in
                  prune 0
                end
            end
        in
          addPropagator (st, false, vars, step);
          propagate st
        end

  fun postLinearNeq (st : store, terms : (IntInf.int * var) list, rhs : IntInf.int) : bool =
    case terms of
      [] =>
        if zero <> rhs then true else (failStore st; false)
    | [(c, v)] =>
        if IntInf.mod (rhs, c) <> zero then true
        else if narrowNeq (st, v, IntInf.div (rhs, c)) then propagate st else false
    | _ =>
        let
          val vec = Vector.fromList terms
          val n = Vector.length vec
          val vars = List.map #2 terms
          fun step st =
            let
              fun scan (i, fixedSum, unfixed) =
                if i >= n then (fixedSum, unfixed)
                else
                  let
                    val (c, v) = Vector.sub (vec, i)
                    val d = Array.sub (!(#doms st), v)
                  in
                    case D.isSingleton d of
                      SOME x => scan (i + 1, IntInf.+ (fixedSum, IntInf.* (c, x)), unfixed)
                    | NONE => scan (i + 1, fixedSum, (c, v) :: unfixed)
                  end
              val (fixedSum, unfixed) = scan (0, zero, [])
            in
              case unfixed of
                [] => if fixedSum = rhs then Failed else Entailed
              | [(c, v)] =>
                  let val rem = IntInf.- (rhs, fixedSum)
                  in
                    if IntInf.mod (rem, c) <> zero then Entailed
                    else if narrowNeq (st, v, IntInf.div (rem, c)) then Entailed
                    else Failed
                  end
              | _ =>
                  (* Check if rhs is completely outside [minSum, maxSum]. *)
                  let
                    fun bounds (i, hasNeg, loSum, hasPos, hiSum) =
                      if i >= n then (hasNeg, loSum, hasPos, hiSum)
                      else
                        let
                          val (c, v) = Vector.sub (vec, i)
                          val (hasNeg', loSum') =
                            case termMin (st, c, v) of
                              D.Finite x => (hasNeg, IntInf.+ (loSum, x))
                            | _ => (true, loSum)
                          val (hasPos', hiSum') =
                            case termMax (st, c, v) of
                              D.Finite x => (hasPos, IntInf.+ (hiSum, x))
                            | _ => (true, hiSum)
                        in
                          bounds (i + 1, hasNeg', loSum', hasPos', hiSum')
                        end
                    val (hasNeg, loSum, hasPos, hiSum) = bounds (0, false, zero, false, zero)
                  in
                    if (not hasNeg andalso IntInf.> (loSum, rhs))
                       orelse (not hasPos andalso IntInf.< (hiSum, rhs)) then Entailed
                    else Keep
                  end
            end
        in
          addPropagator (st, false, vars, step);
          propagate st
        end

  fun postLinearEq (st : store, terms : (IntInf.int * var) list, rhs : IntInf.int) : bool =
    case terms of
      [] =>
        if zero = rhs then true else (failStore st; false)
    | [(c, v)] =>
        if IntInf.mod (rhs, c) <> zero then (failStore st; false)
        else if narrowEq (st, v, IntInf.div (rhs, c)) then propagate st else false
    | _ =>
        let
          val g = List.foldl (fn ((c, _), acc) => gcd (c, acc)) zero terms
        in
          if IntInf.mod (rhs, g) <> zero then (failStore st; false)
          else
            let
              val terms' = List.map (fn (c, v) => (IntInf.div (c, g), v)) terms
              val rhs' = IntInf.div (rhs, g)
              val vec = Vector.fromList terms'
              val n = Vector.length vec
              val vars = List.map #2 terms'

              (* Special domain-consistent fast path for +/- x +/- y = rhs. *)
              val isBinaryUnit =
                case terms' of
                  [(c1, _), (c2, _)] => IntInf.abs c1 = one andalso IntInf.abs c2 = one
                | _ => false

              fun step st =
                if isBinaryUnit then
                  let
                    val (c1, v1) = Vector.sub (vec, 0)
                    val (c2, v2) = Vector.sub (vec, 1)
                    val d1 = Array.sub (!(#doms st), v1)
                    val d2 = Array.sub (!(#doms st), v2)
                    (* c1 * v1 = rhs' - c2 * v2 *)
                    val target1 =
                      let val t = D.shift (if c2 = one then D.neg d2 else d2, rhs')
                      in if c1 = one then t else D.neg t end
                  in
                    if not (narrowOk (st, v1, target1)) then Failed
                    else
                      let
                        val d1' = Array.sub (!(#doms st), v1)
                        val target2 =
                          let val t = D.shift (if c1 = one then D.neg d1' else d1', rhs')
                          in if c2 = one then t else D.neg t end
                      in
                        if not (narrowOk (st, v2, target2)) then Failed
                        else
                          case (D.isSingleton (Array.sub (!(#doms st), v1)),
                                D.isSingleton (Array.sub (!(#doms st), v2))) of
                            (SOME x1, SOME x2) =>
                              if IntInf.+ (IntInf.* (c1, x1), IntInf.* (c2, x2)) = rhs' then Entailed
                              else Failed
                          | _ => Keep
                      end
                  end
                else
                  let
                    val negInfCnt = ref 0
                    val finMin = ref zero
                    val posInfCnt = ref 0
                    val finMax = ref zero
                    val los = Array.array (n, D.NegInf)
                    val his = Array.array (n, D.PosInf)
                    fun gather i =
                      if i >= n then ()
                      else
                        let
                          val (c, v) = Vector.sub (vec, i)
                          val lo = termMin (st, c, v)
                          val hi = termMax (st, c, v)
                        in
                          Array.update (los, i, lo);
                          Array.update (his, i, hi);
                          (case lo of
                             D.NegInf => negInfCnt := !negInfCnt + 1
                           | D.Finite x => finMin := IntInf.+ (!finMin, x)
                           | D.PosInf => ());
                          (case hi of
                             D.PosInf => posInfCnt := !posInfCnt + 1
                           | D.Finite x => finMax := IntInf.+ (!finMax, x)
                           | D.NegInf => ());
                          gather (i + 1)
                        end
                    val () = gather 0
                  in
                    if !negInfCnt = 0 andalso IntInf.> (!finMin, rhs') then Failed
                    else if !posInfCnt = 0 andalso IntInf.< (!finMax, rhs') then Failed
                    else if !negInfCnt = 0 andalso !posInfCnt = 0 andalso !finMin = !finMax then
                      if !finMin = rhs' then Entailed else Failed
                    else
                      let
                        val totNegInf = !negInfCnt
                        val totMin = !finMin
                        val totPosInf = !posInfCnt
                        val totMax = !finMax
                        fun prune i =
                          if i >= n then Keep
                          else
                            let
                              val (c, v) = Vector.sub (vec, i)
                              val lo = Array.sub (los, i)
                              val hi = Array.sub (his, i)
                              val otherNegInf = totNegInf - (case lo of D.NegInf => 1 | _ => 0)
                              val otherPosInf = totPosInf - (case hi of D.PosInf => 1 | _ => 0)
                              val ok1 =
                                if otherNegInf > 0 then true
                                else
                                  let
                                    val myLo = case lo of D.Finite x => x | _ => zero
                                    val upper = IntInf.- (rhs', IntInf.- (totMin, myLo))
                                  in
                                    narrowTermUpper (st, c, v, upper)
                                  end
                            in
                              if not ok1 then Failed
                              else
                                let
                                  val ok2 =
                                    if otherPosInf > 0 then true
                                    else
                                      let
                                        val myHi = case hi of D.Finite x => x | _ => zero
                                        val lower = IntInf.- (rhs', IntInf.- (totMax, myHi))
                                      in
                                        narrowTermLower (st, c, v, lower)
                                      end
                                in
                                  if not ok2 then Failed else prune (i + 1)
                                end
                            end
                      in
                        prune 0
                      end
                  end
            in
              addPropagator (st, false, vars, step);
              propagate st
            end
        end

  fun linear (st : store, terms : (IntInf.int * var) list, r : rel, rhs : IntInf.int) : bool =
    let
      val () = List.app (fn (_, v) => checkVar (st, v)) terms
    in
      if !(#failed st) then false
      else
        let
          val norm = normalizeTerms terms
          fun negTerms ts = List.map (fn (c, v) => (IntInf.~ c, v)) ts
        in
          case r of
            Eq => postLinearEq (st, norm, rhs)
          | Neq => postLinearNeq (st, norm, rhs)
          | Le => postLinearLe (st, norm, rhs)
          | Lt => postLinearLe (st, norm, IntInf.- (rhs, one))
          | Ge => postLinearLe (st, negTerms norm, IntInf.~ rhs)
          | Gt => postLinearLe (st, negTerms norm, IntInf.- (IntInf.~ rhs, one))
        end
    end

  (* ---- Non-linear arithmetic: mul, divMod, quotRem, absVal ---- *)

  (* Exact integer solution bounds for x such that x * y = z, given z in dz and y in dyPos (all >= 1). *)
  fun exactDivPos (dz : D.t, dyPos : D.t) : D.t =
    if D.isEmpty dz orelse D.isEmpty dyPos then D.empty
    else
      let
        val zlo = D.min dz
        val zhi = D.max dz
        val ylo = case D.min dyPos of D.Finite v => v | _ => one
        val yhi = D.max dyPos
        val xlo =
          case zlo of
            D.NegInf => D.NegInf
          | D.PosInf => D.PosInf
          | D.Finite a =>
              if IntInf.> (a, zero) then
                (case yhi of
                   D.PosInf => D.Finite one
                 | D.Finite b => D.Finite (ceilDiv (a, b))
                 | D.NegInf => D.Finite one)
              else if a = zero then D.Finite zero
              else D.Finite (ceilDiv (a, ylo))
        val xhi =
          case zhi of
            D.PosInf => D.PosInf
          | D.NegInf => D.NegInf
          | D.Finite a =>
              if IntInf.> (a, zero) then D.Finite (IntInf.div (a, ylo))
              else if a = zero then D.Finite zero
              else
                (case yhi of
                   D.PosInf => D.Finite negOne
                 | D.Finite b => D.Finite (IntInf.div (a, b))
                 | D.NegInf => D.Finite negOne)
      in
        D.interval (xlo, xhi)
      end

  fun exactDivDomain (dz : D.t, dy : D.t) : D.t =
    if D.isEmpty dz orelse D.isEmpty dy then D.empty
    else if D.member (dy, zero) andalso D.member (dz, zero) then D.universal
    else
      let
        val dyPos = D.removeBelow (dy, one)
        val dyNeg = D.removeAbove (dy, negOne)
      in
        D.union (exactDivPos (dz, dyPos), exactDivPos (D.neg dz, D.neg dyNeg))
      end

  fun mul (st : store, x : var, y : var, z : var) : bool =
    let
      val () = (checkVar (st, x); checkVar (st, y); checkVar (st, z))
    in
      if !(#failed st) then false
      else
        let
          fun step st =
          let
            val dx = Array.sub (!(#doms st), x)
            val dy = Array.sub (!(#doms st), y)
            val dz = Array.sub (!(#doms st), z)
          in
            (* Square special case x = y *)
            if x = y then
              let
                val okZ0 = narrowBelow (st, z, zero)
              in
                if not okZ0 then Failed
                else
                  let
                    val dx' = Array.sub (!(#doms st), x)
                    val dz' = Array.sub (!(#doms st), z)
                    val zProd = D.mul (dx', dx')
                  in
                    if not (narrowOk (st, z, zProd)) then Failed
                    else
                      let
                        val dz'' = Array.sub (!(#doms st), z)
                        val hiOk =
                          case D.max dz'' of
                            D.Finite zhi =>
                              let val r = isqrt zhi
                              in narrowOk (st, x, D.interval (D.Finite (IntInf.~ r), D.Finite r)) end
                          | _ => true
                      in
                        if not hiOk then Failed
                        else
                          let
                            val loOk =
                              case D.min dz'' of
                                D.Finite zlo =>
                                  if IntInf.> (zlo, zero) then
                                    let val r = ceilIsqrt zlo
                                    in narrowOk (st, x, D.union (D.interval (D.NegInf, D.Finite (IntInf.~ r)),
                                                                 D.interval (D.Finite r, D.PosInf))) end
                                  else true
                              | _ => true
                          in
                            if not loOk then Failed
                            else
                              case (D.isSingleton (Array.sub (!(#doms st), x)),
                                    D.isSingleton (Array.sub (!(#doms st), z))) of
                                (SOME xv, SOME zv) =>
                                  if IntInf.* (xv, xv) = zv then Entailed else Failed
                              | _ => Keep
                          end
                      end
                  end
              end
            else if not (narrowOk (st, z, D.mul (dx, dy))) then Failed
            else
              let
                val dz1 = Array.sub (!(#doms st), z)
                val okNoZero =
                  if D.member (dz1, zero) then true
                  else narrowNeq (st, x, zero) andalso narrowNeq (st, y, zero)
              in
                if not okNoZero then Failed
                else
                  let
                    val dx1 = Array.sub (!(#doms st), x)
                    val dy1 = Array.sub (!(#doms st), y)
                    val dz2 = Array.sub (!(#doms st), z)
                  in
                    if not (narrowOk (st, x, exactDivDomain (dz2, dy1))) then Failed
                    else
                      let val dx2 = Array.sub (!(#doms st), x)
                      in
                        if not (narrowOk (st, y, exactDivDomain (dz2, dx2))) then Failed
                        else
                          let
                            val dx3 = Array.sub (!(#doms st), x)
                            val dy3 = Array.sub (!(#doms st), y)
                            val dz3 = Array.sub (!(#doms st), z)
                          in
                            case (D.isSingleton dx3, D.isSingleton dy3, D.isSingleton dz3) of
                              (SOME xv, _, SOME zv) =>
                                if xv = zero andalso zv = zero then Entailed
                                else (case D.isSingleton dy3 of
                                        SOME yv => if IntInf.* (xv, yv) = zv then Entailed else Failed
                                      | NONE => Keep)
                            | (_, SOME yv, SOME zv) =>
                                if yv = zero andalso zv = zero then Entailed else Keep
                            | _ => Keep
                          end
                      end
                  end
              end
          end
      in
        addPropagator (st, false, [x, y, z], step);
        propagate st
      end
    end

  fun divMod (st : store, x : var, y : var, q : var, r : var) : bool =
    let
      val () = (checkVar (st, x); checkVar (st, y); checkVar (st, q); checkVar (st, r))
    in
      if !(#failed st) then false
      else if not (narrowNeq (st, y, zero)) then false
      else
        let
          fun step st =
              if not (narrowNeq (st, y, zero)) then Failed
              else
                let
                  val dx = Array.sub (!(#doms st), x)
                  val dy = Array.sub (!(#doms st), y)
                in
                  if not (narrowOk (st, q, D.divFloor (dx, dy))) then Failed
                  else if not (narrowOk (st, r, D.modFloor (dx, dy))) then Failed
                  else
                    let
                      val dr = Array.sub (!(#doms st), r)
                      (* Backward from r to y: r > 0 => y >= r_min + 1; r < 0 => y <= r_max - 1 *)
                      val okRY =
                        (case D.min dr of
                           D.Finite rlo =>
                             if IntInf.> (rlo, zero) then narrowBelow (st, y, IntInf.+ (rlo, one)) else true
                         | _ => true)
                        andalso
                        (case D.max dr of
                           D.Finite rhi =>
                             if IntInf.< (rhi, zero) then narrowAbove (st, y, IntInf.- (rhi, one)) else true
                         | _ => true)
                    in
                      if not okRY then Failed
                      else
                        let
                          val dx1 = Array.sub (!(#doms st), x)
                          val dy1 = Array.sub (!(#doms st), y)
                          val dq1 = Array.sub (!(#doms st), q)
                          val dr1 = Array.sub (!(#doms st), r)
                          val qy = D.mul (dq1, dy1)
                        in
                          if not (narrowOk (st, x, D.add (qy, dr1))) then Failed
                          else if not (narrowOk (st, r, D.sub (Array.sub (!(#doms st), x), qy))) then Failed
                          else
                            let
                              val w = D.sub (Array.sub (!(#doms st), x), Array.sub (!(#doms st), r))
                            in
                              if not (narrowOk (st, q, exactDivDomain (w, Array.sub (!(#doms st), y)))) then Failed
                              else if not (narrowOk (st, y, exactDivDomain (w, Array.sub (!(#doms st), q)))) then Failed
                              else
                                let
                                  val dx2 = Array.sub (!(#doms st), x)
                                  val dy2 = Array.sub (!(#doms st), y)
                                in
                                  case (D.isSingleton dx2, D.isSingleton dy2) of
                                    (SOME xv, SOME yv) =>
                                      if yv = zero then Failed
                                      else
                                        let val (qv, rv) = IntInf.divMod (xv, yv)
                                        in
                                          if narrowEq (st, q, qv) andalso narrowEq (st, r, rv) then Entailed
                                          else Failed
                                        end
                                  | _ => Keep
                                end
                            end
                        end
                    end
                end
          in
          addPropagator (st, false, [x, y, q, r], step);
          propagate st
        end
    end

  fun quotRem (st : store, x : var, y : var, q : var, r : var) : bool =
    let
      val () = (checkVar (st, x); checkVar (st, y); checkVar (st, q); checkVar (st, r))
    in
      if !(#failed st) then false
      else if not (narrowNeq (st, y, zero)) then false
      else
        let
          fun step st =
              if not (narrowNeq (st, y, zero)) then Failed
              else
                let
                  val dx = Array.sub (!(#doms st), x)
                  val dy = Array.sub (!(#doms st), y)
                in
                  if not (narrowOk (st, q, D.quotTrunc (dx, dy))) then Failed
                  else if not (narrowOk (st, r, D.remTrunc (dx, dy))) then Failed
                  else
                    let
                      val dr = Array.sub (!(#doms st), r)
                      val okRX =
                        (case D.min dr of
                           D.Finite rlo =>
                             if IntInf.> (rlo, zero) then
                               narrowBelow (st, x, rlo)
                               andalso narrowOk (st, y, D.union (D.interval (D.NegInf, D.Finite (IntInf.~ (IntInf.+ (rlo, one)))),
                                                                 D.interval (D.Finite (IntInf.+ (rlo, one)), D.PosInf)))
                             else true
                         | _ => true)
                        andalso
                        (case D.max dr of
                           D.Finite rhi =>
                             if IntInf.< (rhi, zero) then
                               let val lim = IntInf.+ (IntInf.~ rhi, one)
                               in
                                 narrowAbove (st, x, rhi)
                                 andalso narrowOk (st, y, D.union (D.interval (D.NegInf, D.Finite (IntInf.~ lim)),
                                                                   D.interval (D.Finite lim, D.PosInf)))
                               end
                             else true
                         | _ => true)
                    in
                      if not okRX then Failed
                      else
                        let
                          val dy1 = Array.sub (!(#doms st), y)
                          val dq1 = Array.sub (!(#doms st), q)
                          val dr1 = Array.sub (!(#doms st), r)
                          val qy = D.mul (dq1, dy1)
                        in
                          if not (narrowOk (st, x, D.add (qy, dr1))) then Failed
                          else if not (narrowOk (st, r, D.sub (Array.sub (!(#doms st), x), qy))) then Failed
                          else
                            let
                              val w = D.sub (Array.sub (!(#doms st), x), Array.sub (!(#doms st), r))
                            in
                              if not (narrowOk (st, q, exactDivDomain (w, Array.sub (!(#doms st), y)))) then Failed
                              else if not (narrowOk (st, y, exactDivDomain (w, Array.sub (!(#doms st), q)))) then Failed
                              else
                                let
                                  val dx2 = Array.sub (!(#doms st), x)
                                  val dy2 = Array.sub (!(#doms st), y)
                                in
                                  case (D.isSingleton dx2, D.isSingleton dy2) of
                                    (SOME xv, SOME yv) =>
                                      if yv = zero then Failed
                                      else
                                        let val (qv, rv) = IntInf.quotRem (xv, yv)
                                        in
                                          if narrowEq (st, q, qv) andalso narrowEq (st, r, rv) then Entailed
                                          else Failed
                                        end
                                  | _ => Keep
                                end
                            end
                        end
                    end
                end
          in
          addPropagator (st, false, [x, y, q, r], step);
          propagate st
        end
    end

  fun absVal (st : store, x : var, y : var) : bool =
    let
      val () = (checkVar (st, x); checkVar (st, y))
    in
      if !(#failed st) then false
      else
        let
          fun step st =
          let val dx = Array.sub (!(#doms st), x)
          in
            if not (narrowOk (st, y, D.abs dx)) then Failed
            else
              let val dy = Array.sub (!(#doms st), y)
              in
                if not (narrowOk (st, x, D.union (dy, D.neg dy))) then Failed
                else
                  case (D.isSingleton (Array.sub (!(#doms st), x)),
                        D.isSingleton (Array.sub (!(#doms st), y))) of
                    (SOME xv, SOME yv) =>
                      if IntInf.abs xv = yv then Entailed else Failed
                  | _ => Keep
              end
          end
      in
        addPropagator (st, false, [x, y], step);
        propagate st
      end
    end

  (* ---- Reification & Boolean connectives ---- *)

  fun negateRel Eq = Neq
    | negateRel Neq = Eq
    | negateRel Lt = Ge
    | negateRel Le = Gt
    | negateRel Gt = Le
    | negateRel Ge = Lt

  (* Speculative probe: runs f under an isolated queue & trail checkpoint,
     returning (succeeded, varsTouchedAmongExistingVars), and restores st. *)
  fun probe (st : store, f : store -> bool) : bool * var list =
    let
      val savedInProp = !(#inPropagate st)
      val savedPropRem = !(#propStepsRemaining st)
      val savedEpoch = !(#epoch st)
      val savedFast = qDrainToList (#fastQ st)
      val savedSlow = qDrainToList (#slowQ st)
      val inQ = !(#propInQueue st)
      val () = List.app (fn p => Array.update (inQ, p, false)) savedFast
      val () = List.app (fn p => Array.update (inQ, p, false)) savedSlow
      val numVarsBefore = !(#numVars st)
      val numPropsBefore = !(#numProps st)
      val cp = checkpoint st
      val () = #inPropagate st := false

      fun restoreOuter () =
        let
          val () = restore (st, cp)
          val () = #epoch st := savedEpoch
          val () = #inPropagate st := savedInProp
          val () = #propStepsRemaining st := savedPropRem
          val inQ' = !(#propInQueue st)
          val act = !(#propActive st)
          fun rePush q ps =
            List.app
              (fn p =>
                 if p < Array.length act andalso Array.sub (act, p) andalso not (Array.sub (inQ', p)) then
                   (Array.update (inQ', p, true); qPush (q, p))
                 else ())
              ps
        in
          rePush (#fastQ st) savedFast;
          rePush (#slowQ st) savedSlow
        end

      val (ok, touched) =
        let
          val res = f st andalso propagate st
          val acc = ref []
          val tr = #trail st
          val tLen = DynArray.length tr
          fun scanTrail i =
            if i >= tLen then ()
            else
              (case DynArray.sub (tr, i) of
                 SetDom (v, _, _) => if v < numVarsBefore then acc := v :: !acc else ()
               | _ => ();
               scanTrail (i + 1))
          val () = scanTrail cp
          val pNow = !(#numProps st)
          val pVars = !(#propVars st)
          fun scanProps p =
            if p >= pNow then ()
            else
              (List.app (fn v => if v < numVarsBefore then acc := v :: !acc else ()) (Array.sub (pVars, p));
               scanProps (p + 1))
          val () = scanProps numPropsBefore
        in
          (res, uniqInts (!acc))
        end
        handle e => (restoreOuter (); raise e)
    in
      restoreOuter ();
      (ok, touched)
    end

  fun reify (st : store, b : var, postPos : store -> bool, postNeg : store -> bool) : bool =
    let
      val () = checkVar (st, b)
      fun runBranch f =
        if f st andalso propagate st then true
        else (failStore st; false)
    in
      if !(#failed st) then false
      else if not (narrowOk (st, b, boolDom)) then false
      else
        case D.isSingleton (Array.sub (!(#doms st), b)) of
          SOME v => if v = one then runBranch postPos else runBranch postNeg
        | NONE =>
            let
              val (okPos, varsPos) = probe (st, postPos)
              val (okNeg, varsNeg) = probe (st, postNeg)
            in
              case (okPos, okNeg) of
                (false, false) => (failStore st; false)
              | (true, false) =>
                  if narrowEq (st, b, one) then runBranch postPos else false
              | (false, true) =>
                  if narrowEq (st, b, zero) then runBranch postNeg else false
              | (true, true) =>
                  let
                    val watchVars = uniqInts (b :: (varsPos @ varsNeg))
                    fun step st =
                      case D.isSingleton (Array.sub (!(#doms st), b)) of
                        SOME v =>
                          if v = one then
                            if postPos st then Entailed else Failed
                          else
                            if postNeg st then Entailed else Failed
                      | NONE =>
                          let
                            val (pOk, _) = probe (st, postPos)
                            val (nOk, _) = probe (st, postNeg)
                          in
                            case (pOk, nOk) of
                              (false, false) => Failed
                            | (true, false) =>
                                if narrowEq (st, b, one) andalso postPos st then Entailed else Failed
                            | (false, true) =>
                                if narrowEq (st, b, zero) andalso postNeg st then Entailed else Failed
                            | (true, true) => Keep
                          end
                  in
                    addPropagator (st, true, watchVars, step);
                    propagate st
                  end
            end
    end

  fun reifyLinear (st : store, b : var, terms : (IntInf.int * var) list, r : rel, rhs : IntInf.int) : bool =
    let
      val () = checkVar (st, b)
      val () = List.app (fn (_, v) => checkVar (st, v)) terms
    in
      if !(#failed st) then false
      else
        let
          val norm = normalizeTerms terms
        in
          if not (narrowOk (st, b, boolDom)) then false
          else if List.null norm then
            let val truth = if evalConstRel (r, rhs) then one else zero
            in if narrowEq (st, b, truth) then propagate st else false end
          else
            let
              val g = List.foldl (fn ((c, _), acc) => gcd (c, acc)) zero norm
            in
              if (r = Eq orelse r = Neq) andalso IntInf.mod (rhs, g) <> zero then
                let val truth = if r = Neq then one else zero
                in if narrowEq (st, b, truth) then propagate st else false end
              else
                let
                  val vec = Vector.fromList norm
                  val n = Vector.length vec
                  val vars = b :: List.map #2 norm

                  (* Check entailment / disentailment of norm r rhs from current bounds.
                     Returns SOME true (entailed), SOME false (disentailed), or NONE. *)
                  fun checkStatus st =
                    let
                      fun gather (i, negInf, loSum, posInf, hiSum) =
                        if i >= n then (negInf, loSum, posInf, hiSum)
                        else
                          let
                            val (c, v) = Vector.sub (vec, i)
                            val (negInf', loSum') =
                              case termMin (st, c, v) of
                                D.Finite x => (negInf, IntInf.+ (loSum, x))
                              | _ => (true, loSum)
                            val (posInf', hiSum') =
                              case termMax (st, c, v) of
                                D.Finite x => (posInf, IntInf.+ (hiSum, x))
                              | _ => (true, hiSum)
                          in
                            gather (i + 1, negInf', loSum', posInf', hiSum')
                          end
                      val (hasNeg, lo, hasPos, hi) = gather (0, false, zero, false, zero)
                      val exact = not hasNeg andalso not hasPos andalso lo = hi
                    in
                      case r of
                        Eq =>
                          if exact then SOME (lo = rhs)
                          else if (not hasNeg andalso IntInf.> (lo, rhs))
                                  orelse (not hasPos andalso IntInf.< (hi, rhs)) then SOME false
                          else if n = 1 then
                            let
                              val (c, v) = Vector.sub (vec, 0)
                            in
                              if IntInf.mod (rhs, c) <> zero
                                 orelse not (D.member (Array.sub (!(#doms st), v), IntInf.div (rhs, c)))
                              then SOME false
                              else NONE
                            end
                          else NONE
                      | Neq =>
                          if exact then SOME (lo <> rhs)
                          else if (not hasNeg andalso IntInf.> (lo, rhs))
                                  orelse (not hasPos andalso IntInf.< (hi, rhs)) then SOME true
                          else if n = 1 then
                            let
                              val (c, v) = Vector.sub (vec, 0)
                            in
                              if IntInf.mod (rhs, c) <> zero
                                 orelse not (D.member (Array.sub (!(#doms st), v), IntInf.div (rhs, c)))
                              then SOME true
                              else NONE
                            end
                          else NONE
                      | Le =>
                          if not hasPos andalso IntInf.<= (hi, rhs) then SOME true
                          else if not hasNeg andalso IntInf.> (lo, rhs) then SOME false
                          else NONE
                      | Lt =>
                          if not hasPos andalso IntInf.< (hi, rhs) then SOME true
                          else if not hasNeg andalso IntInf.>= (lo, rhs) then SOME false
                          else NONE
                      | Ge =>
                          if not hasNeg andalso IntInf.>= (lo, rhs) then SOME true
                          else if not hasPos andalso IntInf.< (hi, rhs) then SOME false
                          else NONE
                      | Gt =>
                          if not hasNeg andalso IntInf.> (lo, rhs) then SOME true
                          else if not hasPos andalso IntInf.<= (hi, rhs) then SOME false
                          else NONE
                    end

                  fun step st =
                    case D.isSingleton (Array.sub (!(#doms st), b)) of
                      SOME bv =>
                        let val r' = if bv = one then r else negateRel r
                        in if linear (st, norm, r', rhs) then Entailed else Failed end
                    | NONE =>
                        (case checkStatus st of
                           SOME true => if narrowEq (st, b, one) then Entailed else Failed
                         | SOME false => if narrowEq (st, b, zero) then Entailed else Failed
                         | NONE => Keep)
                in
                  addPropagator (st, false, vars, step);
                  propagate st
                end
            end
        end
    end

  fun reifyDomain (st : store, b : var, x : var, target : D.t) : bool =
    let
      val () = (checkVar (st, b); checkVar (st, x))
    in
      if !(#failed st) then false
      else if not (narrowOk (st, b, boolDom)) then false
      else
        let
          fun step st =
            let val dx = Array.sub (!(#doms st), x)
            in
              case D.isSingleton (Array.sub (!(#doms st), b)) of
                SOME bv =>
                  let val mask = if bv = one then target else D.complement target
                  in if narrowOk (st, x, mask) then Entailed else Failed end
              | NONE =>
                  if D.subset (dx, target) then
                    if narrowEq (st, b, one) then Entailed else Failed
                  else if D.disjoint (dx, target) then
                    if narrowEq (st, b, zero) then Entailed else Failed
                  else Keep
            end
        in
          addPropagator (st, false, [b, x], step);
          propagate st
        end
    end

  fun boolNot (st : store, x : var, y : var) : bool =
    (checkVar (st, x); checkVar (st, y);
     if !(#failed st) then false
     else if narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom) then
       linear (st, [(one, x), (one, y)], Eq, one)
     else false)

  fun boolAnd (st : store, r : var, x : var, y : var) : bool =
    let
      val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
    in
      if !(#failed st) then false
      else if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
        false
      else if x = y then
        linear (st, [(one, r), (negOne, x)], Eq, zero)
      else
        let
          fun step st =
            let
              val dr = D.isSingleton (Array.sub (!(#doms st), r))
              val dx = D.isSingleton (Array.sub (!(#doms st), x))
              val dy = D.isSingleton (Array.sub (!(#doms st), y))
            in
              case (dr, dx, dy) of
                (SOME rv, _, _) =>
                  if rv = one then
                    if narrowEq (st, x, one) andalso narrowEq (st, y, one) then Entailed else Failed
                  else
                    (case (dx, dy) of
                       (SOME xv, _) =>
                         if xv = zero then Entailed
                         else if narrowEq (st, y, zero) then Entailed else Failed
                     | (_, SOME yv) =>
                         if yv = zero then Entailed
                         else if narrowEq (st, x, zero) then Entailed else Failed
                     | (NONE, NONE) => Keep)
              | (NONE, SOME xv, _) =>
                  if xv = zero then
                    if narrowEq (st, r, zero) then Entailed else Failed
                  else
                    (case dy of
                       SOME yv => if narrowEq (st, r, yv) then Entailed else Failed
                     | NONE => if linear (st, [(one, r), (negOne, y)], Eq, zero) then Entailed else Failed)
              | (NONE, NONE, SOME yv) =>
                  if yv = zero then
                    if narrowEq (st, r, zero) then Entailed else Failed
                  else
                    if linear (st, [(one, r), (negOne, x)], Eq, zero) then Entailed else Failed
              | (NONE, NONE, NONE) => Keep
            end
        in
          addPropagator (st, false, [r, x, y], step);
          propagate st
        end
    end

  fun boolOr (st : store, r : var, x : var, y : var) : bool =
    let
      val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
    in
      if !(#failed st) then false
      else if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
        false
      else if x = y then
        linear (st, [(one, r), (negOne, x)], Eq, zero)
      else
        let
          fun step st =
            let
              val dr = D.isSingleton (Array.sub (!(#doms st), r))
              val dx = D.isSingleton (Array.sub (!(#doms st), x))
              val dy = D.isSingleton (Array.sub (!(#doms st), y))
            in
              case (dr, dx, dy) of
                (SOME rv, _, _) =>
                  if rv = zero then
                    if narrowEq (st, x, zero) andalso narrowEq (st, y, zero) then Entailed else Failed
                  else
                    (case (dx, dy) of
                       (SOME xv, _) =>
                         if xv = one then Entailed
                         else if narrowEq (st, y, one) then Entailed else Failed
                     | (_, SOME yv) =>
                         if yv = one then Entailed
                         else if narrowEq (st, x, one) then Entailed else Failed
                     | (NONE, NONE) => Keep)
              | (NONE, SOME xv, _) =>
                  if xv = one then
                    if narrowEq (st, r, one) then Entailed else Failed
                  else
                    (case dy of
                       SOME yv => if narrowEq (st, r, yv) then Entailed else Failed
                     | NONE => if linear (st, [(one, r), (negOne, y)], Eq, zero) then Entailed else Failed)
              | (NONE, NONE, SOME yv) =>
                  if yv = one then
                    if narrowEq (st, r, one) then Entailed else Failed
                  else
                    if linear (st, [(one, r), (negOne, x)], Eq, zero) then Entailed else Failed
              | (NONE, NONE, NONE) => Keep
            end
        in
          addPropagator (st, false, [r, x, y], step);
          propagate st
        end
    end

  fun boolXor (st : store, r : var, x : var, y : var) : bool =
    let
      val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
    in
      if !(#failed st) then false
      else if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
        false
      else if x = y then
        if narrowEq (st, r, zero) then propagate st else false
      else if r = x then
        if narrowEq (st, y, zero) then propagate st else false
      else if r = y then
        if narrowEq (st, x, zero) then propagate st else false
      else
        let
          fun xorVal (a : IntInf.int, b : IntInf.int) =
            if IntInf.compare (a, b) = EQUAL then zero else one
          fun step st =
            let
              val dr = D.isSingleton (Array.sub (!(#doms st), r))
              val dx = D.isSingleton (Array.sub (!(#doms st), x))
              val dy = D.isSingleton (Array.sub (!(#doms st), y))
            in
              case (dr, dx, dy) of
                (SOME rv, SOME xv, SOME yv) => if xorVal (xv, yv) = rv then Entailed else Failed
              | (NONE, SOME xv, SOME yv) => if narrowEq (st, r, xorVal (xv, yv)) then Entailed else Failed
              | (SOME rv, NONE, SOME yv) => if narrowEq (st, x, xorVal (rv, yv)) then Entailed else Failed
              | (SOME rv, SOME xv, NONE) => if narrowEq (st, y, xorVal (rv, xv)) then Entailed else Failed
              | (SOME rv, NONE, NONE) =>
                  if rv = zero then
                    if linear (st, [(one, x), (negOne, y)], Eq, zero) then Entailed else Failed
                  else
                    if linear (st, [(one, x), (one, y)], Eq, one) then Entailed else Failed
              | _ => Keep
            end
        in
          addPropagator (st, false, [r, x, y], step);
          propagate st
        end
    end

  fun boolImp (st : store, r : var, x : var, y : var) : bool =
    let
      val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
    in
      if !(#failed st) then false
      else if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
        false
      else if x = y then
        if narrowEq (st, r, one) then propagate st else false
      else if r = x then
        if narrowEq (st, x, one) andalso narrowEq (st, y, one) then propagate st else false
      else if r = y then
        linear (st, [(one, x), (one, y)], Ge, one)
      else
        let
          fun step st =
            let
              val dr = D.isSingleton (Array.sub (!(#doms st), r))
              val dx = D.isSingleton (Array.sub (!(#doms st), x))
              val dy = D.isSingleton (Array.sub (!(#doms st), y))
            in
              case (dr, dx, dy) of
                (SOME rv, _, _) =>
                  if rv = zero then
                    if narrowEq (st, x, one) andalso narrowEq (st, y, zero) then Entailed else Failed
                  else
                    (case (dx, dy) of
                       (SOME xv, _) =>
                         if xv = zero then Entailed
                         else if narrowEq (st, y, one) then Entailed else Failed
                     | (_, SOME yv) =>
                         if yv = one then Entailed
                         else if narrowEq (st, x, zero) then Entailed else Failed
                     | (NONE, NONE) => Keep)
              | (NONE, SOME xv, _) =>
                  if xv = zero then
                    if narrowEq (st, r, one) then Entailed else Failed
                  else
                    (case dy of
                       SOME yv => if narrowEq (st, r, yv) then Entailed else Failed
                     | NONE => if linear (st, [(one, r), (negOne, y)], Eq, zero) then Entailed else Failed)
              | (NONE, NONE, SOME yv) =>
                  if yv = one then
                    if narrowEq (st, r, one) then Entailed else Failed
                  else
                    if linear (st, [(one, r), (one, x)], Eq, one) then Entailed else Failed
              | (NONE, NONE, NONE) => Keep
            end
        in
          addPropagator (st, false, [r, x, y], step);
          propagate st
        end
    end

  fun boolEquiv (st : store, r : var, x : var, y : var) : bool =
    let
      val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
    in
      if !(#failed st) then false
      else if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
        false
      else if x = y then
        if narrowEq (st, r, one) then propagate st else false
      else if r = x then
        if narrowEq (st, y, one) then propagate st else false
      else if r = y then
        if narrowEq (st, x, one) then propagate st else false
      else
        let
          fun eqVal (a : IntInf.int, b : IntInf.int) =
            if IntInf.compare (a, b) = EQUAL then one else zero
          fun step st =
            let
              val dr = D.isSingleton (Array.sub (!(#doms st), r))
              val dx = D.isSingleton (Array.sub (!(#doms st), x))
              val dy = D.isSingleton (Array.sub (!(#doms st), y))
            in
              case (dr, dx, dy) of
                (SOME rv, SOME xv, SOME yv) => if eqVal (xv, yv) = rv then Entailed else Failed
              | (NONE, SOME xv, SOME yv) => if narrowEq (st, r, eqVal (xv, yv)) then Entailed else Failed
              | (SOME rv, NONE, SOME yv) => if narrowEq (st, x, eqVal (rv, yv)) then Entailed else Failed
              | (SOME rv, SOME xv, NONE) => if narrowEq (st, y, eqVal (rv, xv)) then Entailed else Failed
              | (SOME rv, NONE, NONE) =>
                  if rv = one then
                    if linear (st, [(one, x), (negOne, y)], Eq, zero) then Entailed else Failed
                  else
                    if linear (st, [(one, x), (one, y)], Eq, one) then Entailed else Failed
              | _ => Keep
            end
        in
          addPropagator (st, false, [r, x, y], step);
          propagate st
        end
    end

  (* ---- Global constraint: allDifferent ---- *)

  fun allDifferent (st : store, vars : var list) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
    in
      if !(#failed st) then false
      else if hasDupInts vars then (failStore st; false)
      else if List.length vars <= 1 then true
      else
        let
          val vec = Vector.fromList vars
          val n = Vector.length vec
          fun step st =
            let
              fun collect (i, fixed) =
                if i >= n then fixed
                else
                  case D.isSingleton (Array.sub (!(#doms st), Vector.sub (vec, i))) of
                    SOME x => collect (i + 1, x :: fixed)
                  | NONE => collect (i + 1, fixed)
              val fixed = collect (0, [])
              val sortedFixed = ListSort.sort IntInf.compare fixed
              fun hasDupInf (a :: (rest as b :: _)) = IntInf.compare (a, b) = EQUAL orelse hasDupInf rest
                | hasDupInf _ = false
            in
              if hasDupInf sortedFixed then Failed
              else if List.length fixed = n then Entailed
              else if List.null fixed then Keep
              else
                let
                  val fixedDom = D.fromList sortedFixed
                  fun prune i =
                    if i >= n then Keep
                    else
                      let
                        val v = Vector.sub (vec, i)
                        val d = Array.sub (!(#doms st), v)
                      in
                        case D.isSingleton d of
                          SOME _ => prune (i + 1)
                        | NONE =>
                            if narrowOk (st, v, D.diff (d, fixedDom)) then prune (i + 1)
                            else Failed
                      end
                in
                  prune 0
                end
            end
        in
          addPropagator (st, false, vars, step);
          propagate st
        end
    end

  (* ---- Global constraint: allDistinct (Regin 1994 + Hall-interval fallback) ---- *)

  (* Hall-interval bounds filtering on all bounded variables in vec. *)
  fun filterHallIntervals (st : store, vec : var vector) : bool =
    let
      val n = Vector.length vec
      fun gather (i, acc) =
        if i >= n then acc
        else
          let
            val v = Vector.sub (vec, i)
            val d = Array.sub (!(#doms st), v)
          in
            case (D.min d, D.max d) of
              (D.Finite lo, D.Finite hi) => gather (i + 1, (i, lo, hi) :: acc)
            | _ => gather (i + 1, acc)
          end
      val bounded = gather (0, [])
      val byHi = ListSort.sort (fn ((_, _, h1), (_, _, h2)) => IntInf.compare (h1, h2)) bounded
      val distinctLos = ListSort.sortUnique IntInf.compare (List.map #2 bounded)

      fun checkLo [] = true
        | checkLo (lo :: restLos) =
            let
              (* Walk all vars with v_lo >= lo in ascending order of v_hi. *)
              val elig = List.filter (fn (_, l, _) => IntInf.>= (l, lo)) byHi
              val inHallArr = Array.array (n, false)
              fun scan ([], _) = true
                | scan ((idx, _, hi) :: rest, cnt) =
                    let
                      val cnt' = cnt + 1
                      val () = Array.update (inHallArr, idx, true)
                      val atGroupEnd =
                        case rest of
                          (_, _, nextHi) :: _ => nextHi <> hi
                        | [] => true
                    in
                      if not atGroupEnd then scan (rest, cnt')
                      else
                        let val span = IntInf.+ (IntInf.- (hi, lo), one)
                        in
                          if IntInf.< (span, IntInf.fromInt cnt') then false
                          else if span = IntInf.fromInt cnt' then
                            let
                              val hallSet = D.interval (D.Finite lo, D.Finite hi)
                              fun pruneOthers i =
                                if i >= n then true
                                else if Array.sub (inHallArr, i) then pruneOthers (i + 1)
                                else
                                  let
                                    val w = Vector.sub (vec, i)
                                    val dw = Array.sub (!(#doms st), w)
                                  in
                                    if D.disjoint (dw, hallSet) then pruneOthers (i + 1)
                                    else if narrowOk (st, w, D.diff (dw, hallSet)) then pruneOthers (i + 1)
                                    else false
                                  end
                            in
                              if pruneOthers 0 then scan (rest, cnt') else false
                            end
                          else
                            scan (rest, cnt')
                        end
                    end
            in
              if scan (elig, 0) then checkLo restLos else false
            end
    in
      checkLo distinctLos
    end

  (* Regin's (1994) domain-consistent filtering on a vector of bounded variables. *)
  fun reginFilter (st : store, vec : var vector) : prop_status =
    let
      val n = Vector.length vec
    in
      if n <= 1 then
        if n = 0 then Entailed
        else (case D.isSingleton (Array.sub (!(#doms st), Vector.sub (vec, 0))) of
                SOME _ => Entailed | NONE => Keep)
      else
        let
          val lists =
            Vector.tabulate (n, fn i =>
              case D.toList (Array.sub (!(#doms st), Vector.sub (vec, i))) of
                SOME xs => xs
              | NONE => [])
          val allVals = ListSort.sortUnique IntInf.compare (Vector.foldr (fn (xs, acc) => xs @ acc) [] lists)
          val valTable = Vector.fromList allVals
          val m = Vector.length valTable
        in
          if m < n then Failed
          else
            let
              val adj = Array.array (n, [])
              val revAdj = Array.array (m, [])
              fun buildAdj i =
                if i >= n then ()
                else
                  let
                    val js =
                      List.map
                        (fn x =>
                           case BinarySearch.find IntInf.compare (valTable, x) of
                             SOME j => j
                           | NONE => 0)
                        (Vector.sub (lists, i))
                  in
                    Array.update (adj, i, js);
                    List.app (fn j => Array.update (revAdj, j, i :: Array.sub (revAdj, j))) js;
                    buildAdj (i + 1)
                  end
              val () = buildAdj 0

              (* Hopcroft-Karp maximum bipartite matching *)
              val matchVar = Array.array (n, ~1)
              val matchVal = Array.array (m, ~1)
              val dist = Array.array (n, ~1)

              (* Greedy initial matching *)
              fun greedyInit i =
                if i >= n then ()
                else
                  let
                    fun pick [] = ()
                      | pick (j :: js) =
                          if Array.sub (matchVal, j) = ~1 then
                            (Array.update (matchVar, i, j); Array.update (matchVal, j, i))
                          else pick js
                  in
                    pick (Array.sub (adj, i));
                    greedyInit (i + 1)
                  end
              val () = greedyInit 0

              val bfsBuf = Array.array (n, 0)

              fun bfs () : bool =
                let
                  val head = ref 0
                  val tail = ref 0
                  val found = ref false
                  fun init i =
                    if i >= n then ()
                    else
                      (if Array.sub (matchVar, i) = ~1 then
                         (Array.update (dist, i, 0);
                          Array.update (bfsBuf, !tail, i);
                          tail := !tail + 1)
                       else Array.update (dist, i, ~1);
                       init (i + 1))
                  val () = init 0
                  fun loop () =
                    if !head >= !tail then !found
                    else
                      let
                        val u = Array.sub (bfsBuf, !head)
                        val () = head := !head + 1
                        val du = Array.sub (dist, u)
                      in
                        List.app
                          (fn j =>
                             let val w = Array.sub (matchVal, j)
                             in
                               if w = ~1 then found := true
                               else if Array.sub (dist, w) = ~1 then
                                 (Array.update (dist, w, du + 1);
                                  Array.update (bfsBuf, !tail, w);
                                  tail := !tail + 1)
                               else ()
                             end)
                          (Array.sub (adj, u));
                        loop ()
                      end
                in
                  loop ()
                end

              fun dfs (u : int) : bool =
                let
                  val du = Array.sub (dist, u)
                  fun try [] = (Array.update (dist, u, ~1); false)
                    | try (j :: js) =
                        let val w = Array.sub (matchVal, j)
                        in
                          if w = ~1 orelse (Array.sub (dist, w) = du + 1 andalso dfs w) then
                            (Array.update (matchVar, u, j);
                             Array.update (matchVal, j, u);
                             true)
                          else try js
                        end
                in
                  try (Array.sub (adj, u))
                end

              fun hopcroftKarp () =
                if not (bfs ()) then ()
                else
                  let
                    fun aug i =
                      if i >= n then ()
                      else (if Array.sub (matchVar, i) = ~1 then ignore (dfs i) else (); aug (i + 1))
                  in
                    aug 0;
                    hopcroftKarp ()
                  end

              val () = hopcroftKarp ()

              fun allMatched i =
                if i >= n then true
                else Array.sub (matchVar, i) <> ~1 andalso allMatched (i + 1)
            in
              if not (allMatched 0) then Failed
              else
                let
                  (* BFS in reverse residual graph D_M^rev from all free values *)
                  val totalNodes = n + m
                  val reachFree = Array.array (totalNodes, false)
                  val rBuf = Array.array (totalNodes, 0)
                  val rHead = ref 0
                  val rTail = ref 0
                  fun seedFree j =
                    if j >= m then ()
                    else
                      (if Array.sub (matchVal, j) = ~1 then
                         (Array.update (reachFree, n + j, true);
                          Array.update (rBuf, !rTail, n + j);
                          rTail := !rTail + 1)
                       else ();
                       seedFree (j + 1))
                  val () = seedFree 0

                  fun bfsFree () =
                    if !rHead >= !rTail then ()
                    else
                      let
                        val u = Array.sub (rBuf, !rHead)
                        val () = rHead := !rHead + 1
                      in
                        if u >= n then
                          let val j = u - n
                          in
                            List.app
                              (fn i =>
                                 if Array.sub (matchVar, i) <> j andalso not (Array.sub (reachFree, i)) then
                                   (Array.update (reachFree, i, true);
                                    Array.update (rBuf, !rTail, i);
                                    rTail := !rTail + 1)
                                 else ())
                              (Array.sub (revAdj, j))
                          end
                        else
                          let val mj = n + Array.sub (matchVar, u)
                          in
                            if not (Array.sub (reachFree, mj)) then
                              (Array.update (reachFree, mj, true);
                               Array.update (rBuf, !rTail, mj);
                               rTail := !rTail + 1)
                            else ()
                          end;
                        bfsFree ()
                      end
                  val () = bfsFree ()

                  (* Tarjan SCC on forward residual graph D_M:
                     var i -> n + j for j <> matchVar[i]
                     val n + j -> matchVal[j] when matched *)
                  fun dmNeighbors u =
                    if u < n then
                      let val mj = Array.sub (matchVar, u)
                      in
                        List.foldr
                          (fn (j, acc) => if j = mj then acc else (n + j) :: acc)
                          [] (Array.sub (adj, u))
                      end
                    else
                      let val mv = Array.sub (matchVal, u - n)
                      in if mv = ~1 then [] else [mv] end

                  val (_, comp) = DigraphOrder.sccInt (totalNodes, dmNeighbors)

                  fun filterVars (i, allFixed) =
                    if i >= n then
                      if allFixed then Entailed else Keep
                    else
                      let
                        val v = Vector.sub (vec, i)
                        val mj = Array.sub (matchVar, i)
                        val ci = Array.sub (comp, i)
                        val kept =
                          List.foldr
                            (fn (j, acc) =>
                               if j = mj
                                  orelse Array.sub (reachFree, n + j)
                                  orelse ci = Array.sub (comp, n + j)
                               then Vector.sub (valTable, j) :: acc
                               else acc)
                            [] (Array.sub (adj, i))
                        val newDom = D.fromList kept
                      in
                        if not (narrowOk (st, v, newDom)) then Failed
                        else
                          let val fixed = Option.isSome (D.isSingleton (Array.sub (!(#doms st), v)))
                          in filterVars (i + 1, allFixed andalso fixed) end
                      end
                in
                  filterVars (0, true)
                end
            end
        end
    end

  fun allDistinct (st : store, vars : var list) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
    in
      if !(#failed st) then false
      else if hasDupInts vars then (failStore st; false)
      else if List.length vars <= 1 then true
      else
        let
          val vec = Vector.fromList vars
          val n = Vector.length vec
            fun step st =
              let
                (* First remove singletons across all vars (handles unbounded too). *)
                fun collectFixed (i, acc) =
                  if i >= n then acc
                  else
                    case D.isSingleton (Array.sub (!(#doms st), Vector.sub (vec, i))) of
                      SOME x => collectFixed (i + 1, x :: acc)
                    | NONE => collectFixed (i + 1, acc)
                val fixed = ListSort.sort IntInf.compare (collectFixed (0, []))
                fun hasDupInf (a :: (rest as b :: _)) = IntInf.compare (a, b) = EQUAL orelse hasDupInf rest
                  | hasDupInf _ = false
              in
                if hasDupInf fixed then Failed
                else if List.length fixed = n then Entailed
                else
                  let
                    val fixedOk =
                      if List.null fixed then true
                      else
                        let
                          val fDom = D.fromList fixed
                          fun rm i =
                            if i >= n then true
                            else
                              let
                                val v = Vector.sub (vec, i)
                                val d = Array.sub (!(#doms st), v)
                              in
                                case D.isSingleton d of
                                  SOME _ => rm (i + 1)
                                | NONE =>
                                    if narrowOk (st, v, D.diff (d, fDom)) then rm (i + 1) else false
                              end
                        in
                          rm 0
                        end
                  in
                    if not fixedOk then Failed
                    else
                      let
                        (* Partition into small bounded vars for Regin vs unbounded/huge *)
                        fun scan (i, smallAcc, totalEdges, allSmall) =
                          if i >= n then (List.rev smallAcc, totalEdges, allSmall)
                          else
                            let
                              val v = Vector.sub (vec, i)
                              val d = Array.sub (!(#doms st), v)
                            in
                              case D.size d of
                                SOME sz =>
                                  if IntInf.<= (sz, reginVarDomCap)
                                     andalso IntInf.<= (IntInf.+ (totalEdges, sz), reginEdgeBudget)
                                  then scan (i + 1, v :: smallAcc, IntInf.+ (totalEdges, sz), allSmall)
                                  else scan (i + 1, smallAcc, totalEdges, false)
                              | NONE => scan (i + 1, smallAcc, totalEdges, false)
                            end
                        val (smallVars, _, allSmall) = scan (0, [], zero, true)
                      in
                        if allSmall then
                          reginFilter (st, vec)
                        else
                          let
                            val hallOk = filterHallIntervals (st, vec)
                          in
                            if not hallOk then Failed
                            else if List.length smallVars >= 2 then
                              (case reginFilter (st, Vector.fromList smallVars) of
                                 Failed => Failed
                               | _ => Keep)
                            else Keep
                          end
                      end
                  end
              end
        in
          addPropagator (st, true, vars, step);
          propagate st
        end
    end

  (* ---- Global constraint: globalCardinality (counting + Dinic flow + SCC) ---- *)

  fun globalCardinality (st : store, vars : var list, counts : (IntInf.int * var) list, closed : bool) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
      val () = List.app (fn (_, c) => checkVar (st, c)) counts
    in
      if !(#failed st) then false
      else
        let
          val n = List.length vars
        val nInf = IntInf.fromInt n

        (* Sort counts by key and equate duplicate keys *)
        val sortedCounts = ListSort.sort (fn ((k1, _), (k2, _)) => IntInf.compare (k1, k2)) counts
        fun dedupCounts ([], acc) = SOME (List.rev acc)
          | dedupCounts ((k, c) :: rest, []) = dedupCounts (rest, [(k, c)])
          | dedupCounts ((k, c) :: rest, (k0, c0) :: acc) =
              if IntInf.compare (k, k0) = EQUAL then
                if linear (st, [(one, c), (negOne, c0)], Eq, zero) then
                  dedupCounts (rest, (k0, c0) :: acc)
                else NONE
              else dedupCounts (rest, (k, c) :: (k0, c0) :: acc)
      in
        case dedupCounts (sortedCounts, []) of
          NONE => false
        | SOME uCounts =>
            let
              val keys = List.map #1 uCounts
              val countVars = List.map #2 uCounts
              val keyDom = D.fromList keys
              val countRange = D.interval (D.Finite zero, D.Finite nInf)
              val okCounts = List.all (fn c => narrowOk (st, c, countRange)) countVars
              val okClosed =
                if closed then List.all (fn v => narrowOk (st, v, keyDom)) vars else true
              val sumRel = if closed then Eq else Le
            in
              if not (okCounts andalso okClosed) then false
              else if not (linear (st, List.map (fn c => (one, c)) countVars, sumRel, nInf)) then false
              else if n = 0 then
                (* Every count must be 0 *)
                if List.all (fn c => narrowEq (st, c, zero)) countVars then propagate st else false
              else
                let
                  val varVec = Vector.fromList vars
                  val keyVec = Vector.fromList keys
                  val cntVec = Vector.fromList countVars
                  val m = Vector.length keyVec
                  val watchVars = vars @ countVars

                  fun step st =
                    let
                      (* Pass 1: exact mandatory / possible counting bounds *)
                      fun pass1 j =
                        if j >= m then true
                        else
                          let
                            val k = Vector.sub (keyVec, j)
                            val cVar = Vector.sub (cntVec, j)
                            fun countLoop (i, mand, poss) =
                              if i >= n then (mand, poss)
                              else
                                let val d = Array.sub (!(#doms st), Vector.sub (varVec, i))
                                in
                                  case D.isSingleton d of
                                    SOME x =>
                                      if x = k then countLoop (i + 1, mand + 1, poss + 1)
                                      else countLoop (i + 1, mand, poss)
                                  | NONE =>
                                      if D.member (d, k) then countLoop (i + 1, mand, poss + 1)
                                      else countLoop (i + 1, mand, poss)
                                end
                            val (mand, poss) = countLoop (0, 0, 0)
                          in
                            if not (narrowOk (st, cVar, D.interval (D.Finite (IntInf.fromInt mand),
                                                                    D.Finite (IntInf.fromInt poss))))
                            then false
                            else
                              let
                                val dc = Array.sub (!(#doms st), cVar)
                                val cMin = case D.min dc of D.Finite x => IntInf.toInt x | _ => 0
                                val cMax = case D.max dc of D.Finite x => IntInf.toInt x | _ => n
                                val okForce =
                                  if poss = cMin then
                                    let
                                      fun force i =
                                        if i >= n then true
                                        else
                                          let
                                            val v = Vector.sub (varVec, i)
                                            val d = Array.sub (!(#doms st), v)
                                          in
                                            if D.member (d, k) then
                                              if narrowEq (st, v, k) then force (i + 1) else false
                                            else force (i + 1)
                                          end
                                    in
                                      force 0
                                    end
                                  else true
                                val okPrune =
                                  if not okForce then false
                                  else if mand = cMax then
                                    let
                                      fun prune i =
                                        if i >= n then true
                                        else
                                          let
                                            val v = Vector.sub (varVec, i)
                                            val d = Array.sub (!(#doms st), v)
                                          in
                                            case D.isSingleton d of
                                              SOME _ => prune (i + 1)
                                            | NONE =>
                                                if D.member (d, k) then
                                                  if narrowNeq (st, v, k) then prune (i + 1) else false
                                                else prune (i + 1)
                                          end
                                    in
                                      prune 0
                                    end
                                  else true
                              in
                                if okPrune then pass1 (j + 1) else false
                              end
                          end
                    in
                      if not (pass1 0) then Failed
                      else if m = 0 then
                        (* No tracked keys and not closed (closed already failed if n > 0) *)
                        Entailed
                      else
                        (* Pass 2: Dinic max-flow feasibility + residual SCC filtering *)
                        let
                          val hasOther = not closed
                          val otherNode = n + m
                          val tNode = n + m + (if hasOther then 1 else 0)
                          val ssNode = tNode + 1
                          val ttNode = tNode + 2
                          val numNodes = ttNode + 1

                          val eTo = ref (Array.array (64, 0))
                          val eCap = ref (Array.array (64, 0))
                          val eFlow = ref (Array.array (64, 0))
                          val eRev = ref (Array.array (64, 0))
                          val eCnt = ref 0
                          val gAdj = Array.array (numNodes, [])

                          fun addEdge (u, v, cap) =
                            let
                              val e = !eCnt
                              val r = e + 1
                              val () = growArray (eTo, r + 1, 0)
                              val () = growArray (eCap, r + 1, 0)
                              val () = growArray (eFlow, r + 1, 0)
                              val () = growArray (eRev, r + 1, 0)
                            in
                              Array.update (!eTo, e, v);
                              Array.update (!eCap, e, cap);
                              Array.update (!eFlow, e, 0);
                              Array.update (!eRev, e, r);
                              Array.update (!eTo, r, u);
                              Array.update (!eCap, r, 0);
                              Array.update (!eFlow, r, 0);
                              Array.update (!eRev, r, e);
                              Array.update (gAdj, u, e :: Array.sub (gAdj, u));
                              Array.update (gAdj, v, r :: Array.sub (gAdj, v));
                              eCnt := r + 1;
                              e
                            end

                          val varValEdges = ref []
                          val varOtherEdges = ref []

                          fun addVarEdges i =
                            if i >= n then ()
                            else
                              let
                                val () = ignore (addEdge (ssNode, i, 1))
                                val d = Array.sub (!(#doms st), Vector.sub (varVec, i))
                                fun addKeys j =
                                  if j >= m then ()
                                  else
                                    (if D.member (d, Vector.sub (keyVec, j)) then
                                       let val e = addEdge (i, n + j, 1)
                                       in varValEdges := (i, j, e) :: !varValEdges end
                                     else ();
                                     addKeys (j + 1))
                                val () = addKeys 0
                                val () =
                                  if hasOther andalso not (D.subset (d, keyDom)) then
                                    let val e = addEdge (i, otherNode, 1)
                                    in varOtherEdges := (i, e) :: !varOtherEdges end
                                  else ()
                              in
                                addVarEdges (i + 1)
                              end
                          val () = addVarEdges 0

                          val sumLo = ref 0
                          fun addKeyCaps j =
                            if j >= m then ()
                            else
                              let
                                val dc = Array.sub (!(#doms st), Vector.sub (cntVec, j))
                                val l = case D.min dc of D.Finite x => IntInf.toInt x | _ => 0
                                val u = case D.max dc of D.Finite x => IntInf.toInt x | _ => n
                              in
                                sumLo := !sumLo + l;
                                if l > 0 then ignore (addEdge (n + j, ttNode, l)) else ();
                                if u > l then ignore (addEdge (n + j, tNode, u - l)) else ();
                                addKeyCaps (j + 1)
                              end
                          val () = addKeyCaps 0
                          val () = if hasOther then ignore (addEdge (otherNode, tNode, n)) else ()
                          val remCap = n - !sumLo
                        in
                          if remCap < 0 then Failed
                          else
                            let
                              val () = if remCap > 0 then ignore (addEdge (tNode, ttNode, remCap)) else ()
                              (* Reverse adjacency lists to keep edge order deterministic *)
                              val () =
                                let
                                  fun revAll i =
                                    if i >= numNodes then ()
                                    else (Array.update (gAdj, i, List.rev (Array.sub (gAdj, i))); revAll (i + 1))
                                in
                                  revAll 0
                                end

                              (* Dinic max-flow from ssNode to ttNode *)
                              val level = Array.array (numNodes, ~1)
                              val qBuf = Array.array (numNodes, 0)
                              val iterArr = Array.array (numNodes, [])

                              fun bfsLevel () =
                                let
                                  fun clr i = if i >= numNodes then () else (Array.update (level, i, ~1); clr (i + 1))
                                  val () = clr 0
                                  val head = ref 0
                                  val tail = ref 1
                                  val () = Array.update (level, ssNode, 0)
                                  val () = Array.update (qBuf, 0, ssNode)
                                  val toArr = !eTo
                                  val capArr = !eCap
                                  val flowArr = !eFlow
                                  fun loop () =
                                    if !head >= !tail then Array.sub (level, ttNode) <> ~1
                                    else
                                      let
                                        val u = Array.sub (qBuf, !head)
                                        val () = head := !head + 1
                                        val lu = Array.sub (level, u)
                                      in
                                        List.app
                                          (fn e =>
                                             if Array.sub (capArr, e) - Array.sub (flowArr, e) > 0 then
                                               let val v = Array.sub (toArr, e)
                                               in
                                                 if Array.sub (level, v) = ~1 then
                                                   (Array.update (level, v, lu + 1);
                                                    Array.update (qBuf, !tail, v);
                                                    tail := !tail + 1)
                                                 else ()
                                               end
                                             else ())
                                          (Array.sub (gAdj, u));
                                        loop ()
                                      end
                                in
                                  loop ()
                                end

                              fun dfsPush (u, pushed) =
                                if u = ttNode orelse pushed = 0 then pushed
                                else
                                  let
                                    val toArr = !eTo
                                    val capArr = !eCap
                                    val flowArr = !eFlow
                                    val revArr = !eRev
                                    val lu = Array.sub (level, u)
                                    fun try [] = (Array.update (iterArr, u, []); 0)
                                      | try (e :: es) =
                                          let
                                            val () = Array.update (iterArr, u, e :: es)
                                            val rem = Array.sub (capArr, e) - Array.sub (flowArr, e)
                                            val v = Array.sub (toArr, e)
                                          in
                                            if rem > 0 andalso Array.sub (level, v) = lu + 1 then
                                              let val tr = dfsPush (v, Int.min (pushed, rem))
                                              in
                                                if tr > 0 then
                                                  let val re = Array.sub (revArr, e)
                                                  in
                                                    Array.update (flowArr, e, Array.sub (flowArr, e) + tr);
                                                    Array.update (flowArr, re, Array.sub (flowArr, re) - tr);
                                                    tr
                                                  end
                                                else try es
                                              end
                                            else try es
                                          end
                                  in
                                    try (Array.sub (iterArr, u))
                                  end

                              fun dinic accFlow =
                                if not (bfsLevel ()) then accFlow
                                else
                                  let
                                    fun resetIter i =
                                      if i >= numNodes then ()
                                      else (Array.update (iterArr, i, Array.sub (gAdj, i)); resetIter (i + 1))
                                    val () = resetIter 0
                                    fun pushAll f =
                                      let val p = dfsPush (ssNode, n)
                                      in if p = 0 then f else pushAll (f + p) end
                                  in
                                    dinic (pushAll accFlow)
                                  end

                              val maxFlow = dinic 0
                            in
                              if maxFlow < n then Failed
                              else
                                let
                                  (* Residual SCC on nodes 0..tNode (excluding ssNode, ttNode) *)
                                  val toArr = !eTo
                                  val capArr = !eCap
                                  val flowArr = !eFlow
                                  fun resNeighbors u =
                                    List.foldr
                                      (fn (e, acc) =>
                                         let val v = Array.sub (toArr, e)
                                         in
                                           if v <= tNode andalso Array.sub (capArr, e) - Array.sub (flowArr, e) > 0
                                           then v :: acc
                                           else acc
                                         end)
                                      [] (Array.sub (gAdj, u))
                                  val (_, comp) = DigraphOrder.sccInt (tNode + 1, resNeighbors)

                                  fun filterValEdges [] = true
                                    | filterValEdges ((i, j, e) :: rest) =
                                        if Array.sub (comp, i) = Array.sub (comp, n + j) then
                                          filterValEdges rest
                                        else
                                          let
                                            val v = Vector.sub (varVec, i)
                                            val k = Vector.sub (keyVec, j)
                                            val ok =
                                              if Array.sub (flowArr, e) = 0 then narrowNeq (st, v, k)
                                              else narrowEq (st, v, k)
                                          in
                                            if ok then filterValEdges rest else false
                                          end

                                  fun filterOtherEdges [] = true
                                    | filterOtherEdges ((i, e) :: rest) =
                                        if Array.sub (comp, i) = Array.sub (comp, otherNode) then
                                          filterOtherEdges rest
                                        else
                                          let
                                            val v = Vector.sub (varVec, i)
                                            val ok =
                                              if Array.sub (flowArr, e) = 0 then narrowOk (st, v, keyDom)
                                              else narrowOk (st, v, D.diff (Array.sub (!(#doms st), v), keyDom))
                                          in
                                            if ok then filterOtherEdges rest else false
                                          end
                                in
                                  if not (filterValEdges (!varValEdges)) then Failed
                                  else if not (filterOtherEdges (!varOtherEdges)) then Failed
                                  else
                                    let
                                      fun allVarsFixed i =
                                        if i >= n then true
                                        else Option.isSome (D.isSingleton (Array.sub (!(#doms st), Vector.sub (varVec, i))))
                                             andalso allVarsFixed (i + 1)
                                      fun allCntsFixed j =
                                        if j >= m then true
                                        else Option.isSome (D.isSingleton (Array.sub (!(#doms st), Vector.sub (cntVec, j))))
                                             andalso allCntsFixed (j + 1)
                                    in
                                      if allVarsFixed 0 andalso allCntsFixed 0 then
                                        (* Verify exact counts *)
                                        let
                                          fun verify j =
                                            if j >= m then Entailed
                                            else
                                              let
                                                val k = Vector.sub (keyVec, j)
                                                val expected =
                                                  case D.isSingleton (Array.sub (!(#doms st), Vector.sub (cntVec, j))) of
                                                    SOME x => x | NONE => negOne
                                                fun cnt (i, acc) =
                                                  if i >= n then acc
                                                  else
                                                    case D.isSingleton (Array.sub (!(#doms st), Vector.sub (varVec, i))) of
                                                      SOME x => if x = k then cnt (i + 1, IntInf.+ (acc, one)) else cnt (i + 1, acc)
                                                    | NONE => cnt (i + 1, acc)
                                              in
                                                if cnt (0, zero) = expected then verify (j + 1) else Failed
                                              end
                                        in
                                          verify 0
                                        end
                                      else Keep
                                    end
                                end
                            end
                        end
                    end
                in
                  addPropagator (st, true, watchVars, step);
                  propagate st
                end
            end
        end
    end

  (* ---- Global constraint: element (1-based indexing) ---- *)

  fun element (st : store, idx : var, arr : var vector, valVar : var) : bool =
    let
      val () = checkVar (st, idx)
      val () = checkVar (st, valVar)
      val () = Vector.app (fn v => checkVar (st, v)) arr
      val n = Vector.length arr
    in
      if !(#failed st) then false
      else if n = 0 then (failStore st; false)
      else if not (narrowOk (st, idx, D.interval (D.Finite one, D.Finite (IntInf.fromInt n)))) then false
      else
        let
          val watchVars = idx :: valVar :: Vector.foldr op:: [] arr
          fun step st =
            let
              val dIdx = Array.sub (!(#doms st), idx)
              val dVal = Array.sub (!(#doms st), valVar)
              val idxVals =
                case D.toList dIdx of
                  SOME xs => xs
                | NONE => []
              fun scan ([], suppIdx, suppIvs) = (suppIdx, D.fromIntervals suppIvs)
                | scan (kInf :: rest, suppIdx, suppIvs) =
                    let
                      val k = IntInf.toInt kInf
                      val elemVar = Vector.sub (arr, k - 1)
                      val kDom = D.singleton kInf
                      val effElem = if elemVar = idx then kDom else Array.sub (!(#doms st), elemVar)
                      val effVal = if valVar = idx then kDom else dVal
                    in
                      if D.disjoint (effElem, effVal) then
                        scan (rest, suppIdx, suppIvs)
                      else
                        let val contrib = if valVar = idx then D.inter (effElem, kDom) else effElem
                        in scan (rest, kInf :: suppIdx, D.intervals contrib @ suppIvs) end
                    end
              val (suppIdx, suppVal) = scan (idxVals, [], [])
            in
              if List.null suppIdx then Failed
              else if not (narrowOk (st, idx, D.fromList suppIdx)) then Failed
              else if not (narrowOk (st, valVar, suppVal)) then Failed
              else
                case D.isSingleton (Array.sub (!(#doms st), idx)) of
                  NONE => Keep
                | SOME kInf =>
                    let
                      val elemVar = Vector.sub (arr, IntInf.toInt kInf - 1)
                      val dElem = Array.sub (!(#doms st), elemVar)
                      val dVal' = Array.sub (!(#doms st), valVar)
                      val both = D.inter (dElem, dVal')
                    in
                      if not (narrowOk (st, elemVar, both)) then Failed
                      else if not (narrowOk (st, valVar, both)) then Failed
                      else if elemVar = valVar then Entailed
                      else
                        case (D.isSingleton (Array.sub (!(#doms st), elemVar)),
                              D.isSingleton (Array.sub (!(#doms st), valVar))) of
                          (SOME a, SOME b) => if a = b then Entailed else Failed
                        | _ => Keep
                    end
            end
        in
          addPropagator (st, false, watchVars, step);
          propagate st
        end
    end

  (* ---- Global constraint: tuplesIn (trail-reversible STR2) ---- *)

  fun compareIntInfList ([], []) = EQUAL
    | compareIntInfList ([], _ :: _) = LESS
    | compareIntInfList (_ :: _, []) = GREATER
    | compareIntInfList (a :: xs, b :: ys) =
        case IntInf.compare (a, b) of
          EQUAL => compareIntInfList (xs, ys)
        | ord => ord

  fun tuplesIn (st : store, rows : var list list, tuples : IntInf.int list list) : bool =
    let
      val () = List.app (fn row => List.app (fn v => checkVar (st, v)) row) rows
    in
      if !(#failed st) then false
      else if List.null rows then true
      else
        let
          val uniqTuples = ListSort.sortUnique compareIntInfList tuples

            fun postRow (row : var list) : bool =
              let
                val rowVec = Vector.fromList row
                val k = Vector.length rowVec

                (* Pre-filter tuples: right arity AND consistent on repeated vars in row *)
                fun tupleConsistent (tVec : IntInf.int vector) : bool =
                  let
                    fun checkI i =
                      if i >= k then true
                      else
                        let
                          val vi = Vector.sub (rowVec, i)
                          val ti = Vector.sub (tVec, i)
                          fun checkJ j =
                            if j >= k then true
                            else if Vector.sub (rowVec, j) = vi andalso Vector.sub (tVec, j) <> ti then false
                            else checkJ (j + 1)
                        in
                          checkJ (i + 1) andalso checkI (i + 1)
                        end
                  in
                    checkI 0
                  end

                val validTups =
                  List.foldr
                    (fn (t, acc) =>
                       if List.length t = k then
                         let val tv = Vector.fromList t
                         in if tupleConsistent tv then tv :: acc else acc end
                       else acc)
                    [] uniqTuples
                val tupVec = Vector.fromList validTups
                val numTups = Vector.length tupVec
              in
                if numTups = 0 then (failStore st; false)
                else if k = 0 then true
                else
                  let
                    val active = Array.tabulate (numTups, fn i => i)
                    val limit = ref numTups

                    fun step st =
                      let
                        val oldLimit = !limit
                        val supp = Array.array (k, [])
                        val doms = !(#doms st)
                        val fixedCols =
                          Array.tabulate (k, fn i =>
                            Option.isSome (D.isSingleton (Array.sub (doms, Vector.sub (rowVec, i)))))

                        fun tupValid (tVec : IntInf.int vector) : bool =
                          let
                            fun col i =
                              if i >= k then true
                              else D.member (Array.sub (doms, Vector.sub (rowVec, i)), Vector.sub (tVec, i))
                                   andalso col (i + 1)
                          in
                            col 0
                          end

                        fun recordSupp (tVec : IntInf.int vector) : unit =
                          let
                            fun col i =
                              if i >= k then ()
                              else
                                (if not (Array.sub (fixedCols, i)) then
                                   Array.update (supp, i, Vector.sub (tVec, i) :: Array.sub (supp, i))
                                 else ();
                                 col (i + 1))
                          in
                            col 0
                          end

                        fun scan i =
                          if i >= !limit then ()
                          else
                            let
                              val idx = Array.sub (active, i)
                              val tv = Vector.sub (tupVec, idx)
                            in
                              if tupValid tv then
                                (recordSupp tv; scan (i + 1))
                              else
                                let val last = !limit - 1
                                in
                                  Array.update (active, i, Array.sub (active, last));
                                  Array.update (active, last, idx);
                                  limit := last;
                                  scan i
                                end
                            end
                        val () = scan 0
                        val newLimit = !limit
                        val () =
                          if newLimit < oldLimit then
                            pushTrail (st, CustomUndo (fn () => limit := oldLimit))
                          else ()
                      in
                        if newLimit = 0 then Failed
                        else
                          let
                            fun pruneCols (i, allFixed) =
                              if i >= k then
                                if allFixed then Entailed else Keep
                              else if Array.sub (fixedCols, i) then
                                pruneCols (i + 1, allFixed)
                              else
                                let
                                  val v = Vector.sub (rowVec, i)
                                  val newDom = D.fromList (Array.sub (supp, i))
                                in
                                  if not (narrowOk (st, v, newDom)) then Failed
                                  else
                                    let val fixed = Option.isSome (D.isSingleton (Array.sub (!(#doms st), v)))
                                    in pruneCols (i + 1, allFixed andalso fixed) end
                                end
                          in
                            pruneCols (0, true)
                          end
                      end
                  in
                    addPropagator (st, true, row, step);
                    true
                  end
              end

            fun postAll [] = propagate st
              | postAll (r :: rs) = if postRow r then postAll rs else false
          in
            postAll rows
          end
    end

  (* ---- Global constraint: cumulative (time-table + energetic check) ---- *)

  fun cumulative (st : store, tasks : {start : var, dur : var, end_ : var, height : var} list, limit : var) : bool =
    let
      val () = checkVar (st, limit)
      val () =
        List.app
          (fn {start, dur, end_, height} =>
             (checkVar (st, start); checkVar (st, dur); checkVar (st, end_); checkVar (st, height)))
          tasks
    in
      if !(#failed st) then false
      else if not (narrowBelow (st, limit, zero)) then false
      else if List.null tasks then propagate st
      else
        let
          fun initTasks [] = true
              | initTasks ({start, dur, end_, height} :: rest) =
                  narrowBelow (st, dur, zero)
                  andalso narrowBelow (st, height, zero)
                  andalso linear (st, [(one, start), (one, dur), (negOne, end_)], Eq, zero)
                  andalso initTasks rest
          in
            if not (initTasks tasks) then false
            else
              let
                val taskVec = Vector.fromList tasks
                val n = Vector.length taskVec
                val watchVars =
                  limit :: List.foldr
                             (fn ({start, dur, end_, height}, acc) => start :: dur :: end_ :: height :: acc)
                             [] tasks

                fun step st =
                  let
                    val doms = !(#doms st)
                    (* Extract compulsory parts and sweep-line events *)
                    val events = ref []
                    val hasComp = Array.array (n, false)
                    val compLo = Array.array (n, zero)
                    val compHi = Array.array (n, zero)
                    val hMins = Array.array (n, zero)
                    val dMins = Array.array (n, zero)
                    val allFixed = ref (Option.isSome (D.isSingleton (Array.sub (doms, limit))))

                    fun gather i =
                      if i >= n then ()
                      else
                        let
                          val {start, dur, end_, height} = Vector.sub (taskVec, i)
                          val dS = Array.sub (doms, start)
                          val dD = Array.sub (doms, dur)
                          val dE = Array.sub (doms, end_)
                          val dH = Array.sub (doms, height)
                          val () =
                            if !allFixed then
                              allFixed :=
                                (Option.isSome (D.isSingleton dS)
                                 andalso Option.isSome (D.isSingleton dD)
                                 andalso Option.isSome (D.isSingleton dE)
                                 andalso Option.isSome (D.isSingleton dH))
                            else ()
                          val dmin = case D.min dD of D.Finite x => x | _ => zero
                          val hmin = case D.min dH of D.Finite x => x | _ => zero
                        in
                          Array.update (dMins, i, dmin);
                          Array.update (hMins, i, hmin);
                          (case (D.max dS, D.min dE) of
                             (D.Finite lst, D.Finite ect) =>
                               if IntInf.< (lst, ect) andalso IntInf.> (hmin, zero) then
                                 (Array.update (hasComp, i, true);
                                  Array.update (compLo, i, lst);
                                  Array.update (compHi, i, ect);
                                  events := (lst, hmin) :: (ect, IntInf.~ hmin) :: !events)
                               else ()
                           | _ => ());
                          gather (i + 1)
                        end
                    val () = gather 0

                    (* Build piecewise-constant profile segments (tLo, tHi, used) *)
                    val sortedEvs =
                      ListSort.sort (fn ((t1, _), (t2, _)) => IntInf.compare (t1, t2)) (!events)

                    fun buildProfile ([], _, _, peak, acc) = (peak, List.rev acc)
                      | buildProfile ((t, delta) :: rest, curT, curH, peak, acc) =
                          let
                            fun consumeSame ([], dAcc) = ([], dAcc)
                              | consumeSame ((t', d') :: rs, dAcc) =
                                  if t' = t then consumeSame (rs, IntInf.+ (dAcc, d'))
                                  else ((t', d') :: rs, dAcc)
                            val (rest', totalDelta) = consumeSame (rest, delta)
                            val acc' =
                              if IntInf.> (curH, zero) andalso IntInf.< (curT, t) then
                                (curT, t, curH) :: acc
                              else acc
                            val nextH = IntInf.+ (curH, totalDelta)
                            val peak' = if IntInf.> (nextH, peak) then nextH else peak
                          in
                            buildProfile (rest', t, nextH, peak', acc')
                          end

                    val (peak, profile) = buildProfile (sortedEvs, zero, zero, zero, [])
                  in
                    if not (narrowBelow (st, limit, peak)) then Failed
                    else
                      case D.max (Array.sub (!(#doms st), limit)) of
                        D.PosInf => if !allFixed then Entailed else Keep
                      | D.NegInf => Failed
                      | D.Finite cap =>
                          if IntInf.> (peak, cap) then Failed
                          else
                            let
                              (* Time-table pruning for every task *)
                              fun pruneTask i =
                                if i >= n then true
                                else
                                  let
                                    val {start, dur = _, end_, height} = Vector.sub (taskVec, i)
                                    val dmin = Array.sub (dMins, i)
                                    val hmin = Array.sub (hMins, i)
                                    val iHasComp = Array.sub (hasComp, i)
                                    val cLo = Array.sub (compLo, i)
                                    val cHi = Array.sub (compHi, i)

                                    fun checkSegs [] = true
                                      | checkSegs ((tLo, tHi, used) :: segs) =
                                          let
                                            val inComp =
                                              iHasComp andalso IntInf.<= (cLo, tLo) andalso IntInf.<= (tHi, cHi)
                                            val otherUsed = if inComp then IntInf.- (used, hmin) else used
                                            val okH =
                                              if inComp then narrowAbove (st, height, IntInf.- (cap, otherUsed))
                                              else true
                                          in
                                            if not okH then false
                                            else if IntInf.> (hmin, zero) andalso IntInf.> (IntInf.+ (otherUsed, hmin), cap) then
                                              let
                                                val okDom =
                                                  if IntInf.> (dmin, zero) then
                                                    let
                                                      val forbS =
                                                        D.interval (D.Finite (IntInf.+ (IntInf.- (tLo, dmin), one)),
                                                                    D.Finite (IntInf.- (tHi, one)))
                                                      val forbE =
                                                        D.interval (D.Finite (IntInf.+ (tLo, one)),
                                                                    D.Finite (IntInf.- (IntInf.+ (tHi, dmin), one)))
                                                      val dS = Array.sub (!(#doms st), start)
                                                      val okS =
                                                        if D.disjoint (dS, forbS) then true
                                                        else narrowOk (st, start, D.diff (dS, forbS))
                                                      val dE = Array.sub (!(#doms st), end_)
                                                      val okE =
                                                        if not okS then false
                                                        else if D.disjoint (dE, forbE) then true
                                                        else narrowOk (st, end_, D.diff (dE, forbE))
                                                    in
                                                      okE
                                                    end
                                                  else true
                                                (* Also works even when dmin = 0: if start < tLo, end <= tLo *)
                                                val okBoundE =
                                                  if not okDom then false
                                                  else
                                                    case D.max (Array.sub (!(#doms st), start)) of
                                                      D.Finite lst =>
                                                        if IntInf.< (lst, tLo) then narrowAbove (st, end_, tLo)
                                                        else true
                                                    | _ => true
                                                val okBoundS =
                                                  if not okBoundE then false
                                                  else
                                                    case D.min (Array.sub (!(#doms st), end_)) of
                                                      D.Finite ect =>
                                                        if IntInf.> (ect, tHi) then narrowBelow (st, start, tHi)
                                                        else true
                                                    | _ => true
                                              in
                                                if okBoundS then checkSegs segs else false
                                              end
                                            else checkSegs segs
                                          end
                                  in
                                    if checkSegs profile then pruneTask (i + 1) else false
                                  end

                              (* Energetic overload check on bounded tasks *)
                              fun energeticCheck () =
                                if n > 40 then true
                                else
                                  let
                                    val doms' = !(#doms st)
                                    fun collect (i, acc) =
                                      if i >= n then acc
                                      else
                                        let
                                          val {start, dur, end_, height} = Vector.sub (taskVec, i)
                                          val dm = case D.min (Array.sub (doms', dur)) of D.Finite x => x | _ => zero
                                          val hm = case D.min (Array.sub (doms', height)) of D.Finite x => x | _ => zero
                                        in
                                          if IntInf.> (dm, zero) andalso IntInf.> (hm, zero) then
                                            case (D.min (Array.sub (doms', start)), D.max (Array.sub (doms', end_))) of
                                              (D.Finite est, D.Finite lct) =>
                                                collect (i + 1, (est, lct, dm, hm) :: acc)
                                            | _ => collect (i + 1, acc)
                                          else collect (i + 1, acc)
                                        end
                                    val bTasks = collect (0, [])
                                    val starts = ListSort.sortUnique IntInf.compare (List.map #1 bTasks)
                                    val ends = ListSort.sortUnique IntInf.compare (List.map #2 bTasks)
                                    fun maxI (a, b) = if IntInf.>= (a, b) then a else b
                                    fun minI (a, b) = if IntInf.<= (a, b) then a else b
                                    fun checkWindow (a, b) =
                                      let
                                        val avail = IntInf.* (cap, IntInf.- (b, a))
                                        fun sumEnergy ([], e) = IntInf.<= (e, avail)
                                          | sumEnergy ((est, lct, dm, hm) :: rest, e) =
                                              let
                                                val leftOv = maxI (zero, IntInf.- (minI (IntInf.+ (est, dm), b), maxI (est, a)))
                                                val rightOv = maxI (zero, IntInf.- (minI (lct, b), maxI (IntInf.- (lct, dm), a)))
                                                val minOv = minI (leftOv, rightOv)
                                              in
                                                sumEnergy (rest, IntInf.+ (e, IntInf.* (minOv, hm)))
                                              end
                                      in
                                        sumEnergy (bTasks, zero)
                                      end
                                    fun loopA [] = true
                                      | loopA (a :: aRest) =
                                          let
                                            fun loopB [] = true
                                              | loopB (b :: bRest) =
                                                  if IntInf.<= (b, a) then loopB bRest
                                                  else checkWindow (a, b) andalso loopB bRest
                                          in
                                            loopB ends andalso loopA aRest
                                          end
                                  in
                                    loopA starts
                                  end
                            in
                              if not (pruneTask 0) then Failed
                              else if not (energeticCheck ()) then Failed
                              else if !allFixed then Entailed
                              else Keep
                            end
                  end
              in
                addPropagator (st, true, watchVars, step);
                propagate st
              end
          end
    end

  (* ---- Global constraint: circuit (1-based Hamiltonian cycle) ---- *)

  fun circuit (st : store, succs : var vector) : bool =
    let
      val () = Vector.app (fn v => checkVar (st, v)) succs
      val n = Vector.length succs
    in
      if !(#failed st) then false
      else if n = 0 then true
      else if n = 1 then
        constrainDomain (st, Vector.sub (succs, 0), D.singleton one)
      else
        let
          val nInf = IntInf.fromInt n
            val fullRange = D.interval (D.Finite one, D.Finite nInf)
            fun initLoop i =
              if i >= n then true
              else
                let val v = Vector.sub (succs, i)
                in
                  narrowOk (st, v, D.delElement (fullRange, IntInf.fromInt (i + 1)))
                  andalso initLoop (i + 1)
                end
            val varList = Vector.foldr op:: [] succs
          in
            if not (initLoop 0) then false
            else if not (allDistinct (st, varList)) then false
            else
              let
                fun step st =
                  let
                    val doms = !(#doms st)
                    val fixedSucc = Array.array (n, ~1)
                    val isHead = Array.array (n, true)
                    val dupFixed = ref false
                    fun gather i =
                      if i >= n then ()
                      else
                        (case D.isSingleton (Array.sub (doms, Vector.sub (succs, i))) of
                           SOME jInf =>
                             let val j = IntInf.toInt jInf - 1
                             in
                               if j < 0 orelse j >= n orelse j = i orelse not (Array.sub (isHead, j)) then
                                 dupFixed := true
                               else
                                 (Array.update (fixedSucc, i, j);
                                  Array.update (isHead, j, false))
                             end
                         | NONE => ();
                         gather (i + 1))
                    val () = gather 0
                  in
                    if !dupFixed then Failed
                    else
                      let
                        val visited = Array.array (n, false)

                        (* Walk fixed chains starting at heads *)
                        fun walkChains i =
                          if i >= n then true
                          else if Array.sub (isHead, i) andalso Array.sub (fixedSucc, i) <> ~1 then
                            let
                              fun follow (cur, len) =
                                let
                                  val () = Array.update (visited, cur, true)
                                  val nxt = Array.sub (fixedSucc, cur)
                                in
                                  if nxt = ~1 orelse Array.sub (visited, nxt) then (cur, len)
                                  else follow (nxt, len + 1)
                                end
                              val (tail, len) = follow (i, 0)
                              val tailVar = Vector.sub (succs, tail)
                            in
                              if len = n - 1 then
                                if narrowEq (st, tailVar, IntInf.fromInt (i + 1)) then walkChains (i + 1)
                                else false
                              else if len < n - 1 then
                                if narrowNeq (st, tailVar, IntInf.fromInt (i + 1)) then walkChains (i + 1)
                                else false
                              else false
                            end
                          else walkChains (i + 1)
                      in
                        if not (walkChains 0) then Failed
                        else
                          let
                            (* Check for any already-closed cycles among unvisited fixed nodes *)
                            fun checkCycles i =
                              if i >= n then Keep
                              else if not (Array.sub (visited, i)) andalso Array.sub (fixedSucc, i) <> ~1 then
                                let
                                  fun walkCycle (cur, len) =
                                    if Array.sub (visited, cur) then len
                                    else
                                      let
                                        val () = Array.update (visited, cur, true)
                                        val nxt = Array.sub (fixedSucc, cur)
                                      in
                                        if nxt = ~1 then len
                                        else walkCycle (nxt, len + 1)
                                      end
                                  val cycLen = walkCycle (i, 0)
                                in
                                  if cycLen < n then Failed
                                  else Entailed
                                end
                              else checkCycles (i + 1)
                          in
                            case checkCycles 0 of
                              Failed => Failed
                            | Entailed => Entailed
                            | Keep =>
                                (* Strong connectivity check via Tarjan SCC on the domain graph *)
                                let
                                  val doms' = !(#doms st)
                                  fun domNeighbors u =
                                    case D.toList (Array.sub (doms', Vector.sub (succs, u))) of
                                      SOME xs => List.map (fn x => IntInf.toInt x - 1) xs
                                    | NONE => []
                                  val (numSCC, _) = DigraphOrder.sccInt (n, domNeighbors)
                                in
                                  if numSCC > 1 then Failed else Keep
                                end
                          end
                      end
                  end
              in
                addPropagator (st, true, varList, step);
                propagate st
              end
          end
    end

  (* ---- Global constraint: automaton (layered DFA/NFA GAC) ---- *)

  fun automaton (st : store, vars : var list, startState : int, acceptStates : int list,
                 transitions : (int * IntInf.int * int) list) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
      val n = List.length vars
    in
      if !(#failed st) then false
      else if n = 0 then
        if List.exists (fn s => s = startState) acceptStates then true
        else (failStore st; false)
      else if List.null transitions then (failStore st; false)
      else
        let
          val allStates =
              uniqInts
                (startState :: acceptStates
                 @ List.foldr (fn ((q1, _, q2), acc) => q1 :: q2 :: acc) [] transitions)
            val stateVec = Vector.fromList allStates
            val numStates = Vector.length stateVec
            fun idxOf q =
              case BinarySearch.find Int.compare (stateVec, q) of
                SOME i => i
              | NONE => 0
            val startIdx = idxOf startState
            val acceptIdxs = uniqInts (List.map idxOf acceptStates)
            val outTrans = Array.array (numStates, [])
            fun cmpTrans ((s1, t1), (s2, t2)) =
              case IntInf.compare (s1, s2) of
                EQUAL => Int.compare (t1, t2)
              | ord => ord
            val () =
              List.app
                (fn (q1, sym, q2) =>
                   let val i1 = idxOf q1 val i2 = idxOf q2
                   in Array.update (outTrans, i1, (sym, i2) :: Array.sub (outTrans, i1)) end)
                transitions
            val () =
              let
                fun clean i =
                  if i >= numStates then ()
                  else (Array.update (outTrans, i, ListSort.sortUnique cmpTrans (Array.sub (outTrans, i))); clean (i + 1))
              in
                clean 0
              end
            val varVec = Vector.fromList vars

            fun step st =
              let
                val fwd = Array.tabulate (n + 1, fn _ => Array.array (numStates, false))
                val () = Array.update (Array.sub (fwd, 0), startIdx, true)

                fun forwardPass layer =
                  if layer >= n then ()
                  else
                    let
                      val curRow = Array.sub (fwd, layer)
                      val nxtRow = Array.sub (fwd, layer + 1)
                      val d = Array.sub (!(#doms st), Vector.sub (varVec, layer))
                      fun scanQ q =
                        if q >= numStates then ()
                        else
                          (if Array.sub (curRow, q) then
                             List.app
                               (fn (sym, q') =>
                                  if D.member (d, sym) then Array.update (nxtRow, q', true) else ())
                               (Array.sub (outTrans, q))
                           else ();
                           scanQ (q + 1))
                    in
                      scanQ 0;
                      forwardPass (layer + 1)
                    end
                val () = forwardPass 0

                val bwd = Array.tabulate (n + 1, fn _ => Array.array (numStates, false))
                val lastFwd = Array.sub (fwd, n)
                val lastBwd = Array.sub (bwd, n)
                val anyAccept = ref false
                val () =
                  List.app
                    (fn acc =>
                       if Array.sub (lastFwd, acc) then
                         (Array.update (lastBwd, acc, true); anyAccept := true)
                       else ())
                    acceptIdxs
              in
                if not (!anyAccept) then Failed
                else
                  let
                    fun backwardPass (layer, allFixed) =
                      if layer < 0 then
                        if allFixed then Entailed else Keep
                      else
                        let
                          val fRow = Array.sub (fwd, layer)
                          val bRow = Array.sub (bwd, layer)
                          val bNext = Array.sub (bwd, layer + 1)
                          val v = Vector.sub (varVec, layer)
                          val d = Array.sub (!(#doms st), v)
                          val supp = ref []
                          fun scanQ q =
                            if q >= numStates then ()
                            else
                              (if Array.sub (fRow, q) then
                                 List.app
                                   (fn (sym, q') =>
                                      if Array.sub (bNext, q') andalso D.member (d, sym) then
                                        (Array.update (bRow, q, true);
                                         supp := sym :: !supp)
                                      else ())
                                   (Array.sub (outTrans, q))
                               else ();
                               scanQ (q + 1))
                          val () = scanQ 0
                        in
                          if List.null (!supp) then Failed
                          else if not (narrowOk (st, v, D.fromList (!supp))) then Failed
                          else
                            let val fixed = Option.isSome (D.isSingleton (Array.sub (!(#doms st), v)))
                            in backwardPass (layer - 1, allFixed andalso fixed) end
                        end
                  in
                    backwardPass (n - 1, true)
                  end
              end
          in
            addPropagator (st, true, vars, step);
            propagate st
          end
    end

  (* ---- Global constraint: lexChain (Frisch GAC pairwise lex <=) ---- *)

  fun postLexLe (st : store, xs : var list, ys : var list) : bool =
    let
      val xv = Vector.fromList xs
      val yv = Vector.fromList ys
      val kx = Vector.length xv
      val ky = Vector.length yv
      val k = Int.min (kx, ky)
      val tailLe = kx <= ky

      fun step st =
        let
          fun loop alpha =
            if alpha >= k then
              if tailLe then Entailed else Failed
            else
              let
                val x = Vector.sub (xv, alpha)
                val y = Vector.sub (yv, alpha)
              in
                if x = y then loop (alpha + 1)
                else
                  let
                    val dx = Array.sub (!(#doms st), x)
                    val dy = Array.sub (!(#doms st), y)
                  in
                    case (D.isSingleton dx, D.isSingleton dy) of
                      (SOME a, SOME b) =>
                        (case IntInf.compare (a, b) of
                           LESS => Entailed
                         | GREATER => Failed
                         | EQUAL => loop (alpha + 1))
                    | _ =>
                        if D.compareBound (D.max dx, D.min dy) = LESS then Entailed
                        else if D.compareBound (D.min dx, D.max dy) = GREATER then Failed
                        else
                          let
                            (* Enforce x <= y *)
                            val ok1 =
                              case D.max dy of
                                D.Finite yhi => narrowAbove (st, x, yhi)
                              | _ => true
                            val ok2 =
                              if not ok1 then false
                              else
                                case D.min (Array.sub (!(#doms st), x)) of
                                  D.Finite xlo => narrowBelow (st, y, xlo)
                                | _ => true
                          in
                            if not ok2 then Failed
                            else
                              let
                                val dx' = Array.sub (!(#doms st), x)
                                val dy' = Array.sub (!(#doms st), y)
                              in
                                if D.compareBound (D.max dx', D.min dy') = LESS then Entailed
                                else
                                  case (D.isSingleton dx', D.isSingleton dy') of
                                    (SOME a, SOME b) =>
                                      if a = b then loop (alpha + 1)
                                      else if IntInf.< (a, b) then Entailed
                                      else Failed
                                  | _ =>
                                      (* Check if suffix alpha+1.. can still be <= *)
                                      let
                                        fun suffixCanBeLe i =
                                          if i >= k then tailLe
                                          else
                                            let
                                              val xi = Vector.sub (xv, i)
                                              val yi = Vector.sub (yv, i)
                                            in
                                              if xi = yi then suffixCanBeLe (i + 1)
                                              else
                                                let
                                                  val dxi = Array.sub (!(#doms st), xi)
                                                  val dyi = Array.sub (!(#doms st), yi)
                                                in
                                                  case D.compareBound (D.min dxi, D.max dyi) of
                                                    LESS => true
                                                  | GREATER => false
                                                  | EQUAL => suffixCanBeLe (i + 1)
                                                end
                                            end
                                      in
                                        if suffixCanBeLe (alpha + 1) then Keep
                                        else
                                          (* Strict x < y required! *)
                                          let
                                            val okS1 =
                                              case D.max dy' of
                                                D.Finite yhi => narrowAbove (st, x, IntInf.- (yhi, one))
                                              | _ => true
                                            val okS2 =
                                              if not okS1 then false
                                              else
                                                case D.min (Array.sub (!(#doms st), x)) of
                                                  D.Finite xlo => narrowBelow (st, y, IntInf.+ (xlo, one))
                                                | _ => true
                                          in
                                            if not okS2 then Failed
                                            else if D.compareBound (D.max (Array.sub (!(#doms st), x)),
                                                                    D.min (Array.sub (!(#doms st), y))) = LESS
                                            then Entailed
                                            else Keep
                                          end
                                      end
                              end
                          end
                  end
              end
        in
          loop 0
        end
    in
      addPropagator (st, false, xs @ ys, step);
      true
    end

  fun lexChain (st : store, rows : var list list) : bool =
    let
      val () = List.app (fn r => List.app (fn v => checkVar (st, v)) r) rows
    in
      if !(#failed st) then false
      else
        let
          fun postPairs (r1 :: (rest as r2 :: _)) =
                postLexLe (st, r1, r2) andalso postPairs rest
            | postPairs _ = true
        in
          if postPairs rows then propagate st else false
        end
    end

  (* ---- Bound comparison & arithmetic helpers for classical CP globals ---- *)

  fun bLe (a : D.bound, b : D.bound) : bool = D.compareBound (a, b) <> GREATER
  fun bGe (a : D.bound, b : D.bound) : bool = D.compareBound (a, b) <> LESS

  fun bAddLo (D.NegInf, _) = D.NegInf
    | bAddLo (_, D.NegInf) = D.NegInf
    | bAddLo (D.Finite a, D.Finite b) = D.Finite (IntInf.+ (a, b))
    | bAddLo (D.PosInf, _) = D.PosInf
    | bAddLo (_, D.PosInf) = D.PosInf

  fun bAddHi (D.PosInf, _) = D.PosInf
    | bAddHi (_, D.PosInf) = D.PosInf
    | bAddHi (D.Finite a, D.Finite b) = D.Finite (IntInf.+ (a, b))
    | bAddHi (D.NegInf, _) = D.NegInf
    | bAddHi (_, D.NegInf) = D.NegInf

  (* ---- Global constraint: inverse (0-based bijection channeling) ---- *)

  fun inverse (st : store, f : var vector, inv : var vector) : bool =
    let
      val () = Vector.app (fn v => checkVar (st, v)) f
      val () = Vector.app (fn v => checkVar (st, v)) inv
      val nf = Vector.length f
      val ni = Vector.length inv
    in
      if !(#failed st) then false
      else if nf <> ni then (failStore st; false)
      else if nf = 0 then true
      else
        let
          val n = nf
          val domRange = D.interval (D.Finite zero, D.Finite (IntInf.fromInt (n - 1)))
          fun initDom i =
            if i >= n then true
            else narrowOk (st, Vector.sub (f, i), domRange)
                 andalso narrowOk (st, Vector.sub (inv, i), domRange)
                 andalso initDom (i + 1)
          val fList = Vector.foldr op:: [] f
          val invList = Vector.foldr op:: [] inv
        in
          if not (initDom 0) then false
          else if not (allDistinct (st, fList)) then false
          else if fList <> invList andalso not (allDistinct (st, invList)) then false
          else
            let
              fun step st =
                let
                  fun filterDir (srcVec : var vector, dstVec : var vector, i : int) : bool =
                    if i >= n then true
                    else
                      let
                        val vi = Vector.sub (srcVec, i)
                        val iInf = IntInf.fromInt i
                        val df = Array.sub (!(#doms st), vi)
                        val vals = case D.toList df of SOME xs => xs | NONE => []
                        fun keep (jInf, acc) =
                          let
                            val j = IntInf.toInt jInf
                            val vj = Vector.sub (dstVec, j)
                            val compat =
                              if vi = vj then i = j
                              else D.member (Array.sub (!(#doms st), vj), iInf)
                          in
                            if compat then jInf :: acc else acc
                          end
                        val supp = List.foldr keep [] vals
                      in
                        if List.null supp then false
                        else if not (narrowOk (st, vi, D.fromList supp)) then false
                        else
                          case D.isSingleton (Array.sub (!(#doms st), vi)) of
                            SOME jInf =>
                              let val vj = Vector.sub (dstVec, IntInf.toInt jInf)
                              in
                                if narrowEq (st, vj, iInf) then
                                  filterDir (srcVec, dstVec, i + 1)
                                else false
                              end
                          | NONE => filterDir (srcVec, dstVec, i + 1)
                      end
                in
                  if not (filterDir (f, inv, 0)) then Failed
                  else if not (filterDir (inv, f, 0)) then Failed
                  else
                    let
                      val doms = !(#doms st)
                      fun checkEntailed i =
                        if i >= n then Entailed
                        else
                          case D.isSingleton (Array.sub (doms, Vector.sub (f, i))) of
                            NONE => Keep
                          | SOME jInf =>
                              let val j = IntInf.toInt jInf
                              in
                                case D.isSingleton (Array.sub (doms, Vector.sub (inv, j))) of
                                  NONE => Keep
                                | SOME iInf' =>
                                    if IntInf.toInt iInf' = i then checkEntailed (i + 1)
                                    else Failed
                              end
                    in
                      checkEntailed 0
                    end
                end
            in
              addPropagator (st, false, fList @ invList, step);
              propagate st
            end
        end
    end

  (* ---- Global constraint: tableNegated (trail-reversible support counting) ---- *)

  fun tableNegated (st : store, vars : var list, forbidden : IntInf.int list list) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
    in
      if !(#failed st) then false
      else
        let
          val varVec = Vector.fromList vars
          val k = Vector.length varVec
          (* Collapse duplicate variables while recording column projection. *)
          fun buildDistinct (i, revU, revFirstCol, revColMap) =
            if i >= k then
              (Vector.fromList (List.rev revU),
               Vector.fromList (List.rev revFirstCol),
               Vector.fromList (List.rev revColMap))
            else
              let
                val v = Vector.sub (varVec, i)
                fun findIdx ([], _) = NONE
                  | findIdx (u :: us, idx) =
                      if u = v then SOME idx else findIdx (us, idx - 1)
              in
                case findIdx (revU, List.length revU - 1) of
                  SOME uIdx => buildDistinct (i + 1, revU, revFirstCol, uIdx :: revColMap)
                | NONE =>
                    let val newIdx = List.length revU
                    in buildDistinct (i + 1, v :: revU, i :: revFirstCol, newIdx :: revColMap) end
              end
          val (uVec, firstCol, colMap) = buildDistinct (0, [], [], [])
          val m = Vector.length uVec

          fun projectTuple (t : IntInf.int list) : IntInf.int list option =
            if List.length t <> k then NONE
            else
              let
                val tv = Vector.fromList t
                fun consistent i =
                  if i >= k then true
                  else
                    let val uIdx = Vector.sub (colMap, i)
                    in
                      Vector.sub (tv, i) = Vector.sub (tv, Vector.sub (firstCol, uIdx))
                      andalso consistent (i + 1)
                    end
              in
                if consistent 0 then
                  SOME (List.tabulate (m, fn p => Vector.sub (tv, Vector.sub (firstCol, p))))
                else NONE
              end

          val rawProj = List.mapPartial projectTuple forbidden
          val uniqProj = ListSort.sortUnique compareIntInfList rawProj
        in
          if List.null uniqProj then true
          else if m = 0 then (failStore st; false)
          else if m = 1 then
            let
              val u0 = Vector.sub (uVec, 0)
              val badVals = List.map (fn [x] => x | _ => zero) uniqProj
              val d0 = Array.sub (!(#doms st), u0)
            in
              if narrowOk (st, u0, D.diff (d0, D.fromList badVals)) then propagate st else false
            end
          else
            let
              val tupVec = Vector.fromList (List.map Vector.fromList uniqProj)
              val numTups = Vector.length tupVec
              val active = Array.tabulate (numTups, fn i => i)
              val limit = ref numTups
              val uList = Vector.foldr op:: [] uVec

              fun step st =
                let
                  val oldLimit = !limit
                  val doms = !(#doms st)
                  fun tupValid (tv : IntInf.int vector) : bool =
                    let
                      fun col p =
                        if p >= m then true
                        else D.member (Array.sub (doms, Vector.sub (uVec, p)), Vector.sub (tv, p))
                             andalso col (p + 1)
                    in
                      col 0
                    end
                  fun scan i =
                    if i >= !limit then ()
                    else
                      let
                        val idx = Array.sub (active, i)
                        val tv = Vector.sub (tupVec, idx)
                      in
                        if tupValid tv then scan (i + 1)
                        else
                          let val last = !limit - 1
                          in
                            Array.update (active, i, Array.sub (active, last));
                            Array.update (active, last, idx);
                            limit := last;
                            scan i
                          end
                      end
                  val () = scan 0
                  val newLimit = !limit
                  val () =
                    if newLimit < oldLimit then
                      pushTrail (st, CustomUndo (fn () => limit := oldLimit))
                    else ()
                in
                  if newLimit = 0 then Entailed
                  else
                    let
                      val sizes = Array.tabulate (m, fn p => D.size (Array.sub (doms, Vector.sub (uVec, p))))
                      fun calcProd (p, unbCnt, prod) =
                        if p >= m then (unbCnt, prod)
                        else
                          case Array.sub (sizes, p) of
                            NONE => calcProd (p + 1, unbCnt + 1, prod)
                          | SOME sz => calcProd (p + 1, unbCnt, IntInf.* (prod, sz))
                      val (unbCnt, finProd) = calcProd (0, 0, one)
                      val limitInf = IntInf.fromInt newLimit

                      fun collectFull ([], _, bad) = bad
                        | collectFull (x :: rest, target, bad) =
                            let
                              fun countRun ([], c) = ([], c)
                                | countRun (y :: ys, c) =
                                    if IntInf.compare (x, y) = EQUAL then
                                      countRun (ys, IntInf.+ (c, one))
                                    else (y :: ys, c)
                              val (rest', c) = countRun (rest, one)
                            in
                              collectFull (rest', target, if c = target then x :: bad else bad)
                            end

                      fun pruneCols q =
                        if q >= m then Keep
                        else
                          let
                            val otherProdOpt =
                              if unbCnt > 1 then NONE
                              else if unbCnt = 1 then
                                (case Array.sub (sizes, q) of
                                   NONE => SOME finProd
                                 | SOME _ => NONE)
                              else
                                (case Array.sub (sizes, q) of
                                   SOME sz =>
                                     if IntInf.> (sz, zero) then SOME (IntInf.div (finProd, sz))
                                     else NONE
                                 | NONE => NONE)
                          in
                            case otherProdOpt of
                              NONE => pruneCols (q + 1)
                            | SOME otherProd =>
                                if IntInf.> (otherProd, limitInf) then pruneCols (q + 1)
                                else
                                  let
                                    fun gather (i, acc) =
                                      if i >= newLimit then acc
                                      else
                                        let val tv = Vector.sub (tupVec, Array.sub (active, i))
                                        in gather (i + 1, Vector.sub (tv, q) :: acc) end
                                    val sorted = ListSort.sort IntInf.compare (gather (0, []))
                                    val bad = collectFull (sorted, otherProd, [])
                                  in
                                    if List.null bad then pruneCols (q + 1)
                                    else
                                      let
                                        val v = Vector.sub (uVec, q)
                                        val d = Array.sub (!(#doms st), v)
                                      in
                                        if narrowOk (st, v, D.diff (d, D.fromList bad)) then
                                          pruneCols (q + 1)
                                        else Failed
                                      end
                                  end
                          end
                    in
                      pruneCols 0
                    end
                end
            in
              addPropagator (st, true, uList, step);
              propagate st
            end
        end
    end

  (* ---- Global constraint: diffn (2D non-overlapping rectangles) ---- *)

  fun diffn (st : store, rects : {x : var, dx : var, y : var, dy : var} list) : bool =
    let
      val () =
        List.app
          (fn {x, dx, y, dy} =>
             (checkVar (st, x); checkVar (st, dx); checkVar (st, y); checkVar (st, dy)))
          rects
    in
      if !(#failed st) then false
      else
        let
          fun initRects [] = true
            | initRects ({dx, dy, ...} :: rest) =
                narrowBelow (st, dx, zero) andalso narrowBelow (st, dy, zero) andalso initRects rest
          val n = List.length rects
        in
          if not (initRects rects) then false
          else if n <= 1 then propagate st
          else
            let
              val rectVec = Vector.fromList rects
              val watchVars =
                List.foldr (fn ({x, dx, y, dy}, acc) => x :: dx :: y :: dy :: acc) [] rects

              fun canSep (aMin, daMin, bMax) = bLe (bAddLo (aMin, daMin), bMax)
              fun mustSep (aMax, daMax, bMin) = bLe (bAddHi (aMax, daMax), bMin)

              fun enforceSep (st, x1, dx1, x2) : bool =
                let
                  val doms = !(#doms st)
                  val dX1 = Array.sub (doms, x1)
                  val dDx1 = Array.sub (doms, dx1)
                  val ok1 =
                    case (D.min dX1, D.min dDx1) of
                      (D.Finite a, D.Finite d) => narrowBelow (st, x2, IntInf.+ (a, d))
                    | _ => true
                  val ok2 =
                    if not ok1 then false
                    else
                      let
                        val doms' = !(#doms st)
                        val dX2 = Array.sub (doms', x2)
                        val dDx1' = Array.sub (doms', dx1)
                      in
                        case (D.max dX2, D.min dDx1') of
                          (D.Finite b, D.Finite d) => narrowAbove (st, x1, IntInf.- (b, d))
                        | _ => true
                      end
                  val ok3 =
                    if not ok2 then false
                    else
                      let
                        val doms'' = !(#doms st)
                        val dX2 = Array.sub (doms'', x2)
                        val dX1' = Array.sub (doms'', x1)
                      in
                        case (D.max dX2, D.min dX1') of
                          (D.Finite b, D.Finite a) => narrowAbove (st, dx1, IntInf.- (b, a))
                        | _ => true
                      end
                in
                  ok3
                end

              fun carveCompulsory (st, xT, dxT, xO, dxO) : bool =
                let
                  val doms = !(#doms st)
                  val dDxT = Array.sub (doms, dxT)
                  val dXO = Array.sub (doms, xO)
                  val dDxO = Array.sub (doms, dxO)
                in
                  case (D.min dDxT, D.min dXO, D.max dXO, D.min dDxO) of
                    (D.Finite dt, D.Finite oLo, D.Finite oHi, D.Finite dO) =>
                      let val oEndMin = IntInf.+ (oLo, dO)
                      in
                        if IntInf.< (oHi, oEndMin) then
                          let
                            val fLo = IntInf.+ (IntInf.- (oHi, dt), one)
                            val fHi = IntInf.- (oEndMin, one)
                          in
                            if IntInf.<= (fLo, fHi) then
                              let
                                val forb = D.interval (D.Finite fLo, D.Finite fHi)
                                val dXT = Array.sub (!(#doms st), xT)
                              in
                                if D.disjoint (dXT, forb) then true
                                else narrowOk (st, xT, D.diff (dXT, forb))
                              end
                            else true
                          end
                        else true
                      end
                  | _ => true
                end

              fun step st =
                let
                  val allEntailed = ref true
                  fun checkPair (i, j) : bool =
                    let
                      val r1 = Vector.sub (rectVec, i)
                      val r2 = Vector.sub (rectVec, j)
                      val doms = !(#doms st)
                      val dX1 = Array.sub (doms, #x r1)
                      val dDx1 = Array.sub (doms, #dx r1)
                      val dY1 = Array.sub (doms, #y r1)
                      val dDy1 = Array.sub (doms, #dy r1)
                      val dX2 = Array.sub (doms, #x r2)
                      val dDx2 = Array.sub (doms, #dx r2)
                      val dY2 = Array.sub (doms, #y r2)
                      val dDy2 = Array.sub (doms, #dy r2)
                      val zero1 = D.isSingleton dDx1 = SOME zero orelse D.isSingleton dDy1 = SOME zero
                      val zero2 = D.isSingleton dDx2 = SOME zero orelse D.isSingleton dDy2 = SOME zero
                    in
                      if zero1 orelse zero2 then true
                      else
                        let
                          val x1Lo = D.min dX1 val x1Hi = D.max dX1
                          val dx1Lo = D.min dDx1 val dx1Hi = D.max dDx1
                          val y1Lo = D.min dY1 val y1Hi = D.max dY1
                          val dy1Lo = D.min dDy1 val dy1Hi = D.max dDy1
                          val x2Lo = D.min dX2 val x2Hi = D.max dX2
                          val dx2Lo = D.min dDx2 val dx2Hi = D.max dDx2
                          val y2Lo = D.min dY2 val y2Hi = D.max dY2
                          val dy2Lo = D.min dDy2 val dy2Hi = D.max dDy2
                          val defSep =
                            mustSep (x1Hi, dx1Hi, x2Lo)
                            orelse mustSep (x2Hi, dx2Hi, x1Lo)
                            orelse mustSep (y1Hi, dy1Hi, y2Lo)
                            orelse mustSep (y2Hi, dy2Hi, y1Lo)
                        in
                          if defSep then true
                          else
                            let
                              val () = allEntailed := false
                              val posDx1 = bGe (dx1Lo, D.Finite one)
                              val posDy1 = bGe (dy1Lo, D.Finite one)
                              val posDx2 = bGe (dx2Lo, D.Finite one)
                              val posDy2 = bGe (dy2Lo, D.Finite one)
                              val pos1 = posDx1 andalso posDy1
                              val pos2 = posDx2 andalso posDy2
                            in
                              if pos1 andalso pos2 then
                                let
                                  val canL = canSep (x1Lo, dx1Lo, x2Hi)
                                  val canR = canSep (x2Lo, dx2Lo, x1Hi)
                                  val canB = canSep (y1Lo, dy1Lo, y2Hi)
                                  val canA = canSep (y2Lo, dy2Lo, y1Hi)
                                  val cnt =
                                    (if canL then 1 else 0) + (if canR then 1 else 0)
                                    + (if canB then 1 else 0) + (if canA then 1 else 0)
                                in
                                  if cnt = 0 then false
                                  else if cnt = 1 then
                                    if canL then enforceSep (st, #x r1, #dx r1, #x r2)
                                    else if canR then enforceSep (st, #x r2, #dx r2, #x r1)
                                    else if canB then enforceSep (st, #y r1, #dy r1, #y r2)
                                    else enforceSep (st, #y r2, #dy r2, #y r1)
                                  else if not canB andalso not canA then
                                    carveCompulsory (st, #x r1, #dx r1, #x r2, #dx r2)
                                    andalso carveCompulsory (st, #x r2, #dx r2, #x r1, #dx r1)
                                  else if not canL andalso not canR then
                                    carveCompulsory (st, #y r1, #dy r1, #y r2, #dy r2)
                                    andalso carveCompulsory (st, #y r2, #dy r2, #y r1, #dy r1)
                                  else true
                                end
                              else
                                (* If 3 sizes are strictly positive and 1 can be 0, check if >= 1 forces overlap. *)
                                let
                                  fun impossibleIfPos (dx1L, dy1L, dx2L, dy2L) =
                                    not (canSep (x1Lo, dx1L, x2Hi))
                                    andalso not (canSep (x2Lo, dx2L, x1Hi))
                                    andalso not (canSep (y1Lo, dy1L, y2Hi))
                                    andalso not (canSep (y2Lo, dy2L, y1Hi))
                                  fun tryForceZero (v, dV, mkTest) =
                                    let val dPos = D.removeBelow (dV, one)
                                    in
                                      if D.isEmpty dPos then true
                                      else if mkTest (D.min dPos) then narrowEq (st, v, zero)
                                      else true
                                    end
                                in
                                  if pos2 andalso posDy1 andalso not posDx1 then
                                    tryForceZero (#dx r1, dDx1, fn d => impossibleIfPos (d, dy1Lo, dx2Lo, dy2Lo))
                                  else if pos2 andalso posDx1 andalso not posDy1 then
                                    tryForceZero (#dy r1, dDy1, fn d => impossibleIfPos (dx1Lo, d, dx2Lo, dy2Lo))
                                  else if pos1 andalso posDy2 andalso not posDx2 then
                                    tryForceZero (#dx r2, dDx2, fn d => impossibleIfPos (dx1Lo, dy1Lo, d, dy2Lo))
                                  else if pos1 andalso posDx2 andalso not posDy2 then
                                    tryForceZero (#dy r2, dDy2, fn d => impossibleIfPos (dx1Lo, dy1Lo, dx2Lo, d))
                                  else true
                                end
                            end
                        end
                    end

                  fun pairLoop (i, j) =
                    if i >= n then true
                    else if j >= n then pairLoop (i + 1, i + 2)
                    else if checkPair (i, j) then pairLoop (i, j + 1)
                    else false

                  fun areaAndSliceCheck () : bool =
                    let
                      val doms = !(#doms st)
                      fun collect (i, acc) =
                        if i >= n then acc
                        else
                          let
                            val r = Vector.sub (rectVec, i)
                            val dX = Array.sub (doms, #x r)
                            val dDx = Array.sub (doms, #dx r)
                            val dY = Array.sub (doms, #y r)
                            val dDy = Array.sub (doms, #dy r)
                          in
                            case (D.min dX, D.max dX, D.min dDx, D.max dDx,
                                  D.min dY, D.max dY, D.min dDy, D.max dDy) of
                              (D.Finite xLo, D.Finite xHi, D.Finite dxLo, D.Finite dxHi,
                               D.Finite yLo, D.Finite yHi, D.Finite dyLo, D.Finite dyHi) =>
                                if IntInf.> (dxLo, zero) andalso IntInf.> (dyLo, zero) then
                                  collect (i + 1, (xLo, xHi, dxLo, dxHi, yLo, yHi, dyLo, dyHi) :: acc)
                                else collect (i + 1, acc)
                            | _ => collect (i + 1, acc)
                          end
                      val bRects = collect (0, [])
                      fun minI (a, b) = if IntInf.<= (a, b) then a else b
                      fun maxI (a, b) = if IntInf.>= (a, b) then a else b
                    in
                      case bRects of
                        [] => true
                      | [_] => true
                      | (x0, xh0, dx0, dxh0, y0, yh0, dy0, dyh0) :: rest =>
                          let
                            val (minX, maxX, minY, maxY, totArea) =
                              List.foldl
                                (fn ((xLo, xHi, dxLo, dxHi, yLo, yHi, dyLo, dyHi),
                                     (mnX, mxX, mnY, mxY, area)) =>
                                   (minI (mnX, xLo), maxI (mxX, IntInf.+ (xHi, dxHi)),
                                    minI (mnY, yLo), maxI (mxY, IntInf.+ (yHi, dyHi)),
                                    IntInf.+ (area, IntInf.* (dxLo, dyLo))))
                                (x0, IntInf.+ (xh0, dxh0), y0, IntInf.+ (yh0, dyh0), IntInf.* (dx0, dy0))
                                rest
                            val bboxArea = IntInf.* (IntInf.- (maxX, minX), IntInf.- (maxY, minY))
                          in
                            if IntInf.> (totArea, bboxArea) then false
                            else if List.length bRects > 60 then true
                            else
                              let
                                (* Compulsory slice check along an axis *)
                                fun checkSlices (extract : (IntInf.int * IntInf.int * IntInf.int * IntInf.int *
                                                            IntInf.int * IntInf.int * IntInf.int * IntInf.int)
                                                           -> (IntInf.int * IntInf.int * IntInf.int * IntInf.int * IntInf.int)) =
                                  let
                                    val comps =
                                      List.mapPartial
                                        (fn item =>
                                           let val (cStart, cEnd, oMin, oMaxEnd, oLenMin) = extract item
                                           in if IntInf.< (cStart, cEnd) then SOME (cStart, cEnd, oMin, oMaxEnd, oLenMin) else NONE end)
                                        bRects
                                    val times = ListSort.sortUnique IntInf.compare (List.map #1 comps)
                                    fun checkT t =
                                      let
                                        val activeT =
                                          List.filter (fn (cs, ce, _, _, _) => IntInf.<= (cs, t) andalso IntInf.< (t, ce)) comps
                                      in
                                        case activeT of
                                          [] => true
                                        | [_] => true
                                        | (_, _, om0, oM0, ol0) :: rs =>
                                            let
                                              val (oMn, oMx, sumLen) =
                                                List.foldl
                                                  (fn ((_, _, om, oM, ol), (a, b, s)) =>
                                                     (minI (a, om), maxI (b, oM), IntInf.+ (s, ol)))
                                                  (om0, oM0, ol0) rs
                                            in
                                              IntInf.<= (sumLen, IntInf.- (oMx, oMn))
                                            end
                                      end
                                  in
                                    List.all checkT times
                                  end
                              in
                                checkSlices (fn (xLo, xHi, dxLo, _, yLo, yHi, dyLo, dyHi) =>
                                  (xHi, IntInf.+ (xLo, dxLo), yLo, IntInf.+ (yHi, dyHi), dyLo))
                                andalso
                                checkSlices (fn (xLo, xHi, dxLo, dxHi, yLo, yHi, dyLo, _) =>
                                  (yHi, IntInf.+ (yLo, dyLo), xLo, IntInf.+ (xHi, dxHi), dxLo))
                              end
                          end
                    end
                in
                  if not (pairLoop (0, 1)) then Failed
                  else if not (areaAndSliceCheck ()) then Failed
                  else if !allEntailed then Entailed
                  else Keep
                end
            in
              addPropagator (st, true, watchVars, step);
              propagate st
            end
        end
    end

  (* ---- Global constraint: pack (1D bin packing) ---- *)

  fun pack (st : store, {bins, weights, loads} : {bins : var vector, weights : IntInf.int vector, loads : var vector}) : bool =
    let
      val () = Vector.app (fn v => checkVar (st, v)) bins
      val () = Vector.app (fn v => checkVar (st, v)) loads
      val n = Vector.length bins
      val m = Vector.length loads
      val () = if Vector.length weights <> n then raise Domain else ()
    in
      if !(#failed st) then false
      else if m = 0 then
        if n = 0 then true else (failStore st; false)
      else if n = 0 then
        if Vector.all (fn l => narrowEq (st, l, zero)) loads then propagate st else false
      else
        let
          val binRange = D.interval (D.Finite zero, D.Finite (IntInf.fromInt (m - 1)))
          fun initBins i =
            if i >= n then true
            else narrowOk (st, Vector.sub (bins, i), binRange) andalso initBins (i + 1)
          (* Collapse duplicate bin variables by summing their weights. *)
          val rawPairs = List.tabulate (n, fn i => (Vector.sub (bins, i), Vector.sub (weights, i)))
          val sortedPairs = ListSort.sort (fn ((v1, _), (v2, _)) => Int.compare (v1, v2)) rawPairs
          fun combinePairs ([], acc) = List.rev acc
            | combinePairs ((v, w) :: rest, []) = combinePairs (rest, [(v, w)])
            | combinePairs ((v, w) :: rest, (v0, w0) :: acc) =
                if v = v0 then combinePairs (rest, (v0, IntInf.+ (w0, w)) :: acc)
                else combinePairs (rest, (v, w) :: (v0, w0) :: acc)
          val itemVec = Vector.fromList (combinePairs (sortedPairs, []))
          val k = Vector.length itemVec
          val totalW = Vector.foldl IntInf.+ zero weights
          val loadTerms = Vector.foldr (fn (l, acc) => (one, l) :: acc) [] loads
          val watchVars =
            Vector.foldr (fn ((v, _), acc) => v :: acc) (Vector.foldr op:: [] loads) itemVec
        in
          if not (initBins 0) then false
          else if not (linear (st, loadTerms, Eq, totalW)) then false
          else
            let
              fun reachableSums (base : IntInf.int, ws : IntInf.int list) : D.t option =
                let
                  fun go ([], dom) = SOME dom
                    | go (w :: rest, dom) =
                        if w = zero then go (rest, dom)
                        else
                          let val dom' = D.union (dom, D.shift (dom, w))
                          in
                            if List.length (D.intervals dom') > 64 then NONE
                            else go (rest, dom')
                          end
                in
                  go (ws, D.singleton base)
                end

              fun step st =
                let
                  val doms = !(#doms st)
                  val mand = Array.array (m, zero)
                  val posRem = Array.array (m, zero)
                  val negRem = Array.array (m, zero)
                  val undec = Array.array (m, [])
                  val allItemsFixed = ref true

                  fun gather i =
                    if i >= k then ()
                    else
                      let
                        val (v, w) = Vector.sub (itemVec, i)
                        val d = Array.sub (doms, v)
                      in
                        (case D.isSingleton d of
                           SOME bInf =>
                             let val b = IntInf.toInt bInf
                             in Array.update (mand, b, IntInf.+ (Array.sub (mand, b), w)) end
                         | NONE =>
                             (allItemsFixed := false;
                              case D.toList d of
                                SOME bs =>
                                  List.app
                                    (fn bInf =>
                                       let val b = IntInf.toInt bInf
                                       in
                                         if IntInf.> (w, zero) then
                                           Array.update (posRem, b, IntInf.+ (Array.sub (posRem, b), w))
                                         else if IntInf.< (w, zero) then
                                           Array.update (negRem, b, IntInf.+ (Array.sub (negRem, b), w))
                                         else ();
                                         Array.update (undec, b, (i, w) :: Array.sub (undec, b))
                                       end)
                                    bs
                              | NONE => ()));
                        gather (i + 1)
                      end
                  val () = gather 0

                  fun narrowLoads b =
                    if b >= m then true
                    else
                      let
                        val lo = IntInf.+ (Array.sub (mand, b), Array.sub (negRem, b))
                        val hi = IntInf.+ (Array.sub (mand, b), Array.sub (posRem, b))
                        val lVar = Vector.sub (loads, b)
                      in
                        if narrowOk (st, lVar, D.interval (D.Finite lo, D.Finite hi)) then
                          narrowLoads (b + 1)
                        else false
                      end

                  fun pruneBins b =
                    if b >= m then true
                    else
                      let
                        val bInf = IntInf.fromInt b
                        val lVar = Vector.sub (loads, b)
                        val dLoad = Array.sub (!(#doms st), lVar)
                        val lMin = D.min dLoad
                        val lMax = D.max dLoad
                        val minP = IntInf.+ (Array.sub (mand, b), Array.sub (negRem, b))
                        val maxP = IntInf.+ (Array.sub (mand, b), Array.sub (posRem, b))
                        val uList = Array.sub (undec, b)

                        fun elimItems [] = true
                          | elimItems ((idx, w) :: rest) =
                              let
                                val (v, _) = Vector.sub (itemVec, idx)
                                val dV = Array.sub (!(#doms st), v)
                              in
                                if Option.isSome (D.isSingleton dV) orelse not (D.member (dV, bInf)) then
                                  elimItems rest
                                else if IntInf.> (w, zero) then
                                  if D.compareBound (D.Finite (IntInf.+ (minP, w)), lMax) = GREATER then
                                    if narrowNeq (st, v, bInf) then elimItems rest else false
                                  else if D.compareBound (D.Finite (IntInf.- (maxP, w)), lMin) = LESS then
                                    if narrowEq (st, v, bInf) then elimItems rest else false
                                  else elimItems rest
                                else if IntInf.< (w, zero) then
                                  if D.compareBound (D.Finite (IntInf.+ (maxP, w)), lMin) = LESS then
                                    if narrowNeq (st, v, bInf) then elimItems rest else false
                                  else if D.compareBound (D.Finite (IntInf.- (minP, w)), lMax) = GREATER then
                                    if narrowEq (st, v, bInf) then elimItems rest else false
                                  else elimItems rest
                                else elimItems rest
                              end

                        fun noSumCheck () =
                          let val uLen = List.length uList
                          in
                            if uLen = 0 orelse uLen > 12 then true
                            else
                              let val ws = List.map #2 uList
                              in
                                case reachableSums (Array.sub (mand, b), ws) of
                                  NONE => true
                                | SOME sums =>
                                    if not (narrowOk (st, lVar, sums)) then false
                                    else
                                      let
                                        fun checkItem [] = true
                                          | checkItem ((idx, w) :: rest) =
                                              let
                                                val (v, _) = Vector.sub (itemVec, idx)
                                                val dV = Array.sub (!(#doms st), v)
                                              in
                                                if w = zero orelse Option.isSome (D.isSingleton dV)
                                                   orelse not (D.member (dV, bInf))
                                                then checkItem rest
                                                else
                                                  let
                                                    val otherWs =
                                                      List.mapPartial
                                                        (fn (idx', w') => if idx' = idx then NONE else SOME w')
                                                        uList
                                                    val dLoad' = Array.sub (!(#doms st), lVar)
                                                  in
                                                    case reachableSums (Array.sub (mand, b), otherWs) of
                                                      NONE => checkItem rest
                                                    | SOME sumsWithout =>
                                                        if D.disjoint (D.shift (sumsWithout, w), dLoad') then
                                                          if narrowNeq (st, v, bInf) then checkItem rest else false
                                                        else if D.disjoint (sumsWithout, dLoad') then
                                                          if narrowEq (st, v, bInf) then checkItem rest else false
                                                        else checkItem rest
                                                  end
                                              end
                                      in
                                        checkItem uList
                                      end
                              end
                          end
                      in
                        if not (elimItems uList) then false
                        else if not (noSumCheck ()) then false
                        else pruneBins (b + 1)
                      end
                in
                  if not (narrowLoads 0) then Failed
                  else if not (pruneBins 0) then Failed
                  else if !allItemsFixed then
                    let
                      val doms' = !(#doms st)
                      fun checkFixed b =
                        if b >= m then Entailed
                        else
                          case D.isSingleton (Array.sub (doms', Vector.sub (loads, b))) of
                            SOME lv =>
                              if lv = Array.sub (mand, b) then checkFixed (b + 1) else Failed
                          | NONE => Keep
                    in
                      checkFixed 0
                    end
                  else Keep
                end
            in
              addPropagator (st, true, watchVars, step);
              propagate st
            end
        end
    end

  (* ---- Global constraint: reservoir (time-indexed cumulative level envelope) ---- *)

  datatype res_act = ResMand | ResInact | ResOpt

  fun reservoir (st : store,
                 {minLevel, maxLevel, events}
                 : {minLevel : IntInf.int, maxLevel : IntInf.int,
                    events : {time : var, change : IntInf.int, active : var option} list}) : bool =
    let
      val () =
        List.app
          (fn {time, active, ...} =>
             (checkVar (st, time); Option.app (fn a => checkVar (st, a)) active))
          events
    in
      if !(#failed st) then false
      else if IntInf.> (minLevel, zero) orelse IntInf.< (maxLevel, zero)
              orelse IntInf.> (minLevel, maxLevel) then
        (failStore st; false)
      else
        let
          fun initAct [] = true
            | initAct ({active = NONE, ...} :: rest) = initAct rest
            | initAct ({active = SOME a, ...} :: rest) =
                narrowOk (st, a, boolDom) andalso initAct rest
          val nzEvents = List.filter (fn {change, ...} => change <> zero) events
        in
          if not (initAct events) then false
          else if List.null nzEvents then propagate st
          else
            let
              val evVec = Vector.fromList nzEvents
              val n = Vector.length evVec
              val watchVars =
                List.foldr
                  (fn ({time, active, ...}, acc) =>
                     case active of
                       NONE => time :: acc
                     | SOME a => time :: a :: acc)
                  [] nzEvents

              fun step st =
                let
                  val doms = !(#doms st)
                  val tMins = Array.array (n, D.NegInf)
                  val tMaxs = Array.array (n, D.PosInf)
                  val acts = Array.array (n, ResMand)
                  val critRef = ref []
                  val allFixed = ref true

                  fun gather i =
                    if i >= n then ()
                    else
                      let
                        val {time, active, ...} = Vector.sub (evVec, i)
                        val dT = Array.sub (doms, time)
                        val tLo = D.min dT
                        val tHi = D.max dT
                        val stAct =
                          case active of
                            NONE => ResMand
                          | SOME a =>
                              (case D.isSingleton (Array.sub (doms, a)) of
                                 SOME v => if v = one then ResMand else ResInact
                               | NONE => ResOpt)
                      in
                        Array.update (tMins, i, tLo);
                        Array.update (tMaxs, i, tHi);
                        Array.update (acts, i, stAct);
                        (case stAct of
                           ResInact => ()
                         | ResOpt =>
                             (allFixed := false;
                              (case tLo of D.Finite x => critRef := x :: !critRef | _ => ());
                              (case tHi of D.Finite x => critRef := x :: !critRef | _ => ()))
                         | ResMand =>
                             (if not (Option.isSome (D.isSingleton dT)) then allFixed := false else ();
                              (case tLo of D.Finite x => critRef := x :: !critRef | _ => ());
                              (case tHi of D.Finite x => critRef := x :: !critRef | _ => ())));
                        gather (i + 1)
                      end
                  val () = gather 0
                  val crits = ListSort.sortUnique IntInf.compare (!critRef)

                  (* Check one time plateau [tA, tPush] (or t = PosInf when tAOpt = NONE). *)
                  fun checkSlice (tAOpt : IntInf.int option, tPushOpt : IntInf.int option) : bool =
                    let
                      val inMin = Array.array (n, false)
                      val inMax = Array.array (n, false)
                      val envMinRef = ref zero
                      val envMaxRef = ref zero
                      fun sumEnv i =
                        if i >= n then ()
                        else
                          let
                            val act = Array.sub (acts, i)
                          in
                            case act of
                              ResInact => sumEnv (i + 1)
                            | _ =>
                                let
                                  val c = #change (Vector.sub (evVec, i))
                                  val tLo = Array.sub (tMins, i)
                                  val tHi = Array.sub (tMaxs, i)
                                  val defByT =
                                    act = ResMand
                                    andalso (case tAOpt of
                                               NONE => true
                                             | SOME tA => bLe (tHi, D.Finite tA))
                                  val possByT =
                                    case tAOpt of
                                      NONE => true
                                    | SOME tA => bLe (tLo, D.Finite tA)
                                in
                                  if IntInf.> (c, zero) then
                                    (if defByT then
                                       (Array.update (inMin, i, true);
                                        envMinRef := IntInf.+ (!envMinRef, c))
                                     else ();
                                     if possByT then
                                       (Array.update (inMax, i, true);
                                        envMaxRef := IntInf.+ (!envMaxRef, c))
                                     else ())
                                  else
                                    (if possByT then
                                       (Array.update (inMin, i, true);
                                        envMinRef := IntInf.+ (!envMinRef, c))
                                     else ();
                                     if defByT then
                                       (Array.update (inMax, i, true);
                                        envMaxRef := IntInf.+ (!envMaxRef, c))
                                     else ());
                                  sumEnv (i + 1)
                                end
                          end
                      val () = sumEnv 0
                      val envMin = !envMinRef
                      val envMax = !envMaxRef
                    in
                      if IntInf.< (envMax, minLevel) orelse IntInf.> (envMin, maxLevel) then false
                      else
                        let
                          fun pruneEv i =
                            if i >= n then true
                            else
                              let val act = Array.sub (acts, i)
                              in
                                case act of
                                  ResInact => pruneEv (i + 1)
                                | _ =>
                                    let
                                      val {time, change = c, active} = Vector.sub (evVec, i)
                                      val tLo = Array.sub (tMins, i)
                                      val tHi = Array.sub (tMaxs, i)
                                      val possByT =
                                        case tAOpt of
                                          NONE => true
                                        | SOME tA => bLe (tLo, D.Finite tA)
                                      val ok1 =
                                        if IntInf.> (c, zero) then
                                          (* Pull-left / force-active *)
                                          let
                                            val okPull =
                                              if Array.sub (inMax, i)
                                                 andalso IntInf.< (IntInf.- (envMax, c), minLevel)
                                              then
                                                (case tAOpt of
                                                   NONE => true
                                                 | SOME tA => narrowAbove (st, time, tA))
                                                andalso
                                                (case active of
                                                   NONE => true
                                                 | SOME a => narrowEq (st, a, one))
                                              else true
                                          in
                                            if not okPull then false
                                            else if not (Array.sub (inMin, i)) andalso possByT
                                                    andalso IntInf.> (IntInf.+ (envMin, c), maxLevel)
                                            then
                                              (* Push-right / deactivate *)
                                              (case act of
                                                 ResMand =>
                                                   (case tPushOpt of
                                                      NONE => false
                                                    | SOME tP => narrowBelow (st, time, IntInf.+ (tP, one)))
                                               | ResOpt =>
                                                   let
                                                     val defTime =
                                                       case tPushOpt of
                                                         NONE => true
                                                       | SOME tP => bLe (tHi, D.Finite tP)
                                                   in
                                                     if defTime then
                                                       (case active of
                                                          SOME a => narrowEq (st, a, zero)
                                                        | NONE => false)
                                                     else true
                                                   end
                                               | ResInact => true)
                                            else true
                                          end
                                        else
                                          (* c < 0 *)
                                          let
                                            val okPull =
                                              if Array.sub (inMin, i)
                                                 andalso IntInf.> (IntInf.- (envMin, c), maxLevel)
                                              then
                                                (case tAOpt of
                                                   NONE => true
                                                 | SOME tA => narrowAbove (st, time, tA))
                                                andalso
                                                (case active of
                                                   NONE => true
                                                 | SOME a => narrowEq (st, a, one))
                                              else true
                                          in
                                            if not okPull then false
                                            else if not (Array.sub (inMax, i)) andalso possByT
                                                    andalso IntInf.< (IntInf.+ (envMax, c), minLevel)
                                            then
                                              (case act of
                                                 ResMand =>
                                                   (case tPushOpt of
                                                      NONE => false
                                                    | SOME tP => narrowBelow (st, time, IntInf.+ (tP, one)))
                                               | ResOpt =>
                                                   let
                                                     val defTime =
                                                       case tPushOpt of
                                                         NONE => true
                                                       | SOME tP => bLe (tHi, D.Finite tP)
                                                   in
                                                     if defTime then
                                                       (case active of
                                                          SOME a => narrowEq (st, a, zero)
                                                        | NONE => false)
                                                     else true
                                                   end
                                               | ResInact => true)
                                            else true
                                          end
                                    in
                                      if ok1 then pruneEv (i + 1) else false
                                    end
                              end
                        in
                          pruneEv 0
                        end
                    end

                  fun walkCrits [] = true
                    | walkCrits [t] = checkSlice (SOME t, SOME t)
                    | walkCrits (t1 :: (rest as t2 :: _)) =
                        checkSlice (SOME t1, SOME (IntInf.- (t2, one))) andalso walkCrits rest
                in
                  if not (walkCrits crits) then Failed
                  else if not (checkSlice (NONE, NONE)) then Failed
                  else if !allFixed then
                    (* Verify exact sorted prefix sums *)
                    let
                      val doms' = !(#doms st)
                      fun collectFixed (i, acc) =
                        if i >= n then acc
                        else
                          let val {time, change, active} = Vector.sub (evVec, i)
                          in
                            case active of
                              SOME a =>
                                (case D.isSingleton (Array.sub (doms', a)) of
                                   SOME v =>
                                     if v = zero then collectFixed (i + 1, acc)
                                     else
                                       (case D.isSingleton (Array.sub (doms', time)) of
                                          SOME t => collectFixed (i + 1, (t, change) :: acc)
                                        | NONE => collectFixed (i + 1, acc))
                                 | NONE => collectFixed (i + 1, acc))
                            | NONE =>
                                (case D.isSingleton (Array.sub (doms', time)) of
                                   SOME t => collectFixed (i + 1, (t, change) :: acc)
                                 | NONE => collectFixed (i + 1, acc))
                          end
                      val sortedF =
                        ListSort.sort (fn ((t1, _), (t2, _)) => IntInf.compare (t1, t2)) (collectFixed (0, []))
                      fun verify ([], _) = Entailed
                        | verify ((t, d) :: rest, cur) =
                            let
                              fun eat ([], accD) = ([], accD)
                                | eat ((t', d') :: rs, accD) =
                                    if t' = t then eat (rs, IntInf.+ (accD, d'))
                                    else ((t', d') :: rs, accD)
                              val (rest', totD) = eat (rest, d)
                              val cur' = IntInf.+ (cur, totD)
                            in
                              if IntInf.< (cur', minLevel) orelse IntInf.> (cur', maxLevel) then Failed
                              else verify (rest', cur')
                            end
                    in
                      verify (sortedF, zero)
                    end
                  else Keep
                end
            in
              addPropagator (st, true, watchVars, step);
              propagate st
            end
        end
    end

  (* ---- Global constraint: count (exact count equal to constant target) ---- *)

  fun count (st : store, vars : var list, target : IntInf.int, cntVar : var) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
      val () = checkVar (st, cntVar)
      val n = List.length vars
    in
      if !(#failed st) then false
      else if not (narrowOk (st, cntVar, D.interval (D.Finite zero, D.Finite (IntInf.fromInt n)))) then false
      else if n = 0 then
        if narrowEq (st, cntVar, zero) then propagate st else false
      else
        let
          val varVec = Vector.fromList vars
          fun step st =
            let
              val doms = !(#doms st)
              fun tally (i, mand, poss) =
                if i >= n then (mand, poss)
                else
                  let val d = Array.sub (doms, Vector.sub (varVec, i))
                  in
                    case D.isSingleton d of
                      SOME x =>
                        if x = target then tally (i + 1, mand + 1, poss + 1)
                        else tally (i + 1, mand, poss)
                    | NONE =>
                        if D.member (d, target) then tally (i + 1, mand, poss + 1)
                        else tally (i + 1, mand, poss)
                  end
              val (mand, poss) = tally (0, 0, 0)
            in
              if not (narrowOk (st, cntVar, D.interval (D.Finite (IntInf.fromInt mand),
                                                        D.Finite (IntInf.fromInt poss))))
              then Failed
              else if mand = poss then Entailed
              else
                let
                  val dc = Array.sub (!(#doms st), cntVar)
                  val cMin = case D.min dc of D.Finite x => IntInf.toInt x | _ => 0
                  val cMax = case D.max dc of D.Finite x => IntInf.toInt x | _ => n
                  val okForce =
                    if poss = cMin then
                      let
                        fun force i =
                          if i >= n then true
                          else
                            let
                              val v = Vector.sub (varVec, i)
                              val d = Array.sub (!(#doms st), v)
                            in
                              if D.member (d, target) then
                                if narrowEq (st, v, target) then force (i + 1) else false
                              else force (i + 1)
                            end
                      in
                        force 0
                      end
                    else true
                  val okPrune =
                    if not okForce then false
                    else if mand = cMax then
                      let
                        fun prune i =
                          if i >= n then true
                          else
                            let
                              val v = Vector.sub (varVec, i)
                              val d = Array.sub (!(#doms st), v)
                            in
                              case D.isSingleton d of
                                SOME _ => prune (i + 1)
                              | NONE =>
                                  if D.member (d, target) then
                                    if narrowNeq (st, v, target) then prune (i + 1) else false
                                  else prune (i + 1)
                            end
                      in
                        prune 0
                      end
                    else true
                in
                  if not okPrune then Failed
                  else Keep
                end
            end
        in
          addPropagator (st, false, cntVar :: vars, step);
          propagate st
        end
    end

  (* ---- Global constraint: deviation (sum |n * x_i - sum_x| <= dev) ---- *)

  fun deviation (st : store, vars : var list, sumVar : var, devVar : var) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
      val () = checkVar (st, sumVar)
      val () = checkVar (st, devVar)
      val n = List.length vars
    in
      if !(#failed st) then false
      else if not (narrowBelow (st, devVar, zero)) then false
      else if n = 0 then
        if narrowEq (st, sumVar, zero) then propagate st else false
      else if n = 1 then
        linear (st, [(one, List.hd vars), (negOne, sumVar)], Eq, zero)
      else
        let
          val sumTerms = (negOne, sumVar) :: List.map (fn v => (one, v)) vars
          val varVec = Vector.fromList vars
          val nInf = IntInf.fromInt n
          val watchVars = sumVar :: devVar :: vars
        in
          if not (linear (st, sumTerms, Eq, zero)) then false
          else
            let
              (* Exact IntInf Schaus / OR-Tools deviation.cc propagator when sumVar is fixed. *)
              fun runSchaus (st : store, sVal : IntInf.int, xLo : IntInf.int array, xHi : IntInf.int array) : bool =
                let
                  fun minI (a, b) = if IntInf.<= (a, b) then a else b
                  fun maxI (a, b) = if IntInf.>= (a, b) then a else b

                  fun buildSide (upperBound : bool) =
                    let
                      val sMin = Array.array (n, zero)
                      val sMax = Array.array (n, zero)
                      val sumMinRef = ref zero
                      val sumMaxRef = ref zero
                      fun fill i =
                        if i >= n then ()
                        else
                          let
                            val lo =
                              if upperBound then IntInf.* (nInf, Array.sub (xLo, i))
                              else IntInf.* (nInf, IntInf.~ (Array.sub (xHi, i)))
                            val hi =
                              if upperBound then IntInf.* (nInf, Array.sub (xHi, i))
                              else IntInf.* (nInf, IntInf.~ (Array.sub (xLo, i)))
                          in
                            Array.update (sMin, i, lo);
                            Array.update (sMax, i, hi);
                            sumMinRef := IntInf.+ (!sumMinRef, lo);
                            sumMaxRef := IntInf.+ (!sumMaxRef, hi);
                            fill (i + 1)
                          end
                      val () = fill 0
                      val activeSum = if upperBound then sVal else IntInf.~ sVal
                      val roundedDown = IntInf.* (nInf, IntInf.div (activeSum, nInf))
                      val roundedUp = IntInf.+ (roundedDown, nInf)
                      val nearest =
                        if IntInf.<= (IntInf.- (roundedUp, activeSum), IntInf.- (activeSum, roundedDown))
                        then roundedUp
                        else roundedDown
                      val scaledTotal = IntInf.* (nInf, activeSum)
                      val feasible =
                        IntInf.<= (!sumMinRef, scaledTotal) andalso IntInf.<= (scaledTotal, !sumMaxRef)
                      val assigned = Array.array (n, zero)
                      val overlapsRef = ref []
                      val gSumRef = ref zero
                      fun greedy i =
                        if i >= n then ()
                        else
                          let
                            val lo = Array.sub (sMin, i)
                            val hi = Array.sub (sMax, i)
                            val v =
                              if IntInf.>= (lo, activeSum) then lo
                              else if IntInf.<= (hi, activeSum) then hi
                              else
                                (if IntInf.mod (activeSum, nInf) <> zero then
                                   overlapsRef := i :: !overlapsRef
                                 else ();
                                 nearest)
                          in
                            Array.update (assigned, i, v);
                            gSumRef := IntInf.+ (!gSumRef, v);
                            greedy (i + 1)
                          end
                      val () = if feasible then greedy 0 else ()
                    in
                      {sMin = sMin, sMax = sMax, activeSum = activeSum,
                       roundedDown = roundedDown, roundedUp = roundedUp, nearest = nearest,
                       scaledTotal = scaledTotal, feasible = feasible,
                       assigned = assigned, overlaps = List.rev (!overlapsRef),
                       gSum = !gSumRef}
                    end

                  fun canPushAcross (gSum, scaledTotal, nearest, roundedUp, roundedDown) =
                    (IntInf.> (gSum, scaledTotal) andalso nearest = roundedUp)
                    orelse (IntInf.< (gSum, scaledTotal) andalso nearest = roundedDown)

                  fun pushOverlaps (assigned, overlaps, gSum, scaledTotal) =
                    let
                      val delta = if IntInf.> (gSum, scaledTotal) then IntInf.~ nInf else nInf
                      fun loop ([], gs) = gs
                        | loop (idx :: rest, gs) =
                            if gs = scaledTotal then gs
                            else
                              (Array.update (assigned, idx, IntInf.+ (Array.sub (assigned, idx), delta));
                               loop (rest, IntInf.+ (gs, delta)))
                    in
                      loop (overlaps, gSum)
                    end

                  val sideMin = buildSide true
                in
                  if not (#feasible sideMin) then false
                  else
                    let
                      val assigned0 = #assigned sideMin
                      val scaledTot0 = #scaledTotal sideMin
                      val gSum1 =
                        if canPushAcross (#gSum sideMin, scaledTot0, #nearest sideMin,
                                          #roundedUp sideMin, #roundedDown sideMin)
                        then pushOverlaps (assigned0, #overlaps sideMin, #gSum sideMin, scaledTot0)
                        else #gSum sideMin
                      fun repairRest (i, gs) =
                        if i >= n orelse gs = scaledTot0 then gs
                        else
                          let
                            val oldV = Array.sub (assigned0, i)
                            val newV =
                              if IntInf.< (gs, scaledTot0) then
                                minI (IntInf.+ (oldV, IntInf.- (scaledTot0, gs)), Array.sub (#sMax sideMin, i))
                              else
                                maxI (IntInf.- (oldV, IntInf.- (gs, scaledTot0)), Array.sub (#sMin sideMin, i))
                          in
                            Array.update (assigned0, i, newV);
                            repairRest (i + 1, IntInf.+ (gs, IntInf.- (newV, oldV)))
                          end
                      val _ = repairRest (0, gSum1)
                      fun sumDev (i, acc) =
                        if i >= n then acc
                        else sumDev (i + 1, IntInf.+ (acc, IntInf.abs (IntInf.- (Array.sub (assigned0, i), #activeSum sideMin))))
                      val minDelta = sumDev (0, zero)
                    in
                      if not (narrowBelow (st, devVar, minDelta)) then false
                      else
                        case D.max (Array.sub (!(#doms st), devVar)) of
                          D.PosInf => true
                        | D.NegInf => false
                        | D.Finite devMax =>
                            let
                              fun pruneDir (upperBound : bool) : bool =
                                let
                                  val side = buildSide upperBound
                                in
                                  if not (#feasible side) then false
                                  else
                                    let
                                      val sMin = #sMin side
                                      val sMax = #sMax side
                                      val activeSum = #activeSum side
                                      val roundedDown = #roundedDown side
                                      val roundedUp = #roundedUp side
                                      val nearest = #nearest side
                                      val scaledTot = #scaledTotal side
                                      val assigned = #assigned side
                                      val overlaps = #overlaps side
                                      val gSum0 = #gSum side
                                      val remZero = IntInf.mod (activeSum, nInf) = zero
                                      fun isOv i =
                                        IntInf.< (Array.sub (sMin, i), activeSum)
                                        andalso IntInf.> (Array.sub (sMax, i), activeSum)
                                      val maximum = Array.array (n, zero)
                                      val overlapsSup = Array.array (n, zero)

                                      val () =
                                        if gSum0 = scaledTot then
                                          let
                                            val numUp =
                                              if nearest = roundedUp then IntInf.fromInt (List.length overlaps)
                                              else zero
                                            fun fill i =
                                              if i >= n then ()
                                              else
                                                (Array.update (maximum, i, Array.sub (assigned, i));
                                                 Array.update (overlapsSup, i,
                                                   if isOv i andalso nearest = roundedUp andalso not remZero then
                                                     IntInf.- (numUp, one)
                                                   else numUp);
                                                 fill (i + 1))
                                          in
                                            fill 0
                                          end
                                        else
                                          let
                                            val gSum1 =
                                              if canPushAcross (gSum0, scaledTot, nearest, roundedUp, roundedDown)
                                              then pushOverlaps (assigned, overlaps, gSum0, scaledTot)
                                              else gSum0
                                            val numUp =
                                              if remZero then zero
                                              else
                                                let
                                                  fun cnt (i, acc) =
                                                    if i >= n then acc
                                                    else if IntInf.> (Array.sub (assigned, i), Array.sub (sMin, i))
                                                            andalso Array.sub (assigned, i) = roundedUp
                                                    then cnt (i + 1, IntInf.+ (acc, one))
                                                    else cnt (i + 1, acc)
                                                in
                                                  cnt (0, zero)
                                                end
                                          in
                                            if gSum1 = scaledTot then
                                              let
                                                fun fill i =
                                                  if i >= n then ()
                                                  else
                                                    (if isOv i andalso IntInf.> (numUp, zero) then
                                                       (Array.update (maximum, i, roundedUp);
                                                        Array.update (overlapsSup, i, IntInf.- (numUp, one)))
                                                     else
                                                       (Array.update (maximum, i, Array.sub (assigned, i));
                                                        Array.update (overlapsSup, i, numUp));
                                                     fill (i + 1))
                                              in
                                                fill 0
                                              end
                                            else if IntInf.> (gSum1, scaledTot) then
                                              let
                                                fun fill i =
                                                  if i >= n then ()
                                                  else
                                                    (Array.update (maximum, i, Array.sub (assigned, i));
                                                     Array.update (overlapsSup, i, zero);
                                                     fill (i + 1))
                                              in
                                                fill 0
                                              end
                                            else
                                              let
                                                val diffSum = IntInf.- (scaledTot, gSum1)
                                                fun fill i =
                                                  if i >= n then ()
                                                  else
                                                    (Array.update (overlapsSup, i,
                                                       if isOv i andalso IntInf.> (numUp, zero) then
                                                         IntInf.- (numUp, one)
                                                       else numUp);
                                                     Array.update (maximum, i,
                                                       if IntInf.< (Array.sub (assigned, i), Array.sub (sMax, i)) then
                                                         IntInf.+ (Array.sub (assigned, i), diffSum)
                                                       else Array.sub (assigned, i));
                                                     fill (i + 1))
                                              in
                                                fill 0
                                              end
                                          end

                                      val incDownUp =
                                        IntInf.- (IntInf.- (roundedUp, activeSum),
                                                  IntInf.- (activeSum, roundedDown))
                                      val slope1 = IntInf.- (nInf, incDownUp)

                                      fun applyBounds i =
                                        if i >= n then true
                                        else if Array.sub (sMax, i) <> Array.sub (sMin, i)
                                                andalso IntInf.< (Array.sub (maximum, i), Array.sub (sMax, i))
                                        then
                                          let
                                            val maxVal = Array.sub (maximum, i)
                                            val ovSup = Array.sub (overlapsSup, i)
                                            val bound =
                                              if IntInf.> (ovSup, zero)
                                                 andalso IntInf.>= (IntInf.+ (minDelta, IntInf.* (ovSup, slope1)), devMax)
                                              then
                                                let
                                                  val delta = IntInf.- (devMax, minDelta)
                                                  val mv = IntInf.+ (maxVal, IntInf.div (IntInf.* (nInf, delta), slope1))
                                                in
                                                  IntInf.div (mv, nInf)
                                                end
                                              else
                                                let
                                                  val (curMinD, mv0) =
                                                    if maxVal = roundedDown andalso IntInf.< (roundedDown, activeSum) then
                                                      (IntInf.+ (minDelta, IntInf.+ (nInf, incDownUp)),
                                                       IntInf.+ (maxVal, nInf))
                                                    else
                                                      (minDelta, maxVal)
                                                in
                                                  if IntInf.> (curMinD, devMax) then
                                                    IntInf.div (maxVal, nInf)
                                                  else
                                                    let
                                                      val curMinD2 = IntInf.+ (curMinD, IntInf.* (ovSup, slope1))
                                                      val mv1 = IntInf.+ (mv0, IntInf.* (nInf, ovSup))
                                                      val delta = IntInf.- (devMax, curMinD2)
                                                      val mv2 = IntInf.+ (mv1, IntInf.div (delta, two))
                                                    in
                                                      IntInf.div (mv2, nInf)
                                                    end
                                                end
                                            val v = Vector.sub (varVec, i)
                                            val ok =
                                              if upperBound then narrowAbove (st, v, bound)
                                              else narrowBelow (st, v, IntInf.~ bound)
                                          in
                                            if ok then applyBounds (i + 1) else false
                                          end
                                        else applyBounds (i + 1)
                                    in
                                      applyBounds 0
                                    end
                                end
                            in
                              pruneDir true andalso pruneDir false
                            end
                    end
                end

              fun step st =
                let
                  val doms = !(#doms st)
                  val dSum = Array.sub (doms, sumVar)
                  val minAbsArr = Array.array (n, zero)
                  val minDevSum = ref zero
                  fun gatherAbs i =
                    if i >= n then ()
                    else
                      let
                        val dX = Array.sub (doms, Vector.sub (varVec, i))
                        val absDiff = D.abs (D.sub (D.scale (nInf, dX), dSum))
                        val lo = case D.min absDiff of D.Finite x => x | _ => zero
                      in
                        Array.update (minAbsArr, i, lo);
                        minDevSum := IntInf.+ (!minDevSum, lo);
                        gatherAbs (i + 1)
                      end
                  val () = gatherAbs 0
                in
                  if not (narrowBelow (st, devVar, !minDevSum)) then Failed
                  else
                    let
                      val okGen =
                        case D.max (Array.sub (!(#doms st), devVar)) of
                          D.Finite devMax =>
                            let
                              val totMin = !minDevSum
                              val dS = Array.sub (!(#doms st), sumVar)
                              val sLo = D.min dS
                              val sHi = D.max dS
                              fun pruneI i =
                                if i >= n then true
                                else
                                  let
                                    val otherMin = IntInf.- (totMin, Array.sub (minAbsArr, i))
                                    val rem = IntInf.- (devMax, otherMin)
                                    val v = Vector.sub (varVec, i)
                                  in
                                    if IntInf.< (rem, zero) then false
                                    else
                                      let
                                        val ok1 =
                                          case sLo of
                                            D.Finite sl => narrowBelow (st, v, ceilDiv (IntInf.- (sl, rem), nInf))
                                          | _ => true
                                        val ok2 =
                                          if not ok1 then false
                                          else
                                            case sHi of
                                              D.Finite sh => narrowAbove (st, v, IntInf.div (IntInf.+ (sh, rem), nInf))
                                            | _ => true
                                      in
                                        if ok2 then pruneI (i + 1) else false
                                      end
                                  end
                            in
                              pruneI 0
                            end
                        | D.PosInf => true
                        | D.NegInf => false
                    in
                      if not okGen then Failed
                      else
                        let
                          val doms' = !(#doms st)
                          val okSchaus =
                            case D.isSingleton (Array.sub (doms', sumVar)) of
                              NONE => true
                            | SOME sVal =>
                                let
                                  val xLo = Array.array (n, zero)
                                  val xHi = Array.array (n, zero)
                                  fun loadB i =
                                    if i >= n then true
                                    else
                                      let val d = Array.sub (doms', Vector.sub (varVec, i))
                                      in
                                        case (D.min d, D.max d) of
                                          (D.Finite lo, D.Finite hi) =>
                                            (Array.update (xLo, i, lo);
                                             Array.update (xHi, i, hi);
                                             loadB (i + 1))
                                        | _ => false
                                      end
                                in
                                  if loadB 0 then runSchaus (st, sVal, xLo, xHi) else true
                                end
                        in
                          if not okSchaus then Failed
                          else
                            let
                              val doms'' = !(#doms st)
                            in
                              case D.isSingleton (Array.sub (doms'', sumVar)) of
                                NONE => Keep
                              | SOME sVal =>
                                  let
                                    fun checkFixed (i, accSum, accDev) =
                                      if i >= n then
                                        if accSum <> sVal then Failed
                                        else if narrowBelow (st, devVar, accDev) then Entailed
                                        else Failed
                                      else
                                        case D.isSingleton (Array.sub (doms'', Vector.sub (varVec, i))) of
                                          NONE => Keep
                                        | SOME xv =>
                                            checkFixed (i + 1,
                                                        IntInf.+ (accSum, xv),
                                                        IntInf.+ (accDev, IntInf.abs (IntInf.- (IntInf.* (nInf, xv), sVal))))
                                  in
                                    checkFixed (0, zero, zero)
                                  end
                            end
                        end
                    end
                end
            in
              addPropagator (st, true, watchVars, step);
              propagate st
            end
        end
    end

  (* ---- Global constraint: allDifferentExcept0 (sentinel-expanded Regin GAC) ---- *)

  fun reginExcept0Filter (st : store, vec : var vector) : prop_status =
    let
      val n = Vector.length vec
      val doms = !(#doms st)
      val domLists =
        Array.tabulate (n, fn i =>
          case D.toList (Array.sub (doms, Vector.sub (vec, i))) of
            SOME xs => xs
          | NONE => [])
      val allNZ =
        List.concat (List.tabulate (n, fn i =>
          List.filter (fn x => x <> zero) (Array.sub (domLists, i))))
      val nzTable = Vector.fromList (ListSort.sortUnique IntInf.compare allNZ)
      val mNZ = Vector.length nzTable
      fun valIdx x =
        case BinarySearch.find IntInf.compare (nzTable, x) of
          SOME j => j
        | NONE => ~1
      val sentinelIdx = Array.array (n, ~1)
      val nextSent = ref mNZ
      fun assignSentinels i =
        if i >= n then ()
        else
          (if List.exists (fn x => x = zero) (Array.sub (domLists, i)) then
             (Array.update (sentinelIdx, i, !nextSent);
              nextSent := !nextSent + 1)
           else ();
           assignSentinels (i + 1))
      val () = assignSentinels 0
      val m = !nextSent
    in
      if m < n then Failed
      else
        let
          val adj =
            Array.tabulate (n, fn i =>
              let
                val nzJs =
                  List.mapPartial
                    (fn x => if x = zero then NONE else SOME (valIdx x))
                    (Array.sub (domLists, i))
                val s = Array.sub (sentinelIdx, i)
              in
                if s >= 0 then s :: nzJs else nzJs
              end)
          val revAdj = Array.array (m, [])
          val () =
            let
              fun build i =
                if i >= n then ()
                else
                  (List.app (fn j => Array.update (revAdj, j, i :: Array.sub (revAdj, j))) (Array.sub (adj, i));
                   build (i + 1))
            in
              build 0
            end

          val matchVar = Array.array (n, ~1)
          val matchVal = Array.array (m, ~1)
          val dist = Array.array (n, ~1)
          val bfsBuf = Array.array (n, 0)

          fun bfs () : bool =
            let
              val head = ref 0
              val tail = ref 0
              val found = ref false
              fun init i =
                if i >= n then ()
                else
                  (if Array.sub (matchVar, i) = ~1 then
                     (Array.update (dist, i, 0);
                      Array.update (bfsBuf, !tail, i);
                      tail := !tail + 1)
                   else Array.update (dist, i, ~1);
                   init (i + 1))
              val () = init 0
              fun loop () =
                if !head >= !tail then !found
                else
                  let
                    val u = Array.sub (bfsBuf, !head)
                    val () = head := !head + 1
                    val du = Array.sub (dist, u)
                  in
                    List.app
                      (fn j =>
                         let val w = Array.sub (matchVal, j)
                         in
                           if w = ~1 then found := true
                           else if Array.sub (dist, w) = ~1 then
                             (Array.update (dist, w, du + 1);
                              Array.update (bfsBuf, !tail, w);
                              tail := !tail + 1)
                           else ()
                         end)
                      (Array.sub (adj, u));
                    loop ()
                  end
            in
              loop ()
            end

          fun dfs (u : int) : bool =
            let
              val du = Array.sub (dist, u)
              fun try [] = (Array.update (dist, u, ~1); false)
                | try (j :: js) =
                    let val w = Array.sub (matchVal, j)
                    in
                      if w = ~1 orelse (Array.sub (dist, w) = du + 1 andalso dfs w) then
                        (Array.update (matchVar, u, j);
                         Array.update (matchVal, j, u);
                         true)
                      else try js
                    end
            in
              try (Array.sub (adj, u))
            end

          fun hopcroftKarp () =
            if not (bfs ()) then ()
            else
              let
                fun aug i =
                  if i >= n then ()
                  else (if Array.sub (matchVar, i) = ~1 then ignore (dfs i) else (); aug (i + 1))
              in
                aug 0;
                hopcroftKarp ()
              end

          val () = hopcroftKarp ()

          fun allMatched i =
            if i >= n then true
            else Array.sub (matchVar, i) <> ~1 andalso allMatched (i + 1)
        in
          if not (allMatched 0) then Failed
          else
            let
              val totalNodes = n + m
              val reachFree = Array.array (totalNodes, false)
              val rBuf = Array.array (totalNodes, 0)
              val rHead = ref 0
              val rTail = ref 0
              fun seedFree j =
                if j >= m then ()
                else
                  (if Array.sub (matchVal, j) = ~1 then
                     (Array.update (reachFree, n + j, true);
                      Array.update (rBuf, !rTail, n + j);
                      rTail := !rTail + 1)
                   else ();
                   seedFree (j + 1))
              val () = seedFree 0

              fun bfsFree () =
                if !rHead >= !rTail then ()
                else
                  let
                    val u = Array.sub (rBuf, !rHead)
                    val () = rHead := !rHead + 1
                  in
                    if u >= n then
                      let val j = u - n
                      in
                        List.app
                          (fn i =>
                             if Array.sub (matchVar, i) <> j andalso not (Array.sub (reachFree, i)) then
                               (Array.update (reachFree, i, true);
                                Array.update (rBuf, !rTail, i);
                                rTail := !rTail + 1)
                             else ())
                          (Array.sub (revAdj, j))
                      end
                    else
                      let val mj = n + Array.sub (matchVar, u)
                      in
                        if not (Array.sub (reachFree, mj)) then
                          (Array.update (reachFree, mj, true);
                           Array.update (rBuf, !rTail, mj);
                           rTail := !rTail + 1)
                        else ()
                      end;
                    bfsFree ()
                  end
              val () = bfsFree ()

              fun dmNeighbors u =
                if u < n then
                  let val mj = Array.sub (matchVar, u)
                  in
                    List.foldr
                      (fn (j, acc) => if j = mj then acc else (n + j) :: acc)
                      [] (Array.sub (adj, u))
                  end
                else
                  let val mv = Array.sub (matchVal, u - n)
                  in if mv = ~1 then [] else [mv] end

              val (_, comp) = DigraphOrder.sccInt (totalNodes, dmNeighbors)

              fun filterVars (i, allFixed) =
                if i >= n then
                  if allFixed then Entailed else Keep
                else
                  let
                    val v = Vector.sub (vec, i)
                    val mj = Array.sub (matchVar, i)
                    val ci = Array.sub (comp, i)
                    val kept =
                      List.foldr
                        (fn (j, acc) =>
                           if j = mj
                              orelse Array.sub (reachFree, n + j)
                              orelse ci = Array.sub (comp, n + j)
                           then (if j < mNZ then Vector.sub (nzTable, j) else zero) :: acc
                           else acc)
                        [] (Array.sub (adj, i))
                  in
                    if not (narrowOk (st, v, D.fromList kept)) then Failed
                    else
                      let val fixed = Option.isSome (D.isSingleton (Array.sub (!(#doms st), v)))
                      in filterVars (i + 1, allFixed andalso fixed) end
                  end
            in
              filterVars (0, true)
            end
        end
    end

  fun allDifferentExcept0 (st : store, vars : var list) : bool =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
    in
      if !(#failed st) then false
      else
        let
          (* Any variable appearing more than once in vars must equal 0. *)
          val sorted = ListSort.sort Int.compare vars
          fun splitDups ([], singles, dups) = (List.rev singles, List.rev dups)
            | splitDups ([x], singles, dups) = (List.rev (x :: singles), List.rev dups)
            | splitDups (x :: y :: rest, singles, dups) =
                if x = y then
                  let
                    fun dropSame [] = []
                      | dropSame (z :: zs) = if z = x then dropSame zs else z :: zs
                  in
                    splitDups (dropSame rest, singles, x :: dups)
                  end
                else
                  splitDups (y :: rest, x :: singles, dups)
          val (uVars, dupVars) = splitDups (sorted, [], [])
        in
          if not (List.all (fn v => narrowEq (st, v, zero)) dupVars) then false
          else if List.length uVars <= 1 then propagate st
          else
            let
              val vec = Vector.fromList uVars
              val n = Vector.length vec
              fun step st =
                let
                  fun collectFixed (i, nzAcc, fixedCnt) =
                    if i >= n then (nzAcc, fixedCnt)
                    else
                      case D.isSingleton (Array.sub (!(#doms st), Vector.sub (vec, i))) of
                        SOME x =>
                          if x = zero then collectFixed (i + 1, nzAcc, fixedCnt + 1)
                          else collectFixed (i + 1, x :: nzAcc, fixedCnt + 1)
                      | NONE => collectFixed (i + 1, nzAcc, fixedCnt)
                  val (nzFixedRaw, fixedCnt) = collectFixed (0, [], 0)
                  val nzFixed = ListSort.sort IntInf.compare nzFixedRaw
                  fun hasDupInf (a :: (rest as b :: _)) =
                        IntInf.compare (a, b) = EQUAL orelse hasDupInf rest
                    | hasDupInf _ = false
                in
                  if hasDupInf nzFixed then Failed
                  else if fixedCnt = n then Entailed
                  else
                    let
                      val fixedOk =
                        if List.null nzFixed then true
                        else
                          let
                            val fDom = D.fromList nzFixed
                            fun rm i =
                              if i >= n then true
                              else
                                let
                                  val v = Vector.sub (vec, i)
                                  val d = Array.sub (!(#doms st), v)
                                in
                                  case D.isSingleton d of
                                    SOME _ => rm (i + 1)
                                  | NONE =>
                                      if narrowOk (st, v, D.diff (d, fDom)) then rm (i + 1) else false
                                end
                          in
                            rm 0
                          end
                    in
                      if not fixedOk then Failed
                      else
                        let
                          fun scan (i, smallAcc, totalEdges, allSmall) =
                            if i >= n then (List.rev smallAcc, allSmall)
                            else
                              let
                                val v = Vector.sub (vec, i)
                                val d = Array.sub (!(#doms st), v)
                              in
                                case D.size d of
                                  SOME sz =>
                                    if IntInf.<= (sz, reginVarDomCap)
                                       andalso IntInf.<= (IntInf.+ (totalEdges, sz), reginEdgeBudget)
                                    then scan (i + 1, v :: smallAcc, IntInf.+ (totalEdges, sz), allSmall)
                                    else scan (i + 1, smallAcc, totalEdges, false)
                                | NONE => scan (i + 1, smallAcc, totalEdges, false)
                              end
                          val (smallVars, allSmall) = scan (0, [], zero, true)
                        in
                          if allSmall then reginExcept0Filter (st, vec)
                          else if List.length smallVars >= 2 then
                            (case reginExcept0Filter (st, Vector.fromList smallVars) of
                               Failed => Failed
                             | _ => Keep)
                          else Keep
                        end
                    end
                end
            in
              addPropagator (st, true, uVars, step);
              propagate st
            end
        end
    end

  (* ---- Backtracking Search and Branch-and-Bound ---- *)

  fun compareSize (SOME a, SOME b) = IntInf.compare (a, b)
    | compareSize (SOME _, NONE) = LESS
    | compareSize (NONE, SOME _) = GREATER
    | compareSize (NONE, NONE) = EQUAL

  fun selectVar (st : store, sel : var_sel, vars : var list) : var option =
    let
      val doms = !(#doms st)
      val degs = !(#varDegree st)
      fun isUnfixed v = not (Option.isSome (D.isSingleton (Array.sub (doms, v))))
    in
      case sel of
        Leftmost => List.find isUnfixed vars
      | _ =>
          let
            fun better (v, best) =
              let
                val dv = Array.sub (doms, v)
                val db = Array.sub (doms, best)
              in
                case sel of
                  Leftmost => false
                | FirstFail =>
                    compareSize (D.size dv, D.size db) = LESS
                | FirstFailConstrained =>
                    (case compareSize (D.size dv, D.size db) of
                       LESS => true
                     | GREATER => false
                     | EQUAL => Array.sub (degs, v) > Array.sub (degs, best))
                | MinBound =>
                    D.compareBound (D.min dv, D.min db) = LESS
                | MaxBound =>
                    D.compareBound (D.max dv, D.max db) = GREATER
              end
            fun scan ([], best) = best
              | scan (v :: vs, NONE) =
                  if isUnfixed v then scan (vs, SOME v) else scan (vs, NONE)
              | scan (v :: vs, SOME b) =
                  if isUnfixed v andalso better (v, b) then scan (vs, SOME v)
                  else scan (vs, SOME b)
          in
            scan (vars, NONE)
          end
    end

  fun labelWithBudget (budget : budget) (st : store, {vars, sel, ord, obj})
                      (onSolution : (var * IntInf.int) list -> bool) : unit =
    let
      val () = validateBudget budget
      val () = List.app (fn v => checkVar (st, v)) vars
      val () =
        case obj of
          NoObj => ()
        | Minimize v => checkVar (st, v)
        | Maximize v => checkVar (st, v)

      val cp0 = checkpoint st
      val savedPropRem = !(#propStepsRemaining st)
      val () = #propStepsRemaining st := SOME (ref (#maxPropSteps budget))
      val maxNodes = #maxSearchNodes budget
      val nodes = ref 0
      fun tickNode () : unit =
        let val n = !nodes + 1
        in
          nodes := n;
          if n > maxNodes then
            raise BudgetExceeded "FdSolver: search node budget exceeded"
          else ()
        end
      val best : IntInf.int option ref = ref NONE

      fun applyIncumbent () : bool =
        case (obj, !best) of
          (Minimize v, SOME b) =>
            constrainDomain (st, v, D.interval (D.NegInf, D.Finite (IntInf.- (b, one))))
        | (Maximize v, SOME b) =>
            constrainDomain (st, v, D.interval (D.Finite (IntInf.+ (b, one)), D.PosInf))
        | _ => true

      fun emitSolution () : bool =
        let
          val doms = !(#doms st)
          val binding =
            List.map
              (fn v =>
                 case D.isSingleton (Array.sub (doms, v)) of
                   SOME x => (v, x)
                 | NONE => raise Domain)
              vars
        in
          case obj of
            NoObj => onSolution binding
          | Minimize v =>
              (case D.isSingleton (Array.sub (doms, v)) of
                 NONE => raise Domain
               | SOME ov =>
                   let
                     val isBetter =
                       case !best of
                         NONE => true
                       | SOME b => IntInf.< (ov, b)
                   in
                     if isBetter then (best := SOME ov; onSolution binding)
                     else true
                   end)
          | Maximize v =>
              (case D.isSingleton (Array.sub (doms, v)) of
                 NONE => raise Domain
               | SOME ov =>
                   let
                     val isBetter =
                       case !best of
                         NONE => true
                       | SOME b => IntInf.> (ov, b)
                   in
                     if isBetter then (best := SOME ov; onSolution binding)
                     else true
                   end)
        end

      (* Branch on a single variable using the chosen value ordering.
         Returns true to continue searching, false to stop immediately. *)
      fun branchVar (v : var, branchOrd : val_ord, cont : unit -> bool) : bool =
        case branchOrd of
          Up =>
            let
              val cpOuter = checkpoint st
              val outerEpoch = !(#epoch st)
              fun loop () =
                if not (applyIncumbent ()) then true
                else
                  let val d = Array.sub (!(#doms st), v)
                  in
                    case D.isSingleton d of
                      SOME _ => cont ()
                    | NONE =>
                        (case D.min d of
                           D.Finite lo =>
                             let
                               val cp1 = checkpoint st
                               val keep =
                                 if constrainDomain (st, v, D.singleton lo) then cont ()
                                 else (tickNode (); true)
                               val () = restore (st, cp1)
                               val () = #epoch st := outerEpoch
                             in
                               if not keep then false
                               else if not (applyIncumbent ()) then true
                               else if constrainDomain (st, v, D.interval (D.Finite (IntInf.+ (lo, one)), D.PosInf)) then
                                 loop ()
                               else true
                             end
                         | _ => raise Domain)
                  end
              val keep = loop ()
                handle e => (restore (st, cpOuter); #epoch st := outerEpoch + 1; raise e)
            in
              restore (st, cpOuter);
              #epoch st := outerEpoch + 1;
              keep
            end
        | Down =>
            let
              val cpOuter = checkpoint st
              val outerEpoch = !(#epoch st)
              fun loop () =
                if not (applyIncumbent ()) then true
                else
                  let val d = Array.sub (!(#doms st), v)
                  in
                    case D.isSingleton d of
                      SOME _ => cont ()
                    | NONE =>
                        (case D.max d of
                           D.Finite hi =>
                             let
                               val cp1 = checkpoint st
                               val keep =
                                 if constrainDomain (st, v, D.singleton hi) then cont ()
                                 else (tickNode (); true)
                               val () = restore (st, cp1)
                               val () = #epoch st := outerEpoch
                             in
                               if not keep then false
                               else if not (applyIncumbent ()) then true
                               else if constrainDomain (st, v, D.interval (D.NegInf, D.Finite (IntInf.- (hi, one)))) then
                                 loop ()
                               else true
                             end
                         | _ => raise Domain)
                  end
              val keep = loop ()
                handle e => (restore (st, cpOuter); #epoch st := outerEpoch + 1; raise e)
            in
              restore (st, cpOuter);
              #epoch st := outerEpoch + 1;
              keep
            end
        | Bisect =>
            let
              val d = Array.sub (!(#doms st), v)
            in
              case (D.min d, D.max d) of
                (D.Finite lo, D.Finite hi) =>
                  let
                    val mid = IntInf.div (IntInf.+ (lo, hi), two)
                    val cp1 = checkpoint st
                    val keep1 =
                      if constrainDomain (st, v, D.interval (D.NegInf, D.Finite mid)) then cont ()
                      else true
                    val () = restore (st, cp1)
                  in
                    if not keep1 then false
                    else
                      let
                        val cp2 = checkpoint st
                        val keep2 =
                          if applyIncumbent ()
                             andalso constrainDomain (st, v, D.interval (D.Finite (IntInf.+ (mid, one)), D.PosInf))
                          then cont ()
                          else true
                        val () = restore (st, cp2)
                      in
                        keep2
                      end
                  end
              | _ => raise Domain
            end

      fun finishObj () : bool =
        (tickNode ();
         case obj of
           NoObj => emitSolution ()
         | Minimize ov =>
             (case D.isSingleton (Array.sub (!(#doms st), ov)) of
                SOME _ => emitSolution ()
              | NONE => branchVar (ov, Up, finishObj))
         | Maximize ov =>
             (case D.isSingleton (Array.sub (!(#doms st), ov)) of
                SOME _ => emitSolution ()
              | NONE => branchVar (ov, Down, finishObj)))

      fun search () : bool =
        (tickNode ();
         if not (applyIncumbent ()) then true
         else
           case selectVar (st, sel, vars) of
             NONE => finishObj ()
           | SOME v => branchVar (v, ord, search))
    in
      (if propagate st then ignore (search ()) else ())
      handle e => (#propStepsRemaining st := savedPropRem; restore (st, cp0); raise e);
      #propStepsRemaining st := savedPropRem;
      restore (st, cp0)
    end

  fun label (st : store, opts) (onSolution : (var * IntInf.int) list -> bool) : unit =
    labelWithBudget defaultBudget (st, opts) onSolution

  (* ---- Deterministic Local Search (Steepest-Descent Hill Climbing) ---- *)

  fun localSearch (st : store,
                   {vars, initial, obj, neighbors, maxSteps}
                   : {vars : var list, initial : IntInf.int vector, obj : var,
                      neighbors : IntInf.int vector -> IntInf.int vector list,
                      maxSteps : int}) : (IntInf.int vector * IntInf.int) option =
    let
      val () = checkVar (st, obj)
      val () = List.app (fn v => checkVar (st, v)) vars
      val varVec = Vector.fromList vars
      val n = Vector.length varVec
      val () = if Vector.length initial <> n orelse maxSteps < 0 then raise Domain else ()

      fun evalCandidate (cand : IntInf.int vector) : IntInf.int option =
        if Vector.length cand <> n then NONE
        else
          let
            val cp = checkpoint st
            fun run () =
              if !(#failed st) then NONE
              else
                let
                  fun fixVars i =
                    if i >= n then true
                    else narrowEq (st, Vector.sub (varVec, i), Vector.sub (cand, i))
                         andalso fixVars (i + 1)
                in
                  if not (fixVars 0) orelse not (propagate st) then NONE
                  else
                    let val dObj = Array.sub (!(#doms st), obj)
                    in
                      case D.isSingleton dObj of
                        SOME ov => SOME ov
                      | NONE =>
                          (case D.min dObj of
                             D.Finite lo =>
                               if constrainDomain (st, obj, D.singleton lo) then SOME lo
                               else NONE
                           | _ => NONE)
                    end
                end
            val res = run ()
              handle e => (restore (st, cp); raise e)
          in
            restore (st, cp);
            res
          end
    in
      case evalCandidate initial of
        NONE => NONE
      | SOME initObj =>
          let
            fun climb (cur, curObj, remSteps) =
              if remSteps <= 0 then SOME (cur, curObj)
              else
                let
                  fun pickBest ([], best) = best
                    | pickBest (cand :: rest, best) =
                        (case evalCandidate cand of
                           NONE => pickBest (rest, best)
                         | SOME cObj =>
                             let
                               val thresh =
                                 case best of
                                   NONE => curObj
                                 | SOME (_, bObj) => bObj
                             in
                               if IntInf.< (cObj, thresh) then
                                 pickBest (rest, SOME (cand, cObj))
                               else pickBest (rest, best)
                             end)
                in
                  case pickBest (neighbors cur, NONE) of
                    NONE => SOME (cur, curObj)
                  | SOME (nxt, nxtObj) => climb (nxt, nxtObj, remSteps - 1)
                end
          in
            climb (initial, initObj, maxSteps)
          end
    end
end
