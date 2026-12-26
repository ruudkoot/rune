(* The memory of the JIT's code over a fork (runtime/register/README.md, The
   code's region): the parent and the child each go on compiling, one after
   the other, and each runs what it compiled once more after the other has
   compiled as much. Were the memory still the two's, as a fork leaves it,
   the code of the one would be the other's by then. The four loops are of
   one shape and of other constants, so that code of the wrong one runs, and
   gives another number. *)
structure P = Posix.Process
structure IO = Posix.IO

val modulus = 1000003
fun a (0, x) = x | a (n, x) = a (n - 1, (x * 3 + 1) mod modulus)
fun b (0, x) = x | b (n, x) = b (n - 1, (x * 5 + 2) mod modulus)
fun c (0, x) = x | c (n, x) = c (n - 1, (x * 7 + 3) mod modulus)
fun d (0, x) = x | d (n, x) = d (n - 1, (x * 9 + 4) mod modulus)
(* a loop called often and going round often, which every tier's counters see *)
fun run f = List.foldl (fn (n, x) => f (n, x)) 7 (List.tabulate (300, fn i => i))
fun say (who, name, x) = (print (who ^ " " ^ name ^ " " ^ Int.toString x ^ "\n"); TextIO.flushOut TextIO.stdOut)

val here = IO.pipe () and there = IO.pipe ()
val byte = Word8VectorSlice.full (Word8Vector.fromList [0w1])
fun tell ({outfd, ...} : {infd : Posix.FileSys.file_desc, outfd : Posix.FileSys.file_desc}) = ignore (IO.writeVec (outfd, byte))
fun wait ({infd, ...} : {infd : Posix.FileSys.file_desc, outfd : Posix.FileSys.file_desc}) = ignore (IO.readVec (infd, 1))
(* each keeps one end of each pipe, so that a wait for one that died ends *)
fun keep (told : {infd : Posix.FileSys.file_desc, outfd : Posix.FileSys.file_desc},
          waited : {infd : Posix.FileSys.file_desc, outfd : Posix.FileSys.file_desc}) =
  (IO.close (#infd told); IO.close (#outfd waited))

val () = say ("both", "a", run a)
val () =
  case P.fork () of
    NONE =>
      let
        val () = keep (there, here)
        val first = run b
        val () = tell there
        val () = wait here
        val second = run b
        val () = say ("child", "b", first)
        val () = say ("child", "b", second)
        val () = say ("child", "a", run a)
        val () = tell there
        val () = wait here
        val () = say ("child", "d", run d)
      in P.exit 0w0 end
  | SOME pid =>
      let
        val () = keep (here, there)
        val () = wait there
        val first = run c
        val () = tell here
        val () = wait there
        val second = run c
        val () = tell here
        val status = P.waitpid (P.W_CHILD pid, [])
        val () = say ("parent", "c", first)
        val () = say ("parent", "c", second)
        val () = say ("parent", "a", run a)
      in
        print (case status of (_, P.W_EXITED) => "the child exited with 0\n" | _ => "the child failed\n")
      end
