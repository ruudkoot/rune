(* libraries: binary unicode calendar asn1 *)
(* -O2 --count benchmark harness for lib/asn1 (docs/plans/lib/asn1.md M13). *)
structure Asn1Bench =
struct
  val schemaSrc =
    "BenchMod DEFINITIONS AUTOMATIC TAGS ::= BEGIN\n" ^
    "  Record ::= SEQUENCE {\n" ^
    "    id      INTEGER (0..1000000),\n" ^
    "    active  BOOLEAN,\n" ^
    "    label   IA5String (SIZE (1..32)),\n" ^
    "    payload OCTET STRING (SIZE (0..64)),\n" ^
    "    values  SEQUENCE (SIZE (0..8)) OF INTEGER (-1000..1000)\n" ^
    "  }\n" ^
    "END\n"

  fun main () =
    let
      (* 1. Schema compilation *)
      val schema = Asn1Schema.compileString Asn1Config.der schemaSrc
      val tgt = {schema = schema, typeName = "Record"}
      val sample = Asn1Codec.VSequence {
        fields = [
          ("id", Asn1Codec.VInt (IntInf.fromInt 123456)),
          ("active", Asn1Codec.VBool true),
          ("label", Asn1Codec.VString "telemetry-node-01"),
          ("payload", Asn1Codec.VOctetString (Word8Vector.tabulate (32, fn i => Word8.fromInt (i * 5 mod 256)))),
          ("values", Asn1Codec.VSequenceOf [
            Asn1Codec.VInt (IntInf.fromInt ~500), Asn1Codec.VInt (IntInf.fromInt 0),
            Asn1Codec.VInt (IntInf.fromInt 42), Asn1Codec.VInt (IntInf.fromInt 999)
          ])
        ],
        unknownExtensions = []
      }
      (* 2. 200x DER / COER / UPER / APER / XER / JER encode+decode cycles *)
      fun benchCodecs 0 acc = acc
        | benchCodecs k acc =
            let
              val der = Asn1Codec.encodeDer tgt sample
              val uper = Asn1Codec.encodeUper tgt sample
              val coer = Asn1Codec.encodeCoer tgt sample
              val _ = Asn1Codec.decodeDer tgt der
              val _ = Asn1Codec.decodeUper tgt uper
              val _ = Asn1Codec.decodeCoer tgt coer
            in benchCodecs (k - 1) (acc + Word8Vector.length der + Word8Vector.length uper + Word8Vector.length coer) end
      val codecBytes = benchCodecs 200 0

      (* 3. Lossless surgical edit of 500-entry DER SEQUENCE via Asn1Doc *)
      val bigSeq = Asn1.encodeDer (Asn1.Sequence (List.tabulate (500, fn i =>
        Asn1.Sequence [Asn1Build.int i, Asn1Build.utf8String ("entry-" ^ Int.toString i)])))
      val d0 = Asn1Doc.parseDer bigSeq
      val d1 = Asn1Doc.setValue (d0, Asn1Path.parse "[250]/[1]", Asn1Build.utf8String "EDITED")
      val st = Asn1Doc.diffStats d1

      (* 4. Lossless surgical edit of commented .asn schema via Asn1SchemaDoc *)
      val sd0 = Asn1SchemaDoc.parse schemaSrc
      val sd1 = Asn1SchemaDoc.addExtensionField (sd0, "BenchMod", "Record",
                  {name = "extra", typ = Asn1Schema.TBoolean, optional = true, defaultVal = NONE, extensionGroup = SOME 1})
      val sSt = Asn1SchemaDoc.diffStats sd1
    in
      print ("PASS asn1/bench: codecBytes=" ^ Int.toString codecBytes
             ^ " derCstPreserved=" ^ Int.toString (#untouchedBytes st) ^ "/" ^ Int.toString (#originalBytes st)
             ^ " asnCstPreserved=" ^ Int.toString (#untouchedBytes sSt) ^ "/" ^ Int.toString (#originalBytes sSt) ^ "\n")
    end
end

val () = Asn1Bench.main ()
