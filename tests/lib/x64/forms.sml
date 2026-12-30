(* libraries: test/unit binary digest x64 *)
(* The differential test of lib/x64 (docs/plans/performance/ir-and-optimization.md,
   E14 and M12): every instruction form with a range of operands, printed as
   AT&T text and encoded by X64. Each form gets a 16-byte slot, padded with
   0xcc, so a difference in length does not shift the slots after it.

   As a suite it checks the slot stream against the one GNU as 2.42 made of
   the same forms in E14 (45,868 forms, sha256 9717460b...). With arguments
   it is the oracle's driver:

     forms gen OUT        writes OUT.s (one instruction per slot,
                          `.balign 16, 0xcc` between) and OUT.mine (the
                          encodings, slot by slot)
     forms check OUT GAS  compares OUT.mine with GAS (the .text of OUT.s as
                          an assembler made it: objcopy -O binary) and prints
                          every slot that differs, then a summary *)
structure X64Forms =
struct
  open X64

  fun big s = valOf (IntInf.fromString s)
  fun int k = Int (IntInf.fromInt k)
  val regs = List.tabulate (16, fn i => i)
  val someRegs = [0, 1, 3, 4, 5, 6, 8, 12, 13, 15]
  val xmms = [0, 1, 7, 8, 15]
  fun base (b, d) = M (Base {base = SOME b, index = NONE, disp = int d})
  fun bix (b, i, s, d) = M (Base {base = b, index = SOME (i, s), disp = int d})
  val ext = Sym {sym = "ext", add = IntInf.fromInt 0, md = Plain}
  val ext8 = Sym {sym = "ext", add = IntInf.fromInt 8, md = Plain}
  val mems =
    [base (0, 0), base (4, 0), base (5, 0), base (12, 0), base (13, 0), base (15, 0),
     base (0, 8), base (4, ~8), base (5, 127), base (12, 128), base (13, ~128), base (0, ~129),
     base (7, 0x12345), M (Base {base = SOME 8, index = NONE, disp = Int (big "~2147483647")}),
     bix (SOME 0, 1, 1, 0), bix (SOME 0, 3, 8, 8), bix (SOME 5, 13, 2, 0), bix (SOME 12, 8, 4, ~1),
     bix (SOME 13, 5, 1, 1000), bix (NONE, 1, 8, 16), bix (SOME 4, 15, 8, 0),
     M (Base {base = NONE, index = NONE, disp = int 0x1000}),
     M (Rip (int 100)), M (Rip ext), M (Rip ext8),
     M (Base {base = SOME 0, index = NONE, disp = ext})]
  val someMems = [base (0, 0), base (4, ~8), base (13, 0), base (12, 128), bix (SOME 13, 5, 1, 8), M (Rip ext)]

  (* the edges of each size; the 32-bit ones are past a 31-bit int *)
  fun imms size =
    List.map big
      (case size of
         B => ["0", "1", "~1", "127", "~128", "255"]
       | W => ["0", "1", "~1", "127", "~128", "128", "~129", "32767", "~32768", "65535"]
       | L => ["0", "1", "~1", "127", "~128", "128", "~129", "32767", "65536", "2147483647", "~2147483648"]
       | Q => ["0", "1", "~1", "127", "~128", "128", "~129", "32767", "65536", "2147483647", "~2147483648"])
  val sizes = [B, W, L, Q]

  (* the forms, as a list built in reverse *)
  val acc : instr list ref = ref []
  fun add i = acc := i :: !acc
  fun each xs f = List.app f xs

  fun gen () =
    let
      val alus = [ADD, OR, ADC, SBB, AND, SUB, XOR, CMP]
      val two = IntInf.fromInt 2
    in
      acc := [];
      each alus (fn a => each sizes (fn s =>
        (each someRegs (fn x => each someRegs (fn y => add (Alu (a, s, R x, R y))));
         each someRegs (fn x => each mems (fn m => (add (Alu (a, s, R x, m)); add (Alu (a, s, m, R x)))));
         each (imms s) (fn k => (each someRegs (fn y => add (Alu (a, s, I (Int k), R y)));
                                 each someMems (fn m => add (Alu (a, s, I (Int k), m)))));
         if s <> B then (add (Alu (a, s, I ext, R 0)); add (Alu (a, s, I ext, R 3))) else ())));
      each sizes (fn s =>
        (each regs (fn x => each someRegs (fn y => add (Mov (s, R x, R y))));
         each someRegs (fn x => each mems (fn m => (add (Mov (s, R x, m)); add (Mov (s, m, R x)))));
         each (imms s) (fn k => (each regs (fn y => add (Mov (s, I (Int k), R y)));
                                 each someMems (fn m => add (Mov (s, I (Int k), m)))));
         if s = L orelse s = Q then (add (Mov (s, I ext, R 0)); add (Mov (s, I ext, R 9));
                                     add (Mov (s, I ext, base (0, 8)))) else ()));
      each [big "2147483648", IntInf.pow (two, 40), IntInf.~ (IntInf.pow (two, 63)),
            IntInf.- (IntInf.pow (two, 63), IntInf.fromInt 1)] (fn k => each [0, 7, 8, 15] (fn r => add (MovAbs (k, r))));
      each [(B, L), (B, Q), (W, L), (W, Q), (B, W)] (fn (f, t) =>
        (each regs (fn x => each someRegs (fn y => (add (Movzx (f, t, R x, y)); add (Movsx (f, t, R x, y)))));
         each someMems (fn m => each someRegs (fn y => (add (Movzx (f, t, m, y)); add (Movsx (f, t, m, y)))))));
      each regs (fn x => each someRegs (fn y => add (Movsx (L, Q, R x, y))));
      each someMems (fn m => each someRegs (fn y => add (Movsx (L, Q, m, y))));
      each [W, L, Q] (fn s => each mems (fn M m => each someRegs (fn y => add (Lea (s, m, y))) | _ => ()));
      each sizes (fn s =>
        (each someRegs (fn x => each someRegs (fn y => add (Test (s, R x, R y))));
         each someRegs (fn x => each someMems (fn m => (add (Test (s, R x, m)); add (Test (s, m, R x)))));
         each (imms s) (fn k => (each someRegs (fn y => add (Test (s, I (Int k), R y)));
                                 each someMems (fn m => add (Test (s, I (Int k), m)))));
         each (map R regs @ someMems) (fn d =>
           (add (Inc (s, d)); add (Dec (s, d));
            each [NOT, NEG, MUL, IMUL, DIV, IDIV] (fn u => add (Un (u, s, d)))))));
      each [W, L, Q] (fn s =>
        (each someRegs (fn x => each someRegs (fn y => add (Imul2 (s, R x, y))));
         each someMems (fn m => each someRegs (fn y => add (Imul2 (s, m, y))));
         each [1, ~1, 127, 128, ~129, 40, 32767] (fn k =>
           each (map R someRegs @ someMems) (fn x => each [0, 1, 9] (fn y => add (Imul3 (s, int k, x, y)))))));
      each [ROL, ROR, RCL, RCR, SHL, SHR, SAR] (fn h => each sizes (fn s =>
        each (map R someRegs @ someMems) (fn d =>
          (add (Shift (h, s, One, d)); add (Shift (h, s, CL, d));
           each [1, 2, 3, 31, 63] (fn k => add (Shift (h, s, Count k, d)))))));
      each [BT, BTS, BTR, BTC] (fn bo => each [W, L, Q] (fn s =>
        (each someRegs (fn x => each (map R someRegs @ someMems) (fn d => add (Bit (bo, s, R x, d))));
         each [0, 5, 31, 63] (fn k => each (map R someRegs @ someMems) (fn d => add (Bit (bo, s, I (int k), d)))))));
      each sizes (fn s =>
        (each someRegs (fn x => each someRegs (fn y => add (Xchg (s, R x, R y))));
         each someMems (fn m => (add (Xchg (s, R 1, m)); add (Xchg (s, m, R 9))))));
      each regs (fn r => (add (Push (R r)); add (Pop (R r))));
      each someMems (fn m => (add (Push m); add (Pop m)));
      each [0, 1, ~1, 127, ~128, 128, 100000, ~100000] (fn k => add (Push (I (int k))));
      add (Push (I ext));
      each [0, 1, ~1, 127, 128, 1000000, ~1000000] (fn k => add (Call (Near (int k))));
      each [128, ~200, 1000000, ~1000000] (fn k => add (Jmp (Near (int k))));
      add (Call (Near ext)); add (Call (Near (Sym {sym = "ext", add = IntInf.fromInt 0, md = AtPlt})));
      add (Jmp (Near ext));
      each [0, 1, ~2, 127, ~128] (fn k => add (Jmp (Short (int k))));
      each regs (fn r => (add (Call (Ind (R r))); add (Jmp (Ind (R r)))));
      each mems (fn m => (add (Call (Ind m)); add (Jmp (Ind m))));
      add (Call (Ind (M (Rip (Sym {sym = "ext", add = IntInf.fromInt 0, md = AtGotPcRel})))));
      each (List.tabulate (16, condOfCode)) (fn c =>
        (each [0, 5, ~128, 127] (fn k => add (Jcc (c, Short (int k))));
         each [128, ~200, 100000] (fn k => add (Jcc (c, Near (int k))));
         add (Jcc (c, Near ext));
         each (map R regs @ someMems) (fn d => add (Setcc (c, d)));
         each [W, L, Q] (fn s => (add (Cmov (c, s, R 1, 0)); add (Cmov (c, s, R 12, 9));
                                  each someMems (fn m => add (Cmov (c, s, m, 2)))))));
      each [Ret, Ud2, Nop, Hlt, Int3, Leave, Cqo, Cdq, Cltq, Cwtl] add;
      each [ADDSD, SUBSD, MULSD, DIVSD, SQRTSD, MINSD, MAXSD, ADDSS, SUBSS, MULSS, DIVSS, SQRTSS,
            UCOMISD, COMISD, UCOMISS, COMISS, ANDPD, ANDNPD, ORPD, XORPD, ANDPS, XORPS, PXOR,
            CVTSS2SD, CVTSD2SS, MOVAPD, MOVAPS, UNPCKLPD] (fn op1 =>
        (each xmms (fn x => each xmms (fn y => add (Sse (op1, X x, y))));
         each someMems (fn m => each xmms (fn y => add (Sse (op1, m, y))))));
      each xmms (fn x => each xmms (fn y => (add (MovSd (X x, X y)); add (MovSs (X x, X y)); add (MovQ (X x, X y)))));
      each xmms (fn x => each mems (fn m =>
        (add (MovSd (X x, m)); add (MovSd (m, X x)); add (MovSs (X x, m)); add (MovSs (m, X x));
         add (MovQ (X x, m)); add (MovQ (m, X x)))));
      each xmms (fn x => each regs (fn r =>
        (add (MovQ (R r, X x)); add (MovQ (X x, R r)); add (MovD (R r, X x)); add (MovD (X x, R r)))));
      each xmms (fn x => each someMems (fn m => (add (MovD (m, X x)); add (MovD (X x, m)))));
      each [L, Q] (fn s => each xmms (fn x =>
        (each someRegs (fn r => (add (Cvtsi2sd (s, R r, x)); add (Cvtsi2ss (s, R r, x));
                                 add (Cvttsd2si (s, X x, r)); add (Cvtsd2si (s, X x, r))));
         each someMems (fn m => (add (Cvtsi2sd (s, m, x)); add (Cvttsd2si (s, m, 3)))))));
      each [0, 1, 2, 3, 4, 9] (fn k => each xmms (fn x => (add (Roundsd (k, X 3, x)); add (Roundsd (k, M (Rip ext), x)))));
      List.rev (!acc)
    end

  val slot = 16

  (* the slot stream of the forms *)
  fun stream forms =
    let
      val b = ByteBuf.new (slot * List.length forms)
      fun one i =
        let
          val start = ByteBuf.length b
          val _ = encode (b, i)
          val len = ByteBuf.length b - start
          fun pad k = if k < slot then (ByteBuf.pushByte (b, 0wxCC); pad (k + 1)) else ()
        in
          if len >= slot then raise Fail ("too long: " ^ toString i) else ();
          pad len
        end
    in
      List.app one forms;
      ByteBuf.toVector b
    end

  val expectedForms = 45868
  val expectedSha256 = "9717460b7090b005896ba66a626a8822684b139c347e2fb6e063fa979d7a656c"

  fun writeGen out =
    let
      val forms = gen ()
      val s = TextIO.openOut (out ^ ".s")
      val () = List.app (fn i => TextIO.output (s, "\t" ^ toString i ^ "\n\t.balign 16, 0xcc\n")) forms
      val () = TextIO.output (s, "\t.globl ext\n")
      val () = TextIO.closeOut s
      val v = stream forms
      val m = BinIO.openOut (out ^ ".mine")
    in
      BinIO.output (m, v);
      BinIO.closeOut m;
      print (Int.toString (List.length forms) ^ " forms, sha256 " ^ Sha256.digestHex v ^ "\n")
    end

  fun readAll path = let val i = BinIO.openIn path in BinIO.inputAll i before BinIO.closeIn i end

  fun hex v = String.concatWith " " (List.map (fn w => StringCvt.padLeft #"0" 2 (Word8.toString w))
                                               (Word8Vector.foldr op:: [] v))

  fun check (out, gasPath) =
    let
      val forms = Vector.fromList (gen ())
      val mine = readAll (out ^ ".mine")
      val gas = readAll gasPath
      val n = Vector.length forms
      val bad = ref 0
      fun slice (v, i) = Word8VectorSlice.vector (Word8VectorSlice.slice (v, i * slot, SOME slot))
      fun trim v =
        let fun go k = if k > 0 andalso Word8Vector.sub (v, k - 1) = 0wxCC then go (k - 1) else k
        in Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME (go (Word8Vector.length v)))) end
    in
      if Word8Vector.length gas <> Word8Vector.length mine then
        print ("lengths differ: gas " ^ Int.toString (Word8Vector.length gas) ^ ", mine "
               ^ Int.toString (Word8Vector.length mine) ^ "\n")
      else ();
      Vector.appi (fn (i, ins) =>
        if i * slot + slot > Word8Vector.length gas then ()
        else
          let val a = slice (mine, i) val g = slice (gas, i)
          in
            if a = g then ()
            else (bad := !bad + 1;
                  if !bad <= 200 then
                    print (toString ins ^ "\n  mine " ^ hex (trim a) ^ "\n  gas  " ^ hex (trim g) ^ "\n")
                  else ())
          end) forms;
      print (Int.toString n ^ " forms, " ^ Int.toString (!bad) ^ " differ\n")
    end

  (* `forms bench N`: the forms encoded N times over, for runevm --count
     (M12's variant measure: VM instructions per byte encoded) *)
  fun bench n =
    let
      val forms = gen ()
      fun round () =
        let val b = ByteBuf.new (8 * List.length forms)
        in List.app (fn i => ignore (encode (b, i))) forms; ByteBuf.length b end
      fun go (k, total) = if k = 0 then total else go (k - 1, total + round ())
    in
      print (Int.toString (List.length forms) ^ " forms, " ^ Int.toString n ^ " rounds, "
             ^ Int.toString (go (n, 0)) ^ " bytes\n")
    end

  fun testStream () =
    let val forms = gen () val v = stream forms
    in
      Expect.that ("45,868 forms", List.length forms = expectedForms);
      Expect.eq (fn s => s) ("the slot stream is GNU as 2.42's (E14)", expectedSha256, fn () => Sha256.digestHex v)
    end

  fun testText () =
    (Expect.eq (fn s => s) ("movq to memory", "movq %rax, -8(%rsp)",
                            fn () => toString (Mov (Q, R 0, base (4, ~8))));
     Expect.eq (fn s => s) ("a label", "jmp .L7+4",
                            fn () => toString (Jmp (Near (Lab {label = 7, add = IntInf.fromInt 4})))))

  fun testLabelFixup () =
    let
      val b = ByteBuf.new 16
      val fs = encode (b, Lea (Q, Rip (Lab {label = 3, add = IntInf.fromInt 0}), 0))
    in
      Expect.that ("lea of a label leaves a PC32 fixup to it, the addend back from the end",
                   case fs of
                     [{offset = 3, kind = PC32, referent = ToLabel 3, addend}] => addend = IntInf.fromInt ~4
                   | _ => false)
    end

  fun testWide () =
    let
      val b = ByteBuf.new 16
      val _ = encode (b, Mov (Q, I (Int (big "~2147483648")), R 1))
      val _ = encode (b, MovAbs (big "18364758544493064720", 2))
    in
      Expect.that ("32- and 64-bit immediates past a 31-bit int",
                   ByteBuf.toVector b
                   = Word8Vector.fromList [0wx48, 0wxC7, 0wxC1, 0wx00, 0wx00, 0wx00, 0wx80,
                                           0wx48, 0wxBA, 0wx10, 0wx32, 0wx54, 0wx76, 0wx98, 0wxBA, 0wxDC, 0wxFE])
    end

  (* what GNU as 2.42 makes of each text (the forms of E14 were made before
     the instruction was one of the library's) *)
  fun testCmpxchg () =
    let
      fun mem (b, x) = Base {base = SOME b, index = x, disp = int 8}
      fun is (text, ins, bytes) =
        let val b = ByteBuf.new 16 val fs = encode (b, ins)
        in
          Expect.eq (fn s => s) (text ^ ", its text", text, fn () => toString ins);
          Expect.that (text, List.null fs andalso ByteBuf.toVector b = Word8Vector.fromList bytes)
        end
    in
      is ("lock cmpxchgq %rdx, 8(%rcx)", Cmpxchg (Q, 2, mem (1, NONE)), [0wxF0, 0wx48, 0wx0F, 0wxB1, 0wx51, 0wx08]);
      is ("lock cmpxchgq %r9, 8(%r14)", Cmpxchg (Q, 9, mem (14, NONE)), [0wxF0, 0wx4D, 0wx0F, 0wxB1, 0wx4E, 0wx08]);
      is ("lock cmpxchgl %edx, 8(%rcx)", Cmpxchg (L, 2, mem (1, NONE)), [0wxF0, 0wx0F, 0wxB1, 0wx51, 0wx08]);
      is ("lock cmpxchgw %dx, 8(%rcx)", Cmpxchg (W, 2, mem (1, NONE)), [0wx66, 0wxF0, 0wx0F, 0wxB1, 0wx51, 0wx08]);
      is ("lock cmpxchgb %sil, 8(%r13)", Cmpxchg (B, 6, mem (13, NONE)), [0wxF0, 0wx41, 0wx0F, 0wxB0, 0wx75, 0wx08]);
      is ("lock cmpxchgq %rbx, 8(%r12,%r8,8)", Cmpxchg (Q, 3, mem (12, SOME (8, 8))),
          [0wxF0, 0wx4B, 0wx0F, 0wxB1, 0wx5C, 0wxC4, 0wx08])
    end

  fun encodeBytes ins =
    let val b = ByteBuf.new 16 val fs = encode (b, ins) in (ByteBuf.toVector b, fs) end
  fun bytesOf xs = Word8Vector.fromList (List.map Word8.fromInt xs)
  fun fails ins =
    let val b = ByteBuf.new 16 in (ignore (encode (b, ins)); false) end handle Encode _ => true

  fun testGotRelocs () =
    let
      val z = IntInf.fromInt 0
      val got = Sym {sym = "foo", add = z, md = AtGotPcRel}
      val gotTp = Sym {sym = "foo", add = z, md = AtGotTpOff}
      val tp = Sym {sym = "foo", add = z, md = AtTpOff}
      fun kindOf ins = case #2 (encodeBytes ins) of [{kind, addend, ...}] => SOME (kind, addend) | _ => NONE
      val m4 = IntInf.fromInt ~4
      val m5 = IntInf.fromInt ~5
      val m8 = IntInf.fromInt ~8
    in
      Expect.that ("movq @GOTPCREL(%rip), %rax is REX_GOTPCRELX",
                   kindOf (Mov (Q, M (Rip got), R rax)) = SOME (REX_GOTPCRELX, m4));
      Expect.that ("movl @GOTPCREL(%rip), %eax is GOTPCRELX",
                   kindOf (Mov (L, M (Rip got), R rax)) = SOME (GOTPCRELX, m4));
      Expect.that ("movl @GOTPCREL(%rip), %r8d is REX_GOTPCRELX",
                   kindOf (Mov (L, M (Rip got), R r8)) = SOME (REX_GOTPCRELX, m4));
      Expect.that ("movw @GOTPCREL(%rip), %ax is GOTPCREL",
                   kindOf (Mov (W, M (Rip got), R rax)) = SOME (GOTPCREL, m4));
      Expect.that ("movb @GOTPCREL(%rip), %al is GOTPCREL",
                   kindOf (Mov (B, M (Rip got), R rax)) = SOME (GOTPCREL, m4));
      Expect.that ("movb @GOTPCREL(%rip), %sil is GOTPCREL",
                   kindOf (Mov (B, M (Rip got), R rsi)) = SOME (GOTPCREL, m4));
      Expect.that ("addq @GOTPCREL(%rip), %rax is REX_GOTPCRELX",
                   kindOf (Alu (ADD, Q, M (Rip got), R rax)) = SOME (REX_GOTPCRELX, m4));
      Expect.that ("addl @GOTPCREL(%rip), %eax is GOTPCRELX",
                   kindOf (Alu (ADD, L, M (Rip got), R rax)) = SOME (GOTPCRELX, m4));
      Expect.that ("addw @GOTPCREL(%rip), %ax is GOTPCREL",
                   kindOf (Alu (ADD, W, M (Rip got), R rax)) = SOME (GOTPCREL, m4));
      Expect.that ("addb @GOTPCREL(%rip), %al is GOTPCREL",
                   kindOf (Alu (ADD, B, M (Rip got), R rax)) = SOME (GOTPCREL, m4));
      Expect.that ("testq %rax, @GOTPCREL(%rip) is REX_GOTPCRELX",
                   kindOf (Test (Q, R rax, M (Rip got))) = SOME (REX_GOTPCRELX, m4));
      Expect.that ("testq @GOTPCREL(%rip), %rax is REX_GOTPCRELX",
                   kindOf (Test (Q, M (Rip got), R rax)) = SOME (REX_GOTPCRELX, m4));
      Expect.that ("testl %eax, @GOTPCREL(%rip) is GOTPCRELX",
                   kindOf (Test (L, R rax, M (Rip got))) = SOME (GOTPCRELX, m4));
      Expect.that ("testl %r8d, @GOTPCREL(%rip) is REX_GOTPCRELX",
                   kindOf (Test (L, R r8, M (Rip got))) = SOME (REX_GOTPCRELX, m4));
      Expect.that ("testw %ax, @GOTPCREL(%rip) is GOTPCREL",
                   kindOf (Test (W, R rax, M (Rip got))) = SOME (GOTPCREL, m4));
      Expect.that ("testb %al, @GOTPCREL(%rip) is GOTPCREL",
                   kindOf (Test (B, R rax, M (Rip got))) = SOME (GOTPCREL, m4));
      Expect.that ("call/jmp *@GOTPCREL(%rip) are GOTPCRELX",
                   kindOf (Call (Ind (M (Rip got)))) = SOME (GOTPCRELX, m4)
                   andalso kindOf (Jmp (Ind (M (Rip got)))) = SOME (GOTPCRELX, m4));
      Expect.that ("@gottpoff(%rip) is GOTTPOFF",
                   kindOf (Mov (Q, M (Rip gotTp), R rax)) = SOME (GOTTPOFF, m4));
      Expect.that ("@tpoff imm and disp are TPOFF32",
                   kindOf (Alu (ADD, Q, I tp, R rax)) = SOME (TPOFF32, z)
                   andalso kindOf (Mov (Q, M (Base {base = SOME rax, index = NONE, disp = tp}), R rbx))
                           = SOME (TPOFF32, z));
      Expect.that ("RIP-relative with trailing immediates adjust addend",
                   kindOf (Mov (Q, I (int 5), M (Rip ext))) = SOME (PC32, m8)
                   andalso kindOf (Alu (ADD, Q, I (int 5), M (Rip ext))) = SOME (PC32, m5)
                   andalso kindOf (Roundsd (1, M (Rip ext), 0)) = SOME (PC32, m5))
    end

  fun testTrickyEncodings () =
    (Expect.that ("r12 as SIB index",
                  #1 (encodeBytes (Mov (Q, bix (SOME 0, 12, 4, 0), R 0))) = bytesOf [0x4A, 0x8B, 0x04, 0xA0]);
     Expect.that ("r12 as SIB index without base",
                  #1 (encodeBytes (Mov (Q, bix (NONE, 12, 2, 0), R 9)))
                  = bytesOf [0x4E, 0x8B, 0x0C, 0x65, 0x00, 0x00, 0x00, 0x00]);
     Expect.that ("r12 as SIB index with r13 base disp 0",
                  #1 (encodeBytes (Mov (Q, bix (SOME 13, 12, 1, 0), R 1))) = bytesOf [0x4B, 0x8B, 0x4C, 0x25, 0x00]);
     Expect.that ("dil byte REX and no spurious REX on (%rsp)",
                  #1 (encodeBytes (Mov (B, R rdi, R rax))) = bytesOf [0x40, 0x88, 0xF8]
                  andalso #1 (encodeBytes (Mov (B, R rax, R rdi))) = bytesOf [0x40, 0x88, 0xC7]
                  andalso #1 (encodeBytes (Mov (B, I (int 1), R rdi))) = bytesOf [0x40, 0xB7, 0x01]
                  andalso #1 (encodeBytes (Setcc (Equal, R rdi))) = bytesOf [0x40, 0x0F, 0x94, 0xC7]
                  andalso #1 (encodeBytes (Mov (B, R rax, base (rsp, 0)))) = bytesOf [0x88, 0x04, 0x24]);
     Expect.that ("movq $2^31 uses movabs; movq $-2^31 uses imm32; addl $0xffffffff uses imm8",
                  #1 (encodeBytes (Mov (Q, I (Int (big "2147483648")), R rax)))
                  = bytesOf [0x48, 0xB8, 0x00, 0x00, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00]
                  andalso #1 (encodeBytes (Mov (Q, I (Int (big "~2147483648")), R rax)))
                          = bytesOf [0x48, 0xC7, 0xC0, 0x00, 0x00, 0x00, 0x80]
                  andalso #1 (encodeBytes (Alu (ADD, L, I (Int (big "4294967295")), R rax)))
                          = bytesOf [0x83, 0xC0, 0xFF]))

  fun testRejectInvalid () =
    let
      val z = IntInf.fromInt 0
      val a = Word8Array.array (maxLength, 0w0)
      val fx = ref []
      val atomicOk =
        ((ignore (encodeInto (a, 0, fx, Mov (Q, I (Int (big "2147483648")), M (Rip ext)))); false)
         handle Encode _ => List.null (!fx))
    in
      Expect.that ("GP instructions reject XMM operands",
                   fails (Alu (ADD, Q, R rax, X 0))
                   andalso fails (Mov (Q, R rax, X 0))
                   andalso fails (Inc (Q, X 0))
                   andalso fails (Setcc (Equal, X 0))
                   andalso fails (Call (Ind (X 0)))
                   andalso fails (Jmp (Ind (X 0)))
                   andalso fails (Movzx (B, Q, X 0, rax))
                   andalso fails (Movsx (B, Q, X 0, rax)));
      Expect.that ("SSE instructions reject mismatched GP/XMM operands",
                   fails (Sse (ADDSD, R rax, 0))
                   andalso fails (MovSd (R rax, X 0))
                   andalso fails (MovSs (R rax, X 0))
                   andalso fails (MovD (X 0, X 1))
                   andalso fails (Cvtsi2sd (Q, X 0, 0))
                   andalso fails (Cvtsi2ss (Q, X 0, 0))
                   andalso fails (Cvttsd2si (Q, R 0, 0))
                   andalso fails (Cvtsd2si (Q, R 0, 0))
                   andalso fails (Roundsd (0, R 0, 0)));
      Expect.that ("out-of-range registers, index=%rsp, and bad scale rejected",
                   fails (Mov (Q, R ~1, R 0))
                   andalso fails (Mov (Q, R 0, R 16))
                   andalso fails (Sse (ADDSD, X 16, 0))
                   andalso fails (Sse (ADDSD, X 0, ~1))
                   andalso fails (Mov (Q, base (16, 0), R 0))
                   andalso fails (Mov (Q, bix (SOME 0, 16, 1, 0), R 0))
                   andalso fails (Mov (Q, bix (SOME 0, 4, 1, 0), R 0))
                   andalso fails (Mov (Q, bix (SOME 0, 1, 3, 0), R 0))
                   andalso fails (MovAbs (z, 16))
                   andalso fails (Push (R 16))
                   andalso fails (Pop (R ~1)));
      Expect.that ("invalid operand sizes rejected",
                   fails (Movzx (B, B, R 0, 0))
                   andalso fails (Movzx (W, B, R 0, 0))
                   andalso fails (Movzx (W, W, R 0, 0))
                   andalso fails (Movzx (L, Q, R 0, 0))
                   andalso fails (Movsx (B, B, R 0, 0))
                   andalso fails (Movsx (W, W, R 0, 0))
                   andalso fails (Movsx (L, L, R 0, 0))
                   andalso fails (Movsx (L, W, R 0, 0))
                   andalso fails (Movsx (L, B, R 0, 0))
                   andalso fails (Lea (B, Base {base = SOME 0, index = NONE, disp = int 0}, 0))
                   andalso fails (Imul2 (B, R 0, 0))
                   andalso fails (Imul3 (B, int 1, R 0, 0))
                   andalso fails (Bit (BT, B, R 0, R 1))
                   andalso fails (Bit (BT, B, I (int 1), R 1))
                   andalso fails (Cmov (Equal, B, R 0, 1))
                   andalso fails (Cvtsi2sd (B, R 0, 0))
                   andalso fails (Cvtsi2sd (W, R 0, 0))
                   andalso fails (Cvtsi2ss (W, R 0, 0))
                   andalso fails (Cvttsd2si (B, X 0, 0))
                   andalso fails (Cvtsd2si (W, X 0, 0)));
      Expect.that ("out-of-range immediates, displacements, and counts rejected",
                   fails (Alu (ADD, Q, I (Int (big "2147483648")), R rax))
                   andalso fails (Alu (ADD, Q, I (Int (big "~2147483649")), R rax))
                   andalso fails (Alu (ADD, L, I (Int (big "4294967296")), R rax))
                   andalso fails (Alu (ADD, W, I (Int (big "65536")), R rax))
                   andalso fails (Alu (ADD, B, I (Int (big "256")), R rax))
                   andalso fails (Alu (ADD, B, I (Int (big "~129")), R rax))
                   andalso fails (Mov (Q, I (Int (big "2147483648")), base (rax, 0)))
                   andalso fails (Mov (Q, I (Int (big "18446744073709551616")), R rax))
                   andalso fails (MovAbs (big "18446744073709551616", rax))
                   andalso fails (MovAbs (big "~9223372036854775809", rax))
                   andalso fails (Test (Q, I (Int (big "2147483648")), R rax))
                   andalso fails (Imul3 (Q, Int (big "2147483648"), R rax, rbx))
                   andalso fails (Push (I (Int (big "2147483648"))))
                   andalso fails (Mov (Q, M (Base {base = SOME rax, index = NONE, disp = Int (big "2147483648")}), R rbx))
                   andalso fails (Mov (Q, M (Rip (Int (big "2147483648"))), R rbx))
                   andalso fails (Mov (Q, M (Base {base = NONE, index = NONE, disp = Int (big "~2147483649")}), R rbx))
                   andalso fails (Jmp (Short (int 128)))
                   andalso fails (Jmp (Short (int ~129)))
                   andalso fails (Jcc (Equal, Short (int 128)))
                   andalso fails (Call (Near (Int (big "2147483648"))))
                   andalso fails (Jmp (Near (Int (big "~2147483649"))))
                   andalso fails (Shift (SHL, Q, Count ~1, R rax))
                   andalso fails (Shift (SHL, Q, Count 256, R rax))
                   andalso fails (Bit (BT, Q, I (int ~1), R rax))
                   andalso fails (Bit (BT, Q, I (int 256), R rax))
                   andalso fails (Roundsd (~1, X 0, 1))
                   andalso fails (Roundsd (256, X 0, 1)));
      Expect.that ("invalid relocation modifiers rejected",
                   fails (Jmp (Short (Sym {sym = "f", add = z, md = AtPlt})))
                   andalso fails (Mov (Q, I (Sym {sym = "f", add = z, md = AtGotPcRel}), R rax))
                   andalso fails (Mov (Q, I (Sym {sym = "f", add = z, md = AtPlt}), R rax))
                   andalso fails (Alu (ADD, B, I (Sym {sym = "f", add = z, md = AtTpOff}), R rax))
                   andalso fails (Mov (Q, M (Rip (Sym {sym = "f", add = z, md = AtTpOff})), R rax))
                   andalso fails (Mov (Q, M (Base {base = SOME rax, index = NONE, disp = Sym {sym = "f", add = z, md = AtGotTpOff}}), R rbx)));
      Expect.that ("failed encodeInto leaves fixup list unchanged", atomicOk)
    end

  fun testTextQuoting () =
    let val z = IntInf.fromInt 0
    in
      Expect.eq (fn s => s) ("leading $ symbol quoted", "call \"$foo\"",
                             fn () => toString (Call (Near (Sym {sym = "$foo", add = z, md = Plain}))));
      Expect.eq (fn s => s) ("embedded quote and backslash escaped", "call \"a\\\"b\\\\c\"",
                             fn () => toString (Call (Near (Sym {sym = "a\"b\\c", add = z, md = Plain}))));
      Expect.eq (fn s => s) ("negative count uses minus sign", "shlq $-1, %rax",
                             fn () => toString (Shift (SHL, Q, Count ~1, R rax)))
    end

  val tests =
    Test.describe "x64/forms"
      [Test.it "stream" testStream, Test.it "text" testText, Test.it "label-fixup" testLabelFixup,
       Test.it "wide" testWide, Test.it "cmpxchg" testCmpxchg,
       Test.it "got-relocs" testGotRelocs,
       Test.it "tricky-encodings" testTrickyEncodings, Test.it "reject-invalid" testRejectInvalid,
       Test.it "text-quoting" testTextQuoting]
end

structure X64FormsMain = Main (struct val name = "x64/forms" val tests = X64Forms.tests end)
val () =
  case CommandLine.arguments () of
    ["gen", out] => X64Forms.writeGen out
  | ["check", out, gas] => X64Forms.check (out, gas)
  | ["bench", n] => X64Forms.bench (valOf (Int.fromString n))
  | _ => X64FormsMain.main ()
