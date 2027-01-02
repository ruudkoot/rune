(* Two programs' native code made in one process (NativeBackend.make), as a
   session makes it: what a compile keeps of a function or of a program is
   the next one's too if it is not let go. The images of a small program and
   of one with a large function, each made after the other, after a compile
   that an error ended halfway and for either machine, hold the bytes that
   they have where they are the first. *)
structure NativeTwiceTests =
struct
  (* Mid's text of a program whose function f has k ints alive at once, which prints a string and, where real is not "", a sum with it *)
  fun program (k, real, string) =
    let
      val n = Int.toString
      fun def (v, ty, rhs) = "(let (" ^ v ^ " : " ^ ty ^ ") " ^ rhs ^ "\n"
      fun add (a, b) = "(prim int_add " ^ a ^ " " ^ b ^ " : (int * int) -> int)"
      val lets = List.tabulate (k, fn i => def ("vp" ^ n i, "int", add ("vx", n (i + 1))))
                 @ List.tabulate (k, fn i => def ("vs" ^ n (i + 1), "int", add (if i = 0 then "vx" else "vs" ^ n i, "vp" ^ n i)))
      fun chain (ds, last) = String.concat ds ^ last ^ CharVector.tabulate (List.length ds, fn _ => #")")
      fun call (i, x) =
        [def ("vr" ^ i, "int", "(app gf " ^ n x ^ ")"), def ("vt" ^ i, "string", "(prim int_to_string vr" ^ i ^ " : int -> string)"),
         def ("vu" ^ i, "unit", "(prim print vt" ^ i ^ " : string -> unit)")]
    in
      "(val gf : int -> int (fun (fn vf ((vx : int)) : int\n" ^ chain (lets, "(return vs" ^ n k ^ ")") ^ ")\n(return vf)))\n"
      ^ "(val gr : unit\n"
      ^ chain (call ("1", 3) @ call ("2", 4)
               @ (if real = "" then []
                  else [def ("vq", "real", "(prim int_to_real vr1 : int -> real)"), def ("vw", "real", "(prim real_add vq " ^ real ^ " : (real * real) -> real)"),
                        def ("vz", "string", "(prim real_to_string vw : real -> string)"), def ("vy", "unit", "(prim print vz : string -> unit)")]),
               "(return (prim print \"" ^ string ^ "\" : string -> unit))") ^ ")\n"
    end

  fun made text =
    let val low = MidPipeline.lowOfMid MidPipeline.standardPasses (MidText.parse text)
    in (low, MidPipeline.targetStage low) end
  fun image text =
    (NativeBackend.make (made text);
     case !NativeBackend.pending of SOME {image, ...} => NativeImage.encode image | NONE => raise Fail "no image")

  (* whether what the back end keeps of a function and of a program is gone *)
  fun nothingKept () =
    Array.length (!NativeItems.clsA) <= 256 andalso Array.length (!NativeBackend.resultRegsA) = 0
    andalso null (!NativeBackend.SelectX64.items) andalso null (!NativeBackend.SelectX64.places) andalso null (!NativeBackend.EmitX64.helpers)
    andalso null (!NativeBackend.SelectA64.items) andalso null (!NativeBackend.SelectA64.places) andalso null (!NativeBackend.EmitA64.helpers)

  fun all say =
    let
      (* a compile that the n-th question of what its phases cost ends: in a selection, in an emission or between two *)
      fun ended (text, n) =
        let
          val (low, code) = made text
          val left = ref n
          val was = !Pass.instructions
        in
          Pass.instructions := (fn () => (left := !left - 1; if !left = 0 then raise Fail "halfway" else 0));
          ((NativeBackend.make (low, code); false) handle Fail _ => true) before Pass.instructions := was
        end
      val small = program (3, "", "small") and large = program (700, "0.125", "large")
      fun on target =
        let
          fun says (ok, what) = say (ok, what ^ ", " ^ target)
          val () = CompilerSettings.nativeTarget := SOME target
          val first = image small
          val second = image large
          fun same () = image small = first andalso image large = second
        in
          says (Word8Vector.length second > 20 * Word8Vector.length first, "one program's code is much larger");
          says (nothingKept (), "nothing is kept of a large function");
          says (same (), "two programs' code, each after the other");
          List.app (fn n => (says (ended (large, n) andalso nothingKept (), "nothing is kept of a compile ended at " ^ Int.toString n);
                             says (same (), "two programs' code after it")))
                   (List.tabulate (12, fn i => i + 1))
        end
    in
      List.app on ["x86_64-linux", "aarch64-linux", "x86_64-windows"]; CompilerSettings.nativeTarget := NONE
    end
end
