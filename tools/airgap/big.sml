(* big.sml: the cases of the air-gap kit (docs/testing.md, *The air-gap kit*; docs/plans/lifting-limits.md,
   E8 and M9). One program; the case and its sizes are arguments, so that the same compiled program runs at any
   scale, and run.sh runs it once for each case and engine:

     big CASE ARG ...

   It prints one line on stdout and exits:
     OK detail    the case holds                  (status 0)
     SKIP reason  the case could not be tried     (status 0)
     NO detail    the case does not hold          (status 1); "NO cap ..." when a maxLen is below the target
     EXN name     an exception nobody expected    (status 1)
   Progress goes to stderr, which run.sh keeps in its log. Sizes are ints: 63 bits on every Rune VM. *)

structure BigLib =
struct
  fun line s = (print (s ^ "\n"); TextIO.flushOut TextIO.stdOut)
  fun note s = (TextIO.output (TextIO.stdErr, "  " ^ s ^ "\n"); TextIO.flushOut TextIO.stdErr)
  fun done (s, status) = (line s; OS.Process.exit status)
  fun ok s = done ("OK " ^ s, OS.Process.success)
  fun skip s = done ("SKIP " ^ s, OS.Process.success)
  fun no s = done ("NO " ^ s, OS.Process.failure)
  val i2s = Int.toString

  fun int s = case Int.fromString s of SOME n => n | NONE => (no ("bad argument " ^ s); 0)

  (* the target a case is about, against the cap the Basis gives: "NO cap" when the cap is below it *)
  fun needCap (name, cap, target) =
    if cap < target then no ("cap " ^ name ^ "=" ^ i2s cap ^ "<" ^ i2s target) else ()

  (* what a check found: the first that fails ends the case *)
  fun expect (what, b) = if b then () else no what

  (* VmSize of this process in kB (Linux), 0 where /proc has none *)
  fun vmSize () =
    let
      val f = TextIO.openIn "/proc/self/status"
      fun go () =
        case TextIO.inputLine f of
          NONE => 0
        | SOME l =>
            if String.isPrefix "VmSize:" l
            then (case List.filter (fn t => t <> "") (String.tokens Char.isSpace (String.extract (l, 7, NONE))) of
                    n :: _ => getOpt (Int.fromString n, 0)
                  | [] => 0)
            else go ()
      val n = go ()
    in TextIO.closeIn f; n end
    handle _ => 0

  fun stats () = let val s = Runtime.stats () in (#minorCollections s, #majorCollections s) end

  (* ---- B01: maxLen + 1 raises Size, before anything is made, for every structure ---- *)
  val tried = ref 0
  val wrong = ref ([] : string list)
  val most = case Int.maxInt of SOME m => m | NONE => 0
  fun expectSize (name, len, f) =
    if Int.maxInt <> NONE andalso len >= most then ()   (* maxLen + 1 is no int: nothing to try *)
    else
      (tried := !tried + 1;
       (f (len + 1); wrong := name :: !wrong)
       handle Size => ()
            | Fail _ => wrong := (name ^ "(f)") :: !wrong   (* tabulate applied f *)
            | e => wrong := (name ^ "(" ^ exnName e ^ ")") :: !wrong)
  fun never _ = raise Fail "f applied"

end

functor MonoA (A : MONO_ARRAY) = struct
  fun check (name, e) =
    (BigLib.expectSize (name ^ ".array", A.maxLen, fn n => ignore (A.array (n, e)));
     BigLib.expectSize (name ^ ".tabulate", A.maxLen, fn n => ignore (A.tabulate (n, BigLib.never))))
end
functor MonoV (V : MONO_VECTOR) = struct
  fun check name = BigLib.expectSize (name ^ ".tabulate", V.maxLen, fn n => ignore (V.tabulate (n, BigLib.never)))
end
functor MonoA2 (A : MONO_ARRAY2) = struct
  fun check (name, e) =
    (BigLib.expectSize (name ^ ".array", Array.maxLen, fn n => ignore (A.array (n, 1, e)));
     BigLib.expectSize (name ^ ".tabulate", Array.maxLen, fn n => ignore (A.tabulate Array2.RowMajor (n, 1, BigLib.never))))
end

structure Big =
struct
  open BigLib

  (* ---- B00: what the VM is ---- *)
  fun probe () =
    ok ("A=" ^ i2s Array.maxLen ^ " V=" ^ i2s Vector.maxLen ^ " S=" ^ i2s String.maxSize
        ^ " W8A=" ^ i2s Word8Array.maxLen ^ " CA=" ^ i2s CharArray.maxLen ^ " RA=" ^ i2s RealArray.maxLen
        ^ " W8V=" ^ i2s Word8Vector.maxLen ^ " P=" ^ (case Int.precision of SOME p => i2s p | NONE => "inf")
        ^ " vm=" ^ i2s (vmSize ()))

  structure CA = MonoA (CharArray) structure W8A = MonoA (Word8Array) structure RA = MonoA (RealArray)
  structure BA = MonoA (BoolArray) structure IA = MonoA (IntArray) structure I8A = MonoA (Int8Array)
  structure I16A = MonoA (Int16Array) structure I32A = MonoA (Int32Array) structure I64A = MonoA (Int64Array)
  structure LIA = MonoA (LargeIntArray) structure WA = MonoA (WordArray) structure W16A = MonoA (Word16Array)
  structure W32A = MonoA (Word32Array) structure W64A = MonoA (Word64Array) structure R32A = MonoA (Real32Array)
  structure WCA = MonoA (WideCharArray)
  structure CV = MonoV (CharVector) structure W8V = MonoV (Word8Vector) structure RV = MonoV (RealVector)
  structure BV = MonoV (BoolVector) structure IV = MonoV (IntVector) structure I8V = MonoV (Int8Vector)
  structure I16V = MonoV (Int16Vector) structure I32V = MonoV (Int32Vector) structure I64V = MonoV (Int64Vector)
  structure LIV = MonoV (LargeIntVector) structure WV = MonoV (WordVector) structure W16V = MonoV (Word16Vector)
  structure W32V = MonoV (Word32Vector) structure W64V = MonoV (Word64Vector) structure R32V = MonoV (Real32Vector)
  structure WCV = MonoV (WideCharVector)
  structure CA2 = MonoA2 (CharArray2) structure W8A2 = MonoA2 (Word8Array2) structure RA2 = MonoA2 (RealArray2)
  structure IA2 = MonoA2 (IntArray2) structure BA2 = MonoA2 (BoolArray2)

  fun sizes () =
    (expectSize ("Array.array", Array.maxLen, fn n => ignore (Array.array (n, 0)));
     expectSize ("Array.tabulate", Array.maxLen, fn n => ignore (Array.tabulate (n, never)));
     expectSize ("Vector.tabulate", Vector.maxLen, fn n => ignore (Vector.tabulate (n, never)));
     expectSize ("Array2.array", Array.maxLen, fn n => ignore (Array2.array (n, 1, 0)));
     expectSize ("Array2.tabulate", Array.maxLen, fn n => ignore (Array2.tabulate Array2.RowMajor (n, 1, never)));
     expectSize ("String(CharVector.tabulate)", String.maxSize, fn n => ignore (CharVector.tabulate (n, never)));
     expectSize ("StringCvt.padLeft", String.maxSize, fn n => ignore (StringCvt.padLeft #" " n ""));
     expectSize ("StringCvt.padRight", String.maxSize, fn n => ignore (StringCvt.padRight #" " n ""));
     expectSize ("WideString(WideCharVector.tabulate)", WideString.maxSize,
                 fn n => ignore (WideCharVector.tabulate (n, never)));
     CA.check ("CharArray", #"a"); W8A.check ("Word8Array", 0w0); RA.check ("RealArray", 0.0);
     BA.check ("BoolArray", false); IA.check ("IntArray", 0); I8A.check ("Int8Array", 0);
     I16A.check ("Int16Array", 0); I32A.check ("Int32Array", 0); I64A.check ("Int64Array", 0);
     LIA.check ("LargeIntArray", 0); WA.check ("WordArray", 0w0); W16A.check ("Word16Array", 0w0);
     W32A.check ("Word32Array", 0w0); W64A.check ("Word64Array", 0w0); R32A.check ("Real32Array", 0.0);
     WCA.check ("WideCharArray", WideChar.chr 97);
     CV.check "CharVector"; W8V.check "Word8Vector"; RV.check "RealVector"; BV.check "BoolVector";
     IV.check "IntVector"; I8V.check "Int8Vector"; I16V.check "Int16Vector"; I32V.check "Int32Vector";
     I64V.check "Int64Vector"; LIV.check "LargeIntVector"; WV.check "WordVector"; W16V.check "Word16Vector";
     W32V.check "Word32Vector"; W64V.check "Word64Vector"; R32V.check "Real32Vector";
     WCV.check "WideCharVector";
     CA2.check ("CharArray2", #"a"); W8A2.check ("Word8Array2", 0w0); RA2.check ("RealArray2", 0.0);
     IA2.check ("IntArray2", 0); BA2.check ("BoolArray2", false);
     case rev (!wrong) of
       [] => ok (i2s (!tried) ^ " raised Size")
     | ws => no (i2s (length ws) ^ "/" ^ i2s (!tried) ^ ": " ^ String.concatWith "," (List.take (ws, Int.min (4, length ws)))))

  (* ---- strings made fast: the C concatenation of one block, many times, and a tail ---- *)
  val blockLen = 65521   (* a prime: the element at 2^32 is not the one at 0 (2^32 mod 65521 = 225) *)
  val block = CharVector.tabulate (blockLen, fn i => Char.chr (33 + i mod 90))
  fun charAt j = Char.chr (33 + (j mod blockLen) mod 90)
  (* a string of n bytes (n >= 1), every byte charAt of its index, its last byte last *)
  fun bigString (n, last) =
    let
      val k = (n - 1) div blockLen
      val t = n - k * blockLen
      val tail = String.substring (block, 0, t - 1) ^ String.str last
    in String.concat (List.tabulate (k, fn _ => block) @ [tail]) end
  fun polyEq (a : ''a, b : ''a) = a = b

  (* ---- B02: maxLen itself, where memory allows ---- *)
  fun atMax budget =
    let
      val made = ref [] and skipped = ref []
      fun try (name, bytes, f) =
        if bytes > budget then skipped := name :: !skipped
        else (note ("at " ^ name ^ " " ^ i2s bytes ^ " bytes"); f (); Runtime.collect (); made := name :: !made)
      val s = String.maxSize
    in
      try ("String", s, fn () => let val x = bigString (s, #"~") in
                                   expect ("String.maxSize size", String.size x = s);
                                   expect ("String.maxSize last", String.sub (x, s - 1) = #"~") end);
      try ("Word8Array", Word8Array.maxLen,
           fn () => let val a = Word8Array.array (Word8Array.maxLen, 0w1) in
                      expect ("Word8Array last", Word8Array.sub (a, Word8Array.maxLen - 1) = 0w1) end);
      try ("CharArray", CharArray.maxLen,
           fn () => let val a = CharArray.array (CharArray.maxLen, #"c") in
                      expect ("CharArray last", CharArray.sub (a, CharArray.maxLen - 1) = #"c") end);
      try ("RealArray", 8 * RealArray.maxLen,
           fn () => let val a = RealArray.array (RealArray.maxLen, 1.5) in
                      expect ("RealArray last", Real.== (RealArray.sub (a, RealArray.maxLen - 1), 1.5)) end);
      try ("Array", 8 * Array.maxLen,
           fn () => let val a = Array.array (Array.maxLen, 7) in
                      expect ("Array last", Array.sub (a, Array.maxLen - 1) = 7) end);
      try ("Vector", 16 * Vector.maxLen,
           fn () => if Array.maxLen < Vector.maxLen then ()
                    else let val v = Array.vector (Array.array (Vector.maxLen, 3)) in
                           expect ("Vector last", Vector.sub (v, Vector.maxLen - 1) = 3) end);
      if null (!made) then skip ("mem all>" ^ i2s budget)
      else ok ("made " ^ String.concatWith "," (rev (!made))
               ^ (if null (!skipped) then "" else " mem:" ^ String.concatWith "," (rev (!skipped))))
    end

  (* ---- B03: Size from --heap-limit, and the program carries on ---- *)
  fun heapLimit want =
    let
      val live = List.tabulate (1000, fn i => (i, ref (i * 3)))
      fun attempt f = (ignore (f ()); "made") handle e => exnName e
      val r1 = attempt (fn () => Array.array (Int.min (Array.maxLen, 16777216), 0))
      val r2 = attempt (fn () => Word8Array.array (Int.min (Word8Array.maxLen, 100000000), 0w0))
      val a = Array.array (1000000, 1)
      val sum = Array.foldl op+ 0 a
    in
      expect ("array: " ^ r1, r1 = want);
      expect ("bytes: " ^ r2, r2 = want);
      expect ("after", sum = 1000000);
      expect ("live", List.all (fn (i, r) => !r = i * 3) live);
      ok ("Size twice, carried on")
    end

  (* ---- B04: Size from a mapping the system refuses (run under ulimit -v) ---- *)
  fun refused (want, request) =
    let
      val live = List.tabulate (1000, fn i => (i, ref i))
      val q = Int.min (Word8Array.maxLen, request)
      val () = note ("asking for " ^ i2s q ^ " bytes, vm " ^ i2s (vmSize ()) ^ " kB")
      val r = (ignore (Word8Array.array (q, 0w0)); "made") handle e => exnName e
      val small = Word8Array.array (1048576, 0w5)
    in
      expect ("refused: " ^ r ^ " " ^ i2s q, r = want);
      expect ("after", Word8Array.sub (small, 1048575) = 0w5);
      expect ("live", List.all (fn (i, r) => !r = i) live);
      ok ("Size, carried on")
    end

  (* the indices past 2^32 where an index taken modulo 2^32 would land on a small one *)
  val two32 = 4294967296
  fun boundary n = List.filter (fn i => i >= 0 andalso i < n) [0, 1, two32 - 1, two32, two32 + 1, n - 2, n - 1]

  (* ---- B05: a string past 4 GiB, = with a copy and with one that differs in the last byte ---- *)
  fun str (n, target) =
    let
      val () = needCap ("String.maxSize", String.maxSize, target)
      val s1 = bigString (n, #"!")
      val () = note "s1"
      val s3 = bigString (n, #"!")
      val s2 = bigString (n, #"~")
      val () = note "s2 s3"
    in
      expect ("size", String.size s1 = n);
      expect ("last", String.sub (s1, n - 1) = #"!" andalso String.sub (s2, n - 1) = #"~");
      List.app (fn i => if i < n - 1 then expect ("sub " ^ i2s i, String.sub (s1, i) = charAt i) else ()) (boundary n);
      expect ("Subscript", (ignore (String.sub (s1, n)); false) handle Subscript => true);
      expect ("tail", String.substring (s1, n - 2, 2) = String.str (charAt (n - 2)) ^ "!");
      expect ("= copy", s1 = s3);
      expect ("<> last byte", not (s1 = s2));
      expect ("poly = copy", polyEq (s1, s3));
      expect ("poly <> last byte", not (polyEq (s1, s2)));
      expect ("compare", String.compare (s1, s2) = LESS andalso String.compare (s2, s1) = GREATER);
      ok (i2s n ^ " bytes")
    end

  (* ---- B06, B09: a Word8Array ---- *)
  fun w8a (n, target) =
    let
      val () = needCap ("Word8Array.maxLen", Word8Array.maxLen, target)
      val a = Word8Array.array (n, 0w7)
      val () = note "made"
      val marks = boundary n
      val () = List.app (fn i => Word8Array.update (a, i, Word8.fromInt (i mod 251))) marks
    in
      expect ("length", Word8Array.length a = n);
      List.app (fn i => expect ("sub " ^ i2s i, Word8Array.sub (a, i) = Word8.fromInt (i mod 251))) marks;
      if List.exists (fn i => i = n div 2 + 1) marks then () else expect ("untouched", Word8Array.sub (a, n div 2 + 1) = 0w7);
      expect ("Subscript", (ignore (Word8Array.sub (a, n)); false) handle Subscript => true);
      expect ("slice", let val v = Word8ArraySlice.vector (Word8ArraySlice.slice (a, n - 2, NONE))
                       in Word8Vector.length v = 2 andalso Word8Vector.sub (v, 1) = Word8.fromInt ((n - 1) mod 251) end);
      ok (i2s n ^ " bytes")
    end

  (* ---- B07: a pointer array of 2^32 + 10, young pointers at high indices across minor and major collections ---- *)
  fun arr (n, target) =
    let
      val () = needCap ("Array.maxLen", Array.maxLen, target)
      val a = Array.array (n, NONE : (int * int) option)
      val () = note "made"
      val (mi0, ma0) = stats ()
      val marks = boundary n @ List.tabulate (Int.min (n, 64), fn j => n - 1 - 37 * j) @ [n div 2]
      val marks = List.filter (fn i => i >= 0 andalso i < n) marks
      fun churn () = ignore (List.foldl (fn (x, acc) => x + acc) 0 (List.tabulate (300000, fn i => i)))
      fun round r =
        (List.app (fn i => Array.update (a, i, SOME (r, i))) marks;   (* young pairs into an old array *)
         churn (); churn ();                                            (* minor collections *)
         if r mod 2 = 0 then Runtime.collect () else ();                (* a major one *)
         churn ();
         List.app (fn i => expect ("round " ^ i2s r ^ " at " ^ i2s i, Array.sub (a, i) = SOME (r, i))) marks)
      val () = List.app round [1, 2, 3, 4, 5, 6]
      val (mi, ma) = stats ()
    in
      expect ("untouched", n < 8 orelse List.exists (fn i => i = 2) marks orelse Array.sub (a, 2) = NONE);
      expect ("length", Array.length a = n);
      expect ("Subscript", (ignore (Array.sub (a, n)); false) handle Subscript => true);
      expect ("minor collections", mi > mi0);
      expect ("major collections", ma > ma0);
      ok (i2s n ^ " fields, " ^ i2s (mi - mi0) ^ " minor " ^ i2s (ma - ma0) ^ " major")
    end

  (* ---- B08: reals ---- *)
  fun reals (n, target) =
    let
      val () = needCap ("RealArray.maxLen", RealArray.maxLen, target)
      val a = RealArray.array (n, 0.5)
      val () = note "made"
      val marks = boundary n
      val () = List.app (fn i => RealArray.update (a, i, real (i mod 1000) + 0.25)) marks
    in
      expect ("length", RealArray.length a = n);
      List.app (fn i => expect ("sub " ^ i2s i, Real.== (RealArray.sub (a, i), real (i mod 1000) + 0.25))) marks;
      expect ("untouched", n < 8 orelse Real.== (RealArray.sub (a, 2), 0.5) orelse List.exists (fn i => i = 2) marks);
      expect ("Subscript", (ignore (RealArray.sub (a, n)); false) handle Subscript => true);
      ok (i2s n ^ " reals")
    end

  (* ---- B10: an image with a string past 4 GiB, saved and restored, or refused cleanly ---- *)
  fun image (n, target, file) =
    let
      val () = needCap ("String.maxSize", String.maxSize, target)
      val s = bigString (n, #"!")
      val w = Runtime.save file handle e => (ok ("refused " ^ exnName e); Runtime.Saved)
    in
      case w of
        Runtime.Saved => ok ("saved " ^ i2s n)
      | Runtime.Restored =>
          (expect ("restored size", String.size s = n);
           expect ("restored last", String.sub (s, n - 1) = #"!");
           List.app (fn i => if i < n - 1 then expect ("restored sub " ^ i2s i, String.sub (s, i) = charAt i) else ())
                    (boundary n);
           expect ("restored =", s = bigString (n, #"!"));
           ok ("restored " ^ i2s n))
    end

  (* ---- B11: a vector past 2^32 elements, = with a copy and one that differs at the end ---- *)
  fun vec (n, target) =
    let
      val () = needCap ("Vector.maxLen", Vector.maxLen, target)
      val chunk = Vector.tabulate (blockLen, fn i => i)
      fun make last =
        let val k = (n - 1) div blockLen val t = n - k * blockLen
        in Vector.concat (List.tabulate (k, fn _ => chunk) @ [Vector.tabulate (t, fn i => if i = t - 1 then last else i)]) end
      val v1 = make (n - 1)
      val v3 = make (n - 1)
      val v2 = make ~1
      val () = note "made"
    in
      expect ("length", Vector.length v1 = n);
      expect ("last", Vector.sub (v1, n - 1) = n - 1 andalso Vector.sub (v2, n - 1) = ~1);
      List.app (fn i => if i < n - 1 then expect ("sub " ^ i2s i, Vector.sub (v1, i) = i mod blockLen) else ()) (boundary n);
      expect ("= copy", v1 = v3);
      expect ("<> last", not (v1 = v2));
      ok (i2s n ^ " elements")
    end

  (* ---- B12: TextIO.inputAll of a file past 4 GiB (run.sh makes it sparse) ---- *)
  fun inputAll (file, n, target) =
    let
      val () = needCap ("String.maxSize", String.maxSize, target)
      val f = TextIO.openIn file
      val s = TextIO.inputAll f
      val () = TextIO.closeIn f
    in
      expect ("size " ^ i2s (String.size s), String.size s = n);
      expect ("last", String.size s = 0 orelse String.sub (s, String.size s - 1) = #"\000");
      ok (i2s n ^ " bytes")
    end

  fun main () =
    case CommandLine.arguments () of
      ["probe"] => probe ()
    | ["size"] => sizes ()
    | ["atmax", b] => atMax (int b)
    | ["heaplimit", want] => heapLimit want
    | ["refused", want, q] => refused (want, int q)
    | ["str", n, t] => str (int n, int t)
    | ["w8a", n, t] => w8a (int n, int t)
    | ["arr", n, t] => arr (int n, int t)
    | ["reals", n, t] => reals (int n, int t)
    | ["image", n, t, file] => image (int n, int t, file)
    | ["vec", n, t] => vec (int n, int t)
    | ["inall", file, n, t] => inputAll (file, int n, int t)
    | ["hello"] => ok "hello"
    | args => no ("usage: " ^ String.concatWith " " args)
end

val () = Big.main () handle e => (Big.line ("EXN " ^ exnName e); OS.Process.exit OS.Process.failure)
