(* Stands in the place of src/rtt/check_lean.sml in the test rtt/limits
   (tests/runner/rttchecks.sml): a check that goes on without end, so that a
   limit has to end it. The file's second line says what it takes. *)
structure CheckLean =
struct
  val rules = "Lean " ^ Pins.lean

  fun report (verdict, declaration, why) : CheckReport.report =
    {verdict = verdict, files = [], rules = rules, reasons = [{declaration = declaration, why = why}],
     counts = [("declarations", 3)], axioms = [], native = [], unchecked = ["the rest"]}

  exception Ended of CheckReport.report

  (* n identities, and `each` at each. *)
  fun work (m, n, each) =
    if n = 0 then () else (ignore (KernelMemory.fresh m); each n; work (m, n - 1, each))

  fun forever (m, each) = (work (m, 1000000, each); forever (m, each))

  (* What gives no identities polls the limits itself. *)
  fun sleep () = (OS.Process.sleep (Time.fromMilliseconds 20); CheckLimits.poll (); sleep ())

  fun deep n = if n < 0 then 0 else 1 + deep (n + 1)

  fun take what =
    let
      val m = KernelMemory.new KernelMemory.standard
      val s = TermStore.new {shared = true}
    in
      case what of
        "a little" => work (m, 100000, ignore)
      | "memory" => forever (m, fn _ => ignore (TermStore.named (s, TermStore.size s)))
      | "stack" => ignore (deep 0)
      | "time" => sleep ()
      | "identities" => forever (KernelMemory.new {most = 10, kept = 0, identities = 50000}, ignore)
      | "terms" =>
          let val s = PackedStore.bounded {shared = true, most = 1000}
          in forever (m, fn _ => ignore (PackedStore.named (s, PackedStore.size s)))
          end
      | "size" => ignore (Array.array (Array.maxLen, 0))
      | "accept" => raise Verdict.Stop (Verdict.Accepted, "no kernel may")
      | "fault" => ignore (1 div (size what - 5))
      | _ => raise Fail "CheckLean"
    end

  (* The declaration is known within one, and not to what is outside. *)
  fun check file =
    let
      val f = TextIO.openIn file
      val _ = TextIO.inputLine f
      val line = Option.getOpt (TextIO.inputLine f, "")
      val () = TextIO.closeIn f
      val what = String.substring (line, 0, Int.max (0, size line - 1))
    in
      if String.isPrefix "outside: " what then take (String.extract (what, 9, NONE))
      else take what
           handle e =>
             (case CheckLimits.reason e of
                SOME (verdict, why) => raise Ended (report (verdict, SOME "Nat.add", why))
              | NONE => raise e);
      report (Verdict.Declined, NONE, "this is no kernel")
    end
    handle Ended r => r
end
