(* libraries: test/unit binary x64 aarch64 native *)
(* Unit tests of lib/native (docs/plans/performance/ir-and-optimization.md,
   M13): the image the register VM loads (NativeImage), written and read
   back, its hash and its refusals, and the forms of NativeAsm's moves of
   an immediate. The back end itself is the compiler's (lib/native/backend)
   and is tested by its oracle `aot` (tests/runner/oracles.sml) and by
   tests/ir/native.sml. *)
structure NativeImageTests =
struct
  structure I = NativeImage

  fun bytes l = Word8Vector.fromList (List.map Word8.fromInt l)
  fun ofString s = Word8Vector.tabulate (size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))
  fun hex v = String.concatWith " " (List.map (fn w => StringCvt.padLeft #"0" 2 (Word8.toString w))
                                               (Word8Vector.foldr op:: [] v))
  val eqBytes = Expect.equal (op =, hex)
  val eqInt = Expect.equal (op =, Int.toString)

  (* bit 63 of a mask is past a 63-bit int: the masks are IntInf *)
  val top = IntInf.<< (1, 0w63)
  (* slots 64, 130 and 199 of a frame of 200, and none past its 64th *)
  val far = Vector.fromList [1, 0, 0, 0, 4, 0, 0, 0, 128, 0, 0, 0]
  val none = Vector.tabulate (12, fn _ => 0)
  val image : I.image =
    {layoutKey = 0x3ABCDEF1, programHash = I.hash (ofString "a"), programSize = 1234, nprog = 7,
     funcs = [{id = 0, start = 0, size = 3, regEntry = 1, frame = 4, need = 9,
               landings = [{offset = 2, pc = 17, mask = IntInf.fromInt 5, set = 0}], syncs = [], sets = []},
              {id = 5, start = 3, size = 2, regEntry = 0, frame = 200, need = 300,
               landings = [{offset = 0, pc = 40, mask = IntInf.+ (top, 1), set = 1}, {offset = 1, pc = 41, mask = IntInf.fromInt 4, set = 0}],
               syncs = [{pc = 43, set = 0}], sets = [far, none]}],
     code = bytes [0x90, 0x90, 0xC3, 0xCC, 0xC3],
     helpers = [(1, "nat_h_apply"), (3, "jit_h_raise")], reals = [(8, 2)], flags = 1}

  (* (the values are what another program of the same hash gave) *)
  fun testHash () =
    (List.app (fn (s, h) => eqInt ("the hash of \"" ^ s ^ "\"", h, fn () => I.hash (ofString s)))
       [("", 0x011C9DC5), ("a", 0x3E6DF20F), ("ab", 0x27208A28), ("abc", 0x09B65BB8), ("abcd", 0x2060EC6D),
        ("rune-bytecode", 0x0E0149A7)];
     let
       val v = Word8Vector.tabulate (257, Word8.fromInt)
       fun other i = Word8Vector.update (v, i, Word8.xorb (Word8Vector.sub (v, i), 0wx80))
     in
       Expect.that ("a hash is below 2^30", I.hash v <= 0x3FFFFFFF);
       Expect.that ("the highest bit of each byte tells", List.all (fn i => I.hash (other i) <> I.hash v) (List.tabulate (257, fn i => i)))
     end)

  fun testHeader () =
    let val v = I.encode image
        fun w k = Word32.toInt (Binary.getU32LE (v, 4 * k))
    in
      eqBytes ("the file starts with RNAT", ofString "RNAT", fn () => Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME 4)));
      eqInt ("then the version", I.version, fn () => w 1);
      eqInt ("the layout's key", 0x3ABCDEF1, fn () => w 2);
      eqInt ("the program's size", 1234, fn () => w 4);
      eqInt ("the image's functions", 2, fn () => w 6);
      eqInt ("the code's bytes", 5, fn () => w 7);
      eqInt ("the file's size: the header, helpers, reals, functions, landings, the sets past the 64th slot and code",
             44 + (8 + 11) + (8 + 11) + 8 + 2 * 28 + 3 * 16 + (8 + (4 + 4 + 3 * 12) + 2 * 4 + 8) + 5, fn () => Word8Vector.length v);
      eqBytes ("the code comes last", bytes [0x90, 0x90, 0xC3, 0xCC, 0xC3],
               fn () => Word8VectorSlice.vector (Word8VectorSlice.slice (v, Word8Vector.length v - 5, NONE)))
    end

  fun testRoundTrip () =
    let val d = I.decode (I.encode image)
    in
      Expect.that ("decode reads what encode wrote", d = image);
      Expect.that ("a mask's bit 63 survives",
                   case #funcs d of [_, {landings = {mask, ...} :: _, ...}] => mask = IntInf.+ (top, 1) | _ => false)
    end

  fun testRefusals () =
    let
      val v = I.encode image
      fun cut n = Word8VectorSlice.vector (Word8VectorSlice.slice (v, 0, SOME n))
      fun refused (what, f) = Expect.raises (what, fn Fail _ => true | _ => false, fn () => I.decode (f ()))
      fun words ws =
        let val b = ByteBuf.new (4 * List.length ws + 4)
        in ByteBuf.pushString (b, "RNAT");
           List.app (fn w => ByteBuf.pushU32LE (b, Word32.fromInt w)) ws;
           ByteBuf.toVector b
        end
    in
      refused ("an empty file", fn () => bytes []);
      refused ("another magic", fn () => Word8Vector.mapi (fn (0, _) => 0w0 | (_, b) => b) v);
      refused ("another version", fn () => Word8Vector.mapi (fn (4, _) => Word8.fromInt (I.version + 1) | (_, b) => b) v);
      refused ("a file cut in its functions", fn () => cut 100);
      refused ("a byte too many", fn () => Word8Vector.concat [v, bytes [0]]);
      refused ("a word past 2^30 (the layout's key)", fn () => Word8Vector.mapi (fn (11, _) => 0wx40 | (_, b) => b) v);
      refused ("a helper string length past EOF near 2^30",
               fn () => words [I.version, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0x3FFFFFFF]);
      refused ("a frame above the cap",
               fn () => words [I.version, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1048577, 0, 0]);
      refused ("an OOM frame set bomb",
               fn () => words ([I.version, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1048576, 0, 0, 0, 10]
                               @ List.tabulate (10, fn _ => 0)));
      refused ("a set word index near 2^30",
               fn () => words [I.version, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 128, 0, 0, 0, 1, 1, 0x3FFFFFFF, 0, 0])
    end

  (* movRI takes the shortest of mov r32, mov r64 sign-extended and movabs *)
  fun testMovRI () =
    let
      fun code n =
        let val a = NativeAsm.new () in NativeAsm.movRI (a, 0, n); #code (X64Buffer.finish (a, fn _ => true)) end
      val min64 = IntInf.~ (IntInf.pow (2, 63))
    in
      eqBytes ("5: mov $5, %eax", bytes [0xB8, 5, 0, 0, 0], fn () => code (IntInf.fromInt 5));
      eqBytes ("2^32 - 1: still mov to %eax", bytes [0xB8, 0xFF, 0xFF, 0xFF, 0xFF], fn () => code (IntInf.- (IntInf.pow (2, 32), 1)));
      eqBytes ("~1: mov $-1, %rax", bytes [0x48, 0xC7, 0xC0, 0xFF, 0xFF, 0xFF, 0xFF], fn () => code (IntInf.fromInt ~1));
      eqBytes ("2^40: movabs", bytes [0x48, 0xB8, 0, 0, 0, 0, 0, 1, 0, 0], fn () => code (IntInf.pow (2, 40)));
      eqBytes ("2^64 - 1: movabs of every bit", bytes [0x48, 0xB8, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF],
               fn () => code (IntInf.- (IntInf.pow (2, 64), 1)));
      eqBytes ("~2^63: movabs", bytes [0x48, 0xB8, 0, 0, 0, 0, 0, 0, 0, 0x80], fn () => code min64);
      Expect.raises ("below ~2^63 refused", fn X64.Encode _ => true | _ => false, fn () => code (IntInf.- (min64, 1)));
      Expect.raises ("2^64 refused", fn X64.Encode _ => true | _ => false, fn () => code (IntInf.pow (2, 64)))
    end

  val tests =
    Test.describe "native/image"
      [Test.it "hash" testHash, Test.it "header" testHeader, Test.it "round-trip" testRoundTrip,
       Test.it "refusals" testRefusals, Test.it "movRI" testMovRI]
end

structure NativeImageMain = Main (struct val name = "native/image" val tests = NativeImageTests.tests end)
val () = NativeImageMain.main ()
