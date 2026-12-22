(* rt.restore: Runtime.restore called where compiled code keeps reals in
   machine registers that its handler wants. The image's world has a stack
   of its own, saved from a function of few registers: none of this one's
   registers is in it, so compiled code must load none of them again before
   it leaves for that world -- a slot past the image's stack holds whatever
   was in memory, which read as a real's box ended the program. -O2, where
   restore is made part of the function that calls it. *)
val img = "tests/out/rt.restore_real-homes.img"
val counter = "tests/out/rt.restore_real-homes.count"

fun writeCount n =
  let val f = TextIO.openOut counter
  in TextIO.output (f, Int.toString n); TextIO.closeOut f end

fun readCount () =
  let val f = TextIO.openIn counter
      val s = TextIO.inputAll f
      val () = TextIO.closeIn f
  in valOf (Int.fromString s) end

(* a call of an unknown function, so that save's frame is its own *)
val save = ref Runtime.save

fun compute (file, i1, i2, i3, i4, i5, i6, i7, i8, i9, i10, a : real, b : real) : real =
  let
    val j1 = i1 + i10
    val j2 = i2 * 3 + j1
    val j3 = i3 - j2
    val j4 = i4 + j3
    val j5 = i5 * j4
    val c = a * b + a
    val d = c * b - a
    val e = c * d + b
    val f = e * c - d
    val h = f * e + c
    val i = h * f - e
    val k = i * f - c
    val l = k * f - d
    val s = c * d - e * f + h * i - c * e + d * f - h * c + i * d - e * h + f * i - c * f + d * h - e * i + k * l
    val t = c * h - d * i + e * c - f * d + h * e - i * f + c * i - d * e + f * h - k * c + l * d
  in
    (if file = "" then s else (Runtime.restore file; 1.0))
    handle OS.SysErr _ =>
      s * t + c * d - e * f + h * i + t * s - i * c + d * a + e * b + k * l
      + real (i1 + i2 * i3 + i4 * i5 + i6 * i7 + i8 * i9 + i10 + j1 * j2 + j3 * j4 + j5)
  end

(* often enough that it is compiled *)
fun many (0, file, r) = r
  | many (n, file, r) = many (n - 1, file, r + compute (file, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 0.5, 0.25))

(* an image it cannot read leaves this world running: the handler's reals *)
val () = print (Real.toString (many (3000, "", 0.0)) ^ "\n")
val () = print (Real.toString (many (1, "tests/lang/rt.restore_real-homes.sml", 0.0)) ^ "\n")

(* the image is run by the suite, with --restore: each of its worlds becomes
   the next from inside compute, compiled *)
val () =
  case !save img of
    Runtime.Saved => (writeCount 3; print "saved\n")
  | Runtime.Restored =>
      let val n = readCount ()
      in
        print ("world " ^ Int.toString n ^ "\n");
        if n = 0 then print "done\n"
        else (writeCount (n - 1); ignore (many (3000, "", 0.0)); ignore (many (1, img, 0.0)); print "NEVER REACHED\n")
      end

val () = save := (fn _ => Runtime.Saved)
