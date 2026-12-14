(* Pure-SML xmllint-style XML validator, canonicalizer and pretty-printer CLI.

   Usage:
     lint [--valid] [--1.0|--1.1] [--check-norm] [--c14n|--c14n-jc]
          [--pretty WIDTH] [--stream] [FILE] *)
structure XmlLint =
struct
  val sample =
    "<!DOCTYPE doc [\n" ^
    "  <!ELEMENT doc (item+)>\n" ^
    "  <!ELEMENT item (#PCDATA)>\n" ^
    "  <!ATTLIST item id ID #REQUIRED>\n" ^
    "]><doc><item id=\"i1\">ok</item><item id=\"i2\">done</item></doc>"

  fun run () =
    let
      val cfgRef = ref XmlConfig.default
      val modeRef = ref "check"
      val widthRef = ref 72
      val fileRef = ref (NONE : string option)
      fun parse [] = ()
        | parse ("--valid" :: rest) = (cfgRef := XmlConfig.withValidation XmlConfig.Validating (!cfgRef); parse rest)
        | parse ("--1.0" :: rest) = (cfgRef := XmlConfig.withVersionMode XmlConfig.Force1_0 (!cfgRef); parse rest)
        | parse ("--1.1" :: rest) = (cfgRef := XmlConfig.withVersionMode XmlConfig.Force1_1 (!cfgRef); parse rest)
        | parse ("--check-norm" :: rest) = (cfgRef := XmlConfig.withCheckNormalization true (!cfgRef); parse rest)
        | parse ("--c14n" :: rest) = (modeRef := "c14n"; parse rest)
        | parse ("--c14n-jc" :: rest) = (modeRef := "c14n-jc"; parse rest)
        | parse ("--stream" :: rest) = (modeRef := "stream"; parse rest)
        | parse ("--pretty" :: w :: rest) =
            (modeRef := "pretty";
             (case Int.fromString w of SOME n => widthRef := n | NONE => ());
             parse rest)
        | parse (path :: rest) = (fileRef := SOME path; parse rest)
      val () = parse (CommandLine.arguments ())
      val cfg = !cfgRef
    in
      case !fileRef of
        NONE =>
          let
            val vcfg = XmlConfig.withValidation XmlConfig.Validating cfg
            val d = Xml.parseWith vcfg sample
          in
            print (Xml.canonical (Xml.W3cC14n1_0 {withComments = false}) d ^ "\n")
          end
      | SOME path =>
          if !modeRef = "stream" then
            let
              val ins = BinIO.openIn path
              val n =
                XmlStream.fold (fn (XmlStream.StartElement _, _, k) => k + 1 | (_, _, k) => k) 0
                  (XmlStream.fromBinStream cfg ins)
                handle ex => (BinIO.closeIn ins; raise ex)
              val () = BinIO.closeIn ins
            in
              print ("OK " ^ path ^ " (" ^ Int.toString n ^ " elements)\n")
            end
          else
            let val doc = Xml.parseFile cfg path
            in
              case !modeRef of
                "c14n" => print (Xml.canonical (Xml.W3cC14n1_0 {withComments = true}) doc ^ "\n")
              | "c14n-jc" => print (Xml.canonical Xml.JamesClarkXmlTest doc ^ "\n")
              | "pretty" => print (Xml.pretty (!widthRef) doc ^ "\n")
              | _ => print ("OK " ^ path ^ "\n")
            end
    end
    handle XmlPos.XmlError e =>
      (TextIO.output (TextIO.stdErr, XmlPos.formatError e ^ "\n");
       OS.Process.exit OS.Process.failure)
end

val () = XmlLint.run ()
