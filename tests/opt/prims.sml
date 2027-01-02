(* The primitives that compiled code does inline (runtime/register/fastprim.h,
   the JIT's prim_inline, lib/native/backend/select.sml) on their edge cases:
   the oracles register, jit, aot and exe run this on every engine and want
   the same output.
   Each result, or the exception raised, is printed; the inline code takes
   the common case and leaves the rest -- an overflow, a divisor of zero, an
   index out of bounds, a real or a pointer for `=` -- to the primitive, and
   both are here. *)

fun show (name : string) (f : unit -> string) =
  print (name ^ ": " ^ (f () handle Overflow => "Overflow" | Div => "Div" | Subscript => "Subscript"
                                  | e => "exception " ^ exnName e) ^ "\n")

fun b (x : bool) = Bool.toString x
fun ord3 LESS = "LESS" | ord3 EQUAL = "EQUAL" | ord3 GREATER = "GREATER"

(* ---- int: int_add int_sub int_mul int_neg int_div int_mod int_quot int_rem int_lt int_le int_gt int_ge int_order *)
val maxInt = valOf Int.maxInt
val minInt = valOf Int.minInt
val ints = [0, 1, ~1, 2, ~2, 7, ~7, 3, maxInt, minInt, maxInt - 1, minInt + 1, 2305843009213693952]
fun int2 (x, y) =
  let val p = Int.toString x ^ " " ^ Int.toString y
  in
    show ("+ " ^ p) (fn () => Int.toString (x + y));
    show ("- " ^ p) (fn () => Int.toString (x - y));
    show ("* " ^ p) (fn () => Int.toString (x * y));
    show ("div " ^ p) (fn () => Int.toString (x div y));
    show ("mod " ^ p) (fn () => Int.toString (x mod y));
    show ("quot " ^ p) (fn () => Int.toString (Int.quot (x, y)));
    show ("rem " ^ p) (fn () => Int.toString (Int.rem (x, y)));
    show ("cmp " ^ p) (fn () => b (x < y) ^ b (x <= y) ^ b (x > y) ^ b (x >= y) ^ b (x = y));
    show ("compare " ^ p) (fn () => ord3 (Int.compare (x, y)))
  end
val () = List.app (fn x => List.app (fn y => int2 (x, y)) ints) ints
val () = List.app (fn x => show ("~ " ^ Int.toString x) (fn () => Int.toString (~ x))) ints

(* ---- an int modulo its bits, and its bits: Haskell's Int (the haskell2010
   roadmap's D21 and D22), which no library of SML binds, so this program is
   compiled with --allow-prim (prims.cargs): int_add_wrap int_sub_wrap
   int_mul_wrap int_neg_wrap int_quot_wrap int_div_wrap int_andb int_orb
   int_xorb int_notb int_lsl int_lsr int_asr, and int_abs_wrap and
   intinf_to_int_wrap. A shift's count of the
   width or more, 64 or more, and a negative one. *)
val addW = _prim "int_add_wrap" : int * int -> int
val subW = _prim "int_sub_wrap" : int * int -> int
val mulW = _prim "int_mul_wrap" : int * int -> int
val negW = _prim "int_neg_wrap" : int -> int
val absW = _prim "int_abs_wrap" : int -> int
val quotW = _prim "int_quot_wrap" : int * int -> int
val divW = _prim "int_div_wrap" : int * int -> int
val toIntW = _prim "intinf_to_int_wrap" : IntInf.int -> int
val andI = _prim "int_andb" : int * int -> int
val orI = _prim "int_orb" : int * int -> int
val xorI = _prim "int_xorb" : int * int -> int
val notI = _prim "int_notb" : int -> int
val lslI = _prim "int_lsl" : int * int -> int
val lsrI = _prim "int_lsr" : int * int -> int
val asrI = _prim "int_asr" : int * int -> int
fun wrap2 (x, y) =
  let val p = Int.toString x ^ " " ^ Int.toString y
  in
    show ("+w " ^ p) (fn () => Int.toString (addW (x, y)));
    show ("-w " ^ p) (fn () => Int.toString (subW (x, y)));
    show ("*w " ^ p) (fn () => Int.toString (mulW (x, y)));
    show ("quotw " ^ p) (fn () => Int.toString (quotW (x, y)));
    show ("divw " ^ p) (fn () => Int.toString (divW (x, y)));
    show ("ibits " ^ p) (fn () => Int.toString (andI (x, y)) ^ " " ^ Int.toString (orI (x, y)) ^ " " ^ Int.toString (xorI (x, y)))
  end
val () = List.app (fn x => List.app (fn y => wrap2 (x, y)) ints) ints
val () = List.app (fn x => show ("~w " ^ Int.toString x)
                                (fn () => Int.toString (negW x) ^ " " ^ Int.toString (absW x) ^ " " ^ Int.toString (notI x))) ints
val counts = [0, 1, 2, 31, 61, 62, 63, 64, 65, 127, ~1, ~63, ~64, maxInt, minInt]
val () = List.app (fn x => List.app (fn n =>
           show ("ishift " ^ Int.toString x ^ " " ^ Int.toString n)
                (fn () => Int.toString (lslI (x, n)) ^ " " ^ Int.toString (lsrI (x, n)) ^ " " ^ Int.toString (asrI (x, n))))
           counts) ints
val two = IntInf.fromInt 2
val intinfs = [IntInf.fromInt 0, IntInf.fromInt 1, IntInf.fromInt ~1, IntInf.fromInt maxInt, IntInf.fromInt minInt,
               IntInf.pow (two, 62), IntInf.~ (IntInf.pow (two, 62)) - 1, IntInf.pow (two, 63) - 1, IntInf.pow (two, 63),
               IntInf.~ (IntInf.pow (two, 63)), IntInf.pow (two, 64) + 5, IntInf.~ (IntInf.pow (two, 64)) - 5,
               IntInf.pow (two, 100) + IntInf.fromInt 12345, IntInf.~ (IntInf.pow (two, 100) + IntInf.pow (two, 62))]
val () = List.app (fn i => show ("intinfw " ^ IntInf.toString i) (fn () => Int.toString (toIntW i))) intinfs
(* in a loop, whose ints tier 2 keeps in its homes: a hash that wraps *)
fun hashW (i, h) = if i > 1000 then h else hashW (i + 1, subW (addW (mulW (h, 31), i), lslI (i, 59)))
val () = show "hashw" (fn () => Int.toString (hashW (0, 7)))

(* ---- word: word_add word_sub word_mul word_div word_mod word_lt word_le word_gt word_ge word_order word_andb word_orb word_xorb word_notb word_lsl word_lsr *)
val words = [0w0, 0w1, 0w2, 0w3, 0w7, 0w63, 0w64, 0w65, Word.fromInt ~1, Word.fromInt minInt, 0wx4000000000000001]
fun word2 (x, y) =
  let val p = Word.toString x ^ " " ^ Word.toString y
  in
    show ("w+ " ^ p) (fn () => Word.toString (x + y));
    show ("w- " ^ p) (fn () => Word.toString (x - y));
    show ("w* " ^ p) (fn () => Word.toString (x * y));
    show ("wdiv " ^ p) (fn () => Word.toString (x div y));
    show ("wmod " ^ p) (fn () => Word.toString (x mod y));
    show ("wbits " ^ p) (fn () => Word.toString (Word.andb (x, y)) ^ " " ^ Word.toString (Word.orb (x, y))
                                  ^ " " ^ Word.toString (Word.xorb (x, y)));
    show ("wshift " ^ p) (fn () => Word.toString (Word.<< (x, y)) ^ " " ^ Word.toString (Word.>> (x, y)));
    show ("wcmp " ^ p) (fn () => b (x < y) ^ b (x <= y) ^ b (x > y) ^ b (x >= y) ^ b (x = y));
    show ("wcompare " ^ p) (fn () => ord3 (Word.compare (x, y)))
  end
val () = List.app (fn x => List.app (fn y => word2 (x, y)) words) words
val () = List.app (fn x => show ("wnot " ^ Word.toString x) (fn () => Word.toString (Word.notb x))) words

(* ---- conversions: word_to_int word_to_int_x word_from_int int_to_char *)
val () = List.app (fn w => show ("toInt " ^ Word.toString w)
                                (fn () => Int.toString (Word.toInt w) ^ " " ^ Int.toString (Word.toIntX w))) words
val () = List.app (fn i => show ("fromInt " ^ Int.toString i) (fn () => Word.toString (Word.fromInt i))) ints
val () = List.app (fn i => show ("chr " ^ Int.toString i) (fn () => Int.toString (ord (chr i))))
                  [0, 1, 97, 255, 256, ~1, maxInt, minInt]

(* ---- real: real_add real_sub real_mul real_div real_neg real_lt real_le real_gt real_ge real_eq *)
val reals = [0.0, ~0.0, 1.5, ~2.25, 3.0, Real.posInf, Real.negInf, 0.0 / 0.0, 1E308, 1E~308, 5E~324,
             Real.maxFinite, Real.minPos]
fun r (x : real) = Real.toString x
fun real2 (x, y) =
  let val p = r x ^ " " ^ r y
  in
    show ("r+ " ^ p) (fn () => r (x + y));
    show ("r- " ^ p) (fn () => r (x - y));
    show ("r* " ^ p) (fn () => r (x * y));
    show ("r/ " ^ p) (fn () => r (x / y));
    show ("rcmp " ^ p) (fn () => b (x < y) ^ b (x <= y) ^ b (x > y) ^ b (x >= y) ^ b (Real.== (x, y)))
  end
val () = List.app (fn x => List.app (fn y => real2 (x, y)) reals) reals
val () = List.app (fn x => show ("r~ " ^ r x) (fn () => r (~ x) ^ " " ^ b (Real.signBit (~ x)))) reals

(* ---- char: char_ord char_lt char_le char_gt char_ge char_order *)
val chars = [#"\000", #"\001", #"a", #"b", #"\127", #"\128", #"\255"]
val () =
  List.app (fn x => List.app (fn y =>
    show ("ccmp " ^ Int.toString (ord x) ^ " " ^ Int.toString (ord y))
         (fn () => b (x < y) ^ b (x <= y) ^ b (x > y) ^ b (x >= y) ^ " " ^ ord3 (Char.compare (x, y)))) chars) chars

(* ---- poly: poly_eq, on immediates of one tag and of two, and on pointers *)
datatype t = A | B of int | C
val () = show "eq ints" (fn () => b (maxInt = maxInt) ^ b (minInt = maxInt))
val () = show "eq words" (fn () => b (0w5 = 0w5) ^ b (0w5 = Word.fromInt ~1))
val () = show "eq chars" (fn () => b (#"a" = #"a") ^ b (#"a" = #"\255"))
val () = show "eq bools" (fn () => b (true = true) ^ b (true = false))
val () = show "eq units" (fn () => b (() = ()))
val () = show "eq constructors" (fn () => b (A = A) ^ b (A = C) ^ b (A = B 1) ^ b (B 1 = B 1) ^ b (B 1 = B 2))
val () = show "eq options" (fn () => b (NONE = SOME 1) ^ b (SOME 1 = SOME 1) ^ b (NONE = (NONE : int option)))
val () = show "eq strings" (fn () => b ("abc" = "abc") ^ b ("abc" = "abd") ^ b ("" = ""))
val () = show "eq lists" (fn () => b ([1, 2] = [1, 2]) ^ b ([1] = [1, 2]) ^ b ([] = [3]))
val () = show "eq tuples" (fn () => b ((1, "x") = (1, "x")) ^ b ((1, "x") = (2, "x")))

(* ---- equality by type (performance M5): string_eq, which the register VM
   does in its loop and its JIT through a lean helper, of strings of no
   length to 17, the same, equal, of one length and not; ptr_eq, of refs
   and arrays, and of a list or an option with a nullary constructor *)
val strs = ["", "a", "b", "ab", "abcdefgh", "abcdefgi", "abcdefghijklmnopq", "abcdefghijklmnopr", "h\000\255llo"]
fun eqAll (xs : string list) (x : string) = String.concat (List.map (fn y => b (x = y)) xs)
val () = List.app (fn x => show ("eq " ^ String.toString x) (fn () => eqAll (strs @ List.map (fn y => y ^ "") strs) x)) strs
val refs = [ref 1, ref 1, ref 2]
val () = show "eq refs" (fn () => String.concat (List.map (fn x => String.concat (List.map (fn y => b (x = y)) refs)) refs))
val arrs = [Array.array (2, 0), Array.array (2, 0), Array.fromList []]
val () = show "eq arrays" (fn () => String.concat (List.map (fn x => String.concat (List.map (fn y => b (x = y)) arrs)) arrs))
val () = show "eq nil" (fn () => String.concat (List.map (fn l => b (l = [])) [[], [1], [1, 2]]))
val () = show "eq none" (fn () => String.concat (List.map (fn x => b (x = NONE)) [NONE, SOME 1, SOME 2]))

(* ---- ref: ref_get ref_set *)
val cell = ref 41
val () = show "ref" (fn () => (cell := !cell + 1; Int.toString (!cell)))
val sref = ref "a"
val () = show "ref string" (fn () => (sref := !sref ^ "b"; !sref))

(* ---- string: string_size string_sub *)
val s = "h\000\255llo"
(* a chain of ^, which the compiler joins at once (ir-and-optimization M6):
   string_concat3 and string_concat4, of strings of no length and more *)
val () = List.app (fn (a, d) => show ("chain " ^ Int.toString (String.size a) ^ " " ^ Int.toString (String.size d))
                                     (fn () => (a ^ s ^ d) ^ " " ^ (a ^ "" ^ s ^ d) ^ " " ^ (d ^ a ^ d ^ s ^ a)))
                  [("", ""), ("a", ""), ("", "bc"), ("abcdefgh", "ijklmnopq")]
val () = show "size" (fn () => Int.toString (String.size s) ^ " " ^ Int.toString (String.size ""))
val () = List.app (fn i => show ("sub " ^ Int.toString i) (fn () => Int.toString (ord (String.sub (s, i)))))
                  [0, 1, 2, 5, 6, ~1, maxInt, minInt]

(* ---- vector: vector_length vector_sub *)
val vec = Vector.fromList ["x", "y", "z"]
val () = show "vlength" (fn () => Int.toString (Vector.length vec) ^ " " ^ Int.toString (Vector.length (Vector.fromList [])))
val () = List.app (fn i => show ("vsub " ^ Int.toString i) (fn () => Vector.sub (vec, i))) [0, 2, 3, ~1, minInt]

(* ---- array: array_length array_sub array_update *)
val arr = Array.fromList [10, 20, 30]
val () = show "length" (fn () => Int.toString (Array.length arr) ^ " " ^ Int.toString (Array.length (Array.fromList [])))
val () = List.app (fn i => show ("asub " ^ Int.toString i) (fn () => Int.toString (Array.sub (arr, i)))) [0, 2, 3, ~1, maxInt]
val () = List.app (fn i => show ("aupdate " ^ Int.toString i)
                                (fn () => (Array.update (arr, i, i * 2); Int.toString (Array.sub (arr, 0)))))
                  [0, 2, 3, ~1, minInt]

(* ---- cells that fibers share: atomic_get atomic_set atomic_exchange
   atomic_ticket ticket_value atomic_swap atomic_add atomic_array_get
   atomic_array_set atomic_array_exchange atomic_array_ticket
   atomic_array_swap: values of each representation, a swap that stores and
   one that does not, as a value and as the test of a branch, a sum past
   either end, and an index before the first and past the last *)
fun cells (name, text, x, y, z) =
  let
    val c = Atomic.new x
    val k = Atomic.ticket c
    val old = Atomic.exchange (c, y)
    val l = Atomic.ticket c
    val stale = Atomic.compareAndSet (c, k, z)
    val good = Atomic.compareAndSet (c, l, z)
    val branch = if Atomic.compareAndSet (c, l, x) then "stored" else "kept"
    val again = if Atomic.compareAndSet (c, Atomic.ticket c, x) then "stored" else "kept"
    val last = Atomic.get c
    val () = Atomic.set (c, y)
  in
    show ("cell " ^ name) (fn () => String.concatWith " "
      [text old, text (Atomic.value k), text (Atomic.value l), b stale, b good, branch, again, text last, text (Atomic.get c)])
  end
structure A = Atomic.Array
fun elements (name, text, x, y, z) =
  let
    val a = A.array (3, x)
    val k = A.ticket (a, 1)
    val old = A.exchange (a, 1, y)
    val l = A.ticket (a, 1)
    val stale = A.compareAndSet (a, 1, k, z)
    val good = A.compareAndSet (a, 1, l, z)
    val branch = if A.compareAndSet (a, 1, l, x) then "stored" else "kept"
    val again = if A.compareAndSet (a, 2, A.ticket (a, 0), z) then "stored" else "kept"
    val () = A.set (a, 0, y)
  in
    show ("element " ^ name) (fn () => String.concatWith " "
      ([text old, text (Atomic.value k), b stale, b good, branch, again] @ List.map (fn i => text (A.get (a, i))) [0, 1, 2]));
    List.app (fn i =>
      let val p = "element " ^ name ^ " " ^ Int.toString i
      in
        show (p ^ " get") (fn () => text (A.get (a, i)));
        show (p ^ " set") (fn () => (A.set (a, i, x); "set"));
        show (p ^ " exchange") (fn () => text (A.exchange (a, i, y)));
        show (p ^ " ticket") (fn () => text (Atomic.value (A.ticket (a, i))));
        show (p ^ " swap") (fn () => b (A.compareAndSet (a, i, k, z)))
      end) [~1, 3, minInt, maxInt]
  end
fun both (name, text, x, y, z) = (cells (name, text, x, y, z); elements (name, text, x, y, z))
val () = both ("int", Int.toString, 1, maxInt, minInt)
val () = both ("char", Char.toString, #"a", #"\255", #"z")
val () = both ("bool", b, true, false, true)
val () = both ("word", Word.toString, 0w1, Word.notb 0w0, 0w0)
val () = both ("real", Real.toString, 0.5, 1.0E300, ~0.0)
val () = both ("int64", Int64.toString, 1, valOf Int64.maxInt, valOf Int64.minInt)
val () = both ("string", fn s => s, "one", "", "two")
val () = both ("pair", fn (i, x) => Int.toString i ^ "/" ^ Real.toString x, (1, 0.25), (2, 1.0E99), (3, 0.0))
val () = both ("option", fn NONE => "NONE" | SOME i => Int.toString i, NONE, SOME 1, SOME 2)
val () = both ("function", fn f => Int.toString (f 10), fn x => x, fn x => x - 20, fn x => x * 2)
fun added (x, y) =
  let
    val c = Atomic.new x
    val p = "fetchAdd " ^ Int.toString x ^ " " ^ Int.toString y
  in
    show p (fn () => Int.toString (Atomic.fetchAdd (c, y)));
    show (p ^ " holds") (fn () => Int.toString (Atomic.get c))
  end
val () = List.app (fn x => List.app (fn y => added (x, y)) ints) ints
(* loops, in which compiled code keeps what it can in registers *)
val () = show "atomic loops" (fn () =>
  let
    val c = Atomic.new 0
    val total = Atomic.new 0.0
    val a = Atomic.Array.array (8, 0)
    fun go (0, lost) = lost
      | go (n, lost) =
          let
            val was = Atomic.fetchAdd (c, n)
            val k = Atomic.ticket total
            val i = n mod 8
            val l = Atomic.Array.ticket (a, i)
          in
            if Atomic.compareAndSet (total, k, Atomic.value k + real n * 1.0E100)
               andalso Atomic.Array.compareAndSet (a, i, l, Atomic.value l + n) andalso was + n = Atomic.get c
            then go (n - 1, lost) else go (n - 1, lost + 1)
          end
    val lost = go (3000, 0)
    fun sum (8, s) = s | sum (i, s) = sum (i + 1, s + Atomic.Array.get (a, i))
  in String.concatWith " " [Int.toString lost, Int.toString (Atomic.get c), Real.toString (Atomic.get total), Int.toString (sum (0, 0))] end)

(* ---- the interrupt's mask: rt_interrupt_mask, as a value and as the test
   of a branch; one that an interrupt waits for is rt.interrupt_self's *)
val () = show "mask" (fn () =>
  let
    val a = Runtime.maskInterrupt true
    val c = Runtime.maskInterrupt true
    val d = if Runtime.maskInterrupt false then "masked" else "open"
    val e = if Runtime.maskInterrupt false then "masked" else "open"
    fun go (0, n) = n
      | go (k, n) = let val was = Runtime.maskInterrupt (k mod 2 = 0) in go (k - 1, if was then n + 1 else n) end
    val n = go (1000, 0)
  in b a ^ b c ^ " " ^ d ^ " " ^ e ^ " " ^ Int.toString n ^ " " ^ b (Runtime.maskInterrupt false) end)

(* ---- the arrays of bytes and of reals (heap-layout M8), which the register
   VM does in its loop and its JIT in line: bytes_length bytes_sub
   bytes_update reals_length reals_sub reals_update *)
val ca = CharArray.fromList [#"a", #"b", #"c"]
val () = show "clength" (fn () => Int.toString (CharArray.length ca) ^ " " ^ Int.toString (CharArray.length (CharArray.fromList [])))
val () = List.app (fn i => show ("csub " ^ Int.toString i) (fn () => str (CharArray.sub (ca, i)))) [0, 2, 3, ~1, maxInt]
val () = List.app (fn i => show ("cupdate " ^ Int.toString i)
                                (fn () => (CharArray.update (ca, i, #"z"); CharArray.vector ca)))
                  [0, 2, 3, ~1, minInt]
val wa = Word8Array.fromList [0w0, 0w127, 0w255]
val () = List.app (fn i => show ("wsub " ^ Int.toString i) (fn () => Word8.toString (Word8Array.sub (wa, i)))) [0, 1, 2, 3]
val () = show "wupdate" (fn () => (Word8Array.update (wa, 1, 0w128); Word8.toString (Word8Array.sub (wa, 1))))
val ra = RealArray.fromList [1.5, ~0.0, 4.9E~324, 1.0 / 0.0]
val () = show "rlength" (fn () => Int.toString (RealArray.length ra) ^ " " ^ Int.toString (RealArray.length (RealArray.fromList [])))
val () = List.app (fn i => show ("rsub " ^ Int.toString i) (fn () => Real.toString (RealArray.sub (ra, i)))) [0, 1, 2, 3, 4, ~1, maxInt]
val () = List.app (fn (i, x) => show ("rupdate " ^ Int.toString i)
                                     (fn () => (RealArray.update (ra, i, x); Real.toString (RealArray.sub (ra, 0) + RealArray.sub (ra, 3)))))
                  [(0, 0.0), (3, ~2.5), (2, 0.0 / 0.0), (4, 1.0), (~1, 1.0), (minInt, 1.0)]
val () = show "rsign" (fn () => b (Real.signBit (RealArray.sub (ra, 1))) ^ " " ^ b (Real.isNan (RealArray.sub (ra, 2))))

(* ---- a real as an int and an int as a real, which the register VM does in
   its loop and its JIT in line (docs/plans/performance-64bit.md, the work
   after the heap layout, 1): real_trunc real_floor real_ceil real_abs
   int_to_real. What an int does not hold, an infinity and a NaN are the
   primitive's, with Overflow and Domain. *)
val conv = [0.0, ~0.0, 0.5, ~0.5, 1.5, ~1.5, 2.5, ~2.5, 0.999999999, ~0.999999999, 1E10, ~1E10, 4.9E~324, ~4.9E~324,
            4611686018427387903.0, 4611686018427387904.0, ~4611686018427387904.0, ~4611686018427388000.0,
            ~4611686018427389000.0, 9.3E18, ~9.3E18, 1E300, ~1E300, 1.0 / 0.0, ~1.0 / 0.0, 0.0 / 0.0,
            123456789.75, ~123456789.25]
fun showc (name : string) (f : unit -> string) =
  print (name ^ ": " ^ (f () handle Overflow => "Overflow" | Domain => "Domain" | e => "exception " ^ exnName e) ^ "\n")
val () = List.app (fn r =>
           (showc ("trunc " ^ Real.toString r) (fn () => Int.toString (Real.trunc r));
            showc ("floor " ^ Real.toString r) (fn () => Int.toString (Real.floor r));
            showc ("ceil " ^ Real.toString r) (fn () => Int.toString (Real.ceil r));
            showc ("abs " ^ Real.toString r) (fn () => Real.toString (Real.abs r) ^ (if Real.signBit (Real.abs r) then " signed" else ""))))
         conv
val () = List.app (fn i => showc ("real " ^ Int.toString i) (fn () => Real.fmt (StringCvt.SCI (SOME 17)) (real i)))
                  [0, 1, ~1, maxInt, minInt, 9007199254740993, ~9007199254740993, 123456789]

(* ---- the functions of the C library on reals, which the register VM's
   JIT calls itself, the live homes kept around the call as they are
   (docs/plans/performance-64bit.md, the work after the heap layout, 3):
   real_exp real_ln real_sin real_cos real_tan real_atan real_sinh
   real_cosh real_tanh real_atan2 real_pow. Every digit, and the sign of
   a zero. *)
fun r17 (x : real) = Real.fmt (StringCvt.SCI (SOME 17)) x ^ (if Real.signBit x then "-" else "+")
val args = [0.0, ~0.0, 0.5, ~0.5, 1.0, ~1.0, 2.0, Math.pi, 1E22, ~1E22, 1E300, ~1E300, 2.2E~308, 4.9E~324,
            709.0, 710.0, ~745.0, 1.0 / 0.0, ~1.0 / 0.0, 0.0 / 0.0]
val () = List.app (fn x =>
           print (r17 x ^ ": exp " ^ r17 (Math.exp x) ^ " ln " ^ r17 (Math.ln x) ^ " sin " ^ r17 (Math.sin x)
                  ^ " cos " ^ r17 (Math.cos x) ^ " tan " ^ r17 (Math.tan x) ^ " atan " ^ r17 (Math.atan x)
                  ^ " sinh " ^ r17 (Math.sinh x) ^ " cosh " ^ r17 (Math.cosh x) ^ " tanh " ^ r17 (Math.tanh x) ^ "\n"))
         args
val pairs = [(0.0, ~1.0), (~0.0, ~1.0), (0.0, 0.0), (~1.0, 1.0 / 0.0), (0.0 / 0.0, 0.0), (1.0, 0.0 / 0.0),
             (~8.0, 1.0 / 3.0), (2.0, 0.5), (2.0, 1024.0), (2.0, ~1075.0), (~2.0, 3.0), (10.0, ~2.0),
             (1.0 / 0.0, ~1.0 / 0.0), (~1.0 / 0.0, 1.0 / 0.0), (~0.0, ~0.0), (1E300, 1E~300)]
val () = List.app (fn (x, y) =>
           print (r17 x ^ " " ^ r17 y ^ ": pow " ^ r17 (Math.pow (x, y)) ^ " atan2 " ^ r17 (Math.atan2 (x, y)) ^ "\n"))
         pairs

(* ---- `=` where no walk is needed, the identity of exceptions and the
   order of strings, which the register VM does in its loop and its JIT in
   line (docs/plans/performance.md, M5): poly_eq ptr_eq string_order
   string_lt string_le string_gt string_ge. Strings of every length about
   a word's and two words', each against a copy made as the program runs
   (another object of the same bytes, whose bytes past its length are
   anyone's), bytes past 127 and zeros; refs, arrays and boxes of numbers;
   a value against itself. *)
val strs = ["", "a", "b", "ab", "abc", "abcdefg", "abcdefgh", "abcdefgi", "abcdefghi", "abcdefghj",
            "abcdefghijklmno", "abcdefghijklmnop", "abcdefghijklmnoq", "abcdefghijklmnopq", "abcdefghijklmnopr",
            "\255", "\128a", "a\000", "a\000b", "abcdefghijklmnopqrstuvwxyz0123456789", "abcdefghijklmnopqrstuvwxyz0123456788"]
val copies = List.map (fn s => String.implode (String.explode s)) strs
val () = List.app (fn s => List.app (fn t =>
           show ("streq " ^ String.toString s ^ " " ^ String.toString t)
                (fn () => b (s = t) ^ b (s < t) ^ b (s <= t) ^ b (s > t) ^ b (s >= t) ^ " " ^ ord3 (String.compare (s, t))))
           copies) strs
val r1 = ref 1
val r2 = ref 1
val a1 = Array.array (2, 0)
val a2 = Array.array (2, 0)
val c1 = CharArray.array (2, #"a")
val c2 = CharArray.array (2, #"a")
val l1 = [1, 2, 3]
val () = show "eq refs" (fn () => b (r1 = r1) ^ b (r1 = r2) ^ b (!r1 = !r2))
val () = show "eq arrays" (fn () => b (a1 = a1) ^ b (a1 = a2) ^ b (c1 = c1) ^ b (c1 = c2))
val () = show "eq itself" (fn () => b (l1 = l1) ^ b ((l1, "x") = (l1, "x")) ^ b (SOME l1 = SOME l1) ^ b ([r1] = [r1]) ^ b ([r1] = [r2]))
val big = Int64.fromInt maxInt * 2
val () = show "eq boxes" (fn () => b (big = big) ^ b (big = Int64.fromInt maxInt * 2) ^ b (big = big + 1)
                                   ^ b (big = 1) ^ b (Int64.fromInt 1 = 1))
fun exn (e : exn) = (raise e) handle Fail _ => "Fail" | Div => "Div" | Subscript => "Subscript" | Overflow => "Overflow" | _ => "other"
val () = show "exceptions" (fn () => String.concatWith " " (List.map exn [Fail "x", Div, Subscript, Overflow, Size, Chr]))

(* ---- a 64-bit number made an int, a word or the other 64-bit number:
   int64_to_int word64_to_int word64_to_int_x word64_to_word word64_to_int64
   word64_from_int64. Each of a number out of a list, whose representation the
   compiler does not know, of one out of a constructor by a polymorphic
   function, and of one just computed, which is 64 bits in a register; on both
   sides of what an int and a word hold, and of what a value holds without a
   box. And each in a loop that carries the number, and its sum with it. *)
val int64ToInt = _prim "int64_to_int" : Int64.int -> int
val word64ToInt = _prim "word64_to_int" : Word64.word -> int
val word64ToIntX = _prim "word64_to_int_x" : Word64.word -> int
val word64ToWord = _prim "word64_to_word" : Word64.word -> word
val word64ToInt64 = _prim "word64_to_int64" : Word64.word -> Int64.int
val int64ToWord64 = _prim "word64_from_int64" : Int64.int -> Word64.word
datatype 'a held = Held of 'a | Empty
fun given (Held x, _) = x | given (Empty, d) = d
fun holds x = List.nth ([Empty, Held x], List.length [x])
val no64 = ref (Int64.fromInt 0)
val no64w = ref (Word64.fromInt 0)
val int64s = List.map (valOf o Int64.fromString)
  ["0", "1", "~1", "~7", "4611686018427387903", "4611686018427387904", "~4611686018427387904", "~4611686018427387905",
   "9223372036854775807", "~9223372036854775808"]
fun shape f x = f x handle Overflow => "Overflow"
fun three (name, text, f, add) x =
  show (name ^ " " ^ text x) (fn () => shape f x ^ " " ^ shape (fn x => f (given (holds x, x))) x ^ " " ^ shape (fn x => f (add x)) x)
fun ofInt64 x =
  let val add = fn x => x + !no64
  in
    three ("int64 to int", Int64.toString, Int.toString o int64ToInt, add) x;
    three ("int64 to word64", Int64.toString, Word64.toString o int64ToWord64, add) x
  end
fun ofWord64 w =
  let val add = fn w => w + !no64w
  in
    three ("word64 to int", Word64.toString, Int.toString o word64ToInt, add) w;
    three ("word64 to int, signed", Word64.toString, Int.toString o word64ToIntX, add) w;
    three ("word64 to word", Word64.toString, Word.toString o word64ToWord, add) w;
    three ("word64 to int64", Word64.toString, Int64.toString o word64ToInt64, add) w
  end
val () = List.app ofInt64 int64s
val word64s = List.map int64ToWord64 int64s
val () = List.app ofWord64 word64s
fun sumInt (0, _ : Int64.int, sum) = sum
  | sumInt (n, x, sum) = sumInt (n - 1, x + 1, sum + int64ToInt x)
fun sumIntX (0, _ : Word64.word, sum) = sum
  | sumIntX (n, w, sum) = sumIntX (n - 1, w + 0w1, sum + word64ToIntX w)
fun sumWord (0, _ : Word64.word, sum) = sum
  | sumWord (n, w, sum) = sumWord (n - 1, w + 0w1, sum + word64ToWord w)
fun sumInt64 (0, _ : Word64.word, sum) = sum
  | sumInt64 (n, w, sum) = sumInt64 (n - 1, w + 0w1, Int64.- (word64ToInt64 w, sum))
fun sumWord64 (0, _ : Int64.int, sum) = sum
  | sumWord64 (n, x, sum) = sumWord64 (n - 1, x - 1, Word64.xorb (sum, Word64.~>> (int64ToWord64 x, 0w2)))
val () = List.app (fn x => show ("int64 loop " ^ Int64.toString x)
  (fn () => shape (fn x => Int.toString (sumInt (3, x, 0))) x ^ " " ^ shape (fn x => Word64.toString (sumWord64 (3, x, 0w0))) x)) int64s
val () = List.app (fn w => show ("word64 loop " ^ Word64.toString w)
  (fn () => shape (fn w => Int.toString (sumIntX (3, w, 0))) w ^ " " ^ Word.toString (sumWord (3, w, 0w0)) ^ " "
            ^ shape (fn w => Int64.toString (sumInt64 (3, w, 0))) w)) word64s

(* ---- a primitive of two arguments that fails takes both from the VM's
   stack: a call whose failure left one there (the concurrent-runtime
   roadmap, M4) gave what is computed around it another operand, and ran
   the stack full where it was made again and again *)
val inetAddr = _prim "socket_inet_addr" : string * int -> string
val inet6Addr = _prim "socket_inet6_addr" : string * int -> string
val () = show "no address" (fn () => Int.toString (100 + size (inetAddr ("not an address", 1)))
                                     ^ " " ^ Int.toString (200 + size (inet6Addr ("not an address", 2))))
val () = show "no addresses" (fn () =>
  let fun go (0, n) = n | go (k, n) = go (k - 1, n + size (inetAddr ("not an address", k)))
  in Int.toString (go (1000, 7)) end)
