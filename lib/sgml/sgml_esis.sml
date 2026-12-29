(* Exact OpenSP `onsgmls` ESIS serializer (`toEsis`) and parser (`parseEsis`). *)
structure SgmlEsis =
struct
  structure T = SgmlTypes
  structure M = SgmlModel

  fun pushOctal (buf : CharBuf.t, code : int) : unit =
    let
      val d0 = (code div 64) mod 8
      val d1 = (code div 8) mod 8
      val d2 = code mod 8
    in
      CharBuf.pushChar (buf, #"\\");
      CharBuf.pushChar (buf, Char.chr (48 + d0));
      CharBuf.pushChar (buf, Char.chr (48 + d1));
      CharBuf.pushChar (buf, Char.chr (48 + d2))
    end

  fun esisEscapeWith (attrMode : bool) (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let
            val c = String.sub (s, i)
            val b = Char.ord c
          in
            if c = #"\\" then CharBuf.pushString (buf, "\\\\")
            else if c = #"\n" then
              if attrMode then pushOctal (buf, 10) else CharBuf.pushString (buf, "\\n")
            else if c = #"\r" then CharBuf.pushString (buf, "\\n")
            else if b < 32 orelse b = 127 then pushOctal (buf, b)
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in loop 0
    end

  val esisEscape = esisEscapeWith false
  val esisEscapeAttr = esisEscapeWith true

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
          fun emitOne (an, valOpt) =
            (emitted := StringSet.add (!emitted, an);
             case valOpt of
               NONE => CharBuf.pushString (buf, "A" ^ an ^ " IMPLIED\n")
             | SOME (v, at) =>
                 CharBuf.pushString (buf, "A" ^ an ^ " " ^ esisAttrKind at ^ " " ^ esisEscapeAttr v ^ "\n"))
          val () =
            List.app (fn (ad : SgmlDtd.attr_decl) =>
              case StringMap.find (byName, #name ad) of
                SOME a => emitOne (#name ad, SOME (#value a, #attrType a))
              | NONE => emitOne (#name ad, NONE)) declAttrs
          val () =
            List.app (fn (a : T.attribute) =>
              if StringSet.member (!emitted, #name a) then ()
              else emitOne (#name a, SOME (#value a, #attrType a))) (#attributes e)
          val () =
            List.app (fn (ltName, lattrs) =>
              List.app (fn (la : T.attribute) =>
                CharBuf.pushString (buf, "a" ^ ltName ^ " " ^ #name la ^ " " ^
                                         esisAttrKind (#attrType la) ^ " " ^ esisEscapeAttr (#value la) ^ "\n")) lattrs)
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
              (CharBuf.pushString (buf, "-" ^ CharBuf.toString textBuf ^ "\n");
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
      CharBuf.toString buf
    end

  fun isOctalDigit c = c >= #"0" andalso c <= #"7"

  fun esisUnescape (s : string) : T.node list =
    let
      val n = String.size s
      val buf = CharBuf.new n
      val nodesRev = ref ([] : T.node list)
      fun flushText () =
        if CharBuf.length buf > 0 then
          (nodesRev := T.Text (CharBuf.toString buf) :: !nodesRev; CharBuf.clear buf)
        else ()
      fun loop (i, inSdata) =
        if i >= n then (flushText (); List.rev (!nodesRev))
        else if String.sub (s, i) = #"\\" andalso i + 1 < n then
          let val c2 = String.sub (s, i + 1)
          in
            if c2 = #"\\" then (CharBuf.pushChar (buf, #"\\"); loop (i + 2, inSdata))
            else if c2 = #"n" then (CharBuf.pushChar (buf, #"\n"); loop (i + 2, inSdata))
            else if c2 = #"%" then loop (i + 2, inSdata)
            else if c2 = #"|" then
              if inSdata then
                (nodesRev := T.Sdata {entityName = "", text = CharBuf.toString buf} :: !nodesRev;
                 CharBuf.clear buf;
                 loop (i + 2, false))
              else
                (flushText (); loop (i + 2, true))
            else if c2 = #"#" then
              let
                fun scanDec (j, acc) =
                  if j < n andalso Ascii.isDigit (String.sub (s, j)) then
                    let
                      val d = Char.ord (String.sub (s, j)) - 48
                      val next = if acc > 0x10FFFF then 0x110000 else acc * 10 + d
                    in scanDec (j + 1, next)
                    end
                  else (acc, j)
                val (cp, j) = scanDec (i + 2, 0)
                val j' = if j < n andalso String.sub (s, j) = #";" then j + 1 else j
              in
                if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp) else ();
                loop (j', inSdata)
              end
            else if i + 3 < n andalso isOctalDigit c2
                    andalso isOctalDigit (String.sub (s, i + 2))
                    andalso isOctalDigit (String.sub (s, i + 3)) then
              let
                val cp =
                  (Char.ord c2 - 48) * 64 +
                  (Char.ord (String.sub (s, i + 2)) - 48) * 8 +
                  (Char.ord (String.sub (s, i + 3)) - 48)
              in
                if cp < 128 then CharBuf.pushChar (buf, Char.chr cp)
                else if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp)
                else ();
                loop (i + 4, inSdata)
              end
            else (CharBuf.pushChar (buf, c2); loop (i + 2, inSdata))
          end
        else (CharBuf.pushChar (buf, String.sub (s, i)); loop (i + 1, inSdata))
    in
      loop (0, false)
    end

  fun parseEsis (src : string) : T.document =
    let
      fun esisErr (code, msg) =
        raise SgmlInput.mkError (SgmlPos.Syntax, code, msg, NONE, SgmlPos.start, [])
      val lines = String.fields (fn c => c = #"\n") src

      type elem_acc = string * T.attribute list * (string * T.attribute list) list * T.node list
      type doc_frame = {
        subdocName : string,
        stack : elem_acc list ref,
        rootOpt : T.element option ref,
        prologRev : T.prolog_item list ref
      }
      fun newFrame nm : doc_frame = {
        subdocName = nm,
        stack = ref [],
        rootOpt = ref NONE,
        prologRev = ref []
      }

      val docStack = ref [newFrame ""]
      fun curFrame () = hd (!docStack)

      val pendingAttrsRev = ref ([] : T.attribute list)
      val pendingLinkAttrsRev = ref ([] : (string * T.attribute) list)

      fun groupLinkAttrs (pairs : (string * T.attribute) list) : (string * T.attribute list) list =
        let
          fun add ((lt, a), acc) =
            case acc of
              (lt0, xs) :: rest =>
                if lt0 = lt then (lt0, a :: xs) :: rest
                else (lt, [a]) :: acc
            | [] => [(lt, [a])]
          val groupedRev = List.foldl add [] (List.rev pairs)
        in
          List.rev (List.map (fn (lt, xs) => (lt, List.rev xs)) groupedRev)
        end

      fun pushNode nd =
        let val fr = curFrame ()
        in
          case !(#stack fr) of
            (gi, attrs, lattrs, chRev) :: rest =>
              #stack fr := (gi, attrs, lattrs, nd :: chRev) :: rest
          | [] =>
              (case nd of
                 T.PI p => #prologRev fr := T.PrologPI p :: !(#prologRev fr)
               | _ => ())
        end

      fun stripCr s =
        let val n = String.size s
        in if n > 0 andalso String.sub (s, n - 1) = #"\r" then String.substring (s, 0, n - 1) else s
        end

      fun parseAttrSpec (ty : string, valStr : string) : (SgmlDtd.attr_type * string) option =
        if ty = "IMPLIED" then NONE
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
          in SOME (atype, v)
          end

      fun processLine rawLine =
        let val line = stripCr rawLine
        in
          if line = "" then ()
          else
            let
              val cmd = String.sub (line, 0)
              val rest = String.extract (line, 1, NONE)
              val fr = curFrame ()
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
                  case parseAttrSpec (ty, valStr) of
                    NONE => ()
                  | SOME (atype, v) =>
                      pendingAttrsRev := {name = nm, value = v, attrType = atype, specified = true} :: !pendingAttrsRev
                end
              else if cmd = #"a" then
                let
                  val ss = Substring.full rest
                  val (ltS, r0) = Substring.splitl (fn c => c <> #" ") ss
                  val lt = Substring.string ltS
                  val r0' = Substring.dropl (fn c => c = #" ") r0
                  val (nmS, r1) = Substring.splitl (fn c => c <> #" ") r0'
                  val nm = Substring.string nmS
                  val r1' = Substring.dropl (fn c => c = #" ") r1
                  val (tyS, r2) = Substring.splitl (fn c => c <> #" ") r1'
                  val ty = Substring.string tyS
                  val valStr =
                    if Substring.size r2 > 0 then Substring.string (Substring.triml 1 r2) else ""
                in
                  case parseAttrSpec (ty, valStr) of
                    NONE => ()
                  | SOME (atype, v) =>
                      pendingLinkAttrsRev := (lt, {name = nm, value = v, attrType = atype, specified = true}) :: !pendingLinkAttrsRev
                end
              else if cmd = #"(" then
                (#stack fr := (rest, List.rev (!pendingAttrsRev), groupLinkAttrs (!pendingLinkAttrsRev), []) :: !(#stack fr);
                 pendingAttrsRev := [];
                 pendingLinkAttrsRev := [])
              else if cmd = #")" then
                (case !(#stack fr) of
                   (gi, attrs, lattrs, chRev) :: parentStack =>
                     if gi <> rest then
                       esisErr ("ESIS-MISMATCH", "ESIS end-tag ')" ^ rest ^ "' does not match '(" ^ gi ^ "'")
                     else
                       let
                         val elem : T.element = {
                           gi = gi, attributes = attrs, linkAttributes = lattrs,
                           children = T.coalesceNodes (List.rev chRev),
                           omittedStart = false, omittedEnd = false, included = false
                         }
                       in
                         #stack fr := parentStack;
                         if null parentStack then #rootOpt fr := SOME elem
                         else pushNode (T.Element elem)
                       end
                 | [] => esisErr ("ESIS-EXTRA-END", "unexpected ESIS end-tag ')" ^ rest ^ "'"))
              else if cmd = #"{" then
                docStack := newFrame rest :: !docStack
              else if cmd = #"}" then
                (case !docStack of
                   subFr :: (parentDocs as _ :: _) =>
                     if not (null (!(#stack subFr))) then
                       esisErr ("ESIS-UNCLOSED", "unclosed element in ESIS subdoc '{" ^ #subdocName subFr ^ "'")
                     else if rest <> "" andalso rest <> #subdocName subFr then
                       esisErr ("ESIS-SUBDOC-MISMATCH",
                                "ESIS subdoc end '}" ^ rest ^ "' does not match '{" ^ #subdocName subFr ^ "'")
                     else
                       (case !(#rootOpt subFr) of
                          SOME subRoot =>
                            let
                              val subDoc = T.DocumentRec {
                                decl = SgmlDecl.openspImplied,
                                encoding = SOME Encoding.Utf8,
                                baseUri = NONE,
                                prolog = List.rev (!(#prologRev subFr)),
                                doctypeName = SOME (#gi subRoot),
                                publicId = NONE,
                                systemId = NONE,
                                dtd = SgmlDtd.empty,
                                root = subRoot,
                                concur = [],
                                epilog = [],
                                entityInventory = []
                              }
                            in
                              docStack := parentDocs;
                              pushNode (T.Subdoc {entityName = #subdocName subFr, doc = subDoc})
                            end
                        | NONE => esisErr ("ESIS-EMPTY-SUBDOC", "ESIS subdoc '{" ^ #subdocName subFr ^ "' has no root"))
                 | _ => esisErr ("ESIS-EXTRA-SUBDOC-END", "unexpected ESIS subdoc end '}" ^ rest ^ "'"))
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
        end

      val () = List.app processLine lines
      val topFr =
        case !docStack of
          [fr] =>
            if null (!(#stack fr)) then fr
            else esisErr ("ESIS-UNCLOSED", "unclosed ESIS element at end of input")
        | _ => esisErr ("ESIS-UNCLOSED-SUBDOC", "unclosed ESIS subdoc at end of input")
      val root =
        case !(#rootOpt topFr) of
          SOME e => e
        | NONE => esisErr ("ESIS-EMPTY", "ESIS input contains no root element")
    in
      T.DocumentRec {
        decl = SgmlDecl.openspImplied,
        encoding = SOME Encoding.Utf8,
        baseUri = NONE,
        prolog = List.rev (!(#prologRev topFr)),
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
