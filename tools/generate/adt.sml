(* The programs of big datatypes and big matches (docs/plans/performance/
   big-adts.md, M1): one generator for the scaling guard (tests/scale) and
   for every measurement of the roadmap, so that each measures the same
   programs. It writes what the campaign's gen-adt.py wrote, byte for byte,
   for SML and Haskell.

   `adt SHAPE N [live]` writes an SML program that prints one line, so that
   a wrong compile shows. The shapes:
     decl      a datatype of N nullary constructors, nothing else
     fn        decl and a fn naming each constructor (MLton's DotColor.toString)
     args      N constructors of int, a fn deconstructing each
     ofint     decl and the inverse, a fn on N int constants
     ofstring  decl and the inverse, a fn on N string constants
     eq        decl and polymorphic = on the datatype
     eqargs    N constructors of int and = on two values of them
     sig       the datatype in a signature, a structure ascribed to it, a
               functor over it, applied
     sigopen   a functor's parameter whose datatype has min (200, N)
               constructors of the signature's abstract type, the rest of
               int (the elaborator's descriptors)
     pair      decl and a two-column match with a catch-all
     list      decl and a list literal of every constructor
     missing   fn without its last arm (a warning naming it)
     sparse    decl and a fn naming every fifth constructor and a wildcard
     mixed     half nullary, half of int, a fn naming each
     wildfirst decl and a fun on pairs whose first is a variable in every
               clause, the second naming each constructor (the redundancy
               check's default matrix, big-adts F2)
   `live` takes the value the shape's function is applied to from
   CommandLine.arguments and applies the function twice, so that no
   optimisation folds the match away before Lower and Registers see it;
   decl is the same either way.

   `adt drive-KIND N` writes a driver of the dispatch at run time: the
   shape's function applied K times (K the program's first argument,
   1000000 by default) to values a fixed generator picks among N of them,
   printing the sum. KIND is fn, sparse, args, mixed, ofint, ofstring or
   ofchar (N at most 256).

   `adt SHAPE N [live] --lang haskell [--deriving CLASSES] [--ghc]` writes
   the shape as a Haskell 98 module Main, as rhc reads it (`--ghc` imports
   what GHC needs instead); beside the shapes above but sig and sigopen, it
   has `case` (toString as one case expression), `record` (one field
   shared by every constructor, a selector and an update), and two of a
   Bool evaluated N times with nothing asked of it: `strict` (one
   constructor of N strict Bool fields, built, its first field taken) and
   `seq` (a function that seqs its N Bool arguments). `--deriving` names
   classes of Eq, Ord, Enum, Bounded, Show, Read and Ix, with the
   superclasses the Report needs, and main uses each class named once;
   strict and seq take none. *)
structure GenerateAdt =
struct
  open MeasureCommon

  val n2s = Int.toString
  fun range (from, to) = List.tabulate (Int.max (0, to - from), fn i => from + i)
  fun join sep xs = String.concatWith sep xs

  (* "C0 | C1 | ...", or each "of ARG", the constructors from `from` below n *)
  fun cons (from, n, arg) =
    join " | " (List.map (fn i => "C" ^ n2s i ^ (case arg of SOME a => " of " ^ a | NONE => "")) (range (from, n)))
  fun decl n = "datatype t = " ^ cons (0, n, NONE) ^ "\n"
  (* toString on the first m constructors *)
  fun toString m =
    "val toString = fn " ^ join "\n  | " (List.map (fn i => "C" ^ n2s i ^ " => \"C" ^ n2s i ^ "\"") (range (0, m))) ^ "\n"
  (* the last constructor sparse names: the highest multiple of 5 below n *)
  fun sparseLast n = if n mod 5 = 0 then n - 5 else n - n mod 5
  fun every5 n = List.filter (fn i => i mod 5 = 0) (range (0, n))

  (* ---- SML ---- *)

  (* the shape's last line, which prints, made live: the value comes from
     the command line, and the function is applied twice *)
  fun livePrint (shape, n) =
    let
      val last = n2s (n - 1)
      val sel = "val live = null (CommandLine.arguments ())\n"
      val line =
        case shape of
          "fn" => "val x = if live then C" ^ last ^ " else C0\nval _ = print (toString x ^ toString x ^ \"\\n\")\n"
        | "args" => "val x = if live then C" ^ last ^ " 1 else C0 0\nval _ = print (Int.toString (get x + get x) ^ \"\\n\")\n"
        | "ofint" => "val k = if live then " ^ last ^ " else 0\nval _ = print (toString (ofInt k) ^ toString (ofInt k) ^ \"\\n\")\n"
        | "ofstring" => "val k = if live then \"C" ^ last ^ "\" else \"C0\"\n"
                        ^ "val _ = print (toString (ofString k) ^ toString (ofString k) ^ \"\\n\")\n"
        | "eq" => "val x = if live then C" ^ last ^ " else C0\nval _ = print (Bool.toString (same (x, x) andalso same (x, C"
                  ^ last ^ ")) ^ \"\\n\")\n"
        | "eqargs" => "val x = if live then C" ^ last ^ " 1 else C0 0\n"
                      ^ "val _ = print (Bool.toString (same (x, x) andalso same (x, C" ^ last ^ " 1)) ^ \"\\n\")\n"
        | "sig" => "val x = if live then A.C" ^ last ^ " else A.C0\nval _ = print (Int.toString (B.pick x + B.pick x) ^ \"\\n\")\n"
        | "sigopen" => "val x = if live then A.first else A.A1 1\nval _ = print (Int.toString (B.pick x + B.pick x) ^ \"\\n\")\n"
        | "pair" => "val x = if live then C" ^ last ^ " else C0\nval _ = print (Bool.toString (same (x, x) andalso same (x, C0)) ^ \"\\n\")\n"
        | "list" => "val _ = print (Int.toString (length (if live then all else [])) ^ \"\\n\")\n"
        | "missing" => "val x = if live then C0 else C1\nval _ = print (toString x ^ toString x ^ \"\\n\")\n"
        | "sparse" => "val x = if live then C" ^ n2s (sparseLast n) ^ " else C0\nval _ = print (Int.toString (pick x + pick x) ^ \"\\n\")\n"
        | "mixed" => "val x = if live then C" ^ last ^ " 1 else C0\nval _ = print (Int.toString (get x + get x) ^ \"\\n\")\n"
        | "wildfirst" => "val x = if live then C" ^ last ^ " else C0\nval _ = print (Int.toString (f (1, x) + f (1, x)) ^ \"\\n\")\n"
        | _ => raise Usage ("adt: " ^ shape ^ " has no live form")
    in
      sel ^ line
    end

  (* a shape's text: its declarations, then the line that prints *)
  fun smlShape (shape, n) : string list * string =
    let
      val last = n2s (n - 1)
      val h = n div 2
    in
      case shape of
        "decl" => ([decl n], "val _ = print \"decl ok\\n\"\n")
      | "fn" => ([decl n, toString n], "val _ = print (toString C" ^ last ^ " ^ \"\\n\")\n")
      | "args" =>
          (["datatype t = " ^ cons (0, n, SOME "int") ^ "\n",
            "val get = fn " ^ join "\n  | " (List.map (fn i => "C" ^ n2s i ^ " x => x + " ^ n2s i) (range (0, n))) ^ "\n"],
           "val _ = print (Int.toString (get (C" ^ last ^ " 1)) ^ \"\\n\")\n")
      | "ofint" =>
          ([decl n, toString n,
            "val ofInt = fn " ^ join "\n  | " (List.map (fn i => n2s i ^ " => C" ^ n2s i) (range (0, n))) ^ "\n  | _ => C0\n"],
           "val _ = print (toString (ofInt " ^ last ^ ") ^ \"\\n\")\n")
      | "ofstring" =>
          ([decl n, toString n,
            "val ofString = fn " ^ join "\n  | " (List.map (fn i => "\"C" ^ n2s i ^ "\" => C" ^ n2s i) (range (0, n)))
            ^ "\n  | _ => C0\n"],
           "val _ = print (toString (ofString \"C" ^ last ^ "\") ^ \"\\n\")\n")
      | "eq" => ([decl n, "val same = fn (a : t, b) => a = b\n"],
                 "val _ = print (Bool.toString (same (C" ^ last ^ ", C" ^ last ^ ")) ^ \"\\n\")\n")
      | "eqargs" => (["datatype t = " ^ cons (0, n, SOME "int") ^ "\n", "val same = fn (a : t, b) => a = b\n"],
                     "val _ = print (Bool.toString (same (C" ^ last ^ " 1, C" ^ last ^ " 1)) ^ \"\\n\")\n")
      | "sig" =>
          (["signature S = sig\n  datatype t = " ^ cons (0, n, NONE) ^ "\n  val first : t\nend\n",
            "structure A :> S = struct\n  datatype t = " ^ cons (0, n, NONE) ^ "\n  val first = C0\nend\n",
            "functor F (X : S) = struct\n  val pick = fn X.C" ^ last ^ " => 1 | _ => 0\nend\n",
            "structure B = F (A)\n"],
           "val _ = print (Int.toString (B.pick A.C" ^ last ^ ") ^ \"\\n\")\n")
      | "pair" =>
          ([decl n,
            "val same = fn " ^ join "\n  | " (List.map (fn i => "(C" ^ n2s i ^ ", C" ^ n2s i ^ ") => true") (range (0, n)))
            ^ "\n  | _ => false\n"],
           "val _ = print (Bool.toString (same (C" ^ last ^ ", C" ^ last ^ ")) ^ \"\\n\")\n")
      | "list" => ([decl n, "val all = [" ^ join ", " (List.map (fn i => "C" ^ n2s i) (range (0, n))) ^ "]\n"],
                   "val _ = print (Int.toString (length all) ^ \"\\n\")\n")
      | "missing" => ([decl n, toString (n - 1)], "val _ = print (toString C0 ^ \"\\n\")\n")
      | "sparse" =>
          ([decl n, "val pick = fn " ^ join "\n  | " (List.map (fn i => "C" ^ n2s i ^ " => " ^ n2s i) (every5 n)) ^ "\n  | _ => ~1\n"],
           "val _ = print (Int.toString (pick C" ^ n2s (sparseLast n) ^ ") ^ \"\\n\")\n")
      | "mixed" =>
          (["datatype t = " ^ cons (0, h, NONE) ^ " | " ^ cons (h, n, SOME "int") ^ "\n",
            "val get = fn " ^ join "\n  | " (List.map (fn i => "C" ^ n2s i ^ " => " ^ n2s i) (range (0, h))
                                             @ List.map (fn i => "C" ^ n2s i ^ " x => x + " ^ n2s i) (range (h, n))) ^ "\n"],
           "val _ = print (Int.toString (get (C" ^ last ^ " 1)) ^ \"\\n\")\n")
      | "wildfirst" =>
          ([decl n,
            "fun f (x : int, C0) = x\n" ^ String.concat (List.map (fn i => "  | f (x, C" ^ n2s i ^ ") = x + " ^ n2s i ^ "\n") (range (1, n)))],
           "val _ = print (Int.toString (f (1, C" ^ last ^ ")) ^ \"\\n\")\n")
      | "sigopen" =>
          let
            (* the first min (200, N) of the signature's abstract type, named
               A_i so that their tags, by name, come first *)
            val k = Int.min (200, n)
            val dt = join " | " (List.map (fn i => "A" ^ n2s i ^ " of a") (range (0, k))
                                 @ List.map (fn i => "C" ^ n2s i ^ " of int") (range (0, n - k)))
          in
            (["signature S = sig\n  type a\n  datatype t = " ^ dt ^ "\n  val first : t\nend\n",
              "structure A : S = struct\n  type a = int\n  datatype t = " ^ dt ^ "\n  val first = A0 1\nend\n",
              "functor F (X : S) = struct\n  val pick = fn X.A0 _ => 1 | _ => 0\nend\n",
              "structure B = F (A)\n"],
             "val _ = print (Int.toString (B.pick A.first) ^ \"\\n\")\n")
          end
      | _ => raise Usage ("adt: unknown shape " ^ shape)
    end

  (* E3's drivers: the dispatch of KIND over N, K times *)
  fun drive (kind, n) : string =
    let
      (* the values, as list literals of at most 1000, made into a vector *)
      fun chunks items =
        let
          fun go (_, []) = []
            | go (c, xs) =
                let val here = List.take (xs, Int.min (1000, length xs))
                in ("k" ^ n2s c, "val k" ^ n2s c ^ " = [" ^ join ", " here ^ "]\n") :: go (c + 1, List.drop (xs, length here)) end
          val parts = go (0, items)
        in
          String.concat (List.map #2 parts) ^ "val all = Vector.fromList (List.concat [" ^ join ", " (List.map #1 parts) ^ "])\n"
        end
      val names = List.map (fn i => "C" ^ n2s i)
      val (n, body) =
        case kind of
          "fn" => (n, decl n ^ toString n ^ chunks (names (range (0, n))) ^ "fun f i = size (toString (Vector.sub (all, i)))\n")
        | "sparse" =>
            (n, decl n ^ "val pick = fn " ^ join "\n  | " (List.map (fn i => "C" ^ n2s i ^ " => " ^ n2s i) (every5 n)) ^ "\n  | _ => ~1\n"
                ^ chunks (names (range (0, n))) ^ "fun f i = pick (Vector.sub (all, i))\n")
        | "args" =>
            (n, "datatype t = " ^ cons (0, n, SOME "int") ^ "\n"
                ^ "val get = fn " ^ join "\n  | " (List.map (fn i => "C" ^ n2s i ^ " x => x + " ^ n2s i) (range (0, n))) ^ "\n"
                ^ chunks (List.map (fn i => "C" ^ n2s i ^ " " ^ n2s i) (range (0, n))) ^ "fun f i = get (Vector.sub (all, i))\n")
        | "mixed" =>
            let val h = n div 2
            in
              (n, "datatype t = " ^ cons (0, h, NONE) ^ " | " ^ cons (h, n, SOME "int") ^ "\n"
                  ^ "val get = fn " ^ join "\n  | " (List.map (fn i => "C" ^ n2s i ^ " => " ^ n2s i) (range (0, h))
                                                     @ List.map (fn i => "C" ^ n2s i ^ " x => x + " ^ n2s i) (range (h, n))) ^ "\n"
                  ^ chunks (names (range (0, h)) @ List.map (fn i => "C" ^ n2s i ^ " " ^ n2s i) (range (h, n)))
                  ^ "fun f i = get (Vector.sub (all, i))\n")
            end
        | "ofint" =>
            (n, decl n ^ "val ofInt = fn " ^ join "\n  | " (List.map (fn i => n2s i ^ " => C" ^ n2s i) (range (0, n))) ^ "\n  | _ => C0\n"
                ^ "fun f i = case ofInt i of C0 => 1 | _ => 0\n")
        | "ofstring" =>
            (n, decl n ^ "val ofString = fn " ^ join "\n  | " (List.map (fn i => "\"C" ^ n2s i ^ "\" => C" ^ n2s i) (range (0, n)))
                ^ "\n  | _ => C0\n"
                ^ "val strs = Vector.tabulate (" ^ n2s n ^ ", fn i => \"C\" ^ Int.toString i)\n"
                ^ "fun f i = case ofString (Vector.sub (strs, i)) of C0 => 1 | _ => 0\n")
        | "ofchar" =>
            let
              val n = Int.min (n, 256)
              fun code i = StringCvt.padLeft #"0" 3 (n2s i)
            in
              (n, decl n ^ "val ofChar = fn " ^ join "\n  | " (List.map (fn i => "#\"\\" ^ code i ^ "\" => C" ^ n2s i) (range (0, n)))
                  ^ "\n  | _ => C0\n"
                  ^ "val chars = Vector.tabulate (" ^ n2s n ^ ", Char.chr)\n"
                  ^ "fun f i = case ofChar (Vector.sub (chars, i)) of C0 => 1 | _ => 0\n")
            end
        | _ => raise Usage ("adt: unknown driver drive-" ^ kind)
    in
      body ^ "val n = " ^ n2s n ^ "\n"
      ^ "fun lcg x = (x * 1103515245 + 12345) mod 2147483648\n"
      ^ "fun loop (i, x, acc) = if i = 0 then acc\n"
      ^ "  else let val x = lcg x in loop (i - 1, x, acc + f ((x div 65536) mod n)) end\n"
      ^ "val k = case CommandLine.arguments () of a :: _ => valOf (Int.fromString a) | [] => 1000000\n"
      ^ "val _ = print (Int.toString (loop (k, 42, 0)) ^ \"\\n\")\n"
    end

  fun sml (shape, n, live) : string =
    if String.isPrefix "drive-" shape then
      if live then raise Usage "adt: a driver has no live form"
      else drive (String.extract (shape, size "drive-", NONE), n)
    else
      let val (decs, printing) = smlShape (shape, n)
      in String.concat decs ^ (if live andalso shape <> "decl" then livePrint (shape, n) else printing) end

  (* ---- Haskell ---- *)

  val classes = ["Eq", "Ord", "Enum", "Bounded", "Show", "Read", "Ix"]
  (* the superclasses the Report needs of a class derived *)
  fun superclasses "Ord" = ["Eq"]
    | superclasses "Ix" = ["Eq", "Ord"]
    | superclasses _ = []
  fun member (x, xs) = List.exists (fn y => y = x) xs

  fun haskell (shape, n, deriving, ghc, live) : string =
    let
      val last = n2s (n - 1)
      val () = List.app (fn c => if member (c, classes) then () else raise Usage ("adt: --deriving takes " ^ join "," classes)) deriving
      val () = if member (shape, ["strict", "seq"]) andalso not (null deriving) then raise Usage ("adt: " ^ shape ^ " takes no --deriving")
               else ()
      (* strict's and seq's N Bools, each b *)
      fun bools b = String.concat (List.map (fn _ => " " ^ b) (range (0, n)))
      val named = if member (shape, ["eq", "eqargs"]) andalso not (member ("Eq", deriving)) then deriving @ ["Eq"] else deriving
      val wanted = named @ List.concat (List.map superclasses named)
      val derived = List.filter (fn c => member (c, wanted)) classes
      val clause = if null derived then "" else " deriving (" ^ join ", " derived ^ ")"
      fun hdecl body = "data T = " ^ body ^ clause ^ "\n\n"
      fun hcons (from, k) = join " | " (List.map (fn i => "C" ^ n2s i ^ " Int") (range (from, k)))
      fun htoString m =
        "toString :: T -> String\n" ^ String.concat (List.map (fn i => "toString C" ^ n2s i ^ " = \"C" ^ n2s i ^ "\"\n") (range (0, m))) ^ "\n"
      val nullary = not (member (shape, ["args", "eqargs", "record", "mixed"]))
      (* the value each class is used on once: with live, the live value
         where it is a nullary T, so that no optimiser folds the use away *)
      val xlive = live andalso member (shape, ["decl", "fn", "case", "eq", "pair", "missing", "sparse"])
      val v = if xlive then "x"
              else if shape = "record" then "(C" ^ last ^ " { f = 1 })"
              else if nullary then "C" ^ last else "(C" ^ last ^ " 1)"
      fun has c = member (c, named)
      val uses =
        (if has "Eq" andalso not (member (shape, ["eq", "eqargs"])) then ["show (" ^ v ^ " == " ^ v ^ ")"] else [])
        @ (if has "Ord" then ["show (compare " ^ v ^ " " ^ v ^ ")"] else [])
        @ (if nullary then
             (if has "Enum" then ["show (fromEnum (toEnum " ^ (if xlive then "(fromEnum x)" else last) ^ " :: T))"] else [])
             @ (if has "Bounded" then ["(case (maxBound :: T) of { C" ^ last ^ " -> \"max ok\"; _ -> \"max wrong\" })"] else [])
             @ (if has "Read" then
                  ["(case (read " ^ (if xlive then "(if null args then \"C" ^ last ^ "\" else \"C0\")" else "\"C" ^ last ^ "\"")
                   ^ " :: T) of { C" ^ last ^ " -> \"read ok\"; _ -> \"read wrong\" })"]
                else [])
             @ (if has "Ix" then ["show (index (C0, C" ^ last ^ ") " ^ (if xlive then "x" else "C" ^ last) ^ ")"] else [])
           else [])
        @ (if has "Show" then ["show " ^ v] else [])
      (* with live, the value x, and what main prints of it *)
      val lives =
        case shape of
          "decl" => SOME ("C" ^ last, "C0", "\"decl ok\"")
        | "fn" => SOME ("C" ^ last, "C0", "toString x ++ toString x")
        | "case" => SOME ("C" ^ last, "C0", "toString x ++ toString x")
        | "args" => SOME ("C" ^ last ^ " 1", "C0 0", "show (get x + get x)")
        | "ofint" => SOME (last, "0", "toString (ofInt x) ++ toString (ofInt x)")
        | "ofstring" => SOME ("\"C" ^ last ^ "\"", "\"C0\"", "toString (ofString x) ++ toString (ofString x)")
        | "eq" => SOME ("C" ^ last, "C0", "show (same x x && same x C" ^ last ^ ")")
        | "eqargs" => SOME ("C" ^ last ^ " 1", "C0 0", "show (same x x && same x (C" ^ last ^ " 1))")
        | "pair" => SOME ("C" ^ last, "C0", "show (same x x && same x C0)")
        | "list" => SOME ("allT", "[]", "show (length x)")
        | "missing" => SOME ("C0", "C1", "toString x ++ toString x")
        | "sparse" => SOME ("C" ^ n2s (sparseLast n), "C0", "show (pick x + pick x)")
        | "mixed" => SOME ("C" ^ last ^ " 1", "C0", "show (get x + get x)")
        | "record" => SOME ("C" ^ last ^ " { f = 1 }", "C0 { f = 0 }", "show (get (set x) + get x)")
        | "strict" => SOME ("True", "False", "show (get (C" ^ bools "x" ^ "))")
        | "seq" => SOME ("True", "False", "show (f" ^ bools "x" ^ " 0)")
        | _ => NONE
      fun hmain expr =
        case (live, lives) of
          (true, SOME (yes, no, e)) =>
            "main :: IO ()\nmain = do\n  args <- getArgs\n  let x = if null args then " ^ yes ^ " else " ^ no ^ "\n  putStrLn ("
            ^ join " ++ \" \" ++ " (e :: uses) ^ ")\n"
        | _ => "main :: IO ()\nmain = putStrLn (" ^ join " ++ \" \" ++ " (expr :: uses) ^ ")\n"
      val conses = cons (0, n, NONE)
      val body =
        case shape of
          "decl" => hdecl conses ^ hmain "\"decl ok\""
        | "fn" => hdecl conses ^ htoString n ^ hmain ("toString C" ^ last)
        | "case" =>
            hdecl conses ^ "toString :: T -> String\ntoString x = case x of\n"
            ^ String.concat (List.map (fn i => "  C" ^ n2s i ^ " -> \"C" ^ n2s i ^ "\"\n") (range (0, n))) ^ "\n"
            ^ hmain ("toString C" ^ last)
        | "args" =>
            hdecl (hcons (0, n)) ^ "get :: T -> Int\n"
            ^ String.concat (List.map (fn i => "get (C" ^ n2s i ^ " x) = x + " ^ n2s i ^ "\n") (range (0, n))) ^ "\n"
            ^ hmain ("show (get (C" ^ last ^ " 1))")
        | "ofint" =>
            hdecl conses ^ htoString n ^ "ofInt :: Int -> T\n"
            ^ String.concat (List.map (fn i => "ofInt " ^ n2s i ^ " = C" ^ n2s i ^ "\n") (range (0, n))) ^ "ofInt _ = C0\n\n"
            ^ hmain ("toString (ofInt " ^ last ^ ")")
        | "ofstring" =>
            hdecl conses ^ htoString n ^ "ofString :: String -> T\n"
            ^ String.concat (List.map (fn i => "ofString \"C" ^ n2s i ^ "\" = C" ^ n2s i ^ "\n") (range (0, n))) ^ "ofString _ = C0\n\n"
            ^ hmain ("toString (ofString \"C" ^ last ^ "\")")
        | "eq" => hdecl conses ^ "same :: T -> T -> Bool\nsame a b = a == b\n\n" ^ hmain ("show (same C" ^ last ^ " C" ^ last ^ ")")
        | "eqargs" =>
            hdecl (hcons (0, n)) ^ "same :: T -> T -> Bool\nsame a b = a == b\n\n"
            ^ hmain ("show (same (C" ^ last ^ " 1) (C" ^ last ^ " 1))")
        | "pair" =>
            hdecl conses ^ "same :: T -> T -> Bool\n"
            ^ String.concat (List.map (fn i => "same C" ^ n2s i ^ " C" ^ n2s i ^ " = True\n") (range (0, n))) ^ "same _ _ = False\n\n"
            ^ hmain ("show (same C" ^ last ^ " C" ^ last ^ ")")
        | "list" =>
            hdecl conses ^ "allT :: [T]\nallT = [" ^ join ", " (List.map (fn i => "C" ^ n2s i) (range (0, n))) ^ "]\n\n"
            ^ hmain "show (length allT)"
        | "missing" => hdecl conses ^ htoString (n - 1) ^ hmain "toString C0"
        | "sparse" =>
            hdecl conses ^ "pick :: T -> Int\n"
            ^ String.concat (List.map (fn i => "pick C" ^ n2s i ^ " = " ^ n2s i ^ "\n") (every5 n)) ^ "pick _ = -1\n\n"
            ^ hmain ("show (pick C" ^ n2s (sparseLast n) ^ ")")
        | "mixed" =>
            let val h = n div 2
            in
              hdecl (cons (0, h, NONE) ^ " | " ^ hcons (h, n)) ^ "get :: T -> Int\n"
              ^ String.concat (List.map (fn i => "get C" ^ n2s i ^ " = " ^ n2s i ^ "\n") (range (0, h)))
              ^ String.concat (List.map (fn i => "get (C" ^ n2s i ^ " x) = x + " ^ n2s i ^ "\n") (range (h, n))) ^ "\n"
              ^ hmain ("show (get (C" ^ last ^ " 1))")
            end
        | "record" =>
            hdecl (join " | " (List.map (fn i => "C" ^ n2s i ^ " { f :: Int }") (range (0, n))))
            ^ "get :: T -> Int\nget = f\n\nset :: T -> T\nset x = x { f = 2 }\n\n"
            ^ hmain ("show (get (set (C" ^ last ^ " { f = 1 })))")
        | "strict" =>
            hdecl ("C" ^ bools "!Bool") ^ "get :: T -> Bool\nget (C x" ^ String.concat (List.map (fn _ => " _") (range (1, n)))
            ^ ") = x\n\n" ^ hmain ("show (get (C" ^ bools "True" ^ "))")
        | "seq" =>
            "f :: " ^ String.concat (List.map (fn _ => "Bool -> ") (range (0, n))) ^ "Int -> Int\nf"
            ^ String.concat (List.map (fn i => " b" ^ n2s i) (range (0, n))) ^ " k = "
            ^ String.concat (List.map (fn i => "b" ^ n2s i ^ " `seq` ") (range (0, n))) ^ "k + 1\n\n"
            ^ hmain ("show (f" ^ bools "True" ^ " 0)")
        | _ => raise Usage ("adt: unknown shape " ^ shape ^ " for haskell")
    in
      "module Main (main) where\n\n"
      ^ (if live then (if ghc then "import System.Environment (getArgs)\n\n" else "import System (getArgs)\n\n") else "")
      ^ (if member ("Ix", derived) then (if ghc then "import Data.Ix\n\n" else "import Ix\n\n") else "")
      ^ body
    end

  val usage = "adt SHAPE N [live] [--lang sml|haskell] [--deriving CLASSES] [--ghc]"

  (* the program of SHAPE at N, as the command line asks *)
  fun generate (args : string list) : string =
    let
      fun parse ([], lang, deriving, ghc, rest) = (lang, deriving, ghc, List.rev rest)
        | parse ("--lang" :: l :: more, _, deriving, ghc, rest) = parse (more, l, deriving, ghc, rest)
        | parse ("--deriving" :: cs :: more, lang, _, ghc, rest) =
            parse (more, lang, List.filter (fn c => c <> "") (String.fields (fn c => c = #",") cs), ghc, rest)
        | parse ("--ghc" :: more, lang, deriving, _, rest) = parse (more, lang, deriving, true, rest)
        | parse (a :: more, lang, deriving, ghc, rest) = parse (more, lang, deriving, ghc, a :: rest)
      val (lang, deriving, ghc, rest) = parse (args, "sml", [], false, [])
      val (shape, n, live) =
        case rest of
          [s, n] => (s, integer n, false)
        | [s, n, "live"] => (s, integer n, true)
        | _ => raise Usage usage
      val () = need (n >= 2, "adt: N is at least 2")
    in
      case lang of
        "sml" => if null deriving andalso not ghc then sml (shape, n, live)
                 else raise Usage "adt: --deriving and --ghc are for --lang haskell"
      | "haskell" => haskell (shape, n, deriving, ghc, live)
      | _ => raise Usage "adt: the languages are sml and haskell"
    end

  fun main args = (say (generate args); 0)
end
