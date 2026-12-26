(* The command line of rtt. *)
structure Options =
struct
  exception Usage of string

  datatype command =
      Help
    | Version
    | Check of {file : string}
    | Read of {file : string}
    | Compile of {file : string, output : string option}

  val usage = String.concatWith "\n"
    ["usage: rtt check [--read-only] FILE",
     "       rtt compile [-o OUTPUT] FILE",
     "",
     "check     checks the proofs in FILE, an export of Lean or a .vo of Rocq, with a kernel",
     "          of rtt's own, and prints a report whose first line is the verdict",
     "compile   compiles the program in FILE to Rune's bytecode",
     "",
     "  --read-only  read FILE and check nothing: say what it holds, or why it cannot be read",
     "  -o OUTPUT    where compile writes the program",
     "  --help       print this",
     "  --version    print rtt's version, and the versions of Lean and Rocq that it reads",
     "",
     "The exit code is that of the verdict: 0 accepted, 1 rejected, 2 declined, 3 out of",
     "resources. It is 4 when there is none: a wrong command line, a file that cannot be read,",
     "or a fault in rtt.",
     ""]

  (* The one file among the arguments, after the options have been taken out. *)
  fun one (command, files) =
    case files of
      [file] => file
    | [] => raise Usage (command ^ ": no file is given")
    | _ => raise Usage (command ^ ": one file at a time")

  fun isOption a = String.isPrefix "-" a andalso a <> "-"

  fun unknown (command, a) = Usage (command ^ ": there is no option " ^ a)

  fun check args =
    let
      val (readOnly, args) = List.partition (fn a => a = "--read-only") args
    in
      case List.find isOption args of
        SOME a => raise unknown ("check", a)
      | NONE =>
          let val c = {file = one ("check", args)}
          in if null readOnly then Check c else Read c
          end
    end

  fun compile args =
    let
      fun go (output, files, args) =
        case args of
          [] => Compile {file = one ("compile", rev files), output = output}
        | ["-o"] => raise Usage "compile: -o needs a file"
        | "-o" :: f :: rest => go (SOME f, files, rest)
        | a :: rest => if isOption a then raise unknown ("compile", a) else go (output, a :: files, rest)
    in
      go (NONE, [], args)
    end

  fun parse args =
    case args of
      "check" :: rest => if List.exists (fn a => a = "--help") rest then Help else check rest
    | "compile" :: rest => if List.exists (fn a => a = "--help") rest then Help else compile rest
    | ["--help"] => Help
    | ["--version"] => Version
    | [] => raise Usage "no command is given"
    | a :: _ => raise Usage ("there is no command " ^ a)
end
