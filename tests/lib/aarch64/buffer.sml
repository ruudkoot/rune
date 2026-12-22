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

  fun testRefused () =
    let
      fun refused (what, f) = Expect.that (what, (f (); false) handle Encode _ => true)
      val b = B.new () val l = B.here b
    in
      refused ("a label bound twice", fn () => B.bind (b, l));
      refused ("an instruction taken away that is none", fn () => B.drop b);
      refused ("another buffer's label", fn () => B.emit (b, B (lab 9)));
      refused ("a datum of an instruction's kind", fn () => B.data (b, CALL26, ToLabel l, 0))
    end

  val tests =
    Test.describe "aarch64/buffer"
      [Test.it "near" testNear, Test.it "bit" testBit, Test.it "far" testFar, Test.it "fixups" testFixups,
       Test.it "last" testLast, Test.it "refused" testRefused]
end

structure A64BufferMain = Main (struct val name = "aarch64/buffer" val tests = A64BufferTests.tests end)
val () = A64BufferMain.main ()
