(* Real.fmt StringCvt.EXACT followed by Real.fromString on 32-bit SML/NJ 110.99.9.
   Run: sml bug.sml *)
fun check (name, r) =
  let
    val s = Real.fmt StringCvt.EXACT r
  in
    case Real.fromString s of
      NONE => print (concat [name, ": ", s, " -> NONE: WRONG\n"])
    | SOME r2 =>
        print (concat [name, ": ", s, " -> ", Real.fmt StringCvt.EXACT r2,
                       if Real.== (r, r2) then ": ok\n" else ": WRONG\n"])
  end

val () = check ("~1e~12", ~1e~12)
val () = check ("~1e~8", ~1e~8)
val () = OS.Process.exit OS.Process.success
