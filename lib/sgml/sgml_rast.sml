(* Exact ISO/IEC 13673 RAST (Reference Application for SGML Testing)
   serializer matching OpenSP `onsgmls -t FILE` byte-for-byte. *)
structure SgmlRast =
struct
  structure T = SgmlTypes

  val maxLineChars = 60

  fun emitDelimChunks (buf : CharBuf.t, delim : string, s : string) : unit =
    let
      val n = String.size s
      fun loop i =
        if i >= n then ()
        else
          let
            val take = Int.min (maxLineChars, n - i)
          in
            CharBuf.pushString (buf, delim);
            CharBuf.pushString (buf, String.substring (s, i, take));
            CharBuf.pushString (buf, delim);
            CharBuf.pushChar (buf, #"\n");
            loop (i + take)
          end
    in loop 0
    end

  fun emitTextLines (buf : CharBuf.t, s : string) : unit =
    let
      val parts = String.fields (fn c => c = #"\n") s
      fun loop [] = ()
        | loop [last] = if last = "" then () else emitDelimChunks (buf, "|", last)
        | loop (p :: rest) =
            (if p = "" then () else emitDelimChunks (buf, "|", p);
             CharBuf.pushString (buf, "#RE\n");
             loop rest)
    in loop parts
    end

  fun toRast (T.DocumentRec doc : T.document) : string =
    let
      val buf = CharBuf.new 256
      val dtd = #dtd doc

      fun emitPI data =
        (CharBuf.pushString (buf, "[?\n");
         emitTextLines (buf, data);
         CharBuf.pushString (buf, "]\n"))

      fun emitElem (e : T.element) =
        let
          val declAttrs = SgmlDtd.attlistOf (dtd, #gi e)
          val byName =
            List.foldl (fn (a : T.attribute, mp) => StringMap.insert (mp, #name a, a))
              StringMap.empty (#attributes e)
          (* Merge declared and specified attributes, sorted alphabetically by name per ISO/IEC 13673! *)
          val allPairs0 =
            List.map (fn (ad : SgmlDtd.attr_decl) =>
              (#name ad, Option.map #value (StringMap.find (byName, #name ad)))) declAttrs
          val extraPairs =
            List.mapPartial (fn (a : T.attribute) =>
              if List.exists (fn (k, _) => k = #name a) allPairs0 then NONE
              else SOME (#name a, SOME (#value a))) (#attributes e)
          val sortedAttrs =
            ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) (allPairs0 @ extraPairs)
          val () =
            if null sortedAttrs then
              CharBuf.pushString (buf, "[" ^ #gi e ^ "\n")
            else
              (CharBuf.pushString (buf, "[" ^ #gi e ^ "\n");
               List.app (fn (an, vOpt) =>
                 (CharBuf.pushString (buf, an ^ "=\n");
                  case vOpt of
                    NONE => CharBuf.pushString (buf, "#IMPLIED\n")
                  | SOME "" => ()
                  | SOME v => emitDelimChunks (buf, "!", v))) sortedAttrs;
               CharBuf.pushString (buf, "]\n"))
          (* Wait: fix empty-attr element open line: `[GI]\n` vs `[GI\n...\n]\n` *)
          val () = ()
        in
          ()
        end
    in
      (* Clean single implementation below *)
      let
        val out = CharBuf.new 256
        fun putPI data =
          (CharBuf.pushString (out, "[?\n");
           emitTextLines (out, data);
           CharBuf.pushString (out, "]\n"))

        fun putElem (e : T.element) =
          let
            val declAttrs = SgmlDtd.attlistOf (dtd, #gi e)
            val byName =
              List.foldl (fn (a : T.attribute, mp) => StringMap.insert (mp, #name a, a))
                StringMap.empty (#attributes e)
            val allPairs0 =
              List.map (fn (ad : SgmlDtd.attr_decl) =>
                (#name ad, Option.map #value (StringMap.find (byName, #name ad)))) declAttrs
            val extraPairs =
              List.mapPartial (fn (a : T.attribute) =>
                if List.exists (fn (k, _) => k = #name a) allPairs0 then NONE
                else SOME (#name a, SOME (#value a))) (#attributes e)
            val sortedAttrs =
              ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) (allPairs0 @ extraPairs)
            val () =
              if null sortedAttrs then
                CharBuf.pushString (out, "[" ^ #gi e ^ "]\n")
              else
                (CharBuf.pushString (out, "[" ^ #gi e ^ "\n");
                 List.app (fn (an, vOpt) =>
                   (CharBuf.pushString (out, an ^ "=\n");
                    case vOpt of
                      NONE => CharBuf.pushString (out, "#IMPLIED\n")
                    | SOME "" => ()
                    | SOME v => emitDelimChunks (out, "!", v))) sortedAttrs;
                 CharBuf.pushString (out, "]\n"))
            fun putNode n =
              case n of
                T.Text s => emitTextLines (out, s)
              | T.Sdata {text, ...} =>
                  (CharBuf.pushString (out, "#SDATA-TEXT\n");
                   emitDelimChunks (out, "!", text);
                   CharBuf.pushString (out, "#END-SDATA\n"))
              | T.Element ch => putElem ch
              | T.PI data => putPI data
              | T.ExternalData name =>
                  CharBuf.pushString (out, "#DATA-ENT\n!" ^ name ^ "!\n#END-DATA-ENT\n")
              | T.Subdoc {entityName, doc = T.DocumentRec sr} =>
                  (CharBuf.pushString (out, "#SUBDOC-START\n!" ^ entityName ^ "!\n");
                   putElem (#root sr);
                   CharBuf.pushString (out, "#SUBDOC-END\n"))
              | T.Comment _ => ()
            val () = List.app putNode (#children e)
          in
            CharBuf.pushString (out, "[/" ^ #gi e ^ "]\n")
          end

        val () =
          List.app (fn T.PrologPI p => putPI p | T.PrologComment _ => ()) (#prolog doc)
        val () = putElem (#root doc)
        val () =
          List.app (fn T.PrologPI p => putPI p | T.PrologComment _ => ()) (#epilog doc)
        val _ = buf
        val _ = emitElem
        val _ = emitPI
      in
        CharBuf.contents out
      end
    end
end
