(* CorporaOutputs: what a build left, measured and held to the table. *)
structure CorporaOutputs =
struct
  structure T = CorporaTable
  structure P = CorporaProcess

  (* the files under a directory, by their paths from it *)
  fun filesUnder dir =
    let
      fun go rel =
        List.concat (List.map (fn n =>
          let
            val r = if rel = "" then n else rel ^ "/" ^ n
            val f = dir ^ "/" ^ r
          in
            if OS.FileSys.isLink f then [] else if OS.FileSys.isDir f then go r else [r]
          end) (Sh.entries (if rel = "" then dir else dir ^ "/" ^ rel)))
    in ListSort.sort String.compare (go "") end

  (* The listing of an output: a line `SHA256  PATH` for each of its files, in
     the order of their paths' bytes, as `sha256sum` prints it and
     `sha256sum -c` reads it. The SHA-256 of a directory is that of its
     listing. *)
  fun measure scratch (dir, {path, suffix, ...} : T.output) : T.found * string =
    let val full = dir ^ "/" ^ path
    in
      if not (P.exists full) then P.fail ("the build left no " ^ path)
      else
        case suffix of
          NONE =>
            if OS.FileSys.isDir full then P.fail (path ^ " is a directory, and the table gives it no suffix")
            else
              let val sha = P.sha256 scratch full
              in ({path = path, files = 1, bytes = P.size full, sha256 = sha}, sha ^ "  " ^ path ^ "\n") end
        | SOME suffix =>
            let
              val files = List.filter (String.isSuffix suffix) (filesUnder full)
              val sums = P.sha256s scratch (List.map (fn f => full ^ "/" ^ f) files)
              fun listing prefix = String.concat (ListPair.map (fn (f, sha) => sha ^ "  " ^ prefix ^ f ^ "\n") (files, sums))
              val bytes = List.foldl (fn (f, n) => IntInf.+ (n, P.size (full ^ "/" ^ f))) (IntInf.fromInt 0) files
            in
              ({path = path, files = length files, bytes = bytes, sha256 = Hex.encode (Sha256.digestString (listing ""))},
               listing (path ^ "/"))
            end
    end

  fun describe ({path, files, bytes, sha256} : T.found) =
    path ^ ": " ^ (if files = 1 then "" else Int.toString files ^ " files, ") ^ P.digits bytes ^ " bytes, SHA-256 " ^ sha256

  (* what is wrong with an output, if anything is *)
  fun wrong (out : T.output, found : T.found) =
    case #sha256 out of
      NONE => NONE
    | SOME sha =>
        if sha = #sha256 found then NONE
        else SOME ("this build gave " ^ describe found ^ ";\n  the table says "
                   ^ describe {path = #path out, files = getOpt (#files out, 1), bytes = valOf (#bytes out), sha256 = sha})

  (* Measure every output of a set in DIR. *)
  fun all scratch (dir, s : T.set) =
    let
      val measured = List.map (fn out => (out, measure scratch (dir, out))) (#outputs s)
    in
      {found = List.map (#1 o #2) measured,
       listing = String.concat (List.map (#2 o #2) measured),
       wrong = List.mapPartial (fn (out, (found, _)) => wrong (out, found)) measured}
    end
end
