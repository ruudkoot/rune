(* rtt from its arguments to its exit code. *)
structure RttMain =
struct
  fun printVersion () =
    print (String.concatWith "\n"
             ("rtt " ^ Config.version ^ " (identity " ^ Config.identity ^ ")" :: Pins.lines) ^ "\n")

  fun run args =
    case Options.parse args of
      Options.Help => (print Options.usage; 0)
    | Options.Version => (printVersion (); 0)
    | Options.Check c => Check.run c
    | Options.Read c => ReadOnly.run c
    | Options.Compile c => Compile.run c

  (* What the system says of a file it did not give. *)
  fun why e =
    case e of
      OS.SysErr (s, _) => s
    | IO.Io {cause, ...} => why cause
    | _ => exnMessage e

  fun complain why =
    (TextIO.output (TextIO.stdErr, "rtt: " ^ why ^ "\n"); Verdict.noAnswer)

  (* An exception that got here is no verdict on the file. Left alone it would
     end the program with code 1, which says that the proofs are wrong. *)
  fun main args =
    run args
    handle Options.Usage why => complain (why ^ "\nrtt: try rtt --help")
         | Check.Unknown why => complain why
         | IO.Io {name, cause, ...} => complain (name ^ ": " ^ why cause)
         | e =>
             (case CheckLimits.reason e of
                SOME (v, why) =>
                  (* what is outside of a check ended, and so without a report *)
                  (print (Verdict.toString v ^ "\n  " ^ why ^ "\n"); Verdict.exitCode v)
              | NONE => complain ("a fault in rtt: " ^ exnMessage e))
end
