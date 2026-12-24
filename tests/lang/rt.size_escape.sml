(* The length escape (runtime/value.h, LEN_ESCAPE; the lifting-limits roadmap's M6), at small scale: on
   bin/runevm-escape and bin/runevm-stack-escape (tests/runner/lang.sml's escape ways) every object of 2^21
   elements or bytes or more takes it, its length in its huge chunk's header, and the output is the same as on
   every other VM. Each kind of object at 2^21 and 2^21 + 1 (the escape's first lengths), made, read, copied,
   sliced and compared, one at a time and with few allocations while it lives: the ways that verify the heap
   at every forced collection walk all of it each time (rt.gc_huge-chunks). Compiled at -O2 (.cargs) for that:
   -O1, which puts no function called once at its call, makes a pair for each element of two of its folds,
   4.2 million of them, and a collection at each took over 900 s. *)
val e = 2097152
fun h (acc, x) = (acc * 31 + x) mod 1000000007
fun say s = print (s ^ "\n")
fun i2s n = Int.toString n
fun b2s b = Bool.toString b

(* strings: ^, concat, substring, extract, sub, size, compare, = (the walk's and the string's) *)
fun strings n =
  let val a = CharVector.tabulate (n, fn i => Char.chr (97 + i mod 26))
      val b = a ^ "!"
      val c = String.concat [a, "x", a]
      val j = a ^ "x" ^ a            (* a chain, joined at once *)
      val k = "<" ^ a ^ "x" ^ a
      val d = String.substring (c, n + 1, n)
      val g = CharVector.tabulate (n, fn i => if i = n - 1 then #"!" else Char.chr (97 + i mod 26))
  in say ("string " ^ i2s n ^ " sizes " ^ i2s (size a) ^ " " ^ i2s (size b) ^ " " ^ i2s (size c) ^ " " ^ i2s (size d)
          ^ " last " ^ str (String.sub (b, n)) ^ " tail " ^ String.extract (a, n - 3, NONE)
          ^ " chain " ^ b2s (j = c) ^ " " ^ i2s (size k) ^ " " ^ b2s (String.extract (k, 1, NONE) = c)
          ^ " eq " ^ b2s (a = d) ^ " " ^ b2s (a = g) ^ " " ^ b2s (a = b)
          ^ " cmp " ^ (case String.compare (a, g) of LESS => "<" | EQUAL => "=" | GREATER => ">")
          ^ " " ^ b2s (a < b) ^ " " ^ b2s (g > a)
          ^ " poly " ^ b2s ((a, 1) = (d, 1)) ^ " " ^ b2s (SOME a = SOME g)
          ^ " sub " ^ String.substring (c, 2 * n - 2, 3)
          ^ " hash " ^ i2s (CharVector.foldl (fn (ch, acc) => h (acc, ord ch)) 0 g))
  end

(* byte arrays (Word8Array, CharArray), their vectors, copy, slices *)
fun bytes n =
  let val a = Word8Array.array (n, 0w7)
      val () = Word8Array.update (a, n - 1, 0w9)
      val v = Word8Array.vector a
      val b = Word8Array.array (n + 5, 0w1)
      val () = Word8Array.copy {src = a, dst = b, di = 5}
      val s = Word8ArraySlice.vector (Word8ArraySlice.slice (b, n - 2, SOME 7))
      val ca = CharArray.array (n, #"q")
      val () = CharArray.update (ca, n - 1, #"z")
      val cv = CharArray.vector ca
  in say ("bytes " ^ i2s n ^ " len " ^ i2s (Word8Array.length a) ^ " " ^ i2s (Word8Vector.length v) ^ " "
          ^ i2s (Word8Array.length b) ^ " last " ^ Word8.toString (Word8Array.sub (a, n - 1)) ^ " "
          ^ Word8.toString (Word8Vector.sub (v, n - 1)) ^ " " ^ Word8.toString (Word8Array.sub (b, n + 4))
          ^ " slice " ^ String.concatWith "," (Word8Vector.foldr (fn (w, l) => Word8.toString w :: l) [] s)
          ^ " chars " ^ i2s (size cv) ^ " " ^ str (String.sub (cv, n - 1)) ^ " eq " ^ b2s (v = Word8Array.vector a)
          ^ " hash " ^ i2s (Word8Vector.foldl (fn (w, acc) => h (acc, Word8.toInt w)) 0 v))
  end

(* reals (RealArray) *)
fun reals n =
  let val a = RealArray.array (n, 0.25)
      val () = RealArray.update (a, n - 1, 0.5)
      val () = RealArray.update (a, 0, 2.0)
  in say ("reals " ^ i2s n ^ " len " ^ i2s (RealArray.length a) ^ " ends " ^ Real.toString (RealArray.sub (a, 0))
          ^ " " ^ Real.toString (RealArray.sub (a, n - 1))
          ^ " sum " ^ Real.fmt (StringCvt.FIX (SOME 2)) (RealArray.foldl (op +) 0.0 a))
  end

(* pointer arrays and vectors: young values stored at high indices across collections; =, concat, slices *)
fun pointers n =
  let val a = Array.array (n, NONE : int list option)
      fun round r =
        if r > 6 then ()
        else (Array.update (a, n - 1 - r * 7919, SOME [r, r + 1]);
              if r mod 3 = 0 then Runtime.collect () else ();
              round (r + 1))
      val () = round 1
      val sum = Array.foldl (fn (NONE, s) => s | (SOME l, s) => h (s, List.foldl (op +) 0 l)) 0 a
      val w = Vector.tabulate (n, fn i => i)
      val w2 = Vector.tabulate (n, fn i => if i = n - 1 then 0 else i)
      val tail = Vector.foldr (op ::) [] (VectorSlice.vector (VectorSlice.slice (w, n - 4, NONE)))
      val c = Vector.concat [w, Vector.fromList [1, 2, 3]]
      val d = Array.array (n + 2, 0)
      val () = Array.copy {src = Array.array (n, 3), dst = d, di = 1}
  in say ("pointers " ^ i2s n ^ " len " ^ i2s (Array.length a) ^ " " ^ i2s (Vector.length c)
          ^ " sum " ^ i2s sum ^ " tail " ^ String.concatWith "," (map i2s tail)
          ^ " last " ^ i2s (Vector.sub (c, n + 2)) ^ " " ^ i2s (Array.sub (d, n)) ^ " " ^ i2s (Array.sub (d, n + 1))
          ^ " veq " ^ b2s (w = w2) ^ " " ^ b2s (w = Vector.tabulate (n, fn i => i))
          ^ " found " ^ (case Vector.findi (fn (_, x) => x = n - 1) w of SOME (i, _) => i2s i | NONE => "none"))
  end

val () = List.app (fn n => (strings n; bytes n; reals n; pointers n; Runtime.collect ())) [e, e + 1]
val () = say "done"
