(* sld: lib/link as a command (docs/plans/performance/ir-and-optimization.md, M12).
     sld [-L DIR]... [-e SYM] [-I INTERP] -o OUT INPUT...
   links the inputs (objects, archives, shared objects, -lNAME) into the
   executable OUT and prints what it did on stderr *)
structure Sld =
struct
  fun say s = TextIO.output (TextIO.stdErr, s)
  fun fail s = (say ("sld: " ^ s ^ "\n"); OS.Process.exit OS.Process.failure)

  fun readFile p = let val i = BinIO.openIn p in BinIO.inputAll i before BinIO.closeIn i end
  fun exists p = OS.FileSys.access (p, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun sortByName xs =
    let fun ins (x, []) = [x]
          | ins (x as (a, _), (y as (b, _)) :: r) = if String.<= (a, b) then x :: y :: r else y :: ins (x, r)
    in List.foldl ins [] xs end

  fun main () =
    let
      fun parse (args, dirs, entry, interp, out, ins) =
        case args of
          [] => (List.rev dirs, entry, interp, out, List.rev ins)
        | "-L" :: d :: r => parse (r, d :: dirs, entry, interp, out, ins)
        | "-e" :: e :: r => parse (r, dirs, e, interp, out, ins)
        | "-I" :: i :: r => parse (r, dirs, entry, i, out, ins)
        | "-o" :: f :: r => parse (r, dirs, entry, interp, SOME f, ins)
        | f :: r => parse (r, dirs, entry, interp, out, f :: ins)
      val (dirs, entry, interp, out, ins) =
        parse (CommandLine.arguments (), [], "_start", "/lib64/ld-linux-x86-64.so.2", NONE, [])
    in
      case out of
        NONE => fail "usage: sld [-L DIR]... [-e SYM] [-I INTERP] -o OUT INPUT..."
      | SOME o' =>
          let
            val (exe, {objects, members, sharedObjects, relocations, pltEntries, gotSlots, copies, dynamicRelocations,
                       outputBytes, textBytes, relocationTypes, ...}) =
              ElfLink.link {inputs = ins, libDirs = dirs, interp = interp, entry = entry, debug = true, read = readFile,
                            exists = exists}
              handle ElfLink.Error msg => fail msg
            val f = BinIO.openOut o'
          in
            BinIO.output (f, exe); BinIO.closeOut f;
            Posix.FileSys.chmod (o', Posix.FileSys.S.fromWord 0w493);
            say ("sld: " ^ Int.toString objects ^ " objects (" ^ Int.toString members ^ " from archives), "
                 ^ Int.toString sharedObjects ^ " shared objects, " ^ Int.toString relocations ^ " relocations, "
                 ^ Int.toString pltEntries ^ " stubs, " ^ Int.toString gotSlots ^ " GOT slots, "
                 ^ Int.toString copies ^ " copies, " ^ Int.toString dynamicRelocations ^ " dynamic relocations, .text "
                 ^ Int.toString textBytes ^ " bytes, file " ^ Int.toString outputBytes ^ " bytes\n");
            say ("sld: " ^ String.concatWith ", " (List.map (fn (n, c) => n ^ " " ^ Int.toString c)
                                                            (sortByName relocationTypes)) ^ "\n")
          end
    end
end
val () = Sld.main ()
