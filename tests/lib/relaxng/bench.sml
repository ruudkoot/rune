(* libraries: xml *)
(* Deterministic -O2 --count benchmark for lib/relaxng:
   multi-interleave ODF-like schema compilation, .rnc <-> .rng transcoding,
   and warm-cache streaming validation (docs/plans/lib/relaxng.md, M10). *)
structure RelaxNgBench =
struct
  val schemaRnc =
    "default namespace = \"urn:bench:doc\"\n" ^
    "start = element dataset {\n" ^
    "  attribute version { xsd:int },\n" ^
    "  record*\n" ^
    "}\n" ^
    "record = element record {\n" ^
    "  attribute id { xsd:int },\n" ^
    "  ( element title { text }\n" ^
    "  & element score { xsd:decimal { minInclusive = \"0.0\" maxInclusive = \"100.0\" } }\n" ^
    "  & element tags { list { xsd:NMTOKEN+ } }?\n" ^
    "  & element active { xsd:boolean }? )\n" ^
    "}\n"

  val docXml =
    let
      val recs =
        List.tabulate (500, fn i =>
          if i mod 2 = 0 then
            "<record id='" ^ Int.toString i ^ "'><title>Item " ^ Int.toString i ^
            "</title><score>98.5</score><tags>sml relaxng bench</tags><active>true</active></record>"
          else
            "<record id='" ^ Int.toString i ^ "'><active>false</active><score>42.25</score><title>Alt " ^
            Int.toString i ^ "</title></record>")
    in
      "<dataset xmlns='urn:bench:doc' version='1'>" ^ String.concat recs ^ "</dataset>"
    end

  fun main () =
    let
      val s = RelaxNg.compileCompactString RngConfig.default schemaRnc
      val xmlDoc = RngCompact.compactToXml {baseUri = NONE} schemaRnc
      val rncBack = RngCompact.xmlToCompact xmlDoc
      val s2 = RelaxNg.compileCompactString RngConfig.default rncBack
      val r1 = RelaxNg.validateString s docXml
      val r2 = RelaxNg.validateString s2 docXml
    in
      if not (#valid r1 andalso #valid r2) then
        raise Fail "benchmark validation failed"
      else
        print ("PASS relaxng/bench: 500 interleaved records validated + .rnc<->.rng roundtrip\n")
    end
end

val () = RelaxNgBench.main ()
