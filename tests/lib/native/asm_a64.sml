(* libraries: test/unit binary x64 aarch64 native *)
(* Unit tests of NativeAsmA64 (docs/plans/performance/ir-and-optimization.md,
   M21): what the neutral level's operations are on AArch64 where they are
   not one instruction each -- an offset or an immediate no field holds, a
   copy and the operation on it made one, a test and the jump on it made
   one -- and that a label or another instruction between keeps them apart.
   The whole level runs in the native code of tests/aot (the suite
   aot-aarch64). *)
structure NativeAsmA64Tests =
struct
  open A64
  structure N = NativeAsmA64

  fun code f = let val a = N.new () in f a; #code (A64Buffer.finish a) end
  fun is (what, instrs, f) =
    let
      val v = code f
      fun word i = if 4 * i < Word8Vector.length v then SOME (Binary.getU32LE (v, 4 * i)) else NONE
    in
      Expect.eq Int.toString (what ^ ": how many", List.length instrs, fn () => Word8Vector.length v div 4);
      ignore (List.foldl (fn (i, k) => (Expect.eq (fn NONE => "none" | SOME w => Word32.toString w)
                                                  (what ^ ": " ^ toString i, SOME (#1 (encode i)), fn () => word k); k + 1)) 0 instrs)
    end
  fun mov (d, s) = Logic (ORR, X, d, zr, Reg s)

  fun testOffsets () =
    (is ("in the instruction", [Mem (LDRX, 1, Off (2, 32760)), Mem (LDRX, 1, Off (2, ~8)), Mem (STRB, 3, Off (2, 4095))],
         fn a => (N.ld64 (a, 1, 2, 32760); N.ld64 (a, 1, 2, ~8); N.st8 (a, 2, 4095, 3)));
     is ("past it, through x16", [Wide (MOVZ, X, 16, 32768, 0), Mem (LDRX, 1, Index (2, 16, UXTX, false))],
         fn a => N.ld64 (a, 1, 2, 32768));
     is ("an element", [Arith (ADD, X, 17, 2, Shifted (3, LSL, 3)), Mem (LDRX, 1, Off (17, 8))], fn a => N.ld64x (a, 1, 2, 3, 8, 8));
     is ("a small number stored", [Mem (STRX, 31, Off (2, 0)), Wide (MOVZ, X, 17, 5, 0), Mem (STRW, 17, Off (2, 8))],
         fn a => (N.st64i (a, 2, 0, 0); N.st32i (a, 2, 8, 5))))

  fun testImmediates () =
    (is ("added", [Arith (ADDS, X, 1, 1, Imm 4095), Arith (SUBS, X, 1, 1, Imm 7), Arith (ADDS, X, 1, 1, ImmHi 2)],
         fn a => (N.addRI (a, 1, 4095); N.addRI (a, 1, ~7); N.addRI (a, 1, 8192)));
     is ("compared", [Arith (SUBS, X, zr, 1, Imm 9), Arith (ADDS, X, zr, 1, Imm 9)], fn a => (N.cmpRI (a, 1, 9); N.cmpRI (a, 1, ~9)));
     is ("through x16", [Wide (MOVZ, X, 16, 5000, 0), Arith (SUBS, X, zr, 1, Reg 16)], fn a => N.cmpRI (a, 1, 5000));
     is ("a mask", [Logic (AND, X, 1, 1, Mask (valOf (bitmask (X, Word64.fromInt ~2097152))))], fn a => N.andRI (a, 1, ~2097152));
     is ("no mask", [Wide (MOVZ, X, 16, 5, 0), Logic (ORR, X, 1, 1, Reg 16)], fn a => N.orRI (a, 1, 5)))

  fun testCopies () =
    (is ("a copy added to", [Arith (ADDS, X, 1, 2, Reg 3)], fn a => (N.movRR (a, 1, 2); N.addRR (a, 1, 3)));
     is ("to itself", [Arith (ADDS, X, 1, 2, Reg 2)], fn a => (N.movRR (a, 1, 2); N.addRR (a, 1, 1)));
     is ("shifted, negated, subtracted from by a number",
         [Field (SBFM, X, 1, 2, 1, 63), Arith (SUBS, X, 4, zr, Reg 5), Arith (SUBS, X, 6, 7, Imm 2)],
         fn a => (N.movRR (a, 1, 2); N.sarRI (a, 1, 1); N.movRR (a, 4, 5); N.neg (a, 4); N.movRR (a, 6, 7); N.subRI (a, 6, 2)));
     is ("a copy that something else follows stays", [mov (1, 2), Arith (ADDS, X, 3, 3, Reg 1)],
         fn a => (N.movRR (a, 1, 2); N.addRR (a, 3, 1)));
     is ("and one a label follows", [mov (1, 2), Arith (ADDS, X, 1, 1, Reg 3)],
         fn a => (N.movRR (a, 1, 2); N.bind (a, N.label a); N.addRR (a, 1, 3)));
     is ("a copy from xzr is not fused into sp", [mov (1, 31), Arith (ADDS, X, 1, 1, Imm 5)],
         fn a => (N.movRR (a, 1, 31); N.addRI (a, 1, 5)));
     is ("addMI sets flags",
         [Mem (LDRX, 17, Off (2, 8)), Arith (ADDS, X, 17, 17, Imm 1), Mem (STRX, 17, Off (2, 8)),
          Mem (LDRX, 17, Off (2, 8)), Arith (SUBS, X, 17, 17, Imm 1), Mem (STRX, 17, Off (2, 8))],
         fn a => (N.addMI (a, 2, 8, 1); N.addMI (a, 2, 8, ~1)));
     let
       val v = code (fn a => N.addRI (a, 1, ~1073741824))
       val last = Binary.getU32LE (v, Word8Vector.length v - 4)
     in
       Expect.eq Word32.toString ("addRI at 31-bit minInt ends with ADDS x1, x1, x16",
                                  #1 (encode (Arith (ADDS, X, 1, 1, Reg 16))), fn () => last)
     end)

  fun testJumps () =
    let
      fun jump (test, c) a = let val l = N.label a in test a; N.jcc (a, c, l); N.bind (a, l) end
      val on = Int 4
    in
      is ("a comparison with 0", [Cbz (X, 1, on)], jump (fn a => N.cmpRI (a, 1, 0), N.Equal));
      is ("a test of a bit", [Tbnz (1, 0, on)], jump (fn a => N.testRI (a, 1, 1), N.NotEqual));
      is ("of the bit of 2^40", [Tbz (1, 40, on)], jump (fn a => N.emit (a, Logic (ANDS, X, zr, 1, Mask (valOf (bitmask (X, 0wx10000000000))))), N.Equal));
      is ("a test of the whole", [Cbnz (X, 1, on)], jump (fn a => N.testRR (a, 1, 1), N.NotEqual));
      is ("of the sign", [Tbnz (1, 63, on)], jump (fn a => N.testRR (a, 1, 1), N.Sign));
      is ("an order is a comparison", [Arith (SUBS, X, zr, 1, Imm 0), Bcond (LT, on)], jump (fn a => N.cmpRI (a, 1, 0), N.Less));
      is ("a mask of two bits", [Logic (ANDS, X, zr, 1, Mask (valOf (bitmask (X, 0w3)))), Bcond (EQ, on)],
          jump (fn a => N.testRI (a, 1, 3), N.Equal));
      is ("a word of memory", [Mem (LDRX, 17, Off (2, 8)), Cbnz (X, 17, on)], jump (fn a => N.cmpMI (a, 2, 8, 0), N.NotEqual));
      is ("a product past 64 bits",
          [High (SMULH, 17, 1, 2), Mul (MADD, X, 1, 1, 2, zr), Arith (SUBS, X, zr, 17, Shifted (1, ASR, 63)), Bcond (NE, on)],
          fn a => let val l = N.label a in N.mulJo (a, 1, 2, l); N.bind (a, l) end);
      is ("cmp sp, #0 is not fused into cbz xzr",
          [Arith (SUBS, X, zr, sp, Imm 0), Bcond (EQ, on)],
          jump (fn a => N.emit (a, Arith (SUBS, X, zr, sp, Imm 0)), N.Equal));
      is ("cmp wsp, #0 is not fused into cbnz wzr",
          [Arith (SUBS, W, zr, sp, Imm 0), Bcond (NE, on)],
          jump (fn a => N.emit (a, Arith (SUBS, W, zr, sp, Imm 0)), N.NotEqual))
    end

  (* for the one worker a VM has on this machine *)
  fun testShared () =
    (is ("exchanged", [Mem (LDRX, 17, Off (2, 8)), Mem (STRX, 3, Off (2, 8)), mov (3, 17)], fn a => N.xchgMR (a, 2, 8, 3));
     is ("compared and swapped",
         [Mem (LDRX, 17, Off (2, 8)), Arith (SUBS, X, zr, 0, Reg 17), Bcond (NE, Int 8), Mem (STRX, 3, Off (2, 8)), mov (0, 17)],
         fn a => N.casMR (a, 2, 8, 0, 3)))

  (* an object's header, written as one number of 32 bits, whose upper half is
     the constructor's tag, up to 65535: past an int of 31 bits, or of 32 *)
  fun testHeader () =
    let
      fun x64 contag =
        let val a = NativeAsm.new () val slow = NativeAsm.label a
        in
          NativeSequences.alloc (a, 3, contag, 1, X64.rax, slow); NativeAsm.bind (a, slow);
          Hex.encode (#code (X64Buffer.finish (a, fn _ => true)))
        end
      fun a64 contag =
        Hex.encode (code (fn a => let val slow = N.label a in NativeSequencesA64.alloc (a, 3, contag, 1, 1, slow); N.bind (a, slow) end))
      fun word i = let val w = #1 (encode i) in Hex.encode (Word8Vector.tabulate (4, fn k => Word8.fromLarge (Word32.toLarge (Word32.>> (w, Word.fromInt (8 * k)))))) end
      fun has (what, part, whole) = Expect.check (what, fn () => String.isSubstring part whole)
    in
      List.app (fn (contag, bytes) =>
                  (has ("x86-64, " ^ Int.toString contag, "0300" ^ bytes ^ "c7", x64 contag);
                   has ("AArch64, " ^ Int.toString contag, word (Wide (MOVK, X, 17, contag, 16)), a64 contag)))
               [(16383, "ff3f"), (16384, "0040"), (32767, "ff7f"), (32768, "0080"), (65535, "ffff")]
    end

  val tests =
    Test.describe "native/asm_a64"
      [Test.it "offsets" testOffsets, Test.it "immediates" testImmediates, Test.it "copies" testCopies, Test.it "jumps" testJumps,
       Test.it "shared" testShared, Test.it "a header" testHeader]
end

structure NativeAsmA64Main = Main (struct val name = "native/asm_a64" val tests = NativeAsmA64Tests.tests end)
val () = NativeAsmA64Main.main ()
