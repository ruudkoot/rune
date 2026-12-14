(* Standalone RuneOnly example: evolve a commented telecom .asn schema via
   Asn1SchemaDoc (adding an extension field while preserving comments & layout),
   compile it, and round-trip messages across UPER, APER, COER, and DER. *)
structure TelecomPerOerSchemaUpdater =
struct
  val v1Schema =
    "-- Telemetry Protocol v1\n" ^
    "Telemetry DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n\n" ^
    "Reading ::= SEQUENCE {\n" ^
    "  sensorId INTEGER (0..65535), -- hardware id\n" ^
    "  tempC    INTEGER (-50..150)  -- Celsius\n" ^
    "}\n\n" ^
    "END\n"

  fun main () =
    let
      val sd0 = Asn1SchemaDoc.parse v1Schema
      val humidityField : Asn1Schema.component = {
        name = "humidityPct",
        typ = Asn1Schema.TConstrained {
          base = Asn1Schema.TInteger {named = []},
          constraints = [Asn1Schema.CValueRange {
            low = Asn1Schema.EpValue (Asn1Build.int 0), lowOpen = false,
            high = Asn1Schema.EpValue (Asn1Build.int 100), highOpen = false
          }]
        },
        optional = true,
        defaultVal = NONE,
        extensionGroup = SOME 1
      }
      val sd1 = Asn1SchemaDoc.addExtensionField (sd0, "Telemetry", "Reading", humidityField)
      val outSrc = Asn1SchemaDoc.toString sd1
      val schema = Asn1SchemaDoc.compile Asn1Config.der sd1
      val tgt = {schema = schema, typeName = "Reading"}
      val reading = Asn1Codec.VSequence {
        fields = [
          ("sensorId", Asn1Codec.VInt (IntInf.fromInt 4096)),
          ("tempC", Asn1Codec.VInt (IntInf.fromInt 22)),
          ("humidityPct", Asn1Codec.VInt (IntInf.fromInt 55))
        ],
        unknownExtensions = []
      }
      val uper = Asn1Codec.encodeUper tgt reading
      val aper = Asn1Codec.encodeAper tgt reading
      val coer = Asn1Codec.encodeCoer tgt reading
      val der = Asn1Codec.encodeDer tgt reading
    in
      if Asn1SchemaDoc.toString sd0 = v1Schema
         andalso String.isSubstring "-- hardware id" outSrc
         andalso String.isSubstring "-- Celsius" outSrc
         andalso String.isSubstring "humidityPct" outSrc
         andalso Asn1Codec.equal (Asn1Codec.decodeUper tgt uper, reading)
         andalso Asn1Codec.equal (Asn1Codec.decodeAper tgt aper, reading)
         andalso Asn1Codec.equal (Asn1Codec.decodeCoer tgt coer, reading)
         andalso Asn1Codec.equal (Asn1Codec.decodeDer tgt der, reading)
      then
        print ("OK telecom_per_oer_schema_updater: uper=" ^ Int.toString (Word8Vector.length uper)
               ^ " aper=" ^ Int.toString (Word8Vector.length aper)
               ^ " coer=" ^ Int.toString (Word8Vector.length coer)
               ^ " der=" ^ Int.toString (Word8Vector.length der) ^ "\n")
      else (print "FAIL telecom_per_oer_schema_updater\n"; OS.Process.exit OS.Process.failure)
    end
end

val () = TelecomPerOerSchemaUpdater.main ()
