(* libraries: test/unit binary x64 native *)
(* Unit tests of NativeAsm, the neutral level on x86-64: what it gives the
   buffer as numbers (X64Buffer.rr and those after it) is what lib/x64
   encodes of the instruction itself, byte for byte -- over every register in
   every place, and over the displacements and numbers on either side of
   where a form changes -- and a number that no field holds is refused. *)
structure NativeAsmX64Tests =
struct
  open X64
  structure N = NativeAsm
  structure XB = X64Buffer

  val registers = List.tabulate (16, fn r => r)
  val numbers = [0, 1, ~1, 127, 128, ~128, ~129, 255, 256, 65535, 65536, ~65536, 1073741823, ~1073741824]
  (* those below 2 to the 32 and no less than ~2 to the 31 that not every int holds *)
  val large = if (case Int.precision of SOME p => p > 33 | NONE => true)
              then List.map valOf (List.map Int.fromString ["2147483647", "~2147483648"]) else []
  val past = if List.null large then [] else List.map valOf (List.map Int.fromString ["2147483648", "~2147483649", "4294967296"])

  fun num n = I (Int (IntInf.fromInt n))
  fun at (b, k) = M (Base {base = SOME b, index = NONE, disp = Int (IntInf.fromInt k)})

  fun code f = let val a = N.new () in f a; #code (XB.finish (a, fn _ => true)) end
  fun encoded i = let val b = ByteBuf.new 16 in ignore (encode (b, i)); ByteBuf.toVector b end
  fun hex v = String.concatWith " " (List.map Word8.toString (Word8Vector.foldr op:: [] v))

  (* the first of the cases whose bytes differ, if any does *)
  fun same (what, cases) =
    Expect.eq (fn s => s)
      (what, "", fn () =>
         case List.find (fn (f, i) => code f <> encoded i) cases of
           NONE => ""
         | SOME (f, i) => toString i ^ " is " ^ hex (code f) ^ ", not " ^ hex (encoded i))

  fun pairs (xs, ys) = List.concat (List.map (fn x => List.map (fn y => (x, y)) ys) xs)
  val twice = pairs (registers, registers)

  fun testRegisters () =
    List.app (fn (name, oper, instr) => same (name, List.map (fn (d, s) => (fn a => oper (a, d, s), instr (d, s)))
                                                             (List.filter (fn (d, s) => d <> s) twice)))
      [("mov", N.movRR, fn (d, s) => Mov (Q, R s, R d)), ("add", N.addRR, fn (d, s) => Alu (ADD, Q, R s, R d)),
       ("sub", N.subRR, fn (d, s) => Alu (SUB, Q, R s, R d)), ("and", N.andRR, fn (d, s) => Alu (AND, Q, R s, R d)),
       ("or", N.orRR, fn (d, s) => Alu (OR, Q, R s, R d)), ("xor", N.xorRR, fn (d, s) => Alu (XOR, Q, R s, R d)),
       ("cmp", N.cmpRR, fn (x, y) => Alu (CMP, Q, R y, R x)), ("test", N.testRR, fn (x, y) => Test (Q, R y, R x))]

  (* each with every register beside every base, at a displacement of each kind *)
  fun testMemory () =
    let
      fun each (name, oper, instr) =
        List.app (fn k => same (name ^ " at " ^ Int.toString k,
                                List.map (fn (r, b) => (fn a => oper (a, r, b, k), instr (r, at (b, k)))) twice)) (numbers @ large)
    in
      List.app each
        [("ld64", N.ld64, fn (r, m) => Mov (Q, m, R r)), ("ld32", N.ld32, fn (r, m) => Mov (L, m, R r)),
         ("ld16", N.ld16, fn (r, m) => Movzx (W, L, m, r)), ("ld8", N.ld8, fn (r, m) => Movzx (B, L, m, r)),
         ("st64", fn (a, r, b, k) => N.st64 (a, b, k, r), fn (r, m) => Mov (Q, R r, m)),
         ("st32", fn (a, r, b, k) => N.st32 (a, b, k, r), fn (r, m) => Mov (L, R r, m)),
         ("lea", N.lea, fn (r, M m) => Lea (Q, m, r) | _ => Nop),
         ("add from memory", N.addRM, fn (r, m) => Alu (ADD, Q, m, R r)),
         ("add to memory", fn (a, r, b, k) => N.addMR (a, b, k, r), fn (r, m) => Alu (ADD, Q, R r, m)),
         ("sub from memory", N.subRM, fn (r, m) => Alu (SUB, Q, m, R r)),
         ("cmp with memory", N.cmpRM, fn (r, m) => Alu (CMP, Q, m, R r)),
         ("jmp through memory", fn (a, _, b, k) => N.jmpM (a, b, k), fn (_, m) => Jmp (Ind m))]
    end

  (* a number, with a register and with memory *)
  fun testNumbers () =
    let
      fun ofReg (name, oper, instr) =
        same (name ^ " a number", List.map (fn (r, n) => (fn a => oper (a, r, n), instr (r, n))) (pairs (registers, numbers @ large)))
      fun ofMem (name, ns, oper, instr) =
        same (name ^ " a number in memory",
              List.map (fn ((b, k), n) => (fn a => oper (a, b, k, n), instr (at (b, k), n))) (pairs (pairs (registers, [0, 8, 1000]), ns)))
      val bytes = [0, 1, ~1, 127, 128, ~128, 255]
    in
      List.app ofReg
        [("add", N.addRI, fn (r, n) => Alu (ADD, Q, num n, R r)), ("sub", N.subRI, fn (r, n) => Alu (SUB, Q, num n, R r)),
         ("cmp", N.cmpRI, fn (r, n) => Alu (CMP, Q, num n, R r)), ("and", N.andRI, fn (r, n) => Alu (AND, Q, num n, R r)),
         ("or", N.orRI, fn (r, n) => Alu (OR, Q, num n, R r)),
         ("mov", fn (a, r, n) => N.movRI (a, r, IntInf.fromInt n), fn (r, n) => if n >= 0 then Mov (L, num n, R r) else Mov (Q, num n, R r))];
      List.app ofMem
        [("mov 64 bits of", numbers @ large, N.st64i, fn (m, n) => Mov (Q, num n, m)),
         ("mov 32 bits of", numbers @ large, N.st32i, fn (m, n) => Mov (L, num n, m)),
         ("mov 8 bits of", bytes, N.st8i, fn (m, n) => Mov (B, num n, m)),
         ("add", numbers @ large, N.addMI, fn (m, n) => Alu (ADD, Q, num n, m)),
         ("cmp", numbers @ large, N.cmpMI, fn (m, n) => Alu (CMP, Q, num n, m)),
         ("cmp 8 bits of", bytes, N.cmp8MI, fn (m, n) => Alu (CMP, B, num n, m)),
         ("test 8 bits of", bytes, N.test8MI, fn (m, n) => Test (B, num n, m))]
    end

  fun testShifts () =
    List.app (fn (name, oper, s) =>
                same (name, List.map (fn (r, n) => (fn a => oper (a, r, n), Shift (s, Q, if n = 1 then One else Count n, R r)))
                                     (pairs (registers, [1, 2, 31, 63]))))
      [("shl", N.shlRI, SHL), ("shr", N.shrRI, SHR), ("sar", N.sarRI, SAR)]

  (* the forms that the buffer knows by sight: of a symbol, with a fixup each *)
  fun testSymbols () =
    let
      val sym = Sym {sym = "f", add = IntInf.fromInt 0, md = Plain}
      fun both i =
        let
          val a = XB.new () val () = (XB.emit (a, Nop); XB.emit (a, i)) val {code, fixups, ...} = XB.finish (a, fn _ => true)
          val b = ByteBuf.new 16 val fs = (ignore (encode (b, Nop)); encode (b, i))
        in
          Expect.that (toString i,
                       code = ByteBuf.toVector b
                       andalso List.map (fn {offset, kind, referent, addend, ...} => (offset, kind, referent, addend)) fixups
                               = List.map (fn {offset, kind, referent, addend} => (offset, kind, referent, addend)) fs)
        end
    in
      List.app both [Call (Near sym), Jmp (Near sym), Call (Ind (M (Rip sym))),
                     Call (Near (Sym {sym = "f", add = IntInf.fromInt 8, md = Plain})), Jmp (Near (Sym {sym = "f", add = IntInf.fromInt 8, md = Plain})),
                     Call (Ind (M (Rip (Sym {sym = "f", add = IntInf.fromInt 8, md = Plain}))))];
      List.app (fn d => Expect.eq Int.toString ("lea of a label into register " ^ Int.toString d, 0, fn () =>
                          Word8Vector.foldl (fn (w, n) => n + Word8.toInt w) 0
                            (Word8VectorSlice.vector (Word8VectorSlice.slice (code (fn a => let val l = N.label a in N.leaLabel (a, d, l); N.bind (a, l) end), 3, SOME 4)))))
               registers
    end

  fun refused (what, f) =
    Expect.that (what ^ " is refused", (ignore (code f); false) handle Encode _ => true)
  fun testRefused () =
    (List.app (fn r => (refused ("register " ^ Int.toString r, fn a => N.addRR (a, r, 0)); refused ("base " ^ Int.toString r, fn a => N.ld64 (a, 0, r, 0));
                        refused ("a number in " ^ Int.toString r, fn a => N.addRI (a, r, 1)))) [~1, 16];
     List.app (fn n => refused ("a byte of " ^ Int.toString n, fn a => N.st8i (a, 0, 0, n))) [256, ~129];
     List.app (fn n => (refused ("a displacement of " ^ Int.toString n, fn a => N.ld64 (a, 0, 1, n));
                        refused ("the addition of " ^ Int.toString n, fn a => N.addRI (a, 3, n));
                        refused ("that of " ^ Int.toString n ^ " to rax", fn a => N.addRI (a, 0, n));
                        refused ("that of " ^ Int.toString n ^ " to memory", fn a => N.addMI (a, 0, 0, n));
                        refused ("a store of " ^ Int.toString n, fn a => N.st64i (a, 0, 0, n)))) past)

  (* a buffer emptied makes what a new one makes, labels and all, and what it gave before is as it was *)
  fun testClear () =
    let
      fun some (a, k) =
        let val l = N.label a val m = N.label a
        in
          N.jcc (a, N.Equal, l); N.addRI (a, 3, k); N.bind (a, m); N.emit (a, Call (Near (Sym {sym = "f", add = IntInf.fromInt 0, md = Plain})));
          XB.zeros (a, k); N.bind (a, l); N.jmp (a, m)
        end
      fun made a = XB.finish (a, fn _ => true)
      fun fresh k = let val a = N.new () in some (a, k); made a end
      val a = N.new ()
      val () = some (a, 3000)
      val first as {labelOffset, ...} = made a
      val () = (N.clear a; some (a, 5))
      val second = made a
      fun alike (what, x : XB.result, y : XB.result) =
        Expect.that (what, #code x = #code y andalso List.map #offset (#fixups x) = List.map #offset (#fixups y)
                           andalso List.all (fn l => #labelOffset x l = #labelOffset y l) [0, 1, 2] andalso #short x = #short y)
    in
      alike ("after it is emptied", second, fresh 5);
      alike ("before", first, fresh 3000);
      N.clear a;
      Expect.that ("its labels are gone", (N.bind (a, 0); false) handle Encode _ => true);
      Expect.that ("an emptied one is empty", Word8Vector.length (#code (made a)) = 0 andalso labelOffset 0 = #labelOffset (fresh 3000) 0)
    end

  val tests =
    Test.describe "native/asm_x64"
      [Test.it "between registers" testRegisters, Test.it "with memory" testMemory, Test.it "with numbers" testNumbers,
       Test.it "shifts" testShifts, Test.it "with symbols and labels" testSymbols, Test.it "what is refused" testRefused,
       Test.it "a buffer emptied" testClear]
end

structure NativeAsmX64Main = Main (struct val name = "native/asm_x64" val tests = NativeAsmX64Tests.tests end)
val () = NativeAsmX64Main.main ()
