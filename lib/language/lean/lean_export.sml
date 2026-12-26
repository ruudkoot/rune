(* The reader of exports.

   Nearly all lines of an export are terms, written by one program in one way.
   `quick` reads those from the text, and holds each character to what that
   program writes. Where it finds anything else it leaves the line alone, and
   the line goes to `entry`, which knows every kind of line in any order of its
   members and says what is wrong. So `quick` judges nothing: a line that it
   takes means the same to `entry`, which the tests hold it to.

   Implements: LEAN_EXPORT *)
structure LeanExport :> LEAN_EXPORT =
struct
  structure J = JsonLines
  structure D = LeanDecl

  fun recognise start =
    let val rest = Substring.dropl Char.isSpace (Substring.full start)
    in Substring.isPrefix "{" rest
    end

  type tables = {terms : TermStore.store, names : Names.names, levels : LeanLevel.levels}

  fun tables () =
    {terms = TermStore.new {shared = false}, names = Names.new (), levels = LeanLevel.new ()}

  type origin =
    {exporter : string, exporterVersion : string, lean : string, githash : string, format : string}

  (* The terms of the file have the numbers of the store after a shift, which
     is another one after its reader has made terms of its own. A run is terms
     with one shift, the first of which has the number `first` in the file. *)
  type run = {first : int, shift : int}

  type export =
    {tables : tables,
     file : J.lines,
     origin : origin,
     names : Names.name DynArray.t,          (* by the file's numbers *)
     levels : LeanLevel.level DynArray.t,
     terms : int ref,                        (* how many the file has given *)
     first : int ref, shift : int ref,       (* the last run *)
     earlier : run list ref,                 (* those before it, the last first *)
     at : int ref}                           (* the line *)

  fun origin ({origin, ...} : export) = origin
  fun line ({at, ...} : export) = !at

  fun counts ({names, levels, terms, ...} : export) =
    {names = DynArray.length names, levels = DynArray.length levels, terms = !terms}

  (* ---- What the file's numbers stand for ----

     Each raises Subscript where the file has given nothing of that number. *)

  fun term ({tables = {terms = store, ...}, terms, first, shift, earlier, ...} : export, i) =
    let
      fun older runs =
        case runs of
          {first, shift} :: rest => if i >= first then TermStore.nth (store, i + shift) else older rest
        | [] => raise Subscript
    in
      if i >= !terms then raise Subscript
      else if i >= !first then TermStore.nth (store, i + !shift)
      else older (!earlier)
    end

  fun name ({names, ...} : export, i) = DynArray.sub (names, i)
  fun level ({levels, ...} : export, i) = DynArray.sub (levels, i)

  (* The next term of the file is `t`, which was just made. *)
  fun made ({terms, shift, ...} : export, t) =
    let val n = !terms
    in
      if TermStore.number t = n + !shift then terms := n + 1
      else raise Fail "LeanExport: the store shares its terms"
    end

  (* Begins a run where others have made terms. *)
  fun look ({tables = {terms = store, ...}, terms, first, shift, earlier, ...} : export) =
    let val now = TermStore.size store - !terms
    in
      if now = !shift then ()
      else (earlier := {first = !first, shift = !shift} :: !earlier; first := !terms; shift := now)
    end

  (* ---- Lines as the exporter writes them ---- *)

  (* The line is another one than was thought. *)
  exception Other

  fun at (s, i, c : char) = if String.sub (s, i) = c then () else raise Other

  (* The end of `t`, which is at `i`. For a text of a dozen characters or more
     this costs less than to look at each. *)
  fun after (s, i, t) =
    let val n = size t
    in if i + n <= size s andalso String.substring (s, i, n) = t then i + n else raise Other
    end

  (* The number at `i`, and where it ends. *)
  fun digits (s, i, n) =
    let val c = String.sub (s, i)
    in
      if c <= #"9" andalso c >= #"0" then digits (s, i + 1, n * 10 + (Char.ord c - 48)) else (n, i)
    end

  fun number (s, i) =
    let val c = String.sub (s, i)
    in
      if c <= #"9" andalso c >= #"1" then digits (s, i + 1, Char.ord c - 48)
      else if c = #"0" then (0, i + 1)
      else raise Other
    end

  (* `}` and the end of the line, which ends at the result. *)
  fun ends (s, i) = (at (s, i, #"}"); at (s, i + 1, #"\n"); i + 2)

  (* The end of the characters from `i` on that stand for themselves. *)
  fun plain (s, i) =
    let val c = String.sub (s, i)
    in if c >= #" " andalso c < #"\127" andalso c <> #"\"" andalso c <> #"\\" then plain (s, i + 1) else i
    end

  (* {"binderInfo":"default","body":B,"name":X,"type":T}, of which X is looked
     at and not kept: B, T and the end. *)
  fun binder (e : export, s, i) =
    let
      val i = after (s, i, "{\"binderInfo\":\"")
      val i =
        case String.sub (s, i) of
          #"d" => after (s, i, "default\",\"body\":")
        | #"i" =>
            if String.sub (s, i + 1) = #"m" then after (s, i, "implicit\",\"body\":")
            else after (s, i, "instImplicit\",\"body\":")
        | _ => after (s, i, "strictImplicit\",\"body\":")
      val (b, i) = number (s, i)
      val (x, i) = number (s, after (s, i, ",\"name\":"))
      val (t, i) = number (s, after (s, i, ",\"type\":"))
    in
      at (s, i, #"}");
      ignore (name (e, x));
      (b, t, i + 1)
    end

  (* {"in":N,"str":{"pre":P,"str":"..."}} or {"in":N,"num":{"i":X,"pre":P}},
     from the comma on: the name and the end of the line. *)
  fun quickName (e as {tables = {names = table, ...}, ...} : export, s, i) =
    if String.sub (s, i + 2) = #"s" then
      let
        val (p, i) = number (s, after (s, i, ",\"str\":{\"pre\":"))
        val i = after (s, i, ",\"str\":\"")
        val j = plain (s, i)
        val () = (at (s, j, #"\""); at (s, j + 1, #"}"))
        val stop = ends (s, j + 2)
      in
        (Names.str (table, name (e, p), String.substring (s, i, j - i)), stop)
      end
    else
      let
        val (x, i) = number (s, after (s, i, ",\"num\":{\"i\":"))
        val (p, i) = number (s, after (s, i, ",\"pre\":"))
        val () = at (s, i, #"}")
        val stop = ends (s, i + 1)
      in
        (Names.num (table, name (e, p), IntInf.fromInt x), stop)
      end

  (* What `find` finds for each of the numbers at `i`, which end in `]`, and the
     end. *)
  fun several find (e : export, s, i) =
    let
      fun more (i, found) =
        let
          val (n, i) = number (s, i)
          val found = find (e, n) :: found
        in
          case String.sub (s, i) of
            #"," => more (i + 1, found)
          | #"]" => (rev found, i + 1)
          | _ => raise Other
        end
    in
      if String.sub (s, i) = #"]" then ([], i + 1) else more (i, [])
    end

  (* {"const":{"name":X,"us":[U,...]},"ie":N}, from X on: the constant, its
     levels and the end of its object. *)
  fun quickConst (e as {tables = {levels = table, ...}, ...} : export, s, i) =
    let
      val (x, i) = number (s, i)
      val (us, i) = several level (e, s, after (s, i, ",\"us\":["))
    in
      at (s, i, #"}");
      (name (e, x), LeanLevel.instance (table, Vector.fromList us), i + 1)
    end

  (* Reads lines for as long as it knows them, up to a theorem, which it
     gives. *)
  fun quick (e as {tables = {terms = store, ...}, file, names, terms, first, shift, at = place, ...} : export) =
    let
      val s = J.text file
      val first = !first
      val shift = !shift

      (* The term numbered `i`, where `n` were given. *)
      fun look (i, n) = if i >= first andalso i < n then TermStore.nth (store, i + shift) else term (e, i)

      (* That the number at `i` is `n`, and where it ends. *)
      fun follows (i, n) = let val (m, i) = number (s, i) in if m = n then i else raise Other end

      (* Takes the line that begins at `i`, and those after it. *)
      fun line i =
        (at (s, i, #"{");
         at (s, i + 1, #"\"");
         case String.sub (s, i + 2) of
           #"a" => app i
         | #"i" => if String.sub (s, i + 3) = #"e" then lamOrLet i else aName i
         | #"f" => pi i
         | #"c" => const i
         | #"t" => theorem i
         | _ => raise Other)

      (* The line that ends at `i` was read. It gave the term `t`. *)
      and next i = (J.next (file, i); line i)
      and gave (i, t) = (made (e, t); next i)

      (* {"app":{"arg":A,"fn":F},"ie":N} *)
      and app i =
        let
          val n = !terms
          val () = (at (s, i + 3, #"p"); at (s, i + 4, #"p"); at (s, i + 5, #"\""); at (s, i + 6, #":");
                    at (s, i + 7, #"{"); at (s, i + 8, #"\""); at (s, i + 9, #"a"); at (s, i + 10, #"r");
                    at (s, i + 11, #"g"); at (s, i + 12, #"\""); at (s, i + 13, #":"))
          val (a, i) = number (s, i + 14)
          val () = (at (s, i, #","); at (s, i + 1, #"\""); at (s, i + 2, #"f"); at (s, i + 3, #"n");
                    at (s, i + 4, #"\""); at (s, i + 5, #":"))
          val (f, i) = number (s, i + 6)
          val () = (at (s, i, #"}"); at (s, i + 1, #","); at (s, i + 2, #"\""); at (s, i + 3, #"i");
                    at (s, i + 4, #"e"); at (s, i + 5, #"\""); at (s, i + 6, #":"))
          val i = ends (s, follows (i + 7, n))
        in
          gave (i, TermStore.app (store, look (f, n), look (a, n)))
        end

      and lamOrLet i =
        let
          val n = !terms
          val i = follows (after (s, i, "{\"ie\":"), n)
        in
          if String.sub (s, i + 3) = #"a" then lam (i, n) else letIn (i, n)
        end

      (* {"ie":N,"lam":BINDER}, from the comma on *)
      and lam (i, n) =
        let
          val (b, t, i) = binder (e, s, after (s, i, ",\"lam\":"))
          val i = ends (s, i)
        in
          gave (i, TermStore.lam (store, 0, look (t, n), look (b, n)))
        end

      (* {"ie":N,"letE":{"body":B,"name":X,"nondep":false,"type":T,"value":V}},
         from the comma on *)
      and letIn (i, n) =
        let
          val (b, i) = number (s, after (s, i, ",\"letE\":{\"body\":"))
          val (x, i) = number (s, after (s, i, ",\"name\":"))
          val (t, i) = number (s, after (s, i, ",\"nondep\":false,\"type\":"))
          val (v, i) = number (s, after (s, i, ",\"value\":"))
          val () = at (s, i, #"}")
          val i = ends (s, i + 1)
        in
          ignore (name (e, x));
          gave (i, TermStore.letIn (store, 0, look (t, n), look (v, n), look (b, n)))
        end

      (* {"forallE":BINDER,"ie":N} *)
      and pi i =
        let
          val n = !terms
          val (b, t, i) = binder (e, s, after (s, i, "{\"forallE\":"))
          val i = ends (s, follows (after (s, i, ",\"ie\":"), n))
        in
          gave (i, TermStore.pi (store, 0, look (t, n), look (b, n)))
        end

      and const i =
        let
          val (x, us, i) = quickConst (e, s, after (s, i, "{\"const\":{\"name\":"))
          val i = ends (s, follows (after (s, i, ",\"ie\":"), !terms))
        in
          gave (i, TermStore.const (store, Names.number x, LeanLevel.instanceNumber us))
        end

      and aName i =
        let
          val i = follows (after (s, i, "{\"in\":"), DynArray.length names)
          val (x, i) = quickName (e, s, i)
        in
          DynArray.push (names, x);
          next i
        end

      (* {"thm":{"all":[X,...],"levelParams":[X,...],"name":X,"type":T,"value":V}} *)
      and theorem i =
        let
          val n = !terms
          val (all, i) = several name (e, s, after (s, i, "{\"thm\":{\"all\":["))
          val (params, i) = several name (e, s, after (s, i, ",\"levelParams\":["))
          val (x, i) = number (s, after (s, i, ",\"name\":"))
          val (t, i) = number (s, after (s, i, ",\"type\":"))
          val (v, i) = number (s, after (s, i, ",\"value\":"))
          val () = at (s, i, #"}")
          val i = ends (s, i + 1)
          val constant = {name = name (e, x), params = params, ty = look (t, n)}
          val value = look (v, n)
        in
          place := J.line file;
          J.next (file, i);
          SOME (LeanDecl.Theorem {constant = constant, value = value, all = all})
        end
    in
      (* What is wrong with the line, if anything is, is found and said when it
         is read again below. *)
      line (J.start file)
      handle Other => NONE
           | Subscript => NONE        (* a number that stands for nothing *)
           | Overflow => NONE
           | TermStore.Full => NONE
           | Size => NONE
    end

  (* ---- Every kind of line ---- *)

  fun reason ({at, ...} : export, words) = String.concat ("line " :: Int.toString (!at) :: ": " :: words)
  fun reject (e, why) = Verdict.reject (reason (e, why))
  fun decline (e, what) = Verdict.decline (reason (e, what))

  (* A name, a level or an expression, with its article. *)
  fun a sort = (if sort = "expression" then "an " else "a ") ^ sort

  fun has (members, name) = List.exists (fn (n, _) => n = name) members

  (* The members of an object that has all of `names` and no other. *)
  fun members (e, what, v, names) =
    case v of
      J.Object members =>
        (case List.find (fn n => not (has (members, n))) names of
           SOME n => reject (e, [what, " has no ", n])
         | NONE =>
             case List.find (fn (n, _) => not (List.exists (fn n' => n = n') names)) members of
               SOME (n, _) => decline (e, [what, " has a member that is not known: ", String.toString n])
             | NONE => members)
    | _ => reject (e, [what, " is not an object"])

  (* What the member `name` is, which there is. *)
  fun part (members, name) =
    case List.find (fn (n, _) => n = name) members of
      SOME (_, v) => v
    | NONE => raise Fail ("LeanExport: no member " ^ name)

  fun text (e, what, v) =
    case v of
      J.String s => s
    | _ => reject (e, [what, " is not a string"])

  fun truth (e, what, v) =
    case v of
      J.Bool b => b
    | _ => reject (e, [what, " is neither true nor false"])

  (* One of a few words. *)
  fun word (e, what, v, words) =
    let val s = text (e, what, v)
    in
      case List.find (fn (w, _) => w = s) words of
        SOME (_, x) => x
      | NONE => decline (e, [what, " is a word that is not known: ", String.toString s])
    end

  fun list (e, what, v) =
    case v of
      J.Array vs => vs
    | _ => reject (e, [what, " is not an array"])

  (* The digits of a natural number. *)
  fun natural (e, what, v) =
    let
      fun no () = reject (e, [what, " is not a natural number"])
    in
      case v of
        J.Number s => if CharVector.all Ascii.isDigit s then s else no ()
      | _ => no ()
    end

  (* What the digits stand for, if an int of 31 bits can hold it for sure. *)
  fun small s =
    if size s > 9 then NONE
    else SOME (CharVector.foldl (fn (c, n) => n * 10 + (Char.ord c - 48)) 0 s)

  (* How many of something, or which of them. *)
  fun count (e, what, v) =
    case small (natural (e, what, v)) of
      SOME n => n
    | NONE => Verdict.exhausted (reason (e, [what, " is 10^9 or more"]))

  (* What a number of the file refers to, which `look` finds. *)
  fun referred look (e : export, sort, v) =
    let
      val s = natural (e, "the number of " ^ a sort, v)
      fun no () = reject (e, ["there is no ", sort, " ", s, " before this line"])
    in
      case small s of
        SOME i => (look (e, i) handle Subscript => no ())
      | NONE => no ()
    end

  fun nameOf (e, v) = referred name (e, "name", v)
  fun levelOf (e, v) = referred level (e, "level", v)
  fun termOf (e, v) = referred term (e, "expression", v)

  fun namesOf (e, what, v) = map (fn v => nameOf (e, v)) (list (e, what, v))

  (* That an entry has the number after the last one of its sort. *)
  fun due (e, sort, v, n) =
    let val s = natural (e, "the number of " ^ a sort, v)
    in
      if small s = SOME n then ()
      else reject (e, [sort, " ", s, " is given where ", Int.toString n, " is due"])
    end

  (* What the exporter has no words for: a member that names a kind of thing. *)
  fun unknown (e, sort, kind) =
    if List.exists (fn k => k = kind)
         ["str", "num", "succ", "max", "imax", "param", "bvar", "sort", "const", "app", "lam",
          "forallE", "letE", "proj", "natVal", "strVal", "byteArrayVal", "mdata", "axiom", "def",
          "thm", "opaque", "quot", "inductive", "meta", "in", "il", "ie"]
    then reject (e, [a sort, " that is \"", kind, "\""])
    else decline (e, [a sort, " of a kind that is not known: ", String.toString kind])

  (* ---- Names, levels and terms ---- *)

  fun aName (e as {tables = {names, ...}, ...} : export, kind, v) =
    case kind of
      "str" =>
        let val m = members (e, "str", v, ["pre", "str"])
        in Names.str (names, nameOf (e, part (m, "pre")), text (e, "str", part (m, "str")))
        end
    | "num" =>
        let
          val m = members (e, "num", v, ["i", "pre"])
          val i = valOf (IntInf.fromString (natural (e, "i", part (m, "i"))))
        in Names.num (names, nameOf (e, part (m, "pre")), i)
        end
    | _ => unknown (e, "name", kind)

  fun aLevel (e as {tables = {levels, ...}, ...} : export, kind, v) =
    let
      fun two make =
        case map (fn v => levelOf (e, v)) (list (e, kind, v)) of
          [a, b] => make (levels, a, b)
        | _ => reject (e, [kind, " is not of two levels"])
    in
      case kind of
        "succ" => LeanLevel.succ (levels, levelOf (e, v))
      | "max" => two LeanLevel.max
      | "imax" => two LeanLevel.imax
      | "param" => LeanLevel.param (levels, nameOf (e, v))
      | _ => unknown (e, "level", kind)
    end

  (* The type and the body under the binder, whose name and manner count for
     nothing in a check. *)
  fun bound (e, kind, v) =
    let
      val m = members (e, kind, v, ["binderInfo", "body", "name", "type"])
      val () = word (e, "binderInfo", part (m, "binderInfo"),
                     [("default", ()), ("implicit", ()), ("strictImplicit", ()), ("instImplicit", ())])
    in
      ignore (nameOf (e, part (m, "name")));
      (termOf (e, part (m, "type")), termOf (e, part (m, "body")))
    end

  (* The bytes that pairs of hexadecimal digits stand for. *)
  fun bytes (e, s) =
    let
      fun digit i =
        case Ascii.hexVal (String.sub (s, i)) of
          SOME d => d
        | NONE => reject (e, ["byteArrayVal is not hexadecimal"])
    in
      if size s mod 2 = 0 then
        CharVector.tabulate (size s div 2, fn i => Char.chr (digit (2 * i) * 16 + digit (2 * i + 1)))
      else reject (e, ["byteArrayVal has half a byte"])
    end

  fun aTerm (e as {tables = {terms, levels, ...}, ...} : export, kind, v) =
    case kind of
      "bvar" => TermStore.var (terms, count (e, "bvar", v))
    | "sort" => TermStore.sort (terms, LeanLevel.number (levelOf (e, v)))
    | "const" =>
        let
          val m = members (e, "const", v, ["name", "us"])
          val us = map (fn v => levelOf (e, v)) (list (e, "us", part (m, "us")))
        in
          TermStore.const (terms, Names.number (nameOf (e, part (m, "name"))),
                           LeanLevel.instanceNumber (LeanLevel.instance (levels, Vector.fromList us)))
        end
    | "app" =>
        let val m = members (e, "app", v, ["arg", "fn"])
        in TermStore.app (terms, termOf (e, part (m, "fn")), termOf (e, part (m, "arg")))
        end
    | "lam" => let val (ty, body) = bound (e, "lam", v) in TermStore.lam (terms, 0, ty, body) end
    | "forallE" => let val (ty, body) = bound (e, "forallE", v) in TermStore.pi (terms, 0, ty, body) end
    | "letE" =>
        let
          val m = members (e, "letE", v, ["body", "name", "nondep", "type", "value"])
          fun sub name = termOf (e, part (m, name))
        in
          ignore (truth (e, "nondep", part (m, "nondep")));
          ignore (nameOf (e, part (m, "name")));
          TermStore.letIn (terms, 0, sub "type", sub "value", sub "body")
        end
    | "proj" =>
        let val m = members (e, "proj", v, ["idx", "struct", "typeName"])
        in
          TermStore.proj (terms, Names.number (nameOf (e, part (m, "typeName"))),
                          count (e, "idx", part (m, "idx")), termOf (e, part (m, "struct")))
        end
    | "natVal" =>
        let val s = text (e, "natVal", v)
        in
          if s <> "" andalso CharVector.all Ascii.isDigit s
          then TermStore.nat (terms, valOf (IntInf.fromString s))
          else reject (e, ["natVal is not a natural number"])
        end
    | "strVal" => TermStore.str (terms, text (e, "strVal", v))
    | "byteArrayVal" => TermStore.bytes (terms, bytes (e, text (e, "byteArrayVal", v)))
    | "mdata" =>
        let val m = members (e, "mdata", v, ["data", "expr"])
        in
          case part (m, "data") of
            J.Object _ => TermStore.copy (terms, termOf (e, part (m, "expr")))
          | _ => reject (e, ["data is not an object"])
        end
    | _ => unknown (e, "expression", kind)

  (* ---- Declarations ---- *)

  val common = ["name", "levelParams", "type"]

  fun constant (e, m) : D.constant =
    {name = nameOf (e, part (m, "name")), params = namesOf (e, "levelParams", part (m, "levelParams")),
     ty = termOf (e, part (m, "type"))}

  (* An object that declares a constant, with what its members are. *)
  fun declaring (e, what, v, others) =
    let val m = members (e, what, v, common @ others)
    in
      {constant = constant (e, m),
       value = fn name => termOf (e, part (m, name)),
       flag = fn name => truth (e, name, part (m, name)),
       count = fn name => count (e, name, part (m, name)),
       names = fn name => namesOf (e, name, part (m, name)),
       part = fn name => part (m, name)}
    end

  fun hint (e, v) =
    case v of
      J.String _ => word (e, "hints", v, [("opaque", D.Irreducible), ("abbrev", D.Abbreviation)])
    | _ =>
        let
          val m = members (e, "hints", v, ["regular"])
          val s = natural (e, "regular", part (m, "regular"))
          val n = valOf (IntInf.fromString s)
        in
          if n < 0x100000000 then D.Height (Word32.fromLargeInt n)
          else reject (e, ["regular is not a number of 32 bits"])
        end

  val flagNames = ["isImpredicative", "isK", "hasProjections", "hasEta", "hasLargeElim"]

  fun features flag =
    D.Features {impredicative = flag "isImpredicative", k = flag "isK",
                projections = flag "hasProjections", eta = flag "hasEta",
                largeElim = flag "hasLargeElim"}

  fun inductive (e as {origin = {format, ...}, ...} : export) v : D.inductive =
    let
      val old = format = "3.1.0"
      val {constant, count, names, flag, ...} =
        declaring (e, "a type", v,
                   ["numParams", "numIndices", "all", "ctors", "numNested", "isRec", "isUnsafe"]
                   @ (if old then ["isReflexive"] else flagNames))
    in
      {constant = constant, parameters = count "numParams", indices = count "numIndices",
       all = names "all", constructors = names "ctors", nested = count "numNested",
       recursive = flag "isRec", unsafe = flag "isUnsafe",
       flags = if old then D.Reflexive (flag "isReflexive") else features flag}
    end

  fun constructor e v : D.constructor =
    let
      val {constant, count, flag, part, ...} =
        declaring (e, "a constructor", v, ["induct", "cidx", "numParams", "numFields", "isUnsafe"])
    in
      {constant = constant, induct = nameOf (e, part "induct"), index = count "cidx",
       parameters = count "numParams", fields = count "numFields", unsafe = flag "isUnsafe"}
    end

  fun rule e v : D.rule =
    let val m = members (e, "a rule", v, ["ctor", "nfields", "rhs"])
    in
      {constructor = nameOf (e, part (m, "ctor")), fields = count (e, "nfields", part (m, "nfields")),
       value = termOf (e, part (m, "rhs"))}
    end

  fun recursor e v : D.recursor =
    let
      val {constant, count, names, flag, part, ...} =
        declaring (e, "a recursor", v,
                   ["all", "numParams", "numIndices", "numMotives", "numMinors", "rules", "k", "isUnsafe"])
    in
      {constant = constant, all = names "all", parameters = count "numParams",
       indices = count "numIndices", motives = count "numMotives", minors = count "numMinors",
       rules = map (rule e) (list (e, "rules", part "rules")), k = flag "k", unsafe = flag "isUnsafe"}
    end

  (* The declaration of a line, unless it is of another kind. *)
  fun declaration (e, kind, v) =
    case kind of
      "axiom" =>
        let val {constant, flag, ...} = declaring (e, "axiom", v, ["isUnsafe"])
        in SOME (D.Axiom {constant = constant, unsafe = flag "isUnsafe"})
        end
    | "def" =>
        let val {constant, value, names, part, ...} =
              declaring (e, "def", v, ["value", "hints", "safety", "all"])
        in
          SOME (D.Definition
                  {constant = constant, value = value "value", hint = hint (e, part "hints"),
                   safety = word (e, "safety", part "safety",
                                  [("safe", D.Safe), ("unsafe", D.Unsafe), ("partial", D.Partial)]),
                   all = names "all"})
        end
    | "thm" =>
        let val {constant, value, names, ...} = declaring (e, "thm", v, ["value", "all"])
        in SOME (D.Theorem {constant = constant, value = value "value", all = names "all"})
        end
    | "opaque" =>
        let val {constant, value, names, flag, ...} =
              declaring (e, "opaque", v, ["value", "isUnsafe", "all"])
        in
          SOME (D.Opaque {constant = constant, value = value "value", unsafe = flag "isUnsafe",
                          all = names "all"})
        end
    | "quot" =>
        let val {constant, part, ...} = declaring (e, "quot", v, ["kind"])
        in
          SOME (D.Quotient
                  {constant = constant,
                   quotient = word (e, "kind", part "kind",
                                    [("type", D.QuotType), ("ctor", D.QuotMk), ("lift", D.QuotLift),
                                     ("ind", D.QuotInd)])})
        end
    | "inductive" =>
        let
          val m = members (e, "inductive", v, ["types", "ctors", "recs"])
          fun all (name, one) = map (one e) (list (e, name, part (m, name)))
          val types = all ("types", inductive)
        in
          if List.null types then reject (e, ["an inductive block without a type"]) else ();
          SOME (D.Inductive {types = types, constructors = all ("ctors", constructor),
                             recursors = all ("recs", recursor)})
        end
    | _ => NONE

  (* ---- Lines ---- *)

  (* Takes the value of a line: a declaration, or NONE where it was a name, a
     level or a term. *)
  fun entry (e as {names, levels, terms, ...} : export, v) =
    let
      fun indexed (index, i, kind, v) =
        case index of
          "in" => (due (e, "name", i, DynArray.length names);
                   DynArray.push (names, aName (e, kind, v)))
        | "il" => (due (e, "level", i, DynArray.length levels);
                   DynArray.push (levels, aLevel (e, kind, v)))
        | _ => (due (e, "expression", i, !terms);
                made (e, aTerm (e, kind, v)))

      fun isIndex n = n = "in" orelse n = "il" orelse n = "ie"
    in
      case v of
        J.Object [(kind, v)] =>
          (case declaration (e, kind, v) of
             NONE => unknown (e, "line", kind)
           | some => some)
      | J.Object [(a, x), (b, y)] =>
          if isIndex a then (indexed (a, x, b, y); NONE)
          else if isIndex b then (indexed (b, y, a, x); NONE)
          else unknown (e, "line", a)
      | J.Object [] => reject (e, ["an empty object"])
      | J.Object ((a, _) :: _) => unknown (e, "line", a)
      | _ => reject (e, ["not an object"])
    end

  (* What goes wrong below the reader, as a verdict. *)
  fun guarded at f x =
    f x
    handle J.Error {line, column, why} =>
             Verdict.reject (String.concat ["line ", Int.toString line, ", column ",
                                            Int.toString column, ": ", why])
         | TermStore.Full =>
             Verdict.exhausted ("line " ^ Int.toString (!at) ^ ": the store of terms is full")
         | Size =>
             Verdict.exhausted ("line " ^ Int.toString (!at) ^ ": there is no room for what it holds")

  fun next (e as {file, at, ...} : export) =
    let
      fun go () =
        case quick e of
          NONE =>
            if J.more file then
              (at := J.line file;
               case entry (e, J.value file) of
                 NONE => go ()
               | some => some)
            else NONE
        | some => some
    in
      look e;
      guarded at go ()
    end

  (* ---- The first line ---- *)

  fun read (tables as {names, ...} : tables, chunks) =
    let
      val file = J.fromChunks chunks
      val at = ref 1

      fun export origin : export =
        {tables = tables, file = file, origin = origin,
         names = DynArray.fromList [Names.anonymous], levels = DynArray.fromList [LeanLevel.zero],
         terms = ref 0, first = ref 0, shift = ref 0, earlier = ref [], at = at}

      (* So that what is said of the first line has its number. *)
      val e = export {exporter = "", exporterVersion = "", lean = "", githash = "", format = ""}

      fun meta v =
        let
          val m = part (members (e, "the first line", v, ["meta"]), "meta")
          val m = members (e, "meta", m, ["exporter", "format", "lean"])
          fun sub (name, names) =
            let val m = members (e, name, part (m, name), names)
            in fn n => text (e, n, part (m, n))
            end
          val format = sub ("format", ["version"]) "version"
          val exporter = sub ("exporter", ["name", "version"])
          val lean = sub ("lean", ["githash", "version"])
        in
          if List.exists (fn f => f = format) Pins.leanExport then ()
          else decline (e, ["the format is ", String.toString format, ", and ",
                            String.concatWith " and " Pins.leanExport, " are read"]);
          export {exporter = exporter "name", exporterVersion = exporter "version",
                  lean = lean "version", githash = lean "githash", format = format}
        end

      fun first () =
        if J.more file then (at := J.line file; meta (J.value file))
        else Verdict.reject "the file is empty"
    in
      guarded at first ()
    end
end
