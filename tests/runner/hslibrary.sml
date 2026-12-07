(* rhc's library, share/rhc/haskell98 (the haskell98 roadmap's M17, M18;
   D36, D37, D38): what it is held to while no compiler runs it. Each job
   prints a line FAIL for what it finds.

   - hs/library/overlay: each module's tokens against the Report's as
     printed (pristine/), by module: every line where they differ is in
     an entry of overlay.tsv marked applied, every file the Report has no
     text of is an entry's `new:` (here or in the runtime layer both
     libraries take, share/rhc/runtime), and overlay.tsv is well formed. The
     tokens are compared a line at a time, white space and comments
     dropped, as DocChecks.signatures compares the Basis's signatures with
     their transcription.
   - hs/library/pristine: pristine/ is what its MANIFEST.tsv says, byte for
     byte, by SHA-256.
   - hs/library/report: the names of the Report's 20 modules, by
     `bin/rhc --dump-names`, are E16's table of the Report (663 export
     pairs, 35 fixities, 164 instances: tests/hs/library/report.names),
     changed exactly by the lines tests/hs/library/overlay.names gives, each
     with the entry of overlay.tsv it is of.
   - hs/library/compile: the 20 modules compile (M18): bin/rhc --whole
     compiles tests/hs/library/All20.hs, which uses a name of each, and
     the VM runs it to All20.expected and the status 3 of its exitWith.
   - hs/library/exitzero: exitWith (ExitFailure 0) is an IOError
     isIllegalOperation holds of (ov.system.exitzero, ruling 57): on
     Core's interpreter and on the VM, ExitZeroCaught catches it and goes
     on, status 0; ExitZeroUncaught ends with status 1, its output written.
   - hs/library/devicefull: on a full device (/dev/full) hFlush, hClose,
     writeFile, appendFile and an unbuffered hPutStr raise isFullError
     (ruling 62), on Core's interpreter and on the VM (DeviceFull.hs).
   - hs/library/bottomwrite: a string with a bottom in it, written by
     writeFile, appendFile or hPutStr under each buffering mode, leaves
     exactly the characters before the bottom in the file, on Core's
     interpreter and on the VM (BottomWrite.hs).
   - hs/library/unresolved: a library that does not compile, a module of
     it missing or a name of it unbound, stops a check and a compile,
     status 1, naming the library, its directories and the module
     (Unresolved.hs, against a copy of share/rhc; the haskell2010
     roadmap's M12c).

   rhc's library of Haskell 2010, share/rhc/haskell2010 (the haskell2010
   roadmap's M12, M13 and M14; D23, D24, D38), the same way:

   - hs2010/library/overlay: as hs/library/overlay, each module against
     the Report's code as printed, the hierarchy's directories (Data/Array.hs)
     included; a module the Report prints no code for has a row of
     provenance.tsv instead, whose rows are well formed and name modules of
     the directory; and each correction a ground of overlay.tsv names is a
     row of corrections.tsv, each one applied there an applied entry.
   - hs2010/library/pristine: as hs/library/pristine, pristine/ is what
     its MANIFEST.tsv says, byte for byte, by SHA-256.

   and what a 2010 program reads of it (bin/rhc --language=haskell2010):

   - hs2010/library/exports: the exports of the Prelude and the sixteen
     modules a program may import, by `bin/rhc --dump-names` of
     tests/hs2010/library/All2010.hs, are T10's
     (tests/hs2010/library/exports.tsv, 650 pairs), but those a row marks
     with a later milestone's name, which are not exported yet.
   - hs2010/library/compile: All2010, which uses a name of each module,
     on Core's interpreter and on the VM, prints All2010.expected and ends
     with the status 3 of its exitWith.
   - hs2010/library/chars: Data.Char's predicates over every code point
     against their definitions over generalCategory, isSpace against
     Unicode's White_Space (D26), and toTitle against toUpper, on the VM
     (CharPredicates.hs).
   - hs2010/library/ix: Ix at a 15-tuple (IxTuple15.hs).
   - hs2010/library/hidden: PreludeList, PreludeText and PreludeIO cannot
     be imported.
   - hs2010/library/hello: G1's check (Hello.hs, a pattern guard): on
     Core's interpreter with the library's units taken from the snapshot,
     compiled at RUNE_LINT=2 on bin/runevm and bin/runevm-stack, and refused
     by 98 at the guard's `<-`; pending until the roadmap's M6 and M8.

   The programs of compile, chars and ix are read by the driver in units
   with no store, as a program of 2010 reads its library until the
   snapshot holds it. *)
