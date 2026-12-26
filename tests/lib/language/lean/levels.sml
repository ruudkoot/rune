(* libraries: test/unit language/cic language/lean *)
(* The table of levels and of lists of them (lib/language/lean, LEAN_LEVEL). *)
structure LeanLevelTest =
struct
  structure L = LeanLevel

  val that = Expect.that

  fun levels () =
    let
      val names = Names.new ()
      val u = Names.str (names, Names.anonymous, "u")
      val v = Names.str (names, Names.anonymous, "v")
      val t = L.new ()
      val () = that ("a new table has zero alone", L.size t = 1 andalso L.number L.zero = 0
                                                    andalso L.view (t, L.zero) = L.Zero)
      val one = L.succ (t, L.zero)
      val pu = L.param (t, u)
      val pv = L.param (t, v)
      val m = L.max (t, pu, pv)
      val i = L.imax (t, pu, pv)
      val views =
        [(one, L.Succ L.zero), (pu, L.Param u), (pv, L.Param v), (m, L.Max (pu, pv)), (i, L.IMax (pu, pv))]
    in
      app (fn (l, v) => that ("view of " ^ Int.toString (L.number l), L.view (t, l) = v)) views;
      that ("numbers in the order they were made", map (L.number o #1) views = [1, 2, 3, 4, 5]);
      that ("size", L.size t = 6);
      (* the same again is the same level, and what is written otherwise is not *)
      that ("made again", [L.succ (t, L.zero), L.param (t, u), L.max (t, pu, pv), L.imax (t, pu, pv)]
                          = [one, pu, m, i]);
      that ("the other way round", L.max (t, pv, pu) <> m);
      that ("size after", L.size t = 7);
      that ("nth", L.nth (t, 4) = m andalso L.nth (t, 0) = L.zero);
      Expect.raises ("nth past the end", fn Subscript => true | _ => false, fn () => L.nth (t, 7));
      Expect.raises ("nth before the start", fn Subscript => true | _ => false, fn () => L.nth (t, ~1))
    end

  fun instances () =
    let
      val t = L.new ()
      val one = L.succ (t, L.zero)
      fun list ls = L.instance (t, Vector.fromList ls)
      val a = list [L.zero, one]
      val b = list [one, L.zero]
    in
      that ("the empty list", list [] = L.none andalso L.instanceNumber L.none = 0
                              andalso Vector.length (L.levelsOf (t, L.none)) = 0);
      that ("what is in one", L.levelsOf (t, a) = Vector.fromList [L.zero, one]);
      that ("the order counts", a <> b);
      that ("made again", list [L.zero, one] = a);
      that ("numbers", map L.instanceNumber [a, b] = [1, 2]);
      that ("nth", L.nthInstance (t, 2) = b);
      Expect.raises ("nth past the end", fn Subscript => true | _ => false, fn () => L.nthInstance (t, 3))
    end

  val suite =
    Test.describe "language/lean/levels" [Test.it "levels" levels, Test.it "instances" instances]
end

structure LeanLevelMain = Main (struct val name = "language/lean/levels" val tests = LeanLevelTest.suite end)
val () = LeanLevelMain.main ()
