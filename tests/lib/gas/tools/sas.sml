(* sas: lib/gas as a command (docs/plans/performance/ir-and-optimization.md, M12).
     sas [-I DIR]... IN.s -o OUT.o       assembles IN.s; prints what it did on stderr
     sas --instructions [-I DIR]... IN.s N
                                         encodes IN.s's instructions N times over, for
                                         runevm --count (the encoder's cost per byte) *)
structure Sas =
struct
  fun say s = TextIO.output (TextIO.stdErr, s)
  fun fail s = (say ("sas: " ^ s ^ "\n"); OS.Process.exit OS.Process.failure)

  fun parse (args, incs, inp, out) =
    case args of
      [] => (List.rev incs, inp, out)
    | "-I" :: d :: r => parse (r, d :: incs, inp, out)
    | "-o" :: f :: r => parse (r, incs, inp, SOME f)
    | f :: r => parse (r, incs, SOME f, out)

  (* the instructions encoded n times over by X64.encodeInto, as X64Buffer encodes them *)
  fun bench args =
    let
      val (incs, path, n) =
        case List.rev args of
          nstr :: p :: rest =>
            (#1 (parse (List.rev rest, [], NONE, NONE)), p,
             case Int.fromString nstr of SOME n => n | NONE => fail "usage: sas --instructions [-I DIR]... IN.s N")
        | _ => fail "usage: sas --instructions [-I DIR]... IN.s N"
      val ins = Gas.instructions {path = path, includes = incs}
      val a = Word8Array.array (X64.maxLength * List.length ins + 16, 0w0)
      val fx = ref []
      fun enc ([], p) = p
        | enc (i :: is, p) = (fx := []; enc (is, X64.encodeInto (a, p, fx, i)))
      fun round () = enc (ins, 0)
      fun go (k, total) = if k = 0 then total else go (k - 1, total + round ())
    in
      print (Int.toString (List.length ins) ^ " instructions, " ^ Int.toString n ^ " rounds, "
             ^ Int.toString (go (n, 0)) ^ " bytes\n")
    end

  fun main () =
    case CommandLine.arguments () of
      "--instructions" :: rest => bench rest
    | args =>
        let val (incs, inp, out) = parse (args, [], NONE, NONE)
        in
          case (inp, out) of
            (SOME i, SOME o') =>
              (let
                val (obj, {lines, instructions, shortBranches, longBranches, relaxPasses, relocations, textBytes}) =
                  Gas.assemble {path = i, includes = incs}
                val f = BinIO.openOut o'
              in
                BinIO.output (f, obj); BinIO.closeOut f;
                say ("sas: " ^ Int.toString lines ^ " lines, " ^ Int.toString instructions ^ " instructions, "
                     ^ Int.toString shortBranches ^ " short and " ^ Int.toString longBranches ^ " long jumps, "
                     ^ Int.toString relaxPasses ^ " passes, " ^ Int.toString relocations ^ " relocations, .text "
                     ^ Int.toString textBytes ^ " bytes, object " ^ Int.toString (Word8Vector.length obj) ^ " bytes\n")
              end
              handle Gas.Error msg => fail msg)
          | _ => fail "usage: sas [-I DIR]... IN.s -o OUT.o"
        end
end
val () = Sas.main ()
