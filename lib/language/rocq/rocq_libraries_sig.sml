(* A compiled library of Rocq with all that it requires, from the directories
   where libraries are.

   A library is known by its logical name, `Stdlib.Lists.List`, and the
   directories that are given, as Rocq's options `-Q` and `-R` give them, say
   which file that is:

   ```
   RocqLibraries.visit
     {tables = tables, roots = [{directory = "/lib/stdlib", prefix = "Stdlib"}],
      read = readFile, each = fn {file, library} => check library}
     "Mine.vo"
   ```

   `visit` gives a library after those that it requires, and holds its
   declarations against theirs: a library has with the name of each that it was
   compiled with the digest of that one, and here it is the digest that `RocqVo`
   worked out of the file that was read, not one that a file says it has.

   Area: Compiler and languages *)
signature ROCQ_LIBRARIES =
sig
  (* A directory and the logical name that it has, `Stdlib` or `A.B`; the empty
     string is for a directory whose files have names of one part. A directory
     within it has the name with one part more. *)
  type root = {directory : string, prefix : string}

  (* `files (names, roots, n)` is the files that the library `n` may be in, one
     for each root whose name `n` begins with, in the order of the roots. A name
     with a part that is no name of a file, as `..` or one with a `/`, is in none.

     Example: `let val t = Names.new ()
     val n = Names.str (t, Names.str (t, Names.anonymous, "A"), "B")
     val roots = [{directory = "x", prefix = "A"}, {directory = "y", prefix = ""}]
     in files (t, roots, n) = ["x/B.vo", "y/A/B.vo"] end` *)
  val files : Names.names * root list * Names.name -> string list

  (* `visit {tables, roots, read, each} f` reads the library in the file `f` and
     all that it requires, itself or through another, each once, and gives them
     to `each`, a library after those that it requires.

     `read f` is to be the bytes of a file, or `NONE` if there is no such file;
     of the files of a library it is the first that there is. A file is read
     twice: once for what it requires, and again when its turn has come, so that
     no more than one is held at a time.

     Raises: `Verdict.Stop`, as `RocqVo.read` does, and

     * *declined* for a library that none of the roots has;
     * *rejected* for a file with a library of another name than was looked for,
       for libraries that require one another in a circle, and for a library that
       was compiled with another version of one that it requires. *)
  val visit :
    {tables : RocqVo.tables, roots : root list, read : string -> string option,
     each : {file : string, library : RocqVo.file} -> unit}
    -> string -> unit
end