structure HsLibrary =
struct
  open Sh

  fun fail s = say ("FAIL " ^ s ^ "\n")

  (* a library of rhc's: where it is, the name its jobs print, and whether
     its modules without the Report's text are named by provenance.tsv and
     its overlay's grounds by corrections.tsv (2010's) or neither (98's,
     whose files of rhc's own are an entry's `new:`); and the runtime layer
     both take (the haskell2010 roadmap's D25), where an entry's `new:`
     file is when it is not in the library's own directory *)
  type library = {share : string, name : string, records : bool, layer : string}

  val haskell98 : library =
    {share = "share/rhc/haskell98", name = "hs/library", records = false, layer = "share/rhc/runtime"}
  val haskell2010 : library =
    {share = "share/rhc/haskell2010", name = "hs2010/library", records = true, layer = "share/rhc/runtime"}

  (* the lines of a text, the empty ones too, so that a line's number is
     its place *)
  fun allLines s = String.fields (fn c => c = #"\n") s

  fun isPrefixAt (s, i, p) = i + size p <= size s andalso String.substring (s, i, size p) = p

  (* ---- tokens: what the Report's lexical syntax makes of a text, close
     enough that two texts with the same tokens have them and two that
     differ in code do not: white space and comments dropped, a string
     with its gaps taken out ---- *)

  fun isSymbol c = Char.contains "!#$%&*+./<=>?@\\^|-~:" c
  fun isIdChar c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'"

  (* `tokens text` is each token of the text, with the number of its line *)
  fun tokens (text : string) : (string * int) list =
    let
      val n = size text
      fun at i = if i < n then String.sub (text, i) else #"\000"
      fun go (i, line, acc) =
        if i >= n then List.rev acc
        else
          let val c = at i
          in
            if c = #"\n" then go (i + 1, line + 1, acc)
            else if Char.isSpace c then go (i + 1, line, acc)
            else if isPrefixAt (text, i, "--") then
              let
                fun dashes j = if at j = #"-" then dashes (j + 1) else j
                val j = dashes i
              in
                if isSymbol (at j) then symbol (i, line, acc)
                else
                  let fun eol k = if k >= n orelse at k = #"\n" then k else eol (k + 1)
                  in go (eol j, line, acc) end
              end
            else if isPrefixAt (text, i, "{-") then
              let
                fun block (k, depth, line) =
                  if k >= n then (k, line)
                  else if isPrefixAt (text, k, "-}") then (if depth = 1 then (k + 2, line) else block (k + 2, depth - 1, line))
                  else if isPrefixAt (text, k, "{-") then block (k + 2, depth + 1, line)
                  else block (k + 1, depth, if at k = #"\n" then line + 1 else line)
                val (k, line') = block (i + 2, 1, line)
              in
                go (k, line', acc)
              end
            else if c = #"\"" then
              let
                (* the string's characters, a gap taken out *)
                fun str (k, line', chars) =
                  if k >= n then (k, line', chars)
                  else if at k = #"\"" then (k + 1, line', chars)
                  else if at k = #"\\" andalso Char.isSpace (at (k + 1)) then
                    let fun gap (j, l) = if at j = #"\\" orelse j >= n then (j + 1, l)
                                         else gap (j + 1, if at j = #"\n" then l + 1 else l)
                        val (j, l) = gap (k + 1, line')
                    in str (j, l, chars) end
                  else if at k = #"\\" then str (k + 2, line', at (k + 1) :: at k :: chars)
                  else str (k + 1, line', at k :: chars)
                val (k, line', chars) = str (i + 1, line, [])
              in
                go (k, line', ("\"" ^ String.implode (List.rev chars) ^ "\"", line) :: acc)
              end
            else if c = #"'" then
              let
                fun chr (k, chars) =
                  if k >= n orelse at k = #"\n" then (k, chars)
                  else if at k = #"'" then (k + 1, chars)
                  else if at k = #"\\" then chr (k + 2, at (k + 1) :: at k :: chars)
                  else chr (k + 1, at k :: chars)
                val (k, chars) = chr (i + 1, [])
              in
                go (k, line, ("'" ^ String.implode (List.rev chars) ^ "'", line) :: acc)
              end
            else if Char.isAlpha c orelse c = #"_" then
              let fun id k = if isIdChar (at k) then id (k + 1) else k
                  val k = id i
              in go (k, line, (String.substring (text, i, k - i), line) :: acc) end
            else if Char.isDigit c then
              let
                fun digits k = if Char.isHexDigit (at k) orelse at k = #"x" orelse at k = #"o"
                                  orelse at k = #"X" orelse at k = #"O" then digits (k + 1) else k
                val k = digits i
                val k = if at k = #"." andalso Char.isDigit (at (k + 1)) then digits (k + 1) else k
                val k = if (at k = #"e" orelse at k = #"E")
                           andalso (Char.isDigit (at (k + 1)) orelse
                                    ((at (k + 1) = #"+" orelse at (k + 1) = #"-") andalso Char.isDigit (at (k + 2))))
                        then digits (k + 2) else k
              in
                go (k, line, (String.substring (text, i, k - i), line) :: acc)
              end
            else if isSymbol c then symbol (i, line, acc)
            else go (i + 1, line, (str c, line) :: acc)
          end
      and symbol (i, line, acc) =
        let fun sym k = if isSymbol (at k) then sym (k + 1) else k
            val k = sym i
        in go (k, line, (String.substring (text, i, k - i), line) :: acc) end
    in
      go (0, 1, [])
    end

  (* the tokens of a text, a line's together: the lines that have any, each
     as its file, its number and its tokens *)
  fun tokenLines (file, text) : (string * int * string) list =
    let
      fun group ([], acc) = List.rev acc
        | group ((t, l) :: rest, (f, l', ts) :: acc) =
            if l = l' then group (rest, (f, l, ts ^ " " ^ t) :: acc) else group (rest, (file, l, t) :: (f, l', ts) :: acc)
        | group ((t, l) :: rest, []) = group (rest, [(file, l, t)])
    in
      group (tokens text, [])
    end

  (* ---- overlay.tsv ---- *)

  type entry = {id : string, lines : string, kind : string, ground : string, status : string}

  val kinds = ["erratum", "reading", "unresolved", "builtin", "elided", "primitive", "instances", "representation",
               "option", "nochange"]
  val statuses = ["applied", "listed", "open", "none"]

  fun entries (lib : library) : entry list =
    let
      val job = #name lib ^ "/overlay: "
      val rows = List.filter (fn l => not (String.isPrefix "#" l)) (lines (read (fromRoot (#share lib ^ "/overlay.tsv"))))
    in
      case rows of
        [] => (fail (job ^ "overlay.tsv has no rows"); [])
      | header :: body =>
          List.mapPartial
            (fn row =>
               case String.fields (fn c => c = #"\t") row of
                 [id, _, _, ls, kind, ground, status, _] =>
                   (if List.exists (fn k => k = kind) kinds then () else fail (job ^ id ^ ": kind " ^ kind);
                    if List.exists (fn s => s = status) statuses then () else fail (job ^ id ^ ": status " ^ status);
                    SOME {id = id, lines = ls, kind = kind, ground = ground, status = status})
               | fs => (fail (job ^ "a row of " ^ Int.toString (length fs) ^ " columns, not 8: " ^ row); NONE))
            body
    end

  fun splitOn sep s =
    let
      fun go (i, start, acc) =
        if i + size sep > size s then List.rev (String.extract (s, start, NONE) :: acc)
        else if String.substring (s, i, size sep) = sep then go (i + size sep, i + size sep, String.substring (s, start, i - start) :: acc)
        else go (i + 1, start, acc)
    in
      go (0, 0, [])
    end

  (* what an entry's column lines names: lines of files of pristine/, and
     files of rhc's own (`new:`) *)
  fun places (job : string) (e : entry) : ((string * int) list * string list) =
    List.foldl
      (fn (part, (ls, news)) =>
         if String.isPrefix "new:" part then (ls, String.extract (part, 4, NONE) :: news)
         else
           case splitOn ":" part of
             [file, ranges] =>
               (List.concat
                  (List.map (fn r =>
                               case List.mapPartial Int.fromString (splitOn "-" r) of
                                 [a] => [(file, a)]
                               | [a, b] => List.tabulate (b - a + 1, fn k => (file, a + k))
                               | _ => (fail (job ^ #id e ^ ": a range " ^ r); []))
                     (splitOn "," ranges)) @ ls, news)
           | _ => (fail (job ^ #id e ^ ": lines " ^ part); (ls, news)))
      ([], []) (if #lines e = "" then [] else splitOn "; " (#lines e))

  (* ---- the longest common subsequence of two lists of token lines ---- *)

  (* the pairs (i, j) of the lines in common, in order *)
  fun common (a : string vector, b : string vector) : (int * int) list =
    let
      val (n, m) = (Vector.length a, Vector.length b)
      val t = Array.array ((n + 1) * (m + 1), 0)
      fun get (i, j) = Array.sub (t, i * (m + 1) + j)
      fun fill i =
        if i < 0 then ()
        else
          let
            fun row j =
              if j < 0 then ()
              else
                (Array.update (t, i * (m + 1) + j,
                               if Vector.sub (a, i) = Vector.sub (b, j) then get (i + 1, j + 1) + 1
                               else Int.max (get (i + 1, j), get (i, j + 1)));
                 row (j - 1))
          in
            row (m - 1); fill (i - 1)
          end
      val () = fill (n - 1)
      fun walk (i, j, acc) =
        if i >= n orelse j >= m then List.rev acc
        else if Vector.sub (a, i) = Vector.sub (b, j) then walk (i + 1, j + 1, (i, j) :: acc)
        else if get (i + 1, j) >= get (i, j + 1) then walk (i + 1, j, acc)
        else walk (i, j + 1, acc)
    in
      walk (0, 0, [])
    end

  (* the lines of the base that a text changes, by place, and, for a line
     the text adds, the base's lines either side of it *)
  fun changes (base : (string * int * string) list, text : (string * int * string) list) =
    let
      val a = Vector.fromList (List.map #3 base)
      val b = Vector.fromList (List.map #3 text)
      val pairs = common (a, b)
      val baseAt = Vector.fromList base
      fun placeOf i = let val (f, l, _) = Vector.sub (baseAt, i) in (f, l) end
      (* the gaps between the pairs: base lines removed, text lines added *)
      fun gaps ((i0, j0), [], acc) = finish ((i0, j0), (Vector.length a, Vector.length b), acc)
        | gaps ((i0, j0), (i, j) :: rest, acc) = gaps ((i + 1, j + 1), rest, finish ((i0, j0), (i, j), acc))
      and finish ((i0, j0), (i, j), acc) =
        let
          val removedPlaces = List.tabulate (i - i0, fn k => placeOf (i0 + k))
          val neighbours = List.mapPartial (fn k => if k >= 0 andalso k < Vector.length a then SOME (placeOf k) else NONE)
                             [i0 - 1, i]
          (* a line added where lines are removed is of their change; one
             added alone, of a change at a line either side *)
          val added = if j > j0 then [if null removedPlaces then neighbours else removedPlaces] else []
        in
          acc @ List.map (fn p => [p]) removedPlaces @ added
        end
    in
      gaps ((0, 0), pairs, [])
    end

  (* ---- the jobs ---- *)

  (* the .hs files of a directory and of its subdirectories but pristine/,
     each by its path in it, sorted *)
  fun hsFiles dir =
    let
      fun walk rel =
        let val path = if rel = "" then dir else dir ^ "/" ^ rel
        in
          List.concat
            (List.map (fn n =>
                         let val r = if rel = "" then n else rel ^ "/" ^ n
                         in
                           if isDir (path ^ "/" ^ n) then (if rel = "" andalso n = "pristine" then [] else walk r)
                           else if String.isSuffix ".hs" n then [r] else []
                         end)
               (Sh.entries path))
        end
    in
      sort (walk "")
    end

  (* the library's modules, by their files' paths in it *)
  fun moduleFiles (lib : library) = hsFiles (fromRoot (#share lib))

  (* the rows of a table of the library's, its header and its comments
     dropped, each as its fields *)
  fun table (lib : library) (file, columns) : string list list =
    let
      val job = #name lib ^ "/overlay: "
      val rows = List.filter (fn l => not (String.isPrefix "#" l)) (lines (read (fromRoot (#share lib ^ "/" ^ file))))
    in
      case rows of
        [] => (fail (job ^ file ^ " has no header"); [])
      | header :: body =>
          (if length (String.fields (fn c => c = #"\t") header) = columns then ()
           else fail (job ^ file ^ "'s header has not " ^ Int.toString columns ^ " columns");
           List.mapPartial
             (fn row =>
                let val fs = String.fields (fn c => c = #"\t") row
                in
                  if length fs = columns then SOME fs
                  else (fail (job ^ file ^ ": a row of " ^ Int.toString (length fs) ^ " columns, not " ^
                              Int.toString columns ^ ": " ^ row); NONE)
                end)
             body)
    end

  (* provenance.tsv's files, each a module of the library, its rows well
     formed: what names a module the Report prints no code for *)
  fun provenance (lib : library) : string list =
    let
      val job = #name lib ^ "/overlay: "
      val modules = moduleFiles lib
      val rows = table lib ("provenance.tsv", 6)
      fun fileOf m = String.map (fn #"." => #"/" | c => c) m ^ ".hs"
      fun one [m, file, source, licence, _, _] =
            (if file = fileOf m then () else fail (job ^ "provenance.tsv: module " ^ m ^ " is not the file " ^ file);
             if List.exists (fn f => f = file) modules then ()
             else fail (job ^ "provenance.tsv: " ^ file ^ " is no module of " ^ #share lib);
             if List.exists (fn l => l = licence) ["report98", "base", "none"] then ()
             else fail (job ^ "provenance.tsv: " ^ file ^ ": licence " ^ licence);
             if String.isPrefix "98:" source orelse String.isPrefix "base-4.3.1.0:" source orelse source = "rhc" then ()
             else fail (job ^ "provenance.tsv: " ^ file ^ ": source " ^ source);
             file)
        | one _ = ""
    in
      List.map one rows
    end

  (* corrections.tsv against overlay.tsv: each correction a ground names is
     a row, and each row applied here names an applied entry in its where *)
  fun corrections (lib : library) (es : entry list) =
    let
      val job = #name lib ^ "/overlay: "
      val rows = table lib ("corrections.tsv", 9)
      val ids = List.map hd rows
      fun isCorrection g = String.isPrefix "c." g orelse String.isPrefix "e." g
      val () =
        List.app (fn (e : entry) =>
                    List.app (fn g => if not (isCorrection g) orelse List.exists (fn i => i = g) ids then ()
                                      else fail (job ^ #id e ^ ": its ground " ^ g ^ " is no row of corrections.tsv"))
                      (splitOn "; " (#ground e)))
          es
      fun one [id, _, _, _, _, _, _, here, where_] =
            if here <> "applied" then ()
            else if List.exists (fn (e : entry) => #status e = "applied" andalso String.isSubstring ("(overlay " ^ #id e ^ ")") where_) es
            then ()
            else fail (job ^ "corrections.tsv: " ^ id ^ " is applied, and its where names no applied entry as (overlay ID)")
        | one _ = ()
    in
      List.app one rows
    end

  fun overlay (lib : library) () =
    let
      val share = #share lib
      val job = #name lib ^ "/overlay: "
      val es = entries lib
      val applied = List.filter (fn e => #status e = "applied") es
      val placed = List.map (fn e => (e, places job e)) es
      val covered = List.concat (List.map (fn (e, (ls, _)) => if #status e = "applied" then ls else []) placed)
      val news = List.concat (List.map (fn (e, (_, ns)) => if #status e = "applied" then ns else []) placed)
      val provenanced = if #records lib then provenance lib else []
      val () = if #records lib then corrections lib es else ()
      fun isCovered p = List.exists (fn q => q = p) covered
      (* each place an entry names is a line of its file *)
      val () =
        List.app (fn (e, (ls, ns)) =>
                    (List.app (fn (f, l) =>
                                 let val count = length (allLines (read (fromRoot (share ^ "/pristine/" ^ f))))
                                 in if l >= 1 andalso l <= count then ()
                                    else fail (job ^ #id e ^ ": " ^ f ^ ":" ^ Int.toString l ^
                                               " is no line of pristine/" ^ f)
                                 end) ls;
                     List.app (fn f => if exists (fromRoot (share ^ "/" ^ f)) orelse exists (fromRoot (#layer lib ^ "/" ^ f))
                                       then ()
                                       else fail (job ^ #id e ^ ": no file " ^ f)) ns))
          placed
      fun baseOf m =
        if m = "IO.hs" then tokenLines ("synopsis/IO.hs", read (fromRoot (share ^ "/pristine/synopsis/IO.hs")))
                            @ tokenLines ("IO.hs", read (fromRoot (share ^ "/pristine/IO.hs")))
        else tokenLines (m, read (fromRoot (share ^ "/pristine/" ^ m)))
      val counts = ref (0, 0)
      fun one m =
        if not (exists (fromRoot (share ^ "/pristine/" ^ m))) then
          (if List.exists (fn f => f = m) news orelse List.exists (fn f => f = m) provenanced then ()
           else if #records lib then
             fail (job ^ m ^ ": the Report has no text of it, and no entry names it new nor provenance.tsv names it")
           else fail (job ^ m ^ ": the Report has no text of it, and no entry names it new"))
        else
          let
            val found = changes (baseOf m, tokenLines (m, read (fromRoot (share ^ "/" ^ m))))
            val uncovered = List.filter (fn ps => not (List.exists isCovered ps) andalso not (null ps)) found
            val () = counts := (#1 (!counts) + 1, #2 (!counts) + length found)
          in
            List.app (fn ps => fail (job ^ m ^ " differs from the Report at " ^
                                     String.concatWith " or " (List.map (fn (f, l) => f ^ ":" ^ Int.toString l) ps) ^
                                     ", which no applied entry of overlay.tsv names"))
              uncovered
          end
      val () = List.app one (moduleFiles lib)
    in
      say (job ^ Int.toString (#1 (!counts)) ^ " modules against the Report's text, " ^
           Int.toString (#2 (!counts)) ^ " changed places, " ^ Int.toString (length applied) ^ " entries applied of " ^
           Int.toString (length es) ^ "\n")
    end

  fun binary file =
    let val s = BinIO.openIn file in Byte.bytesToString (BinIO.inputAll s) before BinIO.closeIn s end

  fun pristine (lib : library) () =
    let
      val share = #share lib
      val job = #name lib ^ "/pristine: "
      val rows = List.filter (fn l => not (String.isPrefix "#" l)) (lines (read (fromRoot (share ^ "/pristine/MANIFEST.tsv"))))
      val files = List.mapPartial (fn row => case String.fields (fn c => c = #"\t") row of
                                                file :: _ :: _ :: _ :: _ :: count :: sha :: _ =>
                                                  if file = "file" then NONE else SOME (file, count, sha)
                                              | _ => (fail (job ^ "a row of MANIFEST.tsv: " ^ row); NONE)) rows
      fun one (file, count, sha) =
        let val path = fromRoot (share ^ "/pristine/" ^ file)
            val bytes = binary path
        in
          if Hex.fromBytes (Sha256.digest bytes) = sha then ()
          else fail (job ^ file ^ " is not the Report's text that MANIFEST.tsv records (sha256)")
        end
      val listed = List.map #1 files
      val onDisk = hsFiles (fromRoot (share ^ "/pristine"))
    in
      List.app one files;
      List.app (fn f => if List.exists (fn g => g = f) listed then () else fail (job ^ f ^ " is in no row of MANIFEST.tsv")) onDisk;
      say (job ^ Int.toString (length files) ^ " files as MANIFEST.tsv records them\n")
    end

  (* the Report's 20 modules *)
  val reportModules =
    ["Prelude", "PreludeList", "PreludeText", "PreludeIO", "Ratio", "Complex", "Numeric", "Ix", "Array", "List", "Maybe",
     "Char", "Monad", "IO", "Directory", "System", "Time", "Locale", "CPUTime", "Random"]

  (* whether a line of the dump is about the Report's modules: an export
     or an instance of one of them, or the fixity of one's entity *)
  fun ofReport line =
    let
      fun isReport id = List.exists (fn m => id = "haskell98:" ^ m) reportModules
    in
      case String.fields (fn c => c = #"\t") line of
        "EXPORT" :: m :: _ => isReport m
      | "INSTANCE" :: m :: _ => isReport m
      | "FIX" :: e :: _ =>
          (case String.tokens (fn c => c = #" ") (String.extract (e, 1, NONE)) of
             id :: _ => isReport id
           | [] => false)
      | "ERROR" :: _ => true
      | _ => false
    end

  fun report () =
    let
      val out = run ^ "/hs-library"
      val () = mkdirs out
      val dump = out ^ "/report.dump"
      val status = exec {cmd = [fromRoot "bin/rhc", "--dump-names", fromRoot "tests/hs/names/report/All.hs"], dir = NONE,
                         stdin = "", stdout = dump, stderr = dump ^ ".err", timeout = 600}
      val got = List.filter ofReport (lines (read dump))
      val table = List.filter (fn l => not (String.isPrefix "#" l)) (lines (read (fromRoot "tests/hs/library/report.names")))
      val changes = List.filter (fn l => not (String.isPrefix "#" l)) (lines (read (fromRoot "tests/hs/library/overlay.names")))
      val ids = List.map #id (entries haskell98)
      fun parse l =
        case String.fields (fn c => c = #"\t") l of
          sign :: rest =>
            let val n = length rest
                val (line, id) = (String.concatWith "\t" (List.take (rest, n - 1)), List.nth (rest, n - 1))
            in
              if List.exists (fn i => i = id) ids then () else fail ("hs/library/report: overlay.names names no entry " ^ id);
              (sign, line)
            end
        | [] => ("", "")
      val parsed = List.map parse changes
      val removed = List.map #2 (List.filter (fn (s, _) => s = "-") parsed)
      val added = List.map #2 (List.filter (fn (s, _) => s = "+") parsed)
      fun member (x, xs) = List.exists (fn y => y = x) xs
      val want = List.filter (fn l => not (member (l, removed))) table @ added
      val () = List.app (fn l => if member (l, table) then () else fail ("hs/library/report: a line removed is no line of the Report's table: " ^ l)) removed
      val lost = List.filter (fn l => not (member (l, got))) want
      val gained = List.filter (fn l => not (member (l, want))) got
      fun count prefix ls = Int.toString (length (List.filter (String.isPrefix prefix) ls))
    in
      if status <> 0 then fail ("hs/library/report: bin/rhc --dump-names fails: " ^ firstLine (dump ^ ".err"))
      else
        (List.app (fn l => fail ("hs/library/report: expected, not printed: " ^ l)) lost;
         List.app (fn l => fail ("hs/library/report: printed, not expected: " ^ l)) gained;
         say ("hs/library/report: the Report's table, " ^ count "EXPORT" table ^ " export pairs, " ^ count "FIX" table ^
              " fixities, " ^ count "INSTANCE" table ^ " instances; the overlay adds " ^ Int.toString (length added) ^
              " lines and takes " ^ Int.toString (length removed) ^ "\n"))
    end

  fun compile () =
    let
      val out = run ^ "/hs-library"
      val () = mkdirs out
      fun f x = out ^ "/" ^ x
      val cs = exec {cmd = [fromRoot "bin/rhc", "--whole", "--lint=2", fromRoot "tests/hs/library/All20.hs", "-o", f "all20.rbc"],
                     dir = NONE, stdin = "", stdout = f "all20.c", stderr = f "all20.c", timeout = 900}
    in
      if cs <> 0 then fail ("hs/library/compile: bin/rhc does not compile the 20 modules: " ^ firstLine (f "all20.c"))
      else
        let
          val rs = exec {cmd = [fromRoot "bin/runevm", f "all20.rbc"], dir = SOME out, stdin = "", stdout = f "all20.out",
                         stderr = f "all20.err", timeout = 300}
        in
          if rs <> 3 then fail ("hs/library/compile: All20 ends with status " ^ Int.toString rs ^ ", not 3: " ^ firstLine (f "all20.err"))
          else if read (f "all20.out") <> read (fromRoot "tests/hs/library/All20.expected") then
            fail ("hs/library/compile: All20 prints otherwise than tests/hs/library/All20.expected (" ^ f "all20.out" ^ ")")
          else say "hs/library/compile: the 20 modules compiled whole; the program over them prints what it should\n"
        end
    end

  (* where a library's programs are run from: the jobs' family, the
     programs' directory, rhc's arguments for the library and the way of
     the compile, and the directory of the run they work in: 98's whole,
     2010's by the driver in units with no store, as a 2010 program reads
     its library until the snapshot holds it (the haskell2010 roadmap's M6) *)
  type programs = {group : string, dir : string, args : string list, work : string}
  val programs98 : programs = {group = "hs/library", dir = "tests/hs/library", args = ["--whole"], work = "hs-library"}
  val programs2010 : programs =
    {group = "hs2010/library", dir = "tests/hs2010/library", args = ["--language=haskell2010", "--no-store"],
     work = "hs2010-library"}

  (* `bothIn programs {interp, flags} (job, name, status)`: DIR/NAME.hs
     through bin/rhc on Core's interpreter, where `interp`, and compiled to
     the VM with `flags`, each printing NAME.expected and ending with the
     status *)
  fun bothIn ({group, dir, args, work} : programs) {interp : bool, flags : string list} (job, name, status) =
    let
      val out = run ^ "/" ^ work ^ "/" ^ name
      val () = mkdirs out
      fun f x = out ^ "/" ^ x
      val src = fromRoot (dir ^ "/" ^ name ^ ".hs")
      val want = read (fromRoot (dir ^ "/" ^ name ^ ".expected"))
      fun judge (way, st, stdout, stderr) =
        if st <> status then fail (group ^ "/" ^ job ^ ": " ^ name ^ " ends with status " ^ Int.toString st ^ " on " ^ way ^ ", not " ^
                                   Int.toString status ^ ": " ^ firstLine stderr)
        else if read stdout <> want then fail (group ^ "/" ^ job ^ ": " ^ name ^ " prints otherwise than its .expected on " ^ way ^
                                              " (" ^ stdout ^ ")")
        else ()
      val () =
        if interp then
          let val ist = exec {cmd = [fromRoot "bin/rhc"] @ args @ ["--lint=3", src], dir = SOME out, stdin = "",
                              stdout = f "i.out", stderr = f "i.err", timeout = 600}
          in judge ("Core's interpreter", ist, f "i.out", f "i.err") end
        else ()
      val cst = exec {cmd = [fromRoot "bin/rhc"] @ args @ flags @ ["--lint=2", src, "-o", f "p.rbc"], dir = NONE, stdin = "",
                      stdout = f "c.err", stderr = f "c.err", timeout = 600}
    in
      if cst <> 0 then fail (group ^ "/" ^ job ^ ": bin/rhc does not compile " ^ name ^ ": " ^ firstLine (f "c.err"))
      else
        judge ("the VM", exec {cmd = [fromRoot "bin/runevm", f "p.rbc"], dir = SOME out, stdin = "", stdout = f "v.out",
                               stderr = f "v.err", timeout = 300},
               f "v.out", f "v.err")
    end
  val both = bothIn programs98 {interp = true, flags = []}

  fun exitzero () =
    (both ("exitzero", "ExitZeroCaught", 0); both ("exitzero", "ExitZeroUncaught", 1);
     say "hs/library/exitzero: exitWith (ExitFailure 0) an IOError, caught and uncaught, on the interpreter and the VM\n")

  fun devicefull () =
    (both ("devicefull", "DeviceFull", 0);
     say "hs/library/devicefull: a full device's IOError, isFullError, from hFlush, hClose, writeFile, appendFile and hPutStr\n")

  (* bottomwrite: tests/hs/library/BottomWrite.hs, told on its standard input
     how to write "abc" and then a bottom to out.txt (writeFile, appendFile,
     hPutStr under each buffering mode), ends with the bottom's error, status
     1, and leaves in the file exactly what came before the bottom
     (appendFile's after the "kept\n" the file held), on Core's interpreter
     and on the VM *)
  fun bottomwrite () =
    let
      val name = "BottomWrite"
      val out = run ^ "/hs-library/" ^ name
      val () = (rmTree out; mkdirs out)
      fun f x = out ^ "/" ^ x
      val src = fromRoot ("tests/hs/library/" ^ name ^ ".hs")
      val cst = exec {cmd = [fromRoot "bin/rhc", "--whole", "--lint=2", src, "-o", f "p.rbc"], dir = NONE, stdin = "",
                      stdout = f "c.err", stderr = f "c.err", timeout = 600}
      fun one (way, cmd) w =
        let
          val prior = if w = "appendFile" then "kept\n" else ""
          val () = (write (f "out.txt", prior); write (f "in.txt", w ^ "\n"))
          val st = exec {cmd = cmd, dir = SOME out, stdin = f "in.txt", stdout = f "o.txt", stderr = f "e.txt", timeout = 600}
          val got = read (f "out.txt")
        in
          if st <> 1 then fail ("hs/library/bottomwrite: " ^ w ^ " ends with status " ^ Int.toString st ^ " on " ^ way ^ ", not 1: "
                                ^ firstLine (f "e.txt"))
          else if got <> prior ^ "abc" then
            fail ("hs/library/bottomwrite: " ^ w ^ " leaves " ^ String.toString got ^ " in the file on " ^ way ^ ", not "
                  ^ String.toString (prior ^ "abc"))
          else ()
        end
      val ways = ["writeFile", "appendFile", "none", "line", "block", "block2"]
    in
      if cst <> 0 then fail ("hs/library/bottomwrite: bin/rhc does not compile " ^ name ^ ": " ^ firstLine (f "c.err"))
      else
        (List.app (one ("Core's interpreter", [fromRoot "bin/rhc", "--whole", "--lint=3", src])) ways;
         List.app (one ("the VM", [fromRoot "bin/runevm", f "p.rbc"])) ways;
         say ("hs/library/bottomwrite: a bottom mid-string leaves what came before it, " ^ Int.toString (length ways)
              ^ " ways, on the interpreter and the VM\n"))
    end

  (* unresolved (the haskell2010 roadmap's M12c): a library that does not
     compile stops a check and a compile, status 1, where rhc once left its
     errors out and went on: tests/hs/library/Unresolved.hs, over List,
     against a copy of share/rhc read by rhc itself (no snapshot, no store).
     The copy as it is checks; with haskell98/Maybe.hs gone, which List
     imports, a check says the library and its directories, the module List
     and List.hs's line; with a variable nothing defines added to Maybe.hs,
     a compile in units and a check whole say the module Maybe and its line *)
  fun unresolved () =
    let
      val job = "hs/library/unresolved: "
      val out = run ^ "/hs-library-unresolved"
      val () = (rmTree out; mkdirs out)
      fun f x = out ^ "/" ^ x
      val share = f "share"
      val src = fromRoot "tests/hs/library/Unresolved.hs"
      val maybe = share ^ "/haskell98/Maybe.hs"
      val copied = exec {cmd = ["cp", "-R", fromRoot "share/rhc", share], dir = NONE, stdin = "", stdout = f "cp.err",
                         stderr = f "cp.err", timeout = 120}
      val text = read maybe
      fun rhc (name, args) =
        let val st = exec {cmd = [fromRoot "bin/runevm", fromRoot "bin/rhc.rbc", "--share", share, "--no-store"] @ args @ [src],
                           dir = SOME out, stdin = "", stdout = f (name ^ ".out"), stderr = f (name ^ ".err"), timeout = 900}
        in (st, read (f (name ^ ".err"))) end
      val header = "rhc: error: the library haskell98 (" ^ share ^ "/haskell98, " ^ share ^ "/runtime) does not compile"
      fun refused (name, args, module_, file, what) =
        let
          val (st, err) = rhc (name, args)
          val ls = lines err
        in
          if st <> 1 then fail (job ^ name ^ ": status " ^ Int.toString st ^ ", not 1: " ^ firstLine (f (name ^ ".err")))
          else if not (List.exists (fn l => String.isPrefix header l andalso String.isSubstring ("its module " ^ module_) l) ls)
          then fail (job ^ name ^ ": no line `" ^ header ^ " ... its module " ^ module_ ^ "` (" ^ f (name ^ ".err") ^ ")")
          else if not (List.exists (fn l => String.isPrefix (share ^ "/haskell98/" ^ file ^ ":") l
                                            andalso String.isSubstring ": error: " l andalso String.isSubstring what l) ls)
          then fail (job ^ name ^ ": no line " ^ share ^ "/haskell98/" ^ file ^ ":LINE:COL: error: ... " ^ what ^ " ("
                     ^ f (name ^ ".err") ^ ")")
          else ()
        end
    in
      if copied <> 0 then fail (job ^ "cp -R share/rhc fails: " ^ firstLine (f "cp.err"))
      else
        let val (st, _) = rhc ("intact", ["--typecheck-only"])
        in
          if st <> 0 then fail (job ^ "the copy as it is: status " ^ Int.toString st ^ ", not 0: " ^ firstLine (f "intact.err"))
          else
            (OS.FileSys.remove maybe;
             refused ("missing", ["--typecheck-only"], "List", "List.hs", "Maybe");
             write (maybe, text ^ "\nbrokenByTheTest = noSuchName\n");
             refused ("unbound", ["-o", f "p.rbc"], "Maybe", "Maybe.hs", "noSuchName");
             refused ("unbound-whole", ["--whole", "--typecheck-only"], "Maybe", "Maybe.hs", "noSuchName");
             say ("hs/library/unresolved: a library module missing, and a name of one unbound: a check and a compile "
                  ^ "refused, status 1, the library, its directories and the module named\n"))
        end
    end

  (* ---- rhc's library of Haskell 2010 (the haskell2010 roadmap's M12, M13
     and M14), read by the driver as a 2010 program reads it ---- *)

  (* the modules a 2010 program may import, the Prelude among them, whose
     exports tests/hs2010/library/exports.tsv gives *)
  val modules2010 =
    ["Prelude", "Data.Array", "Data.Complex", "Data.Maybe", "Data.Ratio", "Control.Monad", "Data.Bits", "Data.Char",
     "Data.Int", "Data.Ix", "Data.List", "Data.Word", "Numeric", "System.Environment", "System.Exit", "System.IO",
     "System.IO.Error"]

  (* exports: the 2010 library's exports, by `bin/rhc --language=haskell2010
     --dump-names` of tests/hs2010/library/All2010.hs, which imports every
     module, against tests/hs2010/library/exports.tsv, T10's, by module and
     namespace: each pair exported, and nothing more; a row marked with a
     later milestone (M14) is a name not exported yet, and a FAIL where it
     is *)
  fun exports2010 () =
    let
      val job = "hs2010/library/exports: "
      val out = run ^ "/hs2010-library"
      val () = mkdirs out
      val dump = out ^ "/exports.dump"
      fun member (x, xs) = List.exists (fn y => y = x) xs
      val status = exec {cmd = [fromRoot "bin/rhc", "--language=haskell2010", "--dump-names",
                                fromRoot "tests/hs2010/library/All2010.hs"],
                         dir = NONE, stdin = "", stdout = dump, stderr = dump ^ ".err", timeout = 600}
      (* EXPORT, haskell2010:M, then the entity: its namespace's letter, its
         module's identity, a space and its name *)
      fun pair l =
        case String.fields (fn c => c = #"\t") l of
          ["EXPORT", m, e] =>
            if String.isPrefix "haskell2010:" m andalso size e > 1 then
              let val m = String.extract (m, size "haskell2010:", NONE)
                  val ns = String.substring (e, 0, 1)
                  val name = case String.fields (fn c => c = #" ") e of _ :: n => String.concatWith " " n | [] => ""
              in if member (m, modules2010) then SOME (m ^ "\t" ^ ns ^ "\t" ^ name) else NONE end
            else NONE
        | _ => NONE
      val dumped = lines (read dump)
      val errors = List.filter (String.isPrefix "ERROR") dumped
      val got = List.mapPartial pair dumped
      val rows = List.map (String.fields (fn c => c = #"\t"))
                   (List.filter (fn l => l <> "" andalso not (String.isPrefix "#" l))
                      (lines (read (fromRoot "tests/hs2010/library/exports.tsv"))))
      fun key r = String.concatWith "\t" (List.take (r, 3))
      val well = List.filter (fn r => length r >= 3) rows
      val now = List.map key (List.filter (fn r => length r < 4 orelse List.nth (r, 3) = "") well)
      val later = List.map key (List.filter (fn r => length r >= 4 andalso List.nth (r, 3) <> "") well)
    in
      List.app (fn r => if length r < 3 then fail (job ^ "a row of exports.tsv has fewer than three fields: " ^
                                                   String.concatWith "\t" r) else ()) rows;
      if status <> 0 then fail (job ^ "bin/rhc --dump-names fails: " ^ firstLine (dump ^ ".err"))
      else
        (List.app (fn e => fail (job ^ e)) errors;
         List.app (fn k => if member (k, got) then () else fail (job ^ "T10 exports, rhc does not: " ^ k)) now;
         List.app (fn k => if member (k, now) then ()
                           else if member (k, later) then fail (job ^ "exported before its milestone (exports.tsv): " ^ k)
                           else fail (job ^ "rhc exports, T10 does not: " ^ k)) got;
         say (job ^ Int.toString (length now) ^ " of " ^ Int.toString (length rows) ^ " pairs of T10's exported, "
              ^ Int.toString (length later) ^ " a later milestone's\n"))
    end

  val both2010 = bothIn programs2010

  (* compile: the sixteen modules compiled, All2010 on Core's interpreter
     and on the VM, its status the 3 of its exitWith *)
  fun compile2010 () =
    (both2010 {interp = true, flags = []} ("compile", "All2010", 3);
     say "hs2010/library/compile: the 2010 library's modules compiled; the program over them prints what it should\n")

  (* chars: Data.Char's predicates over every code point against their
     definitions over generalCategory, and isSpace against White_Space, true
     of U+0085, U+2028 and U+2029 (M13, D26), on the VM at -O2, about a
     minute: Core's interpreter takes too long over the 1,114,112 code
     points, and -O1's code five times as long as -O2's *)
  fun chars2010 () =
    (both2010 {interp = false, flags = ["-O2"]} ("chars", "CharPredicates", 0);
     say "hs2010/library/chars: Data.Char's predicates over every code point, isSpace White_Space's, on the VM\n")

  (* ix: Ix's instances reach a 15-tuple (19.2, N16) *)
  fun ix2010 () =
    (both2010 {interp = true, flags = []} ("ix", "IxTuple15", 0);
     say "hs2010/library/ix: range, index, inRange, rangeSize and an array at a 15-tuple, on the interpreter and the VM\n")

  (* hidden: the three modules the 2010 Prelude is made of (chapter 9's
     PreludeList, PreludeText, PreludeIO) cannot be imported by a program,
     as 98's cannot (tests/hs/errors/mod.prel.sub.list and .io) *)
  fun hidden2010 () =
    let
      val job = "hs2010/library/hidden: "
      val out = run ^ "/hs2010-library/hidden"
      val () = (rmTree out; mkdirs out)
      fun one m =
        let
          val src = out ^ "/Import" ^ m ^ ".hs"
          val () = write (src, "module Main (main) where\n\nimport " ^ m ^ "\n\nmain :: IO ()\nmain = return ()\n")
          val err = out ^ "/" ^ m ^ ".err"
          val st = exec {cmd = [fromRoot "bin/rhc", "--language=haskell2010", "--typecheck-only", src], dir = SOME out,
                         stdin = "", stdout = err, stderr = err, timeout = 600}
        in
          if st <> 1 then fail (job ^ "import " ^ m ^ ": status " ^ Int.toString st ^ ", not 1: " ^ firstLine err)
          else if not (String.isSubstring ("the module `" ^ m ^ "` cannot be imported") (read err)) then
            fail (job ^ "import " ^ m ^ " is refused otherwise than as a module a program does not see (" ^ err ^ ")")
          else ()
        end
      val ms = ["PreludeList", "PreludeText", "PreludeIO"]
    in
      List.app one ms;
      say (job ^ String.concatWith ", " ms ^ " refused, as a part of the library a program does not see\n")
    end

  (* hello, G1's check (the haskell2010 roadmap's G1): tests/hs2010/library/Hello.hs,
     a 2010 program with a pattern guard. Read by the driver in units,
     `bin/rhc --language=haskell2010 --show-units` with a store of its own,
     it runs on Core's interpreter, prints Hello.expected, and takes every
     unit of the library from the snapshot; compiled at RUNE_LINT=2 to
     register and to stack bytecode, it prints the same on bin/runevm and
     bin/runevm-stack; under --language=haskell98 it is refused at the
     guard's `<-`, its line 5, column 26. It waits for the roadmap's M6 (the
     snapshot's 2010 configuration) and M8 (pattern guards) *)
  fun hello2010 () =
    let
      val job = "hs2010/library/hello: "
      val out = run ^ "/hs2010-library/hello"
      val () = (rmTree out; mkdirs out)
      fun f x = out ^ "/" ^ x
      val src = fromRoot "tests/hs2010/library/Hello.hs"
      val want = read (fromRoot "tests/hs2010/library/Hello.expected")
      val lint = setEnv ("RUNE_LINT", "2")
      fun rhc (language, args) = [fromRoot "bin/rhc", "--language=" ^ language, "--store", f "store"] @ args
      fun judge (way, st, stdout, stderr) =
        if st <> 0 then (fail (job ^ "status " ^ Int.toString st ^ " on " ^ way ^ ", not 0: " ^ firstLine stderr); false)
        else if read stdout <> want then
          (fail (job ^ "prints otherwise than Hello.expected on " ^ way ^ " (" ^ stdout ^ ")"); false)
        else true
      (* the units --show-units names, each with how it was had *)
      fun units text =
        List.mapPartial (fn l => if String.isPrefix "rhc: unit " l
                                 then case String.tokens (fn c => c = #" " orelse c = #",") (String.extract (l, 10, NONE)) of
                                        n :: how :: _ => SOME (String.substring (n, 0, size n - 1), how)
                                      | _ => NONE
                                 else NONE)
          (lines text)
      val ist = execEnv lint {cmd = rhc ("haskell2010", ["--show-units", src]), dir = SOME out, stdin = "",
                              stdout = f "i.out", stderr = f "i.err", timeout = 600}
      val ran = judge ("Core's interpreter", ist, f "i.out", f "i.err")
      val library = List.filter (fn (n, _) => String.isPrefix "haskell2010:" n) (units (read (f "i.err")))
      val () =
        if not ran then ()
        else if null library then fail (job ^ "--show-units names no unit of the 2010 library (" ^ f "i.err" ^ ")")
        else List.app (fn (n, how) => if how = "taken" then ()
                                      else fail (job ^ "the library's unit " ^ n ^ " is " ^ how ^ ", not taken from the snapshot"))
               library
      fun compiled (target, flags, vm) =
        let
          val rbc = f (target ^ ".rbc")
          val cst = execEnv lint {cmd = rhc ("haskell2010", flags @ [src, "-o", rbc]), dir = SOME out, stdin = "",
                                  stdout = f (target ^ ".c"), stderr = f (target ^ ".c"), timeout = 600}
        in
          if cst <> 0 then fail (job ^ "bin/rhc does not compile it to " ^ target ^ " bytecode: " ^ firstLine (f (target ^ ".c")))
          else ignore (judge (vm, exec {cmd = [fromRoot vm, rbc], dir = SOME out, stdin = "", stdout = f (target ^ ".out"),
                                        stderr = f (target ^ ".err"), timeout = 300},
                              f (target ^ ".out"), f (target ^ ".err")))
        end
      val () = compiled ("register", [], "bin/runevm")
      val () = compiled ("stack", ["--target=stack"], "bin/runevm-stack")
      val rst = exec {cmd = rhc ("haskell98", ["--typecheck-only", src]), dir = SOME out, stdin = "", stdout = f "98.err",
                      stderr = f "98.err", timeout = 600}
    in
      if rst <> 1 then fail (job ^ "under --language=haskell98: status " ^ Int.toString rst ^ ", not 1: " ^ firstLine (f "98.err"))
      else if not (List.exists (fn l => String.isPrefix (src ^ ":5:26: error: ") l) (lines (read (f "98.err")))) then
        fail (job ^ "under --language=haskell98 refused otherwise than at the guard's `<-`, " ^ src ^ ":5:26 (" ^ f "98.err" ^ ")")
      else ();
      say (job ^ "G1's hello from the snapshot on Core's interpreter, bin/runevm and bin/runevm-stack, refused by 98\n")
    end

  fun job (name, cmd) =
    Test.it name
      {program = "/bin/sh", args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ cmd],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 600, cap = 0, cpus = 1, memory = 500,
       pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  val covers = ["covers:share/rhc/*", "covers:tests/hs/library/*", "covers:tests/runner/hslibrary.sml",
                "covers:src/rhc/*", "covers:lib/language/haskell/*"]

  val covers2010 = ["covers:share/rhc/*", "covers:tests/hs2010/library/*", "covers:tests/runner/hslibrary.sml",
                    "covers:src/rhc/*", "covers:lib/language/haskell/*"]

  fun tree () =
    Test.describe ""
      [Test.describe "hs/library"
         [tagged (["check", "hs", "quick"] @ covers)
            (Test.describe ""
               [job ("overlay", "hs-library-overlay"), job ("pristine", "hs-library-pristine"),
                job ("report", "hs-library-report"), job ("compile", "hs-library-compile"),
                job ("exitzero", "hs-library-exitzero"), job ("devicefull", "hs-library-devicefull"),
                job ("bottomwrite", "hs-library-bottomwrite"), job ("unresolved", "hs-library-unresolved")])],
       Test.describe "hs2010/library"
         [tagged ["check", "hs", "quick", "covers:share/rhc/*", "covers:tests/runner/hslibrary.sml"]
            (Test.describe ""
               [job ("overlay", "hs2010-library-overlay"), job ("pristine", "hs2010-library-pristine")]),
          tagged (["check", "hs", "quick"] @ covers2010)
            (Test.describe ""
               [job ("exports", "hs2010-library-exports"), job ("compile", "hs2010-library-compile"),
                job ("ix", "hs2010-library-ix"), job ("hidden", "hs2010-library-hidden"),
                Test.pending ("G1's check waits for the haskell2010 roadmap's M6 (the snapshot's 2010 configuration) "
                              ^ "and M8 (pattern guards)")
                  (job ("hello", "hs2010-library-hello"))]),
          (* a minute of the VM's: in check, not quick *)
          tagged (["check", "hs"] @ covers2010) (job ("chars", "hs2010-library-chars"))]]

  fun command args =
    case args of
      ["hs-library-overlay"] => SOME (overlay haskell98)
    | ["hs-library-pristine"] => SOME (pristine haskell98)
    | ["hs2010-library-overlay"] => SOME (overlay haskell2010)
    | ["hs2010-library-pristine"] => SOME (pristine haskell2010)
    | ["hs-library-report"] => SOME report
    | ["hs-library-compile"] => SOME compile
    | ["hs-library-exitzero"] => SOME exitzero
    | ["hs-library-devicefull"] => SOME devicefull
    | ["hs-library-bottomwrite"] => SOME bottomwrite
    | ["hs-library-unresolved"] => SOME unresolved
    | ["hs2010-library-exports"] => SOME exports2010
    | ["hs2010-library-compile"] => SOME compile2010
    | ["hs2010-library-chars"] => SOME chars2010
    | ["hs2010-library-ix"] => SOME ix2010
    | ["hs2010-library-hidden"] => SOME hidden2010
    | ["hs2010-library-hello"] => SOME hello2010
    | _ => NONE
end
