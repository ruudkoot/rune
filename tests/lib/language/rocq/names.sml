(* libraries: test/unit language/cic language/rocq *)
(* The tables of Rocq's names, universes and annotations (lib/language/rocq,
   ROCQ_NAMES). *)
structure RocqNamesTest =
struct
  structure N = RocqNames

  val int = Expect.eq Int.toString
  val string = Expect.eq (fn s => "\"" ^ String.toString s ^ "\"")
  fun word (what, a, f) = Expect.equal (op =, Word64.toString) (what, a, f)

  (* A name of so many parts, the outermost first. *)
  fun library t parts = foldl (fn (s, n) => Names.str (N.paths t, n, s)) Names.anonymous parts

  fun identifier t s = N.Identifier.item (t, s)
  fun file t parts = N.ModulePath.item (t, N.Library (library t parts))
  fun within t (p, s) = N.ModulePath.item (t, N.Within (p, identifier t s))
  fun name t (p, s) = N.KernelName.item (t, {path = p, label = identifier t s})

  (* What is written the same has one number, and what is not has another. *)
  fun once () =
    let
      val t = N.new ()
      val a = identifier t "a" and b = identifier t "b"
      val nat = file t ["Small", "Kernel"]
      val k = name t (nat, "nat")
      fun block (u, c) = N.Block.item (t, {user = u, canonical = c})
      fun inductive i = N.Inductive.item (t, {block = block (k, k), index = i})
      fun level n = N.Level.item (t, N.GlobalLevel {library = library t ["Small"], process = "", number = n})
      val set = N.Level.item (t, N.SetLevel)
      fun universe l = N.Universe.item (t, vector l)
    in
      Expect.that ("identifiers", a = identifier t "a" andalso a <> b);
      Expect.that ("a name in a module", name t (within t (nat, "M"), "nat") <> k);
      Expect.that ("the same name again", name t (file t ["Small", "Kernel"], "nat") = k);
      Expect.that ("a block by both its names",
                   block (k, k) <> block (name t (within t (nat, "M"), "nat"), k)
                   andalso block (k, k) = block (k, k));
      Expect.that ("a type by its place", inductive 0 <> inductive 1);
      Expect.that ("a constructor by its type",
                   N.Constructor.item (t, {inductive = inductive 0, index = 1})
                   <> N.Constructor.item (t, {inductive = inductive 1, index = 1}));
      Expect.that ("levels", level 1 = level 1 andalso level 1 <> level 2 andalso level 0 <> set);
      Expect.that ("a universe in its order",
                   universe [(level 1, 0), (set, 1)] <> universe [(set, 1), (level 1, 0)]
                   andalso universe [(level 1, 0)] <> universe [(level 1, 1)]);
      Expect.that ("the variables of a declaration and of a section",
                   N.Quality.item (t, N.QVariable 0) <> N.Quality.item (t, N.QSection 0));
      Expect.that ("Set is not Type at Set",
                   N.Sort.item (t, N.SSet) <> N.Sort.item (t, N.SType (universe [(set, 0)])))
    end

  (* An item's view is what it was made of, and its number finds it. *)
  fun views () =
    let
      val t = N.new ()
      val p = within t (file t ["Small", "Kernel"], "Nat")
      val k = name t (p, "plus")
      val i = N.Inductive.item (t, {block = N.Block.item (t, {user = k, canonical = k}), index = 2})
      val r = N.Projection.item (t, {inductive = i, parameters = 3, argument = 1})
      val f = N.Family.item (t,
                             {inductive = i, parameters = 1, arguments = vector [0, 2], declarations = vector [0, 3]})
      val m = N.ModulePath.item (t, N.Bound {number = 7, name = identifier t "M", library = library t ["Small"]})
    in
      Expect.that ("a kernel name", N.KernelName.view (t, k) = {path = p, label = identifier t "plus"});
      Expect.that ("a path", N.ModulePath.view (t, p) = N.Within (file t ["Small", "Kernel"], identifier t "Nat"));
      Expect.that ("a projection", N.Projection.view (t, r) = {inductive = i, parameters = 3, argument = 1});
      Expect.that ("a family",
                   N.Family.view (t, f)
                   = {inductive = i, parameters = 1, arguments = vector [0, 2], declarations = vector [0, 3]});
      Expect.that ("by its number", N.KernelName.nth (t, N.KernelName.number k) = k);
      Expect.raises ("a number that none has", fn Subscript => true | _ => false,
                     fn () => N.KernelName.nth (t, N.KernelName.size t));
      string ("a path in words", "Small.Kernel.Nat", fn () => N.pathToString (t, p));
      string ("a parameter in words", "M", fn () => N.pathToString (t, m));
      string ("a name in words", "Small.Kernel.Nat.plus", fn () => N.nameToString (t, k))
    end

  fun fixed () =
    let val t = N.new ()
    in
      int ("no instance", 0, fn () => N.Instance.number N.noInstance);
      Expect.that ("it is empty",
                   N.Instance.view (t, N.noInstance) = {qualities = vector [], levels = vector []});
      int ("the plain binder", 0, fn () => N.Binder.number N.plainBinder);
      Expect.that ("it has no name",
                   N.Binder.view (t, N.plainBinder) = {name = NONE, relevance = N.relevant});
      int ("relevant", 0, fn () => N.Relevance.number N.relevant);
      int ("irrelevant", 1, fn () => N.Relevance.number N.irrelevant);
      Expect.that ("they are what they are called",
                   N.Relevance.view (t, N.relevant) = N.Relevant
                   andalso N.Relevance.view (t, N.irrelevant) = N.Irrelevant);
      Expect.that ("casts", map N.castNumber [N.DefaultCast, N.MachineCast, N.NativeCast] = [0, 1, 2]
                            andalso List.tabulate (3, N.cast) = [N.DefaultCast, N.MachineCast, N.NativeCast]);
      Expect.raises ("no fourth cast", fn Subscript => true | _ => false, fn () => N.cast 3)
    end

  (* A NaN has all eleven bits of its exponent, 7FF, and a fraction that is not 0. *)
  fun floats () =
    app (fn (what, a, w) => word (what, a, fn () => N.floatBits w))
      [("one", 0wx3FF0000000000000, 0wx3FF0000000000000),
       ("minus zero", 0wx8000000000000000, 0wx8000000000000000),
       ("infinity", 0wx7FF0000000000000, 0wx7FF0000000000000),
       ("minus infinity", 0wxFFF0000000000000, 0wxFFF0000000000000),
       ("the NaN that there is", 0wx7FF8000000000000, 0wx7FF8000000000000),
       ("one with a sign", 0wx7FF8000000000000, 0wxFFF8000000000000),
       ("the smallest fraction", 0wx7FF8000000000000, 0wx7FF0000000000001),
       ("the largest", 0wx7FF8000000000000, 0wxFFFFFFFFFFFFFFFF)]

  fun levels () =
    let
      val t = N.new ()
      fun shown v = N.levelToString (t, N.Level.item (t, v))
    in
      string ("Set", "Set", fn () => shown N.SetLevel);
      string ("a variable", "Var 3", fn () => shown (N.LevelVariable 3));
      Expect.that ("two libraries' levels of one number",
                   shown (N.GlobalLevel {library = library t ["A"], process = "", number = 1})
                   <> shown (N.GlobalLevel {library = library t ["B"], process = "", number = 1}))
    end

  val suite =
    Test.describe "language/rocq/names"
      [Test.it "each once" once, Test.it "views" views, Test.it "fixed numbers" fixed,
       Test.it "the bits of floats" floats, Test.it "levels in words" levels]
end

structure RocqNamesMain = Main (struct val name = "language/rocq/names" val tests = RocqNamesTest.suite end)
val () = RocqNamesMain.main ()
