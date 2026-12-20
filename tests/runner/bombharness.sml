(* Implements: BOMB_HARNESS *)
structure BombHarness :> BOMB_HARNESS =
struct
  fun repeatStr (s : string, n : int) : string =
    if n <= 0 orelse s = "" then ""
    else
      let
        val buf = CharBuf.new (n * String.size s)
        fun loop 0 = CharBuf.toString buf
          | loop k = (CharBuf.pushString (buf, s); loop (k - 1))
      in
        loop n
      end

  fun expectReject {name : string, run : unit -> 'a, isExpected : exn -> bool} : bool =
    (ignore (run ());
     print ("FAIL " ^ name ^ ": expected rejection\n");
     false)
    handle ex =>
      if isExpected ex then true
      else (print ("FAIL " ^ name ^ ": unexpected exception: " ^ General.exnMessage ex ^ "\n"); false)

  fun runSuite {suite : string, checks : (string * (unit -> bool)) list} : unit =
    let
      fun runOne (name, f) =
        let
          val ok =
            (f ())
            handle ex =>
              (print ("FAIL " ^ suite ^ ": " ^ name ^ " (uncaught " ^ General.exnMessage ex ^ ")\n");
               false)
        in
          if ok then NONE
          else SOME name
        end
      val failed = List.mapPartial runOne checks
      val total = List.length checks
    in
      if List.null failed then
        print ("PASS " ^ suite ^ ": " ^ Int.toString total ^ "/" ^ Int.toString total ^ " checks passed\n")
      else
        (List.app (fn nm => print ("FAIL " ^ suite ^ ": " ^ nm ^ "\n")) failed;
         OS.Process.exit OS.Process.failure)
    end

  fun parseTargetBytes {defaultBytes : IntInf.int, args : string list} : IntInf.int =
    case args of
      [s] =>
        (case IntInf.fromString s of
           SOME mb =>
             if IntInf.> (mb, IntInf.fromInt 0) then
               IntInf.* (mb, IntInf.fromInt (1024 * 1024))
             else defaultBytes
         | NONE => defaultBytes)
    | _ => defaultBytes
end
