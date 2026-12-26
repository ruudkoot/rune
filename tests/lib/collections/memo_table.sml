(* libraries: test/unit test/property collections *)
(* MemoTable: a bound of one, a full table, keys that share a place, emptying
   by the bound and by hand, and a group held to a model of it, step by step. *)
structure MemoTableTest =
struct
  structure M = MemoTable

  val eqInt = Expect.eq Int.toString
  val eqInts = Expect.eq (fn xs => String.concatWith " " (map Int.toString xs))

  fun domain f = Expect.raises ("Domain", fn Domain => true | _ => false, fn () => ignore (f ()))

  val single =
    Test.it "a bound of one" (fn () =>
      let
        val g = M.group 1
        val a = M.table (g, ~1)
        val b = M.table (g, "none")
        fun state () = [M.size a, M.size b, M.held g, M.emptied g]
      in
        eqInts ("new", [0, 0, 0, 0], state);
        eqInt ("a table never added to", ~1, fn () => M.find (a, 0));
        M.add (a, 7, 70);
        eqInts ("one", [1, 0, 1, 0], state);
        eqInt ("it is there", 70, fn () => M.find (a, 7));
        M.add (a, 8, 80);
        eqInts ("the second empties", [1, 0, 1, 1], state);
        eqInts ("the first is gone", [~1, 80], fn () => [M.find (a, 7), M.find (a, 8)]);
        M.add (b, 8, "eight");
        eqInts ("another table's too", [0, 1, 1, 2], state);
        eqInt ("the other's entry is gone", ~1, fn () => M.find (a, 8));
        Expect.that ("a value of the other type", M.find (b, 8) = "eight" andalso M.find (b, 7) = "none")
      end)

  val full =
    Test.it "a full group" (fn () =>
      let
        val n = 1000
        val g = M.group n
        val a = M.table (g, ~1)
        val b = M.table (g, ~1)
        fun fill k = if k = n then () else (M.add (if k mod 3 = 0 then a else b, k, 2 * k); fill (k + 1))
        fun missing () =
          List.filter (fn k => M.find (if k mod 3 = 0 then a else b, k) <> 2 * k) (List.tabulate (n, fn k => k))
        fun misplaced () =
          List.filter (fn k => M.find (if k mod 3 = 0 then b else a, k) <> ~1) (List.tabulate (n, fn k => k))
      in
        fill 0;
        eqInts ("full to the last entry", [334, 666, n, 0], fn () => [M.size a, M.size b, M.held g, M.emptied g]);
        eqInts ("nothing is missing", [], missing);
        eqInts ("nothing is in the other table", [], misplaced);
        M.add (a, n, 1);
        eqInts ("one more", [1, 0, 1, 1], fn () => [M.size a, M.size b, M.held g, M.emptied g]);
        eqInt ("the one more", 1, fn () => M.find (a, n));
        eqInt ("of the others none", n, fn () => List.length (missing ()))
      end)

  (* The room that one table asked for and did not use is another's. *)
  val shared =
    Test.it "room that is not used" (fn () =>
      let
        val g = M.group 100
        val ts = List.tabulate (20, fn _ => M.table (g, ~1))
        val last = List.last ts
        fun fill k = if k = 100 then () else (M.add (last, k, k); fill (k + 1))
      in
        app (fn t => M.add (t, 0, 5)) (List.take (ts, 19));
        app (fn k => M.add (last, k, k)) (List.tabulate (81, fn k => k));
        eqInts ("all of it", [81, 100, 0], fn () => [M.size last, M.held g, M.emptied g]);
        M.add (last, 81, 0);
        eqInts ("and one", [1, 1, 1], fn () => [M.size last, M.held g, M.emptied g])
      end)

  (* A key asked for after another at the same place, across the end of the
     arrays, and after what stands between them: with ten entries in sixteen
     places every set of keys does all of it. *)
  val collisions =
    Test.it "keys that share a place" (fn () =>
      let
        fun wrong seed =
          let
            val g = M.group 10
            val t = M.table (g, ~1)
            val keys = List.tabulate (10, fn i => (seed * 7919 + i * i * 104729) mod 1000003)
            val others = List.tabulate (30, fn i => 1000003 + seed + i)
          in
            app (fn k => M.add (t, k, k + 1)) keys;
            List.exists (fn k => M.find (t, k) <> k + 1) keys orelse List.exists (fn k => M.find (t, k) <> ~1) others
          end
      in
        eqInts ("of 2000 sets of keys", [], fn () => List.filter wrong (List.tabulate (2000, fn i => i)))
      end)

  val keys =
    Test.it "keys" (fn () =>
      let
        val g = M.group 8
        val t = M.table (g, ~1)
        val most = valOf Int.maxInt
      in
        M.add (t, 0, 1); M.add (t, most, 2); M.add (t, most - 1, 3);
        eqInts ("the least and the greatest", [1, 2, 3, ~1, ~1],
                fn () => [M.find (t, 0), M.find (t, most), M.find (t, most - 1), M.find (t, ~1), M.find (t, ~2)]);
        M.add (t, most, 5);
        eqInts ("a key again", [5, 3], fn () => [M.find (t, most), M.size t]);
        app (fn k => domain (fn () => M.add (t, k, 0))) [~1, ~2, valOf Int.minInt];
        domain (fn () => M.add (M.table (g, ~1), ~1, 0));
        eqInts ("nothing came of them", [3, 0], fn () => [M.held g, M.emptied g])
      end)

  val groups =
    Test.it "bounds and emptying" (fn () =>
      let
        val g = M.group 5
        val t = M.table (g, ~1)
        val log = ref []
        fun fill n = app (fn k => M.add (t, k, k)) (List.tabulate (n, fn k => k))
      in
        domain (fn () => M.group 0);
        domain (fn () => M.setBound (g, 0));
        M.onEmpty (g, fn () => log := (1, M.held g) :: !log);
        M.onEmpty (g, fn () => log := (2, M.held g) :: !log);
        fill 5;
        Expect.that ("nothing is told before", null (!log));
        fill 1;
        Expect.that ("told in order, of an empty group", rev (!log) = [(1, 0), (2, 0)]);
        M.empty g;
        Expect.that ("and by hand", List.length (!log) = 4);
        eqInts ("by hand is not counted", [0, 1], fn () => [M.held g, M.emptied g]);
        M.setBound (g, 9);
        fill 9;
        eqInts ("a larger bound", [9, 9, 1], fn () => [M.bound g, M.held g, M.emptied g]);
        M.setBound (g, 9);
        eqInt ("a bound that holds what is there", 9, fn () => M.held g);
        M.setBound (g, 8);
        eqInts ("a smaller one empties", [8, 0, 1], fn () => [M.bound g, M.held g, M.emptied g]);
        fill 8;
        eqInts ("and holds", [8, 1], fn () => [M.held g, M.emptied g]);
        M.add (t, 100, 1);
        eqInts ("to the entry", [1, 2], fn () => [M.held g, M.emptied g])
      end)

  (* ---- A model ----

     The entries as a list, over three tables. After every step the tables
     must say what the model says, about the keys that occur at all. *)

  datatype step = Add of int * int * int | Empty | Bound of int

  val stepGen =
    Gen.frequency
      [(40, Gen.map (fn (t, k, v) => Add (t, k, v)) (Gen.triple (Gen.intRange (0, 2), Gen.intRange (0, 40), Gen.intRange (0, 99)))),
       (1, Gen.return Empty),
       (1, Gen.map Bound (Gen.intRange (1, 40)))]

  fun showStep (Add (t, k, v)) = String.concatWith " " ["add", Int.toString t, Int.toString k, Int.toString v]
    | showStep Empty = "empty"
    | showStep (Bound n) = "bound " ^ Int.toString n

  (* Keys far apart too: 40 of them in both halves of a pair. *)
  fun spread k = if k mod 2 = 0 then k else k * (valOf Int.maxInt div 41)

  fun agrees (bound, steps) =
    let
      val g = M.group bound
      val ts = Vector.tabulate (3, fn _ => M.table (g, ~1))
      val told = ref 0
      val () = M.onEmpty (g, fn () => told := !told + 1)
      fun table t = Vector.sub (ts, t)
      (* entries, bound, how often the bound emptied, how often anything did *)
      fun step (Add (t, k, v), (es, b, n, m)) =
            let val (es, n, m) = if List.length es = b then ([], n + 1, m + 1) else (es, n, m)
            in ((t, k, v) :: List.filter (fn (t', k', _) => (t', k') <> (t, k)) es, b, n, m)
            end
        | step (Empty, (_, b, n, m)) = ([], b, n, m + 1)
        | step (Bound b, (es, _, n, m)) = if List.length es > b then ([], b, n, m + 1) else (es, b, n, m)
      fun doIt (Add (t, k, v)) = M.add (table t, spread k, v)
        | doIt Empty = M.empty g
        | doIt (Bound b) = M.setBound (g, b)
      fun same (es, b, n, m) =
        M.held g = List.length es andalso M.bound g = b andalso M.emptied g = n andalso !told = m
        andalso List.all (fn t =>
          M.size (table t) = List.length (List.filter (fn (t', _, _) => t' = t) es)
          andalso List.all (fn k =>
            M.find (table t, spread k)
            = (case List.find (fn (t', k', _) => t' = t andalso k' = k) es of SOME (_, _, v) => v | NONE => ~1))
            (List.tabulate (41, fn k => k))) [0, 1, 2]
      fun go (_, []) = true
        | go (model, s :: ss) = let val model = step (s, model) in doIt s; same model andalso go (model, ss) end
    in
      go (([], bound, 0, 0), steps)
    end

  val model =
    Test.property "a group against a model of it" (fn () =>
      Prop.forAllGen (Gen.pair (Gen.intRange (1, 40), Gen.list stepGen),
                      fn (b, ss) => Int.toString b ^ ": " ^ String.concatWith ", " (map showStep ss))
                     (Prop.holds o agrees))

  val tests = Test.describe "collections/memo_table" [single, full, shared, collisions, keys, groups, model]
end

structure MemoTableMain =
  Main (struct val name = "collections/memo_table" val tests = MemoTableTest.tests end)
val () = MemoTableMain.main ()
