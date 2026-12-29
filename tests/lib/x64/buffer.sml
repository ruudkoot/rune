(* libraries: test/unit binary x64 *)
(* Unit tests of X64Buffer (docs/plans/performance/ir-and-optimization.md,
   M12): jumps relaxed as GNU as relaxes them, alignment fills, labels
   resolved, and the fixups left for a linker. *)
structure X64BufferTests =
struct
  open X64
  structure B = X64Buffer

  val z = IntInf.fromInt 0
  fun lab l = Lab {label = l, add = z}
  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  fun code b = #code (B.finish (b, fn _ => true))
  fun hex v = String.concatWith " " (List.map (fn w => StringCvt.padLeft #"0" 2 (Word8.toString w))
                                               (Word8Vector.foldr op:: [] v))
  val eqBytes = Expect.equal (op =, hex)

  fun testRet () =
    let val b = B.new () in B.emit (b, Ret); eqBytes ("ret", bytes [0xC3], fn () => code b) end

  fun testBackward () =
    let val b = B.new () val l = B.newLabel b
    in B.bind (b, l); B.emit (b, Nop); B.jump (b, NONE, lab l);
       eqBytes ("a jump back over a nop is short", bytes [0x90, 0xEB, 0xFD], fn () => code b)
    end

  fun testForwardLong () =
    let val b = B.new () val l = B.newLabel b
    in
      B.jump (b, SOME Equal, lab l); B.zeros (b, 200); B.bind (b, l); B.emit (b, Ret);
      Expect.that ("a jcc over 200 bytes is long: 0f 84 c8 00 00 00",
                   Word8VectorSlice.vector (Word8VectorSlice.slice (code b, 0, SOME 6)) = bytes [0x0F, 0x84, 200, 0, 0, 0])
    end

  fun testForwardShort () =
    let val b = B.new () val l = B.newLabel b
    in
      B.jump (b, SOME NotEqual, lab l); B.zeros (b, 127); B.bind (b, l);
      Expect.that ("a jcc over 127 bytes is short",
                   Word8VectorSlice.vector (Word8VectorSlice.slice (code b, 0, SOME 2)) = bytes [0x75, 127])
    end

  fun testGrowth () =
    (* the first jump reaches only while the second is short; the second
       grows (over 130 bytes), so the first does too *)
    let val b = B.new () val l1 = B.newLabel b val l2 = B.newLabel b
        val () = (B.jump (b, NONE, lab l1); B.zeros (b, 120); B.jump (b, NONE, lab l2); B.zeros (b, 130);
                  B.bind (b, l1); B.bind (b, l2))
        val {code, short, long, passes, ...} = B.finish (b, fn _ => true)
    in
      Expect.that ("both jumps long", short = 0 andalso long = 2 andalso passes >= 2);
      Expect.that ("the first jumps to the end", Word8VectorSlice.vector (Word8VectorSlice.slice (code, 0, SOME 5))
                                                 = bytes [0xE9, 120 + 5 + 130, 0, 0, 0])
    end

  fun testAlign () =
    let val b = B.new ()
    in B.emit (b, Ret); B.align (b, 8, B.Nops);
       eqBytes ("seven bytes of NOP after an instruction", bytes [0xC3, 0x0F, 0x1F, 0x80, 0, 0, 0, 0], fn () => code b)
    end

  fun testAlignAfterData () =
    let val b = B.new ()
    in B.bytes (b, bytes [1]); B.align (b, 4, B.Nops);
       eqBytes ("after data a one-byte NOP first", bytes [1, 0x90, 0x66, 0x90], fn () => code b)
    end

  fun testZeros () =
    let val b = B.new ()
    in B.bytes (b, bytes [1, 2, 3]); B.align (b, 8, B.Zeros);
       eqBytes ("zero fill", bytes [1, 2, 3, 0, 0, 0, 0, 0], fn () => code b)
    end

  fun testLea () =
    let val b = B.new () val l = B.newLabel b
    in B.emit (b, Lea (Q, Rip (lab l), 0)); B.bind (b, l); B.emit (b, Ret);
       eqBytes ("lea of the next label is resolved", bytes [0x48, 0x8D, 0x05, 0, 0, 0, 0, 0xC3], fn () => code b)
    end

  fun testKept () =
    let
      val b = B.new () val l = B.newLabel b
      val () = (B.jump (b, NONE, lab l); B.bind (b, l); B.emit (b, Call (Near (lab l))))
      val {code, fixups, ...} = B.finish (b, fn _ => false)
    in
      Expect.that ("a refused fixup is kept, at its final offset",
                   case fixups of
                     [{offset = 3, kind = PLT32, referent = ToLabel 0, addend, branch = true}] => addend = IntInf.fromInt ~4
                   | _ => false);
      eqBytes ("the jump is short all the same", bytes [0xEB, 0x00, 0xE8, 0, 0, 0, 0], fn () => code)
    end

  fun testExternal () =
    let
      val b = B.new () val l = B.newLabel b val u = B.newLabel b
      val () = (B.jump (b, NONE, lab l); B.bind (b, l); B.external (b, l); B.jump (b, SOME Less, lab u))
      val {code, fixups, labelOffset, ...} = B.finish (b, fn _ => true)
    in
      Expect.that ("jumps to an external and to an unbound label stay long, as fixups",
                   Word8Vector.length code = 11
                   andalso (case fixups of
                              [{offset = 1, kind = PLT32, referent = ToLabel 0, branch = true, addend = a1},
                               {offset = 7, kind = PLT32, referent = ToLabel 1, branch = true, addend = a2}] =>
                                a1 = IntInf.fromInt ~4 andalso a2 = IntInf.fromInt ~4
                            | _ => false));
      Expect.that ("the external label still has its offset; the unbound none",
                   labelOffset l = SOME 5 andalso labelOffset u = NONE)
    end

  fun testData () =
    let
      val b = B.new () val l = B.newLabel b
      val () = (B.jump (b, NONE, lab l); B.bind (b, l); B.data (b, 8, lab l); B.data (b, 2, imm ~2))
      val {code, fixups, ...} = B.finish (b, fn _ => true)
    in
      Expect.that ("a datum of a label is an ABS64 fixup after the short jump",
                   case fixups of [{offset = 2, kind = ABS64, referent = ToLabel 0, ...}] => true | _ => false);
      eqBytes ("the bytes", bytes [0xEB, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xFE, 0xFF], fn () => code)
    end

  fun testErrors () =
    let val b = B.new () val l = B.newLabel b
    in
      B.bind (b, l);
      Expect.that ("a label bound twice", (B.bind (b, l); false) handle Encode _ => true);
      Expect.that ("an alignment of 3", (B.align (b, 3, B.Nops); false) handle Encode _ => true);
      Expect.that ("an alignment of 0 or negative",
                   ((B.align (b, 0, B.Nops); false) handle Encode _ => true)
                   andalso ((B.align (b, ~4, B.Nops); false) handle Encode _ => true));
      Expect.that ("negative zeros", (B.zeros (b, ~1); false) handle Encode _ => true)
    end

  fun big s = valOf (IntInf.fromString s)
  fun slice (v, i, n) = Word8VectorSlice.vector (Word8VectorSlice.slice (v, i, SOME n))

  fun testRelaxStaleCum () =
    (* Matches GNU as 2.42: j0 expands 2->5, l1 has lk=1 == i of j1, true
       distance from j1 to l1 is -128 (fits short EB 80). *)
    let
      val b = B.new ()
      val l1 = B.newLabel b
      val lfar = B.newLabel b
      val () = (B.jump (b, NONE, lab lfar); B.bind (b, l1); B.zeros (b, 126);
                B.jump (b, NONE, lab l1); B.zeros (b, 100); B.bind (b, lfar); B.emit (b, Ret))
      val {code, short, long, labelOffset, ...} = B.finish (b, fn _ => true)
    in
      Expect.that ("one long jump and one short -128 backward jump",
                   short = 1 andalso long = 1 andalso Word8Vector.length code = 234);
      Expect.that ("exact label offsets", labelOffset l1 = SOME 5 andalso labelOffset lfar = SOME 233);
      eqBytes ("first jump is E9 E4 00 00 00", bytes [0xE9, 0xE4, 0x00, 0x00, 0x00], fn () => slice (code, 0, 5));
      eqBytes ("second jump is EB 80", bytes [0xEB, 0x80], fn () => slice (code, 131, 2))
    end

  fun testBoundaries () =
    let
      fun fwd (c, n) =
        let val b = B.new () val l = B.newLabel b
        in B.jump (b, c, lab l); B.zeros (b, n); B.bind (b, l); B.finish (b, fn _ => true) end
      fun bwd (c, n) =
        let val b = B.new () val l = B.here b
        in B.zeros (b, n); B.jump (b, c, lab l); B.finish (b, fn _ => true) end
      val fJmpShort = fwd (NONE, 127)
      val fJmpLong = fwd (NONE, 128)
      val fJccLong = fwd (SOME Equal, 128)
      val bJmpShort = bwd (NONE, 126)
      val bJmpLong = bwd (NONE, 127)
      val bJccShort = bwd (SOME Equal, 126)
      val bJccLong = bwd (SOME Equal, 127)
    in
      eqBytes ("forward jmp +127 short", bytes [0xEB, 0x7F], fn () => slice (#code fJmpShort, 0, 2));
      eqBytes ("forward jmp +128 long", bytes [0xE9, 0x80, 0, 0, 0], fn () => slice (#code fJmpLong, 0, 5));
      eqBytes ("forward jcc +128 long", bytes [0x0F, 0x84, 0x80, 0, 0, 0], fn () => slice (#code fJccLong, 0, 6));
      eqBytes ("backward jmp -128 short", bytes [0xEB, 0x80], fn () => slice (#code bJmpShort, 126, 2));
      eqBytes ("backward jmp -129 long", bytes [0xE9, 0x7C, 0xFF, 0xFF, 0xFF], fn () => slice (#code bJmpLong, 127, 5));
      eqBytes ("backward jcc -128 short", bytes [0x74, 0x80], fn () => slice (#code bJccShort, 126, 2));
      eqBytes ("backward jcc -129 long", bytes [0x0F, 0x84, 0x7B, 0xFF, 0xFF, 0xFF],
               fn () => slice (#code bJccLong, 127, 6))
    end

  fun testLargeAddend () =
    let
      val b1 = B.new ()
      val extL = B.newLabel b1
      val () = (B.external (b1, extL);
                B.jump (b1, NONE, Lab {label = extL, add = big "~1073741824"});
                B.jump (b1, SOME Equal, Lab {label = extL, add = big "2000000000"}))
      val {fixups, ...} = B.finish (b1, fn _ => true)

      val b2 = B.new ()
      val l2 = B.here b2
      val () = (B.zeros (b2, 200); B.jump (b2, NONE, Lab {label = l2, add = IntInf.fromInt 100}))
      val r2 = B.finish (b2, fn _ => true)

      val b3 = B.new ()
      val l3 = B.here b3
      val () = B.jump (b3, NONE, Lab {label = l3, add = big "3000000000"})

      val b4 = B.new ()
      val l4 = B.here b4
      val () = B.emit (b4, Lea (Q, Rip (Lab {label = l4, add = big "3000000000"}), rax))

      val b5 = B.new ()
      val l5 = B.newLabel b5
      val () = (B.emit (b5, Jmp (Short (lab l5))); B.zeros (b5, 127); B.bind (b5, l5))
      val r5 = B.finish (b5, fn _ => true)

      val b6 = B.new ()
      val l6 = B.newLabel b6
      val () = (B.emit (b6, Jmp (Short (lab l6))); B.zeros (b6, 128); B.bind (b6, l6))
    in
      Expect.that ("external jumps with 31-bit boundary and >31-bit addends do not overflow",
                   case fixups of
                     [{offset = 1, kind = PLT32, referent = ToLabel 0, addend = a1, branch = true},
                      {offset = 7, kind = PLT32, referent = ToLabel 0, addend = a2, branch = true}] =>
                       a1 = big "~1073741828" andalso a2 = big "1999999996"
                   | _ => false);
      eqBytes ("bound jump with addend landing within short range stays short",
               bytes [0xEB, 0x9A], fn () => slice (#code r2, 200, 2));
      Expect.that ("resolved long jump out of signed 32-bit range raises Encode",
                   (ignore (B.finish (b3, fn _ => true)); false) handle Encode _ => true);
      Expect.that ("resolved PC32 fixup out of signed 32-bit range raises Encode",
                   (ignore (B.finish (b4, fn _ => true)); false) handle Encode _ => true);
      eqBytes ("explicit short jump over 127 bytes resolves", bytes [0xEB, 0x7F], fn () => slice (#code r5, 0, 2));
      Expect.that ("explicit short jump over 128 bytes raises Encode",
                   (ignore (B.finish (b6, fn _ => true)); false) handle Encode _ => true)
    end

  fun testLabelOffsetImmutable () =
    let
      val b = B.new ()
      val l0 = B.here b
      val l1 = B.newLabel b
      val r1 = B.finish (b, fn _ => true)
      val () = (B.emit (b, Nop); B.align (b, 16, B.Nops); B.bind (b, l1))
      val r2 = B.finish (b, fn _ => true)
    in
      Expect.that ("first finish labelOffset is unaffected by later buffer mutations",
                   #labelOffset r1 l0 = SOME 0 andalso #labelOffset r1 l1 = NONE
                   andalso #labelOffset r1 (~1) = NONE andalso #labelOffset r1 99 = NONE);
      Expect.that ("second finish sees newly bound label",
                   #labelOffset r2 l0 = SOME 0 andalso #labelOffset r2 l1 = SOME 16)
    end

  fun testEmptyDataAlign () =
    let
      val b = B.new ()
      val () = (B.emit (b, Ret); B.bytes (b, Word8Vector.fromList []); B.zeros (b, 0);
                B.align (b, 1, B.Nops); B.align (b, 8, B.Nops))
    in
      eqBytes ("empty bytes/zeros do not force 1-byte NOP before align",
               bytes [0xC3, 0x0F, 0x1F, 0x80, 0, 0, 0, 0], fn () => code b)
    end

  fun testValidation () =
    let
      val b = B.new ()
      val () = B.emit (b, Nop)
      fun fails f = (f (); false) handle Encode _ => true
      val ext = Sym {sym = "f", add = z, md = Plain}
      val b2 = B.new ()
      val () = (B.emit (b2, Jmp (Short ext)); B.emit (b2, Jcc (Equal, Short ext)))
      val {fixups, ...} = B.finish (b2, fn _ => true)
    in
      Expect.that ("emit rejects invalid labels without modifying buffer",
                   fails (fn () => B.emit (b, Lea (Q, Rip (Lab {label = ~1, add = z}), rax)))
                   andalso fails (fn () => B.emit (b, Lea (Q, Rip (Lab {label = 10, add = z}), rax)))
                   andalso fails (fn () => B.emit (b, Lea (Q, Rip (Lab {label = 999, add = z}), rax)))
                   andalso code b = bytes [0x90]);
      Expect.that ("data rejects bad width, out-of-range int, and non-Plain modifiers",
                   fails (fn () => B.data (b, 3, imm 0))
                   andalso fails (fn () => B.data (b, 1, imm 256))
                   andalso fails (fn () => B.data (b, 1, imm ~129))
                   andalso fails (fn () => B.data (b, 2, imm 65536))
                   andalso fails (fn () => B.data (b, 4, Int (big "4294967296")))
                   andalso fails (fn () => B.data (b, 4, Sym {sym = "f", add = z, md = AtPlt})));
      Expect.that ("short jmp and jcc emit fixups with branch = true",
                   case fixups of
                     [{offset = 1, kind = PC8, branch = true, ...},
                      {offset = 3, kind = PC8, branch = true, ...}] => true
                   | _ => false)
    end

  fun testManyFixups () =
    let
      val b = B.new ()
      val ls = List.tabulate (100, fn _ => let val l = B.newLabel b in B.external (b, l); l end)
      val ext = Sym {sym = "g", add = z, md = Plain}
      fun loop 0 = ()
        | loop k =
            (B.jump (b, NONE, lab (List.nth (ls, k mod 100)));
             B.emit (b, Call (Near ext));
             loop (k - 1))
      val () = loop 1000
      val {fixups, long, ...} = B.finish (b, fn _ => true)
      fun sorted ([] : B.fixup list) = true
        | sorted [_] = true
        | sorted (x :: (rest as y :: _)) = #offset x < #offset y andalso sorted rest
    in
      Expect.that ("2000 merged fixups sorted strictly by offset",
                   long = 1000 andalso List.length fixups = 2000 andalso sorted fixups)
    end

  val tests =
    Test.describe "x64/buffer"
      [Test.it "ret" testRet, Test.it "backward" testBackward, Test.it "forward-long" testForwardLong,
       Test.it "forward-short" testForwardShort, Test.it "growth" testGrowth, Test.it "align" testAlign,
       Test.it "align-after-data" testAlignAfterData, Test.it "zeros" testZeros, Test.it "lea" testLea,
       Test.it "kept" testKept, Test.it "external" testExternal, Test.it "data" testData,
       Test.it "errors" testErrors, Test.it "relax-stale-cum" testRelaxStaleCum,
       Test.it "boundaries" testBoundaries, Test.it "large-addend" testLargeAddend,
       Test.it "label-offset-immutable" testLabelOffsetImmutable,
       Test.it "empty-data-align" testEmptyDataAlign, Test.it "validation" testValidation,
       Test.it "many-fixups" testManyFixups]
end

structure X64BufferMain = Main (struct val name = "x64/buffer" val tests = X64BufferTests.tests end)
val () = X64BufferMain.main ()
