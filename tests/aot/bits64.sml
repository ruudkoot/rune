(* 64-bit numbers kept as their bits (D27 B, the same path as the reals'):
   the back end holds an Int64.int or a Word64.word that it works out in a
   floating-point register, and across a call in a raw slot, and makes its
   value -- an immediate, or a box past 63 bits -- where one is wanted. Here
   each operation is given its operands both ways, as values out of a list
   and as bits just worked out, and its result is read both ways; what it
   should be is worked out in IntInf. Then Overflow raised past bits that
   the handler reads, bits across calls in a deep recursion and in calls
   that collect, moves of them at a loop's end, and two generators whose
   numbers are published: FNV-1a (the test vectors of its authors) and
   splitmix64 (seed 1234567, as other languages' have it). *)
type w = Word64.word
type i = Int64.int
val two64 = IntInf.pow (2, 64) and two63 = IntInf.pow (2, 63) and two62 = IntInf.pow (2, 62)
val checks = ref 0 and wrong = ref 0
fun check (name, a, b, got : IntInf.int option, want) =
  (checks := !checks + 1;
   if got = want then ()
   else (wrong := !wrong + 1;
         if !wrong > 20 then ()
         else print (name ^ " of " ^ IntInf.toString a ^ ", " ^ IntInf.toString b ^ ": "
                     ^ (case got of SOME n => IntInf.toString n | NONE => "Overflow") ^ "\n")))
fun tell name = (print (name ^ ": " ^ Int.toString (!checks) ^ " checks, " ^ Int.toString (!wrong) ^ " wrong\n"); checks := 0; wrong := 0)

(* ---- words ---- *)
val words : w list =
  [0w0, 0w1, 0w2, 0wx7FFFFFFF, 0wx80000000, 0wxFFFFFFFF, 0wx3FFFFFFFFFFFFFFF, 0wx4000000000000000, 0wx7FFFFFFFFFFFFFFF,
   0wx8000000000000000, 0wx8000000000000001, 0wxC000000000000000, 0wxFFFFFFFFFFFFFFFF, 0wx123456789ABCDEF, 0wxFEDCBA9876543210]
val key = valOf (Word64.fromString "A5A5A5A5A5A5A5A5") (* no constant of the code's *)
fun unW (x : w) = Word64.toLargeInt x
fun unB b = if b then 1 else 0 : IntInf.int
fun unO LESS = ~1 | unO EQUAL = 0 | unO GREATER = 1 : IntInf.int
fun wrap (n : IntInf.int) = IntInf.mod (n, two64)
fun asInt (n : IntInf.int) = if IntInf.>= (n, two63) then IntInf.- (n, two64) else n
(* each operation written out in its own functions: v on values, its result
   a value; f on bits, its result's bits read by an operation again *)
fun op2 (name, v : w * w -> w, f : w * w * w -> w, model : IntInf.int * IntInf.int -> IntInf.int) =
  List.app (fn a => List.app (fn b =>
      let val want = SOME (wrap (model (unW a, unW b)))
      in check (name, unW a, unW b, SOME (unW (v (a, b))), want);
         check (name ^ " on bits", unW a, unW b, SOME (unW (f (Word64.xorb (a, key), Word64.xorb (b, key), key))), want) end) words) words
fun x3 (a : w, k : w) = Word64.xorb (a, k)
val () = op2 ("+", fn (a, b) => a + b, fn (a, b, k) => x3 (x3 (x3 (a, k) + x3 (b, k), k), k), IntInf.+)
val () = op2 ("-", fn (a, b) => a - b, fn (a, b, k) => x3 (x3 (x3 (a, k) - x3 (b, k), k), k), IntInf.-)
val () = op2 ("*", fn (a, b) => a * b, fn (a, b, k) => x3 (x3 (x3 (a, k) * x3 (b, k), k), k), IntInf.* )
val () = op2 ("andb", Word64.andb, fn (a, b, k) => x3 (x3 (Word64.andb (x3 (a, k), x3 (b, k)), k), k), IntInf.andb)
val () = op2 ("orb", Word64.orb, fn (a, b, k) => x3 (x3 (Word64.orb (x3 (a, k), x3 (b, k)), k), k), IntInf.orb)
val () = op2 ("xorb", Word64.xorb, fn (a, b, k) => x3 (x3 (Word64.xorb (x3 (a, k), x3 (b, k)), k), k), IntInf.xorb)
val () = op2 ("notb", fn (a, _) => Word64.notb a, fn (a, _, k) => x3 (x3 (Word64.notb (x3 (a, k)), k), k), fn (a, _) => IntInf.- (IntInf.~ a, 1))
val () = op2 ("~", fn (a, _) => Word64.~ a, fn (a, _, k) => x3 (x3 (Word64.~ (x3 (a, k)), k), k), fn (a, _) => IntInf.~ a)
val () = op2 ("div", fn (a, b) => if b = 0w0 then a else a div b,
              fn (a, b, k) => let val b = x3 (b, k) in if b = 0w0 then x3 (a, k) else x3 (x3 (x3 (a, k) div b, k), k) end,
              fn (a, b) => if b = 0 then a else IntInf.div (a, b))
(* the shifts by every count to 66, written with the count a constant for some *)
val counts = List.tabulate (67, fn n => n)
val () =
  List.app (fn a =>
    let
      val n = unW a val s = asInt n val b = Word64.xorb (a, key)
      fun two (name, c, v, f, m) =
        (check (name, n, IntInf.fromInt c, SOME (unW v), SOME (wrap m)); check (name ^ " on bits", n, IntInf.fromInt c, SOME (unW f), SOME (wrap m)))
      fun left c = IntInf.<< (n, Word.fromInt c) and right c = IntInf.~>> (n, Word.fromInt c) and signed c = IntInf.~>> (s, Word.fromInt c)
    in
      List.app (fn c =>
        let val w = Word.fromInt c
        in two ("<<", c, Word64.<< (a, w), x3 (x3 (Word64.<< (x3 (b, key), w), key), key), left c);
           two (">>", c, Word64.>> (a, w), x3 (x3 (Word64.>> (x3 (b, key), w), key), key), right c);
           two ("~>>", c, Word64.~>> (a, w), x3 (x3 (Word64.~>> (x3 (b, key), w), key), key), signed c) end) counts;
      two ("<<", 0, Word64.<< (a, 0w0), Word64.<< (x3 (b, key), 0w0), left 0);
      two ("<<", 1, Word64.<< (a, 0w1), Word64.<< (x3 (b, key), 0w1), left 1);
      two ("<<", 63, Word64.<< (a, 0w63), Word64.<< (x3 (b, key), 0w63), left 63);
      two ("<<", 64, Word64.<< (a, 0w64), Word64.<< (x3 (b, key), 0w64), 0);
      two (">>", 0, Word64.>> (a, 0w0), Word64.>> (x3 (b, key), 0w0), right 0);
      two (">>", 1, Word64.>> (a, 0w1), Word64.>> (x3 (b, key), 0w1), right 1);
      two (">>", 63, Word64.>> (a, 0w63), Word64.>> (x3 (b, key), 0w63), right 63);
      two (">>", 64, Word64.>> (a, 0w64), Word64.>> (x3 (b, key), 0w64), 0);
      two ("~>>", 0, Word64.~>> (a, 0w0), Word64.~>> (x3 (b, key), 0w0), signed 0);
      two ("~>>", 1, Word64.~>> (a, 0w1), Word64.~>> (x3 (b, key), 0w1), signed 1);
      two ("~>>", 63, Word64.~>> (a, 0w63), Word64.~>> (x3 (b, key), 0w63), signed 63);
      two ("~>>", 70, Word64.~>> (a, 0w70), Word64.~>> (x3 (b, key), 0w70), signed 63)
    end) words
(* comparisons, as a value and as a branch *)
fun cmp2 (name, v : w * w -> bool, f : w * w * w -> bool, branch : w * w * w -> int, model) =
  List.app (fn a => List.app (fn b =>
      let val want = SOME (unB (model (unW a, unW b))) val p = Word64.xorb (a, key) val q = Word64.xorb (b, key)
      in check (name, unW a, unW b, SOME (unB (v (a, b))), want);
         check (name ^ " on bits", unW a, unW b, SOME (unB (f (p, q, key))), want);
         check (name ^ " branching", unW a, unW b, SOME (IntInf.fromInt (branch (p, q, key))), want) end) words) words
val () = cmp2 ("<", Word64.<, fn (a, b, k) => x3 (a, k) < x3 (b, k), fn (a, b, k) => if x3 (a, k) < x3 (b, k) then 1 else 0, IntInf.<)
val () = cmp2 ("<=", Word64.<=, fn (a, b, k) => x3 (a, k) <= x3 (b, k), fn (a, b, k) => if x3 (a, k) <= x3 (b, k) then 1 else 0, IntInf.<=)
val () = cmp2 (">", Word64.>, fn (a, b, k) => x3 (a, k) > x3 (b, k), fn (a, b, k) => if x3 (a, k) > x3 (b, k) then 1 else 0, IntInf.>)
val () = cmp2 (">=", Word64.>=, fn (a, b, k) => x3 (a, k) >= x3 (b, k), fn (a, b, k) => if x3 (a, k) >= x3 (b, k) then 1 else 0, IntInf.>=)
val () = cmp2 ("=", fn (a, b) => a = b, fn (a, b, k) => x3 (a, k) = x3 (b, k), fn (a, b, k) => if x3 (a, k) = x3 (b, k) then 1 else 0, op =)
val () = List.app (fn a => List.app (fn b =>
           let val want = SOME (unO (IntInf.compare (unW a, unW b)))
           in check ("compare", unW a, unW b, SOME (unO (Word64.compare (a, b))), want);
              check ("compare on bits", unW a, unW b, SOME (unO (Word64.compare (Word64.xorb (x3 (a, key), key), Word64.xorb (x3 (b, key), key)))), want)
           end) words) words
(* conversions *)
val ints : int list = [0, 1, ~1, 4611686018427387903, ~4611686018427387904, 123456789, ~987654321]
fun try f = SOME (f ()) handle Overflow => NONE
fun fits (n : IntInf.int) = if IntInf.< (n, two62) andalso IntInf.>= (n, IntInf.~ two62) then SOME n else NONE
val () = List.app (fn a =>
           let val n = unW a val b = Word64.xorb (a, key)
               fun li f = try (fn () => IntInf.fromInt (f ()))
           in check ("toInt", n, 0, li (fn () => Word64.toInt a), fits n);
              check ("toInt on bits", n, 0, li (fn () => Word64.toInt (x3 (b, key))), fits n);
              check ("toIntX", n, 0, li (fn () => Word64.toIntX a), fits (asInt n));
              check ("toIntX on bits", n, 0, li (fn () => Word64.toIntX (x3 (b, key))), fits (asInt n));
              check ("fromLarge", n, 0, SOME (Word.toLargeInt (Word.fromLarge a)), SOME (IntInf.mod (n, two63)));
              check ("fromLarge on bits", n, 0, SOME (Word.toLargeInt (Word.fromLarge (x3 (b, key)))), SOME (IntInf.mod (n, two63)));
              check ("toLarge", n, 0, SOME (unW (x3 (Word.toLarge (Word.fromLarge a), 0w0))), SOME (IntInf.mod (n, two63)));
              check ("toLargeX", n, 0, SOME (unW (Word.toLargeX (Word.fromLarge a))),
                     SOME (wrap (let val m = IntInf.mod (n, two63) in if IntInf.>= (m, two62) then IntInf.- (m, two63) else m end)));
              check ("toLargeX on bits", n, 0, SOME (unW (x3 (x3 (Word.toLargeX (Word.fromLarge a), key), key))),
                     SOME (wrap (let val m = IntInf.mod (n, two63) in if IntInf.>= (m, two62) then IntInf.- (m, two63) else m end)))
           end) words
val () = List.app (fn n =>
           (check ("fromInt", IntInf.fromInt n, 0, SOME (unW (Word64.fromInt n)), SOME (wrap (IntInf.fromInt n)));
            check ("fromInt on bits", IntInf.fromInt n, 0, SOME (unW (x3 (x3 (Word64.fromInt n, key), key))), SOME (wrap (IntInf.fromInt n))))) ints
val () = tell "Word64"

(* ---- integers ---- *)
val int64s : i list =
  [0, 1, ~1, 2, ~2, 4611686018427387903, 4611686018427387904, ~4611686018427387904, ~4611686018427387905, 9223372036854775807,
   ~9223372036854775807, ~9223372036854775807 - 1, 3037000499, 3037000500, ~3037000500, 2147483648, ~2147483648]
fun unI (x : i) = Int64.toLarge x
fun in64 (n : IntInf.int) = if IntInf.< (n, two63) andalso IntInf.>= (n, IntInf.~ two63) then SOME n else NONE
val zero = Int64.fromInt (length (CommandLine.arguments ()))
fun r3 (a : i, z : i) = a + z   (* its operand's bits worked out: z is 0 *)
fun iop2 (name, v : i * i -> i, f : i * i * i -> i, model) =
  List.app (fn a => List.app (fn b =>
      let val want = in64 (model (unI a, unI b))
      in check (name, unI a, unI b, try (fn () => unI (v (a, b))), want);
         check (name ^ " on bits", unI a, unI b, try (fn () => unI (f (a, b, zero))), want) end) int64s) int64s
val () = iop2 ("+", fn (a, b) => a + b, fn (a, b, z) => r3 (r3 (a, z) + r3 (b, z), z), IntInf.+)
val () = iop2 ("-", fn (a, b) => a - b, fn (a, b, z) => r3 (r3 (a, z) - r3 (b, z), z), IntInf.-)
val () = iop2 ("*", fn (a, b) => a * b, fn (a, b, z) => r3 (r3 (a, z) * r3 (b, z), z), IntInf.* )
val () = iop2 ("~", fn (a, _) => ~ a, fn (a, _, z) => r3 (~ (r3 (a, z)), z), fn (a, _) => IntInf.~ a)
val () = iop2 ("div", fn (a, b) => if b = 0 then a else a div b,
               fn (a, b, z) => let val b = r3 (b, z) in if b = 0 then r3 (a, z) else r3 (r3 (a, z) div b, z) end,
               fn (a, b) => if b = 0 then a else IntInf.div (a, b))
(* Overflow raised with the operands' bits in registers, which the handler
   reads *)
fun kept (a : i, b : i, z : i) : IntInf.int =
  let val p = a + z val q = b + z val s = p - z
  in unI (p * q) handle Overflow => IntInf.+ (IntInf.* (unI (p - z), 1000), IntInf.+ (unI (q + z), unI s)) end
val () = List.app (fn a => List.app (fn b =>
           check ("a handler's bits", unI a, unI b, SOME (kept (a, b, zero)),
                  SOME (case in64 (IntInf.* (unI a, unI b)) of
                          SOME n => n | NONE => IntInf.+ (IntInf.* (unI a, 1000), IntInf.+ (unI b, unI a))))) int64s) int64s
fun icmp2 (name, v : i * i -> bool, f : i * i * i -> bool, model) =
  List.app (fn a => List.app (fn b =>
      let val want = SOME (unB (model (unI a, unI b)))
      in check (name, unI a, unI b, SOME (unB (v (a, b))), want);
         check (name ^ " on bits", unI a, unI b, SOME (unB (f (a, b, zero))), want) end) int64s) int64s
val () = icmp2 ("<", Int64.<, fn (a, b, z) => r3 (a, z) < r3 (b, z), IntInf.<)
val () = icmp2 ("<=", Int64.<=, fn (a, b, z) => r3 (a, z) <= r3 (b, z), IntInf.<=)
val () = icmp2 (">", Int64.>, fn (a, b, z) => r3 (a, z) > r3 (b, z), IntInf.>)
val () = icmp2 (">=", Int64.>=, fn (a, b, z) => r3 (a, z) >= r3 (b, z), IntInf.>=)
val () = icmp2 ("=", fn (a, b) => a = b, fn (a, b, z) => r3 (a, z) = r3 (b, z), op =)
val () = List.app (fn a => List.app (fn b =>
           let val want = SOME (unO (IntInf.compare (unI a, unI b)))
           in check ("compare", unI a, unI b, SOME (unO (Int64.compare (a, b))), want);
              check ("compare on bits", unI a, unI b, SOME (unO (Int64.compare (r3 (a, zero), r3 (b, zero)))), want) end) int64s) int64s
val () = List.app (fn a =>
           (check ("toInt", unI a, 0, try (fn () => IntInf.fromInt (Int64.toInt a)), fits (unI a));
            check ("toInt on bits", unI a, 0, try (fn () => IntInf.fromInt (Int64.toInt (r3 (a, zero)))), fits (unI a)))) int64s
val () = List.app (fn n =>
           (check ("fromInt", IntInf.fromInt n, 0, SOME (unI (Int64.fromInt n)), SOME (IntInf.fromInt n));
            check ("fromInt on bits", IntInf.fromInt n, 0, SOME (unI (Int64.fromInt n + zero)), SOME (IntInf.fromInt n)))) ints
val () = tell "Int64"

(* ---- across calls: in raw slots, deep, and with collections between ---- *)
fun junk (n : int, l : int list) : int = if n = 0 then length l else junk (n - 1, if n mod 16 = 0 then [n] else n :: l)
fun deep (n : int, a : w, b : i) : w =
  if n = 0 then Word64.fromInt (junk (20, [])) + a
  else
    let
      val c = a * 0wx5851F42D4C957F2D + 0w1 val d = b * 3 + 1 handle Overflow => b div 5
      val r = deep (n - 1, c, d)
      val () = if n mod 97 = 0 then ignore (junk (40, [])) else ()
    in Word64.xorb (r, c) + Word64.fromLargeInt (Int64.toLarge d) end
fun model (n : int, a : IntInf.int, b : IntInf.int) : IntInf.int =
  if n = 0 then wrap (IntInf.+ (16, a))   (* junk (20, []) is 16 long *)
  else
    let
      val c = wrap (IntInf.+ (IntInf.* (a, 0x5851F42D4C957F2D), 1))
      val d = let val t = IntInf.* (b, 3) in if in64 t = NONE orelse in64 (IntInf.+ (t, 1)) = NONE then IntInf.div (b, 5) else IntInf.+ (t, 1) end
    in wrap (IntInf.+ (IntInf.xorb (model (n - 1, c, d), c), d)) end
val () = List.app (fn (n, a, b) => check ("deep", IntInf.fromInt n, a, SOME (unW (deep (n, Word64.fromLargeInt a, Int64.fromLarge b))), SOME (model (n, a, b))))
                  [(1, 5, 7), (100, 0xFFFFFFFFFFFFFFFF, ~3), (300, 0x8000000000000000, 1), (1000, 1, 4611686018427387904)]
(* moves at a loop's end: three rotated, one of them made in the loop *)
fun rotate (n : int, a : w, b : w, c : w) : w =
  if n = 0 then Word64.xorb (a, Word64.>> (b, 0w1)) + c else rotate (n - 1, b, c, Word64.xorb (a + b, Word64.<< (c, 0w1)))
fun rotateM (0, a, b, c) = wrap (IntInf.+ (IntInf.xorb (a, IntInf.~>> (b, 0w1)), c))
  | rotateM (n, a, b, c) = rotateM (n - 1, b, c, IntInf.xorb (wrap (IntInf.+ (a, b)), wrap (IntInf.<< (c, 0w1))))
val () = List.app (fn n => check ("rotate", IntInf.fromInt n, 0, SOME (unW (rotate (n, 0w1, 0wxC000000000000000, key))),
                                  SOME (rotateM (n, 1, 0xC000000000000000, unW key)))) [0, 1, 2, 3, 4, 100]
val () = tell "calls and loops"

fun fnv (s : string) : w =
  let fun go (k, h : w) = if k = size s then h
                          else go (k + 1, Word64.xorb (h, Word64.fromInt (Char.ord (String.sub (s, k)))) * 0wx100000001B3)
  in go (0, 0wxCBF29CE484222325) end
val () = List.app (fn s => print ("fnv1a \"" ^ s ^ "\" " ^ Word64.toString (fnv s) ^ "\n")) ["", "a", "foobar"]
fun split (n : int, s : w) : unit =
  if n = 0 then ()
  else
    let
      val s = s + 0wx9E3779B97F4A7C15
      val z = Word64.xorb (s, Word64.>> (s, 0w30)) * 0wxBF58476D1CE4E5B9
      val z = Word64.xorb (z, Word64.>> (z, 0w27)) * 0wx94D049BB133111EB
      val z = Word64.xorb (z, Word64.>> (z, 0w31))
    in print ("splitmix64 " ^ IntInf.toString (Word64.toLargeInt z) ^ "\n"); split (n - 1, s) end
val () = split (5, 0w1234567)
