(* requires: Fiber Atomic Int List Real Runtime SML90 String Time *)
(* Fibers, by the text of FIBER. The checks whose case begins with another-
   have a second fiber, which FIBER/one-fiber-alone says where there is none;
   the rest are what a fiber sees that is alone. Nothing here depends on
   which of two fibers runs first: what the order decides is waited for. *)
structure TestFiber =
struct
  structure A = Atomic
  structure F = Fiber

  val eqI = T.eq T.int
  val eqL = T.eq (T.list T.int)
  val eqB = T.eq T.bool
  val eqS = T.eq T.string
  val eqO = T.eq (T.option T.int)
  fun isFail (Fail _) = true
    | isFail _ = false

  (* what f gives in a fiber of its own *)
  fun apart (f : unit -> 'a) : 'a =
    let
      val w = F.wait ()
      val _ = F.spawn (fn () => ignore (F.unpark (w, SOME (f ()) handle _ => NONE)))
    in valOf (F.park w) end

  (* ---- one fiber ---- *)
  val () = eqB ("Fiber.self/is-itself", true, fn () => F.self () = F.self ())
  val () = T.check ("Fiber.workers/at-least-one", fn () => F.workers () >= 1)
  val () = T.eq T.unit ("Fiber.yield/alone", (), fn () => F.yield ())

  (* the thread that a fiber runs on, which only foreign code tells *)
  val () = eqL ("Fiber.bound/gives", [1, 2], fn () => [F.bound (F.Main, fn () => 1), F.bound (F.Own, fn () => 2)])
  val () = eqL ("Fiber.bound/inside", [3, 4], fn () =>
        List.map (fn (p, n) => F.bound (p, fn () => F.bound (p, fn () => n - 1) + 1)) [(F.Main, 3), (F.Own, 4)])
  val () = T.raises ("Fiber.bound/another-place", isFail, fn () => F.bound (F.Main, fn () => F.bound (F.Own, fn () => 1)))
  val () = eqL ("Fiber.bound/ends-as-it-raises", [5, 6, 7], fn () =>
        let
          val a = F.bound (F.Own, fn () => raise Subscript) handle Subscript => 5
          val b = F.bound (F.Main, fn () => (ignore (F.bound (F.Own, fn () => 1)); 1) handle Fail _ => 6)
        in [a, b, F.bound (F.Own, fn () => 7)] end)
  val () = eqL ("Fiber.bound/an-interrupt-comes-later", [8, 0], fn () =>
        let
          val was = Runtime.maskInterrupt true
          val () = F.interrupt (F.self ())
          val a = F.bound (F.Own, fn () => (F.yield (); 8))
          val b = (ignore (Runtime.maskInterrupt was); F.yield (); 1) handle SML90.Interrupt => 0
        in [a, b] end)

  (* a wait takes the one value it was given, whatever that is made of *)
  fun taken (name, same, x) =
    T.check ("Fiber.park/given-before-" ^ name, fn () =>
      let val w = F.wait () val given = F.unpark (w, x) in given andalso same (F.park w, x) end)
  datatype tree = Leaf | Node of tree * int * tree
  val () = taken ("unit", op =, ())
  val () = taken ("int", op =, valOf Int.minInt)
  val () = taken ("real", Real.==, 0.1)
  val () = taken ("real-of-the-ends", Real.==, 5.0E~324)
  val () = taken ("string", op =, "given")
  val () = taken ("nil", op =, [] : int list)
  val () = taken ("list", op =, [1, 2, 3])
  val () = taken ("pair", op =, (1, "one"))
  val () = taken ("constant", op =, Leaf)
  val () = taken ("tree", op =, Node (Leaf, 1, Node (Leaf, 2, Leaf)))
  val () = taken ("function", fn (f, g) => f 3 = 7 andalso g 3 = 7, fn x => 2 * x + 1)
  val () = taken ("exception", fn (Fail a, Fail b) => a = b | _ => false, Fail "a value")
  val () = taken ("ref", op =, ref 1)
  val () = T.check ("Fiber.park/given-before-another-wait", fn () =>
        let val w = F.wait () val inner = F.wait ()
        in F.unpark (inner, w) andalso not (F.unpark (F.park inner, 1)) end)

  (* an interrupt: at the next wait, once, and not where nothing waits *)
  fun cut f = (ignore (f ()); false) handle SML90.Interrupt => true
  val () = T.eq (T.list T.bool) ("Fiber.interrupt/its-own", [true, false, true, true], fn () =>
        let
          val self = F.self ()
          fun parks () = F.park (F.wait () : int F.wait)
          val a = (F.interrupt self; F.interrupt self; cut parks)
          val b = cut F.yield
          val c = (F.interrupt self; cut F.yield)
          val d = (F.interrupt self; cut (fn () => F.parkUntil (F.wait () : int F.wait, Time.+ (Runtime.clock (), Time.fromSeconds 1000))))
        in [a, b, c, d] end)
  val () = eqL ("Fiber.interrupt/a-value-that-is-there", [1, 0], fn () =>
        let
          val w = F.wait ()
          val _ = F.unpark (w, 1)
          val () = F.interrupt (F.self ())
          val got = F.park w
        in [got, F.park (F.wait ()) handle SML90.Interrupt => 0] end)
  val () = T.eq (T.list T.bool) ("Fiber.interrupt/masked", [false, true], fn () =>
        let
          val was = Runtime.maskInterrupt true
          val () = F.interrupt (F.self ())
          val a = cut F.yield
          val _ = Runtime.maskInterrupt was
          val b = cut F.yield
        in [a, b] end)

  val () = T.raises ("Fiber.park/twice", isFail, fn () =>
        let val w = F.wait () in ignore (F.unpark (w, 1)); ignore (F.park w); F.park w end)
  val () = T.raises ("Fiber.park/of-the-one-before", isFail, fn () =>
        let val old : int F.wait = F.wait () val new : int F.wait = F.wait () in F.park old end)
  val () = T.raises ("Fiber.park/of-the-one-before-given", isFail, fn () =>
        let val old = F.wait () val given = F.unpark (old, 1) val new : int F.wait = F.wait ()
        in if given then F.park old else 0 end)
  val () = eqI ("Fiber.park/after-one-refused", 5, fn () =>
        let
          val old : int F.wait = F.wait ()
          val new = F.wait ()
          val refused = (F.park old; false) handle Fail _ => true
        in if refused andalso F.unpark (new, 5) then F.park new else 0 end)

  val () = eqB ("Fiber.wait/ends-the-one-before", false, fn () =>
        let val old = F.wait () val new : int F.wait = F.wait () in F.unpark (old, 1) end)
  val () = eqI ("Fiber.wait/what-the-one-before-was-given-is-lost", 2, fn () =>
        let
          val old = F.wait ()
          val _ = F.unpark (old, 1)
          val new = F.wait ()
        in if F.unpark (new, 2) then F.park new else 0 end)
  val () = eqL ("Fiber.wait/one-after-another", [1, 2, 3, 4, 5], fn () =>
        List.map (fn i => let val w = F.wait () in ignore (F.unpark (w, i)); F.park w end) [1, 2, 3, 4, 5])

  val () = T.eq (T.triple (T.bool, T.bool, T.int)) ("Fiber.unpark/the-first-wins", (true, false, 1), fn () =>
        let val w = F.wait () val a = F.unpark (w, 1) val b = F.unpark (w, 2) in (a, b, F.park w) end)
  val () = eqB ("Fiber.unpark/of-one-taken", false, fn () =>
        let val w = F.wait () in ignore (F.unpark (w, 1)); ignore (F.park w); F.unpark (w, 2) end)
  val () = eqI ("Fiber.unpark/one-that-is-over-leaves-the-next", 4, fn () =>
        let
          val old = F.wait ()
          val new = F.wait ()
          val a = F.unpark (old, 3)
          val b = F.unpark (new, 4)
          val c = F.unpark (old, 5)
        in if a orelse not b orelse c then 0 else F.park new end)

  (* a wait with a time at which it ends *)
  fun after ms = Time.+ (Runtime.clock (), Time.fromMilliseconds ms)
  val () = eqO ("Fiber.parkUntil/given-before", SOME 1, fn () =>
        let val w = F.wait () in ignore (F.unpark (w, 1)); F.parkUntil (w, after 60000) end)
  val () = eqO ("Fiber.parkUntil/given-before-a-time-that-is-past", SOME 1, fn () =>
        let val w = F.wait () in ignore (F.unpark (w, 1)); F.parkUntil (w, Time.zeroTime) end)
  val () = eqO ("Fiber.parkUntil/a-time-that-is-past", NONE, fn () => F.parkUntil (F.wait (), Time.zeroTime))
  val () = T.check ("Fiber.parkUntil/not-before-the-time", fn () =>
        let val t = after 20 val w : int F.wait = F.wait ()
        in not (isSome (F.parkUntil (w, t))) andalso Time.>= (Runtime.clock (), t) end)
  val () = eqB ("Fiber.parkUntil/the-time-ends-the-wait", false, fn () =>
        let val w = F.wait () in ignore (F.parkUntil (w, after 1)); F.unpark (w, 1) end)
  val () = T.raises ("Fiber.parkUntil/twice", isFail, fn () =>
        let val w : int F.wait = F.wait () in ignore (F.parkUntil (w, Time.zeroTime)); F.parkUntil (w, Time.zeroTime) end)
  val () = T.raises ("Fiber.parkUntil/of-the-one-before", isFail, fn () =>
        let val old : int F.wait = F.wait () val new : int F.wait = F.wait () in F.parkUntil (old, Time.zeroTime) end)
  val () = eqI ("Fiber.parkUntil/the-next-is-parked-on", 2, fn () =>
        let
          val old : int F.wait = F.wait ()
          val none = F.parkUntil (old, after 1)
          val new = F.wait ()
        in if isSome none orelse F.unpark (old, 1) orelse not (F.unpark (new, 2)) then 0 else F.park new end)

  (* a fiber's values under keys *)
  val () = eqO ("Fiber.key/none-yet", NONE, fn () => F.getLocal (F.key ()))
  val () = eqO ("Fiber.key/each-its-own", NONE, fn () =>
        let val k = F.key () val l = F.key () in F.setLocal (k, 1); F.getLocal l end)
  val () = eqO ("Fiber.getLocal/set", SOME 1, fn () => let val k = F.key () in F.setLocal (k, 1); F.getLocal k end)
  val () = T.check ("Fiber.getLocal/a-function", fn () =>
        let val k = F.key () in F.setLocal (k, fn x => x + 1); valOf (F.getLocal k) 2 = 3 end)
  val () = T.check ("Fiber.getLocal/a-real", fn () =>
        let val k = F.key () in F.setLocal (k, 0.1); Real.== (valOf (F.getLocal k), 0.1) end)
  val () = eqO ("Fiber.setLocal/the-last", SOME 3, fn () =>
        let val k = F.key () in List.app (fn x => F.setLocal (k, x)) [1, 2, 3]; F.getLocal k end)
  val () = eqL ("Fiber.setLocal/thirty-keys", List.tabulate (30, fn i => i * i), fn () =>
        let
          val keys = List.tabulate (30, fn i => (i, F.key ()))
          val () = List.app (fn (_, k) => F.setLocal (k, ~1)) keys
          val () = List.app (fn (i, k) => F.setLocal (k, i * i)) (List.rev keys)
        in List.map (fn (_, k) => valOf (F.getLocal k)) keys end)
  val () = T.eq (T.pair (T.option T.int, T.option T.string)) ("Fiber.setLocal/keys-of-two-types", (SOME 2, SOME "one"), fn () =>
        let val k = F.key () val l = F.key ()
        in F.setLocal (k, 1); F.setLocal (l, "one"); F.setLocal (k, 2); (F.getLocal k, F.getLocal l) end)

  (* ---- more than one ---- *)
  val () = eqI ("Fiber.spawn/another-runs", 42, fn () => apart (fn () => 6 * 7))
  val () = T.check ("Fiber.spawn/another-hundred", fn () =>
        let
          (* each fiber has a cell of its own, and the last to be done says so *)
          val cells = A.Array.array (100, 0)
          val left = A.new 100
          val w = F.wait ()
          fun work i () = (A.Array.set (cells, i, i * i); if A.fetchAdd (left, ~1) = 1 then ignore (F.unpark (w, ())) else ())
          val _ = List.tabulate (100, fn i => F.spawn (work i))
        in F.park w; List.all (fn i => A.Array.get (cells, i) = i * i) (List.tabulate (100, fn i => i)) end)
  val () = eqI ("Fiber.spawn/another-of-another", 3, fn () => apart (fn () => 1 + apart (fn () => 2)))
  val () = T.eq (T.pair (T.bool, T.bool)) ("Fiber.self/another-has-the-name-spawn-gave", (true, false), fn () =>
        let
          val w = F.wait ()
          val f = F.spawn (fn () => ignore (F.unpark (w, F.self ())))
          val g = F.park w
        in (f = g, g = F.self ()) end)
  val () = eqB ("Fiber.self/another-after-one-that-ended", false, fn () => apart F.self = apart F.self)
  val () = eqI ("Fiber.yield/another-comes-to-run", 1, fn () =>
        let
          val seen = A.new 0
          val _ = F.spawn (fn () => A.set (seen, 1))
          fun look 0 = 0
            | look n = if A.get seen = 1 then 1 else (F.yield (); look (n - 1))
        in look 1000000 end)

  (* of two that give, one's value is taken, and that one is told so *)
  val () = T.check ("Fiber.unpark/another-and-one-wins", fn () =>
        let
          val first = F.wait ()
          val told = A.new []
          val left = A.new 10
          fun tell x = let val k = A.ticket told in if A.compareAndSet (told, k, x :: A.value k) then () else tell x end
          fun giver i () = (if F.unpark (first, i) then tell i else (); ignore (A.fetchAdd (left, ~1)))
          val _ = List.tabulate (10, fn i => F.spawn (giver i))
          val got = F.park first
          fun rest () = if A.get left = 0 then () else (F.yield (); rest ())
        in rest (); A.get told = [got] end)
  val () = T.check ("Fiber.park/another-gives-each-time", fn () =>
        let
          (* a slot that holds nothing, a value, or who waits for one *)
          datatype 'a slot = Nothing | Value of 'a | Waits of 'a F.wait
          fun put (c, x) =
            let val k = A.ticket c
            in case A.value k of
                 Waits w => if A.compareAndSet (c, k, Nothing) then ignore (F.unpark (w, x)) else put (c, x)
               | Nothing => if A.compareAndSet (c, k, Value x) then () else put (c, x)
               | Value _ => (F.yield (); put (c, x))
            end
          fun take c =
            let val k = A.ticket c
            in case A.value k of
                 Value x => if A.compareAndSet (c, k, Nothing) then x else take c
               | _ => let val w = F.wait () in if A.compareAndSet (c, k, Waits w) then F.park w else take c end
            end
          val there = A.new Nothing and back = A.new Nothing
          fun echo 0 = ()
            | echo n = (put (back, take there + 1); echo (n - 1))
          val _ = F.spawn (fn () => echo 1000)
          fun ask i = i = 1000 orelse ((put (there, i); take back) = i + 1 andalso ask (i + 1))
        in ask 0 end)
  val () = eqO ("Fiber.parkUntil/another-gives-first", SOME 7, fn () =>
        let val w = F.wait () val _ = F.spawn (fn () => ignore (F.unpark (w, 7))) in F.parkUntil (w, after 60000) end)
  val () = T.eq (T.pair (T.option T.int, T.bool)) ("Fiber.parkUntil/another-gives-too-late", (NONE, false), fn () =>
        let
          val told = A.new NONE
          val w = F.wait ()
          val over = A.new false
          fun late () = if A.get over then A.set (told, SOME (F.unpark (w, 7))) else (F.yield (); late ())
          val _ = F.spawn late
          val got = F.parkUntil (w, after 1)
          val () = A.set (over, true)
          fun look () = case A.get told of SOME b => b | NONE => (F.yield (); look ())
        in (got, look ()) end)
  val () = eqL ("Fiber.parkUntil/another-each-at-its-time", [1, 2, 3], fn () =>
        let
          val seen = A.new []
          val done = F.wait ()
          val now = Runtime.clock ()
          fun wakes i () =
            (ignore (F.parkUntil (F.wait () : int F.wait, Time.+ (now, Time.fromMilliseconds (Int.toLarge (30 * i)))));
             A.set (seen, i :: A.get seen); if i = 3 then ignore (F.unpark (done, ())) else ())
          val _ = List.app (fn i => ignore (F.spawn (wakes i))) [3, 1, 2]
        in F.park done; List.rev (A.get seen) end)
  val () = eqB ("Fiber.park/another-fibers-wait", true, fn () =>
        let val mine : int F.wait = F.wait ()
            val answer = A.new NONE
            val _ = F.spawn (fn () => (A.set (answer, SOME ((ignore (F.park mine); false) handle Fail _ => true))))
            fun look () = case A.get answer of SOME b => b | NONE => (F.yield (); look ())
        in look () end)
  (* the wait that is cut is over; the fiber may wait again, which is then no
     other's; and one that has ended is let be *)
  val () = T.eq (T.triple (T.bool, T.bool, T.string)) ("Fiber.interrupt/another-that-waits", (false, true, "cut, then given"), fn () =>
        let
          val said = F.wait ()
          val first = A.new NONE and second = A.new NONE
          fun until cell = case A.get cell of SOME w => w | NONE => (F.yield (); until cell)
          val f = F.spawn (fn () =>
            let val w = F.wait () in
              A.set (first, SOME w);
              (F.park w handle SML90.Interrupt =>
                 let val w = F.wait () in A.set (second, SOME w); ignore (F.unpark (said, "cut, then " ^ F.park w)); "" end);
              ()
            end)
          val w = until first
          val () = F.interrupt f
          val a = (ignore (until second); F.unpark (w, "late"))
          val b = F.unpark (until second, "given")
          val s = F.park said
        in F.yield (); F.interrupt f; (a, b, s) end)
  (* each goes on where it was, whoever wakes it *)
  val () = eqL ("Fiber.bound/another-wakes-it", [1, 2, 3], fn () =>
        let
          fun asks (p, n) = apart (fn () => F.bound (p, fn () =>
            let val w = F.wait () in ignore (F.spawn (fn () => ignore (F.unpark (w, n)))); F.yield (); F.park w end))
        in [asks (F.Main, 1), asks (F.Own, 2), F.bound (F.Own, fn () => asks (F.Own, 3))] end)
  val () = eqO ("Fiber.getLocal/another-has-none", NONE, fn () =>
        let val k = F.key () in F.setLocal (k, 1); apart (fn () => F.getLocal k) end)
  val () = T.eq (T.pair (T.option T.int, T.option T.int)) ("Fiber.setLocal/another-sets-its-own", (SOME 2, SOME 1), fn () =>
        let
          val k = F.key ()
          val () = F.setLocal (k, 1)
          val its = apart (fn () => (F.setLocal (k, 2); F.getLocal k))
        in (its, F.getLocal k) end)
end
