(* The command line of rtt. *)
structure Options =
struct
  exception Usage of string

  datatype command =
      Help
    | Version
    | Check of Check.options
    | Compile of {file : string, output : string option}

  (* The memory of a check that is given none, in MiB. *)
  val memory = 4096

  val usage = String.concatWith "\n"
    ["usage: rtt check [OPTION...] FILE",
     "       rtt compile [-o OUTPUT] FILE",
     "",
     "check     checks the proofs in FILE, an export of Lean or a .vo of Rocq, with a kernel",
     "          of rtt's own, and prints a report whose first line is the verdict",
     "compile   compiles the program in FILE to Rune's bytecode",
     "",
     "  --json          print the report as one object of JSON",
     "  --memory MIB    how much of memory a check may hold, " ^ Int.toString memory ^ " MiB unless it is given",
     "  --time SECONDS  how long a check may take, without end unless it is given",
     "  -o OUTPUT       where compile writes the program",
     "  --help          print this",
     "  --version       print rtt's version, and the versions of Lean and Rocq that it reads",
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

  (* The most that the options below take: a PiB of memory and 34 years. *)
  val largest = 1073741824

  (* The number that an option is given, and the arguments after it. *)
  fun number (option, unit, args) =
    let
      fun wrong () =
        raise Usage ("check: " ^ option ^ " needs a number of " ^ unit ^ ", 1 to " ^ Int.toString largest)
    in
      case args of
        [] => wrong ()
      | s :: rest =>
          if size s > 10 orelse not (CharVector.all Char.isDigit s) then wrong ()
          else case Int.fromString s of
                 SOME n => if 1 <= n andalso n <= largest then (n, rest) else wrong ()
               | NONE => wrong ()
    end

  fun check args =
    let
      fun go (json, heap, time, files, args) =
        case args of
          [] =>
            Check {file = one ("check", rev files), json = json,
                   limits = {heap = SOME (heap * 1048576), time = Option.map (Time.fromSeconds o Int.toLarge) time}}
        | "--json" :: rest => go (true, heap, time, files, rest)
        | "--memory" :: rest =>
            let val (n, rest) = number ("--memory", "MiB", rest) in go (json, n, time, files, rest) end
        | "--time" :: rest =>
            let val (n, rest) = number ("--time", "seconds", rest) in go (json, heap, SOME n, files, rest) end
        | a :: rest => if isOption a then raise unknown ("check", a) else go (json, heap, time, a :: files, rest)
    in
      go (false, memory, NONE, [], args)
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
