(* The program of the tests vm-files/... (tests/runner/vmfiles.sml): a world
   saved and carried on, and small programs that want an option of the VM. *)
fun say s = print (s ^ "\n")
fun spin 0 = () | spin n = spin (n - 1)
fun grown (0, acc) = length acc | grown (n, acc) = grown (n - 1, n :: acc)
fun tried f = f () handle OS.SysErr (m, _) => say ("refused: " ^ m)
fun save (img, first, carried) = case Runtime.save img of Runtime.Saved => first () | Runtime.Restored => carried ()
val () =
  case CommandLine.arguments () of
    (* a world that allocates once it is carried on *)
    ["world", img] => save (img, fn () => say "saved", fn () => say ("restored " ^ Int.toString (grown (100000, []))))
    (* one that is carried on in the process that saved it, after work that is no part of it *)
  | ["count", img] => save (img, fn () => (spin 100000; ignore (Runtime.restore img)), fn () => say "restored")
    (* one that is saved again where it is carried on *)
  | ["again", img] =>
      save (img, fn () => say "saved",
            fn () => tried (fn () => save (img ^ ".2", fn () => say "saved again", fn () => say "restored again")))
  | ["restore", img] => tried (fn () => ignore (Runtime.restore img))
    (* more memory than the system gives: the exception, where the heap's own limit raises it *)
  | ["arrays"] => (let fun loop (0, acc) = length acc | loop (n, acc) = loop (n - 1, Array.array (1024, n) :: acc)
                   in say (Int.toString (loop (100000, []))) end handle Size => say "Size")
    (* the time zone's name, once and forty times *)
  | ["zone"] =>
      let val d = Date.fromTimeLocal Time.zeroTime
          val one = Date.fmt "%Z" d
      in say (Int.toString (size one) ^ " " ^ Bool.toString (Date.fmt (String.concat (List.tabulate (40, fn _ => "%Z"))) d
                                                             = String.concat (List.tabulate (40, fn _ => one)))) end
    (* a collection of what is reached from the stack *)
  | ["live"] =>
      let val l = List.tabulate (10000, fn i => (i, i + 1)) in Runtime.collect (); say (Int.toString (length l)) end
    (* calls by name that are given a word of 64 bits, and return one *)
  | ["wide"] =>
      let fun deep (w, 0) = w | deep (w, n) = Word64.+ (deep (Word64.xorb (w, 0wx123456789ABCDEF0), n - 1), 0w1)
      in say (Word64.toString (deep (0wxCAFEBABE00000001, 100))) end
    (* a child of its own, which compiles a function that its parent never runs *)
  | ["fork"] =>
      let
        fun both n = if n = 0 then 1 else (both (n - 1) * 3) mod 1009
        fun childOnly n = if n = 0 then 0 else (childOnly (n - 1) + n) mod 1000
        fun number p = SysWord.fmt StringCvt.DEC (Posix.Process.pidToWord p)
        fun hot (f, n) = if n = 0 then 0 else (f 50 + hot (f, n - 1)) mod 1000
        val () = ignore (hot (both, 2000))
      in
        case Posix.Process.fork () of
          NONE => (ignore (hot (childOnly, 2000)); Posix.Process.exit 0w0)
        | SOME c => (ignore (Posix.Process.waitpid (Posix.Process.W_CHILD c, []));
                     say (number (Posix.ProcEnv.getpid ()) ^ " " ^ number c))
      end
    (* a world with an array of strings, a ref, a closure and an exception that it goes on with *)
  | ["kept", img] =>
      let
        exception Kept of string
        val strings = Array.tabulate (5, fn i => Int.toString (i * 1000))
        val one = ref (Array.sub (strings, 2))
        val f = ref (fn s => s ^ !one)
        val () = f := (if Array.length strings = 5 then fn s => s ^ Array.sub (strings, 1) ^ !one else !f)
        val e = ref (Kept (Array.sub (strings, 3)))
      in
        save (img, fn () => say "saved",
              fn () => (one := !one ^ "."; say (Array.foldr (op ^) "" strings ^ (!f) "f" ^ ((raise !e) handle Kept s => s | _ => "another"))))
        handle Size => say "?"
      end
    (* units, each run as it is loaded *)
  | "units" :: files => List.app (fn file => Runtime.load file () handle Fail why => say why) files
  | _ => say "usage: vmfiles CASE [IMAGE]"
