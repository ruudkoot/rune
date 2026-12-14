(* Streaming XML outline census and subtree extractor over XmlStream.
   Runs in constant memory proportional to nesting depth + distinct tag count.

   Usage:
     outline                  -- run built-in demo document
     outline FILE             -- summarize XML file FILE
     outline --extract Q FILE -- print first element matching localName Q *)
structure XmlOutline =
struct
  fun qnameKey (q : XmlName.qname) =
    case #uri q of
      SOME u => "{" ^ u ^ "}" ^ #localName q
    | NONE => #localName q

  fun incCount (k : string, []) = [(k, 1)]
    | incCount (k, (k2, n) :: rest) =
        if k = k2 then (k, n + 1) :: rest
        else if k < k2 then (k, 1) :: (k2, n) :: rest
        else (k2, n) :: incCount (k, rest)

  fun summarizeReader (r : XmlStream.reader) =
    let
      val init = {depth = 0, maxDepth = 0, elems = 0, attrs = 0, textChunks = 0, counts = []}
      fun step (ev, _, st as {depth, maxDepth, elems, attrs, textChunks, counts}) =
        case ev of
          XmlStream.StartElement {name, attributes, ...} =>
            let val d = depth + 1
            in
              {depth = d, maxDepth = Int.max (maxDepth, d),
               elems = elems + 1, attrs = attrs + List.length attributes,
               textChunks = textChunks, counts = incCount (qnameKey name, counts)}
            end
        | XmlStream.EndElement _ =>
            {depth = depth - 1, maxDepth = maxDepth, elems = elems,
             attrs = attrs, textChunks = textChunks, counts = counts}
        | XmlStream.Characters _ =>
            {depth = depth, maxDepth = maxDepth, elems = elems,
             attrs = attrs, textChunks = textChunks + 1, counts = counts}
        | _ => st
      val res = XmlStream.fold step init r
    in
      print ("elements: " ^ Int.toString (#elems res) ^ "\n");
      print ("attributes: " ^ Int.toString (#attrs res) ^ "\n");
      print ("max-depth: " ^ Int.toString (#maxDepth res) ^ "\n");
      List.app (fn (k, n) => print ("  " ^ k ^ ": " ^ Int.toString n ^ "\n")) (#counts res)
    end

  fun extractFirst (targetLocal : string, r : XmlStream.reader) =
    let
      val parts = ref ([] : string list)
      val w = XmlStream.writerToSink XmlStream.defaultWriteOptions (fn s => parts := s :: !parts)
      fun loop depth =
        case XmlStream.next r of
          NONE => NONE
        | SOME (ev, _) =>
            if depth = 0 then
              (case ev of
                 XmlStream.StartElement {name, ...} =>
                   if #localName name = targetLocal then
                     (XmlStream.writeEvent (w, ev); loop 1)
                   else loop 0
               | _ => loop 0)
            else
              (XmlStream.writeEvent (w, ev);
               case ev of
                 XmlStream.StartElement _ => loop (depth + 1)
               | XmlStream.EndElement _ =>
                   if depth = 1 then
                     (XmlStream.finishWriter w; SOME (String.concat (List.rev (!parts))))
                   else loop (depth - 1)
               | _ => loop depth)
    in
      case loop 0 of
        SOME xml => print (xml ^ "\n")
      | NONE => print ("not found: " ^ targetLocal ^ "\n")
    end

  val sample =
    "<catalog xmlns=\"http://example.org/ns/book\">\n" ^
    "  <book id=\"b1\"><title>Standard ML</title><author>Milner</author></book>\n" ^
    "  <book id=\"b2\"><title>XML 1.0</title><author>Bray</author></book>\n" ^
    "</catalog>"

  fun main () =
    case CommandLine.arguments () of
      [] =>
        (summarizeReader (XmlStream.fromString XmlConfig.default sample);
         extractFirst ("book", XmlStream.fromString XmlConfig.default sample))
    | ["--extract", tag, path] =>
        let val ins = BinIO.openIn path
        in
          extractFirst (tag, XmlStream.fromBinStream XmlConfig.default ins)
            handle ex => (BinIO.closeIn ins; raise ex);
          BinIO.closeIn ins
        end
    | [path] =>
        let val ins = BinIO.openIn path
        in
          summarizeReader (XmlStream.fromBinStream XmlConfig.default ins)
            handle ex => (BinIO.closeIn ins; raise ex);
          BinIO.closeIn ins
        end
    | _ => print "usage: outline [--extract TAG] [FILE]\n"
end

val () = XmlOutline.main ()
