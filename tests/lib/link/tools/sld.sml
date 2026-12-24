(* sld: lib/link as a command (docs/plans/performance/ir-and-optimization.md, M12, M16).
     sld -T TABLE [-e SYM] -o OUT INPUT...
   links the inputs (objects and archives) with what TABLE says they import
   (build/native-link.txt) into the executable OUT and prints what it did on
   stderr *)
structure Sld =
struct
  fun say s = TextIO.output (TextIO.stdErr, s)
  fun fail s = (say ("sld: " ^ s ^ "\n"); OS.Process.exit OS.Process.failure)

  fun readFile p = let val i = BinIO.openIn p in BinIO.inputAll i before BinIO.closeIn i end

  fun sortByName xs =
    let fun ins (x, []) = [x]
          | ins (x as (a, _), (y as (b, _)) :: r) = if String.<= (a, b) then x :: y :: r else y :: ins (x, r)
    in List.foldl ins [] xs end

  fun main () =
    let
      fun parse (args, table, entry, out, ins) =
        case args of
          [] => (table, entry, out, List.rev ins)
        | "-T" :: t :: r => parse (r, SOME t, entry, out, ins)
        | "-e" :: e :: r => parse (r, table, e, out, ins)
        | "-o" :: f :: r => parse (r, table, entry, SOME f, ins)
        | f :: r => parse (r, table, entry, out, f :: ins)
    in
      case parse (CommandLine.arguments (), NONE, "_start", NONE, []) of
        (SOME t, entry, SOME o', ins) =>
          let
            val (exe, {objects, members, relocations, relaxed, imports, pltEntries, gotSlots, dynamicRelocations,
                       relativeRelocations, frames, outputBytes, textBytes, relocationTypes, ...}) =
              ElfLink.link {inputs = List.map (fn p => {name = p, bytes = readFile p, digest = NONE, made = false}) ins,
                            table = ElfLink.table (Byte.bytesToString (readFile t)), entry = entry, debug = true}
              handle ElfLink.Error msg => fail msg
            val f = BinIO.openOut o'
          in
            BinIO.output (f, exe); BinIO.closeOut f;
            Posix.FileSys.chmod (o', Posix.FileSys.S.fromWord 0w493);
            say ("sld: " ^ Int.toString objects ^ " objects (" ^ Int.toString members ^ " from archives), "
                 ^ Int.toString relocations ^ " relocations (" ^ Int.toString relaxed ^ " relaxed), "
                 ^ Int.toString imports ^ " imports, " ^ Int.toString pltEntries ^ " stubs, "
                 ^ Int.toString gotSlots ^ " GOT slots, " ^ Int.toString dynamicRelocations ^ " dynamic relocations ("
                 ^ Int.toString relativeRelocations ^ " relative), " ^ Int.toString frames ^ " frame descriptions, .text "
                 ^ Int.toString textBytes ^ " bytes, file " ^ Int.toString outputBytes ^ " bytes\n");
            say ("sld: " ^ String.concatWith ", " (List.map (fn (n, c) => n ^ " " ^ Int.toString c)
                                                            (sortByName relocationTypes)) ^ "\n")
          end
      | _ => fail "usage: sld -T TABLE [-e SYM] -o OUT INPUT..."
    end
end
val () = Sld.main ()
