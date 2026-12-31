(* Compiler: what the REPL sets for the program it runs (docs/repl.md), and
   the printers it makes call. Rune's own, not of the specification.

   The REPL is one program with the code it compiles, and they share this
   library: the REPL puts its `use` and its `compile` into the hooks when
   it starts, and the code it compiles calls `Compiler.use`, which is the
   same structure. A program compiled by `rune` has nothing in the hooks. *)
structure RuneCompiler =
struct
  val useHook : (string -> unit) ref =
    ref (fn _ => raise Fail "Compiler.use: this program has no compiler beside it (rune-repl has)")
  fun use file = !useHook file
  (* the mode, by its name, and the reader *)
  val compileHook : (string -> {read : unit -> char option, file : string, line : int} -> unit -> unit) ref =
    ref (fn _ => fn _ => raise Fail "Compiler.compile: this program has no compiler beside it (rune-repl has)")
  fun compileIn mode r = !compileHook mode r
  fun compile r = compileIn "ascii" r
  val printDepth = ref 20
  val prompt1 = ref "- "
  val prompt2 = ref "= "

  type location = {file : string, startLine : int, startPosition : int, endLine : int, endPosition : int}
  datatype context = ContextLocation of location | ContextProperty of string * string
  datatype pretty =
      PrettyBlock of int * bool * context list * pretty list
    | PrettyBreak of int * int
    | PrettyLineBreak
    | PrettyString of string
    | PrettyStringWithWidth of string * int

  fun prettySize (p : pretty) : int =
    case p of
      PrettyString s => String.size s
    | PrettyStringWithWidth (_, w) => w
    | PrettyBreak (b, _) => b
    | PrettyLineBreak => 0
    | PrettyBlock (_, _, _, ps) => List.foldl (fn (q, n) => n + prettySize q) 0 ps

  (* A block on one line where it fits; where not, consistent breaks all
     of its breaks, and inconsistent each whose next stretch -- up to the
     block's next break -- would not fit on the line *)
  fun prettyPrint (out : string -> unit, width : int) (p : pretty) : unit =
    let
      val col = ref 0
      fun spaces n = if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")
      fun text (s, w) = (out s; col := !col + w)
      fun newline n = (out ("\n" ^ spaces n); col := Int.max (n, 0))
      fun stretch [] = 0
        | stretch (PrettyBreak _ :: _) = 0
        | stretch (PrettyLineBreak :: _) = 0
        | stretch (q :: rest) = prettySize q + stretch rest
      fun lay (q, outer) =
        case q of
          PrettyString s => text (s, String.size s)
        | PrettyStringWithWidth (s, w) => text (s, w)
        | PrettyBreak (b, _) => text (spaces b, b)
        | PrettyLineBreak => newline outer
        | PrettyBlock (ind, consistent, _, items) =>
            let
              val start = !col
              val fits = start + prettySize q <= width
              fun go [] = ()
                | go (PrettyBreak (b, off) :: rest) =
                    ((if fits orelse (not consistent andalso !col + b + stretch rest <= width)
                      then text (spaces b, b) else newline (start + ind + off));
                     go rest)
                | go (PrettyLineBreak :: rest) = (newline (start + ind); go rest)
                | go (r :: rest) = (lay (r, start + ind); go rest)
            in go items end
    in lay (p, 0) end

  val lineLength = ref 80

  (* the limits of what the REPL prints of a value (RuneShow) *)
  val printLength = ref 100
  val stringLength = ref 1000
  val printNodes = ref 10000

  (* how much the REPL says of a declaration: "normal", "concise" (values,
     no declarations of types), "verbose" (structures' signatures too) or
     "silent" (docs/plans/repl.md, D16) *)
  val feedback = ref "normal"

  (* what the REPL writes for a value a declaration bound: its name, the
     value shown and its type; the REPL lays it out and styles it *)
  val echoHook : (string * pretty * string -> unit) ref =
    ref (fn (name, shown, ty) =>
           let val parts = ref []
           in prettyPrint (fn s => parts := s :: !parts, !lineLength) shown;
              print ("val " ^ name ^ " = " ^ String.concat (List.rev (!parts)) ^ " : " ^ ty ^ "\n")
           end)

  (* the REPL's printers: an application of it is, where the REPL compiles,
     a call of RuneShow.addPrinterAt with the name of the type (Translate) *)
  val addPrettyPrinter = _prim "repl_printer_add" : (int -> 'a -> 'b -> pretty) -> unit
end

(* RuneShow: the pieces of the printers the REPL makes for each value it
   shows (src/repl/show.sml): one for each type, given where in the value
   that is shown it stands (`at`) and its own value, to a document
   (RuneCompiler.pretty) that the REPL lays out at the terminal's width
   (docs/plans/repl.md, D16). A part of a value carries its role of the
   palette -- a number, a string, a constructor -- as a ContextProperty
   ("role", ...), which the REPL styles by and prettyPrint ignores.

   Four limits cut a value short with `...`: the depth (printDepth), the
   items of a list, an array or a vector (printLength), the characters of
   a string (stringLength), and the parts of the whole value
   (printNodes). *)
structure RuneShow =
struct
  type pretty = RuneCompiler.pretty

  fun str (s : string) : pretty = RuneCompiler.PrettyString s

  (* text in a role of the palette *)
  fun role (r : string, s : string) : pretty =
    RuneCompiler.PrettyBlock (0, false, [RuneCompiler.ContextProperty ("role", r)], [str s])

  val dots : pretty = role ("repl.ui", "...")

  (* where in the value being shown a part of it is: the depth that is left
     there, and the parts that are left to show of the whole value, one count
     for all of it and for no other value: another fiber may show one
     meanwhile *)
  type at = {depth : int, left : int ref}

  (* a part, given where its own parts are: `...` where the depth or the
     count is spent *)
  fun cut ({depth, left} : at, f : at -> pretty) : pretty =
    if depth <= 0 orelse !left <= 0 then dots else (left := !left - 1; f {depth = depth - 1, left = left})

  (* the items between brackets, each after a comma and a break, aligned
     after the opening: on one line where they fit, and else, for a tuple
     or a record (consistent), one to a line, and for a list, an array or a
     vector, as many to a line as fit *)
  fun sequence' (consistent : bool) (opening : string, closing : string, items : pretty list) : pretty =
    let
      fun sep [] = []
        | sep [x] = [x]
        | sep (x :: rest) = x :: str "," :: RuneCompiler.PrettyBreak (1, 0) :: sep rest
    in
      RuneCompiler.PrettyBlock (size opening, consistent, [], str opening :: sep items @ [str closing])
    end
  val sequence = sequence' true
  val filled = sequence' false

  (* the first printLength items, and `...` for the rest *)
  fun limited ({left, ...} : at, n : int, item : int -> pretty) : pretty list =
    let
      val shown = Int.min (n, Int.max (0, !RuneCompiler.printLength))
      fun go k =
        if k >= shown then (if n > shown then [dots] else [])
        else if !left <= 0 then [dots]
        else item k :: go (k + 1)
    in go 0 end

  (* the text of a document on one line, to tell whether it needs
     parentheses as an argument *)
  fun flat (p : pretty) : string =
    case p of
      RuneCompiler.PrettyString s => s
    | RuneCompiler.PrettyStringWithWidth (s, _) => s
    | RuneCompiler.PrettyBreak (b, _) => CharVector.tabulate (Int.max (b, 0), fn _ => #" ")
    | RuneCompiler.PrettyLineBreak => " "
    | RuneCompiler.PrettyBlock (_, _, _, ps) => String.concat (List.map flat ps)

  (* an argument of a constructor, or of ref, in parentheses where it is
     itself an application *)
  fun arg (p : pretty) : pretty =
    let val s = flat p
    in
      if CharVector.exists (fn c => c = #" ") s
         andalso not (CharVector.exists (fn c => c = String.sub (s, 0)) "([{\"#")
      then RuneCompiler.PrettyBlock (1, false, [], [str "(", p, str ")"]) else p
    end

  (* a real as it reads back as a real: with a point or an exponent *)
  fun realText (r : real) : string =
    let val s = Real.toString r
    in if CharVector.exists (fn c => c = #"." orelse c = #"E" orelse c = #"e" orelse c = #"n" orelse c = #"i") s
       then s else s ^ ".0"
    end

  fun int (_ : at) (i : int) = role ("syn.number", Int.toString i)
  fun hex (digits : string) : pretty = role ("syn.number", "0wx" ^ digits)
  fun word (_ : at) (w : word) = hex (Word.toString w)
  fun real (_ : at) (r : real) = role ("syn.number", realText r)
  fun char (_ : at) (c : char) = role ("syn.string", "#\"" ^ Char.toString c ^ "\"")
  fun string (_ : at) (s : string) =
    if size s <= Int.max (0, !RuneCompiler.stringLength) then role ("syn.string", "\"" ^ String.toString s ^ "\"")
    else RuneCompiler.PrettyBlock (0, false, [],
           [role ("syn.string", "\"" ^ String.toString (String.substring (s, 0, Int.max (0, !RuneCompiler.stringLength))) ^ "\""),
            dots])
  (* A wide character or string as the REPL shows it (docs/plans/utf8.md,
     D14): its text in UTF-8, as a literal, but for what would not show or
     could make the line read otherwise -- a control (C0, DEL, C1), a
     bidirectional control or another default-ignorable character -- and a
     surrogate, which UTF-8 cannot hold. Those are escapes: \n and the
     others of Standard ML where it has one, else \uXXXX (\UXXXXXXXX above
     U+FFFF); the quote and the backslash are escaped too. A string's text
     is its code points, given as the string's size and a function of an
     index, so that one longer than stringLength is read only as far as it
     is shown. The default-ignorables are those of Unicode 18.0.0
     (Default_Ignorable_Code_Point), as lib/unicode's Identifier has them. *)
  val ignorables = [(0xAD, 0xAD), (0x34F, 0x34F), (0x61C, 0x61C), (0x115F, 0x1160), (0x17B4, 0x17B5),
                    (0x180B, 0x180F), (0x200B, 0x200F), (0x202A, 0x202E), (0x2060, 0x206F), (0x3164, 0x3164),
                    (0xFE00, 0xFE0F), (0xFEFF, 0xFEFF), (0xFFA0, 0xFFA0), (0xFFF0, 0xFFF8), (0x1BCA0, 0x1BCA3),
                    (0x1D173, 0x1D17A), (0xE0000, 0xE0FFF)]
  fun escaped (c : int) : bool =
    c < 0x20 orelse (c >= 0x7F andalso c < 0xA0) orelse (c >= 0xD800 andalso c < 0xE000) orelse c > 0x10FFFF
    orelse List.exists (fn (a, b) => c >= a andalso c <= b) ignorables
  fun utf8 (c : int) : string =
    let fun byte b = String.str (Char.chr b)
    in
      if c < 0x80 then byte c
      else if c < 0x800 then byte (0xC0 + c div 0x40) ^ byte (0x80 + c mod 0x40)
      else if c < 0x10000 then byte (0xE0 + c div 0x1000) ^ byte (0x80 + c div 0x40 mod 0x40) ^ byte (0x80 + c mod 0x40)
      else byte (0xF0 + c div 0x40000) ^ byte (0x80 + c div 0x1000 mod 0x40) ^ byte (0x80 + c div 0x40 mod 0x40)
           ^ byte (0x80 + c mod 0x40)
    end
  fun wideText (c : int) : string =
    case c of
      7 => "\\a" | 8 => "\\b" | 9 => "\\t" | 10 => "\\n" | 11 => "\\v" | 12 => "\\f" | 13 => "\\r"
    | 34 => "\\\"" | 92 => "\\\\"
    | _ =>
        if not (escaped c) then utf8 c
        else if c <= 0xFFFF then "\\u" ^ StringCvt.padLeft #"0" 4 (Int.fmt StringCvt.HEX c)
        else "\\U" ^ StringCvt.padLeft #"0" 8 (Int.fmt StringCvt.HEX c)
  (* text in the string's role, as wide as its characters *)
  fun wideRole (s : string, width : int) : pretty =
    RuneCompiler.PrettyBlock (0, false, [RuneCompiler.ContextProperty ("role", "syn.string")],
                              [RuneCompiler.PrettyStringWithWidth (s, width)])
  fun wideChar (c : int) : pretty =
    let val t = wideText c in wideRole ("#\"" ^ t ^ "\"", 3 + (if escaped c orelse c < 0x80 then size t else 1)) end
  fun wideString (n : int, at : int -> int) : pretty =
    let
      val shown = Int.min (n, Int.max (0, !RuneCompiler.stringLength))
      val cs = List.tabulate (shown, at)
      val text = "\"" ^ String.concat (List.map wideText cs) ^ "\""
      val width = 2 + List.foldl (fn (c, w) => w + (if escaped c orelse c < 0x80 then size (wideText c) else 1)) 0 cs
    in
      if n <= shown then wideRole (text, width)
      else RuneCompiler.PrettyBlock (0, false, [], [wideRole (text, width), dots])
    end
  fun unit (_ : at) () = str "()"
  fun function (_ : at) (_ : 'a) = role ("syn.keyword", "fn")
  fun hidden (_ : at) (_ : 'a) = role ("repl.ui", "?")
  fun list (f : at -> 'a -> pretty) (d : at) (xs : 'a list) =
    cut (d, fn d =>
      let
        val n = List.length xs
        val v = Vector.fromList (List.take (xs, Int.min (n, Int.max (0, !RuneCompiler.printLength))))
      in filled ("[", "]", limited (d, n, fn k => f d (Vector.sub (v, k)))) end)
  fun tuple (d : at) (fs : (at -> pretty) list) =
    cut (d, fn d => sequence ("(", ")", List.map (fn f => f d) fs))
  fun record (d : at) (fs : (string * (at -> pretty)) list) =
    cut (d, fn d => sequence ("{", "}", List.map (fn (l, f) =>
                                                    RuneCompiler.PrettyBlock (2, false, [],
                                                      [str (l ^ " ="), RuneCompiler.PrettyBreak (1, 0), f d])) fs))
  fun con0 (name : string) = role ("syn.constructor", name)
  fun con1 (d : at) (name : string, f : at -> pretty) =
    cut (d, fn d => RuneCompiler.PrettyBlock (2, false, [], [role ("syn.constructor", name), RuneCompiler.PrettyBreak (1, 0),
                                                              arg (f d)]))
  fun reference (f : at -> 'a -> pretty) (d : at) (r : 'a ref) =
    cut (d, fn d => RuneCompiler.PrettyBlock (2, false, [], [role ("syn.constructor", "ref"), RuneCompiler.PrettyBreak (1, 0),
                                                              arg (f d (!r))]))
  fun array (f : at -> 'a -> pretty) (d : at) (a : 'a array) =
    cut (d, fn d => filled ("fromList[", "]", limited (d, Array.length a, fn k => f d (Array.sub (a, k)))))
  fun vector (f : at -> 'a -> pretty) (d : at) (v : 'a vector) =
    cut (d, fn d => filled ("#[", "]", limited (d, Vector.length v, fn k => f d (Vector.sub (v, k)))))

  (* Exceptions with their arguments: the REPL registers a printer for each
     exception constructor a declaration declares, made where the
     constructor is in scope, and one for each of the Basis's; the newest
     that takes an exception shows it, and one that none takes shows by its
     name (docs/plans/repl.md, M7). A printer says `taken` of what it shows
     and `passed` of the rest: the REPL's text cannot write SOME and NONE,
     which are names that the session may have given to something else. *)
  val taken : pretty -> pretty option = SOME
  val passed : pretty option = NONE
  val exnPrinters : (at -> exn -> pretty option) list ref = ref []
  fun addExn (p : at -> exn -> pretty option) : unit = RuneLock.change (exnPrinters, fn ps => (p :: ps, ()))
  fun exn (d : at) (e : exn) : pretty =
    let
      fun first [] = role ("syn.constructor", General.exnName e)
        | first (p :: rest) = case p d e of SOME shown => shown | NONE => first rest
    in first (!exnPrinters) end

  (* a value bound by a declaration, as the REPL echoes it: its name, the
     printer of its type, itself, and the text of its type *)
  fun echo (name : string, printer : at -> 'a -> pretty, v : 'a, ty : string) =
    !RuneCompiler.echoHook (name, printer {depth = !RuneCompiler.printDepth, left = ref (!RuneCompiler.printNodes)} v, ty)

  (* The printers of Compiler.addPrettyPrinter, by the name of their type
     (UnitBasis.stableName), each kept at a type of its own and taken out at
     the one it was put in at: the REPL asks for one by the type it is
     making a printer for. *)
  val cast = _prim "unsafe_cast" : 'a -> 'b
  val printers : (string * (int -> unit -> unit -> RuneCompiler.pretty)) list ref = ref []
  fun addPrinterAt (key : string, f : int -> 'a -> 'b -> RuneCompiler.pretty) : unit =
    RuneLock.change (printers, fn ps => ((key, cast f) :: List.filter (fn (k, _) => k <> key) ps, ()))
  fun hasPrinter (key : string) : bool = List.exists (fn (k, _) => k = key) (!printers)
  (* the printer of the type key names, given how to show its arguments *)
  fun installed (key : string, args : at -> 'a) (d : at) (v : 'b) : pretty =
    case List.find (fn (k, _) => k = key) (!printers) of
      SOME (_, p) => (cast p : int -> 'a -> 'b -> RuneCompiler.pretty) (#depth d) (args d) v
    | NONE => hidden d v
  (* an argument of the type, as a printer of the type is given it: the depth
     is the printer's to say, the parts left are the value's *)
  fun argument (d : at, f : at -> 'a -> pretty) : 'a * int -> RuneCompiler.pretty =
    fn (v, depth) => f {depth = depth, left = #left d} v
end

(* Compiler: what a program can ask of the compiler it runs beside.

   Implements: COMPILER

   Status: extension *)
structure Compiler = RuneCompiler
