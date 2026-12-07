(* Frozen independent input/oracle data, with source digests. The rendering
   code is SML; cryptographic expectations stay independently established. *)
structure GenerateFixtures =
struct
  open MeasureCommon
  val directory=fromRoot "tools/generate/data"
  fun manifest ()=readJson (directory ^ "/fixtures.json")
  fun verified name =
    let val path=directory ^ "/" ^ name val expected=text (field name (field "sha256" (manifest ())))
    in need (hash path=expected,"generator input digest differs: " ^ name);read path end
  fun bytes text=case Hex.toBytes text of SOME s => s | NONE => raise Failed "invalid fixture hexadecimal"
  fun literal text="\"" ^ String.translate (fn c => if c = #"\"" orelse c = #"\\" then "\\" ^ str c
        else if Char.ord c>=32 andalso Char.ord c<127 then str c else "\\" ^ StringCvt.padLeft #"0" 3 (Int.toString (Char.ord c))) text ^ "\""
  fun entities [] =
    let val rows=List.map (fn line => case tabs line of [name,value] => (name,bytes value) | _ => raise Failed "invalid named entity input") (lines (verified "html-entities-v1.tsv"))
        val rows=sorted (fn ((a,_),(b,_)) => a<b) rows
        val version=text (field "python_version" (manifest ()))
        val ()=need (length rows=2125,"named entity input count differs")
        val output="(* The named character references of HTML5 and the UTF-8 of what each\n   stands for, by name, from Python " ^ version ^ "'s html.entities.html5;\n   written by scripts/gen-entities.py. *)\nstructure MarkdownEntities =\nstruct\n  val table : (string * string) vector = Vector.fromList [\n" ^
             String.concatWith ",\n" (List.map (fn (name,value) => "    (" ^ literal name ^ ", " ^ literal value ^ ")") rows) ^ "]\nend\n"
    in say output;0 end
    | entities _=raise Usage "entities (writes MarkdownEntities to stdout)"
  fun xmlEntities [] =
    let
      fun safeName s =
        CharVector.all (fn c =>
          let val k = Char.ord c
          in k >= 33 andalso k < 127 andalso c <> #"," andalso c <> #";" andalso c <> #"\"" andalso c <> #"\\" end) s
      fun parseRow line =
        case tabs line of
          [name, bareHex, xmlHex, maskStr] =>
            let
              val () = need (safeName name, "unsafe xml entity name: " ^ name)
              val _ = bytes bareHex
              val xmlField = if xmlHex = "-" then "" else (ignore (bytes xmlHex); xmlHex)
              val mask = case Int.fromString maskStr of SOME m => m | NONE => raise Failed ("invalid entity mask: " ^ maskStr)
              val () = need (mask >= 0, "negative entity mask: " ^ maskStr)
            in (name, bareHex, xmlField, mask) end
        | _ => raise Failed "invalid xml entity input row"
      val rows = List.map parseRow (lines (verified "xml-entities-v1.tsv"))
      val rows = sorted (fn ((a, _, _, _), (b, _, _, _)) => a < b) rows
      val expectedCount = case Int.fromString (IntInf.toString (case Json.toIntInf (field "xml_entities" (manifest ())) of SOME n => n | NONE => raise Failed "missing xml_entities count")) of SOME n => n | NONE => raise Failed "bad count"
      val edition = text (field "xml_entities_edition" (manifest ()))
      val () = need (length rows = expectedCount, "xml entity input count differs")
      val payload =
        String.concat
          (List.map (fn (name, bareHex, xmlField, mask) =>
             name ^ "," ^ bareHex ^ "," ^ xmlField ^ "," ^ Int.fmt StringCvt.HEX mask ^ ";") rows)
      fun wrapLines (s, width) =
        let
          val n = size s
          fun go (i, acc) =
            if i >= n then List.rev acc
            else
              let val len = Int.min (width, n - i)
              in go (i + len, String.substring (s, i, len) :: acc) end
        in
          case go (0, []) of
            [] => "    \"\""
          | lines' => "    \"" ^ String.concatWith "\\\n    \\" lines' ^ "\""
        end
      val output =
        "(* W3C XML Entity Definitions for Characters (" ^ edition ^ "),\n" ^
        "   generated from tools/generate/data/xml-entities-v1.tsv by\n" ^
        "   bin/rune-generate xml-entities. *)\n" ^
        "structure EntitiesData =\nstruct\n" ^
        "  val version : string = " ^ literal edition ^ "\n\n" ^
        "  fun once (build : unit -> 'a) : unit -> 'a =\n" ^
        "    let val made = ref NONE\n" ^
        "    in fn () => case !made of SOME v => v | NONE => let val v = build () in made := SOME v; v end end\n\n" ^
        "  fun hexDigit c =\n" ^
        "    let val k = Char.ord c\n" ^
        "    in\n" ^
        "      if k >= 48 andalso k <= 57 then k - 48\n" ^
        "      else if k >= 65 andalso k <= 70 then k - 55\n" ^
        "      else k - 87\n" ^
        "    end\n\n" ^
        "  fun hexBytes (s : string, a : int, b : int) : string =\n" ^
        "    let\n" ^
        "      val len = (b - a) div 2\n" ^
        "      fun ch i =\n" ^
        "        let\n" ^
        "          val hi = hexDigit (String.sub (s, a + 2 * i))\n" ^
        "          val lo = hexDigit (String.sub (s, a + 2 * i + 1))\n" ^
        "        in Char.chr (hi * 16 + lo) end\n" ^
        "    in CharVector.tabulate (len, ch) end\n\n" ^
        "  fun hexWord (s : string, a : int, b : int) : word =\n" ^
        "    let\n" ^
        "      fun go (i, acc) =\n" ^
        "        if i >= b then acc\n" ^
        "        else go (i + 1, Word.+ (Word.<< (acc, 0w4), Word.fromInt (hexDigit (String.sub (s, i)))))\n" ^
        "    in go (a, 0w0) end\n\n" ^
        "  fun decode (s : string) () : (string * string * string * word) vector =\n" ^
        "    let\n" ^
        "      val n = String.size s\n" ^
        "      fun scan (i, sep) =\n" ^
        "        if String.sub (s, i) = sep then i else scan (i + 1, sep)\n" ^
        "      fun go (i, acc) =\n" ^
        "        if i >= n then Vector.fromList (List.rev acc)\n" ^
        "        else\n" ^
        "          let\n" ^
        "            val c1 = scan (i, #\",\")\n" ^
        "            val name = String.substring (s, i, c1 - i)\n" ^
        "            val c2 = scan (c1 + 1, #\",\")\n" ^
        "            val bare = hexBytes (s, c1 + 1, c2)\n" ^
        "            val c3 = scan (c2 + 1, #\",\")\n" ^
        "            val xmlVal = if c3 = c2 + 1 then bare else hexBytes (s, c2 + 1, c3)\n" ^
        "            val c4 = scan (c3 + 1, #\";\")\n" ^
        "            val mask = hexWord (s, c3 + 1, c4)\n" ^
        "          in go (c4 + 1, (name, bare, xmlVal, mask) :: acc) end\n" ^
        "    in go (0, []) end\n\n" ^
        "  val table : unit -> (string * string * string * word) vector = once (decode\n" ^
        wrapLines (payload, 72) ^ ")\nend\n"
    in say output; 0 end
    | xmlEntities _ = raise Usage "xml-entities (writes EntitiesData to stdout)"
  fun digest [] =
    let val rows=List.map (String.tokens Char.isSpace) (lines (verified "digest-vectors-v1.tsv"))
        val ()=need (length rows=134,"digest oracle vector count differs")
        fun row values=case values of [message,key,digest,mac] =>
             let fun hex "-"="-" | hex s=Hex.fromBytes (bytes s)
                 val ()=need (size digest=64 andalso size mac=64,"invalid SHA256/HMAC oracle field")
             in String.concatWith " " (List.map hex [message,key,digest,mac]) ^ "\n" end
          | _ => raise Failed "invalid independent digest vector"
    in say (String.concat (List.map row rows));0 end
    | digest _=raise Usage "digest-vectors (writes independently frozen vectors to stdout)"
end
