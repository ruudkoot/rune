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

  type int_queue =
    {buf : int array ref, head : int ref, tail : int ref}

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
     trail : trail_entry array ref,
     trailLen : int ref,
     epoch : int ref,
     failed : bool ref,
     inPropagate : bool ref,
     unboundedShifts : int ref}

  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val two : IntInf.int = IntInf.fromInt 2
  val negOne : IntInf.int = IntInf.fromInt ~1
  val boolDom : D.t = D.interval (D.Finite zero, D.Finite one)
  val maxUnboundedShifts : int = 1024
  val reginEdgeBudget : IntInf.int = IntInf.fromInt 50000
  val reginVarDomCap : IntInf.int = IntInf.fromInt 5000

  (* ---- General deterministic utilities ---- *)

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            if cmp (x, y) <> GREATER then x :: merge (xs, y :: ys)
            else y :: merge (x :: xs, ys)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun msort [] = []
        | msort [x] = [x]
        | msort zs =
            let val (a, b) = split (zs, [], [])
            in merge (msort a, msort b) end
    in
      msort xs
    end

  fun uniqBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      val sorted = sortBy cmp xs
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, []) = dedup (rest, [x])
        | dedup (x :: rest, y :: acc) =
            if cmp (x, y) = EQUAL then dedup (rest, y :: acc)
            else dedup (rest, x :: y :: acc)
    in
      dedup (sorted, [])
    end

  fun uniqInts (xs : int list) : int list = uniqBy Int.compare xs

  fun hasDupInts (xs : int list) : bool =
    let
      val sorted = sortBy Int.compare xs
      fun check (a :: (rest as b :: _)) = a = b orelse check rest
        | check _ = false
    in
      check sorted
    end

  fun binarySearch (cmp : 'a * 'a -> order) (vec : 'a vector) (key : 'a) : int option =
    let
      fun go (lo, hi) =
        if lo > hi then NONE
        else
          let val mid = lo + (hi - lo) div 2
          in
            case cmp (Vector.sub (vec, mid), key) of
              EQUAL => SOME mid
            | LESS => go (mid + 1, hi)
            | GREATER => go (lo, mid - 1)
          end
    in
      go (0, Vector.length vec - 1)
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

  fun newQueue () : int_queue =
    {buf = ref (Array.array (16, 0)), head = ref 0, tail = ref 0}

  fun qIsEmpty ({head, tail, ...} : int_queue) : bool = !head = !tail

  fun qPush ({buf, head, tail} : int_queue, x : int) : unit =
    let
      val t = !tail
      val cur = !buf
      val len = Array.length cur
    in
      if t >= len then
        let
          val h = !head
          val count = t - h
          val newCap = if count * 2 >= len then len * 2 else len
          val newBuf = Array.array (newCap, 0)
          fun copyLoop i =
            if i >= count then ()
            else (Array.update (newBuf, i, Array.sub (cur, h + i)); copyLoop (i + 1))
          val () = copyLoop 0
        in
          buf := newBuf;
          head := 0;
          tail := count + 1;
          Array.update (newBuf, count, x)
        end
      else
        (Array.update (cur, t, x); tail := t + 1)
    end

  fun qPop ({buf, head, tail} : int_queue) : int option =
    let
      val h = !head
      val t = !tail
    in
      if h >= t then NONE
      else
        let
          val x = Array.sub (!buf, h)
          val h' = h + 1
        in
          if h' = t then (head := 0; tail := 0) else head := h';
          SOME x
        end
    end

  fun qDrainToList (q : int_queue) : int list =
    let
      fun go acc =
        case qPop q of
          NONE => List.rev acc
        | SOME x => go (x :: acc)
    in
      go []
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
     trail = ref (Array.array (64, dummyTrail)),
     trailLen = ref 0,
     epoch = ref 0,
     failed = ref false,
     inPropagate = ref false,
     unboundedShifts = ref 0}

  fun pushTrail (st : store, entry : trail_entry) : unit =
    let
      val len = !(#trailLen st)
      val () = growArray (#trail st, len + 1, dummyTrail)
    in
      Array.update (!(#trail st), len, entry);
      #trailLen st := len + 1
    end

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
     !(#trailLen st))

  fun restore (st : store, mark : int) : unit =
    let
      val len = !(#trailLen st)
    in
      if mark < 0 orelse mark > len then raise Subscript
      else
        let
          val () = clearQueues st
          val tr = !(#trail st)
          fun undo i =
            if i < mark then ()
            else
              (case Array.sub (tr, i) of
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
               Array.update (tr, i, dummyTrail);
               undo (i - 1))
        in
          undo (len - 1);
          #trailLen st := mark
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
                  else
                    case Array.sub (!(#propFns st), p) () of
                      Failed => (failStore st; false)
                    | Entailed => (deactivateProp (st, p); loop ())
                    | Keep => loop ()
                end
        val res = loop ()
          handle e => (#inPropagate st := false; raise e)
      in
        #inPropagate st := false;
        res
      end

  fun constrainDomain (st : store, v : var, dom : D.t) : bool =
    (checkVar (st, v);
     if !(#failed st) then false
     else if narrowOk (st, v, dom) then propagate st
     else false)

  (* ---- Iterative Tarjan SCC ---- *)

  fun tarjanSCC (n : int, neighbors : int -> int list) : int * int array =
    let
      val index = Array.array (n, ~1)
      val low = Array.array (n, 0)
      val onStack = Array.array (n, false)
      val comp = Array.array (n, ~1)
      val nextIdx = ref 0
      val nextComp = ref 0
      val sccStack : int list ref = ref []
      val callStack : (int * int list) list ref = ref []

      fun visitNode u =
        let val idx = !nextIdx
        in
          nextIdx := idx + 1;
          Array.update (index, u, idx);
          Array.update (low, u, idx);
          Array.update (onStack, u, true);
          sccStack := u :: !sccStack;
          callStack := (u, neighbors u) :: !callStack
        end

      fun popComponent (root, c) =
        case !sccStack of
          [] => ()
        | v :: vs =>
            (sccStack := vs;
             Array.update (onStack, v, false);
             Array.update (comp, v, c);
             if v = root then () else popComponent (root, c))

      fun runDFS () =
        case !callStack of
          [] => ()
        | (u, w :: ws) :: rest =>
            (callStack := (u, ws) :: rest;
             if Array.sub (index, w) = ~1 then
               visitNode w
             else if Array.sub (onStack, w) then
               let
                 val iw = Array.sub (index, w)
                 val lu = Array.sub (low, u)
               in
                 if iw < lu then Array.update (low, u, iw) else ()
               end
             else ();
             runDFS ())
        | (u, []) :: rest =>
            (callStack := rest;
             if Array.sub (low, u) = Array.sub (index, u) then
               let val c = !nextComp
               in nextComp := c + 1; popComponent (u, c) end
             else ();
             (case rest of
                (parent, _) :: _ =>
                  let
                    val lu = Array.sub (low, u)
                    val lp = Array.sub (low, parent)
                  in
                    if lu < lp then Array.update (low, parent, lu) else ()
                  end
              | [] => ());
             runDFS ())

      fun scan i =
        if i >= n then ()
        else
          (if Array.sub (index, i) = ~1 then (visitNode i; runDFS ()) else ();
           scan (i + 1))
    in
      scan 0;
      (!nextComp, comp)
    end

  (* ---- Linear arithmetic ---- *)

  fun normalizeTerms (terms : (IntInf.int * var) list) : (IntInf.int * var) list =
    let
      val sorted = sortBy (fn ((_, v1), (_, v2)) => Int.compare (v1, v2)) terms
      fun combine ([], acc) = List.rev acc
        | combine ((c, v) :: rest, []) =
            if c = zero then combine (rest, []) else combine (rest, [(c, v)])
        | combine ((c, v) :: rest, (c0, v0) :: acc) =
            if v = v0 then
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
    if !(#failed st) then false
    else
      let
        val () = List.app (fn (_, v) => checkVar (st, v)) terms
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
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, x); checkVar (st, y); checkVar (st, z))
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

  fun divMod (st : store, x : var, y : var, q : var, r : var) : bool =
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, x); checkVar (st, y); checkVar (st, q); checkVar (st, r))
      in
        if not (narrowNeq (st, y, zero)) then false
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
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, x); checkVar (st, y); checkVar (st, q); checkVar (st, r))
      in
        if not (narrowNeq (st, y, zero)) then false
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
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, x); checkVar (st, y))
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
          val () = #inPropagate st := savedInProp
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
          val tr = !(#trail st)
          val tLen = !(#trailLen st)
          fun scanTrail i =
            if i >= tLen then ()
            else
              (case Array.sub (tr, i) of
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
    if !(#failed st) then false
    else
      let
        val () = checkVar (st, b)
      in
        if not (narrowOk (st, b, boolDom)) then false
        else
          case D.isSingleton (Array.sub (!(#doms st), b)) of
            SOME v => if v = one then postPos st else postNeg st
          | NONE =>
              let
                val (okPos, varsPos) = probe (st, postPos)
                val (okNeg, varsNeg) = probe (st, postNeg)
              in
                case (okPos, okNeg) of
                  (false, false) => (failStore st; false)
                | (true, false) =>
                    if narrowEq (st, b, one) then postPos st else false
                | (false, true) =>
                    if narrowEq (st, b, zero) then postNeg st else false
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
    if !(#failed st) then false
    else
      let
        val () = checkVar (st, b)
        val () = List.app (fn (_, v) => checkVar (st, v)) terms
        val norm = normalizeTerms terms
      in
        if not (narrowOk (st, b, boolDom)) then false
        else if List.null norm then
          let val truth = if evalConstRel (r, rhs) then one else zero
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
                    else NONE
                | Neq =>
                    if exact then SOME (lo <> rhs)
                    else if (not hasNeg andalso IntInf.> (lo, rhs))
                            orelse (not hasPos andalso IntInf.< (hi, rhs)) then SOME true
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

  fun reifyDomain (st : store, b : var, x : var, target : D.t) : bool =
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, b); checkVar (st, x))
      in
        if not (narrowOk (st, b, boolDom)) then false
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
    if !(#failed st) then false
    else
      (checkVar (st, x); checkVar (st, y);
       if narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom) then
         linear (st, [(one, x), (one, y)], Eq, one)
       else false)

  fun boolAnd (st : store, r : var, x : var, y : var) : bool =
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
      in
        if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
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
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
      in
        if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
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
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
      in
        if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
          false
        else if x = y then
          if narrowEq (st, r, zero) then propagate st else false
        else
          let
            fun xorVal (a, b) = if a = b then zero else one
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
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
      in
        if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
          false
        else if x = y then
          if narrowEq (st, r, one) then propagate st else false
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
    if !(#failed st) then false
    else
      let
        val () = (checkVar (st, r); checkVar (st, x); checkVar (st, y))
      in
        if not (narrowOk (st, r, boolDom) andalso narrowOk (st, x, boolDom) andalso narrowOk (st, y, boolDom)) then
          false
        else if x = y then
          if narrowEq (st, r, one) then propagate st else false
        else
          let
            fun eqVal (a, b) = if a = b then one else zero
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
    if !(#failed st) then false
    else
      let
        val () = List.app (fn v => checkVar (st, v)) vars
      in
        if hasDupInts vars then (failStore st; false)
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
                val sortedFixed = sortBy IntInf.compare fixed
                fun hasDupInf (a :: (rest as b :: _)) = a = b orelse hasDupInf rest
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
              (D.Finite lo, D.Finite hi) => gather (i + 1, (v, lo, hi) :: acc)
            | _ => gather (i + 1, acc)
          end
      val bounded = gather (0, [])
      val byHi = sortBy (fn ((_, _, h1), (_, _, h2)) => IntInf.compare (h1, h2)) bounded
      val distinctLos = uniqBy IntInf.compare (List.map #2 bounded)

      fun checkLo [] = true
        | checkLo (lo :: restLos) =
            let
              (* Walk all vars with v_lo >= lo in ascending order of v_hi. *)
              val elig = List.filter (fn (_, l, _) => IntInf.>= (l, lo)) byHi
              fun scan ([], _, _) = true
                | scan ((v, _, hi) :: rest, cnt, inHall) =
                    let
                      val cnt' = cnt + 1
                      val inHall' = v :: inHall
                      val atGroupEnd =
                        case rest of
                          (_, _, nextHi) :: _ => nextHi <> hi
                        | [] => true
                    in
                      if not atGroupEnd then scan (rest, cnt', inHall')
                      else
                        let val span = IntInf.+ (IntInf.- (hi, lo), one)
                        in
                          if IntInf.< (span, IntInf.fromInt cnt') then false
                          else if span = IntInf.fromInt cnt' then
                            let
                              val hallSet = D.interval (D.Finite lo, D.Finite hi)
                              val hallSorted = sortBy Int.compare inHall'
                              fun inList (x, []) = false
                                | inList (x, y :: ys) =
                                    if x = y then true
                                    else if x < y then false
                                    else inList (x, ys)
                              fun pruneOthers i =
                                if i >= n then true
                                else
                                  let val w = Vector.sub (vec, i)
                                  in
                                    if inList (w, hallSorted) then pruneOthers (i + 1)
                                    else
                                      let val dw = Array.sub (!(#doms st), w)
                                      in
                                        if D.disjoint (dw, hallSet) then pruneOthers (i + 1)
                                        else if narrowOk (st, w, D.diff (dw, hallSet)) then pruneOthers (i + 1)
                                        else false
                                      end
                                  end
                            in
                              if pruneOthers 0 then scan (rest, cnt', inHall') else false
                            end
                          else
                            scan (rest, cnt', inHall')
                        end
                    end
            in
              if scan (elig, 0, []) then checkLo restLos else false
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
          val allVals = uniqBy IntInf.compare (Vector.foldr (fn (xs, acc) => xs @ acc) [] lists)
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
                           case binarySearch IntInf.compare valTable x of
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

                  val (_, comp) = tarjanSCC (totalNodes, dmNeighbors)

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
    if !(#failed st) then false
    else
      let
        val () = List.app (fn v => checkVar (st, v)) vars
      in
        if hasDupInts vars then (failStore st; false)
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
                val fixed = sortBy IntInf.compare (collectFixed (0, []))
                fun hasDupInf (a :: (rest as b :: _)) = a = b orelse hasDupInf rest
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
    if !(#failed st) then false
    else
      let
        val () = List.app (fn v => checkVar (st, v)) vars
        val () = List.app (fn (_, c) => checkVar (st, c)) counts
        val n = List.length vars
        val nInf = IntInf.fromInt n

        (* Sort counts by key and equate duplicate keys *)
        val sortedCounts = sortBy (fn ((k1, _), (k2, _)) => IntInf.compare (k1, k2)) counts
        fun dedupCounts ([], acc) = SOME (List.rev acc)
          | dedupCounts ((k, c) :: rest, []) = dedupCounts (rest, [(k, c)])
          | dedupCounts ((k, c) :: rest, (k0, c0) :: acc) =
              if k = k0 then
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
                                  val (_, comp) = tarjanSCC (tNode + 1, resNeighbors)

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

  (* ---- Global constraint: element (1-based indexing) ---- *)

  fun element (st : store, idx : var, arr : var vector, valVar : var) : bool =
    if !(#failed st) then false
    else
      let
        val () = checkVar (st, idx)
        val () = checkVar (st, valVar)
        val () = Vector.app (fn v => checkVar (st, v)) arr
        val n = Vector.length arr
      in
        if n = 0 then (failStore st; false)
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
                fun scan ([], suppIdx, suppVal) = (suppIdx, suppVal)
                  | scan (kInf :: rest, suppIdx, suppVal) =
                      let
                        val k = IntInf.toInt kInf
                        val dElem = Array.sub (!(#doms st), Vector.sub (arr, k - 1))
                      in
                        if D.disjoint (dElem, dVal) then
                          scan (rest, suppIdx, suppVal)
                        else
                          scan (rest, kInf :: suppIdx, D.union (suppVal, dElem))
                      end
                val (suppIdx, suppVal) = scan (idxVals, [], D.empty)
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
    if !(#failed st) then false
    else
      let
        val () = List.app (fn row => List.app (fn v => checkVar (st, v)) row) rows
      in
        if List.null rows then true
        else
          let
            val uniqTuples = uniqBy compareIntInfList tuples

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
                                (Array.update (supp, i, Vector.sub (tVec, i) :: Array.sub (supp, i));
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
    if !(#failed st) then false
    else
      let
        val () = checkVar (st, limit)
        val () =
          List.app
            (fn {start, dur, end_, height} =>
               (checkVar (st, start); checkVar (st, dur); checkVar (st, end_); checkVar (st, height)))
            tasks
      in
        if not (narrowBelow (st, limit, zero)) then false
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
                      sortBy (fn ((t1, _), (t2, _)) => IntInf.compare (t1, t2)) (!events)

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
                                    val starts = uniqBy IntInf.compare (List.map #1 bTasks)
                                    val ends = uniqBy IntInf.compare (List.map #2 bTasks)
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
    if !(#failed st) then false
    else
      let
        val () = Vector.app (fn v => checkVar (st, v)) succs
        val n = Vector.length succs
      in
        if n = 0 then true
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
                                  val (numSCC, _) = tarjanSCC (n, domNeighbors)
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
    if !(#failed st) then false
    else
      let
        val () = List.app (fn v => checkVar (st, v)) vars
        val n = List.length vars
      in
        if n = 0 then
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
              case binarySearch Int.compare stateVec q of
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
                  else (Array.update (outTrans, i, uniqBy cmpTrans (Array.sub (outTrans, i))); clean (i + 1))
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
    if !(#failed st) then false
    else
      let
        val () = List.app (fn r => List.app (fn v => checkVar (st, v)) r) rows
        fun postPairs (r1 :: (rest as r2 :: _)) =
              postLexLe (st, r1, r2) andalso postPairs rest
          | postPairs _ = true
      in
        if postPairs rows then propagate st else false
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

  fun label (st : store, {vars, sel, ord, obj}) (onSolution : (var * IntInf.int) list -> bool) : unit =
    let
      val () = List.app (fn v => checkVar (st, v)) vars
      val () =
        case obj of
          NoObj => ()
        | Minimize v => checkVar (st, v)
        | Maximize v => checkVar (st, v)

      val cp0 = checkpoint st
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
                                 else true
                               val () = restore (st, cp1)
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
                handle e => (restore (st, cpOuter); raise e)
            in
              restore (st, cpOuter);
              keep
            end
        | Down =>
            let
              val cpOuter = checkpoint st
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
                                 else true
                               val () = restore (st, cp1)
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
                handle e => (restore (st, cpOuter); raise e)
            in
              restore (st, cpOuter);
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
        case obj of
          NoObj => emitSolution ()
        | Minimize ov =>
            (case D.isSingleton (Array.sub (!(#doms st), ov)) of
               SOME _ => emitSolution ()
             | NONE => branchVar (ov, Up, finishObj))
        | Maximize ov =>
            (case D.isSingleton (Array.sub (!(#doms st), ov)) of
               SOME _ => emitSolution ()
             | NONE => branchVar (ov, Down, finishObj))

      fun search () : bool =
        if not (applyIncumbent ()) then true
        else
          case selectVar (st, sel, vars) of
            NONE => finishObj ()
          | SOME v => branchVar (v, ord, search)
    in
      (if propagate st then ignore (search ()) else ())
      handle e => (restore (st, cp0); raise e);
      restore (st, cp0)
    end
end
