(* libraries: test/unit collections pretty relation *)
(* Black-box unit and regression tests for `RelOltp`, `RelFmt.oltpToDoc`, and
   `RelRepl.prettyOltp`. *)
structure RelOltpSuite =
struct
  infix 1 |>
  fun x |> f = f x
  val check = Expect.that

  val cId = RelCol.int "id"
  val cKey = RelCol.string "k"
  val cPart = RelCol.int "part"
  val cSub = RelCol.string "sub"
  val cName = RelCol.string "name"
  val cScore = RelCol.real "score"
  val cActive = RelCol.bool "active"

  (* Non-eqtype custom ADT payload to verify `KCustom` in `RelOltp`. *)
  datatype tag_adt = Tag of {code : int, label : string, weight : real}

  val tagOrdHash : tag_adt OrdHash.t = {
    compare = fn (Tag a, Tag b) =>
      (case Int.compare (#code a, #code b) of
         EQUAL =>
           (case String.compare (#label a, #label b) of
              EQUAL => #compare OrdHash.realTotal (#weight a, #weight b)
            | ord => ord)
       | ord => ord),
    hash = fn Tag a =>
      Word.xorb (#hash OrdHash.int (#code a), #hash OrdHash.string (#label a)),
    show = fn Tag a =>
      "Tag(" ^ Int.toString (#code a) ^ ":" ^ #label a ^ ")"
  }

  val cTag = RelCol.customTyped {name = "tag", typeName = "tag_adt", ordHash = tagOrdHash}

  fun vecToList v = Vector.foldr (op ::) [] v

  fun renderDoc (d : RelFmt.role Pretty.doc) : string =
    Pretty.render 120 d

  fun renderCompilerPretty (p : Compiler.pretty) : string =
    let
      val parts = ref ([] : string list)
      val () = Compiler.prettyPrint (fn s => parts := s :: !parts, 120) p
    in
      String.concat (List.rev (!parts))
    end

  fun mkEmptyInt () =
    RelOltp.empty {
      cols = [RelCol.any cId, RelCol.any cName, RelCol.any cScore, RelCol.any cActive],
      keyCols = [RelCol.any cId],
      fds = FdSet.empty,
      rejectNaN = false
    }

  fun testEmptySchemaAndRowAccess () =
    let
      val t0 = mkEmptyInt ()
      val () = check ("empty table isEmpty", RelOltp.isEmpty t0)
      val () = Expect.eq Int.toString ("empty table size", 0, fn () => RelOltp.size t0)
      val () = check ("schema preserves names and kinds",
        RelOltp.schema t0 =
          [("id", RelCol.KInt), ("name", RelCol.KString),
           ("score", RelCol.KReal), ("active", RelCol.KBool)])

      val t1 =
        RelOltp.insert
          [RelOltp.cell (cId, 10),
           RelOltp.cell (cName, "alice"),
           RelOltp.cellOpt (cScore, NONE),
           RelOltp.cell (cActive, true)]
          t0
      val () = check ("non-empty table not isEmpty", not (RelOltp.isEmpty t1))
      val () = Expect.eq Int.toString ("size after 1 insert", 1, fn () => RelOltp.size t1)
      val () = check ("lookupInt missing returns NONE", not (Option.isSome (RelOltp.lookupInt 99 t1)))
      val () = check ("lookup missing returns NONE", not (Option.isSome (RelOltp.lookup (cId, 99) t1)))
    in
      case RelOltp.lookupInt 10 t1 of
        NONE => Expect.fail "expected row for key 10"
      | SOME r =>
          (Expect.eq Int.toString ("get int", 10, fn () => RelOltp.get cId r);
           Expect.eq (fn s => s) ("get string", "alice", fn () => RelOltp.get cName r);
           check ("get bool", RelOltp.get cActive r);
           check ("getOpt null returns NONE", not (Option.isSome (RelOltp.getOpt cScore r)));
           Expect.raises ("get on null raises NullValue",
             fn RelCol.NullValue _ => true | _ => false,
             fn () => RelOltp.get cScore r);
           Expect.raises ("get with wrong witness raises TypeMismatch",
             fn RelCol.TypeMismatch _ => true | _ => false,
             fn () => RelOltp.get (RelCol.int "name") r);
           Expect.raises ("get missing column raises ColumnNotFound",
             fn Rel.ColumnNotFound _ => true | _ => false,
             fn () => RelOltp.get (RelCol.int "no_such_col") r));

      case RelOltp.lookup (cId, 10) t1 of
        NONE => Expect.fail "lookup failed for key 10"
      | SOME r => Expect.eq (fn s => s) ("lookup matches lookupInt", "alice", fn () => RelOltp.get cName r);

      let
        val relEmpty = RelOltp.toRel t0
        val relOne = RelOltp.toRel t1
      in
        Expect.eq Int.toString ("toRel empty nrows", 0, fn () => Rel.nrows relEmpty);
        Expect.eq Int.toString ("toRel 1-row nrows", 1, fn () => Rel.nrows relOne);
        check ("toRel 1-row name", vecToList (Rel.getCol cName relOne) = ["alice"]);
        check ("toRel 1-row null score",
          case vecToList (Rel.getColOpt cScore relOne) of [NONE] => true | _ => false)
      end
    end

  fun testMutationsAndConflicts () =
    let
      val t0 = mkEmptyInt ()
      val r1 = [RelOltp.cell (cId, 1), RelOltp.cell (cName, "a"),
                RelOltp.cell (cScore, 1.5), RelOltp.cell (cActive, true)]
      val r1Same = [RelOltp.cell (cId, 1), RelOltp.cell (cName, "a"),
                    RelOltp.cell (cScore, 1.5), RelOltp.cell (cActive, true)]
      val r1Diff = [RelOltp.cell (cId, 1), RelOltp.cell (cName, "b"),
                    RelOltp.cell (cScore, 2.5), RelOltp.cell (cActive, false)]

      val t1 = RelOltp.insert r1 t0
      val t1Idem = RelOltp.insert r1Same t1
      val () = Expect.eq Int.toString ("idempotent insert keeps size", 1, fn () => RelOltp.size t1Idem)
      val () = Expect.raises ("conflicting insert raises KeyConflict",
        fn Rel.KeyConflict _ => true | _ => false,
        fn () => RelOltp.insert r1Diff t1)

      val t2 = RelOltp.upsert r1Diff t1
      val () = Expect.eq Int.toString ("upsert keeps size 1", 1, fn () => RelOltp.size t2)
      val () =
        case RelOltp.lookupInt 1 t2 of
          NONE => Expect.fail "missing after upsert"
        | SOME r => Expect.eq (fn s => s) ("upsert updates payload", "b", fn () => RelOltp.get cName r)

      val t3 =
        RelOltp.insertWith
          (fn (oldR, newR) =>
            [RelOltp.cell (cId, RelOltp.get cId oldR),
             RelOltp.cell (cName, RelOltp.get cName oldR ^ "+" ^ RelOltp.get cName newR),
             RelOltp.cell (cScore, RelOltp.get cScore oldR + RelOltp.get cScore newR),
             RelOltp.cell (cActive, RelOltp.get cActive oldR orelse RelOltp.get cActive newR)])
          [RelOltp.cell (cId, 1), RelOltp.cell (cName, "c"),
           RelOltp.cell (cScore, 4.0), RelOltp.cell (cActive, true)]
          t2
      val () =
        case RelOltp.lookupInt 1 t3 of
          NONE => Expect.fail "missing after insertWith"
        | SOME r =>
            (Expect.eq (fn s => s) ("insertWith merged name", "b+c", fn () => RelOltp.get cName r);
             Expect.equal (Real.==, Real.toString) ("insertWith merged score", 6.5, fn () => RelOltp.get cScore r);
             check ("insertWith merged active", RelOltp.get cActive r))

      val () = Expect.raises ("insertWith changing key raises KeyConflict",
        fn Rel.KeyConflict _ => true | _ => false,
        fn () =>
          RelOltp.insertWith
            (fn (_, newR) =>
              [RelOltp.cell (cId, 999),
               RelOltp.cell (cName, RelOltp.get cName newR),
               RelOltp.cell (cScore, 0.0),
               RelOltp.cell (cActive, false)])
            r1 t3)

      val t4 = RelOltp.deleteInt 1 t3
      val () = check ("deleteInt removes row", RelOltp.isEmpty t4)
      val t4Missing = RelOltp.deleteInt 999 t4
      val () = check ("deleteInt missing is no-op", RelOltp.isEmpty t4Missing)
      val t5 = RelOltp.delete (cId, 1) t3
      val () = check ("delete removes row", RelOltp.isEmpty t5)
    in
      ()
    end

  fun testCompositeAndGenericKeys () =
    let
      val tbl0 =
        RelOltp.empty {
          cols = [RelCol.any cPart, RelCol.any cSub, RelCol.any cScore],
          keyCols = [RelCol.any cPart, RelCol.any cSub],
          fds = FdSet.empty,
          rejectNaN = false
        }
      val tbl1 =
        RelOltp.insert [RelOltp.cell (cPart, 1), RelOltp.cell (cSub, "x"), RelOltp.cell (cScore, 10.0)] tbl0
      val tbl2 =
        RelOltp.insert [RelOltp.cell (cPart, 1), RelOltp.cell (cSub, "y"), RelOltp.cell (cScore, 20.0)] tbl1
      val tbl3 =
        RelOltp.insert [RelOltp.cell (cPart, 2), RelOltp.cell (cSub, "a"), RelOltp.cell (cScore, 30.0)] tbl2
    in
      Expect.eq Int.toString ("composite key size", 3, fn () => RelOltp.size tbl3);
      case RelOltp.lookupKey [RelOltp.cell (cPart, 1), RelOltp.cell (cSub, "y")] tbl3 of
        NONE => Expect.fail "lookupKey composite failed"
      | SOME r => Expect.equal (Real.==, Real.toString) ("lookupKey score", 20.0, fn () => RelOltp.get cScore r);
      check ("lookupKey missing returns NONE",
        not (Option.isSome (RelOltp.lookupKey [RelOltp.cell (cPart, 1), RelOltp.cell (cSub, "z")] tbl3)));
      let
        val tbl4 = RelOltp.deleteKey [RelOltp.cell (cPart, 1), RelOltp.cell (cSub, "x")] tbl3
      in
        Expect.eq Int.toString ("deleteKey composite size", 2, fn () => RelOltp.size tbl4);
        check ("deleteKey removed (1, x)",
          not (Option.isSome (RelOltp.lookupKey [RelOltp.cell (cPart, 1), RelOltp.cell (cSub, "x")] tbl4)));
        check ("deleteKey kept (1, y)",
          Option.isSome (RelOltp.lookupKey [RelOltp.cell (cPart, 1), RelOltp.cell (cSub, "y")] tbl4))
      end
    end

  fun testRangeLookup () =
    let
      val baseRel =
        Rel.fromColumnsWithKey [RelCol.any cId]
          [RelCol.fromList cId [10, 20, 30, 40, 50],
           RelCol.fromList cName ["n10", "n20", "n30", "n40", "n50"]]
      val t0 = RelOltp.fromRel [RelCol.any cId] baseRel
      (* Mix overlay updates/inserts/deletes on top of fromRel base *)
      val t1 =
        t0
        |> RelOltp.insert [RelOltp.cell (cId, 25), RelOltp.cell (cName, "n25")]
        |> RelOltp.upsert [RelOltp.cell (cId, 30), RelOltp.cell (cName, "n30_new")]
        |> RelOltp.deleteInt 40
        |> RelOltp.insert [RelOltp.cell (cId, 5), RelOltp.cell (cName, "n5")]

      fun keysOf rows = List.map (RelOltp.get cId) rows
      fun namesOf rows = List.map (RelOltp.get cName) rows
    in
      check ("range [20, 45] inclusive",
        keysOf (RelOltp.rangeLookup {col = cId, lo = SOME 20, hi = SOME 45, inclusiveLo = true, inclusiveHi = true} t1)
        = [20, 25, 30]);
      check ("range (20, 30) exclusive",
        keysOf (RelOltp.rangeLookup {col = cId, lo = SOME 20, hi = SOME 30, inclusiveLo = false, inclusiveHi = false} t1)
        = [25]);
      check ("range [20, 30) half-open",
        keysOf (RelOltp.rangeLookup {col = cId, lo = SOME 20, hi = SOME 30, inclusiveLo = true, inclusiveHi = false} t1)
        = [20, 25]);
      check ("range (20, 30] half-open",
        keysOf (RelOltp.rangeLookup {col = cId, lo = SOME 20, hi = SOME 30, inclusiveLo = false, inclusiveHi = true} t1)
        = [25, 30]);
      check ("range unbounded lo, hi <= 25",
        keysOf (RelOltp.rangeLookup {col = cId, lo = NONE, hi = SOME 25, inclusiveLo = true, inclusiveHi = true} t1)
        = [5, 10, 20, 25]);
      check ("range lo > 25, unbounded hi",
        keysOf (RelOltp.rangeLookup {col = cId, lo = SOME 25, hi = NONE, inclusiveLo = false, inclusiveHi = true} t1)
        = [30, 50]);
      check ("range fully unbounded ascending + updated overlay",
        namesOf (RelOltp.rangeLookup {col = cId, lo = NONE, hi = NONE, inclusiveLo = true, inclusiveHi = true} t1)
        = ["n5", "n10", "n20", "n25", "n30_new", "n50"]);
      check ("range empty when lo > hi",
        List.null (RelOltp.rangeLookup {col = cId, lo = SOME 40, hi = SOME 20, inclusiveLo = true, inclusiveHi = true} t1));

      (* Generic string-key rangeLookup *)
      let
        val strRel =
          Rel.fromColumnsWithKey [RelCol.any cKey]
            [RelCol.fromList cKey ["b", "d", "f"],
             RelCol.fromList cId [2, 4, 6]]
        val st =
          RelOltp.fromRel [RelCol.any cKey] strRel
          |> RelOltp.insert [RelOltp.cell (cKey, "c"), RelOltp.cell (cId, 3)]
          |> RelOltp.delete (cKey, "d")
      in
        check ("generic string range (a, f]",
          List.map (RelOltp.get cKey)
            (RelOltp.rangeLookup {col = cKey, lo = SOME "a", hi = SOME "f", inclusiveLo = false, inclusiveHi = true} st)
          = ["b", "c", "f"])
      end
    end

  fun testSnapshotIsolation () =
    let
      val baseRel =
        Rel.fromColumnsWithKey [RelCol.any cId]
          [RelCol.fromList cId [1, 2, 3],
           RelCol.fromList cName ["one", "two", "three"],
           RelCol.fromList cScore [1.0, 2.0, 3.0],
           RelCol.fromList cActive [true, false, true]]
      val snap0 = RelOltp.fromRel [RelCol.any cId] baseRel
      val snapA =
        snap0
        |> RelOltp.upsert [RelOltp.cell (cId, 2), RelOltp.cell (cName, "two_A"),
                           RelOltp.cell (cScore, 22.0), RelOltp.cell (cActive, true)]
        |> RelOltp.insert [RelOltp.cell (cId, 4), RelOltp.cell (cName, "four_A"),
                           RelOltp.cell (cScore, 4.0), RelOltp.cell (cActive, false)]
      val snapB =
        snap0
        |> RelOltp.deleteInt 1
        |> RelOltp.deleteInt 3
        |> RelOltp.insert [RelOltp.cell (cId, 5), RelOltp.cell (cName, "five_B"),
                           RelOltp.cell (cScore, 5.0), RelOltp.cell (cActive, true)]

      fun pairs tbl =
        List.map (fn r => (RelOltp.get cId r, RelOltp.get cName r))
          (RelOltp.rangeLookup {col = cId, lo = NONE, hi = NONE, inclusiveLo = true, inclusiveHi = true} tbl)
    in
      Expect.eq Int.toString ("snap0 size", 3, fn () => RelOltp.size snap0);
      Expect.eq Int.toString ("snapA size", 4, fn () => RelOltp.size snapA);
      Expect.eq Int.toString ("snapB size", 2, fn () => RelOltp.size snapB);
      check ("snap0 unchanged", pairs snap0 = [(1, "one"), (2, "two"), (3, "three")]);
      check ("snapA isolated", pairs snapA = [(1, "one"), (2, "two_A"), (3, "three"), (4, "four_A")]);
      check ("snapB isolated", pairs snapB = [(2, "two"), (5, "five_B")])
    end

  fun testNanKeyAndCustomPayloads () =
    let
      val nan = 0.0 / 0.0
      val tblStrict =
        RelOltp.empty {
          cols = [RelCol.any cScore, RelCol.any cId],
          keyCols = [RelCol.any cScore],
          fds = FdSet.empty,
          rejectNaN = true
        }
      val () = Expect.raises ("insert NaN with rejectNaN=true raises NaNKey",
        fn Rel.NaNKey _ => true | _ => false,
        fn () => RelOltp.insert [RelOltp.cell (cScore, nan), RelOltp.cell (cId, 1)] tblStrict)
      val () = Expect.raises ("lookup NaN with rejectNaN=true raises NaNKey",
        fn Rel.NaNKey _ => true | _ => false,
        fn () => RelOltp.lookup (cScore, nan) tblStrict)
      val () = Expect.raises ("rangeLookup NaN with rejectNaN=true raises NaNKey",
        fn Rel.NaNKey _ => true | _ => false,
        fn () =>
          RelOltp.rangeLookup {col = cScore, lo = SOME nan, hi = NONE, inclusiveLo = true, inclusiveHi = true} tblStrict)

      val tblPermissive =
        RelOltp.empty {
          cols = [RelCol.any cScore, RelCol.any cId],
          keyCols = [RelCol.any cScore],
          fds = FdSet.empty,
          rejectNaN = false
        }
        |> RelOltp.insert [RelOltp.cell (cScore, 1.0), RelOltp.cell (cId, 1)]
        |> RelOltp.insert [RelOltp.cell (cScore, nan), RelOltp.cell (cId, 2)]
      val () =
        case RelOltp.lookup (cScore, nan) tblPermissive of
          NONE => Expect.fail "expected NaN key with rejectNaN=false"
        | SOME r => Expect.eq Int.toString ("NaN key payload id", 2, fn () => RelOltp.get cId r)

      (* KCustom payloads *)
      val tCustom0 =
        RelOltp.empty {
          cols = [RelCol.any cId, RelCol.any cTag],
          keyCols = [RelCol.any cId],
          fds = FdSet.empty,
          rejectNaN = false
        }
      val tag1 = Tag {code = 7, label = "alpha", weight = 1.25}
      val tag2 = Tag {code = 8, label = "beta", weight = 2.5}
      val tCustom1 =
        tCustom0
        |> RelOltp.insert [RelOltp.cell (cId, 1), RelOltp.cell (cTag, tag1)]
        |> RelOltp.insert [RelOltp.cell (cId, 2), RelOltp.cellOpt (cTag, NONE)]
      val () =
        case RelOltp.lookupInt 1 tCustom1 of
          NONE => Expect.fail "custom payload lookupInt 1 failed"
        | SOME r =>
            let val got = RelOltp.get cTag r
            in check ("KCustom payload equals", #compare tagOrdHash (got, tag1) = EQUAL) end
      val () =
        case RelOltp.lookupInt 2 tCustom1 of
          NONE => Expect.fail "custom payload lookupInt 2 failed"
        | SOME r =>
            check ("KCustom null getOpt is NONE", not (Option.isSome (RelOltp.getOpt cTag r)))
      val () = Expect.raises ("KCustom KeyConflict on distinct payload",
        fn Rel.KeyConflict _ => true | _ => false,
        fn () => RelOltp.insert [RelOltp.cell (cId, 1), RelOltp.cell (cTag, tag2)] tCustom1)

      val relCustom = RelOltp.toRel tCustom1
      val gotTags = vecToList (Rel.getColOpt cTag relCustom)
    in
      check ("toRel roundtrip preserves KCustom and NONE",
        case gotTags of
          [SOME t, NONE] => #compare tagOrdHash (t, tag1) = EQUAL
        | _ => false)
    end

  fun testOverlayCompaction () =
    let
      (* Base of 100 rows from fromRel, then >4096 overlay mutations so compaction runs *)
      val baseN = 100
      val addN = 4150
      val baseRel =
        Rel.fromColumnsWithKey [RelCol.any cId]
          [RelCol.tabulate cId baseN (fn i => i * 2),
           RelCol.tabulate cName baseN (fn i => "base_" ^ Int.toString (i * 2))]
      val snapBase = RelOltp.fromRel [RelCol.any cId] baseRel

      fun loopInt (i, tbl) =
        if i >= addN then tbl
        else
          let
            val k = 1000 + i
            val tbl' = RelOltp.upsert [RelOltp.cell (cId, k), RelOltp.cell (cName, "ov_" ^ Int.toString k)] tbl
          in
            loopInt (i + 1, tbl')
          end
      val compactedInt = loopInt (0, snapBase)
      val compactedInt2 = RelOltp.deleteInt 0 compactedInt
      val expectedTotal = baseN + addN - 1
    in
      Expect.eq Int.toString ("compacted int size", expectedTotal, fn () => RelOltp.size compactedInt2);
      Expect.eq Int.toString ("pre-compaction snapshot size intact", baseN, fn () => RelOltp.size snapBase);
      check ("deleted base key 0 absent after compaction",
        not (Option.isSome (RelOltp.lookupInt 0 compactedInt2)));
      check ("deleted base key 0 still in snapBase",
        Option.isSome (RelOltp.lookupInt 0 snapBase));
      (case RelOltp.lookupInt 5148 compactedInt2 of
         NONE => Expect.fail "expected post-compaction key 5148"
       | SOME r => Expect.eq (fn s => s) ("post-compaction payload", "ov_5148", fn () => RelOltp.get cName r));
      let
        val rangeRows =
          RelOltp.rangeLookup {col = cId, lo = SOME 998, hi = SOME 1005, inclusiveLo = true, inclusiveHi = true} compactedInt2
      in
        check ("rangeLookup after int compaction",
          List.map (RelOltp.get cId) rangeRows = [1000, 1001, 1002, 1003, 1004, 1005])
      end;
      Expect.eq Int.toString ("toRel after int compaction nrows", expectedTotal,
        fn () => Rel.nrows (RelOltp.toRel compactedInt2));

      (* Generic key >4096 overlay compaction *)
      let
        fun padKey n =
          let val s = Int.toString n
          in "k" ^ CharVector.tabulate (5 - String.size s, fn _ => #"0") ^ s end
        val genBaseRel =
          Rel.fromColumnsWithKey [RelCol.any cKey]
            [RelCol.tabulate cKey baseN (fn i => padKey i),
             RelCol.tabulate cId baseN (fn i => i)]
        val genSnap = RelOltp.fromRel [RelCol.any cKey] genBaseRel
        fun loopGen (i, tbl) =
          if i >= addN then tbl
          else
            let val idx = baseN + i
            in
              loopGen (i + 1,
                RelOltp.upsert [RelOltp.cell (cKey, padKey idx), RelOltp.cell (cId, idx)] tbl)
            end
        val genCompacted = loopGen (0, genSnap)
      in
        Expect.eq Int.toString ("compacted generic size", baseN + addN, fn () => RelOltp.size genCompacted);
        Expect.eq Int.toString ("pre-compaction generic snap size", baseN, fn () => RelOltp.size genSnap);
        (case RelOltp.lookup (cKey, padKey 4200) genCompacted of
           NONE => Expect.fail "expected generic key after compaction"
         | SOME r => Expect.eq Int.toString ("generic compacted val", 4200, fn () => RelOltp.get cId r))
      end
    end

  fun testFormattingAndRepl () =
    let
      val tbl =
        mkEmptyInt ()
        |> RelOltp.insert [RelOltp.cell (cId, 1), RelOltp.cell (cName, "alpha"),
                           RelOltp.cell (cScore, 9.5), RelOltp.cell (cActive, true)]
        |> RelOltp.insert [RelOltp.cell (cId, 2), RelOltp.cell (cName, "beta"),
                           RelOltp.cellOpt (cScore, NONE), RelOltp.cell (cActive, false)]

      val asciiOpts : RelFmt.options = {
        maxRows = 10,
        maxCols = 10,
        maxCellWidth = 24,
        ascii = true,
        showTypes = true,
        showFds = true
      }
      val unicodeOpts : RelFmt.options = {
        maxRows = 10,
        maxCols = 10,
        maxCellWidth = 24,
        ascii = false,
        showTypes = true,
        showFds = true
      }
      val sAscii = renderDoc (RelFmt.oltpToDoc asciiOpts tbl)
      val sUni = renderDoc (RelFmt.oltpToDoc unicodeOpts tbl)
      val sEmpty = renderDoc (RelFmt.oltpToDoc asciiOpts (mkEmptyInt ()))

      val oldAscii = !RelRepl.ascii
      val () = RelRepl.ascii := true
      val sRepl = renderCompilerPretty (RelRepl.prettyOltp 5 tbl)
      val () = RelRepl.ascii := oldAscii
    in
      check ("oltpToDoc ascii contains header and values",
        String.isSubstring "id" sAscii
        andalso String.isSubstring "alpha" sAscii
        andalso String.isSubstring "beta" sAscii
        andalso String.isSubstring "+" sAscii);
      check ("oltpToDoc unicode contains values",
        String.isSubstring "alpha" sUni andalso String.isSubstring "id" sUni);
      check ("oltpToDoc empty renders schema",
        String.isSubstring "id" sEmpty andalso String.isSubstring "name" sEmpty);
      check ("RelRepl.prettyOltp renders non-empty table",
        String.isSubstring "alpha" sRepl andalso String.isSubstring "beta" sRepl)
    end

  (* Custom key with controlled hash values to exercise HAMT collision splitting *)
  datatype coll_key = CollKey of {id : int, h : word}

  val collKeyOrdHash : coll_key OrdHash.t = {
    compare = fn (CollKey a, CollKey b) => Int.compare (#id a, #id b),
    hash = fn CollKey a => #h a,
    show = fn CollKey a => "CK(" ^ Int.toString (#id a) ^ ")"
  }

  val cCollKey = RelCol.customTyped {name = "ck", typeName = "coll_key", ordHash = collKeyOrdHash}

  fun testHamtCollisionRegression () =
    let
      val k1 = CollKey {id = 1, h = 0w0}
      val k2 = CollKey {id = 2, h = 0w0}
      val k3 = CollKey {id = 3, h = 0w0}
      val k4 = CollKey {id = 4, h = 0wx10}
      val k5 = CollKey {id = 5, h = 0wx20}
      val k6 = CollKey {id = 6, h = 0wx01}

      val t0 =
        RelOltp.empty {
          cols = [RelCol.any cCollKey, RelCol.any cId],
          keyCols = [RelCol.any cCollKey],
          fds = FdSet.empty,
          rejectNaN = false
        }
      (* 1. Create GHCollision(0w0, [k1, k2, k3]), collapse by deleting k3,
         then insert distinct-hash k4 (0wx10), delete k1 & k2, then insert k5 (0wx20) & k6 (0wx01). *)
      val tMid =
        t0
        |> RelOltp.insert [RelOltp.cell (cCollKey, k1), RelOltp.cell (cId, 101)]
        |> RelOltp.insert [RelOltp.cell (cCollKey, k2), RelOltp.cell (cId, 102)]
        |> RelOltp.insert [RelOltp.cell (cCollKey, k3), RelOltp.cell (cId, 103)]
        |> RelOltp.delete (cCollKey, k3)
        |> RelOltp.insert [RelOltp.cell (cCollKey, k4), RelOltp.cell (cId, 104)]
      val t1 =
        tMid
        |> RelOltp.delete (cCollKey, k1)
        |> RelOltp.delete (cCollKey, k2)
        |> RelOltp.insert [RelOltp.cell (cCollKey, k5), RelOltp.cell (cId, 105)]
        |> RelOltp.insert [RelOltp.cell (cCollKey, k6), RelOltp.cell (cId, 106)]

      fun lookupVal k tbl =
        Option.map (RelOltp.get cId) (RelOltp.lookup (cCollKey, k) tbl)

      val t2 = RelOltp.delete (cCollKey, k4) t1
      val rel1 = RelOltp.toRel t1
    in
      check ("coexisting collision keys k1/k2 and distinct k4 all found",
        lookupVal k1 tMid = SOME 101 andalso lookupVal k2 tMid = SOME 102 andalso lookupVal k4 tMid = SOME 104);
      Expect.eq Int.toString ("collision table size = 3", 3, fn () => RelOltp.size t1);
      check ("lookup k4 after collision collapse + split = SOME 104", lookupVal k4 t1 = SOME 104);
      check ("lookup k5 = SOME 105", lookupVal k5 t1 = SOME 105);
      check ("lookup k6 = SOME 106", lookupVal k6 t1 = SOME 106);
      check ("deleted k1/k2/k3 return NONE",
        lookupVal k1 t1 = NONE andalso lookupVal k2 t1 = NONE andalso lookupVal k3 t1 = NONE);
      Expect.eq Int.toString ("toRel collision table nrows = 3", 3, fn () => Rel.nrows rel1);
      Expect.eq Int.toString ("delete k4 leaves size = 2", 2, fn () => RelOltp.size t2);
      check ("k4 deleted cleanly, k5 & k6 intact",
        lookupVal k4 t2 = NONE andalso lookupVal k5 t2 = SOME 105 andalso lookupVal k6 t2 = SOME 106)
    end

  val tests =
    Test.describe "relation/oltp"
      [Test.it "empty-schema-and-row-access" testEmptySchemaAndRowAccess,
       Test.it "mutations-and-conflicts" testMutationsAndConflicts,
       Test.it "composite-and-generic-keys" testCompositeAndGenericKeys,
       Test.it "range-lookup" testRangeLookup,
       Test.it "snapshot-isolation" testSnapshotIsolation,
       Test.it "nan-key-and-custom-payloads" testNanKeyAndCustomPayloads,
       Test.it "overlay-compaction" testOverlayCompaction,
       Test.it "formatting-and-repl" testFormattingAndRepl,
       Test.it "hamt-collision-regression" testHamtCollisionRegression]
end

structure RelOltpSuiteMain = Main (struct val name = "relation/oltp" val tests = RelOltpSuite.tests end)
val () = RelOltpSuiteMain.main ()
