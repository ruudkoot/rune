(* Checking a compiled library of Rocq: the reader and the kernel of
   language/rocq put together. The kernel is not written yet, so that a file
   which can be read is declined. One that another version of Rocq wrote always
   will be: its rules are not those of the kernel, and 9.3.0 accepted what 9.3.1
   refuses. *)
structure CheckRocq =
struct
  (* `roots` are the directories where libraries are. With none, the file alone
     is read, and else all that it requires as well. *)
  type options = {file : string, roots : RocqLibraries.root list}

  val rules = "Rocq " ^ Pins.rocq

  fun textOf file =
    let val f = BinIO.openIn file
    in
      (Byte.bytesToString (BinIO.inputAll f) before BinIO.closeIn f)
      handle e => (BinIO.closeIn f; raise e)
    end

  (* The text of a file of a library, if there is one. *)
  fun textIfThere file = if OS.FileSys.access (file, [OS.FileSys.A_READ]) then SOME (textOf file) else NONE

  (* `each` of the libraries, one after those that it requires; and the files
     that they were in. *)
  fun visit ({file, roots} : options) (each : RocqVo.tables * RocqVo.file -> unit) =
    let
      val tables = RocqVo.tables {shared = true}
      val files = ref []
      fun given {file, library} = (CheckLimits.poll (); files := file :: !files; each (tables, library))
    in
      if null roots then given {file = file, library = RocqVo.read (tables, {name = file, text = textOf file})}
      else RocqLibraries.visit {tables = tables, roots = roots, read = textIfThere, each = given} file;
      rev (!files)
    end

  (* Every proof of a library is made, given to `use` and let go. *)
  fun proofs ({terms, ...} : RocqVo.tables, library) use =
    let
      fun go i =
        if i = RocqVo.proofs library then ()
        else
          let val m = TermStore.mark terms
          in
            CheckLimits.poll ();
            use (RocqVo.proof (library, i));
            TermStore.release (terms, m);
            RocqVo.forget library;
            go (i + 1)
          end
    in
      go 0
    end

  fun report (files, verdict, why, counts) : CheckReport.report =
    {verdict = verdict, files = files, rules = rules,
     reasons = [{declaration = NONE, why = why}], counts = counts, axioms = [], native = [],
     unchecked = ["every declaration"]}

  (* The report on a file whose reading an exception ended, if that says a
     verdict. *)
  fun ended file e =
    case CheckLimits.reason e of
      SOME (verdict, why) => report ([file], verdict, why, [])
    | NONE => raise e

  fun check (options : options) =
    let
      val libraries = ref 0
      val read = ref 0
      fun each (tables, library) =
        (libraries := !libraries + 1; proofs (tables, library) (fn _ => read := !read + 1))
      val files = visit options each
    in
      report (files, Verdict.Declined, "the kernel for Rocq is not written yet",
              [("libraries read", !libraries), ("proofs read", !read)])
    end
    handle e => ended (#file options) e
end
