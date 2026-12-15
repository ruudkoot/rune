(* Exact OpenSP `onsgmls` ESIS serializer (`toEsis`) and parser (`parseEsis`). *)
structure SgmlEsis =
struct
  structure T = SgmlTypes
  structure M = SgmlModel

  fun esisEscape (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.contents buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"\\" then CharBuf.pushString (buf, "\\\\")
            else if c = #"\n" then CharBuf.pushString (buf, "\\n")
            else if c = #"\r" then CharBuf.pushString (buf, "\\n")
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in loop 0
    end

  fun esisAttrKind (at : SgmlDtd.attr_type) : string =
    case at of
      M.CData => "CDATA"
    | M.DataNotation _ => "CDATA"
    | M.NotationAttr _ => "NOTATION"
    | M.Entity => "ENTITY"
    | M.Entities => "ENTITY"
    | _ => "TOKEN"

  fun toEsis (T.DocumentRec doc : T.document) : string =
    let
      val buf = CharBuf.new 256
      val dtd = #dtd doc

      fun emitAttrLines (e : T.element) =
        let
          val declAttrs = SgmlDtd.attlistOf (dtd, #gi e)
          val byName =
            List.foldl (fn (a : T.attribute, mp) => StringMap.insert (mp, #name a, a))
              StringMap.empty (#attributes e)
          val emitted = ref StringSet.empty
          fun emitOne (an, atOpt, valOpt) =
            (emitted := StringSet.add (!emitted, an);
             case valOpt of
               NONE => CharBuf.pushString (buf, "A" ^ an ^ " IMPLIED\n")
             | SOME (v, at) =>
                 CharBuf.pushString (buf, "A" ^ an ^ " " ^ esisAttrKind at ^ " " ^ esisEscape v ^ "\n"))
          val () =
            List.app (fn (ad : SgmlDtd.attr_decl) =>
              case StringMap.find (byName, #name ad) of
                SOME a => emitOne (#name ad, SOME (#attrType a), SOME (#value a, #attrType a))
              | NONE => emitOne (#name ad, SOME (#attrType ad), NONE)) declAttrs
          val () =
            List.app (fn (a : T.attribute) =>
              if StringSet.member (!emitted, #name a) then ()
              else emitOne (#name a, SOME (#attrType a), SOME (#value a, #attrType a))) (#attributes e)
          val () =
            List.app (fn (ltName, lattrs) =>
              List.app (fn (la : T.attribute) =>
                CharBuf.pushString (buf, "a" ^ ltName ^ " " ^ #name la ^ " " ^
                                         esisAttrKind (#attrType la) ^ " " ^ esisEscape (#value la) ^ "\n")) lattrs)
              (#linkAttributes e)
        in ()
        end

      fun emitElem (e : T.element) =
        let
          val () = emitAttrLines e
          val () = CharBuf.pushString (buf, "(" ^ #gi e ^ "\n")
          val textBuf = CharBuf.new 64
          fun flushText () =
            if CharBuf.length textBuf > 0 then
              (CharBuf.pushString (buf, "-" ^ CharBuf.contents textBuf ^ "\n");
               CharBuf.clear textBuf)
            else ()
          fun emitNode n =
            case n of
              T.Text s => CharBuf.pushString (textBuf, esisEscape s)
            | T.Sdata {text, ...} => CharBuf.pushString (textBuf, "\\|" ^ esisEscape text ^ "\\|")
            | T.Element ch => (flushText (); emitElem ch)
            | T.PI data => (flushText (); CharBuf.pushString (buf, "?" ^ esisEscape data ^ "\n"))
            | T.ExternalData name => (flushText (); CharBuf.pushString (buf, "&" ^ name ^ "\n"))
            | T.Subdoc {entityName, doc = sub} =>
                (flushText ();
                 CharBuf.pushString (buf, "{" ^ entityName ^ "\n");
                 let val T.DocumentRec sr = sub in emitElem (#root sr) end;
                 CharBuf.pushString (buf, "}" ^ entityName ^ "\n"))
            | T.Comment _ => ()
          val () = List.app emitNode (#children e)
          val () = flushText ()
        in
          CharBuf.pushString (buf, ")" ^ #gi e ^ "\n")
        end

      val () =
        List.app (fn T.PrologPI p => CharBuf.pushString (buf, "?" ^ esisEscape p ^ "\n")
                   | T.PrologComment _ => ()) (#prolog doc)
      val () = emitElem (#root doc)
      val () =
        List.app (fn T.PrologPI p => CharBuf.pushString (buf, "?" ^ esisEscape p ^ "\n")
                   | T.PrologComment _ => ()) (#epilog doc)
      val () = CharBuf.pushString (buf, "C\n")
    in
      CharBuf.contents buf
    end

  fun esisUnescape (s : string) : T.node list =
    let
      val n = String.size s
      val buf = CharBuf.new n
      val nodesRev = ref ([] : T.node list)
      fun flushText () =
        if CharBuf.length buf > 0 then
          (nodesRev := T.Text (CharBuf.contents buf) :: !nodesRev; CharBuf.clear buf)
        else ()
      fun loop (i, inSdata) =
        if i >= n then (flushText (); List.rev (!nodesRev))
        else if String.sub (s, i) = #"\\" andalso i + 1 < n then
          let val c2 = String.sub (s, i + 1)
          in
            if c2 = #"\\" then (CharBuf.pushChar (buf, #"\\"); loop (i + 2, inSdata))
            else if c2 = #"n" then (CharBuf.pushChar (buf, #"\n"); loop (i + 2, inSdata))
            else if c2 = #"|" then
              if inSdata then
                (nodesRev := T.Sdata {entityName = "", text = CharBuf.contents buf} :: !nodesRev;
                 CharBuf.clear buf;
                 loop (i + 2, false))
              else
                (flushText (); loop (i + 2, true))
            else if c2 = #"#" then
              let
                fun scanDec (j, acc) =
                  if j < n andalso Ascii.isDigit (String.sub (s, j)) then
                    scanDec (j + 1, acc * 10 + (Char.ord (String.sub (s, j)) - 48))
                  else (acc, j)
                val (cp, j) = scanDec (i + 2, 0)
                val j' = if j < n andalso String.sub (s, j) = #";" then j + 1 else j
              in
                if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp) else ();
                loop (j', inSdata)
              end
            else (CharBuf.pushChar (buf, c2); loop (i + 2, inSdata))
          end
        else (CharBuf.pushChar (buf, String.sub (s, i)); loop (i + 1, inSdata))
    in
      loop (0, false)
    end

  fun parseEsis (src : string) : T.document =
    let
      val lines = String.fields (fn c => c = #"\n") src
      val pendingAttrs = ref ([] : T.attribute list)
      val stack = ref ([] : (string * T.attribute list * T.node list) list)
      val rootOpt = ref (NONE : T.element option)
      val prologRev = ref ([] : T.prolog_item list)

      fun pushNode nd =
        case !stack of
          (gi, attrs, chRev) :: rest => stack := (gi, attrs, nd :: chRev) :: rest
        | [] =>
            (case nd of
               T.PI p => prologRev := T.PrologPI p :: !prologRev
             | _ => ())

      fun processLine line =
        if line = "" then ()
        else
          let
            val cmd = String.sub (line, 0)
            val rest = String.extract (line, 1, NONE)
          in
            if cmd = #"A" then
              let
                val ss = Substring.full rest
                val (nmS, r1) = Substring.splitl (fn c => c <> #" ") ss
                val nm = Substring.string nmS
                val r1' = Substring.dropl (fn c => c = #" ") r1
                val (tyS, r2) = Substring.splitl (fn c => c <> #" ") r1'
                val ty = Substring.string tyS
                val valStr =
                  if Substring.size r2 > 0 then Substring.string (Substring.triml 1 r2) else ""
              in
                if ty = "IMPLIED" then ()
                else
                  let
                    val atype =
                      if ty = "CDATA" then M.CData
                      else if ty = "NOTATION" then M.NotationAttr []
                      else if ty = "ENTITY" then M.Entity
                      else M.Nmtoken
                    val v =
                      String.concat (List.map (fn T.Text t => t | T.Sdata {text, ...} => text | _ => "")
                                     (esisUnescape valStr))
                  in
                    pendingAttrs := !pendingAttrs @ [{name = nm, value = v, attrType = atype, specified = true}]
                  end
              end
            else if cmd = #"(" then
              (stack := (rest, !pendingAttrs, []) :: !stack;
               pendingAttrs := [])
            else if cmd = #")" then
              (case !stack of
                 (gi, attrs, chRev) :: parentStack =>
                   let
                     val elem : T.element = {
                       gi = gi, attributes = attrs, linkAttributes = [],
                       children = T.coalesceNodes (List.rev chRev),
                       omittedStart = false, omittedEnd = false, included = false
                     }
                   in
                     stack := parentStack;
                     if null parentStack then rootOpt := SOME elem
                     else pushNode (T.Element elem)
                   end
               | [] => ())
            else if cmd = #"-" then
              List.app pushNode (esisUnescape rest)
            else if cmd = #"?" then
              let val v = String.concat (List.map (fn T.Text t => t | _ => "") (esisUnescape rest))
              in pushNode (T.PI v)
              end
            else if cmd = #"&" then
              pushNode (T.ExternalData rest)
            else ()
          end

      val () = List.app processLine lines
      val root =
        case !rootOpt of
          SOME e => e
        | NONE =>
            raise SgmlInput.mkError (SgmlPos.Syntax, "ESIS-EMPTY", "ESIS input contains no root element",
                                     NONE, SgmlPos.start, [])
    in
      T.DocumentRec {
        decl = SgmlDecl.openspImplied,
        encoding = SOME Encoding.Utf8,
        baseUri = NONE,
        prolog = List.rev (!prologRev),
        doctypeName = SOME (#gi root),
        publicId = NONE,
        systemId = NONE,
        dtd = SgmlDtd.empty,
        root = root,
        concur = [],
        epilog = [],
        entityInventory = []
      }
    end
end
