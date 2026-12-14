(* Unit and QuickCheck property tests for M1 shared foundations. *)
structure SharedTests =
struct
  fun containsSubstr (needle : string, haystack : string) : bool =
    let
      val nn = String.size needle
      val hn = String.size haystack
      fun matchAt i j =
        if j >= nn then true
        else if String.sub (haystack, i + j) = String.sub (needle, j) then
          matchAt i (j + 1)
        else false
      fun go i =
        if i + nn > hn then false
        else if matchAt i 0 then true
        else go (i + 1)
    in
      if nn = 0 then true else go 0
    end

  val tempDir = "/tmp/rune_rel_m1_tests"

  fun ensureTempDir () : unit =
    (if OS.FileSys.isDir tempDir then () else OS.FileSys.mkDir tempDir)
    handle OS.SysErr _ => OS.FileSys.mkDir tempDir

  (* ---- 1. OrdHash tests ---- *)

  val ordHashTests =
    Test.describe "OrdHash" [
      Test.it "realTotal IEEE totalOrder special values" (fn () =>
        let
          val cmp = #compare OrdHash.realTotal
          val hash = #hash OrdHash.realTotal
          val negInf = ~1.0 / 0.0
          val posInf = 1.0 / 0.0
          val negZero = ~0.0
          val posZero = 0.0
          val nan1 = 0.0 / 0.0
          val nan2 = PackRealBig.fromBytes
            (Word8Vector.fromList [0wxFF, 0wxF8, 0w0, 0w0, 0w0, 0w0, 0w0, 0wx42])
          val nan3 = PackRealBig.fromBytes
            (Word8Vector.fromList [0wx7F, 0wxF0, 0w0, 0w0, 0w0, 0w0, 0w0, 0wx01])
          val minSub = PackRealBig.fromBytes
            (Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w1])
          val negMinSub = ~minSub
          val ordered = [negInf, ~1.0E100, ~1.0, negMinSub, posZero, minSub, 1.0, 1.0E100, posInf, nan1]
          fun checkPairs [] = ()
            | checkPairs [_] = ()
            | checkPairs (x :: y :: rest) =
                (Expect.eq (fn LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
                   ("ascending", LESS, fn () => cmp (x, y));
                 Expect.eq (fn LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
                   ("descending", GREATER, fn () => cmp (y, x));
                 checkPairs (y :: rest))
        in
          checkPairs ordered;
          Expect.eq (fn LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
            ("-0.0 = +0.0", EQUAL, fn () => cmp (negZero, posZero));
          Expect.eq Word.toString ("hash -0.0 = hash +0.0", hash posZero, fn () => hash negZero);
          Expect.eq (fn LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
            ("nan1 = nan2", EQUAL, fn () => cmp (nan1, nan2));
          Expect.eq (fn LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
            ("nan2 = nan3", EQUAL, fn () => cmp (nan2, nan3));
          Expect.eq Word.toString ("hash nan1 = hash nan2", hash nan1, fn () => hash nan2);
          Expect.eq Word.toString ("hash nan2 = hash nan3", hash nan2, fn () => hash nan3)
        end),

      Test.it "realStrict rejects NaN and equates zeros" (fn () =>
        let
          val cmp = #compare OrdHash.realStrict
          val hash = #hash OrdHash.realStrict
          val nan = 0.0 / 0.0
        in
          Expect.eq (fn LESS => "LESS" | EQUAL => "EQUAL" | GREATER => "GREATER")
            ("-0.0 = +0.0", EQUAL, fn () => cmp (~0.0, 0.0));
          Expect.eq Word.toString ("hash -0.0 = +0.0", hash 0.0, fn () => hash (~0.0));
          Expect.raises ("compare NaN", fn OrdHash.NaNKey => true | _ => false,
            fn () => cmp (nan, 1.0));
          Expect.raises ("hash NaN", fn OrdHash.NaNKey => true | _ => false,
            fn () => hash nan)
        end),

      Test.it "calendar, rational, combinators, descOn, chain" (fn () =>
        let
          val d1 = CivilDate.fromYmd {year = 2024, month = 2, day = 29}
          val d2 = CivilDate.fromYmd {year = 2024, month = 3, day = 1}
          val i1 = DateTime.instantFromEpochMillis (IntInf.fromInt 1000)
          val i2 = DateTime.instantFromEpochMillis (IntInf.fromInt 2000)
          val r1 = Rational.make (IntInf.fromInt 1, IntInf.fromInt 3)
          val r2 = Rational.make (IntInf.fromInt 1, IntInf.fromInt 2)
          val optOrd = OrdHash.option OrdHash.int
          val listOrd = OrdHash.list OrdHash.int
          val vecOrd = OrdHash.vector OrdHash.string
          val pairOrd = OrdHash.pair (OrdHash.int, OrdHash.string)
          val triOrd = OrdHash.triple (OrdHash.int, OrdHash.bool, OrdHash.string)
          val descCmp = OrdHash.descOn (#1, OrdHash.int)
          val chCmp = OrdHash.chain [OrdHash.descOn (#1, OrdHash.int),
                                     fn (a, b) => #compare OrdHash.string (#2 a, #2 b)]
        in
          Expect.that ("civilDate", #compare OrdHash.civilDate (d1, d2) = LESS);
          Expect.that ("instant", #compare OrdHash.instant (i1, i2) = LESS);
          Expect.that ("rational", #compare OrdHash.rational (r1, r2) = LESS);
          Expect.that ("option", #compare optOrd (NONE, SOME 1) = LESS);
          Expect.that ("list", #compare listOrd ([1, 2], [1, 2, 0]) = LESS);
          Expect.that ("vector", #compare vecOrd (Vector.fromList ["a"], Vector.fromList ["b"]) = LESS);
          Expect.that ("pair", #compare pairOrd ((1, "a"), (1, "b")) = LESS);
          Expect.that ("triple", #compare triOrd ((1, false, "z"), (1, true, "a")) = LESS);
          Expect.that ("descOn", descCmp ((10, "a"), (5, "b")) = LESS);
          Expect.that ("chain", chCmp ((5, "a"), (5, "b")) = LESS);
          Expect.that ("equal", OrdHash.equal (OrdHash.desc OrdHash.int) (42, 42))
        end),

      Test.property "realTotal total order and hash congruence" (fn () =>
        Prop.forAll (Arb.triple (Arb.real, Arb.real, Arb.real)) (fn (x, y, z) =>
          let
            val cmp = #compare OrdHash.realTotal
            val hash = #hash OrdHash.realTotal
            val refl = cmp (x, x) = EQUAL
            val anti =
              case (cmp (x, y), cmp (y, x)) of
                (LESS, GREATER) => true
              | (GREATER, LESS) => true
              | (EQUAL, EQUAL) => hash x = hash y
              | _ => false
            val trans =
              case (cmp (x, y), cmp (y, z)) of
                (LESS, LESS) => cmp (x, z) = LESS
              | (GREATER, GREATER) => cmp (x, z) = GREATER
              | (EQUAL, r) => cmp (x, z) = r
              | (r, EQUAL) => cmp (x, z) = r
              | _ => true
          in
            Prop.holds (refl andalso anti andalso trans)
          end))
    ]

  (* ---- 2. FdSet unit & QuickCheck tests ---- *)

  val universeABCD = FdSet.setFromList ["A", "B", "C", "D"]
  val attrArb : string Arb.arb =
    Arb.enum [("A", "A"), ("B", "B"), ("C", "C"), ("D", "D")]

  val attrSetGen : FdSet.attr_set Gen.gen =
    Gen.map FdSet.setFromList (Gen.list (#gen attrArb))

  val attrSetArb : FdSet.attr_set Arb.arb = {
    gen = attrSetGen,
    show = fn s => "{" ^ String.concatWith "," (FdSet.setToList s) ^ "}",
    co = fn s => Word64.fromLarge (Word.toLarge (#hash (OrdHash.list OrdHash.string) (FdSet.setToList s))),
    eq = SOME FdSet.setEqual
  }

  val fdGen : FdSet.fd Gen.gen =
    Gen.map2 (fn (l, r) => {lhs = l, rhs = r}) (attrSetGen, attrSetGen)

  val fdSetArb : FdSet.t Arb.arb = {
    gen = Gen.map FdSet.fromList (Gen.list fdGen),
    show = fn fds =>
      String.concatWith "; "
        (List.map (fn {lhs, rhs} =>
          String.concatWith "," (FdSet.setToList lhs) ^ "->"
          ^ String.concatWith "," (FdSet.setToList rhs)) (FdSet.toList fds)),
    co = fn fds => Word64.fromInt (List.length (FdSet.toList fds)),
    eq = SOME FdSet.equivalent
  }

  (* Enforce a list of FDs on a list of string-array rows over attributes A,B,C,D
     by repairing conflicting RHS values to match the first seen row (iterating
     until fixpoint so all transitive FDs hold!). *)
  fun repairRows (fds : FdSet.t, rows : string Vector.vector list) : string Vector.vector list =
    let
      fun idxOf "A" = 0 | idxOf "B" = 1 | idxOf "C" = 2 | idxOf _ = 3
      fun getAttr (v, a) = Vector.sub (v, idxOf a)
      fun passOnce (rs, changed) =
        let
          fun applyFd ({lhs, rhs}, (curRows, chg)) =
            let
              fun step ([], _, acc, c) = (List.rev acc, c)
                | step (r :: rest, seen, acc, c) =
                    let
                      val k = List.map (fn a => getAttr (r, a)) (FdSet.setToList lhs)
                    in
                      case List.find (fn (k', _) => k' = k) seen of
                        NONE => step (rest, (k, r) :: seen, r :: acc, c)
                      | SOME (_, template) =>
                          let
                            val rhsIdxs = List.map idxOf (FdSet.setToList rhs)
                            val updated = Vector.tabulate (4, fn i =>
                              if List.exists (fn ri => ri = i) rhsIdxs then Vector.sub (template, i)
                              else Vector.sub (r, i))
                            val didChange = updated <> r
                          in
                            step (rest, seen, updated :: acc, c orelse didChange)
                          end
                    end
            in
              step (curRows, [], [], chg)
            end
        in
          List.foldl applyFd (rs, changed) (FdSet.toList fds)
        end
      fun fixpoint (rs, fuel) =
        if fuel <= 0 then rs
        else
          case passOnce (rs, false) of
            (rs', false) => rs'
          | (rs', true) => fixpoint (rs', fuel - 1)
    in
      fixpoint (rows, 20)
    end

  fun makeRowVecGen () : string Vector.vector Gen.gen =
    let
      val valGen = Gen.elements (Vector.fromList ["0", "1", "2"])
    in
      Gen.bind valGen (fn a =>
      Gen.bind valGen (fn b =>
      Gen.bind valGen (fn c =>
      Gen.map (fn d => Vector.fromList [a, b, c, d]) valGen)))
    end

  val fdSetTests =
    Test.describe "FdSet" [
      Test.it "Beeri-Bernstein closure and canonical cover" (fn () =>
        let
          val mkFd = fn (ls, rs) => {lhs = FdSet.setFromList ls, rhs = FdSet.setFromList rs}
          val fds = FdSet.fromList [
            mkFd (["A"], ["B", "C"]),
            mkFd (["B"], ["C"]),
            mkFd (["A", "B"], ["D"]),
            mkFd ([], ["E"])
          ]
          val cA = FdSet.closure (fds, FdSet.setFromList ["A"])
          val cover = FdSet.canonicalCover fds
        in
          Expect.that ("A+ = ABCDE",
            FdSet.setEqual (cA, FdSet.setFromList ["A", "B", "C", "D", "E"]));
          Expect.that ("cover equivalent", FdSet.equivalent (fds, cover));
          Expect.that ("implies A -> D", FdSet.implies (cover, mkFd (["A"], ["D"])));
          Expect.that ("not implies B -> A", not (FdSet.implies (cover, mkFd (["B"], ["A"]))))
        end),

      Test.it "candidateKeys, BCNF vs 3NF" (fn () =>
        let
          val mkFd = fn (ls, rs) => {lhs = FdSet.setFromList ls, rhs = FdSet.setFromList rs}
          val u = FdSet.setFromList ["A", "B", "C"]
          (* Classic 3NF but NOT BCNF: AB -> C, C -> B (keys: AB, AC) *)
          val fds3nf = FdSet.fromList [mkFd (["A", "B"], ["C"]), mkFd (["C"], ["B"])]
          val keys = FdSet.candidateKeys {universe = u, fds = fds3nf, maxKeys = 10}
          val bcnfFds = FdSet.fromList [mkFd (["A"], ["B", "C"]), mkFd (["B"], ["A", "C"])]
        in
          Expect.eq Int.toString ("two candidate keys", 2, fn () => List.length keys);
          Expect.that ("3NF holds", FdSet.is3nf {universe = u, fds = fds3nf});
          Expect.that ("BCNF fails", not (FdSet.isBcnf {universe = u, fds = fds3nf}));
          Expect.that ("BCNF holds", FdSet.isBcnf {universe = u, fds = bcnfFds})
        end),

      Test.it "Darwen propagation including >24 attribute bounded fallback" (fn () =>
        let
          val mkFd = fn (ls, rs) => {lhs = FdSet.setFromList ls, rhs = FdSet.setFromList rs}
          (* Darwen example: R(A,B,C) with A->B,C and B->C; project onto B,C preserves B->C *)
          val fds = FdSet.fromList [mkFd (["A"], ["B", "C"]), mkFd (["B"], ["C"])]
          val pFds = FdSet.propagateProject {
            universe = FdSet.setFromList ["A", "B", "C"],
            keep = FdSet.setFromList ["B", "C"],
            fds = fds
          }
          (* Wide schema (> 24 attrs) bounded fallback *)
          val wideAttrs = List.tabulate (28, fn i => "c" ^ Int.toString i)
          val wideU = FdSet.setFromList wideAttrs
          val wideFds = FdSet.fromList [
            mkFd (["c0"], ["c1"]),
            mkFd (["c1"], ["c2"]),
            mkFd (["c2", "c3"], ["c4"])
          ]
          val wideKeep = FdSet.setFromList (List.drop (wideAttrs, 0))
          val wideProj = FdSet.propagateProject {universe = wideU, keep = wideKeep, fds = wideFds}
        in
          Expect.that ("projected B->C", FdSet.implies (pFds, mkFd (["B"], ["C"])));
          Expect.that ("wide fallback preserves c0->c2",
            FdSet.implies (wideProj, mkFd (["c0"], ["c2"])));
          Expect.that ("wide fallback preserves c2,c3->c4",
            FdSet.implies (wideProj, mkFd (["c2", "c3"], ["c4"])))
        end),

      Test.property "Armstrong axioms & closure idempotence" (fn () =>
        Prop.forAll (Arb.triple (fdSetArb, attrSetArb, attrSetArb)) (fn (fds, x, y) =>
          let
            val refl = FdSet.implies (fds, {lhs = x, rhs = FdSet.setInter (x, y)})
            val cx = FdSet.closure (fds, x)
            val idemp = FdSet.setEqual (FdSet.closure (fds, cx), cx)
            val mono =
              if FdSet.setSubset (x, y) then
                FdSet.setSubset (cx, FdSet.closure (fds, y))
              else true
            val z = FdSet.setUnion (x, y)
            val aug =
              FdSet.implies (fds, {lhs = FdSet.setUnion (x, z),
                                   rhs = FdSet.setUnion (cx, z)})
          in
            Prop.holds (refl andalso idemp andalso mono andalso aug)
          end)),

      Test.property "canonicalCover equivalence and candidateKey minimality" (fn () =>
        Prop.forAll fdSetArb (fn fds =>
          let
            val cover = FdSet.canonicalCover fds
            val eqOk = FdSet.equivalent (fds, cover)
            val keys = FdSet.candidateKeys {universe = universeABCD, fds = fds, maxKeys = 16}
            fun isMinKey k =
              FdSet.isSuperkey ({universe = universeABCD, fds = fds}, k)
              andalso List.all (fn a =>
                not (FdSet.isSuperkey ({universe = universeABCD, fds = fds},
                                       FdSet.setDiff (k, FdSet.setFromList [a]))))
                (FdSet.setToList k)
          in
            Prop.holds (eqOk andalso not (List.null keys) andalso List.all isMinKey keys)
          end)),

      Test.property "Darwen propagation soundness via verifyOnRows" (fn () =>
        let
          val inputArb : (FdSet.t * string Vector.vector list) Arb.arb = {
            gen = Gen.pair (#gen fdSetArb, Gen.list (makeRowVecGen ())),
            show = fn (fds, rs) =>
              Int.toString (List.length rs) ^ " rows under "
              ^ Int.toString (List.length (FdSet.toList fds)) ^ " FDs",
            co = fn (_, rs) => Word64.fromInt (List.length rs),
            eq = NONE
          }
          fun getVec (v, a) =
            case a of
              "A" => Vector.sub (v, 0)
            | "B" => Vector.sub (v, 1)
            | "C" => Vector.sub (v, 2)
            | _ => Vector.sub (v, 3)
          fun getMap (m, a) =
            case StringMap.find (m, a) of SOME s => s | NONE => ""
          fun vecToMap v =
            List.foldl (fn ((k, i), m) => StringMap.insert (m, k, Vector.sub (v, i)))
              StringMap.empty [("A", 0), ("B", 1), ("C", 2), ("D", 3)]
        in
          Prop.forAll inputArb (fn (fds, rawRows) =>
            let
              val rows = repairRows (fds, rawRows)
              val mapRows = List.map vecToMap rows
              val inputOk = not (Option.isSome (FdSet.verifyOnRows {fds = fds, get = getVec} rows))

              (* Select: A = "1" and C = D *)
              val selRows = List.filter (fn r => getVec (r, "A") = "1" andalso getVec (r, "C") = getVec (r, "D")) rows
              val selFds = FdSet.propagateSelect (fds, [FdSet.ConstEq "A", FdSet.AttrEq ("C", "D")])
              val selOk = not (Option.isSome (FdSet.verifyOnRows {fds = selFds, get = getVec} selRows))

              (* Project onto {A, C, D} *)
              val projFds = FdSet.propagateProject {
                universe = universeABCD,
                keep = FdSet.setFromList ["A", "C", "D"],
                fds = fds
              }
              val projOk = not (Option.isSome (FdSet.verifyOnRows {fds = projFds, get = getVec} rows))

              (* Extend E = A ^ ":" ^ B *)
              val extRows = List.map (fn m =>
                StringMap.insert (m, "E", getMap (m, "A") ^ ":" ^ getMap (m, "B"))) mapRows
              val extFds = FdSet.propagateExtend {
                fds = fds,
                deps = FdSet.setFromList ["A", "B"],
                newAttr = "E"
              }
              val extOk = not (Option.isSome (FdSet.verifyOnRows {fds = extFds, get = getMap} extRows))

              (* Rename B -> B2 *)
              val renRows = List.map (fn m =>
                StringMap.insert (m, "B2", getMap (m, "B"))) mapRows
              val renFds = FdSet.propagateRename {fds = fds, mapping = [("B", "B2")]}
              val renOk = not (Option.isSome (FdSet.verifyOnRows {fds = renFds, get = getMap} renRows))

              (* Join self (renamed right to R-prefixed attrs) on A = RA *)
              val rFds = FdSet.propagateRename {
                fds = fds,
                mapping = [("A", "RA"), ("B", "RB"), ("C", "RC"), ("D", "RD")]
              }
              val joinedRows =
                List.concat (List.map (fn l =>
                  List.mapPartial (fn r =>
                    if getMap (l, "A") = getMap (r, "A") then
                      SOME (List.foldl (fn ((k, rk), m) =>
                        StringMap.insert (m, rk, getMap (r, k)))
                        l [("A", "RA"), ("B", "RB"), ("C", "RC"), ("D", "RD")])
                    else NONE) mapRows) mapRows)
              val joinFds = FdSet.propagateJoin {left = fds, right = rFds, eqPairs = [("A", "RA")]}
              val joinOk = not (Option.isSome (FdSet.verifyOnRows {fds = joinFds, get = getMap} joinedRows))

              (* Group by {A, B} with agg G = count *)
              val grpFds = FdSet.propagateGroup {
                universe = universeABCD,
                by = FdSet.setFromList ["A", "B"],
                aggs = FdSet.setFromList ["G"],
                fds = fds
              }
              val grpGroups =
                List.foldl (fn (m, acc) =>
                  let
                    val k = getMap (m, "A") ^ "|" ^ getMap (m, "B")
                  in
                    case List.find (fn (k', _, _) => k' = k) acc of
                      SOME _ => List.map (fn (k', mr, cnt) =>
                        if k' = k then (k', mr, cnt + 1) else (k', mr, cnt)) acc
                    | NONE => (k, m, 1) :: acc
                  end) [] mapRows
              val grpRows = List.map (fn (_, m, cnt) =>
                StringMap.insert (m, "G", Int.toString cnt)) grpGroups
              val grpOk = not (Option.isSome (FdSet.verifyOnRows {fds = grpFds, get = getMap} grpRows))

              (* LeftJoin preserves leftAttrs FDs *)
              val ljFds = FdSet.propagateLeftJoin {left = fds, leftAttrs = universeABCD}
              val ljOk = not (Option.isSome (FdSet.verifyOnRows {fds = ljFds, get = getMap} joinedRows))

              (* Union preserves propagateUnion FDs *)
              val unFds = FdSet.propagateUnion {universe = universeABCD, left = fds, right = fds}
              val unOk = not (Option.isSome (FdSet.verifyOnRows {fds = unFds, get = getVec} (rows @ rows)))
            in
              Prop.holds (inputOk andalso selOk andalso projOk andalso extOk
                          andalso renOk andalso joinOk andalso grpOk andalso ljOk andalso unOk)
            end)
        end)
    ]

  (* ---- 3. Csv tests ---- *)

  val csvTests =
    Test.describe "Csv" [
      Test.it "RFC 4180 quotes, CRLF, embedded newlines, missing tokens" (fn () =>
        let
          val input =
            "id,note,score,date,flag\r\n"
            ^ "1,\"hello, \"\"world\"\"\",10.5,2024-02-29,true\r\n"
            ^ "2,\"line1\nline2\",NA,2024-03-01,false\r\n"
            ^ "3,plain,NULL,,TRUE\n"
          val tbl = Csv.parseString Csv.defaultConfig input
          val schema = Csv.inferSchema Csv.defaultConfig tbl
        in
          Expect.eq Int.toString ("header count", 5, fn () => List.length (#headers tbl));
          Expect.eq Int.toString ("row count", 3, fn () => List.length (#rows tbl));
          Expect.eq (fn s => s) ("doubled quote", "hello, \"world\"",
            fn () => List.nth (List.nth (#rows tbl, 0), 1));
          Expect.eq (fn s => s) ("embedded newline", "line1\nline2",
            fn () => List.nth (List.nth (#rows tbl, 1), 1));
          Expect.eq Csv.typeToString ("col 0 TInt", Csv.TInt, fn () => #ty (List.nth (schema, 0)));
          Expect.eq Csv.typeToString ("col 1 TString", Csv.TString, fn () => #ty (List.nth (schema, 1)));
          Expect.eq Csv.typeToString ("col 2 TReal", Csv.TReal, fn () => #ty (List.nth (schema, 2)));
          Expect.that ("col 2 nullable", #nullable (List.nth (schema, 2)));
          Expect.eq Csv.typeToString ("col 3 TDate", Csv.TDate, fn () => #ty (List.nth (schema, 3)));
          Expect.that ("col 3 nullable", #nullable (List.nth (schema, 3)));
          Expect.eq Csv.typeToString ("col 4 TBool", Csv.TBool, fn () => #ty (List.nth (schema, 4)));
          Expect.raises ("unterminated quote", fn Csv.CsvError _ => true | _ => false,
            fn () => Csv.parseString Csv.defaultConfig "a,b\n1,\"unclosed")
        end),

      Test.it "file write/parse/stream round-trip and widening int->real" (fn () =>
        let
          val () = ensureTempDir ()
          val path = tempDir ^ "/sample.csv"
          val tbl = {
            headers = ["k", "v"],
            rows = [["1", "10"], ["2", "3.5"], ["3", "NaN"]]
          }
          val () = Csv.writeFile Csv.defaultConfig path tbl
          val loaded = Csv.parseFile Csv.defaultConfig path
          val streamed = ref []
          val h = Csv.streamFile Csv.defaultConfig path (fn r => streamed := r :: !streamed)
          val schema = Csv.inferSchema Csv.defaultConfig loaded
        in
          Expect.that ("parseFile matches", loaded = tbl);
          Expect.that ("streamFile headers", h = #headers tbl);
          Expect.that ("streamFile rows", List.rev (!streamed) = #rows tbl);
          Expect.eq Csv.typeToString ("int+real widens to real", Csv.TReal,
            fn () => #ty (List.nth (schema, 1)));
          Expect.that ("NaN sets nullable", #nullable (List.nth (schema, 1)))
        end),

      Test.property "Csv writeString/parseString round-trip" (fn () =>
        let
          val cellGen = Gen.sized (fn s =>
            Gen.resize (Int.min (s, 12)) (Gen.map (fn str => if str = "" then "x" else str) (#gen Arb.string)))
          val rowGen = Gen.sized (fn s =>
            Gen.resize (Int.min (s, 6)) (Gen.map (fn xs => if List.null xs then ["x"] else xs) (Gen.list cellGen)))
          val rowsGen = Gen.sized (fn s =>
            Gen.resize (Int.min (s, 8)) (Gen.list rowGen))
          val arbRows : string list list Arb.arb = {
            gen = rowsGen,
            show = fn rs => Int.toString (List.length rs) ^ " rows",
            co = fn rs => Word64.fromInt (List.length rs),
            eq = NONE
          }
        in
          Prop.forAll arbRows (fn rows =>
            let
              val tbl = {headers = ["c0", "c1"], rows = rows}
              val roundtripped = Csv.parseString Csv.defaultConfig (Csv.writeString Csv.defaultConfig tbl)
            in
              Prop.holds (#headers roundtripped = #headers tbl andalso #rows roundtripped = rows)
            end)
        end)
    ]

  (* ---- 4. JsonBridge & SqliteBridge tests ---- *)

  val bridgeTests =
    Test.describe "Bridges" [
      Test.it "JsonBridge table, objects, and NDJSON round-trips" (fn () =>
        let
          val tab : JsonBridge.tabular = {
            columns = [("id", "int"), ("name", "string"), ("score", "real")],
            rows = [
              [Json.int 1, Json.String "Ada", Json.Number "98.5"],
              [Json.int 2, Json.String "Bea", Json.Null]
            ]
          }
          val encoded = JsonBridge.encodeTable tab
          val decoded = JsonBridge.decodeTable encoded
          val ndjson = JsonBridge.encodeNdjson tab
          val fromNd = JsonBridge.decodeNdjson ndjson
        in
          Expect.that ("encode/decodeTable", decoded = tab);
          Expect.eq Int.toString ("ndjson row count", 2, fn () => List.length (#rows fromNd));
          Expect.that ("ndjson rows match", #rows fromNd = #rows tab)
        end),

      Test.it "SqliteBridge round-trip and step instrumentation" (fn () =>
        Sqlite.withMemory (fn db =>
          let
            val rows = List.tabulate (100, fn i =>
              [SqliteValue.Int (Int64.fromInt i),
               SqliteValue.Text ("row_" ^ Int.toString i),
               if i mod 10 = 0 then SqliteValue.Null else SqliteValue.Real (Real.fromInt i * 1.5)])
            val () = SqliteBridge.writeTable db {
              table = "items",
              columns = [("id", "int"), ("label", "string"), ("val", "real")],
              rows = rows,
              dropIfExists = true
            }
            val c1 = SqliteBridge.newCounter ()
            val full = SqliteBridge.loadTableCounted c1 db "items"
            val c2 = SqliteBridge.newCounter ()
            val limited = SqliteBridge.queryTableCounted c2
              (db, "SELECT id, label FROM items WHERE id >= ? LIMIT 5",
               [SqliteValue.Int (Int64.fromInt 50)])
          in
            Expect.eq Int.toString ("full row count", 100, fn () => List.length (#rows full));
            Expect.eq Int.toString ("full step count", 100, fn () => SqliteBridge.fetchedRows c1);
            Expect.eq Int.toString ("limit row count", 5, fn () => List.length (#rows limited));
            Expect.eq Int.toString ("limit step count", 5, fn () => SqliteBridge.fetchedRows c2);
            Expect.that ("first limited id = 50",
              SqliteValue.compare (hd (hd (#rows limited)), SqliteValue.Int (Int64.fromInt 50)) = EQUAL)
          end))
    ]

  (* ---- 5. TableFmt, RelReplPrinter & ParityHarness tests ---- *)

  val fmtAndParityTests =
    Test.describe "TableFmtAndParity" [
      Test.it "TableFmt Unicode/ASCII rendering, truncation, and RelReplPrinter" (fn () =>
        let
          val inp : TableFmt.input = {
            title = SOME "employees",
            columns = [
              {name = "id", ty = "int", align = TableFmt.AlignRight},
              {name = "name", ty = "string", align = TableFmt.AlignLeft},
              {name = "bonus", ty = "real", align = TableFmt.AlignRight},
              {name = "extra", ty = "string", align = TableFmt.AlignLeft}
            ],
            fds = ["{id} -> {name, bonus}"],
            keySummary = SOME "{id}",
            nrows = SOME 5,
            rows = [
              [SOME "1", SOME "Ada Lovelace", SOME "150.0", SOME "eng"],
              [SOME "2", NONE, SOME "130.0", SOME "ops"],
              [SOME "3", SOME "Grace Hopper with a very long string", NONE, SOME "research"]
            ]
          }
          val cfg = {
            ascii = true,
            maxRows = 2,
            maxCols = 3,
            maxCellWidth = 14,
            showBanner = true,
            showTypes = true,
            nullLabel = "NULL"
          }
          val asciiOut = TableFmt.formatString cfg inp
          val uniOut = TableFmt.formatString TableFmt.defaultConfig inp
          val replDoc = RelReplPrinter.formatTable TableFmt.defaultConfig inp
          val buf = ref []
          val () = Compiler.prettyPrint (fn s => buf := s :: !buf, 120) replDoc
          val replStr = String.concat (List.rev (!buf))
        in
          Expect.that ("ascii has banner", containsSubstr ("employees (5 rows x 4 cols)", asciiOut));
          Expect.that ("ascii has fds", containsSubstr ("fds: {id} -> {name, bonus}", asciiOut));
          Expect.that ("ascii has NULL", containsSubstr ("NULL", asciiOut));
          Expect.that ("ascii truncates rows/cols", containsSubstr ("showing 2 of 5 rows, 3 of 4 cols", asciiOut));
          Expect.that ("unicode has box top-left", containsSubstr ("\226\148\140", uniOut));
          Expect.that ("repl printer non-empty", String.size replStr > 20)
        end),

      Test.it "ParityHarness unordered sort, float tolerance, JSON round-trip, and diff" (fn () =>
        let
          val t1 : ParityHarness.table = {
            variant = "V1",
            workload = "UC1",
            ordered = false,
            columns = [("id", "int"), ("score", "real")],
            rows = [
              [ParityHarness.CInt (IntInf.fromInt 2), ParityHarness.CReal 10.0],
              [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CReal (~0.0)],
              [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CReal (0.0 / 0.0)]
            ]
          }
          val t2 : ParityHarness.table = {
            variant = "V2",
            workload = "UC1",
            ordered = false,
            columns = [("id", "int"), ("score", "real")],
            rows = [
              [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CReal (0.0 / 0.0)],
              [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CReal 0.0],
              [ParityHarness.CInt (IntInf.fromInt 2), ParityHarness.CReal (10.0 + 1.0E~11)]
            ]
          }
          val tBad : ParityHarness.table = {
            variant = "V3",
            workload = "UC1",
            ordered = false,
            columns = [("id", "int"), ("score", "real")],
            rows = [
              [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CReal 0.0],
              [ParityHarness.CInt (IntInf.fromInt 2), ParityHarness.CReal 99.0],
              [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CReal (0.0 / 0.0)]
            ]
          }
          val round = ParityHarness.fromJson (Json.decode (ParityHarness.toJsonString t1))
          val tNegSci : ParityHarness.table = {
            variant = "V1",
            workload = "UC_json_real",
            ordered = true,
            columns = [("k", "int"), ("x", "real")],
            rows = [
              [ParityHarness.CInt (IntInf.fromInt 1), ParityHarness.CReal (~0.014)],
              [ParityHarness.CInt (IntInf.fromInt 2), ParityHarness.CReal 1.2E~5],
              [ParityHarness.CInt (IntInf.fromInt 3), ParityHarness.CReal (~1.2E~5)],
              [ParityHarness.CInt (IntInf.fromInt 4), ParityHarness.CReal (~1.0E25)],
              [ParityHarness.CInt (IntInf.fromInt 5), ParityHarness.CReal (~0.0)],
              [ParityHarness.CInt (IntInf.fromInt 6), ParityHarness.CReal (1.0 / 0.0)],
              [ParityHarness.CInt (IntInf.fromInt 7), ParityHarness.CReal (~1.0 / 0.0)],
              [ParityHarness.CInt (IntInf.fromInt 8), ParityHarness.CReal (0.0 / 0.0)]
            ]
          }
          val indentedJson = Json.encodeIndented 2 (ParityHarness.toJson tNegSci)
          val roundNegSci = ParityHarness.fromJson (Json.decode indentedJson)
        in
          ParityHarness.assertParity ParityHarness.defaultTol [t1, t2];
          ParityHarness.assertParity ParityHarness.defaultTol [t1, round];
          ParityHarness.assertParity ParityHarness.defaultTol [tNegSci, roundNegSci];
          Expect.that ("encodeIndented normalizes ~ to -",
            containsSubstr ("-0.014", indentedJson) andalso not (containsSubstr ("~", indentedJson)));
          Expect.raises ("mismatch detected",
            fn ParityHarness.ParityMismatch _ => true | _ => false,
            fn () => ParityHarness.assertParity ParityHarness.defaultTol [t1, tBad])
        end),

      Test.property "ParityHarness CReal JSON encode/decode round-trip" (fn () =>
        Prop.forAll Arb.real (fn r =>
          let
            val t : ParityHarness.table = {
              variant = "P",
              workload = "QC",
              ordered = true,
              columns = [("x", "real")],
              rows = [[ParityHarness.CReal r]]
            }
            val encoded = Json.encodeIndented 2 (ParityHarness.toJson t)
            val decoded = ParityHarness.fromJson (Json.decode encoded)
            val {equal, ...} = ParityHarness.compareTables {relTol = 1.0E~6, absTol = 1.0E~300} (t, decoded)
          in
            Prop.holds equal
          end))
    ]

  val allTests =
    Test.describe "M1Shared" [
      ordHashTests,
      fdSetTests,
      csvTests,
      bridgeTests,
      fmtAndParityTests
    ]
end

val () = Suite.main SharedTests.allTests
