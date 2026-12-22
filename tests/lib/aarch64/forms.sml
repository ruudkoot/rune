(* libraries: test/unit binary digest aarch64 *)
(* The differential test of lib/aarch64 (docs/plans/performance/ir-and-optimization.md,
   M21), lib/x64's in kind (tests/lib/x64/forms.sml): every instruction form
   with a range of operands, printed as text and encoded by A64, a word
   each.

   As a suite it checks the words against those GNU as 2.42 and LLVM 18 made
   of the same text (their SHA-256, the same of both), and that a logical
   immediate of every pattern the machine has is found again. With
   arguments it is the driver that made them:

     forms gen OUT         writes OUT.s, an instruction a line, and OUT.mine,
                           their words; then aarch64-linux-gnu-as OUT.s, or
                           llvm-mc -triple=aarch64-linux-gnu -filetype=obj
     forms check OUT THEM  compares OUT.mine with THEM (the .text of OUT.s as
                           an assembler made it: objcopy -O binary) and
                           prints every word that differs, then a summary *)
structure A64Forms =
struct
  open A64

  val regs = [0, 1, 7, 15, 16, 28, 30, 31]
  val few = [0, 9, 31]
  val vregs = [0, 1, 7, 8, 31]
  val sizes = [W, X]
  val fsizes = [S, D]
  val conds = [EQ, NE, HS, LO, MI, PL, VS, VC, HI, LS, GE, LT, GT, LE, AL]
  fun sym md = Sym {sym = "ext", add = 0, md = md}
  val ext = sym Plain
  val ext8 = Sym {sym = "ext", add = 8, md = Plain}

  val acc : instr list ref = ref []
  fun add i = acc := i :: !acc
  fun each xs f = List.app f xs

  (* the logical immediates: every one, by its fields *)
  fun masks size =
    let
      fun element (e, high) =
        List.concat (List.tabulate (e - 1, fn n => List.tabulate (e, fn r => high + 64 * r + n)))
      val narrow = [(2, 0x3C), (4, 0x38), (8, 0x30), (16, 0x20), (32, 0)]
    in List.concat (List.map element (case size of X => (64, 0x1000) :: narrow | W => narrow)) end
  fun every (k, xs) =
    let fun go (_, []) = [] | go (i, x :: rest) = if i mod k = 0 then x :: go (i + 1, rest) else go (i + 1, rest)
    in go (0, xs) end

  fun gen () =
    let
      val ariths = [ADD, ADDS, SUB, SUBS]
      val logics = [AND, ORR, EOR, ANDS, BIC, ORN, EON, BICS]
      val loads = [LDRB, LDRH, LDRW, LDRX, LDRSBX, LDRSHX, LDRSW, STRB, STRH, STRW, STRX, LDRS, LDRD, LDRQ, STRS, STRD, STRQ]
      fun width a = case a of
                      LDRB => 1 | LDRSBX => 1 | STRB => 1 | LDRH => 2 | LDRSHX => 2 | STRH => 2
                    | LDRW => 4 | LDRSW => 4 | STRW => 4 | LDRS => 4 | STRS => 4 | LDRQ => 16 | STRQ => 16 | _ => 8
      fun most size = case size of X => 63 | W => 31
    in
      acc := [];
      each ariths (fn a => each sizes (fn s =>
        (each regs (fn d => each regs (fn n =>
           (each regs (fn m => add (Arith (a, s, d, n, Reg m)));
            each [0, 1, 2047, 4095] (fn k => (add (Arith (a, s, d, n, Imm k)); add (Arith (a, s, d, n, ImmHi k)))))));
         each few (fn d => each few (fn n => each few (fn m =>
           (each [LSL, LSR, ASR] (fn h => each [1, 2, most s] (fn k => add (Arith (a, s, d, n, Shifted (m, h, k)))));
            each [UXTB, UXTH, UXTW, UXTX, SXTB, SXTH, SXTW, SXTX] (fn x =>
              each [0, 1, 4] (fn k => add (Arith (a, s, d, n, Extended (m, x, k)))))))))))); 
      each few (fn d => each few (fn n =>
        (add (Arith (ADD, X, d, n, Low ext)); add (Arith (ADD, X, d, n, Low ext8));
         add (Arith (ADD, X, d, n, Low (sym AtTprelHi))); add (Arith (ADD, X, d, n, Low (sym AtTprelLo))))));
      each logics (fn l => each sizes (fn s =>
        (each regs (fn d => each regs (fn n => each regs (fn m => add (Logic (l, s, d, n, Reg m)))));
         each few (fn d => each few (fn n => each few (fn m =>
           each [LSL, LSR, ASR, ROR] (fn h => each [1, 17, most s] (fn k => add (Logic (l, s, d, n, Shifted (m, h, k)))))))))));
      each [AND, ORR, EOR, ANDS] (fn l => each sizes (fn s =>
        each few (fn d => each few (fn n => each (every (37, masks s)) (fn k => add (Logic (l, s, d, n, Mask k)))))));
      each sizes (fn s => each (masks s) (fn k => add (Logic (AND, s, 3, 4, Mask k))));
      each [MOVZ, MOVN, MOVK] (fn h => each sizes (fn s => each regs (fn d => each [0, 1, 0x1234, 65535] (fn k =>
        each (case s of X => [0, 16, 32, 48] | W => [0, 16]) (fn by => add (Wide (h, s, d, k, by)))))));
      each [SBFM, BFM, UBFM] (fn f => each sizes (fn s => each few (fn d => each few (fn n =>
        each [0, 1, 8, most s] (fn r => each [0, 1, 7, most s - 1, most s] (fn k => add (Field (f, s, d, n, r, k))))))));
      each sizes (fn s => each few (fn d => each few (fn n => each few (fn m => each [0, 1, most s] (fn k => add (Extr (s, d, n, m, k)))))));
      each [UDIV, SDIV, LSLV, LSRV, ASRV, RORV] (fn t => each sizes (fn s =>
        each regs (fn d => each few (fn n => each few (fn m => add (Two (t, s, d, n, m)))))));
      each [RBIT, REV16, REV32, REV, CLZ, CLS] (fn t => each sizes (fn s =>
        if t = REV32 andalso s = W then () else each regs (fn d => each regs (fn n => add (One (t, s, d, n))))));
      each [MADD, MSUB] (fn t => each sizes (fn s =>
        each few (fn d => each few (fn n => each few (fn m => each regs (fn a => add (Mul (t, s, d, n, m, a))))))));
      each [SMULH, UMULH] (fn t => each regs (fn d => each few (fn n => each few (fn m => add (High (t, d, n, m))))));
      each [CSEL, CSINC, CSINV, CSNEG] (fn t => each sizes (fn s => each conds (fn c =>
        each few (fn d => each few (fn n => add (Select (t, s, d, n, 5, c)))))));
      each [CCMP, CCMN] (fn t => each sizes (fn s => each [EQ, LT, AL] (fn c => each few (fn n =>
        (each few (fn m => each [0, 5, 15] (fn f => add (CondCompare (t, s, n, Reg m, f, c))));
         each [0, 17, 31] (fn k => add (CondCompare (t, s, n, Imm k, 8, c))))))));
      each loads (fn a =>
        let val w = width a
        in
          each few (fn t => each [0, 13, 31] (fn b =>
            (each [0, w, 255 * w, 4095 * w, 1, ~1, ~w, ~256, 255] (fn k => add (Mem (a, t, Off (b, k))));
             add (Mem (a, t, At (b, ext)));
             each [~256, ~16, 1, 255] (fn k => (add (Mem (a, t, Pre (if b = t then 5 else b, k))); add (Mem (a, t, Post (if b = t then 5 else b, k)))));
             each few (fn m => each [UXTW, UXTX, SXTW, SXTX] (fn x => each [true, false] (fn f => add (Mem (a, t, Index (b, m, x, f)))))))))
        end);
      add (Mem (LDRX, 3, At (4, sym AtGot)));
      each [(LDPW, 4), (LDPX, 8), (LDPD, 8), (LDPQ, 16), (STPW, 4), (STPX, 8), (STPD, 8), (STPQ, 16)] (fn (p, w) =>
        each [(0, 1), (9, 30), (31, 8)] (fn (t, t2) => each [5, 31] (fn b => each [0, w, 63 * w, ~64 * w] (fn k =>
          (add (Pair (p, t, t2, Off (b, k))); add (Pair (p, t, t2, Pre (b, k))); add (Pair (p, t, t2, Post (b, k))))))));
      each [LDRW, LDRX, LDRSW, LDRS, LDRD, LDRQ] (fn a => each few (fn t => each [Int 0, Int 8, Int ~4, Int 0xFFFFC, Int ~0x100000, ext] (fn v =>
        add (Literal (a, t, v)))));
      each few (fn d => (each [Int 0, Int 1, Int 7, Int ~1, Int 0xFFFFF, Int ~0x100000, ext] (fn v => add (Adr (d, v)));
                         add (Adrp (d, ext)); add (Adrp (d, ext8)); add (Adrp (d, sym AtGot))));
      each [B, Bl] (fn f => each [Int 0, Int 4, Int ~4, Int 0x7FFFFFC, Int ~0x8000000, ext, ext8] (fn v => add (f v)));
      each conds (fn c => each [Int 0, Int 0xFFFFC, Int ~0x100000, ext] (fn v => add (Bcond (c, v))));
      each [Cbz, Cbnz] (fn f => each sizes (fn s => each few (fn t => each [Int 8, Int 0xFFFFC, Int ~0x100000, ext] (fn v => add (f (s, t, v))))));
      each [Tbz, Tbnz] (fn f => each few (fn t => each [0, 1, 31, 32, 63] (fn k => each [Int 8, Int 0x7FFC, Int ~0x8000, ext] (fn v => add (f (t, k, v))))));
      each regs (fn r => (add (Br r); add (Blr r); add (Ret r)));
      add Nop; each [0, 1, 65535] (fn k => add (Brk k)); each [34, 36, 38, 20] (fn k => add (Hint k));
      each fsizes (fn z =>
        (each [FMOV, FABS, FNEG, FSQRT, FRINTN, FRINTP, FRINTM, FRINTZ, FRINTA, FRINTX, FRINTI] (fn t =>
           each vregs (fn d => each vregs (fn n => add (Fp1 (t, z, d, n)))));
         each [FMUL, FDIV, FADD, FSUB, FMAX, FMIN, FMAXNM, FMINNM, FNMUL] (fn t =>
           each vregs (fn d => each vregs (fn n => each vregs (fn m => add (Fp2 (t, z, d, n, m))))));
         each [FMADD, FMSUB, FNMADD, FNMSUB] (fn t => each [0, 31] (fn d => each [1, 30] (fn n => each [2, 29] (fn m => each [3, 28] (fn a =>
           add (Fp3 (t, z, d, n, m, a)))))));
         each vregs (fn n => (add (FcmpZero (z, n)); each vregs (fn m => (add (Fcmp (z, n, m)); each [EQ, GT, MI] (fn c => add (Fcsel (z, 6, n, m, c)))))));
         each (List.tabulate (256, fn k => k)) (fn k => add (FmovImm (z, k mod 32, k)));
         each vregs (fn a => each regs (fn r => (add (FmovToV (z, a, r)); add (FmovToG (z, r, a)))));
         each sizes (fn s => each vregs (fn a => each regs (fn r =>
           (each [FCVTNS, FCVTNU, FCVTPS, FCVTPU, FCVTMS, FCVTMU, FCVTZS, FCVTZU] (fn t => add (Fcvt (t, s, z, r, a)));
            each [SCVTF, UCVTF] (fn t => add (Icvt (t, s, z, a, r)))))))));
      each vregs (fn a => each vregs (fn b => (add (FcvtFp (D, S, a, b)); add (FcvtFp (S, D, a, b)))));
      List.rev (!acc)
    end

  fun stream forms =
    let val b = ByteBuf.new (4 * List.length forms)
    in List.app (fn i => ByteBuf.pushU32LE (b, #1 (encode i))) forms; ByteBuf.toVector b end

  val expectedForms = 60665
  val expectedSha256 = "6bb2a200c7db3c7751abfc8bd01d29fb80d0a50c5d549feda10ef91ae05c6293"

  fun writeGen out =
    let
      val forms = gen ()
      val s = TextIO.openOut (out ^ ".s")
      val () = List.app (fn i => TextIO.output (s, "\t" ^ toString i ^ "\n")) forms
      val () = TextIO.closeOut s
      val v = stream forms
      val m = BinIO.openOut (out ^ ".mine")
    in
      BinIO.output (m, v);
      BinIO.closeOut m;
      print (Int.toString (List.length forms) ^ " forms, sha256 " ^ Sha256.digestHex v ^ "\n")
    end

  fun readAll path = let val i = BinIO.openIn path in BinIO.inputAll i before BinIO.closeIn i end

  fun check (out, path) =
    let
      val mine = readAll (out ^ ".mine") and theirs = readAll path
      val bad = ref 0
      val forms = gen ()
      fun word (v, i) = if 4 * i + 4 <= Word8Vector.length v then Word32.toString (Binary.getU32LE (v, 4 * i)) else "none"
      fun one (i, ins) =
        let val a = word (mine, i) and b = word (theirs, i)
        in
          if a = b then ()
          else (bad := !bad + 1;
                if !bad <= 200 then print (toString ins ^ "\n  mine   " ^ a ^ "\n  theirs " ^ b ^ "\n") else ());
          i + 1
        end
      val _ = List.foldl (fn (ins, i) => one (i, ins)) 0 forms
      val () = if Word8Vector.length mine = Word8Vector.length theirs then () else (bad := !bad + 1; print "the lengths differ\n")
    in
      print (Int.toString (List.length forms) ^ " forms, " ^ Int.toString (!bad) ^ " differ\n");
      if !bad = 0 then () else OS.Process.exit OS.Process.failure
    end

  fun testStream () =
    let val forms = gen () val v = stream forms
    in
      Expect.eq Int.toString ("the forms", expectedForms, fn () => List.length forms);
      Expect.eq (fn s => s) ("the words are GNU as 2.42's and LLVM 18's", expectedSha256, fn () => Sha256.digestHex v)
    end

  fun testMasks () =
    (each sizes (fn s =>
       let val ks = masks s
       in
         Expect.that ("the logical immediates of " ^ (case s of X => "64" | W => "32") ^ " bits, found again",
                      List.all (fn k => bitmask (s, ofBitmask (s, k)) = SOME k) ks);
         Expect.eq Int.toString ("how many there are", case s of X => 5334 | W => 1302, fn () => List.length ks)
       end);
     each [(X, 0w0), (X, Word64.notb 0w0), (X, 0w5), (X, 0wx1234), (W, 0w0), (W, 0wxFFFFFFFF), (W, 0wx101)] (fn (s, v : Word64.word) =>
       Expect.that ("no immediate for 0x" ^ Word64.toString v, bitmask (s, v) = NONE)))

  (* the instructions of a number, worked out *)
  fun testLoad () =
    let
      fun value (is, v) =
        List.foldl (fn (i, v : Word64.word) =>
                      case i of
                        Wide (MOVZ, X, 7, k, by) => Word64.<< (Word64.fromInt k, Word.fromInt by)
                      | Wide (MOVN, X, 7, k, by) => Word64.notb (Word64.<< (Word64.fromInt k, Word.fromInt by))
                      | Wide (MOVK, X, 7, k, by) =>
                          Word64.orb (Word64.andb (v, Word64.notb (Word64.<< (0wxFFFF, Word.fromInt by))),
                                      Word64.<< (Word64.fromInt k, Word.fromInt by))
                      | Logic (ORR, X, 7, 31, Mask k) => ofBitmask (X, k)
                      | _ => raise Fail (toString i)) v is
      fun one (s, count) =
        let val n = valOf (IntInf.fromString s) val is = load (7, n)
        in
          Expect.eq Word64.toString (s, Word64.fromLargeInt n, fn () => value (is, 0w0));
          Expect.eq Int.toString (s ^ ", its instructions", count, fn () => List.length is)
        end
    in
      List.app one
        [("0", 1), ("1", 1), ("65535", 1), ("65536", 1), ("65537", 2), ("~1", 1), ("~65536", 1), ("~65537", 1), ("~65538", 2),
         ("4294967295", 1), ("4294967296", 1), ("305419896", 2), ("1311768467463790320", 4), ("2305843009213693952", 1),
         ("6148914691236517205", 1), ("~9223372036854775808", 1), ("18446744073709551615", 1), ("18446744069414584320", 1),
         ("9223372036854775807", 1), ("81985529216486895", 4), ("~81985529216486895", 4), ("18446744073424076799", 1)]
    end

  fun testRefused () =
    let
      fun refused (what, i) = Expect.that (what, (ignore (encode i); false) handle Encode _ => true)
    in
      refused ("an immediate past 12 bits", Arith (ADD, X, 0, 0, Imm 4096));
      refused ("a register 32", Arith (ADD, X, 32, 0, Imm 1));
      refused ("a branch to no instruction", B (Int 2));
      refused ("a conditional branch past its reach", Bcond (EQ, Int 0x100000));
      refused ("an offset between the forms", Mem (LDRX, 0, Off (1, 257)));
      refused ("a pair's offset past its reach", Pair (LDPX, 0, 1, Off (2, 512)));
      refused ("a word shifted by 32", Arith (ADD, W, 0, 0, Shifted (1, LSL, 32)))
    end

  (* a field filled as ELF for the Arm 64-bit Architecture says (5.7) *)
  fun testRelocate () =
    let
      fun n s = valOf (IntInf.fromString s)
      fun is (what, kind, i, place, value, j) =
        Expect.eq Word32.toString (what, #1 (encode j), fn () => relocate (kind, #1 (encode i), n place, n value))
      fun refused (what, kind, i, place, value) =
        Expect.that (what, (ignore (relocate (kind, #1 (encode i), n place, n value)); false) handle Encode _ => true)
    in
      is ("call26", CALL26, Bl ext, "4096", "0", Bl (Int ~4096));
      is ("jump26, over a field that is not zero", JUMP26, B (Int 4), "0", "134217724", B (Int 134217724));
      is ("condbr19", CONDBR19, Cbz (X, 3, ext), "8", "1048576", Cbz (X, 3, Int 1048568));
      is ("tstbr14", TSTBR14, Tbnz (3, 40, ext), "32768", "0", Tbnz (3, 40, Int ~32768));
      is ("adr", ADR_PREL_LO21, Adr (2, ext), "4", "9", Adr (2, Int 5));
      is ("adrp", ADR_PREL_PG_HI21, Adrp (2, ext), "8191", "20479", Adrp (2, Int 12288));
      is ("adrp back", ADR_GOT_PAGE, Adrp (2, sym AtGot), "8192", "4095", Adrp (2, Int ~8192));
      is ("add of the low bits", ADD_ABS_LO12_NC, Arith (ADD, X, 1, 2, Low ext), "0", "8193", Arith (ADD, X, 1, 2, Imm 1));
      is ("ldr of the low bits", LDST64_ABS_LO12_NC, Mem (LDRX, 1, At (2, ext)), "0", "12280", Mem (LDRX, 1, Off (2, 4088)));
      is ("the thread's block, high", TLSLE_ADD_TPREL_HI12, Arith (ADD, X, 1, 2, Low (sym AtTprelHi)), "0", "8195", Arith (ADD, X, 1, 2, ImmHi 2));
      is ("the thread's block, low", TLSLE_ADD_TPREL_LO12_NC, Arith (ADD, X, 1, 2, Low (sym AtTprelLo)), "0", "8195", Arith (ADD, X, 1, 2, Imm 3));
      Expect.eq Word32.toString ("prel32", 0wxFFFFFFF0, fn () => relocate (PREL32, 0w0, n "32", n "16"));
      refused ("a call past 128 MB", CALL26, Bl ext, "0", "134217728");
      refused ("a load of a doubleword at an odd place", LDST64_ABS_LO12_NC, Mem (LDRX, 1, At (2, ext)), "0", "4");
      refused ("a page past 4 GB", ADR_PREL_PG_HI21, Adrp (2, ext), "0", "4294967296")
    end

  fun testKinds () =
    Expect.that ("the kinds by their numbers",
                 List.all (fn k => fixkindOfCode (fixkindCode k) = SOME k)
                          [CALL26, JUMP26, CONDBR19, TSTBR14, LD_PREL_LO19, ADR_PREL_LO21, ADR_PREL_PG_HI21, ADD_ABS_LO12_NC,
                           LDST8_ABS_LO12_NC, LDST16_ABS_LO12_NC, LDST32_ABS_LO12_NC, LDST64_ABS_LO12_NC, LDST128_ABS_LO12_NC,
                           ADR_GOT_PAGE, LD64_GOT_LO12_NC, TLSLE_ADD_TPREL_HI12, TLSLE_ADD_TPREL_LO12_NC, ABS64, ABS32, PREL64, PREL32])

  val tests =
    Test.describe "aarch64/forms"
      [Test.it "stream" testStream, Test.it "masks" testMasks, Test.it "load" testLoad, Test.it "refused" testRefused,
       Test.it "relocate" testRelocate, Test.it "kinds" testKinds]
end

structure A64FormsMain = Main (struct val name = "aarch64/forms" val tests = A64Forms.tests end)
val () =
  case CommandLine.arguments () of
    ["gen", out] => A64Forms.writeGen out
  | ["check", out, them] => A64Forms.check (out, them)
  | _ => A64FormsMain.main ()
