(* libraries: test/unit unicode *)
(* Script (UAX #24), Script_Extensions, Joining_Type, and Unicode Blocks tests
   against Unicode 18.0.0 Scripts.txt, ScriptExtensions.txt,
   PropertyValueAliases.txt, DerivedJoiningType.txt, and Blocks.txt in
   tests/lib/unicode.
   Run from the top of the tree. *)
structure ScriptTest =
struct
  val top = 0x110000

  fun hex s = valOf (StringCvt.scanString (Int.scan StringCvt.HEX) s)
  fun trim s = String.concatWith " " (String.tokens Char.isSpace s)

  fun splitRange s =
    let
      val n = String.size s
      fun findDots i =
        if i + 1 >= n then NONE
        else if String.sub (s, i) = #"." andalso String.sub (s, i + 1) = #"." then SOME i
        else findDots (i + 1)
    in
      case findDots 0 of
        NONE => let val c = hex s in (c, c) end
      | SOME i => (hex (String.substring (s, 0, i)), hex (String.extract (s, i + 2, NONE)))
    end

  fun dataLines file =
    let
      val f = TextIO.openIn ("tests/lib/unicode/" ^ file)
      fun loop acc =
        case TextIO.inputLine f of
          NONE => List.rev acc
        | SOME line =>
            let val body = case String.fields (fn c => c = #"#") line of b :: _ => trim b | [] => ""
            in
              if body = "" then loop acc
              else loop (List.map trim (String.fields (fn c => c = #";") body) :: acc)
            end
    in
      loop [] before TextIO.closeIn f
    end

  fun sortStrs xs =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) = if String.<= (x, y) then x :: merge (xs, y :: ys) else y :: merge (x :: xs, ys)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              fun split ([], a, b) = (a, b)
                | split ([x], a, b) = (x :: a, b)
                | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
              val (a, b) = split (ys, [], [])
            in merge (sort a, sort b) end
    in
      sort xs
    end

  fun testScriptsAndExtAll () =
    let
      val aliases = ref [] : (string * string) list ref
      val () = List.app (fn fs =>
        case fs of
          "sc" :: short :: long :: rest =>
            List.app (fn nm => aliases := (nm, short) :: !aliases) (long :: rest)
        | _ => ()) (dataLines "PropertyValueAliases.txt")
      fun toShort long =
        case List.find (fn (nm, _) => nm = long) (!aliases) of
          SOME (_, s) => s
        | NONE => raise Fail ("unknown script alias: " ^ long)

      val wantSc = Array.array (top, "Zzzz")
      val () = List.app (fn fs =>
        case fs of
          rng :: long :: _ =>
            let
              val (a, b) = splitRange rng
              val sc = toShort long
              fun go i = if i > b then () else (Array.update (wantSc, i, sc); go (i + 1))
            in go a end
        | _ => raise Fail "bad Scripts.txt line") (dataLines "Scripts.txt")

      val wantExt = Array.array (top, NONE) : string list option array
      val () = List.app (fn fs =>
        case fs of
          rng :: toks :: _ =>
            let
              val (a, b) = splitRange rng
              val scs = sortStrs (String.tokens Char.isSpace toks)
              fun go i = if i > b then () else (Array.update (wantExt, i, SOME scs); go (i + 1))
            in go a end
        | _ => raise Fail "bad ScriptExtensions.txt line") (dataLines "ScriptExtensions.txt")

      fun checkSc i =
        if i >= top then true
        else
          let
            val w = Array.sub (wantSc, i)
            val wExt = case Array.sub (wantExt, i) of SOME xs => xs | NONE => [w]
          in
            Script.script i = w
            andalso Script.scriptExtensions i = wExt
            andalso checkSc (i + 1)
          end
    in
      Expect.that ("Script.script and Script.scriptExtensions match UCD for all 0..0x10FFFF", checkSc 0);
      Expect.that ("Script out-of-range",
                   Script.script ~1 = "Zzzz" andalso Script.script 0x110000 = "Zzzz"
                   andalso Script.scriptExtensions ~1 = ["Zzzz"])
    end

  fun parseJt s =
    case s of
      "U" => Script.JoinU | "C" => Script.JoinC | "T" => Script.JoinT
    | "L" => Script.JoinL | "R" => Script.JoinR | "D" => Script.JoinD
    | _ => raise Fail ("unknown Joining_Type: " ^ s)

  fun testJoiningAll () =
    let
      val want = Array.array (top, Script.JoinU)
      val () = List.app (fn fs =>
        case fs of
          rng :: jtS :: _ =>
            let
              val (a, b) = splitRange rng
              val jt = parseJt jtS
              fun go i = if i > b then () else (Array.update (want, i, jt); go (i + 1))
            in go a end
        | _ => raise Fail "bad DerivedJoiningType.txt line") (dataLines "DerivedJoiningType.txt")
      fun checkAll i =
        if i >= top then true
        else Script.joiningType i = Array.sub (want, i) andalso checkAll (i + 1)
    in
      Expect.that ("Script.joiningType matches DerivedJoiningType.txt for all 0..0x10FFFF", checkAll 0);
      Expect.that ("Script.joiningType out-of-range",
                   Script.joiningType ~1 = Script.JoinU andalso Script.joiningType 0x110000 = Script.JoinU)
    end

  fun testBlocksAll () =
    let
      val rows = List.map (fn fs =>
        case fs of
          rng :: name :: _ => let val (a, b) = splitRange rng in (name, a, b) end
        | _ => raise Fail "bad Blocks.txt line") (dataLines "Blocks.txt")
      val blkVec = Script.blocks ()
      val allMatch =
        Vector.length blkVec = length rows
        andalso List.all (fn (name, a, b) =>
          Script.blockRange name = SOME (a, b)
          andalso Script.block a = SOME name
          andalso Script.block b = SOME name) rows
    in
      Expect.that ("Script.blocks and blockRange match all 353 Blocks.txt entries", allMatch);
      Expect.that ("UAX #44 LM2 loose block matching",
                   Script.blockRange "basic_latin" = SOME (0x0000, 0x007F)
                   andalso Script.blockRange "Basic\tLatin" = SOME (0x0000, 0x007F)
                   andalso Script.blockRange "Latin-1Supplement" = SOME (0x0080, 0x00FF)
                   andalso Script.blockRange "NoSuchBlock" = NONE);
      Expect.that ("resolveScripts adopts concrete script and pairs brackets",
                   Script.resolveScripts (Vector.fromList [0x03B1, 0x20, 0x03B2]) = Vector.fromList ["Grek", "Grek", "Grek"]
                   andalso Script.resolveScripts (Vector.fromList [0x03B1, 0x28, 0x0430, 0x29]) = Vector.fromList ["Grek", "Grek", "Cyrl", "Grek"]);
      Expect.that ("resolveScripts preserves open brackets across unmatched close and propagates to trailing punctuation",
                   Script.resolveScripts (Vector.fromList [0x03B1, 0x28, 0x5D, 0x0430, 0x29, 0x2E])
                   = Vector.fromList ["Grek", "Grek", "Grek", "Cyrl", "Grek", "Grek"]);
      Expect.that ("resolveScripts handles deep brackets + many unmatched closers in O(n)",
                   let
                     val v = Vector.tabulate (1000, fn i => if i < 500 then 0x28 else 0x5D)
                     val r = Script.resolveScripts v
                   in Vector.length r = 1000 andalso Vector.sub (r, 0) = "Latn" end)
    end

  val tests =
    Test.describe "unicode/script"
      [Test.it "version" (fn () => Expect.that ("18.0.0", Script.version = "18.0.0")),
       Test.it "scripts-and-extensions-all" testScriptsAndExtAll,
       Test.it "joining-type-all" testJoiningAll,
       Test.it "blocks-and-resolve" testBlocksAll]
end

structure ScriptMain = Main (struct val name = "unicode/script" val tests = ScriptTest.tests end)
val () = ScriptMain.main ()
