(* Validate a minimized SGML document with OMITTAG, SHORTTAG, and SDATA
   entities, and emit both OpenSP ESIS and ISO/IEC 13673 RAST output. *)
structure SgmlValidateAndRast =
struct
  val sample =
    "<!DOCTYPE manual [\n" ^
    "  <!ELEMENT manual O O (title, sect+)>\n" ^
    "  <!ELEMENT title - - (#PCDATA)>\n" ^
    "  <!ELEMENT sect - O (p+)>\n" ^
    "  <!ELEMENT p - O (#PCDATA | em)*>\n" ^
    "  <!ELEMENT em - - (#PCDATA)>\n" ^
    "  <!ATTLIST sect id ID #REQUIRED>\n" ^
    "  <!ENTITY copy SDATA \"[copy]\">\n" ^
    "]>\n" ^
    "<title/Rune SGML Manual/\n" ^
    "<sect id=intro>\n" ^
    "<p>ISO 8879 <em/full/ conformance &copy; 2026.\n"

  fun main () =
    let
      val doc = Sgml.parse sample
      val esis = Sgml.toEsis doc
      val rast = Sgml.toRast doc
    in
      print ("Root GI: " ^ #gi (Sgml.rootOf doc) ^ "\n");
      print ("=== ESIS ===\n" ^ esis);
      print ("=== RAST ===\n" ^ rast)
    end
end

val () = SgmlValidateAndRast.main ()
