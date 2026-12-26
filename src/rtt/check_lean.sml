(* Checking an export of Lean: the reader and the kernel of language/lean put
   together. The kernel is not written yet, so that a file which can be read is
   declined. *)
structure CheckLean =
struct
  val rules = "Lean " ^ Pins.lean

  (* The bytes of a file as text, a piece at a time. All that is read passes
     here, so the limits are looked at before each piece. *)
  fun chunks f () = (CheckLimits.poll (); Byte.bytesToString (BinIO.inputN (f, 65536)))

  (* `use (tables, export)` for the export in `file`, which is closed after it. *)
  fun withExport file use =
    let val f = BinIO.openIn file
    in
      let
        val tables = LeanExport.tables ()
        val result = use (tables, LeanExport.read (tables, chunks f))
      in
        BinIO.closeIn f; result
      end
      handle e => (BinIO.closeIn f; raise e)
    end

  fun report (file, verdict, why, counts) : CheckReport.report =
    {verdict = verdict, files = [file], rules = rules,
     reasons = [{declaration = NONE, why = why}], counts = counts, axioms = [], native = [],
     unchecked = ["every declaration"]}

  (* The report on a file whose reading an exception ended, if that says a
     verdict. *)
  fun ended file e =
    case CheckLimits.reason e of
      SOME (verdict, why) => report (file, verdict, why, [])
    | NONE => raise e

  fun check file =
    let
      fun read (n, export) = case LeanExport.next export of SOME _ => read (n + 1, export) | NONE => n
      val n = withExport file (fn (_, export) => read (0, export))
    in
      report (file, Verdict.Declined,
              "the kernel for Lean is not written yet: the file was read, with its " ^ Int.toString n ^ " declarations", [])
    end
    handle e => ended file e
end
