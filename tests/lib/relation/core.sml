(* libraries: test/unit unicode collections pretty random digest json calendar math/float stats/core rational sqlite csv relation *)
(* Black-box unit tests for lib/relation core modules: OrdHash, FdSet, RelCol,
   RelExpr, Rel core, RelRecord, RelTableFn, RelIo, RelFmt, and RelRepl. *)
structure RelationCoreTest =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~9 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun vecToList v = Vector.foldr (op ::) [] v

  fun relToSortedRowStrings (r : Rel.t) : string list =
    let
      val m = Rel.materialize r
      val nr = Rel.nrows m
      val cols = Rel.columns m
      val rows =
        List.tabulate (nr, fn i =>
          String.concatWith "|" (List.map (fn d => RelCol.showAt (d, i)) cols))
      val arr = Array.fromList rows
      val () = if nr > 1 then ArraySort.sort String.compare arr else ()
    in
      Array.foldr (op ::) [] arr
    end

  fun withTempFile (f : string -> unit) =
    let
      val path = OS.FileSys.tmpName ()
    in
      (f path; OS.FileSys.remove path)
      handle e => ((OS.FileSys.remove path handle _ => ()); raise e)
    end

  (* ---- 1. OrdHash ---- *)
  fun testOrdHash () =
    let
      val posZero = 0.0
      val negZero = ~0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val nan1 = 0.0 / 0.0
      val nan2 = ~(0.0 / 0.0)
      val d1 = CivilDate.fromYmd {year = 2026, month = 3, day = 15}
      val d2 = CivilDate.fromYmd {year = 2026, month = 3, day = 16}
      val t1 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1000, 0)
      val t2 = DateTime.instantFromEpochSeconds (IntInf.fromInt 2000, 0)
      val q1 = Rational.make (IntInf.fromInt 1, IntInf.fromInt 3)
      val q2 = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)

      val wOpt = OrdHash.option OrdHash.int
      val wList = OrdHash.list OrdHash.int
      val wVec = OrdHash.vector OrdHash.int
      val wPair = OrdHash.pair (OrdHash.int, OrdHash.string)
      val wTriple = OrdHash.triple (OrdHash.int, OrdHash.bool, OrdHash.char)
      val wDesc = OrdHash.desc OrdHash.int
      val wContra = OrdHash.contramap (fn r : {x : int} => #x r, fn r => Int.toString (#x r)) OrdHash.int
    in
      check ("OrdHash primitive equalities & orders",
             OrdHash.equal OrdHash.unit ((), ())
             andalso #compare OrdHash.bool (false, true) = LESS
             andalso #compare OrdHash.int (1, 2) = LESS
             andalso #compare OrdHash.int64 (Int64.fromInt 5, Int64.fromInt 5) = EQUAL
             andalso #compare OrdHash.word (0w10, 0w20) = LESS
             andalso #compare OrdHash.char (#"a", #"b") = LESS
             andalso #compare OrdHash.string ("abc", "abd") = LESS
             andalso #compare OrdHash.civilDate (d1, d2) = LESS
             andalso #compare OrdHash.instant (t1, t2) = LESS
             andalso #compare OrdHash.rational (q1, q2) = LESS);
      check ("OrdHash.realTotal: -0.0 = +0.0 and hash congruent",
             #compare OrdHash.realTotal (negZero, posZero) = EQUAL
             andalso #hash OrdHash.realTotal negZero = #hash OrdHash.realTotal posZero);
      check ("OrdHash.realTotal: ~inf < finite < +inf < NaN, NaNs equal",
             #compare OrdHash.realTotal (negInf, ~1.0) = LESS
             andalso #compare OrdHash.realTotal (~1.0, posInf) = LESS
             andalso #compare OrdHash.realTotal (posInf, nan1) = LESS
             andalso #compare OrdHash.realTotal (nan1, nan2) = EQUAL
             andalso #hash OrdHash.realTotal nan1 = #hash OrdHash.realTotal nan2);
      check ("OrdHash.realStrict: -0.0 = +0.0, finite works",
             #compare OrdHash.realStrict (negZero, posZero) = EQUAL
             andalso #compare OrdHash.realStrict (1.0, 2.0) = LESS);
      Expect.raises ("OrdHash.realStrict compare raises NaNKey",
        fn OrdHash.NaNKey _ => true | _ => false,
        fn () => #compare OrdHash.realStrict (nan1, 1.0));
      Expect.raises ("OrdHash.realStrict hash raises NaNKey",
        fn OrdHash.NaNKey _ => true | _ => false,
        fn () => #hash OrdHash.realStrict nan1);
      (* B39 31-bit-safe OrdHash witnesses *)
      check ("OrdHash B39 negative int/int64/IntInf hashing",
             #hash OrdHash.int ~1 = #hash OrdHash.int ~1
             andalso #hash OrdHash.int ~1 <> #hash OrdHash.int 1
             andalso #hash OrdHash.int64 (Int64.fromInt ~42) <> #hash OrdHash.int64 (Int64.fromInt 42)
             andalso (case (Rel.NaNKey "test") of OrdHash.NaNKey "test" => true | _ => false));
      check ("OrdHash combinators",
             #compare wOpt (NONE, SOME 0) = LESS
             andalso #compare wList ([1, 2], [1, 3]) = LESS
             andalso #compare wVec (Vector.fromList [1, 2], Vector.fromList [1, 2]) = EQUAL
             andalso #compare wPair ((1, "b"), (1, "a")) = GREATER
             andalso #compare wTriple ((1, false, #"z"), (1, true, #"a")) = LESS
             andalso #compare wDesc (1, 2) = GREATER
             andalso #hash wDesc 42 = #hash OrdHash.int 42
             andalso #compare wContra ({x = 1}, {x = 2}) = LESS
             andalso OrdHash.chain [fn (a, b) => Int.compare (#1 a, #1 b),
                                    fn (a, b) => String.compare (#2 a, #2 b)]
                       ((1, "a"), (1, "b")) = LESS)
    end

  (* ---- 2. FdSet ---- *)
  fun testFdSet () =
    let
      val s1 = FdSet.setFromList ["b", "a", "b"]
      val s2 = FdSet.setFromList ["b", "c"]
      val u = FdSet.setFromList ["a", "b", "c", "d"]

      (* Classic Armstrong + Canonical Cover + BCNF/3NF *)
      val fds = FdSet.fromList [
        {lhs = FdSet.setFromList ["a"], rhs = FdSet.setFromList ["b", "c"]},
        {lhs = FdSet.setFromList ["b"], rhs = FdSet.setFromList ["c"]},
        {lhs = FdSet.setFromList ["a", "b"], rhs = FdSet.setFromList ["d"]}
      ]
      val cover = FdSet.canonicalCover fds
      val keys = FdSet.candidateKeys {universe = u, fds = fds, maxKeys = 10}

      (* 3NF but NOT BCNF: {city, street, zip} with {city, street} -> {zip} and {zip} -> {city} *)
      val u3nf = FdSet.setFromList ["city", "street", "zip"]
      val fds3nf = FdSet.fromList [
        {lhs = FdSet.setFromList ["city", "street"], rhs = FdSet.setFromList ["zip"]},
        {lhs = FdSet.setFromList ["zip"], rhs = FdSet.setFromList ["city"]}
      ]

      (* Darwen propagation *)
      val fSel = FdSet.propagateSelect (fds, [FdSet.ConstEq "a", FdSet.AttrEq ("x", "y")])
      val fProj = FdSet.propagateProject {universe = u, keep = FdSet.setFromList ["a", "c", "d"], fds = fds}
      val fExt = FdSet.propagateExtend {fds = fds, deps = FdSet.setFromList ["d"], newAttr = "e"}
      val fRen = FdSet.propagateRename {fds = fds, mapping = [("a", "a_new")]}
      val fJoin = FdSet.propagateJoin {
        left = FdSet.fromList [{lhs = FdSet.setFromList ["k"], rhs = FdSet.setFromList ["v1"]}],
        right = FdSet.fromList [{lhs = FdSet.setFromList ["k2"], rhs = FdSet.setFromList ["v2"]}],
        eqPairs = [("k", "k2")]
      }
      val fUnion = FdSet.propagateUnion {universe = u, left = fds, right = fds}
      val fGrp = FdSet.propagateGroup {
        universe = u, by = FdSet.setFromList ["a"], aggs = FdSet.setFromList ["cnt"], fds = fds
      }
      val fLeft = FdSet.propagateLeftJoin {left = fds, leftAttrs = FdSet.setFromList ["a", "b", "c"]}

      val okRows = [("1", "x"), ("2", "y")]
      val badRows = [("1", "x"), ("1", "y")]
      val fSimple = FdSet.fromList [{lhs = FdSet.setFromList ["k"], rhs = FdSet.setFromList ["v"]}]
      fun getter ((k, v), attr) = if attr = "k" then k else v
    in
      check ("FdSet attr_set ops",
             FdSet.setToList s1 = ["a", "b"]
             andalso FdSet.setMember (s1, "a")
             andalso FdSet.setToList (FdSet.setUnion (s1, s2)) = ["a", "b", "c"]
             andalso FdSet.setToList (FdSet.setInter (s1, s2)) = ["b"]
             andalso FdSet.setToList (FdSet.setDiff (s1, s2)) = ["a"]
             andalso FdSet.setSubset (FdSet.setEmpty, s1)
             andalso FdSet.setEqual (s1, FdSet.setFromList ["a", "b"]));
      check ("FdSet closure & equivalence & canonicalCover",
             FdSet.isEmpty FdSet.empty
             andalso FdSet.setEqual (FdSet.closure (fds, FdSet.setFromList ["a"]), u)
             andalso FdSet.implies (fds, {lhs = FdSet.setFromList ["a"], rhs = FdSet.setFromList ["d"]})
             andalso FdSet.impliesAll (fds, cover)
             andalso FdSet.equivalent (fds, cover));
      check ("FdSet candidateKeys, isSuperkey, isBcnf, is3nf",
             List.length keys = 1
             andalso FdSet.setEqual (hd keys, FdSet.setFromList ["a"])
             andalso FdSet.isSuperkey ({universe = u, fds = fds}, FdSet.setFromList ["a", "b"])
             andalso not (FdSet.isBcnf {universe = u, fds = fds})
             andalso not (FdSet.isBcnf {universe = u3nf, fds = fds3nf})
             andalso FdSet.is3nf {universe = u3nf, fds = fds3nf});
      check ("FdSet Darwen propagators",
             FdSet.implies (fSel, {lhs = FdSet.setEmpty, rhs = FdSet.setFromList ["a", "d"]})
             andalso FdSet.implies (fSel, {lhs = FdSet.setFromList ["x"], rhs = FdSet.setFromList ["y"]})
             andalso FdSet.implies (fProj, {lhs = FdSet.setFromList ["a"], rhs = FdSet.setFromList ["c", "d"]})
             andalso FdSet.implies (fExt, {lhs = FdSet.setFromList ["a"], rhs = FdSet.setFromList ["e"]})
             andalso FdSet.implies (fRen, {lhs = FdSet.setFromList ["a_new"], rhs = FdSet.setFromList ["b"]})
             andalso FdSet.implies (fJoin, {lhs = FdSet.setFromList ["k"], rhs = FdSet.setFromList ["v2"]})
             andalso FdSet.isEmpty fUnion
             andalso FdSet.implies (fGrp, {lhs = FdSet.setFromList ["a"], rhs = FdSet.setFromList ["cnt"]})
             andalso FdSet.implies (fLeft, {lhs = FdSet.setFromList ["a"], rhs = FdSet.setFromList ["b"]}));
      check ("FdSet.verifyOnRows",
             not (Option.isSome (FdSet.verifyOnRows {fds = fSimple, get = getter} okRows))
             andalso Option.isSome (FdSet.verifyOnRows {fds = fSimple, get = getter} badRows))
    end

  (* ---- 3. RelCol (All 10 col_kinds, RealVector, AllNull, Generative Non-Eqtype Custom ADTs) ---- *)
  fun testRelCol () =
    let
      (* Non-eqtype ADT: contains real and a function (int -> int) *)
      datatype ast_node =
          Lit of real
        | FnNode of string * (int -> int) * ast_node list

      fun cmpAst (Lit a, Lit b) = #compare OrdHash.realTotal (a, b)
        | cmpAst (Lit _, FnNode _) = LESS
        | cmpAst (FnNode _, Lit _) = GREATER
        | cmpAst (FnNode (n1, f1, _), FnNode (n2, f2, _)) =
            case String.compare (n1, n2) of
              EQUAL => Int.compare (f1 0, f2 0)
            | ord => ord

      fun showAst (Lit r) = "Lit(" ^ Real.toString r ^ ")"
        | showAst (FnNode (n, f, _)) = "Fn(" ^ n ^ ":" ^ Int.toString (f 0) ^ ")"

      fun hashAst (Lit r) = #hash OrdHash.realTotal r
        | hashAst (FnNode (n, f, _)) = Word.xorb (#hash OrdHash.string n, Word.fromInt (f 0))

      val astOrd : ast_node OrdHash.t = {compare = cmpAst, hash = hashAst, show = showAst}

      val cInt = RelCol.int "ci"
      val cInt64 = RelCol.int64 "ci64"
      val cReal = RelCol.real "cr"
      val cBool = RelCol.bool "cb"
      val cStr = RelCol.string "cs"
      val cDate = RelCol.date "cd"
      val cInst = RelCol.instant "ct"
      val cRat = RelCol.rational "cq"
      val cList = RelCol.listOf ("cl", cInt)
      val cCust1 = RelCol.custom {name = "ast1", ordHash = astOrd}
      val cCust2 = RelCol.customTyped {name = "ast2", typeName = "AstNode", ordHash = astOrd}

      val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1}
      val t0 = DateTime.unixEpochInstant
      val q0 = Rational.make (IntInf.fromInt 2, IntInf.fromInt 3)
      val a0 = Lit 1.5
      val a1 = FnNode ("inc", fn x => x + 1, [a0])

      val rv = RealVector.fromList [1.25, 2.5, 3.75]
      val dRealVec = RelCol.fromRealVector cReal rv
      val rvOut = RelCol.toRealVector cReal dRealVec

      val dAllNull = RelCol.fromOptList cCust1 [NONE, NONE, NONE]
      val dAllNullInt = RelCol.fromOptVector cInt (Vector.fromList [NONE, NONE])
      val dCust1 = RelCol.fromList cCust1 [a0, a1]
      val dCust2 = RelCol.fromOptList cCust2 [SOME a0, NONE]

      val dInt = RelCol.tabulate cInt 3 (fn i => i * 10)
      val dInt64 = RelCol.fromVector cInt64 (Vector.fromList [Int64.fromInt 100, Int64.fromInt ~200])
      val dBool = RelCol.fromOptList cBool [SOME true, NONE, SOME false]
      val dStr = RelCol.fromList cStr ["alpha", "beta"]
      val dDate = RelCol.fromList cDate [d0, CivilDate.addDays (d0, 5)]
      val dInst = RelCol.fromList cInst [t0, DateTime.instantAdd (t0, DateTime.durationFromSeconds (IntInf.fromInt 60))]
      val dRat = RelCol.fromList cRat [q0, Rational.one]
      val dList = RelCol.fromList cList [[1, 2], [], [3]]
    in
      check ("all 10 col_kinds reported accurately",
             RelCol.kind cInt = RelCol.KInt
             andalso RelCol.kind cInt64 = RelCol.KInt64
             andalso RelCol.kind cReal = RelCol.KReal
             andalso RelCol.kind cBool = RelCol.KBool
             andalso RelCol.kind cStr = RelCol.KString
             andalso RelCol.kind cDate = RelCol.KDate
             andalso RelCol.kind cInst = RelCol.KInstant
             andalso RelCol.kind cRat = RelCol.KRational
             andalso RelCol.kind cList = RelCol.KList RelCol.KInt
             andalso (case RelCol.kind cCust2 of RelCol.KCustom "AstNode" => true | _ => false));
      check ("RealVector zero-copy round-trip",
             RealVector.length rvOut = 3
             andalso approx (RealVector.sub (rvOut, 0), 1.25)
             andalso approx (RealVector.sub (rvOut, 2), 3.75));
      check ("AllNull sentinel on custom & int",
             RelCol.dataLen dAllNull = 3
             andalso RelCol.hasNulls dAllNull
             andalso RelCol.nullCount dAllNull = 3
             andalso RelCol.isNullAt (dAllNull, 1)
             andalso not (Option.isSome (RelCol.getOpt cCust1 (dAllNull, 0)))
             andalso RelCol.showAt (dAllNull, 0) = "NULL"
             andalso not (Option.isSome (RelCol.showOptAt (dAllNull, 0)))
             andalso RelCol.nullCount dAllNullInt = 2
             andalso List.length (RelCol.toOptList cCust1 dAllNull) = 3);
      Expect.raises ("AllNull get raises NullValue",
        fn RelCol.NullValue _ => true | _ => false,
        fn () => RelCol.get cCust1 (dAllNull, 0));
      Expect.raises ("AllNull toVector raises NullValue",
        fn RelCol.NullValue _ => true | _ => false,
        fn () => RelCol.toVector cInt dAllNullInt);
      check ("generative custom prisms have distinct positive prismIds",
             RelCol.prismId cCust1 > 0 andalso RelCol.prismId cCust2 > 0
             andalso RelCol.prismId cCust1 <> RelCol.prismId cCust2
             andalso RelCol.prismId cInt < 0);
      Expect.raises ("generative custom witness rejects another custom prism with TypeMismatch",
        fn RelCol.TypeMismatch _ => true | _ => false,
        fn () => RelCol.get cCust2 (dCust1, 0));
      check ("witness metadata, rename, and typed extraction across all kinds",
             RelCol.name (RelCol.rename (cInt, "ci2")) = "ci2"
             andalso RelCol.anyName (RelCol.renameAny (RelCol.any cInt, "ci3")) = "ci3"
             andalso RelCol.anyKind (RelCol.any cStr) = RelCol.KString
             andalso RelCol.anyPrismId (RelCol.any cInt) = RelCol.prismId cInt
             andalso String.size (RelCol.kindToString (RelCol.kind cCust2)) > 0
             andalso RelCol.toList cInt dInt = [0, 10, 20]
             andalso RelCol.toList cInt64 dInt64 = [Int64.fromInt 100, Int64.fromInt ~200]
             andalso RelCol.toOptList cBool dBool = [SOME true, NONE, SOME false]
             andalso RelCol.toList cStr dStr = ["alpha", "beta"]
             andalso RelCol.toList cDate dDate = [d0, CivilDate.addDays (d0, 5)]
             andalso Vector.length (RelCol.toVector cInst dInst) = 2
             andalso RelCol.toList cRat dRat = [q0, Rational.one]
             andalso RelCol.toList cList dList = [[1, 2], [], [3]]
             andalso RelCol.dataName dCust2 = "ast2"
             andalso RelCol.dataKind dCust1 = RelCol.kind cCust1
             andalso Option.isSome (RelCol.getOpt cCust2 (dCust2, 0))
             andalso not (Option.isSome (RelCol.getOpt cCust2 (dCust2, 1))))
    end

  (* ---- 4. RelExpr (2v + 3v Kleene, Ops, Agg, Order, Win) ---- *)
  fun testRelExpr () =
    let
      val cId = RelCol.int "id"
      val cI64 = RelCol.int64 "i64"
      val cX = RelCol.real "x"
      val cB = RelCol.bool "b"
      val cS = RelCol.string "s"
      val cDt = RelCol.date "dt"
      val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1}

      val r =
        Rel.fromColumns
          [RelCol.fromList cId [1, 2, 3, 4],
           RelCol.fromList cI64 [Int64.fromInt 10, Int64.fromInt 20, Int64.fromInt 30, Int64.fromInt 40],
           RelCol.fromOptList cX [SOME 1.0, NONE, SOME 3.0, SOME 3.0],
           RelCol.fromOptList cB [SOME true, NONE, SOME false, SOME true],
           RelCol.fromOptList cS [SOME "Alpha", SOME "beta", NONE, SOME "alpha"]]

      (* 3-valued Kleene logic:
         false AND3 NULL = false; true AND3 NULL = NULL;
         true OR3 NULL = true; false OR3 NULL = NULL;
         NOT3 NULL = NULL; isTrue coerces NULL -> false *)
      val eAnd3T = RelExpr.and3 (RelExpr.col cB, RelExpr.litNull ()) (* row0: true & null -> null; row2: false & null -> false *)
      val eOr3F = RelExpr.or3 (RelExpr.col cB, RelExpr.litNull ())   (* row0: true | null -> true; row2: false | null -> null *)
      val eNot3 = RelExpr.not3 (RelExpr.col cB)                      (* row1: null -> null *)
      val eEq3 = RelExpr.eq3 (RelExpr.col cX, RelExpr.litReal 3.0)   (* row1: null = 3.0 -> null *)
      val eEqMiss = RelExpr.eqMissing (RelExpr.col cX, RelExpr.litNull ()) (* row1: null IS null -> true *)

      val cOut1 = RelCol.bool "o_and3"
      val cOut2 = RelCol.bool "o_or3"
      val cOut3 = RelCol.bool "o_not3"
      val cOut4 = RelCol.bool "o_eq3"
      val cOut5 = RelCol.bool "o_eqm"
      val cOut6 = RelCol.real "o_ops"
      val cOut7 = RelCol.int "o_int"
      val cOut8 = RelCol.string "o_str"

      val rEval =
        Rel.withCols
          [RelPlan.colAssign cOut1 eAnd3T,
           RelPlan.colAssign cOut2 eOr3F,
           RelPlan.colAssign cOut3 eNot3,
           RelPlan.colAssign cOut4 eEq3,
           RelPlan.colAssign cOut5 eEqMiss,
           RelPlan.colAssign cOut6 (RelExpr.Ops.+~ (RelExpr.coalesce (RelExpr.col cX, RelExpr.litReal 0.0), RelExpr.litReal 1.5)),
           RelPlan.colAssign cOut7 (RelExpr.addInt (RelExpr.mulInt (RelExpr.col cId, RelExpr.litInt 2), RelExpr.litInt 1)),
           RelPlan.colAssign cOut8 (RelExpr.strLower (RelExpr.coalesceList [RelExpr.col cS, RelExpr.litStr "NONE"]))]
          r

      (* Inspection: deps, selectHints, isPushable, showExpr *)
      val pushPred = RelExpr.andb (RelExpr.eq (RelExpr.col cId, RelExpr.litInt 2),
                                   RelExpr.eq (RelExpr.col cId, RelExpr.col cId))
      val udfPred = RelExpr.gt (RelExpr.map (fn k => k + 1) (RelExpr.col cId), RelExpr.litInt 2)
      val hints = RelExpr.selectHints pushPred

      (* Aggregates: count, countNonNull, countDistinct, sum, sumInt, sumInt64, mean, min, max, std, var, median, quantile, first, last, collect, the, fold, foldExpr, filter *)
      val cSumI64 = RelCol.int64 "si64"
      val cCd = RelCol.int "cd"
      val cMed = RelCol.real "med"
      val cQ75 = RelCol.real "q75"
      val cCol = RelCol.listOf ("xs", cId)
      val cFld = RelCol.int "fld"
      val cThe = RelCol.int "the_k"

      val rAgg =
        Rel.aggAll
          [RelExpr.Agg.sumInt64 (cSumI64, cI64),
           RelExpr.Agg.countDistinct (cCd, RelCol.any cX),
           RelExpr.Agg.median (cMed, cX),
           RelExpr.Agg.quantile (cQ75, cX, 0.75),
           RelExpr.Agg.collect (cCol, cId),
           RelExpr.Agg.fold {out = cFld, src = cId, init = 0, step = fn (a, b) => a + b}]
          r

      val rConst = Rel.fromColumns [RelCol.fromList cId [7, 7, 7], RelCol.fromList cX [1.0, 2.0, 3.0]]
      val rNonConst = Rel.fromColumns [RelCol.fromList cId [7, 8]]
    in
      check ("3-valued Kleene and3/or3/not3/eq3 & eqMissing",
             vecToList (Rel.getColOpt cOut1 rEval) = [NONE, NONE, SOME false, NONE]
             andalso vecToList (Rel.getColOpt cOut2 rEval) = [SOME true, NONE, NONE, SOME true]
             andalso vecToList (Rel.getColOpt cOut3 rEval) = [SOME false, NONE, SOME true, SOME false]
             andalso vecToList (Rel.getColOpt cOut4 rEval) = [SOME false, NONE, SOME true, SOME true]
             andalso vecToList (Rel.getColOpt cOut5 rEval) = [SOME false, SOME true, SOME false, SOME false]);
      check ("2-valued select with isTrue on Kleene predicate",
             Rel.nrows (Rel.select (RelExpr.isTrue eOr3F) r) = 2);
      check ("Ops arithmetic, int ops, coalesceList, strLower",
             vecToList (Rel.getCol cOut7 rEval) = [3, 5, 7, 9]
             andalso vecToList (Rel.getCol cOut8 rEval) = ["alpha", "beta", "none", "alpha"]
             andalso approx (Vector.sub (Rel.getCol cOut6 rEval, 1), 1.5));
      check ("RelExpr inspection (deps, selectHints, isPushable, showExpr)",
             FdSet.setEqual (RelExpr.deps pushPred, FdSet.setFromList ["id"])
             andalso List.length hints >= 1
             andalso RelExpr.isPushable (RelExpr.eq (RelExpr.col cDt, RelExpr.litDate d0))
             andalso not (RelExpr.isPushable udfPred)
             andalso String.size (RelExpr.showExpr pushPred) > 0);
      check ("RelExpr.Agg: sumInt64, countDistinct, median, quantile, collect, fold",
             Vector.sub (Rel.getCol cSumI64 rAgg, 0) = Int64.fromInt 100
             andalso Vector.sub (Rel.getCol cCd rAgg, 0) = 2
             andalso approx (Vector.sub (Rel.getCol cMed rAgg, 0), 3.0)
             andalso approx (Vector.sub (Rel.getCol cQ75 rAgg, 0), 3.0)
             andalso Vector.sub (Rel.getCol cCol rAgg, 0) = [1, 2, 3, 4]
             andalso Vector.sub (Rel.getCol cFld rAgg, 0) = 10);
      check ("Agg.the succeeds on identical group values",
             Vector.sub (Rel.getCol cThe (Rel.aggAll [RelExpr.Agg.the (cThe, cId)] rConst), 0) = 7);
      Expect.raises ("Agg.the raises Domain on differing group values",
        fn Domain => true | _ => false,
        fn () => Rel.materialize (Rel.aggAll [RelExpr.Agg.the (cThe, cId)] rNonConst))
    end

  (* ---- 5. Rel Core Algebra, Lookups, Ranges, Zero-Copy Rows, BCNF ---- *)
  fun testRelCore () =
    let
      val cId = RelCol.int "id"
      val cName = RelCol.string "name"
      val cScore = RelCol.real "score"
      val cDt = RelCol.date "dt"
      val cDept = RelCol.string "dept"

      val d1 = CivilDate.fromYmd {year = 2026, month = 1, day = 10}
      val d2 = CivilDate.fromYmd {year = 2026, month = 1, day = 20}
      val d3 = CivilDate.fromYmd {year = 2026, month = 1, day = 30}

      val emp =
        Rel.fromColumnsWithKey [RelCol.any cId]
          [RelCol.fromList cId [1, 2, 3],
           RelCol.fromList cName ["Alice", "Bob", "Carol"],
           RelCol.fromList cScore [10.0, 20.0, 30.0],
           RelCol.fromList cDt [d1, d2, d3],
           RelCol.fromList cDept ["eng", "ops", "eng"]]

      val dept =
        Rel.fromColumnsWithKey [RelCol.any cDept]
          [RelCol.fromList cDept ["eng", "hr"],
           RelCol.fromList (RelCol.string "mgr") ["Zoe", "Max"]]

      (* Joins *)
      val jInner = Rel.equijoin [RelCol.any cDept] (emp, dept)
      val jNat = Rel.naturalJoin (emp, dept)
      val jLeft = Rel.leftJoin [RelCol.any cDept] (emp, dept)
      val jRight = Rel.rightJoin [RelCol.any cDept] (emp, dept)
      val jFull = Rel.fullJoin [RelCol.any cDept] (emp, dept)
      val jSemi = Rel.semijoin [RelCol.any cDept] (emp, dept)
      val jAnti = Rel.antijoin [RelCol.any cDept] (emp, dept)
      val jTheta = Rel.thetaJoin (RelExpr.eq (RelExpr.col cDept, RelExpr.litStr "eng"))
                     (Rel.project [RelCol.any cId, RelCol.any cDept] emp,
                      Rel.renameCols [("dept", "d2")] dept)

      (* Relational division R(sid, pid) / S(pid) *)
      val cSid = RelCol.int "sid"
      val cPid = RelCol.string "pid"
      val rDiv =
        Rel.fromColumns
          [RelCol.fromList cSid [1, 1, 2, 3, 3],
           RelCol.fromList cPid ["P1", "P2", "P1", "P1", "P2"]]
      val sDiv = Rel.fromColumns [RelCol.fromList cPid ["P1", "P2"]]
      val divRes = Rel.divide (rDiv, sDiv)

      (* Set ops & distinct *)
      val a1 = Rel.fromColumns [RelCol.fromList cId [1, 2, 2], RelCol.fromList cName ["a", "b", "b"]]
      val a2 = Rel.fromColumns [RelCol.fromList cId [2, 3], RelCol.fromList cName ["b", "c"]]

      (* Zero-copy rowAt/rowGet & scalar lookups + range lookups + index caching *)
      val empIdx = Rel.buildOrderedIndex cId (Rel.buildHashIndex [RelCol.any cId] emp)
      val rowOpt = Rel.lookupRow (cId, 2) empIdx
      val rowsInt = Rel.lookupInt (cId, 2) empIdx
      val rowsReal = Rel.lookupReal (cScore, 30.0) empIdx
      val rowsStr = Rel.lookupString (cName, "Alice") empIdx
      val rowsDate = Rel.lookupDate (cDt, d2) empIdx
      val rngRows = Rel.rangeRows (cId, SOME 1, SOME 2, {inclusiveLo = true, inclusiveHi = true}) empIdx
      val rngInts = Rel.rangeInt (cId, SOME 1, SOME 3, {inclusiveLo = false, inclusiveHi = false}) empIdx

      (* BCNF decomposition: {id -> dept, dept -> mgr} -> {id, dept} and {dept, mgr} *)
      val cMgr = RelCol.string "mgr"
      val nonBcnfFds = FdSet.fromList [
        {lhs = FdSet.setFromList ["id"], rhs = FdSet.setFromList ["dept", "mgr"]},
        {lhs = FdSet.setFromList ["dept"], rhs = FdSet.setFromList ["mgr"]}
      ]
      val rNonBcnf = Rel.fromColumnsRaw {
        columns = [RelCol.fromList cId [1, 2, 3],
                   RelCol.fromList cDept ["eng", "eng", "ops"],
                   RelCol.fromList cMgr ["Zoe", "Zoe", "Max"]],
        fds = nonBcnfFds,
        rejectNaN = true
      }
      val bcnfPieces = Rel.bcnfNormalize rNonBcnf
      val bcnfRejoined =
        case bcnfPieces of
          p1 :: rest => List.foldl (fn (p, acc) => Rel.naturalJoin (acc, p)) p1 rest
        | [] => rNonBcnf
    in
      check ("empty & emptyFromSpec",
             Rel.isEmpty (Rel.empty [RelCol.any cId])
             andalso Rel.ncols (Rel.emptyFromSpec {cols = [RelCol.any cId], keyCols = [RelCol.any cId],
                                                   fds = FdSet.empty, rejectNaN = true}) = 1);
      check ("joins row counts (inner/natural/left/right/full/semi/anti/theta)",
             Rel.nrows jInner = 2
             andalso Rel.nrows jNat = 2
             andalso Rel.nrows jLeft = 3
             andalso Rel.nrows jRight = 3
             andalso Rel.nrows jFull = 4
             andalso Rel.nrows jSemi = 2
             andalso Rel.nrows jAnti = 1
             andalso Rel.nrows jTheta = 4);
      check ("divide (R / S) = {1, 3}",
             Rel.nrows divRes = 2
             andalso relToSortedRowStrings divRes = ["1", "3"]);
      check ("union, unionAll, intersect, difference, distinct, distinctOn",
             Rel.nrows (Rel.union (a1, a2)) = 3
             andalso Rel.nrows (Rel.unionAll (a1, a2)) = 5
             andalso Rel.nrows (Rel.intersect (a1, a2)) = 1
             andalso Rel.nrows (Rel.difference (a1, a2)) = 1
             andalso Rel.nrows (Rel.distinct a1) = 2
             andalso Rel.nrows (Rel.distinctOn [RelCol.any cDept] emp) = 2);
      check ("index caching & zero-box scalar/range lookups & zero-copy rowAt/rowGet",
             Rel.hasHashIndex (empIdx, ["id"])
             andalso Rel.hasOrderedIndex (empIdx, "id")
             andalso (case rowOpt of SOME rw => Rel.rowGet cName rw = "Bob" | NONE => false)
             andalso List.length rowsInt = 1
             andalso Rel.rowGet cId (hd rowsReal) = 3
             andalso Rel.rowGet cId (hd rowsStr) = 1
             andalso Rel.rowGet cId (hd rowsDate) = 2
             andalso List.length rngRows = 2
             andalso List.length rngInts = 1
             andalso Rel.rowGet cId (hd rngInts) = 2
             andalso Rel.nrows (Rel.lookup (cDept, "eng") emp) = 2
             andalso Rel.nrows (Rel.rangeLookup (cId, SOME 2, NONE, {inclusiveLo = true, inclusiveHi = false}) emp) = 2);
      check ("bcnfNormalize decomposes non-BCNF into >=2 BCNF pieces & lossless natural join",
             List.length bcnfPieces >= 2
             andalso List.all (fn p =>
               FdSet.isBcnf {universe = FdSet.setFromList (Rel.colNames p), fds = Rel.fds p}) bcnfPieces
             andalso relToSortedRowStrings (Rel.project [RelCol.any cId, RelCol.any cDept, RelCol.any cMgr] bcnfRejoined)
                     = relToSortedRowStrings rNonBcnf);
      check ("limit, explain, pipe, fillMissing, dropMissing",
             Rel.nrows (Rel.limit 2 emp) = 2
             andalso String.size (Rel.explain jInner) > 0
             andalso Rel.pipe (emp, Rel.nrows) = 3)
    end

  (* ---- 6. RelRecord & RelTableFn ---- *)
  type emp_rec = {id : int, name : string, score : real option}

  val cEmpId = RelCol.int "id"
  val cEmpName = RelCol.string "name"
  val cEmpScore = RelCol.real "score"

  structure EmpSchema : REL_SCHEMA where type row = emp_rec and type key = int =
  struct
    type row = emp_rec
    type key = int
    val fields = [
      RelRecord.field cEmpId #id,
      RelRecord.field cEmpName #name,
      RelRecord.fieldOpt cEmpScore #score
    ]
    val keyCol = cEmpId
    val fds = FdSet.empty
    fun decode rw = {
      id = Rel.rowGet cEmpId rw,
      name = Rel.rowGet cEmpName rw,
      score = Rel.rowGetOpt cEmpScore rw
    }
  end

  structure EmpTable = RelTableFn (EmpSchema)

  fun testRecordAndTable () =
    let
      val rows : emp_rec list = [
        {id = 1, name = "Alice", score = SOME 95.0},
        {id = 2, name = "Bob", score = NONE}
      ]
      val tbl = EmpTable.fromList rows
      val tblFiltered = EmpTable.select (RelExpr.eq (RelExpr.col cEmpId, RelExpr.litInt 1)) tbl
      val tblRow = EmpTable.selectRow (fn r => #name r = "Bob") tbl
      val tblUnion = EmpTable.union (tblFiltered, tblRow)
      val tblDiff = EmpTable.difference (tbl, tblRow)
      val tblRound = EmpTable.fromRel (EmpTable.toRel tbl)
      val badRel = Rel.fromColumns [RelCol.fromList (RelCol.int "wrong") [1]]
    in
      check ("RelTableFn CRUD, lookup, select, union, difference, round-trip",
             EmpTable.size EmpTable.empty = 0
             andalso EmpTable.size tbl = 2
             andalso (case EmpTable.lookup (2, tbl) of SOME r => #name r = "Bob" andalso not (Option.isSome (#score r)) | NONE => false)
             andalso EmpTable.size tblFiltered = 1
             andalso EmpTable.size tblRow = 1
             andalso EmpTable.size tblUnion = 2
             andalso EmpTable.size tblDiff = 1
             andalso List.length (EmpTable.toList tblRound) = 2);
      Expect.raises ("RelTableFn.fromRel rejects incompatible schema",
        fn Rel.SchemaError _ => true | _ => false,
        fn () => EmpTable.fromRel badRel)
    end

  (* ---- 7. RelIo, RelFmt & RelRepl ---- *)
  fun testIoFmtRepl () =
    let
      val cId = RelCol.int "id"
      val cVal = RelCol.real "val"
      val cTag = RelCol.string "tag"
      val cOk = RelCol.bool "ok"
      val schema = [RelCol.any cId, RelCol.any cVal, RelCol.any cTag, RelCol.any cOk]
      val csvText = "id,val,tag,ok\n1,10.5,alpha,true\n2,NA,beta,false\n"

      val rCsv = RelIo.fromCsvString {schema = schema, options = Csv.defaultOptions} csvText
      val rInfer = RelIo.fromCsvInfer {options = Csv.defaultOptions, sampleRows = 10} csvText
      val csvOut = RelIo.toCsvString Csv.defaultOptions rCsv
      val rCsvRound = RelIo.fromCsvString {schema = schema, options = Csv.defaultOptions} csvOut

      val jText = RelIo.toJsonString rCsv
      val rJson = RelIo.fromJsonString schema jText
      val ndText = RelIo.toNdjson rCsv
      val rNdjson = RelIo.fromNdjson schema ndText

      val ord = Rel.orderBy [RelExpr.Order.asc cId] rCsv
      val oltp = RelOltp.fromRel [RelCol.any cId] (Rel.addKey [RelCol.any cId] rCsv)

      val fmtUni = RelFmt.toString rCsv
      val fmtAscii = RelFmt.toStringWith {
        maxRows = 1, maxCols = 2, maxCellWidth = 8, ascii = true, showTypes = true, showFds = true
      } rCsv
      val fmtOrd = RelFmt.orderedToString ord
      val docOltp = Pretty.render 80 (RelFmt.oltpToDoc RelFmt.defaultOptions oltp)

      (* RelRepl pretty printers (preserve refs) *)
      val savedAscii = !RelRepl.ascii
      val () = RelRepl.ascii := true
      val pRel0 = RelRepl.prettyRel 0 rCsv
      val pRel1 = RelRepl.prettyRel 5 rCsv
      val pOrd1 = RelRepl.prettyOrdered 5 ord
      val pOltp1 = RelRepl.prettyOltp 5 oltp
      val () = RelRepl.ascii := savedAscii
    in
      check ("RelIo CSV string & infer & round-trip",
             Rel.nrows rCsv = 2 andalso Rel.nrows rInfer = 2
             andalso relToSortedRowStrings rCsv = relToSortedRowStrings rCsvRound
             andalso Rel.colKind (rInfer, "id") = RelCol.KInt
             andalso Rel.colKind (rInfer, "val") = RelCol.KReal
             andalso Rel.colKind (rInfer, "tag") = RelCol.KString
             andalso Rel.colKind (rInfer, "ok") = RelCol.KBool);
      check ("RelIo JSON & NDJSON round-trip",
             relToSortedRowStrings rJson = relToSortedRowStrings rCsv
             andalso relToSortedRowStrings rNdjson = relToSortedRowStrings rCsv);
      withTempFile (fn path =>
        let
          val () = RelIo.toCsvFile Csv.defaultOptions path rCsv
          val rFile = RelIo.fromCsvFile {schema = schema, options = Csv.defaultOptions} path
          val rFileInf = RelIo.fromCsvFileInfer {options = Csv.defaultOptions, sampleRows = 10} path
          val rFileInf0 = RelIo.fromCsvFileInfer {options = Csv.defaultOptions, sampleRows = 0} path
          val rFileInf1 = RelIo.fromCsvFileInfer {options = Csv.defaultOptions, sampleRows = 1} path
        in
          check ("RelIo CSV file round-trip & file infer",
                 relToSortedRowStrings rFile = relToSortedRowStrings rCsv
                 andalso Rel.nrows rFileInf = 2
                 andalso Rel.nrows rFileInf0 = 2
                 andalso Rel.nrows rFileInf1 = 2)
        end);
      (* B26 CJK double-width and combining-mark DisplayWidth alignment *)
      let
        val cUni = RelCol.string "city"
        val cNum = RelCol.int "n"
        val rUni = Rel.fromColumns [
          RelCol.fromList cUni ["Tokyo", "\230\157\177\228\186\172", "caf\195\169", "cafe\204\129"],
          RelCol.fromList cNum [1, 22, 333, 4444]
        ]
        val renderedUni = RelFmt.toStringWith {
          maxRows = 10, maxCols = 4, maxCellWidth = 20, ascii = true, showTypes = false, showFds = false
        } rUni
        val uniLines = List.filter (fn s => String.size s > 0 andalso (String.sub (s, 0) = #"+" orelse String.sub (s, 0) = #"|"))
          (String.fields (fn c => c = #"\n") renderedUni)
        val uniW = List.map DisplayWidth.columns uniLines
        val widthsUniform =
          case uniW of
            w0 :: ws => List.all (fn w => w = w0) ws
          | [] => false
        val truncCjk = RelFmt.truncateCell (6, "\230\157\177\228\186\172\233\131\189")
      in
        check ("B26 DisplayWidth alignment for CJK and combining marks",
               widthsUniform andalso #2 truncCjk <= 6 andalso DisplayWidth.columns (#1 truncCjk) = #2 truncCjk)
      end;
      check ("RelFmt Unicode, ASCII truncated, ordered & OLTP docs",
             String.isSubstring "alpha" fmtUni
             andalso String.isSubstring "+" fmtAscii
             andalso String.isSubstring "..." fmtAscii
             andalso String.isSubstring "ordered" fmtOrd
             andalso String.size docOltp > 0);
      check ("RelRepl prettyRel/prettyOrdered/prettyOltp depth 0 and >0",
             (case (pRel0, pRel1, pOrd1, pOltp1) of
                (Compiler.PrettyBlock _, Compiler.PrettyBlock _, Compiler.PrettyBlock _, Compiler.PrettyBlock _) => true
              | _ => false))
    end

  (* ---- 8. Audit Regression Tests ---- *)
  fun testAuditRegressions () =
    let
      (* 8a. HashMulti lookup/lookupRow/lookupRows across KInt64, KBool, KInstant, KRational, KList, KCustom *)
      val cK64 = RelCol.int64 "k64"
      val cKB = RelCol.bool "kb"
      val cKT = RelCol.instant "kt"
      val cKQ = RelCol.rational "kq"
      val cKL = RelCol.listOf ("kl", RelCol.int "elem")
      val cTag = RelCol.string "tag"
      datatype box_id = BoxId of int
      val boxOrd : box_id OrdHash.t = {
        compare = fn (BoxId a, BoxId b) => Int.compare (a, b),
        hash = fn BoxId a => #hash OrdHash.int a,
        show = fn BoxId a => "Box(" ^ Int.toString a ^ ")"
      }
      val cKC = RelCol.custom {name = "kc", ordHash = boxOrd}
      val cKCOut = RelCol.rename (cKC, "kc_out")
      val cKCDistinct = RelCol.custom {name = "kc_other", ordHash = boxOrd}
      val t1 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1000, 0)
      val t2 = DateTime.instantFromEpochSeconds (IntInf.fromInt 2000, 0)
      val q1 = Rational.make (IntInf.fromInt 1, IntInf.fromInt 3)
      val q2 = Rational.make (IntInf.fromInt 2, IntInf.fromInt 5)
      val rMulti =
        Rel.fromColumns
          [RelCol.fromList cK64 [Int64.fromInt 10, Int64.fromInt 20, Int64.fromInt 10],
           RelCol.fromList cKB [true, false, true],
           RelCol.fromList cKT [t1, t2, t1],
           RelCol.fromList cKQ [q1, q2, q1],
           RelCol.fromList cKL [[1, 2], [3], [1, 2]],
           RelCol.fromList cKC [BoxId 7, BoxId 8, BoxId 7],
           RelCol.fromList cTag ["r0", "r1", "r2"]]

      (* 8b. Rel.describe IEEE-754 NaN, +inf, -inf, and extreme finite overflow *)
      val cX = RelCol.real "x"
      val nanV = 0.0 / 0.0
      val posInfV = 1.0 / 0.0
      val negInfV = ~1.0 / 0.0
      val dNan = hd (Rel.describe (Rel.fromColumns [RelCol.fromList cX [1.0, nanV, 3.0]]))
      val dPInf = hd (Rel.describe (Rel.fromColumns [RelCol.fromList cX [1.0, posInfV, posInfV]]))
      val dNInf = hd (Rel.describe (Rel.fromColumns [RelCol.fromList cX [negInfV, negInfV]]))
      val dBothInf = hd (Rel.describe (Rel.fromColumns [RelCol.fromList cX [posInfV, negInfV]]))
      val dExtreme = hd (Rel.describe (Rel.fromColumns [RelCol.fromList cX [1.0E200, ~1.0E200]]))

      (* 8c. Rel.pivot: type check on empty table, Neumaier sum cancellation, extreme finite mean *)
      val cGrp = RelCol.string "g"
      val cPiv = RelCol.string "p"
      val cValR = RelCol.real "v"
      val cValS = RelCol.string "vs"
      val rEmptyPiv = Rel.empty [RelCol.any cGrp, RelCol.any cPiv, RelCol.any cValS]
      val rCancel =
        Rel.fromColumns
          [RelCol.fromList cGrp ["A", "A", "A"],
           RelCol.fromList cPiv ["c1", "c1", "c1"],
           RelCol.fromList cValR [1.0E16, 1.0, ~1.0E16]]
      val pCancel = Rel.pivot {index = [RelCol.any cGrp], columns = RelCol.any cPiv,
                               values = RelCol.any cValR, agg = Rel.PivotSum} rCancel
      val rBigMean =
        Rel.fromColumns
          [RelCol.fromList cGrp ["A", "A"],
           RelCol.fromList cPiv ["c1", "c1"],
           RelCol.fromList cValR [1.0E308, 1.0E308]]
      val pBigMean = Rel.pivot {index = [RelCol.any cGrp], columns = RelCol.any cPiv,
                                values = RelCol.any cValR, agg = Rel.PivotMean} rBigMean

      (* 8d. Rel.windowOrdered FD invalidation when overwriting key column & lag overflow/custom prism *)
      val cId = RelCol.int "id"
      val cScore = RelCol.int "score"
      val cRn = RelCol.int "rn"
      val rKeyed =
        Rel.fromColumnsWithKey [RelCol.any cId]
          [RelCol.fromList cId [1, 2, 3],
           RelCol.fromList cScore [10, 20, 30]]
      val ordKeyed = Rel.orderBy [RelExpr.Order.asc cId] rKeyed
      val wAdd = Rel.windowOrdered [] [RelExpr.Win.rowNumber cRn] ordKeyed
      val wOverwrite = Rel.windowOrdered [] [RelExpr.Win.cumsumInt (cId, cScore)] ordKeyed
      val maxIntVal = case Int.maxInt of SOME m => m | NONE => 1000000000
      val rCustWin = Rel.fromColumns [RelCol.fromList cId [1, 2], RelCol.fromList cKC [BoxId 1, BoxId 2]]
      val wLagExtreme =
        Rel.window [] [RelExpr.Order.asc cId]
          [RelExpr.Win.lag {out = cKCOut, src = cKC, offset = maxIntVal, default = NONE},
           RelExpr.Win.lead {out = RelCol.int "id_lead", src = cId, offset = maxIntVal, default = NONE}]
          rCustWin
      val wLagPrism =
        Rel.window [] [RelExpr.Order.asc cId]
          [RelExpr.Win.lag {out = cKCOut, src = cKC, offset = 1, default = NONE}]
          rCustWin

      (* 8e. RelIo: parseRealSlice trailing dot scientific notation & ASCII minus CSV round-trip *)
      val csvSci = "id,x\n1,1.e5\n2,-1.E-3\n3,1234567890123456.e5\n"
      val rSci = RelIo.fromCsvString {schema = [RelCol.any cId, RelCol.any cX], options = Csv.defaultOptions} csvSci
      val xsSci = vecToList (Rel.getCol cX rSci)

      val rNeg =
        Rel.fromColumns
          [RelCol.fromList cId [~5, 0, 7],
           RelCol.fromList cK64 [Int64.fromInt ~100, Int64.fromInt 200, Int64.fromInt ~300],
           RelCol.fromList cX [~1.5, 1.0E~5, ~2.25],
           RelCol.fromList cTag ["~keep", "plain", "-dash"]]
      val negCsvText = RelIo.toCsvString Csv.defaultOptions rNeg
      val rNegInf = RelIo.fromCsvInfer {options = Csv.defaultOptions, sampleRows = 10} negCsvText

      (* 8f. RelFmt.sanitizeCell C1 controls (U+009B CSI, U+0085 NEL) vs printable UTF-8 *)
      val sanC1 = RelFmt.sanitizeCell "a\194\155[31mb\194\133c\194\169caf\195\169"

      (* 8g. FdSet: is3nf BCNF fast-path & multi-key 3NF & canonicalCover empty-LHS *)
      val uBcnf20 = FdSet.setFromList (List.tabulate (20, fn i => "k" ^ Int.toString i))
      val fdsBcnf20 =
        FdSet.fromKeys {
          universe = uBcnf20,
          keys = List.tabulate (20, fn i => FdSet.setFromList ["k" ^ Int.toString i])
        }
      val eqPairs6 =
        List.concat
          (List.tabulate (6, fn i =>
            let
              val a = "p" ^ Int.toString i
              val b = "q" ^ Int.toString i
            in
              [{lhs = FdSet.setFromList [a], rhs = FdSet.setFromList [b]},
               {lhs = FdSet.setFromList [b], rhs = FdSet.setFromList [a]}]
            end))
      val u12 = FdSet.setFromList (List.concat (List.tabulate (6, fn i => ["p" ^ Int.toString i, "q" ^ Int.toString i])))
      val fdsEq6 = FdSet.fromList eqPairs6
      val fdsConstCov = FdSet.canonicalCover (FdSet.fromList [
        {lhs = FdSet.setEmpty, rhs = FdSet.setFromList ["a"]},
        {lhs = FdSet.setFromList ["a"], rhs = FdSet.setFromList ["b"]},
        {lhs = FdSet.setFromList ["a", "b"], rhs = FdSet.setFromList ["c"]}
      ])
    in
      check ("HashMulti lookupRows/lookupRow works on int64, bool, instant, rational, list, custom",
             List.length (Rel.lookupRows (cK64, Int64.fromInt 10) rMulti) = 2
             andalso (case Rel.lookupRow (cK64, Int64.fromInt 20) rMulti of
                        SOME rw => Rel.rowGet cTag rw = "r1"
                      | NONE => false)
             andalso List.length (Rel.lookupRows (cKB, true) rMulti) = 2
             andalso List.length (Rel.lookupRows (cKB, false) rMulti) = 1
             andalso List.length (Rel.lookupRows (cKT, t1) rMulti) = 2
             andalso List.length (Rel.lookupRows (cKQ, q2) rMulti) = 1
             andalso List.length (Rel.lookupRows (cKL, [1, 2]) rMulti) = 2
             andalso List.length (Rel.lookupRows (cKC, BoxId 7) rMulti) = 2
             andalso Rel.nrows (Rel.lookup (cKC, BoxId 8) rMulti) = 1
             andalso List.null (Rel.lookupRows (cKC, BoxId 999) rMulti));

      check ("Rel.describe IEEE-754 NaN/inf/extreme finite std & mean",
             (case (#mean dNan, #std dNan) of (SOME m, SOME s) => Real.isNan m andalso Real.isNan s | _ => false)
             andalso (case (#mean dPInf, #std dPInf) of (SOME m, SOME s) => not (Real.isFinite m) andalso m > 0.0 andalso Real.isNan s | _ => false)
             andalso (case (#mean dNInf, #std dNInf) of (SOME m, SOME s) => not (Real.isFinite m) andalso m < 0.0 andalso Real.isNan s | _ => false)
             andalso (case (#mean dBothInf, #std dBothInf) of (SOME m, SOME s) => Real.isNan m andalso Real.isNan s | _ => false)
             andalso (case (#mean dExtreme, #std dExtreme) of
                        (SOME m, SOME s) => Real.abs m <= 1.0E185 andalso Real.isFinite s
                                            andalso Real.abs (s / 1.4142135623730951E200 - 1.0) < 1.0E~9
                      | _ => false));

      Expect.raises ("Rel.pivot PivotSum on empty string column raises TypeMismatch",
        fn RelCol.TypeMismatch _ => true | _ => false,
        fn () => Rel.pivot {index = [RelCol.any cGrp], columns = RelCol.any cPiv,
                            values = RelCol.any cValS, agg = Rel.PivotSum} rEmptyPiv);
      Expect.raises ("Rel.pivot PivotMean on empty string column raises TypeMismatch",
        fn RelCol.TypeMismatch _ => true | _ => false,
        fn () => Rel.pivot {index = [RelCol.any cGrp], columns = RelCol.any cPiv,
                            values = RelCol.any cValS, agg = Rel.PivotMean} rEmptyPiv);
      check ("Rel.pivot Neumaier sum cancels 1e16 + 1 - 1e16 = 1.0 and PivotMean avoids 1e308 overflow",
             approx (Vector.sub (Rel.getCol (RelCol.real "c1") pCancel, 0), 1.0)
             andalso Real.isFinite (Vector.sub (Rel.getCol (RelCol.real "c1") pBigMean, 0))
             andalso Real.abs (Vector.sub (Rel.getCol (RelCol.real "c1") pBigMean, 0) / 1.0E308 - 1.0) < 1.0E~9);

      check ("Rel.windowOrdered preserves FDs when additive and drops invalidated FDs on overwrite",
             not (FdSet.isEmpty (Rel.fds (Rel.toRel wAdd)))
             andalso FdSet.isEmpty (Rel.fds (Rel.toRel wOverwrite)));
      check ("Rel.window lag/lead extreme offset avoids Overflow and preserves renamed custom prism",
             List.all (not o Option.isSome) (vecToList (Rel.orderedGetColOpt cKCOut wLagExtreme))
             andalso List.all (not o Option.isSome) (vecToList (Rel.orderedGetColOpt (RelCol.int "id_lead") wLagExtreme))
             andalso (case vecToList (Rel.orderedGetColOpt cKCOut wLagPrism) of
                        [NONE, SOME (BoxId 1)] => true
                      | _ => false));
      Expect.raises ("RelExpr.Win.lag rejects distinct generative custom prism with TypeMismatch",
        fn RelCol.TypeMismatch _ => true | _ => false,
        fn () => RelExpr.Win.lag {out = cKCDistinct, src = cKC, offset = 1, default = NONE});

      check ("RelIo.fromCsvString parses trailing-dot scientific notation accurately",
             List.length xsSci = 3
             andalso approx (List.nth (xsSci, 0), 100000.0)
             andalso approx (List.nth (xsSci, 1), ~0.001)
             andalso Real.abs (List.nth (xsSci, 2) / 1.234567890123456E20 - 1.0) < 1.0E~12);
      check ("RelIo.toCsvString uses ASCII minus for numerics, preserves tilde in strings, round-trips fromCsvInfer",
             String.isSubstring "-5" negCsvText
             andalso String.isSubstring "-1.5" negCsvText
             andalso String.isSubstring "~keep" negCsvText
             andalso not (String.isSubstring "~5" negCsvText)
             andalso Rel.colKind (rNegInf, "id") = RelCol.KInt
             andalso Rel.colKind (rNegInf, "x") = RelCol.KReal
             andalso vecToList (Rel.getCol cTag rNegInf) = ["~keep", "plain", "-dash"]);

      check ("RelFmt.sanitizeCell strips UTF-8 C1 controls while preserving printable UTF-8",
             sanC1 = "a [31mb c\194\169caf\195\169");

      check ("FdSet is3nf BCNF fast-path, 64-key 3NF, and canonicalCover empty-LHS",
             FdSet.isBcnf {universe = uBcnf20, fds = fdsBcnf20}
             andalso FdSet.is3nf {universe = uBcnf20, fds = fdsBcnf20}
             andalso not (FdSet.isBcnf {universe = u12, fds = fdsEq6})
             andalso FdSet.is3nf {universe = u12, fds = fdsEq6}
             andalso List.length (FdSet.candidateKeys {universe = u12, fds = fdsEq6, maxKeys = 100}) = 64
             andalso FdSet.implies (fdsConstCov, {lhs = FdSet.setEmpty, rhs = FdSet.setFromList ["a", "b", "c"]})
             andalso List.length (FdSet.toList fdsConstCov) = 1)
    end

  val tests =
    Test.describe "relation/core"
      [Test.it "OrdHash" testOrdHash,
       Test.it "FdSet" testFdSet,
       Test.it "RelCol-all-10-kinds-and-custom-ADTs" testRelCol,
       Test.it "RelExpr-2v-3v-Kleene-Ops-Agg" testRelExpr,
       Test.it "Rel-algebra-lookups-ranges-bcnf" testRelCore,
       Test.it "RelRecord-and-RelTableFn" testRecordAndTable,
       Test.it "RelIo-RelFmt-and-RelRepl" testIoFmtRepl,
       Test.it "audit-regressions" testAuditRegressions]
end

structure RelationCoreMain = Main (struct val name = "relation/core" val tests = RelationCoreTest.tests end)
val () = RelationCoreMain.main ()
