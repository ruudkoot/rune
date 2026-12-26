(* requires: Atomic Array Int List Real String *)
(* The atomic cells, by the text of ATOMIC: what one fiber sees of them. The
   values are of each kind of representation a cell can hold: an immediate,
   a real that fits a word and ones that need a box, a tuple, a string, a
   function, a datatype's constructor. *)
structure TestAtomic =
struct
  structure A = Atomic
  structure R = Atomic.Array

  val eqI = T.eq T.int
  val eqL = T.eq (T.list T.int)
  val eqB = T.eq T.bool
  val eqS = T.eq T.string

  (* a cell and an array's cell hold what they were made with, what was set
     last, and give back what an exchange replaced, for three values x, y
     and z that `same` tells apart *)
  fun cells (name, same, x, y, z) =
    let
      fun check (what, f) = T.check (what ^ name, f)
    in
      check ("Atomic.new/", fn () => same (A.get (A.new x), x));
      check ("Atomic.get/", fn () => let val c = A.new x in same (A.get c, x) andalso same (A.get c, x) end);
      check ("Atomic.set/", fn () => let val c = A.new x in A.set (c, y); same (A.get c, y) andalso (A.set (c, z); same (A.get c, z)) end);
      check ("Atomic.exchange/", fn () =>
        let val c = A.new x val a = A.exchange (c, y) val b = A.exchange (c, z)
        in same (a, x) andalso same (b, y) andalso same (A.get c, z) end);
      check ("Atomic.ticket/", fn () => let val c = A.new x val k = A.ticket c in same (A.value k, x) andalso same (A.get c, x) end);
      check ("Atomic.value/", fn () => let val c = A.new x val k = A.ticket c in A.set (c, y); same (A.value k, x) end);
      check ("Atomic.compareAndSet/", fn () =>
        let
          val c = A.new x
          val k = A.ticket c
          val swapped = A.compareAndSet (c, k, y)
          val again = A.compareAndSet (c, k, z)
        in swapped andalso not again andalso same (A.get c, y) end);
      check ("Atomic.Array.array/", fn () => let val a = R.array (3, x) in List.all (fn i => same (R.get (a, i), x)) [0, 1, 2] end);
      check ("Atomic.Array.get/", fn () => let val a = R.array (2, x) in R.set (a, 1, y); same (R.get (a, 0), x) andalso same (R.get (a, 1), y) end);
      check ("Atomic.Array.set/", fn () =>
        let val a = R.array (3, x)
        in R.set (a, 0, y); R.set (a, 2, z); same (R.get (a, 0), y) andalso same (R.get (a, 1), x) andalso same (R.get (a, 2), z) end);
      check ("Atomic.Array.exchange/", fn () =>
        let val a = R.array (2, x) val p = R.exchange (a, 1, y) val q = R.exchange (a, 1, z)
        in same (p, x) andalso same (q, y) andalso same (R.get (a, 1), z) andalso same (R.get (a, 0), x) end);
      check ("Atomic.Array.ticket/", fn () => let val a = R.array (2, x) val k = R.ticket (a, 1) in R.set (a, 1, y); same (A.value k, x) end);
      check ("Atomic.Array.compareAndSet/", fn () =>
        let
          val a = R.array (2, x)
          val k = R.ticket (a, 1)
          val swapped = R.compareAndSet (a, 1, k, y)
          val again = R.compareAndSet (a, 1, k, z)
        in swapped andalso not again andalso same (R.get (a, 1), y) andalso same (R.get (a, 0), x) end)
    end

  datatype tree = Leaf | Node of tree * int * tree
  fun depth Leaf = 0 | depth (Node (l, _, r)) = 1 + Int.max (depth l, depth r)
  val () = cells ("int", op =, 1, ~2, valOf Int.maxInt)
  val () = cells ("real", fn (x, y) => Real.== (x, y), 0.5, 0.1, 1.0E300)
  val () = cells ("real-of-the-ends", fn (x, y) => Real.== (x, y), 5.0E~324, 1.7E308, ~3.0E~310)
  val () = cells ("tuple", op =, (1, "a"), (2, "b"), (3, ""))
  val () = cells ("string", op =, "", "one", "two")
  val () = cells ("function", fn (f : int -> int, g) => f 7 = g 7, fn x => x, fn x => x + 1, fn x => x * 2)
  val () = cells ("datatype", fn (s, t) => depth s = depth t, Leaf, Node (Leaf, 1, Leaf), Node (Node (Leaf, 1, Leaf), 2, Leaf))

  (* the loop of an update succeeds at once while nothing else stores, also
     where the value is a real that needs a box or a tuple, of which a
     ticket keeps the very one the cell holds *)
  fun updates (c, f, n) =
    let
      fun go (0, failed) = failed
        | go (n, failed) =
            let val k = A.ticket c
            in if A.compareAndSet (c, k, f (A.value k)) then go (n - 1, failed) else if failed > 99 then failed else go (n, failed + 1) end
    in go (n, 0) end
  val () = eqI ("Atomic.compareAndSet/the-first-time-int", 0, fn () => updates (A.new 0, fn x => x + 1, 1000))
  val () = eqI ("Atomic.compareAndSet/the-first-time-real", 0, fn () => updates (A.new 1.0E300, fn x => x * 1.0001, 1000))
  val () = eqI ("Atomic.compareAndSet/the-first-time-tuple", 0, fn () => updates (A.new (0, 1), fn (x, y) => (y, x + 1), 1000))
  val () = eqI ("Atomic.compareAndSet/the-value-of-the-updates", 1000,
                fn () => let val c = A.new 0 in updates (c, fn x => x + 1, 1000) + A.get c end)
  (* a store of the same value between: the cell holds what the ticket is
     for where the value is an immediate *)
  val () = eqB ("Atomic.compareAndSet/changed-and-changed-back", true, fn () =>
    let val c = A.new 1 val k = A.ticket c in A.set (c, 2); A.set (c, 1); A.compareAndSet (c, k, 3) end)
  (* a ticket used after what it is for has been moved by collections *)
  val () = eqI ("Atomic.compareAndSet/after-much-allocation", 100000, fn () =>
    let
      val c = A.new (0, "x")
      val k = A.ticket c
      val l = List.tabulate (100000, fn i => (i, Int.toString i))
      val swapped = A.compareAndSet (c, k, (List.length l, "y"))
    in if swapped then #1 (A.get c) else ~1 end)
  (* a cell of cells: what is young stored in what is old *)
  val () = eqI ("Atomic.exchange/young-in-old", 4950, fn () =>
    let
      val c = A.new []
      fun go i = if i = 100 then () else (ignore (A.exchange (c, i :: A.get c)); ignore (List.tabulate (2000, fn j => (i, j))); go (i + 1))
    in go 0; List.foldl op + 0 (A.get c) end)

  val () = eqL ("Atomic.fetchAdd/the-old-and-the-new", [5, 8, 6], fn () =>
    let val c = A.new 5 val a = A.fetchAdd (c, 3) val b = A.fetchAdd (c, ~2) in [a, b, A.get c] end)
  val () = eqL ("Atomic.fetchAdd/nothing", [7, 7], fn () => let val c = A.new 7 val a = A.fetchAdd (c, 0) in [a, A.get c] end)
  val () = eqB ("Atomic.fetchAdd/to-the-largest", true, fn () =>
    let val c = A.new (valOf Int.maxInt - 1) val _ = A.fetchAdd (c, 1) in A.get c = valOf Int.maxInt end)
  fun overflows (label, start, n) =
    (T.raises ("Atomic.fetchAdd/Overflow-" ^ label, T.isOverflow, fn () => A.fetchAdd (A.new start, n));
     eqB ("Atomic.fetchAdd/unchanged-by-Overflow-" ^ label, true, fn () =>
       let val c = A.new start in (ignore (A.fetchAdd (c, n)); false) handle Overflow => A.get c = start end))
  val () = overflows ("above", valOf Int.maxInt, 1)
  val () = overflows ("below", valOf Int.minInt, ~1)
  val () = overflows ("far-above", valOf Int.maxInt, valOf Int.maxInt)

  val () = eqL ("Atomic.Array.length/of-some", [0, 1, 7], fn () => List.map (fn n => R.length (R.array (n, "x"))) [0, 1, 7])
  val () = T.raises ("Atomic.Array.array/Size-negative", T.isSize, fn () => R.array (~1, ()))
  val () = T.raises ("Atomic.Array.array/Size-above-maxLen", T.isSize, fn () => R.array (Array.maxLen + 1, ()))
  val a = R.array (3, 1.5)
  val k = R.ticket (a, 0)
  fun outside (name, i) =
    (T.raises ("Atomic.Array.get/Subscript-" ^ name, T.isSubscript, fn () => R.get (a, i));
     T.raises ("Atomic.Array.set/Subscript-" ^ name, T.isSubscript, fn () => R.set (a, i, 2.5));
     T.raises ("Atomic.Array.exchange/Subscript-" ^ name, T.isSubscript, fn () => R.exchange (a, i, 2.5));
     T.raises ("Atomic.Array.ticket/Subscript-" ^ name, T.isSubscript, fn () => R.ticket (a, i));
     T.raises ("Atomic.Array.compareAndSet/Subscript-" ^ name, T.isSubscript, fn () => R.compareAndSet (a, i, k, 2.5)))
  val () = outside ("below", ~1)
  val () = outside ("the-length", 3)
  val () = outside ("far-above", valOf Int.maxInt)
  val () = outside ("far-below", valOf Int.minInt)
  val () = T.check ("Atomic.Array.get/unchanged-by-Subscript", fn () => List.all (fn i => Real.== (R.get (a, i), 1.5)) [0, 1, 2])
end
