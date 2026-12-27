(* Libraries by their logical names, in the order in which they require one
   another.

   Implements: ROCQ_LIBRARIES *)
structure RocqLibraries :> ROCQ_LIBRARIES =
struct
  type root = {directory : string, prefix : string}

  (* Whether a part of a name may be one of a file's. *)
  fun plain part =
    part <> "" andalso part <> "." andalso part <> ".." andalso
    CharVector.all (fn c => c <> #"/" andalso c <> #"\\" andalso c <> #":" andalso c <> #"\000") part

  (* The parts of a name of strings, the outermost first. *)
  fun parts (names, n) =
    let
      fun go (n, done) =
        case Names.view (names, n) of
          Names.Anonymous => SOME done
        | Names.Str (n, s) => go (n, s :: done)
        | Names.Num _ => NONE
    in
      go (n, [])
    end

  (* What is after `prefix` in a list that begins with it. *)
  fun after (prefix, l) =
    case (prefix, l) of
      ([], _) => SOME l
    | (p :: prefix, x :: l) => if p = x then after (prefix, l) else NONE
    | (_ :: _, []) => NONE

  fun files (names, roots : root list, n) =
    case parts (names, n) of
      NONE => []
    | SOME l =>
        List.mapPartial (fn {directory, prefix} =>
          case after (String.tokens (fn c => c = #".") prefix, l) of
            SOME (rest as _ :: _) =>
              if List.all plain rest then SOME (String.concatWith "/" (directory :: rest) ^ ".vo") else NONE
          | _ => NONE) roots

  (* A library that was met: its file was read for what it requires and its turn
     has not come, or it was given, with its digest. *)
  datatype state =
      Waiting
    | Given of string

  fun visit {tables as {names, ...} : RocqVo.tables, roots, read, each} f =
    let
      val paths = RocqNames.paths names
      val states : state IntTable.table = IntTable.new 64
      fun state n = IntTable.find (states, Names.number n)
      fun shown n = Names.toString (paths, n)

      fun summary (f, text) = RocqVo.summary (tables, {name = f, text = text})

      (* The first file that there is, and what it requires. *)
      fun find (n, by) =
        let
          fun go fs =
            case fs of
              [] =>
                Verdict.decline ("the library " ^ shown n ^ ", which " ^ shown by
                                 ^ " requires, is in none of the directories that are given")
            | f :: fs => case read f of SOME text => (f, summary (f, text)) | NONE => go fs
        in
          go (files (paths, roots, n))
        end

      (* The text of a file that was there before. *)
      fun again f = case read f of SOME text => text | NONE => Verdict.reject (f ^ ": there is no such file")

      (* A library whose name and requirements are those of the file `f`. *)
      fun go (f, {name, requires}) =
        let
          val () = IntTable.insert (states, Names.number name, Waiting)
          val () =
            app (fn (n, _) =>
                   case state n of
                     SOME (Given _) => ()
                   | SOME Waiting =>
                       Verdict.reject ("the libraries " ^ shown n ^ " and " ^ shown name ^ " require one another")
                   | NONE =>
                       let val (f, s) = find (n, name)
                       in
                         if #name s = n then ()
                         else Verdict.reject (f ^ " has the library " ^ shown (#name s) ^ ", not " ^ shown n);
                         go (f, s)
                       end)
                requires
          val library = RocqVo.read (tables, {name = f, text = again f})
        in
          if #name (RocqVo.library library) = name then () else Verdict.reject (f ^ " changed while it was read");
          app (fn (n, digest) =>
                 case state n of
                   SOME (Given d) =>
                     if d = digest then ()
                     else Verdict.reject ("the library " ^ shown name ^ " was compiled with another version of "
                                          ^ shown n ^ " than the one that is found")
                 | _ => Verdict.reject (f ^ " changed while it was read"))
              (RocqVo.requires library);
          IntTable.insert (states, Names.number name, Given (RocqVo.digest library));
          each {file = f, library = library}
        end
    in
      go (f, summary (f, again f))
    end
end
