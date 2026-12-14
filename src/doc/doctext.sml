(* The language of doc comments (docs/plans/docgen.md, D3). Plain prose is
   always correct: a comment is paragraphs separated by blank lines; a
   paragraph indented by four or more is code; one whose lines start with "- "
   is a list; text between backquotes is code; a bare URL is a link. Nothing
   else is markup. A paragraph that starts with one of a closed set of
   keywords and a colon is reserved: it says something that can be checked
   (`Raises:`) or that the generator uses (`Implements:`). A law may be named:
   `Law (Associative):`. *)
structure DocText =
struct
  datatype inline =
      Text of string
    | Code of string              (* on one line: a line end in the source is a blank *)
    | Url of string

  datatype artifact_kind = DrawSvg

  fun artifactKindName (k : artifact_kind) : string =
    case k of
      DrawSvg => "draw-svg"

  datatype block =
      Para of inline list
    | CodeBlock of string
    | Bullets of inline list list
    | Reserved of {keyword : string, modifier : string option, body : inline list}
    | Artifact of {kind : artifact_kind, slug : string option, caption : inline list, code : string, span : Source.span}

  (* The reserved paragraphs. The notes are those that record how the library
     reads or departs from its specification (D5). *)
  val notes = ["Reading", "Erratum", "Deviation", "Implementation", "Limitation"]
  val keywords = ["Raises", "Example", "Counterexample", "Law", "Complexity", "See also", "Area", "Status", "Implements",
                  "Pinned by", "Figure"] @ notes
  val statuses = ["required", "optional", "extension"]

  fun isNote k = List.exists (fn n => n = k) notes

  fun isValidSlug (s : string) : bool =
    s <> "" andalso CharVector.all (fn c => (c >= #"a" andalso c <= #"z") orelse (c >= #"0" andalso c <= #"9") orelse c = #"-") s

  (* ---- inlines ---- *)
  fun oneLine (s : string) : string = String.concatWith " " (String.tokens Char.isSpace s)

  (* Code on one line: a line end, with the blanks around it, is one blank.
     The blanks inside a line stay, for they may stand in a string. *)
  fun codeLine (s : string) : string =
    let
      fun notNewline c = c <> #"\n"
      fun trim l = Substring.string (Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full l)))
    in
      String.concatWith " " (List.filter (fn l => l <> "") (List.map trim (String.fields (not o notNewline) s)))
    end

  (* Where a URL that begins at i ends: at white space, and before the
     punctuation that ends a sentence or closes a parenthesis around it. *)
  fun urlEnd (s : string, i : int) : int =
    let
      val n = String.size s
      fun go j = if j < n andalso not (Char.isSpace (String.sub (s, j))) then go (j + 1) else j
      fun back j = if j > i andalso Char.contains ".,;:)!?" (String.sub (s, j - 1)) then back (j - 1) else j
    in back (go i) end

  fun startsAt (s : string, i : int, prefix : string) : bool =
    i + String.size prefix <= String.size s andalso String.substring (s, i, String.size prefix) = prefix

  (* The text of a paragraph as inlines; `bad` is told of a backquote that
     has no partner. *)
  fun inlines (bad : string -> unit) (s : string) : inline list =
    let
      val n = String.size s
      fun text (a, b, acc) = if b > a then Text (String.substring (s, a, b - a)) :: acc else acc
      (* from: where the pending text began *)
      fun go (from, i, acc) =
        if i >= n then List.rev (text (from, n, acc))
        else if String.sub (s, i) = #"`" then
          let
            fun close j = if j >= n then NONE else if String.sub (s, j) = #"`" then SOME j else close (j + 1)
          in
            case close (i + 1) of
              SOME j => go (j + 1, j + 1, Code (codeLine (String.substring (s, i + 1, j - i - 1))) :: text (from, i, acc))
            | NONE => (bad "a backquote without a partner: code stands between two backquotes"; List.rev (text (from, n, acc)))
          end
        else if startsAt (s, i, "http://") orelse startsAt (s, i, "https://") then
          let val j = urlEnd (s, i)
          in go (j, j, Url (String.substring (s, i, j - i)) :: text (from, i, acc)) end
        else go (from, i + 1, acc)
    in
      go (0, 0, [])
    end

  (* ---- blocks ---- *)
  fun indentOf (l : string) : int =
    let fun go k = if k < String.size l andalso String.sub (l, k) = #" " then go (k + 1) else k
    in go 0 end

  (* The lines of a comment in paragraphs: runs of lines that are not blank. *)
  fun paragraphs (lines : string list) : string list list =
    let
      fun go ([], cur, acc) = List.rev (if List.null cur then acc else List.rev cur :: acc)
        | go (l :: rest, cur, acc) =
            if List.all Char.isSpace (String.explode l) then go (rest, [], if List.null cur then acc else List.rev cur :: acc)
            else go (rest, l :: cur, acc)
    in go (lines, [], []) end

  (* "Keyword:" or "Keyword (modifier):" at the start of a line, for a
     reserved keyword: the keyword, the modifier and the rest of the line. *)
  fun reservedHead (l : string) : (string * string option * string) option =
    let
      fun try k =
        if not (String.isPrefix k l) then NONE
        else
          let val rest = String.extract (l, String.size k, NONE)
          in
            if String.isPrefix ":" rest then SOME (k, NONE, String.extract (rest, 1, NONE))
            else if String.isPrefix " (" rest then
              (case String.fields (fn c => c = #")") (String.extract (rest, 2, NONE)) of
                 m :: after :: more =>
                   let val after = String.concatWith ")" (after :: more)
                   in if String.isPrefix ":" after then SOME (k, SOME m, String.extract (after, 1, NONE)) else NONE end
               | _ => NONE)
            else NONE
          end
      fun first [] = NONE
        | first (k :: ks) = (case try k of SOME r => SOME r | NONE => first ks)
    in
      first keywords
    end

  fun block (bad : string -> unit) (lines : string list) : block =
    let
      val inl = inlines bad
      val joined = String.concatWith "\n"
    in
      if List.all (fn l => indentOf l >= 4) lines then
        CodeBlock (joined (List.map (fn l => String.extract (l, 4, NONE)) lines))
      else if String.isPrefix "- " (List.hd lines) then
        let
          fun items ([], cur, acc) = List.rev (if List.null cur then acc else joined (List.rev cur) :: acc)
            | items (l :: rest, cur, acc) =
                if String.isPrefix "- " l then
                  items (rest, [String.extract (l, 2, NONE)], if List.null cur then acc else joined (List.rev cur) :: acc)
                else items (rest, String.extract (l, indentOf l, NONE) :: cur, acc)
        in Bullets (List.map inl (items (lines, [], []))) end
      else
        case reservedHead (List.hd lines) of
          SOME (k, m, rest) =>
            Reserved {keyword = k, modifier = m,
                      body = inl (joined (List.filter (fn l => l <> "") (String.extract (rest, indentOf rest, NONE) :: List.tl lines)))}
        | NONE => Para (inl (joined lines))
    end

  (* Code paragraphs that a blank line separates are one block. *)
  fun mergeCode (bs : block list) : block list =
    case bs of
      CodeBlock a :: CodeBlock b :: rest => mergeCode (CodeBlock (a ^ "\n\n" ^ b) :: rest)
    | b :: rest => b :: mergeCode rest
    | [] => []

  fun plain (body : inline list) : string =
    oneLine (String.concat (List.map (fn Text t => t | Code c => c | Url u => u) body))

  fun trim (s : string) : string =
    Substring.string (Substring.dropr Char.isSpace (Substring.dropl Char.isSpace (Substring.full s)))

  (* Remove inline Code spans from a Figure: inline-form body and tidy adjacent whitespace. *)
  fun stripInlineCode (is : inline list) : inline list =
    let
      fun trimLeft s = Substring.string (Substring.dropl Char.isSpace (Substring.full s))
      fun trimRight s = Substring.string (Substring.dropr Char.isSpace (Substring.full s))
      val without = List.filter (fn Code _ => false | _ => true) is
      fun collapse xs =
        case xs of
          [] => []
        | Text a :: Text b :: rest =>
            let
              val join =
                if a <> "" andalso b <> "" andalso Char.isSpace (String.sub (a, String.size a - 1))
                   andalso Char.isSpace (String.sub (b, 0))
                then a ^ trimLeft b
                else a ^ b
            in
              collapse (Text join :: rest)
            end
        | x :: rest => x :: collapse rest
      val collapsed = collapse without
      fun trimEnds [] = []
        | trimEnds [Text t] = let val t' = trim t in if t' = "" then [] else [Text t'] end
        | trimEnds (Text t :: rest) =
            let val t' = trimLeft t
            in if t' = "" then trimEnds rest else Text t' :: trimLast rest end
        | trimEnds (x :: rest) = x :: trimLast rest
      and trimLast [] = []
        | trimLast [Text t] = let val t' = trimRight t in if t' = "" then [] else [Text t'] end
        | trimLast (x :: rest) = x :: trimLast rest
    in
      trimEnds collapsed
    end

  (* Pair `Figure:` / `Figure (slug):` reserved paragraphs with an immediately
     following `CodeBlock` or a single inline `Code` span. *)
  fun pairArtifacts (span : Source.span) (bad : string -> unit) (bs : block list) : block list =
    case bs of
      [] => []
    | (b as Reserved {keyword = "Figure", modifier, body}) :: rest =>
        let
          val slugOk =
            case modifier of
              NONE => true
            | SOME s =>
                if isValidSlug s then true
                else (bad ("`Figure (" ^ s ^ "):` names a figure with other than lowercase letters, digits and hyphens"); false)
        in
          case rest of
            CodeBlock code :: rest' =>
              if plain body = "" then
                (bad "`Figure:` needs a non-empty caption";
                 b :: pairArtifacts span bad rest')
              else if trim code = "" then
                (bad "`Figure:` has an empty code block";
                 b :: pairArtifacts span bad rest')
              else
                (ignore slugOk;
                 Artifact {kind = DrawSvg, slug = modifier, caption = body, code = code, span = span}
                 :: pairArtifacts span bad rest')
          | _ =>
              let
                val codes = List.mapPartial (fn Code c => SOME c | _ => NONE) body
              in
                case codes of
                  [] =>
                    (bad (if plain body = ""
                          then "`Figure:` needs a caption and a code block or inline expression in backquotes"
                          else "`Figure:` needs an indented code block or an inline expression in backquotes");
                     b :: pairArtifacts span bad rest)
                | [expr] =>
                    let val caption = stripInlineCode body
                    in
                      if trim expr = "" then
                        (bad "`Figure:` has an empty inline expression";
                         b :: pairArtifacts span bad rest)
                      else if plain caption = "" then
                        (bad "`Figure:` needs a non-empty caption";
                         b :: pairArtifacts span bad rest)
                      else
                        (ignore slugOk;
                         Artifact {kind = DrawSvg, slug = modifier, caption = caption, code = expr, span = span}
                         :: pairArtifacts span bad rest)
                    end
                | _ =>
                    (bad "`Figure:` has multiple inline code spans; use an indented code block or a single inline expression";
                     b :: pairArtifacts span bad rest)
              end
        end
    | b :: rest => b :: pairArtifacts span bad rest

  fun parseAt (span : Source.span) (bad : string -> unit) (text : string) : block list =
    pairArtifacts span bad (mergeCode (List.map (block bad) (paragraphs (String.fields (fn c => c = #"\n") text))))

  fun parse (bad : string -> unit) (text : string) : block list =
    parseAt Source.noSpan bad text

  (* ---- what a reserved paragraph must look like ---- *)
  fun firstCode (body : inline list) : string option =
    case body of
      Code c :: _ => SOME c
    | Text t :: rest => if List.all Char.isSpace (String.explode t) then firstCode rest else NONE
    | _ => NONE

  (* The complaint about a reserved paragraph that is not well formed. *)
  fun malformed ({keyword, modifier, body} : {keyword : string, modifier : string option, body : inline list}) : string option =
    let
      val hasCode = List.exists (fn Code _ => true | _ => false) body
    in
      if isSome modifier andalso not (keyword = "Reading" andalso modifier = SOME "the suite differs")
         andalso keyword <> "Law" andalso keyword <> "Figure" then
        SOME ("`" ^ keyword ^ " (" ^ valOf modifier ^ "):` is not known: a modifier is a law's name, `Law (Associative):`, "
              ^ "or `Reading (the suite differs):`")
      else if keyword = "Law" andalso isSome modifier
              andalso not (CharVector.all (fn c => Char.isAlphaNum c orelse c = #"-" orelse c = #" ") (valOf modifier)) then
        SOME ("`Law (" ^ valOf modifier ^ "):` names a law with other than letters, digits, hyphens and blanks")
      else if keyword = "Figure" then
        (if isSome modifier andalso not (isValidSlug (valOf modifier)) then
           SOME ("`Figure (" ^ valOf modifier ^ "):` names a figure with other than lowercase letters, digits and hyphens")
         else if plain body = "" then
           SOME "`Figure:` needs a non-empty caption"
         else if List.length (List.mapPartial (fn Code c => SOME c | _ => NONE) body) > 1 then
           SOME "`Figure:` has multiple inline code spans; use an indented code block or a single inline expression"
         else
           SOME "`Figure:` needs an indented code block or an inline expression in backquotes")
      else if isNote keyword then
        (if isSome (firstCode body) then NONE
         else SOME ("`" ^ keyword ^ ":` begins with the note's id in backquotes, as in `" ^ keyword ^ ": `Char.fromString/unescaped-double-quote`. ...`"))
      else
        case keyword of
          "Raises" => if isSome (firstCode body) then NONE
                      else SOME "`Raises:` begins with the exception in backquotes, then says when"
        | "See also" => if hasCode then NONE else SOME "`See also:` names what to see in backquotes"
        | "Pinned by" => if hasCode then NONE else SOME "`Pinned by:` lists labels of checks in backquotes"
        | "Status" => if List.exists (fn s => s = plain body) statuses then NONE
                      else SOME "`Status:` is one of required, optional and extension"
        | _ => if plain body = "" then SOME ("`" ^ keyword ^ ":` says nothing") else NONE
    end

  (* ---- the text form, for DocIR.dump ---- *)
  fun inlineText (i : inline) : string =
    case i of Text t => t | Code c => "`" ^ c ^ "`" | Url u => "<" ^ u ^ ">"

  fun inlinesText (is : inline list) : string = String.concat (List.map inlineText is)
end

(* The grammar of a `Law:` paragraph (docs/plans/quickcheck.md, D7): what
   each piece of code in it is. See DocLaws. *)
structure DocLawGrammar =
struct
  structure T = DocText

  fun words (t : string) : string list = String.tokens (fn c => Char.isSpace c orelse c = #"," orelse c = #":") t
  fun lastWord (t : string) : string option = case List.rev (words t) of w :: _ => SOME w | [] => NONE
  (* the words of t begin with those of prefix, however the lines break *)
  fun startsWith (t : string, prefix : string) : bool =
    String.isPrefix (String.concatWith " " (String.tokens Char.isSpace prefix))
                    (String.concatWith " " (String.tokens Char.isSpace t))

  datatype role = Law | Condition | Domain of string | Pure | Prose

  (* The role of every piece of code of a paragraph, in order. *)
  fun roles (body : T.inline list) : (string * role) list =
    let
      fun textBefore (T.Text t :: _) = t
        | textBefore _ = ""
      fun noEffects t = startsWith (t, "has no effects") orelse startsWith (t, "have no effects")
      (* seen: what came before, nearest first; last: the role of the last
         piece that was not prose *)
      fun go ([], _, _) = []
        | go (T.Code c :: rest, seen, last) =
            let
              val w = lastWord (textBefore seen)
              val next = case rest of T.Text t :: _ => t | _ => ""
              (* "when `f` and `g` have no effects" *)
              val andThenPure = startsWith (next, "and")
                                andalso (case rest of _ :: T.Code _ :: T.Text t :: _ => noEffects t | _ => false)
              val role =
                case last of
                  NONE => Law
                | SOME r =>
                    if w = SOME "for" orelse w = SOME "when" then
                      if startsWith (next, "from") then
                        (case rest of _ :: T.Code g :: _ => Domain g | _ => Condition)
                      else if noEffects next orelse andThenPure then Pure
                      else Condition
                    else if w = SOME "and" andalso startsWith (next, "from") then
                      (case rest of _ :: T.Code g :: _ => Domain g | _ => Condition)
                    else if w = SOME "and" then
                      (case r of Law => Law | Condition => Condition | Pure => Pure | _ => Prose)
                    else Prose
              val rest = case role of Domain _ => (case rest of t :: _ :: more => t :: more | _ => rest) | _ => rest
              (* a domain is a condition on its variable: "and" after it goes on with conditions *)
              val last = case role of Prose => last | Domain _ => SOME Condition | r => SOME r
            in
              (c, role) :: go (rest, T.Code c :: seen, last)
            end
        | go (x :: rest, seen, last) = go (rest, x :: seen, last)
    in
      go (body, [], NONE)
    end

  (* The laws of a paragraph, and its conditions, domains and pure functions. *)
  fun parts (body : T.inline list) : {laws : string list, conditions : string list,
                                      domains : (string * string) list, pure : string list} =
    let val rs = roles body
    in
      {laws = List.mapPartial (fn (c, Law) => SOME c | _ => NONE) rs,
       conditions = List.mapPartial (fn (c, Condition) => SOME c | _ => NONE) rs,
       domains = List.mapPartial (fn (x, Domain g) => SOME (x, g) | _ => NONE) rs,
       pure = List.mapPartial (fn (f, Pure) => SOME f | _ => NONE) rs}
    end
end
