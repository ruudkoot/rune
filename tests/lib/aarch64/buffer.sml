(* libraries: test/unit binary aarch64 *)
(* Unit tests of A64Buffer (docs/plans/performance/ir-and-optimization.md,
   M21): labels resolved where they are in reach, the longer forms where
   they are not, and the fixups left for a linker. *)
structure A64BufferTests =
struct
  open A64
  structure B = A64Buffer

  fun lab l = Lab {label = l, add = 0}
  fun code b = #code (B.finish b)
  fun word (v, at) = Binary.getU32LE (v, at)
  fun enc i = #1 (encode i)
  val eqWord = Expect.eq Word32.toString
  fun words (what, v, at, is) =
    ignore (List.foldl (fn (i, k) => (eqWord (what ^ ", word " ^ Int.toString k, enc i, fn () => word (v, at + 4 * k)); k + 1)) 0 is)
  fun nops (b, n) = if n = 0 then () else (B.emit (b, Nop); nops (b, n - 1))

  fun testNear () =
    let
      val b = B.new () val back = B.here b val on = B.newLabel b
      val () = List.app (fn i => B.emit (b, i))
                 [Nop, B (lab back), Bcond (NE, lab on), Cbz (W, 3, lab on), Tbnz (4, 33, lab back), Adr (5, Lab {label = on, add = 1})]
      val () = B.bind (b, on)
      val () = B.emit (b, Bl (lab back))
      val {code, fixups, labelOffset, grown, passes} = B.finish b
    in
      words ("near labels", code, 0,
             [Nop, B (Int ~4), Bcond (NE, Int 16), Cbz (W, 3, Int 12), Tbnz (4, 33, Int ~16), Adr (5, Int 5), Bl (Int ~24)]);
      Expect.that ("nothing left, nothing grown", List.null fixups andalso grown = 0 andalso passes = 0);
      Expect.that ("the labels' offsets", labelOffset back = SOME 0 andalso labelOffset on = SOME 24 andalso labelOffset 7 = NONE)
    end

  (* the reach of a branch on a bit is 32 KB: 8,192 words *)
  fun testBit () =
    let
      fun over n =
        let val b = B.new () val l = B.newLabel b
        in B.emit (b, Tbz (3, 40, lab l)); nops (b, n); B.bind (b, l); B.emit (b, Ret 30); B.finish b end
      val {code = near, grown = none, ...} = over 8000
      val {code = far, grown, passes, labelOffset, ...} = over 9000
    in
      words ("a tbz over 8,000 words", near, 0, [Tbz (3, 40, Int (4 * 8001)), Nop]);
      words ("a tbz over 9,000 words is a tbnz over a b", far, 0, [Tbnz (3, 40, Int 8), B (Int (4 * 9001)), Nop]);
      Expect.that ("one grown, its label moved on", none = 0 andalso grown = 1 andalso passes = 2
                                                    andalso labelOffset 0 = SOME (4 * 9002)
                                                    andalso Word8Vector.length far = 4 * 9003);
      eqWord ("what follows it", enc (Ret 30), fn () => word (far, 4 * 9002))
    end

  (* past 1 MB: a b.cond, a cbnz and an adr, forwards and back; and one that
     reaches among them stays as it is *)
  fun testFar () =
    let
      val n = 300000
      val b = B.new () val back = B.here b val on = B.newLabel b
      val () = List.app (fn i => B.emit (b, i)) [Bcond (LT, lab on), Cbnz (X, 9, lab on), Adr (7, Lab {label = on, add = 1})]
      val near = B.here b
      val () = B.emit (b, Bcond (EQ, lab near))
      val () = nops (b, n)
      val () = List.app (fn i => B.emit (b, i)) [Bcond (HS, lab back), Adr (8, lab back), Bl (lab back)]
      val () = B.bind (b, on)
      val () = B.emit (b, Bl (Sym {sym = "f", add = 0, md = Plain}))
      val {code, fixups, grown, labelOffset, ...} = B.finish b
      val at = 4 * (2 + 2 + 4 + 1 + n)            (* the b.hs *)
      val label = at + 4 * (2 + 4 + 1)
      fun distance (d, k) = [Adr (d, Int 0), Wide (MOVZ, W, 16, k mod 65536, 0), Wide (MOVK, W, 16, k div 65536 mod 65536, 16),
                             Arith (ADD, X, d, d, Extended (16, SXTW, 0))]
    in
      Expect.that ("where the label is", labelOffset on = SOME label andalso Word8Vector.length code = label + 4);
      words ("forwards", code, 0,
             [Bcond (GE, Int 8), B (Int (label - 4)), Cbz (X, 9, Int 8), B (Int (label - 12))] @ distance (7, label + 1 - 16)
             @ [Bcond (EQ, Int 0), Nop]);
      words ("back", code, at, [Bcond (LO, Int 8), B (Int (~ (at + 4)))] @ distance (8, ~ (at + 8)) @ [Bl (Int (~ (at + 24)))]);
      Expect.that ("five grown", grown = 5);
      Expect.that ("the fixup moved with its place",
                   case fixups of [{offset, kind = CALL26, referent = ToSymbol "f", addend = 0}] => offset = label | _ => false)
    end

  fun testFixups () =
    let
      val b = B.new () val l = B.newLabel b val never = B.newLabel b
      val ext = Sym {sym = "ext", add = 8, md = Plain}
      val () = List.app (fn i => B.emit (b, i)) [Adrp (0, ext), B (lab never), Mem (LDRX, 0, At (0, ext))]
      val () = B.bytes (b, Word8Vector.fromList [0w1, 0w2, 0w3, 0w4, 0w5])
      val () = B.bind (b, l)
      val () = B.data (b, PREL32, ToLabel l, 4)
      val () = B.data (b, ABS64, ToLabel l, 0)
      val () = B.data (b, PREL64, ToSymbol "ext", 1)
      val {code, fixups, ...} = B.finish b
    in
      Expect.that ("the fixups, by offset",
                   fixups = [{offset = 0, kind = ADR_PREL_PG_HI21, referent = ToSymbol "ext", addend = 8},
                             {offset = 4, kind = JUMP26, referent = ToLabel never, addend = 0},
                             {offset = 8, kind = LDST64_ABS_LO12_NC, referent = ToSymbol "ext", addend = 8},
                             {offset = 24, kind = ABS64, referent = ToLabel l, addend = 0},
                             {offset = 32, kind = PREL64, referent = ToSymbol "ext", addend = 1}]);
      eqWord ("bytes", 0wx04030201, fn () => word (code, 12));
      eqWord ("and the zeros after them", 0wx5, fn () => word (code, 16));
      eqWord ("a datum relative to a label", 0w4, fn () => word (code, 20));
      Expect.that ("the length", Word8Vector.length code = 40)
    end

  fun testLast () =
    let
      val b = B.new ()
      fun is (what, w) = Expect.that (what, B.last b = w)
      val () = is ("nothing in an empty buffer", NONE)
      val () = B.emit (b, Nop)
      val () = B.emit (b, Brk 3)
      val () = is ("the last instruction", SOME (enc (Brk 3)))
      val () = B.drop b
      val () = is ("the one before it is not told", NONE)
      val () = B.emit (b, Ret 30)
      val () = is ("one put in its place", SOME (enc (Ret 30)))
      val l = B.here b
      val () = is ("none before a label", NONE)
      val () = B.emit (b, B (lab l))
      val () = is ("none that names a label", NONE)
      val () = B.emit (b, Nop)
      val () = B.bytes (b, Word8Vector.fromList [0w1])
      val () = is ("none before data", NONE)
    in words ("what is left", code b, 0, [Nop, Ret 30, B (Int 0), Nop]) end

  fun testAlwaysBranch () =
    let
      val b1 = B.new () val l1 = B.newLabel b1
      val () = (B.emit (b1, Bcond (AL, lab l1)); B.emit (b1, Nop); B.bind (b1, l1))
      val r1 = B.finish b1

      val b2 = B.new () val l2 = B.here b2
      val () = (B.emit (b2, Bcond (AL, Lab {label = l2, add = 0x100000})); B.emit (b2, Nop))
      val r2 = B.finish b2

      val b3 = B.new () val l3 = B.here b3
      val () = B.emit (b3, Bcond (AL, Lab {label = l3, add = ~0x100004}))
      val r3 = B.finish b3
    in
      words ("near b.al stays b.al", #code r1, 0, [Bcond (AL, Int 8), Nop]);
      Expect.that ("near b.al did not grow", #grown r1 = 0 andalso #passes r1 = 0);
      words ("far forward b.al becomes b", #code r2, 0, [B (Int 0x100000), Nop]);
      Expect.that ("far b.al rewrote in 4 bytes", #grown r2 = 1 andalso Word8Vector.length (#code r2) = 8);
      words ("far backward b.al becomes b", #code r3, 0, [B (Int ~0x100004)]);
      Expect.that ("far backward b.al rewrote in 4 bytes", #grown r3 = 1 andalso Word8Vector.length (#code r3) = 4)
    end

  fun testAdrSpecial () =
    let
      fun run (d, add) =
        let val b = B.new () val l = B.here b
        in B.emit (b, Adr (d, Lab {label = l, add = add})); B.finish b end
      val r16f = run (16, 2000000)
      val r16b = run (16, ~2000000)
      val r31 = run (zr, 2000000)
      val r3 = run (3, 2000000)
    in
      words ("far adr x16 forward", #code r16f, 0,
             [Adr (16, Int 1152), Arith (ADD, X, 16, 16, ImmHi 488), Nop, Nop]);
      Expect.that ("far adr x16 forward size", #grown r16f = 1 andalso Word8Vector.length (#code r16f) = 16);
      words ("far adr x16 backward", #code r16b, 0,
             [Adr (16, Int ~1152), Arith (SUB, X, 16, 16, ImmHi 488), Nop, Nop]);
      Expect.that ("far adr x16 backward size", #grown r16b = 1 andalso Word8Vector.length (#code r16b) = 16);
      Expect.that ("far adr x16 past limit raises Encode",
                   (ignore (run (16, 51367936)); false) handle Encode _ => true);
      Expect.that ("far adr x16 below limit raises Encode",
                   (ignore (run (16, ~51367937)); false) handle Encode _ => true);
      words ("far adr xzr becomes nop", #code r31, 0, [Nop]);
      Expect.that ("far adr xzr size", #grown r31 = 1 andalso Word8Vector.length (#code r31) = 4);
      words ("far adr x3 via addend in small buffer", #code r3, 0,
             [Adr (3, Int 0), Wide (MOVZ, W, 16, 33920, 0), Wide (MOVK, W, 16, 30, 16),
              Arith (ADD, X, 3, 3, Extended (16, SXTW, 0))]);
      Expect.that ("far adr x3 size", #grown r3 = 1 andalso Word8Vector.length (#code r3) = 16)
    end

  fun testExactBounds () =
    let
      (* forward Tbz at exact +0x7FFC vs +0x8000 *)
      val b1 = B.new () val l1 = B.newLabel b1
      val () = (B.emit (b1, Tbz (0, 0, lab l1)); nops (b1, 8190); B.bind (b1, l1))
      val r1 = B.finish b1

      val b2 = B.new () val l2 = B.newLabel b2
      val () = (B.emit (b2, Tbz (0, 0, lab l2)); nops (b2, 8191); B.bind (b2, l2))
      val r2 = B.finish b2

      (* backward Tbz at exact ~0x8000 vs ~0x8004 *)
      val b3 = B.new () val l3 = B.here b3
      val () = (nops (b3, 8192); B.emit (b3, Tbz (0, 0, lab l3)))
      val r3 = B.finish b3

      val b4 = B.new () val l4 = B.here b4
      val () = (nops (b4, 8193); B.emit (b4, Tbz (0, 0, lab l4)))
      val r4 = B.finish b4

      (* cascading relaxation: ref1 pushes ref0 over +0x7FFC *)
      val b5 = B.new () val c1 = B.newLabel b5 val c2 = B.newLabel b5
      val () = (B.emit (b5, Tbz (0, 0, lab c1)); B.emit (b5, Tbz (1, 0, lab c2));
                nops (b5, 8189); B.bind (b5, c1); nops (b5, 2); B.bind (b5, c2))
      val r5 = B.finish b5

      (* local Tbz inside >32 KB buffer takes fast path *)
      val b6 = B.new () val l6 = B.newLabel b6
      val () = (B.emit (b6, Tbz (0, 0, lab l6)); B.bind (b6, l6); nops (b6, 10000))
      val r6 = B.finish b6
    in
      words ("tbz exact +0x7FFC fits", #code r1, 0, [Tbz (0, 0, Int 0x7FFC)]);
      Expect.that ("tbz exact +0x7FFC fast path", #grown r1 = 0 andalso #passes r1 = 0);
      words ("tbz +0x8000 grows", #code r2, 0, [Tbnz (0, 0, Int 8), B (Int 0x8000)]);
      Expect.that ("tbz +0x8000 counts", #grown r2 = 1 andalso #passes r2 = 2);
      words ("tbz exact -0x8000 fits", #code r3, 0x8000, [Tbz (0, 0, Int ~0x8000)]);
      Expect.that ("tbz exact -0x8000 fast path", #grown r3 = 0 andalso #passes r3 = 0);
      words ("tbz -0x8004 grows", #code r4, 0x8004, [Tbnz (0, 0, Int 8), B (Int ~0x8008)]);
      Expect.that ("tbz -0x8004 counts", #grown r4 = 1 andalso #passes r4 = 2);
      words ("cascading tbz", #code r5, 0, [Tbnz (0, 0, Int 8), B (Int 0x8000), Tbnz (1, 0, Int 8), B (Int 0x8000)]);
      Expect.that ("cascading tbz counts and labels",
                   #grown r5 = 2 andalso #passes r5 = 3
                   andalso #labelOffset r5 c1 = SOME 0x8004 andalso #labelOffset r5 c2 = SOME 0x800C);
      words ("local tbz in large buffer", #code r6, 0, [Tbz (0, 0, Int 4)]);
      Expect.that ("local tbz in large buffer fast path", #grown r6 = 0 andalso #passes r6 = 0)
    end

  fun testAdrpLabel () =
    let
      val b = B.new () val l = B.newLabel b
      val () = B.emit (b, Tbz (0, 0, Lab {label = l, add = 0x8000}))
      val () = B.emit (b, Adrp (2, lab l))
      val () = B.bind (b, l)
      val {code, fixups, labelOffset, grown, ...} = B.finish b
    in
      words ("adrp to bound label stays zeroed", code, 0, [Tbnz (0, 0, Int 8), B (Int 0x8008), Adrp (2, Int 0)]);
      Expect.that ("adrp to bound label kept as fixup at moved offset",
                   grown = 1 andalso labelOffset l = SOME 12
                   andalso fixups = [{offset = 8, kind = ADR_PREL_PG_HI21, referent = ToLabel l, addend = 0}])
    end

  fun testMutabilityAndEmptyBytes () =
    let
      val b = B.new ()
      val () = B.emit (b, Nop)
      val () = B.bytes (b, Word8Vector.fromList [])
      val () = Expect.that ("empty bytes invalidates last", B.last b = NONE)
      val () = Expect.that ("drop after empty bytes refused", (B.drop b; false) handle Encode _ => true)

      val b2 = B.new () val l = B.newLabel b2
      val () = B.emit (b2, B (lab l))
      val r1 = B.finish b2
      val () = B.bind (b2, l)
      val r2 = B.finish b2
      val r3 = B.finish b2
    in
      Expect.that ("labelOffset snapshot immutable across later bind",
                   #labelOffset r1 l = NONE andalso #labelOffset r2 l = SOME 4);
      Expect.that ("repeated finish idempotent", #code r2 = #code r3 andalso #fixups r2 = #fixups r3)
    end

  fun testManyFixupsOrder () =
    let
      val b = B.new () val l = B.newLabel b
      val () = B.emit (b, Tbz (0, 0, Lab {label = l, add = 0x8000}))
      fun addPairs 200 = ()
        | addPairs i =
            (B.emit (b, Bl (Sym {sym = "s" ^ Int.toString i, add = 0, md = Plain}));
             B.data (b, ABS64, ToLabel l, i);
             addPairs (i + 1))
      val () = addPairs 0
      val () = B.bind (b, l)
      val {fixups, labelOffset, grown, ...} = B.finish b
      fun check (i, []) = i = 200
        | check (i, {offset = o1, kind = CALL26, referent = ToSymbol s, addend = 0}
                    :: {offset = o2, kind = ABS64, referent = ToLabel l', addend = a2} :: rest) =
            o1 = 8 + 12 * i andalso s = "s" ^ Int.toString i
            andalso o2 = 12 + 12 * i andalso l' = l andalso a2 = i
            andalso check (i + 1, rest)
        | check _ = false
    in
      Expect.that ("merged fixups sorted with moved offsets",
                   grown = 1 andalso labelOffset l = SOME 2408 andalso check (0, fixups))
    end

  fun testRefused () =
    let
      fun refused (what, f) = Expect.that (what, (f (); false) handle Encode _ => true)
      val b = B.new () val l = B.here b
    in
      refused ("a label bound twice", fn () => B.bind (b, l));
      refused ("an instruction taken away that is none", fn () => B.drop b);
      refused ("another buffer's label", fn () => B.emit (b, B (lab 9)));
      refused ("a negative label", fn () => B.emit (b, B (lab ~1)));
      refused ("a datum of an instruction's kind", fn () => B.data (b, CALL26, ToLabel l, 0))
    end

  val tests =
    Test.describe "aarch64/buffer"
      [Test.it "near" testNear, Test.it "bit" testBit, Test.it "far" testFar, Test.it "fixups" testFixups,
       Test.it "last" testLast, Test.it "always-branch" testAlwaysBranch, Test.it "adr-special" testAdrSpecial,
       Test.it "exact-bounds" testExactBounds, Test.it "adrp-label" testAdrpLabel,
       Test.it "mutability" testMutabilityAndEmptyBytes, Test.it "many-fixups" testManyFixupsOrder,
       Test.it "refused" testRefused]
end

structure A64BufferMain = Main (struct val name = "aarch64/buffer" val tests = A64BufferTests.tests end)
val () = A64BufferMain.main ()
