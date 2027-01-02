(* The rules of the checks that no program the compiler makes breaks, each
   refused where it is broken by hand (tests/runner/tools.sml,
   compiler/lint-rules) -- those no fault made after a stage reaches
   (RUNE_FAULT; the jobs faults/STAGE:KIND), which are the rest's negative tests:
   * LambdaLint's, MidLint's, LowLint's and the renaming's (M4), with
     what is near each taken: constants at each end of their range, the
     casts by origin, an exception's payload and a copy's, a Do's globals;
   * a loop of Mid (JoinRec; mid-proposals M4): its label in scope in its
     body and its scope only, every jump to it a tail jump with an argument
     of each parameter's type, through Mid's text and its codec;
   * a check moves none of the compiler's counters of names (Pass.checkAt),
     and runs from its level up (M3);
   * a part of a program checked in its context (MidLint.checkIn, inside
     simplify) and a unit's code read back (Pipeline.codeRoundTrip; M3);
   * RegVerify's rule of two tags compared equal, on code in the form it is
     made in and in the one a unit is read back in (ir-and-optimization M4);
   * LowLint's rule of what is defined on every way to a use, by dominance,
     its rule of how long what was made before a loop lives, which Regs and
     Stack go by (ir-and-optimization M5), and midcanon's renaming
     (MidCanon.checkRenaming; linting roadmap, M2);
   * every rule of LowShapes (M6), the review's second finding among them;
   * a unit basis's sharing of a constructor's list of siblings by its
     datatype's stamp (UnitBasis.onceBy; big-adts D6 C): one list under one
     stamp written once, and at --lint=2 a second list under it refused;
   * the invariant of results in globals (LowLint.results; docs/ir.md, What
     a Low keeps), on Low made by hand: what Lower makes of results is
     taken, and every breach of each of its rules is refused. The facts: f1
     and f2 (globals 101 and 102) return 3 fields, fields 1 and 2 in
     globals 501 and 502, which some call reads; f3 (global 103) returns
     its datatype in globals 601 and 602; f4 (global 104) returns as any
     function does. And the same where the values go through the return
     area (mid-proposals M6): f1 and f2 fill 2 places of it, and f3 2;
     with LowLint's own rules of Extra and ReturnN. *)
structure LintRulesTest =
struct
  open Low

  val facts : LowLint.results =
    {global = fn f => if f >= 1 andalso f <= 4 then SOME (100 + f) else NONE,
     fields = fn g => if g = 101 orelse g = 102 then SOME 3 else NONE,
     slots = fn n => if n = 3 then [501, 502] else [],
     needed = fn (n, i) => n = 3 andalso (i = 1 orelse i = 2),
     sum = fn g => if g = 103 then SOME [601, 602] else NONE,
     area = false, places = fn _ => 0}
  val areaFacts : LowLint.results =
    {global = #global facts, fields = #fields facts, slots = #slots facts, needed = #needed facts, sum = #sum facts,
     area = true, places = fn g => if g >= 101 andalso g <= 103 then 2 else 0}

  fun func (id, blocks) : func =
    {id = id, name = "f" ^ Int.toString id, params = [0], ncaptured = 0, nvars = 10, blocks = blocks, pos = NONE,
     reps = Vector.tabulate (10, fn _ => RAny), result = RAny, captures = []}
  fun block (label, instrs, transfer) : block = {label = label, params = [], instrs = instrs, transfer = transfer}
  val here : pos = (Source.noSpan, [])

  (* f1 returns its first field, the others set; the top level calls f1,
     and f3, and reads what each left *)
  val f1 = func (1, [block (0, [Def (1, Unit), Def (2, SetGlobal (501, 1)), Def (3, SetGlobal (502, 1))], Return 1)])
  val top = func (0, [block (0, [Def (1, Unit), Def (2, CallK (1, [1])), At here, Def (3, Slot 501), Def (4, Slot 502),
                                 Def (5, CallK (3, [1])), Def (6, Slot 601)], Return 1)])
  fun f2 (instrs, transfer) = func (2, [block (0, Def (1, Unit) :: instrs, transfer)])

  val failed = ref 0
  fun report (what, ok, detail) =
    if ok then print ("PASS lint-rules: " ^ what ^ "\n")
    else (failed := !failed + 1; print ("FAIL lint-rules: " ^ what ^ ": " ^ detail ^ "\n"))
  fun accepted (what, p) =
    (LowLint.results facts p; report (what, true, ""))
    handle Error.Bug m => report (what, false, "refused: " ^ m)
  fun refused (what, p, wanted) =
    (LowLint.results facts p; report (what, false, "accepted"))
    handle Error.Bug m => report (what, String.isSubstring wanted m, "refused otherwise: " ^ m)

  fun checked (what, check, wanted) =
    (Pass.checkAt ("test", 0) check (); report (what, wanted = "", "accepted"))
    handle Error.Bug m => report (what, wanted <> "" andalso String.isSubstring wanted m, "refused: " ^ m)

  (* ---- LowLint's ways: what is defined on every way to a use, by
     dominance (M2); one function, its blocks as given *)
  fun low (what, blocks, wanted) = checked ("low: " ^ what, fn () => LowLint.checkWith true [func (0, blocks)], wanted)
  fun blockP (label, params, instrs, transfer) : block = {label = label, params = params, instrs = instrs, transfer = transfer}
  val notOnEvery = "is used where it is not defined on every way"
  val noParameter = "is no parameter of its head"
  fun lowWays () =
    (low ("a diamond, what its head defines used after it",
          [block (0, [Def (1, Unit)], If (1, 1, 2)), block (1, [Def (2, Unit)], Goto (3, [])), block (2, [], Goto (3, [])),
           block (3, [], Return 1)], "");
     low ("a diamond, what one side defines used after it",
          [block (0, [Def (1, Unit)], If (1, 1, 2)), block (1, [Def (2, Unit)], Goto (3, [])), block (2, [], Goto (3, [])),
           block (3, [], Return 2)], notOnEvery);
     low ("a use before its definition", [block (0, [Def (1, Select (0, 2)), Def (2, Unit)], Return 1)], notOnEvery);
     low ("a block's parameter, given by every jump",
          [block (0, [Def (1, Unit)], If (1, 1, 2)), block (1, [], Goto (3, [1])), block (2, [], Goto (3, [1])),
           blockP (3, [4], [], Return 4)], "");
     low ("a handler, what was defined before its push",
          [block (0, [Def (1, Unit), Push 2, Def (3, Unit), Pop], Goto (1, [])), block (1, [], Return 3),
           blockP (2, [4], [], Return 1)], "");
     low ("a handler, what was defined after its push",
          [block (0, [Def (1, Unit), Push 2, Def (3, Unit), Pop], Goto (1, [])), block (1, [], Return 3),
           blockP (2, [4], [], Return 3)], notOnEvery);
     low ("a block reached with handlers and without",
          [block (0, [Def (1, Unit)], If (1, 1, 2)), block (1, [Push 4], Goto (3, [])), block (2, [], Goto (3, [])),
           block (3, [], Return 1), blockP (4, [5], [], Return 5)], "is reached with");
     low ("a jump back to a loop's head, what reaches it defined",
          [block (0, [Def (1, Unit)], Goto (1, [])), block (1, [Def (2, Unit)], If (1, 1, 2)), block (2, [], Return 2)], "");
     low ("a jump back to a head from where what reaches it is not defined",
          [block (0, [Def (1, Unit)], If (1, 1, 3)), block (1, [Def (2, Unit)], Goto (2, [])), block (2, [], Return 1),
           block (3, [], Goto (2, []))], "which the jump has not");
     low ("a jump back to a block nothing reached",
          [block (0, [], Goto (2, [])), block (1, [], Return 0), block (2, [], Goto (1, []))], "which nothing reached before");
     low ("a loop, what was made before it carried round",
          [block (0, [Def (1, Unit)], Goto (1, [1])), blockP (1, [2], [Def (3, Select (0, 2))], If (3, 2, 3)), block (2, [], Goto (1, [2])),
           block (3, [], Return 3)], "");
     low ("a loop, what was made before it read in it and after it",
          [block (0, [Def (1, Unit)], Goto (1, [])), block (1, [Def (3, Select (0, 1))], If (3, 2, 3)), block (2, [], Goto (1, [])),
           block (3, [], Return 1)], "");
     low ("a loop, what was made before it read last before the jump back",
          [block (0, [Def (1, Unit)], Goto (1, [])), block (1, [Def (3, Select (0, 1))], If (3, 2, 3)), block (2, [], Goto (1, [])),
           block (3, [], Return 3)], noParameter);
     low ("a loop in a loop, a parameter of the outer read where the inner is left, before the inner's jump back",
          [block (0, [Def (1, Unit)], Goto (1, [1])), blockP (1, [2], [Def (3, Unit)], Goto (2, [3])), blockP (2, [4], [], If (4, 3, 4)),
           block (3, [], Goto (1, [2])), block (4, [], Goto (2, [4]))], noParameter);
     low ("dead code, unchecked", [block (0, [], Return 0), block (1, [], Return 9)], ""))

  (* ---- LowShapes (M6): each rule taken where it holds and refused where
     it is broken, on Low made by hand with the types of its variables.
     Datatype st has two constructors, A of int * int, laid out flat in two
     fields, and B of int, boxed; datatype one has one, C of int * int. *)
  val st = 900011
  val () = Ty.bindDatatypeDirect (st, {params = [], cons = [(0, "A", SOME (Ty.tuple [Ty.int, Ty.int])), (1, "B", SOME Ty.int)]})
  val sty = Ty.con (st, "t", [])
  val oneDt = 900012
  val () = Ty.bindDatatypeDirect (oneDt, {params = [], cons = [(0, "C", SOME (Ty.tuple [Ty.int, Ty.int]))]})
  val oty = Ty.con (oneDt, "u", [])
  val mixedDt = 900014
  val () = Ty.bindDatatypeDirect (mixedDt, {params = [], cons = [(0, "N", NONE), (1, "P", SOME Ty.int), (2, "Z", NONE)]})
  val mty = Ty.con (mixedDt, "m", [])
  val pair = Ty.tuple [Ty.int, Ty.int]
  val bigDt = 900013
  val () = Ty.bindDatatypeDirect (bigDt, {params = [], cons = List.tabulate (40, fn t => (t, "C" ^ Int.toString t, SOME Ty.int))})
  val bigTy = Ty.con (bigDt, "big", [])
  fun funcP (id, params, ncaptured, blocks) : func =
    {id = id, name = "f" ^ Int.toString id, params = params, ncaptured = ncaptured, nvars = 20, blocks = blocks, pos = NONE,
     reps = Vector.tabulate (20, fn _ => RAny), result = RAny, captures = []}
  (* the program's functions, each with its variables' types *)
  fun shapes (what, fs : (func * (var * Ty.ty) list) list, wanted) =
    let
      val tys = StampTable.table 8
      val () = List.app (fn (f : func, ts) =>
                           let val t = StampTable.table 8 in List.app (fn (x, ty) => StampTable.insert (t, x, ty)) ts; StampTable.insert (tys, #id f, t) end)
                        fs
      fun tysOf id = case StampTable.find (tys, id) of SOME t => (fn x => StampTable.find (t, x)) | NONE => (fn _ => NONE)
    in checked ("shapes: " ^ what, fn () => LowShapes.checkWith tysOf (List.map #1 fs), wanted) end
  (* one function of a parameter v0 of datatype st, whose blocks are given *)
  fun onSt (what, blocks, ts, wanted) = shapes (what, [(funcP (0, [0], 0, blocks), (0, sty) :: ts)], wanted)
  (* LowLint's representations, directed (M6): a value goes where it is
     taken, under x <= x, x <= any, con0 <= con, ptr <= con; what is above
     a downcast, counted; anything else a breach *)
  fun repsOf (rs : rep list) = Vector.tabulate (20, fn x => if x < List.length rs then List.nth (rs, x) else RAny)
  fun withReps (blocks, rs) : func =
    {id = 0, name = "f0", params = [0], ncaptured = 0, nvars = 20, blocks = blocks, pos = NONE, reps = repsOf rs, result = RAny,
     captures = []}
  fun downcastsOf (key, blocks, rs) =
    let
      val () = Pass.stats := true
      val () = Pass.checkAt (key, 0) LowLint.check [withReps (blocks, rs)]
      val () = Pass.stats := false
    in
      case List.find (fn (k, _) => k = key) (!Pass.checked) of
        SOME (_, {tallies, ...}) => (case List.find (fn (w, _) => w = "downcasts") (!tallies) of SOME (_, n) => !n | NONE => 0)
      | NONE => ~1
    end
  fun directed () =
    (checked ("low reps: an int into an int", fn () => LowLint.check [withReps ([block (0, [Def (1, Const (Literal.CInt 1))], Return 1)], [RAny, RInt])], "");
     checked ("low reps: a ptr into an int", fn () => LowLint.check [withReps ([block (0, [Def (1, Const (Literal.CString "s"))], Return 1)], [RAny, RInt])],
              "v1 is int where what makes it is ptr");
     checked ("low reps: an int cast to a unit",
              fn () => LowLint.check [withReps ([block (0, [Def (1, Const (Literal.CInt 1)), Def (2, Prim ("unsafe_cast", [1]))], Return 2)], [RAny, RInt, RUnit])],
              "v2 is unit where what is cast, v1, is int");
     checked ("low reps: a unit cast to a unit",
              fn () => LowLint.check [withReps ([block (0, [Def (1, Unit), Def (2, Prim ("unsafe_cast", [1]))], Return 2)], [RAny, RUnit, RUnit])], "");
     checked ("low reps: con0 into con", fn () => LowLint.check [withReps ([block (0, [Def (1, Con0 0)], Return 1)], [RAny, RCon])], "");
     report ("low reps: any into int, a downcast counted",
             downcastsOf ("downcasts-1", [block (0, [Def (1, Global 7)], Return 1)], [RAny, RInt]) = 1, "not counted once");
     report ("low reps: an int into an int, no downcast",
             downcastsOf ("downcasts-0", [block (0, [Def (1, Const (Literal.CInt 1))], Return 1)], [RAny, RInt]) = 0, "counted"))

  fun shapeRules () =
    (* a Select within its tuple *)
    (shapes ("a Select of field 1 of a pair", [(funcP (0, [0], 0, [block (0, [Def (1, Select (1, 0))], Return 1)]), [(0, pair)])], "");
     shapes ("a Select of field 2 of a pair", [(funcP (0, [0], 0, [block (0, [Def (1, Select (2, 0))], Return 1)]), [(0, pair)])],
             "a Select of field 2 of v0, which is a tuple of 2");
     shapes ("a Select of a datatype's value", [(funcP (0, [0], 0, [block (0, [Def (1, Select (0, 0))], Return 1)]), [(0, sty)])],
             "which is a value of datatype");
     (* what makes a variable agrees with its type *)
     shapes ("a tuple made where the type says a datatype",
             [(funcP (0, [0], 0, [block (0, [Def (1, Unit), Def (2, Tuple [1, 1])], Return 2)]), [(2, sty)])],
             "is made a tuple of 2 where its type says a value of datatype");
     (* Field and Decon on a datatype's value, after a test of its tag *)
     onSt ("a Field after an IfTag of its tag",
           [block (0, [], IfTag (0, 0, NONE, 1, 2)), block (1, [Def (1, Field (0, 1, 0))], Return 1), block (2, [Def (2, Decon (1, 0))], Return 2)],
           [], "");
     onSt ("a Field where no test comes first", [block (0, [Def (1, Field (0, 1, 0))], Return 1)], [],
           "a Field of constructor 0 of v0, where no test of its tag comes first");
     onSt ("a Decon where the test says the other tag",
           [block (0, [], IfTag (0, 0, NONE, 1, 2)), block (1, [Def (1, Decon (1, 0))], Return 1), block (2, [], Return 0)],
           [], "a Decon of constructor 1 of v0, whose tag is 0");
     onSt ("a Field after a Switch, in its case",
           [block (0, [], Switch (0, NONE, [(0, 1)], 2)), block (1, [Def (1, Field (0, 0, 0))], Return 1), block (2, [Def (2, Decon (1, 0))], Return 2)],
           [], "");
     onSt ("a Field after ConTag compared with a constant",
           [block (0, [Def (1, ConTag 0), Def (2, Const (Literal.CInt (IntInf.fromInt 0))), Def (3, Prim ("imm_eq", [1, 2]))], If (3, 1, 2)),
            block (1, [Def (4, Field (0, 0, 0))], Return 4), block (2, [], Return 0)],
           [], "");
     onSt ("a Field of a value whose tag a test says is another's, tested",
           [block (0, [Def (2, ConTag 0), Def (3, ConTag 1), Def (4, Prim ("imm_eq", [2, 3]))], If (4, 1, 3)),
            block (1, [], IfTag (0, 0, NONE, 2, 3)), block (2, [Def (5, Field (0, 1, 1))], Return 5), block (3, [], Return 0)],
           [(1, sty)], "");
     onSt ("a Field of a block's parameter every jump to which passes the constructor",
           [block (0, [Def (1, Unit), Def (2, Con (0, [1, 1]))], If (1, 1, 2)), block (1, [], Goto (3, [2])),
            block (2, [], Goto (3, [2])), blockP (3, [3], [Def (4, Field (0, 0, 3))], Return 4)],
           [(2, sty), (3, sty)], "");
     onSt ("a Field reached on another way without a test",
           [block (0, [Def (1, Unit)], If (1, 1, 2)), block (1, [], IfTag (0, 0, NONE, 2, 3)), block (2, [Def (2, Field (0, 0, 0))], Return 2),
            block (3, [], Return 0)],
           [], "where no test of its tag comes first");
     onSt ("a Field after a join of the ways of either tag",
           [block (0, [], IfTag (0, 0, NONE, 1, 2)), block (1, [], Goto (3, [])), block (2, [], Goto (3, [])),
            block (3, [Def (1, Field (0, 0, 0))], Return 1)],
           [], "whose tag may be any of 0, 1 here");
     (* a way no value takes, past a test that leaves the value tested no
        tag (ir-and-optimization M2): what is there is not asked, a value
        made with another tag taken apart too; where a value takes the way,
        it is *)
     onSt ("a Field of a value made with another tag, on a way no value takes",
           [block (0, [Def (1, Const (Literal.CInt (IntInf.fromInt 7))), Def (2, Con (1, [1]))], IfTag (0, 1, NONE, 1, 3)),
            block (1, [], IfTag (0, 0, NONE, 2, 3)), block (2, [Def (3, Field (0, 0, 2))], Return 3), block (3, [], Return 0)],
           [(2, sty)], "");
     onSt ("a Field of a value made with another tag, on a way a value takes",
           [block (0, [Def (1, Const (Literal.CInt (IntInf.fromInt 7))), Def (2, Con (1, [1]))], IfTag (0, 0, NONE, 1, 2)),
            block (1, [Def (3, Field (0, 0, 2))], Return 3), block (2, [], Return 0)],
           [(2, sty)], "a Field of constructor 0 of v2, whose tag is 1");
     shapes ("a Field of a datatype of one constructor, untested",
             [(funcP (0, [0], 0, [block (0, [Def (1, Field (0, 1, 0))], Return 1)]), [(0, oty)])], "");
     shapes ("a Field of a pair", [(funcP (0, [0], 0, [block (0, [Def (1, Field (0, 1, 0))], Return 1)]), [(0, pair)])],
             "a Field of constructor 0 of v0, which is a tuple of 2");
     (* one number of fields per constructor across the program: the
        review's second finding, a constructor built boxed in one function
        and taken apart flat in another, and the other way round *)
     shapes ("a constructor made flat in one function and taken apart flat in another",
             [(funcP (1, [0], 0, [block (0, [Def (1, Unit), Def (2, Con (0, [1, 1]))], Return 2)]), [(2, sty)]),
              (funcP (2, [0], 0, [block (0, [], IfTag (0, 0, NONE, 1, 2)), block (1, [Def (1, Field (0, 1, 0))], Return 1), block (2, [], Return 0)]),
               [(0, sty)])], "");
     shapes ("a constructor built boxed in one function and taken apart flat in another",
             [(funcP (1, [0], 0, [block (0, [Def (1, Unit), Def (2, Con (0, [1]))], Return 2)]), [(2, sty)]),
              (funcP (2, [0], 0, [block (0, [], IfTag (0, 0, NONE, 1, 2)), block (1, [Def (1, Field (0, 1, 0))], Return 1), block (2, [], Return 0)]),
               [(0, sty)])], "which the program makes of 1 field, its argument boxed");
     shapes ("a constructor built flat in one function and taken whole in another",
             [(funcP (1, [0], 0, [block (0, [Def (1, Unit), Def (2, Con (1, [1, 1]))], Return 2)]), [(2, sty)]),
              (funcP (2, [0], 0, [block (0, [], IfTag (0, 1, NONE, 1, 2)), block (1, [Def (1, Decon (1, 0))], Return 1), block (2, [], Return 0)]),
               [(0, sty)])], "laid out flat");
     shapes ("a constructor made of two numbers of fields",
             [(funcP (1, [0], 0, [block (0, [Def (1, Unit), Def (2, Con (0, [1, 1]))], Return 2)]), [(2, sty)]),
              (funcP (2, [0], 0, [block (0, [Def (1, Unit), Def (2, Con (0, [1, 1, 1]))], Return 2)]), [(2, sty)])],
             "made of 3 fields, where function f1 (f1), b0 makes it of 2");
     (* each field as the datatype declares it *)
     onSt ("a Field read as its declared int",
           [block (0, [], IfTag (0, 0, NONE, 1, 2)), block (1, [Def (1, Field (0, 1, 0))], Return 1), block (2, [], Return 0)],
           [(1, Ty.int)], "");
     onSt ("a Field read as a pair where the declaration says an int",
           [block (0, [], IfTag (0, 0, NONE, 1, 2)), block (1, [Def (1, Field (0, 1, 0))], Return 1), block (2, [], Return 0)],
           [(1, pair)], "where field 1 of constructor 0 of datatype 900011 as it is declared is no object");
     shapes ("a constructor made of a pair where the declaration says an int",
             [(funcP (0, [0], 0, [block (0, [Def (1, Unit), Def (2, Tuple [1, 1]), Def (3, Con (0, [1, 2]))], Return 3)]), [(3, sty)])],
             "v2 is a tuple of 2 where field 1 of constructor 0 of datatype 900011 as it is declared is no object");
     (* a Call of a closure, a tag of a datatype's value *)
     shapes ("a Call of a pair", [(funcP (0, [0], 0, [block (0, [Def (1, Call (0, 0))], Return 1)]), [(0, pair)])],
             "a Call of v0, which is a tuple of 2");
     shapes ("an IfTag of a pair", [(funcP (0, [0], 0, [block (0, [], IfTag (0, 0, NONE, 1, 1)), block (1, [], Return 0)]), [(0, pair)])],
             "an IfTag of v0, which is a tuple of 2");
     toldRules ();
     (* agreement where a value goes: a jump, a known call, a closure's
        captured value, a field read of what the function made *)
     shapes ("a pair passed to a block's parameter of a datatype",
             [(funcP (0, [0], 0, [block (0, [], Goto (1, [0])), blockP (1, [1], [], Return 1)]), [(0, pair), (1, sty)])],
             "where parameter 0 of b1 is a value of datatype");
     shapes ("a pair passed to a function's parameter of a datatype",
             [(funcP (0, [0], 0, [block (0, [Def (1, CallK (1, [0]))], Return 1)]), [(0, pair)]),
              (funcP (1, [0], 0, [block (0, [], Return 0)]), [(0, sty)])],
             "where parameter 0 of f1 is a value of datatype");
     shapes ("a pair captured where the function reads a datatype",
             [(funcP (0, [0], 0, [block (0, [Def (1, Closure (1, [SOME 0]))], Return 1)]), [(0, pair)]),
              (funcP (1, [0], 1, [block (0, [Def (1, Env 0)], Return 1)]), [(1, sty)])],
             "where env 0 of f1 is a value of datatype");
     shapes ("a field of a tuple made here read as another shape",
             [(funcP (0, [0], 0, [block (0, [Def (1, Unit), Def (2, Tuple [0, 1]), Def (3, Select (0, 2))], Return 3)]),
               [(0, pair), (3, sty)])],
             "where field 0 of v2 is a tuple of 2");
     bigRules ())

  (* what a test is told of its datatype's constructors, held to the
     datatype's table: m's N and Z are constants and its P an object *)
  and toldRules () =
    let
      fun cs (stamp, constant) : constructors =
        let val n = List.length (List.filter (fn c => c) constant)
        in {stamp = stamp, constant = Vector.fromList constant, constants = n, objects = List.length constant - n} end
      val right = cs (mixedDt, [true, false, true])
      fun on (what, ty, t, wanted) =
        shapes (what, [(funcP (0, [0], 0, [block (0, [], t), block (1, [], Return 0), block (2, [], Return 0)]), ty)], wanted)
      fun test (what, tag, known, wanted) = on (what, [(0, mty)], IfTag (0, tag, SOME known, 1, 2), wanted)
      fun switch (what, known, wanted) = on (what, [(0, mty)], Switch (0, SOME known, [(0, 1), (1, 1)], 2), wanted)
    in
      test ("a constant's test told of its datatype", 0, right, "");
      test ("an object's test told of its datatype", 1, right, "");
      switch ("a Switch told of its datatype", right, "");
      on ("a test of a value of no known type told of a datatype", [], IfTag (0, 1, SOME right, 1, 2), "");
      test ("a constant told an object", 0, cs (mixedDt, [false, true, true]), "that constructor 0 is an object, which is a constant");
      test ("an object told a constant", 1, cs (mixedDt, [true, true, false]), "that constructor 1 is a constant, which is an object");
      switch ("a Switch's case told wrong", cs (mixedDt, [false, true, true]), "that constructor 0 is an object, which is a constant");
      test ("a constant too many", 0, cs (mixedDt, [true, true, true]), "3 constants and 0 objects where it has 2 constants and 1 objects");
      test ("a constructor too many", 0, cs (mixedDt, [true, false, true, true]),
            "3 constants and 1 objects where it has 2 constants and 1 objects");
      test ("a test for a constructor that the datatype has not", 3, right, "with no constructor 3");
      test ("told of another datatype than the value's", 1, cs (st, [false, false]), "is a value of datatype 900014 where what an IfTag is told of");
      on ("a value of no known type told wrong of a datatype", [], IfTag (0, 0, SOME (cs (mixedDt, [false, true, true])), 1, 2),
          "that constructor 0 is an object, which is a constant");
      test ("told of what is no datatype", 0, cs (999999, [true]), "is a value of datatype 900014 where");
      on ("a value of no known type told of what is no datatype", [], IfTag (0, 0, SOME (cs (999999, [true])), 1, 2),
          "which has no constructors of its own")
    end

  (* the same rules on a datatype of 40 constructors, each of an int,
     boxed, whose tags LowShapes keeps as all but some (big-adts, M8) *)
  and bigRules () =
    let
      fun on (what, blocks, wanted) = shapes (what, [(funcP (0, [0], 0, blocks), [(0, bigTy)])], wanted)
      (* a chain of tests of n values, each the first field of v0, a pair of
         them, as a match of two columns makes at -O0: each way of a test
         goes on to the next; then last *)
      fun chain (what, n, last, wanted) =
        let
          fun row k = [block (3 * k, [Def (k + 1, Select (0, 0))], IfTag (k + 1, k, NONE, 3 * k + 1, 3 * k + 2)),
                       block (3 * k + 1, [Def (n + k + 1, Decon (k, k + 1))], Goto (3 * k + 3, [])),
                       block (3 * k + 2, [], Goto (3 * k + 3, []))]
          val blocks = List.concat (List.tabulate (n, row)) @ [block (3 * n, last, Return 0)]
          val f = {id = 0, name = "f0", params = [0], ncaptured = 0, nvars = 2 * n + 64, blocks = blocks, pos = NONE,
                   reps = Vector.tabulate (2 * n + 64, fn _ => RAny), result = RAny, captures = []} : func
        in shapes (what, [(f, (0, Ty.tuple [bigTy, bigTy]) :: List.tabulate (n, fn k => (k + 1, bigTy)))], wanted) end
    in
      on ("a Decon in a Switch's case, of 40", [block (0, [], Switch (0, NONE, [(7, 1)], 2)), block (1, [Def (1, Decon (7, 0))], Return 1),
                                                block (2, [], Return 0)], "");
      on ("a Decon in a Switch's default of the one tag left, of 40",
          [block (0, [], Switch (0, NONE, List.tabulate (39, fn t => (t, 1)), 2)), block (1, [], Return 0),
           block (2, [Def (1, Decon (39, 0))], Return 1)], "");
      on ("a Decon of another tag in a Switch's default of the one tag left, of 40",
          [block (0, [], Switch (0, NONE, List.tabulate (39, fn t => (t, 1)), 2)), block (1, [], Return 0),
           block (2, [Def (1, Decon (5, 0))], Return 1)], "a Decon of constructor 5 of v0, whose tag is 39");
      on ("a Decon after a join of the ways of either tag, of 40",
          [block (0, [], IfTag (0, 31, NONE, 1, 2)), block (1, [], Goto (3, [])), block (2, [], Goto (3, [])),
           block (3, [Def (1, Decon (0, 0))], Return 1)], "whose tag may be any of 0, 1, 2, 3");
      on ("a Decon where every tag has been tested away, of 40",
          [block (0, [], Switch (0, NONE, List.tabulate (40, fn t => (t, 1)), 2)), block (1, [], Return 0),
           block (2, [Def (1, Decon (5, 0))], Return 1)], "");
      chain ("a chain of 40 tests, then nothing read", 40, [], "");
      chain ("a chain of 40 tests, then the first tested read", 40, [Def (99, Decon (0, 1))],
             "a Decon of constructor 0 of v1, whose tag may be any of 0, 1, 2")
    end

  (* ---- midcanon's renaming (M2): what midcanon made of a program taken,
     and every way of renaming otherwise refused *)
  structure M = Mid
  val dt = 900001
  val () = Ty.bindDatatypeDirect (dt, {params = [], cons = [(0, "A", NONE), (1, "B", SOME Ty.int)]})
  val dty = Ty.con (dt, "t", [])
  val one = M.Const (Literal.CInt (IntInf.fromInt 1), Ty.int)
  (* g1 = let v2 = 1 in let v3 = B v2 in v3; g4 = A *)
  fun prog (g1, v2, v3, g4, c, t) =
    [M.Val (g1, ([], t), M.Let (v2, ([], Ty.int), M.Atom c, M.Let (v3, ([], t), M.Con (1, t, M.Var (v2, [])), M.Return (M.Atom (M.Var (v3, [])))))),
     M.Val (g4, ([], t), M.Return (M.Atom (M.Con0 (0, t))))]
  val p = prog (11, 12, 13, 14, one, dty)
  fun renaming (what, p', wanted) = checked ("midcanon: " ^ what, fn () => MidCanon.checkRenaming p p', wanted)
  fun renamings () =
    let
      val p' = MidCanon.program p
      val dty' = case p' of M.Val (_, (_, t), _) :: _ => t | _ => dty
    in
      renaming ("what midcanon makes", p', "");
      renaming ("the program itself", p, "");
      renaming ("a name renamed two ways",
                [M.Val (21, ([], dty'), M.Let (22, ([], Ty.int), M.Atom one,
                                               M.Let (23, ([], dty'), M.Con (1, dty', M.Var (29, [])), M.Return (M.Atom (M.Var (23, [])))))),
                 M.Val (24, ([], dty'), M.Return (M.Atom (M.Con0 (0, dty'))))], "renamed to");
      renaming ("two names renamed one", prog (21, 22, 22, 24, one, dty'), "is the new name of");
      renaming ("a constant changed", prog (21, 22, 23, 24, M.Const (Literal.CInt (IntInf.fromInt 2), Ty.int), dty'), "a constant changed");
      renaming ("a built-in type name renamed",
                [M.Val (21, ([], dty'), M.Let (22, ([], Ty.con (900002, "int", [])), M.Atom one,
                                               M.Let (23, ([], dty'), M.Con (1, dty', M.Var (22, [])), M.Return (M.Atom (M.Var (23, [])))))),
                 M.Val (24, ([], dty'), M.Return (M.Atom (M.Con0 (0, dty'))))], "built-in type name");
      renaming ("a datatype not entered again", prog (21, 22, 23, 24, one, Ty.con (900003, "t", [])), "not entered again");
      (let
         fun named label = [M.Funs [{name = 25, label = label, place = NONE, tyvars = [], params = [(26, Ty.int)], result = Ty.int,
                                     body = M.Return (M.Atom (M.Var (26, [])))} : M.fundef]]
         fun functions (what, l, l', wanted) =
           checked ("midcanon: " ^ what, fn () => MidCanon.checkRenaming (named l) (named l'), wanted)
       in
         functions ("a function's name for traces kept", SOME "f", SOME "f", "");
         functions ("a function's name for traces changed", SOME "f", SOME "g", "a function's name for traces changed");
         functions ("a function's name for traces gone", SOME "f", NONE, "a function's name for traces changed")
       end);
      renaming ("a definition of another kind", [M.Funs [], M.Val (24, ([], dty'), M.Return (M.Atom (M.Con0 (0, dty'))))],
                "of another kind")
    end

  (* ---- the renaming's other rules (M4): the types, the datatypes met,
     and what no fault after midcanon reaches *)
  fun dtAs (stamp, name, cons) = (Ty.bindDatatypeDirect (stamp, {params = [], cons = cons}); Ty.con (stamp, name, []))
  val sameCons = [(0, "A", NONE), (1, "B", SOME Ty.int)]
  fun renamings2 () =
    let
      val u = dtAs (900004, "u", sameCons)
      val noArg = dtAs (900005, "t", [(0, "A", NONE), (1, "B", NONE)])
      val otherName = dtAs (900006, "t", [(0, "A", NONE), (1, "C", SOME Ty.int)])
      val pinned = dtAs (900007, "t", sameCons)
      val () = Ty.pinLayout (900007, [(0, NONE), (1, NONE)])
      val opened = dtAs (900008, "t", sameCons)
      val () = Ty.markOpen 900008
      fun with' (q, q') = fn (what, wanted) => checked ("midcanon: " ^ what, fn () => MidCanon.checkRenaming q q', wanted)
      fun one' (r, r') = with' ([M.Val (41, ([], Ty.exnCon), M.Return r)], [M.Val (51, ([], Ty.exnCon), M.Return r')])
      val here' : M.pos = (Source.noSpan, [{name = "f", site = NONE}])
    in
      renaming ("a type name renamed", prog (21, 22, 23, 24, one, u), "type name t renamed u");
      renaming ("a constructor's argument gone", prog (21, 22, 23, 24, one, noArg), "argument came or went");
      renaming ("a constructor's name changed", prog (21, 22, 23, 24, one, otherName), "a constructor's name changed");
      renaming ("a layout not fixed again", prog (21, 22, 23, 24, one, pinned), "not fixed again");
      renaming ("a datatype opened otherwise", prog (21, 22, 23, 24, one, opened), "opened otherwise");
      renaming ("a type made another",
                [M.Val (21, ([], dty), M.Let (22, ([], Ty.unit), M.Atom one,
                                              M.Let (23, ([], dty), M.Con (1, dty, M.Var (22, [])), M.Return (M.Atom (M.Var (23, [])))))),
                 M.Val (24, ([], dty), M.Return (M.Atom (M.Con0 (0, dty))))], "type int made unit");
      renaming ("an expression of another kind",
                [List.hd (prog (21, 22, 23, 24, one, dty)), M.Val (24, ([], dty), M.Raise (M.Con0 (0, dty)))], "an expression of another kind");
      one' (M.NewExn "E", M.NewExn "F") ("an exception's name changed", "an exception's name changed");
      one' (M.BuiltinExn 0, M.BuiltinExn 1) ("a built-in exception changed", "a built-in exception changed");
      with' ([M.Val (41, ([], Ty.int), M.Mark ((Source.noSpan, []), M.Return (M.Atom one)))],
             [M.Val (51, ([], Ty.int), M.Mark (here', M.Return (M.Atom one)))]) ("a position changed", "a position changed")
    end

  (* ---- LambdaLint's rules that no fault after translate reaches (M4;
     tests/runner/tools.sml, the jobs faults/translate:KIND): each refused on Lambda
     made by hand, and what is near each taken *)
  structure L = Lambda
  val i1 = L.Const (L.CInt (IntInf.fromInt 1), Ty.int)
  val s1 = L.Const (L.CString "s", Ty.string)
  fun big n = IntInf.pow (IntInf.fromInt 2, n)
  val wordTy = Ty.con (#stamp Types.wordTycon, #name Types.wordTycon, [])
  val charTy = Ty.con (#stamp Types.charTycon, #name Types.charTycon, [])
  val pairToInt = Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.int)
  fun lam (what, e, wanted) = checked ("lambda: " ^ what, fn () => LambdaLint.check e, wanted)
  val ga = Ty.gen 77
  fun lambdaRules () =
    let
      val () = StampTable.insert (Ty.exnArgs, 70, SOME Types.intTy)
      (* a copy is registered where a lint will look, from level 1 *)
      val saved = !Pass.lintGiven
      val () = Pass.lintGiven := SOME 0
      val () = Ty.copyExn (70, 72, fn t => t)
      val () = Pass.lintGiven := SOME 1
      val () = Ty.copyExn (70, 71, fn t => t)
      val () = Pass.lintGiven := saved
    in
      lam ("branches of two types", L.If (L.trueExp, i1, s1), "where int is wanted");
      lam ("a constructor of what is no datatype", L.Con (0, Ty.unit, i1), "is no datatype");
      lam ("a function of a type that is no arrow", L.Fn (1, Ty.int, L.Unit), "a function of type int");
      lam ("an application of what is no function", L.App (i1, L.Unit), "an application of what has type int");
      lam ("a field of what is no tuple", L.Select (0, i1), "a field of what has type int");
      lam ("the last field of a tuple", L.Select (1, L.Tuple [i1, i1]), "");
      lam ("a field below 0", L.Select (~1, L.Tuple [i1, i1]), "field ~1 of a tuple of 2");
      lam ("a nullary constructor that takes an argument", L.Con0 (1, dty), "is not nullary");
      lam ("a constructor given an argument it does not take", L.Con (0, dty, i1), "takes no argument");
      lam ("an argument taken from a nullary constructor", L.Decon (0, L.Con0 (0, dty)), "has no argument");
      lam ("the tag of what is no datatype", L.ConTag L.Unit, "the tag of what has type unit");
      lam ("the tag of what has a built-in type", L.ConTag i1, "the tag of what has type int");
      (let
         fun switch (what, a, k, wanted) = lam ("a switch on " ^ what, L.Switch (a, [(1, i1), (k, i1)], i1), wanted)
         val char = L.Const (L.CChar 65, charTy)
         val word = L.Const (L.CWord (IntInf.fromInt 65), wordTy)
         val noValue = ", which no value of its type is"
       in
         switch ("an int, with an arm below 0", i1, ~3, "");
         switch ("a char, with an arm of the last", char, 255, "");
         switch ("a char, with an arm past the last", char, 256, "an arm of 256" ^ noValue);
         switch ("a char, with an arm below 0", char, ~3, "an arm of ~3" ^ noValue);
         switch ("a word, with an arm past every char", word, 256, "");
         switch ("a word, with an arm below 0", word, ~3, "an arm of ~3" ^ noValue)
       end);
      (* what is bound to what does not return is checked too: v1 stands
         for any value there, and what is wrong beside it is seen *)
      lam ("what follows a raise, right", L.Let (1, L.Raise (L.Prim ("unreachable", SOME (Ty.arrow (Ty.unit, Ty.exn)), [])),
                                                 L.If (L.Var 1, i1, L.Var 1)), "");
      lam ("what follows a raise, wrong", L.Let (1, L.Raise (L.Prim ("unreachable", SOME (Ty.arrow (Ty.unit, Ty.exn)), [])),
                                                 L.Select (0, i1)), "a field of what has type int");
      lam ("a primitive of no description", L.Prim ("no_such_primitive", SOME (Ty.arrow (Ty.int, Ty.int)), [i1]), "has no description");
      lam ("int_add at its description", L.Prim ("int_add", SOME pairToInt, [i1, i1]), "");
      lam ("a primitive given three arguments for two", L.Prim ("int_add", SOME pairToInt, [i1, i1, i1]), "given 3 arguments");
      lam ("a primitive of a type that is no arrow", L.Prim ("functor_view", SOME Ty.int, []), "primitive functor_view of type int");
      lam ("ref_get of what is no ref", L.Prim ("ref_get", NONE, [i1]), "ref_get of what has type int");
      lam ("a primitive without a type", L.Prim ("int_add", NONE, [i1]), "without a type");
      (* constants: each kind's range *)
      lam ("the least int", L.Const (L.CInt (IntInf.~ (big 62)), Ty.int), "");
      lam ("an int past 63 bits", L.Const (L.CInt (big 62), Ty.int), "out of the range of int");
      lam ("a word below 0", L.Const (L.CWord (IntInf.fromInt ~1), wordTy), "out of the range of");
      lam ("the least Int64.int", L.Const (L.CInt64 (IntInf.~ (big 63)), Ty.int64), "");
      lam ("an Int64.int past 64 bits", L.Const (L.CInt64 (big 63), Ty.int64), "out of the range of");
      lam ("the largest Word64.word", L.Const (L.CWord64 (IntInf.- (big 64, IntInf.fromInt 1)), Ty.word64), "");
      lam ("a Word64.word past 64 bits", L.Const (L.CWord64 (big 64), Ty.word64), "out of the range of");
      lam ("a char past 255", L.Const (L.CChar 256, charTy), "out of the range of");
      lam ("a real of type int", L.Const (L.CReal "1.0", Ty.int), "a constant 1.0 of type int");
      (* the compiler's own cast, and the program's *)
      lam ("an open_cast to a flat datatype", L.Prim ("open_cast", SOME (Ty.arrow (Ty.int, Ty.flat 2)), [i1]), "");
      lam ("an open_cast to a tuple of the erased type", L.Prim ("open_cast", SOME (Ty.arrow (Ty.int, Ty.flatArg 2)), [i1]), "");
      lam ("an open_cast to the erased type", L.Prim ("open_cast", SOME (Ty.arrow (Ty.int, Ty.any)), [i1]), "");
      lam ("an open_cast to unit", L.Prim ("open_cast", SOME (Ty.arrow (Ty.int, Ty.unit)), [i1]), "an open_cast from int to unit, one of them unit");
      lam ("an open_cast to a tuple of units", L.Prim ("open_cast", SOME (Ty.arrow (Ty.int, Ty.tuple [Ty.unit, Ty.unit])), [i1]),
           "an open_cast from int to unit * unit, neither any nor flat");
      lam ("an open_cast of neither side flat", L.Prim ("open_cast", SOME (Ty.arrow (Ty.int, Ty.string)), [i1]),
           "an open_cast from int to string, neither any nor flat");
      lam ("an open_cast of a type that is no arrow", L.Prim ("open_cast", SOME Ty.int, [i1]), "an open_cast of type int");
      lam ("the program's unsafe_cast from string to int", L.Prim ("unsafe_cast", SOME (Ty.arrow (Ty.string, Ty.int)), [s1]), "");
      (* an exception's payload, and a copy's (Ty.copyExn) *)
      lam ("an exception's payload of its argument's type", L.Let (70, L.NewExn "E", L.MkExn (L.Var 70, i1)), "");
      lam ("an exception's payload of another type", L.Let (70, L.NewExn "E", L.MkExn (L.Var 70, s1)),
           "payload has type string where its argument is int");
      lam ("a copy's payload of another type", L.Let (71, L.NewExn "E", L.MkExn (L.Var 71, s1)),
           "payload has type string where its argument is int");
      lam ("a copy made at level 0, not registered", L.Let (72, L.NewExn "E", L.MkExn (L.Var 72, s1)), "");
      (* a type variable fixed where a variable is bound, by a Fn around
         it, is given as itself (M5) *)
      lam ("a polymorphic variable at an instance",
           L.Let (2, L.Fn (1, Ty.arrow (ga, ga), L.Var 1), L.Inst (L.Var 2, Ty.arrow (Ty.int, Ty.int))), "");
      lam ("a variable at its own type, where a Fn fixes its variable",
           L.Fn (1, Ty.arrow (ga, ga), L.Let (2, L.Var 1, L.Inst (L.Var 2, ga))), "");
      lam ("a variable at an instance of what a Fn around it fixes",
           L.Fn (1, Ty.arrow (ga, Ty.int), L.Let (2, L.Var 1, L.Seq (L.Inst (L.Var 2, Ty.int), i1))),
           "fixed where v2 is bound, int");
      lam ("an instance of what is no variable",
           L.Let (2, L.Fn (1, Ty.arrow (ga, ga), L.Var 1), L.Inst (L.Seq (L.Unit, L.Var 2), Ty.arrow (Ty.int, Ty.int))),
           "of what is no variable")
    end

  (* ---- MidLint's rules that no fault after a stage on Mid reaches (M4;
     the jobs faults/mid:KIND), and a Do's *)
  fun midP (what, q, wanted) = checked ("mid: " ^ what, fn () => MidLint.check q, wanted)
  fun valR (g, t, r) = M.Val (g, ([], t), M.Return r)
  fun midRules () =
    let
      val add = M.Prim ("int_add", pairToInt, [one, one])
      val two : M.fundef = {name = 43, label = NONE, place = NONE, tyvars = [], params = [(44, Ty.int), (45, Ty.int)], result = Ty.int, body = M.Return add}
      val unitRet = M.Return (M.Atom M.Unit)
      fun setting x = M.Let (x, ([], Ty.unit), M.SetGlobal (48, one), unitRet)
      val raising = M.Let (51, ([], Ty.exnCon), M.BuiltinExn 0,
                           M.Let (52, ([], Ty.exn), M.MkExn (M.Var (51, []), M.Unit), M.Raise (M.Var (52, []))))
      val g48 = [(48, ([], Ty.int))]
      val yes = M.Con0 (1, Ty.bool)
      val setter : M.fundef = {name = 50, label = NONE, place = NONE, tyvars = [], params = [(54, Ty.unit)], result = Ty.unit, body = setting 55}
      fun ident f : M.fundef = {name = f, label = NONE, place = NONE, tyvars = [77], params = [(f + 1, ga)], result = ga, body = M.Return (M.Atom (M.Var (f + 1, [])))}
      (* a type with no constructors, as a lazy value's is, and a function
         of one parameter *)
      val susp = Ty.con (900002, "susp", [Ty.int])
      fun inc f : M.fundef =
        {name = f, label = NONE, place = NONE, tyvars = [], params = [(f + 1, Ty.int)], result = Ty.int,
         body = M.Return (M.Prim ("int_add", pairToInt, [M.Var (f + 1, []), one]))}
      val pair = Ty.tuple [Ty.int, Ty.int]
      fun selecting i = [M.Val (46, ([], Ty.int), M.Let (47, ([], pair), M.Tuple [one, one], M.Return (M.Select (i, M.Var (47, [])))))]
      val oneOfInt = M.Const (Literal.CInt (IntInf.fromInt 1), Ty.con (#stamp Types.intTycon, "int", [Ty.int]))
      val char = M.Const (Literal.CChar 65, charTy)
      val word = M.Const (Literal.CWord (IntInf.fromInt 65), wordTy)
      fun casing (what, a, k, wanted) =
        midP ("a case of " ^ what,
              [M.Val (46, ([], Ty.int), M.Case (a, [(1, M.Return (M.Atom one)), (k, M.Return (M.Atom one))], SOME (M.Return (M.Atom one))))],
              wanted)
      (* the functors' own primitives at a type *)
      fun marked (what, p, t, args, wanted) =
        midP (what, [M.Val (46, ([], Ty.int), M.Let (47, ([], case Ty.view t of Ty.Arrow (_, c) => c | _ => t), M.Prim (p, t, args),
                                                     M.Return (M.Atom one)))], wanted)
    in
      midP ("a global defined twice", [valR (41, Ty.int, M.Atom one), valR (41, Ty.int, M.Atom one)], "is defined twice");
      midP ("a function of no parameter", [M.Funs [{name = 42, label = NONE, place = NONE, tyvars = [], params = [], result = Ty.int, body = M.Return (M.Atom one)}]],
            "has no parameter");
      midP ("a function of two parameters given both", [M.Funs [two], valR (46, Ty.int, M.App (M.Global (43, []), [one, one]))], "");
      midP ("a function of two parameters given one argument", [M.Funs [two], valR (46, Ty.int, M.App (M.Global (43, []), [one]))],
            "parameters given 1 argument");
      midP ("a function of two parameters given three", [M.Funs [two], valR (46, Ty.int, M.App (M.Global (43, []), [one, one, one]))],
            "given 3 arguments");
      midP ("an application of what is no function", [valR (46, Ty.int, M.App (one, [one]))], "an application of what has type int");
      midP ("a primitive given three arguments for two", [valR (46, Ty.int, M.Prim ("int_add", pairToInt, [one, one, one]))],
            "given 3 arguments");
      midP ("a primitive of a type that is no arrow", [valR (46, Ty.int, M.Prim ("functor_view", Ty.int, []))],
            "primitive functor_view of type int");
      midP ("a primitive of no description", [valR (46, Ty.int, M.Prim ("no_such_primitive", Ty.arrow (Ty.int, Ty.int), [one]))],
            "has no description");
      midP ("a field of what is no tuple", [valR (46, Ty.int, M.Select (0, one))], "a field of what has type int");
      midP ("the last field of a tuple", selecting 1, "");
      midP ("a field past a tuple's last", selecting 2, "field 2 of a tuple of 2");
      midP ("a field below 0", selecting ~1, "field ~1 of a tuple of 2");
      midP ("a constant of a type given an argument", [valR (46, Ty.con (#stamp Types.intTycon, "int", [Ty.int]), M.Atom oneOfInt)],
            "a constant 1 of type int int");
      casing ("an int, with an arm below 0", one, ~3, "");
      casing ("a char, with an arm of the last", char, 255, "");
      casing ("a char, with an arm past the last", char, 256, "an arm of 256, which no char is");
      casing ("a char, with an arm below 0", char, ~3, "an arm of ~3, which no char is");
      casing ("a word, with an arm past every char", word, 256, "");
      casing ("a word, with an arm below 0", word, ~3, "an arm of ~3, which no word is");
      marked ("open_fits of two ints", "open_fits", Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool), [one, one], "");
      marked ("open_fits of an int", "open_fits", Ty.arrow (Ty.int, Ty.bool), [one], "the primitive open_fits of type int -> bool");
      marked ("open_layout of a datatype", "open_layout", Ty.arrow (dty, Ty.int), [M.Const (Literal.CInt (IntInf.fromInt 1), dty)], "");
      marked ("open_layout of a datatype, given no int", "open_layout", Ty.arrow (dty, Ty.int), [M.Const (Literal.CString "B", dty)],
              "a constant \"B\" of type t");
      marked ("open_layout of what is no datatype", "open_layout", Ty.arrow (Ty.int, Ty.int), [one],
              "the primitive open_layout of type int -> int");
      (* a global that a function sets, 48, or a Do that lists it, 49 *)
      (let
         val get = M.Prim ("global_read", Ty.arrow (Ty.int, Ty.int), [M.Global (48, [])])
         fun setter g = M.Funs [{name = 50, label = NONE, place = NONE, tyvars = [], params = [(51, Ty.int)], result = Ty.unit,
                                 body = M.Return (M.SetGlobal (g, M.Var (51, [])))} : M.fundef]
         val load = M.Do ([(48, ([], Ty.int))], M.Return (M.App (M.Global (50, []), [one])))
         fun doing (gs, r) = M.Do (gs, M.Return r)
         val own = doing ([(49, ([], Ty.int))], M.SetGlobal (49, one))
       in
         midP ("a global a function sets, read by global_read", [setter 48, load, valR (46, Ty.int, get)], "");
         midP ("a global a function sets, read as a constant", [setter 48, load, valR (46, Ty.int, M.Atom (M.Global (48, [])))],
               "global g48, which is set again, is read as a constant");
         midP ("a global_read of what is no global", [valR (46, Ty.int, M.Prim ("global_read", Ty.arrow (Ty.int, Ty.int), [one]))],
               "a global_read of what is no global");
         midP ("a global_read of another type", [setter 48, load, valR (46, Ty.bool, M.Prim ("global_read", Ty.arrow (Ty.int, Ty.bool), [M.Global (48, [])]))],
               "the primitive global_read of type int -> bool");
         midP ("a global set by the Do that lists it", [own], "");
         midP ("a global set again by a Do after it", [own, doing ([], M.SetGlobal (49, one))], "");
         midP ("a global set again by a Do after it, read as a constant",
               [own, doing ([], M.SetGlobal (49, one)), valR (46, Ty.int, M.Atom (M.Global (49, [])))],
               "global g49, which is set again, is read as a constant");
         midP ("a global set by a Do before it", [doing ([], M.SetGlobal (49, one)), own], "global g49 is set, which no Do before lists");
         midP ("the global of a Val set by a Do", [valR (46, Ty.int, M.Atom one), doing ([], M.SetGlobal (46, one))],
               "global g46 is set, which no Do before lists");
         midP ("the global of a Val set by a function", [valR (46, Ty.int, M.Atom one), setter 46], "global g46 is set, which no Do before lists")
       end);
      midP ("a nullary constructor that takes an argument", [valR (46, dty, M.Atom (M.Con0 (1, dty)))], "is not nullary");
      midP ("a constructor given an argument it does not take", [valR (46, dty, M.Con (0, dty, one))], "takes no argument");
      midP ("an argument taken from a nullary constructor", [valR (46, Ty.int, M.Decon (0, dty, M.Con0 (0, dty)))], "has no argument");
      midP ("a constructor of what is no datatype", [valR (46, Ty.int, M.Con (0, Ty.unit, one))], "is no datatype");
      midP ("the tag of what is no datatype", [valR (46, Ty.int, M.ConTag M.Unit)], "the tag of what has type unit");
      (* a Do sets each global it lists on every way that returns *)
      midP ("a Do that sets its global", [M.Do (g48, setting 53)], "");
      midP ("a Do that always raises", [M.Do (g48, raising)], "");
      midP ("a Do that sets its global on both ways", [M.Do (g48, M.If (yes, setting 53, setting 56))], "");
      midP ("a Do that sets its global on one way of two", [M.Do (g48, M.If (yes, setting 53, unitRet))],
            "which a way of it that returns does not set");
      midP ("a Do whose global a handler's way does not set", [M.Do (g48, M.Handle (setting 53, 49, unitRet))], "does not set");
      midP ("a Do whose global a function sets", [M.Funs [setter], M.Do (g48, M.Return (M.App (M.Global (50, []), [M.Unit])))], "");
      (* Mid is System F: a type names only the variables its binders bind,
         each once (M5) *)
      midP ("a polymorphic function and a use of it",
            [M.Funs [ident 51], valR (46, Ty.int, M.App (M.Global (51, [Ty.int]), [one]))], "");
      midP ("a type of a variable no binder binds", [valR (46, Ty.arrow (ga, ga), M.Atom (M.Global (51, [ga]))), M.Funs [ident 51]],
            "names 'a77, which no binder around it binds");
      midP ("a function's variable bound again inside it",
            [M.Funs [{name = 51, label = NONE, place = NONE, tyvars = [77], params = [(52, ga)], result = ga,
                      body = M.Let (53, ([77], ga), M.Atom (M.Var (52, [])), M.Return (M.Atom (M.Var (53, [ga]))))}]],
            "v53 binds 'a77 again");
      (* D5's (the haskell98 roadmap's M7): a tag only of a datatype, which
         an abstract type, a lazy value's, is not; and no global read at the
         top level before the definition that gives it its value *)
      midP ("the tag of a datatype", [valR (46, Ty.int, M.ConTag (M.Con0 (0, dty)))], "");
      midP ("the tag of what has an abstract type",
            [M.Val (46, ([], Ty.int), M.Let (47, ([], susp), M.Prim ("unsafe_cast", Ty.arrow (Ty.int, susp), [one]),
                                             M.Return (M.ConTag (M.Var (47, [])))))],
            "which is no datatype");
      midP ("a global read before its definition", [valR (46, Ty.int, M.Atom (M.Global (47, []))), valR (47, Ty.int, M.Atom one)],
            "global g47 is read at the top level before its definition");
      midP ("a global read in its own definition", [valR (46, Ty.int, M.Prim ("int_add", pairToInt, [M.Global (46, []), one]))],
            "global g46 is read at the top level before its definition");
      midP ("a function read before its definition", [valR (46, Ty.arrow (Ty.int, Ty.int), M.Atom (M.Global (43, []))),
                                                       M.Funs [inc 43]],
            "global g43 is read at the top level before its definition");
      midP ("a Do that reads a global defined after it",
            [M.Do (g48, M.Let (57, ([], Ty.int), M.Atom (M.Global (46, [])), setting 53)), valR (46, Ty.int, M.Atom one)],
            "global g46 is read at the top level before its definition");
      midP ("a call of a function defined after it", [valR (46, Ty.int, M.App (M.Global (43, []), [one])), M.Funs [inc 43]], "");
      midP ("a global read after its definition", [valR (47, Ty.int, M.Atom one), valR (46, Ty.int, M.Atom (M.Global (47, [])))], "");
      midP ("a function that reads a global defined after it",
            [M.Funs [{name = 43, label = NONE, place = NONE, tyvars = [], params = [(44, Ty.int)], result = Ty.int,
                      body = M.Return (M.Atom (M.Global (47, [])))}],
             valR (47, Ty.int, M.Atom one)], "");
      midP ("a local function that reads a global defined after it",
            [M.Val (46, ([], Ty.arrow (Ty.int, Ty.int)),
                    M.Fun ([{name = 58, label = NONE, place = NONE, tyvars = [], params = [(59, Ty.int)], result = Ty.int,
                             body = M.Return (M.Atom (M.Global (47, [])))}], M.Return (M.Atom (M.Var (58, []))))),
             valR (47, Ty.int, M.Atom one)], "");
      suspensions ()
    end

  (* the rules of suspensions (docs/ir.md, Suspensions; the haskell98
     roadmap's D4, D57): a suspension of int, its code a function of unit
     that says thunk_blackhole and thunk_self_update *)
  and suspensions () =
    let
      val susp = Ty.con (#stamp Types.suspTycon, "susp", [Ty.int])
      val unitToInt = Ty.arrow (Ty.unit, Ty.int)
      fun code f : M.fundef =
        {name = f, label = NONE, place = NONE, tyvars = [], params = [(f + 1, Ty.unit)], result = Ty.int,
         body = M.Let (f + 2, ([], Ty.unit), M.Prim ("thunk_blackhole", Ty.arrow (Ty.unit, Ty.unit), [M.Unit]),
                       M.Let (f + 3, ([], Ty.unit), M.Prim ("thunk_self_update", Ty.arrow (Ty.int, Ty.unit), [one]),
                              M.Return (M.Atom one)))}
      fun make a = M.Prim ("thunk_make", Ty.arrow (unitToInt, susp), [a])
      val made = M.Val (70, ([], susp), M.Fun ([code 60], M.Return (make (M.Var (60, [])))))
    in
      midP ("a suspension made of its code", [made], "");
      midP ("a suspension's code named elsewhere too",
            [M.Val (70, ([], susp), M.Fun ([code 60], M.Let (64, ([], Ty.int), M.App (M.Var (60, []), [M.Unit]),
                                                           M.Return (make (M.Var (60, []))))))],
            "is named elsewhere too");
      midP ("a suspension's code called and not made", [M.Funs [code 60], valR (72, Ty.int, M.App (M.Global (60, []), [M.Unit]))],
            "is named where no thunk_make makes it");
      midP ("thunk_self_update outside a function",
            [valR (71, Ty.unit, M.Prim ("thunk_self_update", Ty.arrow (Ty.int, Ty.unit), [one]))], "outside a function");
      midP ("thunk_make of a closure a function is given",
            [M.Funs [{name = 80, label = NONE, place = NONE, tyvars = [], params = [(81, unitToInt)], result = susp, body = M.Return (make (M.Var (81, [])))}]], "");
      midP ("a cast into a suspension", [valR (76, susp, M.Prim ("unsafe_cast", Ty.arrow (Ty.int, susp), [one]))], "");
      midP ("a cast of a suspension to what is none, a force forgotten",
            [made, valR (75, Ty.int, M.Prim ("unsafe_cast", Ty.arrow (susp, Ty.int), [M.Global (70, [])]))], "a force forgotten");
      midP ("a force of a suspension", [made, valR (77, Ty.int, M.Prim ("thunk_force", Ty.arrow (susp, Ty.int), [M.Global (70, [])]))], "");
      midP ("a force of what is no suspension", [valR (77, Ty.int, M.Prim ("thunk_force", Ty.arrow (Ty.int, Ty.int), [one]))],
            "which is no instance of its description")
    end

  (* ---- functors compiled once: the function used at the names of an
     application, its argument and result of its types with those names
     made what they are there; a record as one of less general slots
     (functor_view), slot by slot; and a polymorphic slot that a global is.
     The function's types name t (tn), the parameter's, and it gives back
     {x : t, id : 'a -> 'a} as it is given it *)
  fun functors () =
    let
      val tn = Ty.con (900009, "t", [])
      val ident = Ty.forall ([77], Ty.arrow (ga, ga))
      fun record x = Ty.tuple [x, ident]
      fun names ts = Ty.tuple [Ty.tuple ts, Ty.unit]
      val atInt = names [Ty.arrow (tn, Ty.int)]
      val atString = names [Ty.arrow (tn, Ty.string)]
      val idf : M.fundef =
        {name = 60, label = NONE, place = NONE, tyvars = [77], params = [(61, ga)], result = ga, body = M.Return (M.Atom (M.Var (61, [])))}
      fun f label : M.fundef =
        {name = 62, label = SOME label, place = NONE, tyvars = [], params = [(63, record tn)], result = record tn,
         body = M.Return (M.Atom (M.Var (63, [])))}
      val arg = valR (64, record Ty.int, M.Tuple [one, M.Global (60, [])])
      fun call (g, at, result) = valR (65, result, M.App (M.Global (g, at), [M.Global (64, [])]))
      fun applied (at, result) = [M.Funs [idf], M.Funs [f "functor F"], arg, call (62, at, result)]
      fun view (from, to, r) = [M.Funs [idf], valR (64, from, r), valR (65, to, M.Prim ("functor_view", Ty.arrow (from, to), [M.Global (64, [])]))]
      val intToInt = Ty.arrow (Ty.int, Ty.int)
      val made = M.Tuple [one, M.Global (60, [])]
      fun slot s = [M.Funs [idf], arg, M.Val (65, s, M.Return (M.Select (1, M.Global (64, []))))]
    in
      midP ("a functor applied", applied ([atInt], record Ty.int), "");
      midP ("a functor applied to a record of another application's types", applied ([atString], record Ty.string), "where string *");
      midP ("a functor's result taken at another type", applied ([atInt], record Ty.string), "where string *");
      midP ("a functor applied without names", applied ([], record Ty.int), "is wanted");
      midP ("a functor applied at what are no names", applied ([Ty.int], record Ty.int), "abstracts over");
      midP ("a functor's function that a global holds, applied",
            [M.Funs [idf], M.Funs [f "functor F"], valR (66, Ty.arrow (record tn, record tn), M.Atom (M.Global (62, []))), arg,
             call (66, [atInt], record Ty.int)], "");
      midP ("a function that is no functor's applied at names", [M.Funs [idf], M.Funs [f "F"], arg, call (62, [atInt], record Ty.int)],
            "abstracts over 0 variables and is given 1 types");
      midP ("a record as one of a less general slot", view (record Ty.int, Ty.tuple [Ty.int, intToInt], made), "");
      midP ("a record as one of a more general slot",
            view (Ty.tuple [Ty.int, intToInt], record Ty.int, M.Tuple [one, M.Global (60, [Ty.int])]), "the primitive functor_view of type");
      midP ("a record as one of a slot of another type", view (record Ty.int, record Ty.string, made), "the primitive functor_view of type");
      midP ("a record as one of more slots", view (record Ty.int, Ty.tuple [Ty.int, ident, Ty.int], made), "the primitive functor_view of type");
      midP ("a polymorphic slot, a global of its scheme", slot ([77], Ty.arrow (ga, ga)), "");
      midP ("a polymorphic slot, a global of one type", slot ([], intToInt), "where int -> int is wanted");
      midP ("a slot of one type, a global of a scheme",
            [valR (64, Ty.tuple [Ty.int, Ty.int], M.Tuple [one, one]), M.Val (65, ([77], ga), M.Return (M.Select (1, M.Global (64, []))))],
            "has type int where")
    end

  (* ---- the mid-proposals roadmap's M2: any, the erased type, made and
     used only by a cast and given no argument (D12 B); unreachable, of no
     argument, at two result types; and the value restriction on what the
     front ends hand over (MidLint.checkHandedOver; D9 B): each form it
     sanctions taken, a scheme over a ref's allocation, over a call of a
     function it does not sanction and over a test refused *)
  fun handed (what, q, wanted) = checked ("value restriction: " ^ what, fn () => MidLint.checkHandedOver q, wanted)
  fun erased () =
    let
      val toAny = M.Prim ("unsafe_cast", Ty.arrow (Ty.int, Ty.any), [one])
      fun anyThen (x, k) = M.Let (x, ([], Ty.any), toAny, k)
      val anySusp = Ty.con (#stamp Types.suspTycon, "susp", [Ty.any])
      fun unreachable t = M.Prim ("unreachable", Ty.arrow (Ty.unit, t), [])
    in
      midP ("any made by a cast and cast back",
            [M.Val (46, ([], Ty.int), anyThen (47, M.Return (M.Prim ("unsafe_cast", Ty.arrow (Ty.any, Ty.int), [M.Var (47, [])]))))], "");
      midP ("any made by a primitive that is no cast",
            [valR (46, Ty.any, M.Prim ("int_from_string", Ty.arrow (Ty.string, Ty.any), [M.Const (Literal.CString "1", Ty.string)]))],
            "makes a value of type any, which only a cast does");
      midP ("any taken out of a suspension that holds it",
            [M.Val (46, ([], Ty.any), anyThen (47, M.Let (48, ([], anySusp), M.Prim ("unsafe_cast", Ty.arrow (Ty.any, anySusp), [M.Var (47, [])]),
                                                          M.Return (M.Prim ("thunk_force", Ty.arrow (anySusp, Ty.any), [M.Var (48, [])])))))],
            "");
      midP ("any compared",
            [M.Val (46, ([], Ty.bool), anyThen (47, M.Return (M.Prim ("poly_eq", Ty.arrow (Ty.tuple [Ty.any, Ty.any], Ty.bool),
                                                                      [M.Var (47, []), M.Var (47, [])]))))],
            "is given a value of type any, which only a cast is");
      midP ("any put in a ref",
            [M.Val (46, ([], Ty.refTy Ty.any), anyThen (47, M.Return (M.Prim ("ref_new", Ty.arrow (Ty.any, Ty.refTy Ty.any), [M.Var (47, [])]))))],
            "");
      midP ("unit where any is wanted", [valR (46, Ty.any, M.Atom M.Unit)], "has type unit where any is wanted");
      midP ("any given an argument", [valR (46, Ty.con (#stamp Types.anyTycon, "any", [Ty.int]), toAny)],
            "gives type name any 1 arguments, of its 0");
      midP ("unreachable at int", [valR (46, Ty.int, unreachable Ty.int)], "");
      midP ("unreachable at string", [valR (46, Ty.string, unreachable Ty.string)], "");
      midP ("unreachable given an argument", [valR (46, Ty.int, M.Prim ("unreachable", Ty.arrow (Ty.int, Ty.int), [one]))],
            "given an argument");
      valueRestriction ()
    end
  and valueRestriction () =
    let
      val gb = Ty.gen 79
      val listB = Ty.list gb
      val nilB = M.Con0 (Types.nilTag (), listB)
      val susp = Ty.con (#stamp Types.suspTycon, "susp", [listB])
      fun unitTo (f, result, body) : M.fundef =
        {name = f, label = NONE, place = NONE, tyvars = [80], params = [(f + 1, Ty.unit)], result = result, body = body}
      (* code: fn ['c] (_ : unit) : 'c list = nil, a function of unit over
         a variable of its own *)
      val code = unitTo (60, Ty.list (Ty.gen 80), M.Return (M.Atom (M.Con0 (Types.nilTag (), Ty.list (Ty.gen 80)))))
      (* a Let at the scheme ['b] of type t over r, in a global of unit *)
      fun schemed (t, r) = M.Let (62, ([79], t), r, M.Return (M.Atom M.Unit))
      fun inVal e = [M.Val (70, ([], Ty.unit), e)]
      (* an open constructor's function (Translate.openFuns), each result an
         open_cast's, and one that returns its argument *)
      fun conFun (f, opened) : M.fundef =
        {name = f, label = NONE, place = NONE, tyvars = [81], params = [(f + 1, Ty.list (Ty.gen 81))], result = if opened then Ty.any else Ty.unit,
         body = if opened then M.Return (M.Prim ("open_cast", Ty.arrow (Ty.list (Ty.gen 81), Ty.any), [M.Var (f + 1, [])]))
                else M.Let (f + 2, ([], Ty.unit), M.Prim ("print", Ty.arrow (Ty.string, Ty.unit), [M.Const (Literal.CString "", Ty.string)]),
                            M.Return (M.Atom M.Unit))}
      val callB = M.App (M.Var (64, [gb]), [nilB])
      val refNew = M.Prim ("ref_new", Ty.arrow (listB, Ty.refTy listB), [nilB])
    in
      (* a cast that gives a scheme of what holds one type (audit1's M8: no
         slot of a functor's record is made so) *)
      handed ("a cast from any at a scheme",
              [M.Val (46, ([], Ty.any), M.Return (M.Prim ("unsafe_cast", Ty.arrow (Ty.list Ty.int, Ty.any), [M.Con0 (Types.nilTag (), Ty.list Ty.int)]))),
               M.Val (47, ([79], listB), M.Return (M.Prim ("unsafe_cast", Ty.arrow (Ty.any, listB), [M.Global (46, [])])))],
              "is bound to primitive unsafe_cast, which is no value");
      handed ("a call of an open constructor's function at a scheme",
              inVal (M.Fun ([conFun (64, true)], schemed (Ty.any, callB))), "");
      handed ("a call of an open constructor's global function at a scheme",
              [M.Funs [conFun (64, true)], M.Val (70, ([], Ty.unit), schemed (Ty.any, M.App (M.Global (64, [gb]), [nilB])))], "");
      handed ("a thunk_make at a scheme",
              inVal (M.Fun ([code], schemed (susp, M.Prim ("thunk_make", Ty.arrow (Ty.arrow (Ty.unit, listB), susp), [M.Var (60, [gb])])))), "");
      handed ("an unsafe_cast to a suspension at a scheme",
              inVal (schemed (susp, M.Prim ("unsafe_cast", Ty.arrow (listB, susp), [nilB]))), "");
      handed ("a call of the function of unit just before it, at its variables (M1's encoding)",
              inVal (M.Fun ([code], schemed (listB, M.App (M.Var (60, [gb]), [M.Unit])))), "");
      handed ("a value at a scheme", inVal (schemed (listB, M.Atom nilB)), "");
      handed ("a Val of a value at a scheme", [M.Val (47, ([79], listB), M.Return (M.Atom nilB))], "");
      (* refused: what no rule sanctions *)
      handed ("a ref's allocation at a scheme", inVal (schemed (Ty.refTy listB, refNew)),
              "v62, at a scheme of 1 variables, is bound to primitive ref_new, which is no value");
      handed ("a Val of a ref's allocation at a scheme", [M.Val (47, ([79], Ty.refTy listB), M.Return refNew)],
              "g47, at a scheme of 1 variables, is bound to primitive ref_new");
      handed ("a call of a function that is no open constructor's at a scheme",
              inVal (M.Fun ([conFun (64, false)], schemed (Ty.unit, callB))), "is bound to a call of v64, which is no value");
      handed ("a call of the function of unit, not just before it",
              inVal (M.Fun ([code], M.Let (63, ([], Ty.int), M.Atom one, schemed (listB, M.App (M.Var (60, [gb]), [M.Unit]))))),
              "is bound to a call of v60, which is no value");
      handed ("an unsafe_cast to what is no suspension at a scheme",
              inVal (schemed (Ty.list listB, M.Prim ("unsafe_cast", Ty.arrow (listB, Ty.list listB), [nilB]))),
              "is bound to primitive unsafe_cast");
      handed ("a Val of a test at a scheme",
              [M.Val (47, ([79], listB), M.If (M.Con0 (1, Ty.bool), M.Return (M.Atom nilB), M.Return (M.Atom nilB)))],
              "g47, at a scheme of 1 variables, is bound to a test");
      (* the rule is the boundary's alone: after another pass, not checked *)
      midP ("a ref's allocation at a scheme, after a pass", inVal (schemed (Ty.refTy listB, refNew)), "")
    end

  (* ---- the forms of Ty another front end makes (haskell98 M28, D4): a
     type variable applied to types, and a forall in a field -- each
     through Mid's text and its codec, and refused where it is ill-applied,
     each by its message *)
  fun midForms () =
    let
      val gm = Ty.gen 78
      val gb = Ty.gen 79
      val listOf = Ty.con (#stamp Types.listTycon, "list", [])          (* list, given no argument *)
      val idTy = Ty.forall ([79], Ty.arrow (gb, gb))                    (* forall 'b. 'b -> 'b *)
      val dict = Ty.tuple [idTy]
      fun ident f : M.fundef =
        {name = f, label = NONE, place = NONE, tyvars = [77], params = [(f + 1, ga)], result = ga, body = M.Return (M.Atom (M.Var (f + 1, [])))}
      (* over a type variable applied: fn ['m 'a] (x : 'a 'm) : 'a 'm *)
      val over : M.fundef =
        {name = 63, label = NONE, place = NONE, tyvars = [78, 77], params = [(64, Ty.app (gm, [ga]))], result = Ty.app (gm, [ga]),
         body = M.Return (M.Atom (M.Var (64, [])))}
      (* a dictionary of the identity, its method taken at a scheme and used
         at int; the function over 'm at list *)
      val dictP = [M.Funs [ident 51], valR (60, dict, M.Tuple [M.Global (51, [])]),
                   M.Val (61, ([], Ty.int),
                          M.Let (62, ([80], Ty.arrow (Ty.gen 80, Ty.gen 80)), M.Select (0, M.Global (60, [])),
                                 M.Return (M.App (M.Var (62, [Ty.int]), [one]))))]
      val nilInt = M.Con0 (Types.nilTag (), Ty.list Ty.int)
      val overP = [M.Funs [over], valR (66, Ty.list Ty.int, M.App (M.Global (63, [listOf, Ty.int]), [nilInt]))]
      fun fn1 (f, tyvars, ps, result) : M.fundef =
        {name = f, label = NONE, place = NONE, tyvars = tyvars, params = ps, result = result, body = M.Return (M.Atom (M.Var (#1 (hd ps), [])))}
      (* a function through MidCodec and back, each name a number *)
      fun codec (f : M.fundef) : M.fundef =
        let
          val w = Pickle.writer ()
          fun n x = Pickle.nat (w, x)
          val () = MidCodec.write (w, {stamp = n, tycon = n, tvar = n, file = fn _ => (), offset = fn n => Pickle.nat (w, n), position = fn _ => ()}) f
          val r = Pickle.reader (Pickle.contents w)
          fun rn () = Pickle.rnat r
        in MidCodec.read (r, {stamp = rn, tycon = rn, tvar = rn, file = fn () => "", offset = rn, local' = fn i => 1000 + i}) end
      fun sameThrough (what, f) =
        report ("forms: " ^ what ^ " through the codec", MidText.show [M.Funs [codec f]] = MidText.show [M.Funs [f]],
                MidText.show [M.Funs [codec f]])
    in
      midP ("a polymorphic field, made of a function at no types and taken at a scheme", dictP, "");
      midP ("a type variable applied, at a type name given no argument", overP, "");
      checked ("forms: a polymorphic field and a type variable applied through Mid's text",
               fn () => MidText.roundTrip (dictP @ overP), "");
      sameThrough ("a type variable applied", over);
      sameThrough ("a polymorphic field", fn1 (70, [], [(71, dict)], dict));
      report ("forms: a forall is the same type as one that binds other names",
              Ty.equal (idTy, Ty.forall ([81], Ty.arrow (Ty.gen 81, Ty.gen 81)))
              andalso not (Ty.equal (idTy, Ty.forall ([81], Ty.arrow (Ty.gen 81, gb)))), Ty.toString idTy);
      (* a type shared at every level, 2^40 nodes as a tree *)
      (let
         fun shared (0, t) = t
           | shared (n, t) = shared (n - 1, Ty.tuple [t, t])
         fun under (v, t) = Ty.forall ([v], shared (40, Ty.arrow (Ty.gen v, t)))
       in
         report ("forms: two foralls over a type shared at every level, the same",
                 Ty.equal (under (81, Ty.int), under (82, Ty.int)), "found different");
         report ("forms: two foralls over a type shared at every level, not the same",
                 not (Ty.equal (under (81, Ty.int), under (82, Ty.string))), "found the same")
       end);
      (let
         fun under (v, t) = Ty.forall ([v], Ty.arrow (Ty.gen v, t))
         val open' = under (81, Ty.gen 78)
       in
         report ("forms: a variable beside a forall's own, made a type",
                 case Ty.match (open', under (82, Ty.int)) of
                   SOME s => (case IntMap.find (s, 78) of SOME t => Ty.equal (t, Ty.int) | NONE => false)
                 | NONE => false, "not matched");
         report ("forms: a variable beside a forall's own, made no variable that the forall binds",
                 not (isSome (Ty.match (open', under (82, Ty.gen 82)))), "matched");
         (* a type found right where a forall's variable is not in scope is
            looked at again where it is *)
         midP ("a forall that binds a variable in scope, in a type met before where it was not",
               [M.Funs [ident 51, fn1 (90, [], [(91, under (81, Ty.int))], under (81, Ty.int))],
                M.Funs [fn1 (92, [81], [(93, Ty.gen 81), (94, under (81, Ty.int))], Ty.gen 81)]],
               "has a forall that binds 'a81 again")
       end);
      report ("forms: a type variable applied, given a type name, is the type name given more",
              Ty.equal (Ty.subst (IntMap.insert (IntMap.empty, 78, listOf)) (Ty.app (gm, [Ty.int])), Ty.list Ty.int), "");
      midP ("a forall where a value's type is wanted", [M.Funs [ident 51], valR (67, idTy, M.Atom (M.Global (51, [])))],
            "is polymorphic");
      midP ("a polymorphic field bound where a value's type is wanted",
            [M.Funs [ident 51], valR (60, dict, M.Tuple [M.Global (51, [])]),
             M.Val (68, ([], Ty.int), M.Let (69, ([], Ty.arrow (Ty.int, Ty.int)), M.Select (0, M.Global (60, [])),
                                             M.Return (M.App (M.Var (69, []), [one]))))],
            "where int -> int is wanted");
      midP ("a polymorphic variable at no types given where a value is wanted",
            [M.Funs [ident 51], valR (67, Ty.arrow (Ty.int, Ty.int), M.Atom (M.Global (51, [])))],
            "abstracts over 1 variables and is given 0 types");
      midP ("a forall in a field that binds a variable in scope",
            [M.Funs [fn1 (72, [77], [(73, Ty.tuple [Ty.forall ([77], Ty.arrow (ga, ga))])], Ty.tuple [Ty.forall ([77], Ty.arrow (ga, ga))])]],
            "binds 'a77 again");
      midP ("a type variable applied to two numbers of types",
            [M.Funs [fn1 (74, [78, 77], [(75, Ty.app (gm, [ga])), (76, Ty.app (gm, [ga, ga]))], Ty.app (gm, [ga]))]],
            "applies 'a78 to 2 types, and elsewhere to 1");
      midP ("a type variable applied where a value's type is wanted unapplied",
            [M.Funs [fn1 (74, [78, 77], [(75, Ty.app (gm, [ga])), (76, gm)], Ty.app (gm, [ga]))]],
            "applies 'a78 to 0 types, and elsewhere to 1");
      midP ("an application of what is no type variable", [valR (67, Ty.app (Ty.tuple [], [Ty.int]), M.Atom M.Unit)],
            "applies what is no type variable");
      midP ("a type name given fewer arguments where a value's type is wanted", [valR (67, listOf, M.Atom nilInt)],
            "gives type name list 0 arguments, of its 1");
      midP ("a type name given more arguments than it has parameters",
            [M.Funs [over], valR (66, Ty.list Ty.int, M.App (M.Global (63, [Ty.con (#stamp Types.listTycon, "list", [Ty.int, Ty.int]), Ty.int]), [nilInt]))],
            "gives type name list 2 arguments, of its 1");
      (* the arrow as a type name (ruling 60): a type variable applied at it
         given one type, the function type given both *)
      midP ("a type variable applied, at the arrow given one type",
            [M.Funs [ident 51], M.Funs [over],
             valR (66, Ty.arrow (Ty.int, Ty.int), M.App (M.Global (63, [Ty.arrowName [Ty.int], Ty.int]), [M.Global (51, [Ty.int])]))],
            "");
      midP ("the arrow given one type where a value's type is wanted", [valR (67, Ty.arrowName [Ty.int], M.Atom M.Unit)],
            "gives type name (->) 1 arguments, of its 2");
      report ("forms: the arrow given both is the function type",
              Ty.equal (Ty.arrowName [Ty.int, Ty.string], Ty.arrow (Ty.int, Ty.string))
              andalso Ty.equal (Ty.subst (IntMap.insert (IntMap.empty, 78, Ty.arrowName [Ty.int])) (Ty.app (gm, [Ty.string])),
                                Ty.arrow (Ty.int, Ty.string))
              andalso Ty.equal (Ty.subst (IntMap.insert (IntMap.empty, 78, Ty.arrowName [])) (Ty.app (gm, [Ty.int, Ty.string])),
                                Ty.arrow (Ty.int, Ty.string)), "");
      report ("forms: a type variable applied matches a function type at the arrow given those before",
              case Ty.match (Ty.app (gm, [ga]), Ty.arrow (Ty.int, Ty.string)) of
                SOME m => (case (IntMap.find (m, 78), IntMap.find (m, 77)) of
                             (SOME t, SOME u) => Ty.equal (t, Ty.arrowName [Ty.int]) andalso Ty.equal (u, Ty.string)
                           | _ => false)
              | NONE => false, "");
      sameThrough ("the arrow given one type",
                   {name = 84, label = NONE, place = NONE, tyvars = [], params = [(85, Ty.arrow (Ty.int, Ty.int))], result = Ty.arrow (Ty.int, Ty.int),
                    body = M.Return (M.App (M.Global (63, [Ty.arrowName [Ty.int], Ty.int]), [M.Var (85, [])]))});
      (* the lazy arrow (ruling 65): given both, `a susp -> b` *)
      midP ("the lazy arrow given one type where a value's type is wanted", [valR (67, Ty.lazyArrowName [Ty.int], M.Atom M.Unit)],
            "gives type name (~>) 1 arguments, of its 2");
      report ("forms: the lazy arrow given both is the function type of a suspension",
              Ty.equal (Ty.lazyArrowName [Ty.int, Ty.string], Ty.arrow (Ty.con (#stamp Types.suspTycon, "susp", [Ty.int]), Ty.string))
              andalso Ty.equal (Ty.subst (IntMap.insert (IntMap.empty, 78, Ty.lazyArrowName [Ty.int])) (Ty.app (gm, [Ty.string])),
                                Ty.arrow (Ty.con (#stamp Types.suspTycon, "susp", [Ty.int]), Ty.string)), "");
      report ("forms: a type variable applied matches a function of a suspension at the lazy arrow",
              case Ty.match (Ty.app (gm, [ga]), Ty.arrow (Ty.con (#stamp Types.suspTycon, "susp", [Ty.int]), Ty.string)) of
                SOME m => (case IntMap.find (m, 78) of SOME t => Ty.equal (t, Ty.lazyArrowName [Ty.int]) | NONE => false)
              | NONE => false, "");
      sameThrough ("the lazy arrow given one type",
                   {name = 86, label = NONE, place = NONE, tyvars = [], params = [(87, Ty.arrow (Ty.con (#stamp Types.suspTycon, "susp", [Ty.int]), Ty.int))],
                    result = Ty.arrow (Ty.con (#stamp Types.suspTycon, "susp", [Ty.int]), Ty.int),
                    body = M.Return (M.App (M.Global (63, [Ty.lazyArrowName [Ty.int], Ty.int]), [M.Var (87, [])]))});
      checked ("forms: the arrow as a type name through Mid's text",
               fn () => MidText.roundTrip [M.Funs [ident 51], M.Funs [over],
                                           valR (66, Ty.arrow (Ty.int, Ty.int),
                                                 M.App (M.Global (63, [Ty.arrowName [Ty.int], Ty.int]), [M.Global (51, [Ty.int])]))], "");
      (* rank-N types (D37 (b) of the haskell2010 roadmap): a parameter of
         the identity's type, used at int, and given the identity at no
         types; a use of the parameter at another number of types is
         refused. Mid is impredicative (D1 of the mid-proposals roadmap): a
         use may be given a type with a forall in it, and so may a type
         name; a forall nested in one that binds the same variable is
         refused, and a substitution under a forall renames its variables
         where a forall it puts there binds one (Ty.under) *)
      let
        fun both (body : M.exp) : M.fundef =
          {name = 88, label = NONE, place = NONE, tyvars = [], params = [(89, idTy)], result = Ty.int, body = body}
        val atInt = M.Return (M.App (M.Var (89, [Ty.int]), [one]))
        fun call g = valR (90, Ty.int, M.App (M.Global (88, []), [g]))
        (* forall 'b. 'b -> (forall 'b. 'b -> 'b), by hand and by a
           substitution of the identity's type for 'a in forall 'b. 'b -> 'a *)
        val again = Ty.forall ([79], Ty.arrow (gb, idTy))
        val substituted = Ty.subst (IntMap.insert (IntMap.empty, 77, idTy)) (Ty.forall ([79], Ty.arrow (gb, ga)))
      in
        midP ("a parameter of a forall's type, used at its types and given a function at no types",
              [M.Funs [ident 51], M.Funs [both atInt], call (M.Global (51, []))], "");
        checked ("forms: a parameter of a forall's type through Mid's text",
                 fn () => MidText.roundTrip [M.Funs [ident 51], M.Funs [both atInt], call (M.Global (51, []))], "");
        sameThrough ("a parameter and a result of a forall's type", fn1 (91, [], [(92, idTy)], idTy));
        midP ("a parameter of a forall's type used at two types where it binds one",
              [M.Funs [both (M.Return (M.App (M.Var (89, [Ty.int, Ty.int]), [one])))]],
              "abstracts over 1 variables and is given 2 types");
        midP ("a use given a type with a forall in it: the identity at the identity's type",
              [M.Funs [ident 51],
               M.Val (94, ([], Ty.int), M.Let (95, ([], idTy), M.App (M.Global (51, [idTy]), [M.Global (51, [])]),
                                               M.Return (M.App (M.Var (95, [Ty.int]), [one]))))], "");
        midP ("a type name given a type with a forall in a field of it",
              [valR (93, Ty.list (Ty.tuple [idTy, Ty.int]), M.Atom (M.Con0 (Types.nilTag (), Ty.list (Ty.tuple [idTy, Ty.int]))))],
              "");
        checked ("forms: a type name given a type with a forall in it through Mid's text",
                 fn () => MidText.roundTrip [valR (93, Ty.list (Ty.tuple [idTy, Ty.int]),
                                                   M.Atom (M.Con0 (Types.nilTag (), Ty.list (Ty.tuple [idTy, Ty.int]))))], "");
        midP ("a forall nested in one that binds the same variable", [M.Funs [fn1 (96, [], [(97, again)], again)]],
              "binds 'a79 again");
        report ("forms: a substitution under a forall renames a variable a forall it puts there binds",
                Ty.equal (substituted, Ty.forall ([81], Ty.arrow (Ty.gen 81, idTy)))
                andalso (case Ty.view substituted of Ty.Forall ([v], _) => v <> 79 | _ => false),
                Ty.toString substituted);
        midP ("a parameter and a result of a forall a substitution put under one that binds its variable",
              [M.Funs [fn1 (98, [], [(99, substituted)], substituted)]], "")
      end
    end

  (* ---- MidText's reader (the haskell98 roadmap's M7): a type takes the
     arguments its declaration says, an abstract type's too *)
  fun textP (what, text, wanted) =
    (ignore (MidText.parse text); report ("mid text: " ^ what, wanted = "", "accepted"))
    handle MidText.Syntax m => report ("mid text: " ^ what, wanted <> "" andalso String.isSubstring wanted m, "refused: " ^ m)
  fun textRules () =
    (textP ("an abstract type at its arity", "(abstract box 1)\n(val g1 : int box box (return (prim unsafe_cast 1 : int -> int box box)))", "");
     textP ("the arrow given one type where a value's type is wanted", "(val g1 : int (->) (return (prim unsafe_cast 1 : int -> int (->))))",
            "the type (->) takes 2 arguments, not 1");
     textP ("the arrow given both, the function type", "(val g1 : (int, int) (->) (return (prim unsafe_cast 1 : int -> int -> int)))", "");
     textP ("the lazy arrow given one type where a value's type is wanted", "(val g1 : int (~>) (return (prim unsafe_cast 1 : int -> int (~>))))",
            "the type (~>) takes 2 arguments, not 1");
     textP ("the lazy arrow given both, the function type of a suspension",
            "(val g1 : (int, int) (~>) (return (prim unsafe_cast 1 : int -> int susp -> int)))", "");
     textP ("an abstract type given two arguments for one",
            "(abstract box 1)\n(val g1 : (int, int) box (return (prim unsafe_cast 1 : int -> (int, int) box)))",
            "the type box takes 1 argument, not 2");
     textP ("a datatype given none for one", "(datatype pair ('a) (0 \"P\" : 'a * 'a))\n(val g1 : pair (return (con0 0 : pair)))",
            "the type pair takes 1 argument, not 0");
     textP ("a built-in type given an argument it does not take", "(val g1 : int int (return 1))",
            "the type int takes 0 arguments, not 1");
     textP ("a tag past every int", "(datatype t () (0 \"A\"))\n(val g1 : t (return (con0 99999999999999999999 : t)))",
            "expected a number that an int holds, not 99999999999999999999");
     textP ("a tag that is no whole number", "(datatype t () (0 \"A\"))\n(val g1 : t (return (con0 0.5 : t)))",
            "expected a number that an int holds, not 0.5");
     textP ("an abstract type of a number of arguments below 0", "(abstract box ~5)\n(val g1 : int (return 1))", "the type box takes no ~5 arguments");
     textP ("an abstract type of more arguments than an int holds", "(abstract box 99999999999999999999)\n(val g1 : int (return 1))",
            "the type box takes no 99999999999999999999 arguments");
     textP ("a gap in a string, before its end", "(val g1 : string (return \"one\\  \n \\\"))\n(val g2 : string (return \"two\"))", "");
     (* what the functors' code sees an open constructor's object as is
        built in, so that a dump with it is read back *)
     let
       val text = "(abstract d 0)\n(funs\n  (fn g1 ((v1 : any * any)) : d\n    (let (v2 : flat2) (con 0 v1 : flat2)\n"
                  ^ "    (return (prim open_cast v2 : flat2 -> d)))))"
       val q = MidText.parse text
     in
       report ("mid text: an open constructor's object, written as it was read", MidText.show q = text, MidText.show q);
       midP ("an open constructor's object, read", q, "")
     end)

  (* ---- Mid's Case (haskell98 M29, D8): a test of a datatype's value's
     tag, through Mid's text and its codec, and refused where it breaks a
     rule, each by its message *)
  fun midCases () =
    let
      val intList = Ty.list Ty.int
      val nilTag = Types.nilTag ()
      val consTag = Types.consTag ()
      (* fn (x : int list) : int, by x's tag *)
      fun byTag (arms, d) : M.fundef =
        {name = 90, label = NONE, place = NONE, tyvars = [], params = [(91, intList)], result = Ty.int,
         body = M.Case (M.Var (91, []), arms, d)}
      (* fn (x : int) : int, by x's value *)
      fun byValue (arms, d) : M.fundef =
        {name = 90, label = NONE, place = NONE, tyvars = [], params = [(91, Ty.int)], result = Ty.int,
         body = M.Case (M.Var (91, []), arms, d)}
      (* fn (x : word) : int, by x's value (big-adts F3) *)
      fun byWord (arms, d) : M.fundef =
        {name = 90, label = NONE, place = NONE, tyvars = [], params = [(91, Ty.con (#stamp Types.wordTycon, "word", []))], result = Ty.int,
         body = M.Case (M.Var (91, []), arms, d)}
      val zero = M.Return (M.Atom (M.Const (Literal.CInt (IntInf.fromInt 0), Ty.int)))
      val oneRet = M.Return (M.Atom one)
      fun fnP f = [M.Funs [f]]
      fun codec (f : M.fundef) : M.fundef =
        let
          val w = Pickle.writer ()
          fun n x = Pickle.nat (w, x)
          val () = MidCodec.write (w, {stamp = n, tycon = n, tvar = n, file = fn _ => (), offset = fn n => Pickle.nat (w, n), position = fn _ => ()}) f
          val r = Pickle.reader (Pickle.contents w)
          fun rn () = Pickle.rnat r
        in MidCodec.read (r, {stamp = rn, tycon = rn, tvar = rn, file = fn () => "", offset = rn, local' = fn i => 1000 + i}) end
      val both = byTag ([(nilTag, zero), (consTag, oneRet)], NONE)
      val withDefault = byTag ([(consTag, oneRet)], SOME zero)
    in
      midP ("a case of every tag, no default", fnP both, "");
      midP ("a case of one tag and a default", fnP withDefault, "");
      checked ("cases: a case through Mid's text", fn () => MidText.roundTrip (fnP both @ [M.Funs [{name = 92, label = NONE, place = NONE, tyvars = [], params = [(93, intList)], result = Ty.int, body = M.Case (M.Var (93, []), [(consTag, oneRet)], SOME zero)}]]), "");
      (* where a function is declared: in Mid's text where that says
         positions, and nowhere else, and in a unit's file *)
      let
        val {name, label, tyvars, params, result, body, ...} = both
        val placed : M.fundef = {name = name, label = label, place = SOME {file = "a.sml", start = 3, stop = 9}, tyvars = tyvars,
                                 params = params, result = result, body = body}
      in
        checked ("places: a function's through Mid's text", fn () => MidText.roundTrip [M.Funs [placed]], "");
        report ("places: a function's in no dump", MidText.show [M.Funs [placed]] = MidText.show [M.Funs [both]], MidText.show [M.Funs [placed]]);
        report ("places: a function's through the codec", #place (codec placed) = SOME {file = "", start = 3, stop = 9}, "")
      end;
      report ("cases: a case through the codec", MidText.show [M.Funs [codec both]] = MidText.show [M.Funs [both]],
              MidText.show [M.Funs [codec both]]);
      report ("cases: a case and its default through the codec",
              MidText.show [M.Funs [codec withDefault]] = MidText.show [M.Funs [withDefault]], MidText.show [M.Funs [codec withDefault]]);
      midP ("a case of what is no datatype, int or char",
            [M.Funs [{name = 90, label = NONE, place = NONE, tyvars = [], params = [(91, Ty.string)], result = Ty.int,
                      body = M.Case (M.Var (91, []), [(0, zero)], SOME oneRet)}]], "a case of what has type string");
      (* of an int's value (big-adts M9): each arm a value, once, and a
         default *)
      midP ("a case of an int's values and a default", fnP (byValue ([(0, zero), (7, oneRet)], SOME zero)), "");
      midP ("a case with two arms of an int's value", fnP (byValue ([(7, zero), (7, oneRet)], SOME zero)), "two arms of 7");
      midP ("a case of an int's values with no default", fnP (byValue ([(0, zero), (7, oneRet)], NONE)), "with no default");
      (* an int's values below 0, and a word's (big-adts F3): a Case's keys
         are signed, through Mid's text and the codec (zigzag, the ends of
         the keys a Case holds on every host), and a word's are not below 0 *)
      midP ("a case of an int's values below 0", fnP (byValue ([(~1073741824, zero), (~1, oneRet)], SOME zero)), "");
      checked ("cases: an int's values below 0 through Mid's text",
               fn () => MidText.roundTrip (fnP (byValue ([(~1073741824, zero), (~1, oneRet), (5, zero), (1073741823, oneRet)], SOME oneRet))), "");
      report ("cases: an int's values below 0 through the codec",
              MidText.show [M.Funs [codec (byValue ([(~1073741824, zero), (~1, oneRet), (5, zero), (1073741823, oneRet)], SOME oneRet))]]
              = MidText.show [M.Funs [byValue ([(~1073741824, zero), (~1, oneRet), (5, zero), (1073741823, oneRet)], SOME oneRet)]],
              MidText.show [M.Funs [codec (byValue ([(~1073741824, zero), (~1, oneRet), (5, zero), (1073741823, oneRet)], SOME oneRet))]]);
      midP ("a case of a word's values and a default", fnP (byWord ([(0, zero), (1073741823, oneRet)], SOME zero)), "");
      midP ("a case of a word with an arm below 0", fnP (byWord ([(~1, zero), (7, oneRet)], SOME zero)), "an arm of ~1, which no word is");
      midP ("a case with two arms of a word's value", fnP (byWord ([(7, zero), (7, oneRet)], SOME zero)), "two arms of 7");
      midP ("a case with an arm of a tag its datatype has not", fnP (byTag ([(7, zero)], SOME oneRet)), "an arm of tag 7");
      midP ("a case with two arms of a tag", fnP (byTag ([(consTag, zero), (consTag, oneRet)], SOME zero)), "two arms of tag");
      midP ("a case with no default and no arm of a tag", fnP (byTag ([(consTag, oneRet)], NONE)),
            "with no default has no arm of every tag");
      midP ("a case whose arm has another type than wanted",
            fnP (byTag ([(consTag, M.Return (M.Atom (M.Const (Literal.CString "x", Ty.string))))], SOME zero)),
            "has type string where int is wanted");
      bigCases ()
    end

  (* the same of a datatype of 40 constructors, whose arms MidLint counts
     in a table (big-adts, M8) *)
  and bigCases () =
    let
      val zero = M.Return (M.Atom (M.Const (Literal.CInt (IntInf.fromInt 0), Ty.int)))
      fun byTag (tags, d) =
        [M.Funs [{name = 94, label = NONE, place = NONE, tyvars = [], params = [(95, bigTy)], result = Ty.int,
                  body = M.Case (M.Var (95, []), List.map (fn t => (t, zero)) tags, d)}]]
      val upTo = List.tabulate
    in
      midP ("a case of every tag of 40, no default", byTag (upTo (40, fn t => 39 - t), NONE), "");
      midP ("a case of 10 tags of 40 and a default", byTag (upTo (10, fn t => t), SOME zero), "");
      midP ("a case of 40 with an arm of a tag it has not", byTag (upTo (10, fn t => t) @ [40], SOME zero), "an arm of tag 40");
      midP ("a case of 40 with two arms of a tag", byTag (upTo (10, fn t => t) @ [3], SOME zero), "two arms of tag 3");
      midP ("a case of 40 with no default and no arm of a tag", byTag (upTo (39, fn t => t), NONE),
            "with no default has no arm of every tag");
      midP ("a case of 40 with no default, every tag but one, one twice", byTag (upTo (39, fn t => t) @ [0], NONE),
            "two arms of tag 0")
    end

  (* ---- the levels (M3): a check runs from its level up; one that is
     always on says so, and how to turn it off; one at a boundary, found
     below level 2, how to find the pass *)
  fun atLevel (given, key, level, wanted) =
    let
      val saved = !Pass.lintGiven
      val () = Pass.lintGiven := given
      val what = "levels: a check of level " ^ Int.toString level ^ " at "
                 ^ (case given of SOME n => if n < 0 then "off" else Int.toString n | NONE => "the default")
      val result = (Pass.checkAt (key, level) (fn () => Error.bug "a breach") (); NONE) handle Error.Bug m => SOME m
    in
      Pass.lintGiven := saved;
      case (result, wanted) of
        (NONE, NONE) => report (what, true, "")
      | (SOME m, SOME w) => report (what, String.isSubstring w m, "refused otherwise: " ^ m)
      | (NONE, SOME _) => report (what, false, "not run")
      | (SOME m, NONE) => report (what, false, "run: " ^ m)
    end
  fun levels () =
    (atLevel (SOME 0, "always", 0, SOME "--lint=off turns the check off");
     atLevel (SOME Pass.off, "always", 0, NONE);
     atLevel (SOME 0, "boundary", 1, NONE);
     atLevel (SOME 1, "boundary", 1, SOME "--lint=2 names the pass");
     atLevel (SOME 1, "pass", 2, NONE);
     atLevel (SOME 2, "pass", 2, SOME "lint after pass: ");
     atLevel (SOME 2, "deep", 3, NONE);
     atLevel (SOME 3, "deep", 3, SOME "lint after deep: ");
     report ("levels: what --lint= and RUNE_LINT say",
             List.map Pass.levelOf ["", "off", "0", "1", "2", "3", "yes"]
             = [NONE, SOME Pass.off, SOME 0, SOME 1, SOME 2, SOME 3, SOME 2], "levelOf"))

  (* ---- a part checked in a context (MidLint.checkIn, simplify-def; M3):
     the globals of the context are named and set, others are not *)
  fun parts () =
    let
      val ctx = MidLint.context [M.Val (31, ([], Ty.int), M.Return (M.Atom one))]
      fun part (what, p, wanted) = checked ("checkIn: " ^ what, fn () => MidLint.checkIn ctx p, wanted)
    in
      part ("a global of the context named", [M.Val (32, ([], Ty.int), M.Return (M.Atom (M.Global (31, []))))], "");
      part ("a global of the context set",
            [M.Do ([], M.Let (33, ([], Ty.unit), M.SetGlobal (31, one), M.Return (M.Atom M.Unit)))], "");
      part ("a global of no context named", [M.Val (32, ([], Ty.int), M.Return (M.Atom (M.Global (39, []))))],
            "global g39 is not defined");
      part ("a global of the context at another type", [M.Val (32, ([], Ty.unit), M.Return (M.Atom (M.Global (31, []))))],
            "where unit is wanted")
    end

  (* ---- a unit's code read back (Pipeline.codeRoundTrip, code-rt; M3) *)
  fun opcode n =
    let fun go i = if i >= Vector.length Opcodes.names then raise Fail ("no opcode " ^ n)
                   else if Vector.sub (Opcodes.names, i) = n then i else go (i + 1)
    in go 0 end
  fun unitOf (nlocals, items) : Link.unitCode =
    {code = {consts = [], nglobals = 0, funcs = [{id = 0, nlocals = nlocals, code = items, name = "<toplevel>", meta = NONE}],
             files = [], inlines = [], nlabels = 0, globalReps = [], expects = Code.expectsNothing},
     identity = "lint-rules", provenance = NONE, globals = [], imports = [], exports = []}
  val ret = [Code.Op (opcode "UNIT", []), Code.Op (opcode "RET", [])]
  fun bytesOf u = String.concat (UnitFile.chunks (Opcodes.fingerprint, u))
  fun codes () =
    let
      val u = unitOf (0, ret)
      fun back (what, bytes, wanted) =
        checked ("code-rt: " ^ what, fn () => Pipeline.codeRoundTrip (Opcodes.fingerprint, bytes) u, wanted)
    in
      back ("a unit's own bytes", bytesOf u, "");
      back ("bytes of a unit of another number of locals", bytesOf (unitOf (1, ret)), "another number of locals");
      back ("bytes of a unit of other code", bytesOf (unitOf (0, Code.Op (opcode "UNIT", []) :: ret)), "other code");
      back ("bytes that are no unit", "not a unit", "UnitFile.read")
    end

  structure R = RegCodes

  (* ---- register code in the form Regs makes it (Op, Ops where an operand
     is a label) and in that of a unit read back (Ops of all, UnitFile): the
     check says the same of both. Two options, each NONE or SOME on the ways
     into its label, whose tags are compared: where they are equal a test of
     the one's is a test of the other's, and the other is taken apart. The
     link of units from the cache refused that (XInclude.applyLangFixup), as
     only an Op of CONTAG had the values numbered; it refuses still a tag that
     no way gives, and a value taken apart that nothing compared *)
  fun tagsCompared () =
    let
      val immEq = case Prims.find "imm_eq" of SOME (i, _) => i | NONE => raise Fail "no imm_eq"
      fun op' (opc, args) = Code.Op (opc, args)
      fun ops (opc, args) = Code.Ops (opc, args)
      val (I, L) = (Code.I, Code.L)
      (* register d, SOME k where r0 says so and else NONE; at label l + 2 *)
      fun option (d, k, l) =
        [ops (R.JUMPIFNOT, [I 0, L (l + 1)]), Code.Lab l, op' (R.INT, [1, k]), op' (R.CON, [d, 1, 1]), ops (R.JUMP, [L (l + 2)]),
         Code.Lab (l + 1), op' (R.CON0, [d, 0]), Code.Lab (l + 2)]
      val compared =
        [op' (R.CONTAG, [4, 2]), op' (R.CONTAG, [5, 3]), op' (R.PRIM, [immEq, 6, 4, 5]), ops (R.JUMPIFNOT, [I 6, L 8]), Code.Lab 7]
      (* r2 tested for tag 1, and r3 taken apart as of tag t *)
      fun code (between, t) =
        [Code.Lab 0] @ option (2, 7, 1) @ option (3, 8, 4) @ between
        @ [ops (R.JUMPIFNOTTAG, [I 2, L 8, I 1]), Code.Lab 9, op' (R.DECON, [1, 2, 1]), op' (R.DECON, [1, 3, t]), op' (R.RET, [1]),
           Code.Lab 8, op' (R.INT, [1, 0]), op' (R.RET, [1])]
      fun readBack items = List.map (fn Code.Op (opc, args) => ops (opc, List.map I args) | it => it) items
      fun program items : Code.program =
        {consts = [], nglobals = 0, files = [], inlines = [], nlabels = 10, globalReps = [], expects = Code.expectsNothing,
         funcs = [{id = 0, nlocals = 8, code = items, name = "f",
                   meta = SOME {arity = 1, reps = List.map Low.repCode [RCon0, RInt, RCon, RCon, RInt, RInt, RCon0, RAny], blocks = [],
                                loops = [], result = Low.repCode RInt, captures = []}}]}
      fun says (what, items, wanted) =
        List.app (fn (form, items) =>
                     let
                       val {messages, ...} = RegVerify.verify ("linked", program items)
                       val said = String.concatWith "; " messages
                     in
                       report ("tags compared, " ^ what ^ ", " ^ form,
                               if wanted = "" then null messages else List.length messages = 1 andalso String.isSubstring wanted said,
                               if null messages then "accepted" else said)
                     end)
                 [("as compiled", items), ("as read back", readBack items)]
    in
      says ("equal, and the other taken apart", code (compared, 1), "");
      says ("equal, and the other taken apart as of a tag no way gives", code (compared, 0), "DECON of tag 0 where a test says 1");
      says ("not at all, and the other taken apart", code ([], 1), "DECON of tag 1 where the ways here say 0 or 1")
    end

  (* ---- a unit's basis written again (UnitBasis.sameAgain, basis-rt): what it
     loads as is what it was, and a byte of it another is refused *)
  fun bases () =
    let
      val text = "signature S = sig type t val x : t end\n"
                 ^ "functor F (X : S) = struct datatype d = D of X.t val y = D X.x end\n"
                 ^ "structure A = F (struct type t = int * int val x = (1, 2) end)\n"
      val () = UnitBasis.startSession ()
      val () = (Pass.whole := false; CompilerSettings.target := "registers")
      val file = Source.fromString ("basis-rt.sml", text)
      val () = Source.register file
      val (ds, fx) = Parser.parseTokensWith (Lexer.tokenize file, Fixity.initial)
      val env = ref Env.initial
      val start = UnitBasis.begin (!env, Fixity.initial)
      val () = Elaborate.elabTop (env, ds)
      val () = Elaborate.finish ()
      val {exported, loaded, ...} =
        Pipeline.unitThrough {start = start, name = "basis-rt.sml", file = "basis-rt.sml", text = fn () => text,
                              mode = Source.Ascii, decs = ds, delta = !Elaborate.lastDelta, fixity = fx, used = [], fresh = false}
      val pickle = #pickle exported
      val at = String.size pickle - 2
      val changed = String.substring (pickle, 0, at) ^ str (chr ((ord (String.sub (pickle, at)) + 1) mod 256))
                    ^ String.extract (pickle, at + 1, NONE)
      val check = UnitBasis.sameAgain ({start = start, name = "basis-rt.sml", file = "basis-rt.sml", mode = Source.Ascii}, loaded)
    in
      checked ("basis-rt: a unit's own bytes", fn () => check pickle, "");
      checked ("basis-rt: another byte", fn () => check changed, "written again from what it loads as differs")
    end

  (* ---- LowLint's rules that no fault after lower reaches (M4;
     the jobs faults/lower:KIND): each refused on Low made by hand. funcR: a function
     with these parameters, variables, captured values, blocks and
     representations (the rest any) *)
  fun funcR (id, params, nvars, ncaptured, blocks, reps) : func =
    {id = id, name = "f" ^ Int.toString id, params = params, ncaptured = ncaptured, nvars = nvars, blocks = blocks, pos = NONE,
     reps = Vector.tabulate (nvars, fn x => case List.find (fn (y, _) => y = x) reps of SOME (_, r) => r | NONE => RAny),
     result = RAny, captures = List.tabulate (ncaptured, fn _ => RAny)}
  fun lowP (what, q, wanted) = checked ("low: " ^ what, fn () => LowLint.check q, wanted)
  val c1 = Const (Literal.CInt (IntInf.fromInt 1))
  fun top0 instrs = func (0, [block (0, Def (1, Unit) :: instrs, Return 1)])
  fun lowRules () =
    let
      val saved = !Pass.whole
    in
      low ("a variable past the function's", [block (0, [Def (12, Unit)], Return 12)], "is no variable of it");
      low ("a block twice", [block (0, [Def (1, Unit)], Goto (1, [])), block (1, [], Return 1), block (1, [], Return 1)], "block b1 twice");
      low ("a handler of no parameter", [block (0, [Def (1, Unit), Push 2, Pop], Goto (1, [])), block (1, [], Return 1), block (2, [], Return 1)],
           "has other than one parameter");
      low ("a tail call with a handler pushed", [block (0, [Def (1, Unit), Push 1], TailCall (1, 1)), blockP (1, [2], [], Return 2)],
           "a tail call with a handler pushed");
      low ("a jump back with another number of handlers",
           [block (0, [Def (1, Unit)], Goto (1, [])), block (1, [Push 3], Goto (2, [])), block (2, [], Goto (1, [])),
            blockP (3, [4], [], Return 4)], "handlers where it has");
      (* a closure of a function of k parameters is one a call of k
         arguments enters (D15 C: CLOSUREN, CallN), with a value for each its
         function captures; and a function made a closure has a parameter,
         since a call enters a closure with one at least *)
      lowP ("a closure of a function of two parameters", [top0 [Def (2, Closure (5, []))], funcR (5, [0, 1], 4, 0, [block (0, [], Return 0)], [])],
            "");
      lowP ("a closure of a function of two parameters, a value it captures not given",
            [top0 [Def (2, Closure (5, []))], funcR (5, [0, 1], 4, 1, [block (0, [Def (2, Env 0)], Return 2)], [])],
            "which captures 1 values, given 0");
      lowP ("a closure of a function of no parameter", [top0 [Def (2, Closure (5, []))], funcR (5, [], 4, 0, [block (0, [Def (0, Unit)], Return 0)], [])],
            "which has no parameter");
      lowP ("a closure of no function", [top0 [Def (2, Closure (99, []))]], "a closure of no function f99");
      lowP ("a value captured and never read", [funcR (5, [0], 4, 1, [block (0, [], Return 0)], [])], "env 0 is captured and never read");
      Pass.whole := true;
      lowP ("a known call of no function, in a whole program", [top0 [Def (2, CallK (99, [1]))]], "a known call of no function f99");
      Pass.whole := saved;
      (* representations *)
      lowP ("an argument of a primitive of another representation",
            [funcR (0, [0], 10, 0, [block (0, [Def (1, Const (Literal.CString "s")), Def (2, Prim ("int_add", [1, 1]))], Return 2)],
                    [(1, RPtr)])], "argument 0 of int_add");
      lowP ("a field of another representation than its part",
            [funcR (0, [0], 10, 0, [block (0, [Def (1, c1), Def (2, Tuple [1, 1]), Def (3, Select (0, 2))], Return 3)],
                    [(1, RInt), (3, RPtr)])], "where field 0 of v2");
      lowP ("a block's parameter of another representation",
            [funcR (0, [0], 10, 0, [block (0, [Def (1, c1)], Goto (1, [1])), blockP (1, [2], [], Return 2)], [(1, RInt), (2, RPtr)])],
            "parameter 0 of b1");
      lowP ("a known function's parameter of another representation",
            [funcR (0, [0], 10, 0, [block (0, [Def (1, c1), Def (2, CallK (5, [1]))], Return 2)], [(1, RInt)]),
             funcR (5, [0], 4, 0, [block (0, [], Return 0)], [(0, RPtr)])], "parameter 0 of f5");
      lowP ("a handler's exception as an int",
            [funcR (0, [0], 10, 0, [block (0, [Def (1, Unit), Push 2, Pop], Goto (1, [])), block (1, [], Return 1),
                                    blockP (2, [3], [], Return 3)], [(3, RInt)])], "the exception");
      lowP ("a captured value of another representation than what reads it",
            [funcR (0, [0], 10, 0, [block (0, [Def (1, c1), Def (2, Closure (5, [SOME 1]))], Return 2)], [(1, RInt)]),
             funcR (5, [0], 4, 1, [block (0, [Def (1, Env 0)], Return 1)], [(1, RPtr)])], "env 0 of f5")
    end

  (* the sharing of siblings by stamp: the same list twice under one key is
     written once and taken; another list under it is refused where the
     check is on (--lint=2), and taken where it is off *)
  fun siblingsSharing () =
    let
      val table = ref StringMap.empty
      val count = ref 0
      val w = Pickle.writer ()
      val ab = [("A", false), ("B", true)]
      fun put x = UnitBasis.onceBy (table, count, w, "7", x, fn () => ())
      fun case' (what, checking, f, wanted) =
        (UnitBasis.checkSharing := checking;
         (f (); UnitBasis.checkSharing := false; report (what, wanted = "", "accepted"))
         handle Error.Bug m => (UnitBasis.checkSharing := false;
                                report (what, wanted <> "" andalso String.isSubstring wanted m, "refused: " ^ m)))
    in
      case' ("siblings: one list under one stamp, taken", true, fn () => (put ab; put ab), "");
      report ("siblings: one list under one stamp, written once", !count = 1, Int.toString (!count) ^ " times");
      case' ("siblings: another list under the stamp, refused at lint 2", true, fn () => put [("A", false), ("C", true)],
             "two lists of siblings under the stamp 7");
      case' ("siblings: another list under the stamp, not checked below lint 2", false, fn () => put [("A", false), ("C", true)], "")
    end

  fun acceptedIn (what, p) =
    (LowLint.results areaFacts p; report ("area: " ^ what, true, ""))
    handle Error.Bug m => report ("area: " ^ what, false, "refused: " ^ m)
  fun refusedIn (what, p, wanted) =
    (LowLint.results areaFacts p; report ("area: " ^ what, false, "accepted"))
    handle Error.Bug m => report ("area: " ^ what, String.isSubstring wanted m, "refused otherwise: " ^ m)
  (* in the area, f1 fills its places, and the top level reads f1's and
     f3's at once *)
  val f1A = func (1, [block (0, [Def (1, Unit)], ReturnN [1, 1, 1])])
  val topA = func (0, [block (0, [Def (1, Unit), Def (2, CallK (1, [1])), At here, Def (3, Extra 1), Def (4, Extra 2),
                                  Def (5, CallK (3, [1])), Def (6, Extra 1)], Return 1)])
  fun f3A transfer = func (3, [block (0, [Def (1, Unit)], transfer)])
  fun area () =
    (acceptedIn ("what Lower makes", [topA, f1A]);
     acceptedIn ("a tail call of another of 3 fields", [f2 ([], TailCallK (1, [1]))]);
     acceptedIn ("a return of what a call of another of 3 fields gave", [f2 ([Def (2, CallK (1, [1])), Pop], Return 2)]);
     acceptedIn ("a datatype's constructor of one field", [f3A (ReturnN [1, 1])]);
     acceptedIn ("a datatype's nullary constructor", [f3A (Return 1)]);
     acceptedIn ("a function that returns as any does", [func (4, [block (0, [Def (1, Unit)], Return 1)])]);
     (* a read follows a call of a function that fills the place *)
     refusedIn ("a read where no call is", [func (0, [block (0, [Def (1, Unit), Def (2, Extra 1)], Return 1)])],
                "read where no call");
     refusedIn ("a read past the places a call fills",
                [func (0, [block (0, [Def (1, Unit), Def (2, CallK (1, [1])), Def (3, Extra 3)], Return 1)])],
                "which fills 2");
     refusedIn ("a read after a call of a function of no results",
                [func (0, [block (0, [Def (1, Unit), Def (2, CallK (4, [1])), Def (3, Extra 1)], Return 1)])],
                "read where no call");
     refusedIn ("a read with something between it and the call",
                [func (0, [block (0, [Def (1, Unit), Def (2, CallK (1, [1])), Def (3, Unit), Def (4, Extra 1)], Return 1)])],
                "read where no call");
     refusedIn ("a global read for results",
                [func (0, [block (0, [Def (1, Unit), Def (2, CallK (1, [1])), Def (3, Slot 501)], Return 1)])],
                "read where results go through the return area");
     (* a return fills every place, or passes on what a call filled *)
     refusedIn ("a return of one field of the two read", [f2 ([], ReturnN [1, 1])], "which fills 2 places");
     refusedIn ("a return of its first field alone", [f2 ([], Return 1)], "fills none of the 2 places");
     refusedIn ("a return of what a call of another kind gave", [f2 ([Def (2, CallK (4, [1]))], Return 2)], "fills none");
     refusedIn ("a return of an earlier call's result",
                [f2 ([Def (2, CallK (1, [1])), Def (3, CallK (4, [1]))], Return 2)], "fills none");
     refusedIn ("a datatype's return of more than its places", [f3A (ReturnN [1, 1, 1, 1])], "that fills 2 places");
     refusedIn ("several values from a function of no results", [func (4, [block (0, [Def (1, Unit)], ReturnN [1, 1])])],
                "from a function that returns one");
     refusedIn ("a tail call of a function of no results", [f2 ([], TailCallK (4, [1]))], "returns no 3 fields");
     (* and none of it where the values go through globals *)
     refused ("a place read where results go through globals",
              [func (0, [block (0, [Def (1, Unit), Def (2, CallK (1, [1])), Def (3, Extra 1)], Return 1)])],
              "read where results go through globals");
     refused ("several values returned where results go through globals", [f2 ([], ReturnN [1, 1, 1])],
              "where results go through globals");
     (* LowLint's own: a ReturnN of 2 to 16 values, with no handler pushed,
        and an Extra right after a known call, or an Extra of a lower place *)
     low ("several values, read right after a known call",
          [block (0, [Def (1, Unit), Def (2, CallK (0, [1])), At here, Def (3, Extra 1), Def (4, Extra 2)], ReturnN [1, 3, 4])], "");
     low ("an extra where no known call comes just before", [block (0, [Def (1, Unit), Def (2, Extra 1)], Return 1)],
          "where no known call comes just before");
     low ("an extra after something else than a known call",
          [block (0, [Def (1, Unit), Def (2, CallK (0, [1])), Def (3, Unit), Def (4, Extra 1)], Return 1)],
          "where no known call comes just before");
     low ("extras out of order", [block (0, [Def (1, Unit), Def (2, CallK (0, [1])), Def (3, Extra 2), Def (4, Extra 1)], Return 1)],
          "extra 1 after extra 2");
     low ("an extra of place 0", [block (0, [Def (1, Unit), Def (2, CallK (0, [1])), Def (3, Extra 0)], Return 1)],
          "extra 0 after extra 0");
     low ("an extra of place 16", [block (0, [Def (1, Unit), Def (2, CallK (0, [1])), Def (3, Extra 16)], Return 1)],
          "extra 16 after extra 0");
     low ("a ReturnN of 16 values", [block (0, [Def (1, Unit)], ReturnN (List.tabulate (16, fn _ => 1)))], "");
     low ("a ReturnN of one value", [block (0, [Def (1, Unit)], ReturnN [1])], "a ReturnN of 1 value,");
     low ("a ReturnN of 17 values", [block (0, [Def (1, Unit)], ReturnN (List.tabulate (17, fn _ => 1)))], "a ReturnN of 17 values");
     low ("a ReturnN with a handler pushed", [block (0, [Def (1, Unit), Push 1], ReturnN [1, 1]), blockP (1, [2], [], Return 2)],
          "a return with a handler pushed"))

  (* ---- JoinRec, a loop (mid-proposals M4): its label in scope in its
     body and its scope and nowhere else -- not where neither is, and not in
     a function made in its body, the one place in Mid where a jump would
     be no tail of the code around it -- each jump to it with an argument of
     each parameter's type; through Mid's text and its codec; and a Do
     sets its global on every way out of a loop in it *)
  fun midLoops () =
    let
      val zero = M.Const (Literal.CInt (IntInf.fromInt 0), Ty.int)
      fun v x = M.Var (x, [])
      val yes = M.Con0 (1, Ty.bool)
      (* fn (n : int) : int, a loop j100 of one parameter v96 *)
      fun counting (body : M.exp, scope : M.exp) : M.fundef =
        {name = 94, label = NONE, place = NONE, tyvars = [], params = [(95, Ty.int)], result = Ty.int,
         body = M.JoinRec (100, [(96, Ty.int)], body, scope)}
      (* the loop's body: its parameter at 0, else a jump back with it less one *)
      val down =
        M.Let (97, ([], Ty.bool), M.Prim ("int_gt", Ty.arrow (Ty.tuple [Ty.int, Ty.int], Ty.bool), [v 96, zero]),
               M.If (v 97, M.Let (98, ([], Ty.int), M.Prim ("int_sub", pairToInt, [v 96, one]), M.Jump (100, [v 98])),
                     M.Return (M.Atom (v 96))))
      val loop = counting (down, M.Jump (100, [v 95]))
      (* a loop in a loop, whose body jumps to the outer one *)
      val nested =
        counting (M.JoinRec (101, [(102, Ty.int)],
                             M.If (yes, M.Jump (100, [v 102]), M.Jump (101, [v 96])),
                             M.Jump (101, [v 96])),
                  M.Jump (100, [v 95]))
      (* a loop whose body is under a handler, its jump back leaving it *)
      val handled = counting (M.Handle (down, 105, M.Return (M.Atom zero)), M.Jump (100, [v 95]))
      (* a loop whose body never jumps back *)
      val once = counting (M.Return (M.Atom (v 96)), M.Jump (100, [v 95]))
      fun codec (f : M.fundef) : M.fundef =
        let
          val w = Pickle.writer ()
          fun n x = Pickle.nat (w, x)
          val () = MidCodec.write (w, {stamp = n, tycon = n, tvar = n, file = fn _ => (), offset = fn n => Pickle.nat (w, n), position = fn _ => ()}) f
          val r = Pickle.reader (Pickle.contents w)
          fun rn () = Pickle.rnat r
        in MidCodec.read (r, {stamp = rn, tycon = rn, tvar = rn, file = fn () => "", offset = rn, local' = fn i => 1000 + i}) end
      fun sameThrough (what, f) =
        report ("loops: " ^ what ^ " through the codec", MidText.show [M.Funs [codec f]] = MidText.show [M.Funs [f]],
                MidText.show [M.Funs [codec f]])
      val unitRet = M.Return (M.Atom M.Unit)
      fun setting x = M.Let (x, ([], Ty.unit), M.SetGlobal (48, one), unitRet)
      val g48 = [(48, ([], Ty.int))]
    in
      midP ("a loop, its label in scope in its body and its scope", [M.Funs [loop]], "");
      midP ("a loop in a loop, the inner one's body jumping to both", [M.Funs [nested]], "");
      midP ("a loop whose body is under a handler", [M.Funs [handled]], "");
      midP ("a loop whose body never jumps back", [M.Funs [once]], "");
      checked ("loops: each through Mid's text",
               fn () => MidText.roundTrip [M.Funs [loop], M.Funs [nested], M.Funs [handled], M.Funs [once]], "");
      sameThrough ("a loop", loop);
      sameThrough ("a loop in a loop", nested);
      sameThrough ("a loop under a handler", handled);
      sameThrough ("a loop that never jumps back", once);
      midP ("a jump to a loop from outside its scope",
            [M.Funs [{name = 94, label = NONE, place = NONE, tyvars = [], params = [(95, Ty.int)], result = Ty.int,
                      body = M.If (yes, M.JoinRec (100, [(96, Ty.int)], down, M.Jump (100, [v 95])), M.Jump (100, [v 95]))}]],
            "join point j100 is not in scope");
      midP ("a jump to a loop from a function made in its body",
            [M.Funs [counting (M.Fun ([{name = 103, label = NONE, place = NONE, tyvars = [], params = [(104, Ty.int)], result = Ty.int,
                                         body = M.Jump (100, [v 104])}],
                                      M.Return (M.App (M.Var (103, []), [v 96]))),
                               M.Jump (100, [v 95]))]],
            "join point j100 is not in scope");
      midP ("a jump back given two arguments for one", [M.Funs [counting (M.Jump (100, [v 96, v 96]), M.Jump (100, [v 95]))]],
            "join point j100 given 2 arguments");
      midP ("a jump back with an argument of another type", [M.Funs [counting (M.Jump (100, [M.Unit]), M.Jump (100, [v 95]))]],
            "an argument of join point j100 has type unit where int is wanted");
      midP ("a loop's parameter used in its scope", [M.Funs [counting (down, M.Return (M.Atom (v 96)))]],
            "variable v96 is not in scope");
      (* a way out of the loop sets the global, a way round sets nothing *)
      midP ("a Do whose loop sets its global on its way out",
            [M.Do (g48, M.JoinRec (100, [], M.If (yes, M.Jump (100, []), setting 53), M.Jump (100, [])))], "");
      midP ("a Do whose loop has a way out that does not set its global",
            [M.Do (g48, M.JoinRec (100, [], M.If (yes, M.Jump (100, []), unitRet), M.Jump (100, [])))], "does not set")
    end

  (* ---- a call of a function of a unit before this one is its worker's
     (Workers.across), in a unit none of whose own functions has one too *)
  fun acrossUnits () =
    let
      val (whole, scheme) = (!Pass.whole, !MidLint.importedScheme)
      val pair = Ty.tuple [Ty.int, Ty.int]
      val () = Pass.whole := false
      val () = MidLint.importedScheme := (fn 201 => SOME ([], Ty.arrow (pair, Ty.int)) | _ => NONE)
      val () = Workers.tell (201, (202, Workers.Fields [Workers.Whole, Workers.Whole]))
      val call = M.Let (47, ([], pair), M.Tuple [one, one], M.Return (M.App (M.Global (201, []), [M.Var (47, [])])))
      val made = MidText.show (Workers.program Target.stack [M.Val (46, ([], Ty.int), call)])
    in
      Pass.whole := whole; MidLint.importedScheme := scheme;
      report ("workers: a call of an earlier unit's function where no function has a worker", String.isSubstring "(app g2 v2 v3)" made, made)
    end
  (* ---- a functor applied in another, in place of its application: each
     position of its copy is in the outer one once, that of a step without
     one of its own too *)
  fun nestedFunctors () =
    let
      val p = MidText.parse (String.concat
        ["(funs (fn g1 ((v1 : int)) : int (return v1)))\n",
         "(funs (fn g2 ((v2 : {int})) : {int} \"functor Inner\"\n",
         "  (let (v3 : int) (select 0 v2) (let (v4 : int) (app g1 v3) (return (tuple v4))))))\n",
         "(funs (fn g3 ((v5 : {int})) : {int} \"functor Outer\"\n",
         "  (at \"f.sml\" 10 20 (return (app g2[unit * unit] v5)))))\n",
         "(val g4 : {int} (return (tuple 5)))\n",
         "(val g5 : {int} (at \"f.sml\" 30 40 (return (app g3[unit * unit] g4))))\n",
         "(val g6 : int (return (select 0 g5)))"])
      val made = MidText.showAll (Expand.program {bodySize = 64, calleeSize = 16} p)
      val outer = "(in \"functor Outer\""
      fun count s = let val (_, rest) = Substring.position outer s
                    in if Substring.isEmpty rest then 0 else 1 + count (Substring.triml (String.size outer) rest) end
      val lines = List.map count (List.filter (Substring.isSubstring "(at ") (Substring.fields (fn c => c = #"\n") (Substring.full made)))
    in
      report ("expand: a position in a functor applied in another", List.exists (fn n => n = 1) lines andalso List.all (fn n => n <= 1) lines, made)
    end

  fun main () =
    (parts ();
     siblingsSharing ();
     renamings2 ();
     lambdaRules ();
     midRules ();
     functors ();
     midForms ();
     erased ();
     textRules ();
     midCases ();
     midLoops ();
     lowRules ();
     codes ();
     tagsCompared ();
     bases ();
     levels ();
     lowWays ();
     directed ();
     shapeRules ();
     renamings ();
     checked ("counters: a check that takes no name", fn () => ignore (Ty.con (7, "t", [])), "");
     checked ("counters: a check that takes a stamp", fn () => ignore (Elaborate.freshStamp ()), "moved the compiler's counters");
     checked ("counters: a check that takes a type name", fn () => ignore (Types.freshTycon ("t", 0, false)),
              "moved the compiler's counters");
     checked ("counters: a check that takes a function's id", fn () => Lower.nextFuncId := !Lower.nextFuncId + 1,
              "moved the compiler's counters");
     accepted ("what Lower makes", [top, f1]);
     accepted ("a tail call of another of 3 fields", [f2 ([], TailCallK (1, [1]))]);
     accepted ("a return of what a call of another of 3 fields gave", [f2 ([Def (2, CallK (1, [1])), Pop], Return 2)]);
     accepted ("a function that returns as any does", [func (4, [block (0, [Def (1, Unit)], Return 1)])]);
     (* a read follows a call of a function that leaves the result there *)
     refused ("a read where no call is", [func (0, [block (0, [Def (1, Unit), Def (2, Slot 501)], Return 1)])],
              "read where no call");
     refused ("a read after a call that leaves its results elsewhere",
              [func (0, [block (0, [Def (1, Unit), Def (2, CallK (3, [1])), Def (3, Slot 501)], Return 1)])],
              "which leaves no result in it");
     refused ("a read after a call of a function of no results",
              [func (0, [block (0, [Def (1, Unit), Def (2, CallK (4, [1])), Def (3, Slot 501)], Return 1)])],
              "read where no call");
     refused ("a read with something between it and the call",
              [func (0, [block (0, [Def (1, Unit), Def (2, CallK (1, [1])), Def (3, Unit), Def (4, Slot 501)], Return 1)])],
              "read where no call");
     (* a return sets every field some call reads, after the last call *)
     refused ("a return that sets one field of two", [f2 ([Def (2, SetGlobal (501, 1))], Return 1)], "has not set g502");
     refused ("a return that sets its fields before a call",
              [f2 ([Def (2, SetGlobal (501, 1)), Def (3, SetGlobal (502, 1)), Def (4, CallK (4, [1]))], Return 1)],
              "has not set g501");
     refused ("a return of what a call of another kind gave", [f2 ([Def (2, CallK (4, [1]))], Return 2)], "has not set");
     refused ("a return of an earlier call's result",
              [f2 ([Def (2, CallK (1, [1])), Def (3, CallK (4, [1]))], Return 2)], "has not set");
     (* it calls in tail position only another of its fields, and never through a closure *)
     refused ("a tail call of a function of no results", [f2 ([], TailCallK (4, [1]))], "returns no 3 fields");
     refused ("a tail call of a function of its datatype", [f2 ([], TailCallK (3, [1]))], "returns no 3 fields");
     refused ("a tail call through a closure", [f2 ([], TailCall (1, 1))], "through a closure");
     area ();
     acrossUnits ();
     nestedFunctors ();
     if !failed = 0 then () else OS.Process.exit OS.Process.failure)
end
val () = LintRulesTest.main ()
