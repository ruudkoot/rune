(* The components of a tree: the map of its paths, the tests' tags, and a
   library's users from the plans of the build files. *)
structure Components :> COMPONENTS =
struct
  (* a line of a map: its glob, its component, the length of the glob's part
     before its first wildcard, and the line's number *)
  type line = {glob : string, component : string, fixed : int, number : int}
  (* the lines, and by the part of a glob before its wildcard, those of that
     part; the lengths such parts have *)
  type map = {lines : line list, byFixed : line list StringMap.map, lengths : int list}

  fun wild c = c = #"*" orelse c = #"?"

  (* whether `glob` matches the whole of `s`: * any characters, ? one;
     linear two-pointer backtracking avoids exponential ReDoS on repeated `*` *)
  fun matches (glob, s) =
    let
      val g = size glob
      val n = size s
      fun allStars i = i >= g orelse (String.sub (glob, i) = #"*" andalso allStars (i + 1))
      fun go (i, j, star) =
        if j = n then allStars i
        else if i < g andalso String.sub (glob, i) = #"*" then
          go (i + 1, j, SOME (i + 1, j))
        else if i < g andalso (String.sub (glob, i) = #"?" orelse String.sub (glob, i) = String.sub (s, j)) then
          go (i + 1, j + 1, star)
        else
          case star of
            SOME (si, sj) => go (si, sj + 1, SOME (si, sj + 1))
          | NONE => false
    in go (0, 0, NONE) end

  fun unique xs =
    let
      fun go ([], _, revAcc) = rev revAcc
        | go (x :: rest, seen, revAcc) =
            if StringSet.member (seen, x) then go (rest, seen, revAcc)
            else go (rest, StringSet.add (seen, x), x :: revAcc)
    in go (xs, StringSet.empty, []) end

  fun shQuote s =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) s ^ "'"

  fun parse text =
    let
      fun line (l, (number, acc)) =
        let val l = if String.isSuffix "\r" l then String.substring (l, 0, size l - 1) else l
        in
          if l = "" orelse String.isPrefix "#" l then (number + 1, acc)
          else
            case String.fields (fn c => c = #"\t") l of
              [glob, component] =>
                if glob = "" orelse component = "" orelse List.exists (fn c => c = #" ") (String.explode component) then
                  raise Fail (Int.toString number ^ ": a glob, a tab and a component, not \"" ^ l ^ "\"")
                else
                  let val fixed = case CharVector.findi (fn (_, c) => wild c) glob of SOME (i, _) => i | NONE => size glob
                  in (number + 1, {glob = glob, component = component, fixed = fixed, number = number} :: acc) end
            | _ => raise Fail (Int.toString number ^ ": a glob, a tab and a component, not \"" ^ l ^ "\"")
        end
      val (_, lines) = List.foldl line (1, []) (String.fields (fn c => c = #"\n") text)
      val lines = rev lines
      val byFixed =
        StringMap.map List.rev
          (List.foldl (fn (l : line, m) =>
                         let val key = String.substring (#glob l, 0, #fixed l)
                         in StringMap.insert (m, key, l :: getOpt (StringMap.find (m, key), [])) end)
                      StringMap.empty lines)
    in
      {lines = lines, byFixed = byFixed, lengths = ListSort.sortUnique Int.compare (List.map #fixed lines)}
    end

  fun read file =
    let
      val s = TextIO.openIn file handle IO.Io _ => raise Fail ("cannot read " ^ file)
      val text = TextIO.inputAll s handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
    in parse text handle Fail m => raise Fail (file ^ ":" ^ m) end

  fun names ({lines, ...} : map) = ListSort.sortUnique String.compare (List.map #component lines)

  (* the lines that match `path` with the longest part before a wildcard *)
  fun best ({byFixed, lengths, ...} : map, path) =
    let
      fun look (k, found) =
        if k > size path then found
        else
          case StringMap.find (byFixed, String.substring (path, 0, k)) of
            NONE => found
          | SOME ls =>
              (case List.filter (fn l : line => matches (#glob l, path)) ls of
                 [] => found
               | hits => hits)
    in
      (* the lengths ascending: a longer part that matches replaces a shorter *)
      List.foldl look [] lengths
    end

  fun owners (m, path) = unique (List.map #component (best (m, path)))

  fun check (m as {lines, ...} : map, paths) =
    let
      val used = Array.array (List.foldl (fn (l : line, k) => Int.max (k, #number l)) 0 lines + 1, false)
      fun one (path, (unmapped, ambiguous)) =
        case best (m, path) of
          [] => (path :: unmapped, ambiguous)
        | [l] => (Array.update (used, #number l, true); (unmapped, ambiguous))
        | ls => (List.app (fn l : line => Array.update (used, #number l, true)) ls;
                 (unmapped, (path, List.map #glob ls) :: ambiguous))
      val (unmapped, ambiguous) = List.foldl one ([], []) paths
    in
      {unmapped = rev unmapped, ambiguous = rev ambiguous,
       unused = List.map #glob (List.filter (fn l : line => not (Array.sub (used, #number l))) lines)}
    end

  fun ofTags tags =
    let
      fun go ([], _, revAcc) = rev revAcc
        | go (t :: rest, seen, revAcc) =
            if String.isPrefix "component:" t then
              let val c = String.extract (t, size "component:", NONE)
              in
                if StringSet.member (seen, c) then go (rest, seen, revAcc)
                else go (rest, StringSet.add (seen, c), c :: revAcc)
              end
            else go (rest, seen, revAcc)
    in go (tags, StringSet.empty, []) end

  fun tag names tree = List.foldl (fn (c, t) => Test.tag ("component:" ^ c) t) tree names

  fun library path =
    let
      fun up dir =
        if dir = "" orelse dir = "lib" orelse not (String.isPrefix "lib/" dir) then NONE
        else if OS.FileSys.access (dir ^ "/library.build", []) then SOME dir
        else up (OS.Path.dir dir)
    in up (OS.Path.dir path) end

  fun lines file =
    let
      val s = TextIO.openIn file
      val txt = TextIO.inputAll s handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
    in List.filter (fn l => l <> "") (String.tokens (fn c => c = #"\n") txt) end

  (* the build files git tracks outside tests, eight at a time, each
     planned and what its plan reaches written after it, a file for each in
     the directory `dir`: the directories of its libraries, the sources of
     its units and the build files it reads; then the files put together in
     `out` *)
  fun script (dir, out) =
    let val qd = shQuote dir and qo = shQuote out
    in
      "rm -rf " ^ qd ^ " && mkdir " ^ qd ^ " && git ls-files -- '*.build' | grep -v '^tests/' | "
      ^ "xargs -P 8 -n 8 sh -c 'd=$0; for b; do bin/rune --plan \"$b\" 2>/dev/null | sed -n"
      ^ " -e \"s|^library [^ ]* |$b |p\""
      ^ " -e \"s|^ *unit [^ ]* \\([^ ]*\\) .*|$b \\1|p\""
      ^ " -e \"s|^ *input \\([^ ]*\\) .*|$b \\1|p\""
      ^ " > \"$d/$(printf %s \"$b\" | tr / %)\"; done' " ^ qd
      ^ " && cat " ^ qd ^ "/* > " ^ qo ^ "; s=$?; rm -rf " ^ qd ^ "; exit $s"
    end

  fun plans () =
    let
      val () = if OS.FileSys.access ("bin/rune", [OS.FileSys.A_EXEC]) then () else raise Fail "no bin/rune to plan the build files"
      val out = OS.FileSys.tmpName ()
      val ok = OS.Process.isSuccess (OS.Process.system ("{ " ^ script (out ^ ".d", out) ^ "; } 2> /dev/null"))
      val ls = lines out handle IO.Io _ => []
      val () = OS.FileSys.remove out handle OS.SysErr _ => ()
      val () = if ok then () else raise Fail "the build files cannot be planned"
    in
      List.mapPartial (fn l => case String.tokens (fn c => c = #" ") l of [b, x] => SOME (b, x) | _ => NONE) ls
    end

  fun users (m, plans) =
    let
      val index = List.foldl (fn ((b, x), idx) => StringMap.insert (idx, x, b :: getOpt (StringMap.find (idx, x), [])))
                             StringMap.empty plans
      fun reach x = getOpt (StringMap.find (index, x), [])
    in
      fn path =>
         unique (List.concat (List.map (fn b => owners (m, b))
                                       (reach path @ (case library path of SOME dir => reach dir | NONE => []))))
    end

  fun touched {map = m, changed, users = usersOf} =
    let
      fun one (path, (compRev, unmapped)) =
        case owners (m, path) of
          [] => (compRev, path :: unmapped)
        | cs => (List.revAppend (usersOf path, List.revAppend (cs, compRev)), unmapped)
      val (compRev, unmapped) = List.foldl one ([], []) changed
    in {components = unique (rev compRev), unmapped = rev unmapped} end
end
