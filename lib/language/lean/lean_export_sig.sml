(* The files that `lean4export` writes: declarations of Lean as JSON, a value
   a line, in the formats 3.1.0 and 3.2.0.

   Such a file numbers its names, levels and terms as it gives them, each from
   what stands before it, and declarations refer to them by these numbers. The
   reader puts them into tables, as they come, and gives the declarations one
   at a time, so that a kernel can check each before the next is read:

   ```
   val tables = LeanExport.tables ()
   val file = LeanExport.read (tables, chunks)
   fun check () =
     case LeanExport.next file of
       SOME d => (declare d; check ())
     | NONE => ()
   ```

   **What is checked.** The file is JSON to the letter (`JsonLines`), and its
   first line says which format it is of. Each name, level and term has the
   number after the last one of its kind. A number that refers to one refers
   to one that was given before. An object has all the members that its format
   says, each of the right sort, and no other. Whether a declaration makes
   sense is for the kernel: a variable that no binder binds is read.

   **Verdicts.** Every fault raises `Verdict.Stop` with the line in the reason.

   * *Rejected*: the file is not what its format says: it is not JSON, a
     string in it is no text, a number is given twice, out of order or
     refers to nothing, a member is missing or is of the wrong sort.
   * *Declined*: the file has something that is not known here, and may well
     be right: another format, or a member, a kind of line or a word in a place
     where the format has others.
   * *Out of resources*: a number that counts something is 10^9 or more, a
     literal is past what `IntInf` holds, the store of terms is full, or the
     VM's limit on the heap is reached.

   A file that was cut between two lines is a shorter file, and nothing in it
   says otherwise.

   Area: Compiler and languages *)
signature LEAN_EXPORT =
sig
  (* `recognise start` is whether a file that starts so can be an export. Its
     first line is an object of JSON, with what the exporter says of itself.

     Example: `recognise "{\"meta\":{}}\n" andalso not (recognise "Coq!")` *)
  val recognise : string -> bool

  (* Where a file is read into. *)
  type tables = {terms : TermStore.store, names : Names.names, levels : LeanLevel.levels}

  (* `tables ()` is empty tables. *)
  val tables : unit -> tables

  (* A file that is being read. *)
  type export

  (* What the file's first line says of where it is from: the program that
     wrote it, the Lean whose declarations it has and the format. *)
  type origin =
    {exporter : string, exporterVersion : string, lean : string, githash : string, format : string}

  (* `read (tables, chunks)` is the file that `chunks ()` gives piece by piece,
     and an empty piece at its end. Its first line is read.

     The store may not be one that shares. Who reads may make terms, names and
     levels of its own in the tables between two calls of `next`, and may read
     two files into the same tables. It may not release terms of the file.

     Raises: `Verdict.Stop`. *)
  val read : tables * (unit -> string) -> export

  (* `origin e` is what the first line says. *)
  val origin : export -> origin

  (* `next e` is the next declaration, or `NONE` at the end of the file. The
     names, levels and terms before it are in the tables then.

     Raises: `Verdict.Stop`. *)
  val next : export -> LeanDecl.decl option

  (* `line e` is the line of the declaration that `next` gave last. *)
  val line : export -> int

  (* `counts e` is how many names, levels and terms the file has given, the
     anonymous name and the level zero among them, which every file has. *)
  val counts : export -> {names : int, levels : int, terms : int}
end
