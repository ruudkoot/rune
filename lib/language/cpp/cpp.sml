(* Implements: CPP *)
structure Cpp : CPP =
struct
  type location = CLex.location
  datatype piece = Code of string | Text of string
  type reader = {pieces : string -> piece list, start : char -> bool, continues : char -> bool}
  type resolver = {from : string, name : string, system : bool} -> {file : string, text : string} option
  exception Error of location * string

  fun blank c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\011" orelse c = #"\012"
  fun skip p s i = if i < size s andalso p (String.sub (s, i)) then skip p s (i + 1) else i
  fun trim s =
    let val i = skip blank s 0
        fun back j = if j > i andalso blank (String.sub (s, j - 1)) then back (j - 1) else j
    in String.substring (s, i, back (size s) - i) end
  fun member x xs = List.exists (fn y => y = x) xs

  (* ---- C's lines ---- *)

  fun cStart c = Ascii.isAlpha c orelse c = #"_"
  fun cContinues c = Ascii.isAlphaNum c orelse c = #"_"
  (* where a quoted literal from i ends, after its closing quote, or the
     line's end *)
  fun quoted (s, i) =
    let val q = String.sub (s, i)
        fun go j = if j >= size s then j
                   else if String.sub (s, j) = #"\\" then go (j + 2)
                   else if String.sub (s, j) = q then j + 1
                   else go (j + 1)
    in Int.min (size s, go (i + 1)) end
  fun closedQuoted (s, i) =
    let val q = String.sub (s, i)
        fun go j = if j >= size s then NONE
                   else if String.sub (s, j) = #"\\" then go (j + 2)
                   else if String.sub (s, j) = q then SOME (j + 1)
                   else go (j + 1)
    in go (i + 1) end
  fun cPieces s =
    let
      fun go (i, from, acc) =
        if i >= size s then rev (if i > from then Code (String.substring (s, from, i - from)) :: acc else acc)
        else if String.sub (s, i) = #"\"" orelse String.sub (s, i) = #"'" then
          let val j = quoted (s, i)
              val acc = if i > from then Code (String.substring (s, from, i - from)) :: acc else acc
          in go (j, j, Text (String.substring (s, i, j - i)) :: acc) end
        else go (i + 1, from, acc)
    in go (0, 0, []) end
  fun cReader () = {pieces = cPieces, start = cStart, continues = cContinues}

  (* a text without its C comments, which go on over lines: the comment's
     text dropped, as a traditional preprocessor drops it; and whether a
     comment is still open at its end *)
  fun uncomment (s, inComment) =
    let
      val n = size s
      fun go (i, open', acc) =
        if i >= n then (String.concat (rev acc), open')
        else if open' then
          if i + 1 < n andalso String.sub (s, i) = #"*" andalso String.sub (s, i + 1) = #"/" then go (i + 2, false, acc)
          else go (i + 1, true, acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\"" orelse c = #"'" then let val j = quoted (s, i) in go (j, false, String.substring (s, i, j - i) :: acc) end
            else if c = #"/" andalso i + 1 < n andalso String.sub (s, i + 1) = #"*" then go (i + 2, true, acc)
            else go (i + 1, false, str c :: acc)
          end
    in go (0, inComment, []) end

  (* ---- Macros ---- *)

  type macro = {name : string, params : string list option, variadic : bool, body : string}

  (* the parts of a #define's text: name, parameters (where a parenthesis
     follows the name at once) and body *)
  fun parseDefine (where', s) =
    let
      val i = skip blank s 0
      val j = skip cContinues s i
      val () = if j > i andalso cStart (String.sub (s, i)) then ()
               else raise Error (where', "a macro's name is an identifier")
      val name = String.substring (s, i, j - i)
      fun params (k, acc) =
        let val k = skip blank s k
        in
          if k >= size s then raise Error (where', "the parameters of " ^ name ^ " are not closed")
          else if String.sub (s, k) = #")" andalso null acc then (rev acc, false, k + 1)
          else if k + 3 <= size s andalso String.substring (s, k, 3) = "..." then
            let val k = skip blank s (k + 3)
            in if k < size s andalso String.sub (s, k) = #")" then (rev acc, true, k + 1)
               else raise Error (where', "the parameters of " ^ name ^ " end after `...`") end
          else
            let val e = skip cContinues s k
            in
              if e = k orelse not (cStart (String.sub (s, k))) then raise Error (where', "a parameter of " ^ name ^ " is an identifier")
              else
                let val p = String.substring (s, k, e - k)
                    val e = skip blank s e
                in
                  if member p acc then raise Error (where', "the parameter " ^ p ^ " of " ^ name ^ " is named twice")
                  else if e < size s andalso String.sub (s, e) = #"," then params (e + 1, p :: acc)
                  else if e < size s andalso String.sub (s, e) = #")" then (rev (p :: acc), false, e + 1)
                  else raise Error (where', "the parameters of " ^ name ^ " are not closed")
                end
            end
        end
    in
      if j < size s andalso String.sub (s, j) = #"(" then
        let val (ps, variadic, k) = params (j + 1, [])
        in {name = name, params = SOME ps, variadic = variadic, body = trim (String.extract (s, k, NONE))} end
      else {name = name, params = NONE, variadic = false, body = trim (String.extract (s, j, NONE))}
    end

  (* a chunk of text being expanded: a piece, and the macros not expanded
     in it, those whose expansion it is part of *)
  type chunk = {piece : piece, hide : string list}

  fun run {source, predefined, reader, resolve, call, width, maxDepth, maxExpansions} =
    let
      val macros : macro StringTable.table = StringTable.new 32
      val macroNames = ref StringSet.empty
      fun find name = StringTable.find (macros, name)
      fun define (m : macro) =
        (StringTable.insert (macros, #name m, m);
         macroNames := StringSet.add (!macroNames, #name m))
      fun undef name =
        (ignore (StringTable.remove (macros, name));
         macroNames := StringSet.remove (!macroNames, name))
      val expansions = ref 0
      val warnings = ref ([] : (location * string) list)

      (* ---- Expansion ---- *)

      fun chunks (mk : unit -> reader) hide text = List.map (fn p => {piece = p, hide = hide}) (#pieces (mk ()) text)

      (* the text of chunks with their macros expanded; `more ()` gives the
         next line's chunks to an argument list that goes on, `cond`
         whether this is a condition, where a name no macro has but
         applied is `call`'s *)
      fun expand {mk : unit -> reader, cond, where' : location, more : unit -> chunk list option} (input : chunk list) =
        let
          val rd = mk ()
          val start = #start rd
          val continues = #continues rd
          fun substitute (body, bindings) =
            String.concat (List.map (fn Text t => t
                                      | Code c =>
                                          let
                                            fun go (i, from, acc) =
                                              if i >= size c then String.concat (rev (String.extract (c, from, NONE) :: acc))
                                              else if Ascii.isDigit (String.sub (c, i)) then go (skip continues c i, from, acc)
                                              else if start (String.sub (c, i)) then
                                                let val k = skip continues c (i + 1)
                                                    val w = String.substring (c, i, k - i)
                                                in case List.find (fn (p, _) => p = w) bindings of
                                                     SOME (_, a) => go (k, k, a :: String.substring (c, from, i - from) :: acc)
                                                   | NONE => go (k, from, acc)
                                                end
                                              else go (i + 1, from, acc)
                                          in go (0, 0, []) end)
                                    (#pieces (mk ()) body))
          (* the arguments from just after an opening parenthesis, over
             chunks and further lines: each argument's text, and the
             chunks after the closing parenthesis *)
          fun arguments (name, cs : chunk list) =
            let
              fun close (cs, depth, cur, args) =
                case cs of
                  [] => (case more () of
                           SOME cs' => close (cs', depth, " " :: cur, args)
                         | NONE => raise Error (where', "the arguments of " ^ name ^ " are not closed"))
                | {piece = Text t, ...} :: rest => close (rest, depth, t :: cur, args)
                | {piece = Code c, hide} :: rest =>
                    let
                      fun go (i, depth, cur, args) =
                        if i >= size c then close (rest, depth, cur, args)
                        else
                          case String.sub (c, i) of
                            #"(" => go (i + 1, depth + 1, "(" :: cur, args)
                          | #")" => if depth = 0
                                    then (rev (String.concat (rev cur) :: args),
                                          {piece = Code (String.extract (c, i + 1, NONE)), hide = hide} :: rest)
                                    else go (i + 1, depth - 1, ")" :: cur, args)
                          | #"," => if depth = 0 then go (i + 1, depth, [], String.concat (rev cur) :: args)
                                    else go (i + 1, depth, "," :: cur, args)
                          | ch => go (i + 1, depth, str ch :: cur, args)
                    in go (0, depth, cur, args) end
            in close (cs, 0, [], []) end
          (* chunks from the first that is not blank code: an opening
             parenthesis there, and the chunks after it *)
          fun opening (cs : chunk list) =
            case cs of
              {piece = Code c, hide} :: rest =>
                let val i = skip blank c 0
                in if i >= size c then opening rest
                   else if String.sub (c, i) = #"(" then SOME ({piece = Code (String.extract (c, i + 1, NONE)), hide = hide} :: rest)
                   else NONE end
            | _ => NONE
          fun count name =
            (expansions := !expansions + 1;
             if !expansions > maxExpansions then raise Error (where', "more than " ^ Int.toString maxExpansions ^ " expansions, at " ^ name)
             else ())
          fun loop ([], out) = String.concat (rev out)
            | loop ({piece = Text t, ...} :: rest, out) = loop (rest, t :: out)
            | loop ({piece = Code c, hide} :: rest, out) = code (c, 0, 0, hide, rest, out)
          and code (c, i, from, hide, rest, out) =
            if i >= size c then loop (rest, String.extract (c, from, NONE) :: out)
            else if Ascii.isDigit (String.sub (c, i)) then code (c, skip continues c i, from, hide, rest, out)
            else if not (start (String.sub (c, i))) then code (c, i + 1, from, hide, rest, out)
            else
              let
                val k = skip continues c (i + 1)
                val w = String.substring (c, i, k - i)
                val out = String.substring (c, from, i - from) :: out
                val after = {piece = Code (String.extract (c, k, NONE)), hide = hide} :: rest
                fun keep () = code (c, k, i, hide, rest, out)
              in
                if member w hide then keep ()
                else if w = "__LINE__" then code (c, k, k, hide, rest, Int.toString (#line where') :: out)
                else if w = "__FILE__" then code (c, k, k, hide, rest, "\"" ^ #file where' ^ "\"" :: out)
                else
                  case find w of
                    SOME {params = NONE, body, ...} => (count w; loop (chunks mk (w :: hide) body @ after, out))
                  | SOME {params = SOME ps, variadic, body, ...} =>
                      (case opening after of
                         NONE => keep ()
                       | SOME cs =>
                           let
                             val (args, after) = arguments (w, cs)
                             val args = if null ps andalso not variadic andalso args = [""] then [] else args
                             val n = length ps
                             val () = if length args = n orelse (variadic andalso length args >= n) then ()
                                      else raise Error (where', w ^ " wants " ^ Int.toString n ^ " arguments, and is given "
                                                                ^ Int.toString (length args))
                             val bindings = ListPair.zip (ps, List.take (args, n))
                                            @ (if variadic then [("__VA_ARGS__", String.concatWith "," (List.drop (args, n)))] else [])
                           in count w; loop (chunks mk (w :: hide) (substitute (body, bindings)) @ after, out) end)
                  | NONE =>
                      if not cond then keep ()
                      else
                        case opening after of
                          NONE => keep ()
                        | SOME cs =>
                            let val (args, after) = arguments (w, cs)
                            in case call (w, List.map trim args) of
                                 SOME v => loop (after, " " ^ Int.toString v ^ " " :: out)
                               | NONE => raise Error (where', w ^ " is applied to arguments, and is no macro")
                            end
              end
        in loop (input, []) end

      (* ---- Conditions ---- *)

      (* `defined NAME` and `defined (NAME)` as 1 or 0 *)
      fun definedOut (where', s) =
        let
          val n = size s
          fun ident i = let val e = skip cContinues s i
                        in if e > i andalso cStart (String.sub (s, i)) then SOME (String.substring (s, i, e - i), e) else NONE end
          fun value name = if isSome (find name) orelse name = "__LINE__" orelse name = "__FILE__" then " 1 " else " 0 "
          fun go (i, acc) =
            if i >= n then String.concat (rev acc)
            else
              let val c = String.sub (s, i)
              in
                if c = #"\"" orelse c = #"'" then let val j = quoted (s, i) in go (j, String.substring (s, i, j - i) :: acc) end
                else if cStart c then
                  let val e = skip cContinues s i
                      val w = String.substring (s, i, e - i)
                  in
                    if w <> "defined" then go (e, w :: acc)
                    else
                      let val j = skip blank s e
                      in
                        if j < n andalso String.sub (s, j) = #"(" then
                          case ident (skip blank s (j + 1)) of
                            SOME (name, e') =>
                              let val k = skip blank s e'
                              in if k < n andalso String.sub (s, k) = #")" then go (k + 1, value name :: acc)
                                 else raise Error (where', "`defined (` wants a name and `)`") end
                          | NONE => raise Error (where', "`defined` wants a name")
                        else case ident j of
                               SOME (name, e') => go (e', value name :: acc)
                             | NONE => raise Error (where', "`defined` wants a name")
                      end
                  end
                else if Ascii.isDigit c then let val e = skip cContinues s i in go (e, String.substring (s, i, e - i) :: acc) end
                else go (i + 1, str c :: acc)
              end
        in go (0, []) end

      fun condition (where' : location, s) =
        let
          val text = expand {mk = cReader, cond = true, where' = where', more = fn () => NONE}
                            (chunks cReader [] (definedOut (where', s)))
          val tokens = List.filter (fn (t : CLex.token) => #kind t <> CLex.Newline) (CLex.scan {file = #file where', text = text})
          val () = if null tokens then raise Error (where', "the condition is empty") else ()
          val v = CConst.evaluate {width = width, lookup = fn _ => SOME {integer = IntInf.fromInt 0, unsigned = false}, tokens = tokens}
        in #integer v <> IntInf.fromInt 0 end
        handle CLex.Error (_, m) => raise Error (where', m)
             | CConst.Error (_, m) => raise Error (where', m)

      (* ---- Files ---- *)

      val () = List.app (fn (head, body) => define (parseDefine ({file = "<predefined>", line = 1, column = 1}, head ^ " " ^ body)))
                        predefined

      (* the lines of a file, each with its place, in order *)
      fun file depth {file = path, text} : (string * location) list =
        let
          val rd = reader ()
          val ls = Vector.fromList (String.fields (fn c => c = #"\n") text)
          val final = String.isSuffix "\n" text
          val count = Vector.length ls - (if final then 1 else 0)
          fun physical i = Vector.sub (ls, i)
          val origin = ref (path, 0)
          fun place i = let val (f, delta) = !origin in {file = f, line = i + 1 + delta, column = 1} end
          fun at i = {file = path, line = i + 1, column = 1}
          (* conditionals: whether the enclosing is active, whether a group
             was taken, whether this one is, whether #else was seen *)
          val stack = ref ([] : {parent : bool, taken : bool, active : bool, otherwise : bool} list)
          fun active () = case !stack of [] => true | c :: _ => #active c
          fun push (where', test) =
            let val parent = active ()
                val value = parent andalso test ()
            in stack := {parent = parent, taken = value, active = value, otherwise = false} :: !stack end
          fun branch (where', what, test, isElse) =
            case !stack of
              [] => raise Error (where', "#" ^ what ^ " without #if")
            | c :: rest =>
                if #otherwise c then raise Error (where', "#" ^ what ^ " after #else")
                else
                  let val value = #parent c andalso not (#taken c) andalso test ()
                  in stack := {parent = #parent c, taken = #taken c orelse value, active = value, otherwise = isElse} :: rest end
          (* a directive's lines from i: its text, continuations joined and
             comments dropped, and the index after its last line *)
          fun directive i =
            let
              fun strip l = if String.isSuffix "\r" l then String.substring (l, 0, size l - 1) else l
              fun join (i, acc) =
                let val l = strip (physical i)
                in if String.isSuffix "\\" l andalso i + 1 < count then join (i + 1, String.substring (l, 0, size l - 1) :: acc)
                   else (String.concat (rev (l :: acc)), i + 1) end
              val (joined, next) = join (i, [])
              fun clean (text, open', next, acc) =
                let val (t, open') = uncomment (text, open')
                in if open' andalso next < count then clean (strip (physical next), true, next + 1, t :: acc)
                   else (String.concat (rev (t :: acc)), next) end
            in clean (joined, false, next, []) end
          fun name (s : string) =
            let val i = skip blank s 1
                val e = if i < size s andalso Ascii.isDigit (String.sub (s, i)) then skip Ascii.isDigit s i else skip cContinues s i
            in (String.substring (s, i, e - i), String.extract (s, e, NONE)) end
          fun firstName (where', rest) =
            let val i = skip blank rest 0
                val e = skip cContinues rest i
            in if e > i andalso cStart (String.sub (rest, i)) then String.substring (rest, i, e - i)
               else raise Error (where', "a macro's name is wanted") end
          (* `#line N "F"`: the line after the directive, at index `next`,
             is line N of F *)
          fun lineMarker (where', next, rest) =
            let val s = trim rest
                val e = skip Ascii.isDigit s 0
            in
              if e = 0 then ()
              else
                let val n =
                      (case Int.fromString (String.substring (s, 0, e)) of
                         SOME v => v
                       | NONE => raise Error (where', "invalid line number in #line"))
                      handle Overflow => raise Error (where', "line number out of range in #line")
                    val r = trim (String.extract (s, e, NONE))
                    val f =
                      if String.isPrefix "\"" r then
                        (case closedQuoted (r, 0) of
                           SOME q => String.substring (r, 1, q - 2)
                         | NONE => raise Error (where', "unterminated file name in #line"))
                      else #1 (!origin)
                in origin := (f, n - (next + 1)) end
            end
          fun includeOf (where', rest) =
            let
              val s = trim rest
              fun literal s =
                if String.isPrefix "\"" s then
                  (case closedQuoted (s, 0) of
                     SOME e => SOME (String.substring (s, 1, e - 2), false)
                   | NONE => NONE)
                else if String.isPrefix "<" s then
                  (case CharVector.findi (fn (_, c) => c = #">") s of
                     SOME (e, _) => SOME (String.substring (s, 1, e - 1), true)
                   | NONE => NONE)
                else NONE
            in
              case literal s of
                SOME x => x
              | NONE =>
                  case literal (trim (expand {mk = cReader, cond = false, where' = where', more = fn () => NONE} (chunks cReader [] s))) of
                    SOME x => x
                  | NONE => raise Error (where', "#include wants \"FILE\" or <FILE>")
            end
          fun blanks (i, next) = List.tabulate (next - i, fn k => ("", place (i + k)))
          fun go (i, acc) =
            if i >= count then
              (if null (!stack) then List.concat (rev acc)
               else raise Error (at (count - 1), "an #if is not closed by #endif"))
            else
              let val l = physical i
              in
                if size l > 0 andalso String.sub (l, 0) = #"#" then
                  let
                    val (text, next) = directive i
                    val where' = at i
                    val (d, rest) = name text
                    val on = active ()
                    val conditional = member d ["if", "ifdef", "ifndef", "elif", "else", "endif"]
                    val empty = blanks (i, next)
                  in
                    if conditional then
                      (case d of
                         "if" => push (where', fn () => condition (where', rest))
                       | "ifdef" => push (where', fn () => isSome (find (firstName (where', rest))))
                       | "ifndef" => push (where', fn () => not (isSome (find (firstName (where', rest)))))
                       | "elif" => branch (where', d, fn () => condition (where', rest), false)
                       | "else" => branch (where', d, fn () => true, true)
                       | _ => (case !stack of
                                 [] => raise Error (where', "#endif without #if")
                               | _ :: tail => stack := tail);
                       go (next, empty :: acc))
                    else if not on then go (next, empty :: acc)
                    else if d = "" andalso trim rest = "" then go (next, empty :: acc)
                    else if d = "define" then (define (parseDefine (where', rest)); go (next, empty :: acc))
                    else if d = "undef" then (undef (firstName (where', rest)); go (next, empty :: acc))
                    else if d = "line" orelse (d <> "" andalso Ascii.isDigit (String.sub (d, 0))) then
                      (lineMarker (where', next, if d = "line" then rest else d ^ rest); go (next, empty :: acc))
                    else if d = "error" then raise Error (where', "#error" ^ rest)
                    else if d = "warning" then (warnings := (where', trim rest) :: !warnings; go (next, empty :: acc))
                    else if d = "pragma" then go (next, empty :: acc)
                    else if d = "include" then
                      let val (n, system) = includeOf (where', rest)
                      in
                        if depth >= maxDepth then raise Error (where', "includes nested more than " ^ Int.toString maxDepth ^ " deep")
                        else case resolve {from = path, name = n, system = system} of
                               SOME src => go (next, file (depth + 1) src :: empty :: acc)
                             | NONE => raise Error (where', "#include " ^ (if system then "<" ^ n ^ ">" else "\"" ^ n ^ "\"")
                                                            ^ ": not found, or not to be read")
                      end
                    else go (i + 1, [(l, place i)] :: acc)
                  end
                else if not (active ()) then go (i + 1, [("", place i)] :: acc)
                else
                  let
                    val consumed = ref (i + 1)
                    fun more () =
                      let val j = !consumed
                      in
                        if j < count andalso not (size (physical j) > 0 andalso String.sub (physical j, 0) = #"#") then
                          (consumed := j + 1; SOME (List.map (fn p => {piece = p, hide = []}) (#pieces rd (physical j))))
                        else NONE
                      end
                    val first = List.map (fn p => {piece = p, hide = []}) (#pieces rd l)
                    val out = expand {mk = reader, cond = false, where' = at i, more = more} first
                  in go (!consumed, ((out, place i) :: List.tl (blanks (i, !consumed))) :: acc) end
              end
        in go (0, []) end

      val ls = file 0 source
      val final = String.isSuffix "\n" (#text source)
    in
      {text = String.concatWith "\n" (List.map #1 ls) ^ (if final then "\n" else ""),
       lines = Vector.fromList (List.map #2 ls), warnings = rev (!warnings),
       macros = StringSet.toList (!macroNames)}
    end

  fun confined root =
    let
      fun within (r, f) =
        let val relative = OS.Path.mkRelative {path = f, relativeTo = r}
            val {isAbs, arcs, ...} = OS.Path.fromString relative
        in not isAbs andalso (case arcs of first :: _ => first <> OS.Path.parentArc | [] => false) end
        handle OS.Path.Path => false
      fun read f = {file = f, text = Byte.bytesToString (FileIo.readBytes f)}
    in
      fn {from, name, system} =>
        if system orelse name = "" orelse OS.Path.isAbsolute name then NONE
        else
          let val dir = OS.Path.dir from
              val candidate = if dir = "" then name else OS.Path.concat (dir, name)
              val r = OS.FileSys.fullPath root
              val f = OS.FileSys.fullPath candidate
          in if within (r, f) andalso not (OS.FileSys.isDir f) then SOME (read f) else NONE end
          handle OS.SysErr _ => NONE | OS.Path.Path => NONE | IO.Io _ => NONE
    end
end
