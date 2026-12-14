(* Standalone RuneOnly example: surgically update a commented multi-block PEM
   bundle and inner DER structure via Asn1Doc & Asn1Cursor while proving
   untouched certificates, comments, and tbs bytes remain byte-for-byte identical. *)
structure PemBundleUpdater =
struct
  fun main () =
    let
      val rootDer = Asn1.encodeDer (Asn1.Sequence [
        Asn1.Sequence [Asn1Build.int 1, Asn1Build.printableString "CN=Root CA"],
        Asn1Build.bitStringFromBools [true, true, false, true]
      ])
      val leafDer = Asn1.encodeDer (Asn1.Sequence [
        Asn1.Sequence [Asn1Build.int 100, Asn1Build.printableString "CN=Leaf Service"],
        Asn1Build.bitStringFromBools [false, true, false, true]
      ])
      val bundle =
        "# Production CA Bundle\n" ^
        Asn1.encodePem {label = "CERTIFICATE", headers = [], bytes = rootDer} ^
        "\n# Service Leaf\n" ^
        Asn1.encodePem {label = "CERTIFICATE", headers = [], bytes = leafDer}
      val d0 = Asn1Doc.parsePem bundle
      val tbsBefore = valOf (Asn1Doc.rawSlice (d0, Asn1Path.parse "#pem[1]/[0]"))
      (* Use Asn1Cursor to replace ONLY the signature bit string on block 1 *)
      val cur = valOf (Asn1Cursor.goto (d0, Asn1Path.parse "#pem[1]/[1]"))
      val cur' = Asn1Cursor.replaceValue (cur, Asn1Build.bitStringFromBools [true, false, true, false, true, true])
      val d1 = Asn1Cursor.toDoc cur'
      val tbsAfter = valOf (Asn1Doc.rawSlice (d1, Asn1Path.parse "#pem[1]/[0]"))
      val outPem = Asn1Doc.toPem d1
      val stats = Asn1Doc.diffStats d1
    in
      if Asn1Doc.toPem d0 = bundle
         andalso Hex.encodeBytes tbsBefore = Hex.encodeBytes tbsAfter
         andalso String.isSubstring "# Production CA Bundle" outPem
         andalso String.isSubstring "# Service Leaf" outPem
         andalso #untouchedBytes stats > 0
      then
        print ("OK pem_bundle_updater: untouchedBytes=" ^ Int.toString (#untouchedBytes stats)
               ^ "/" ^ Int.toString (#originalBytes stats) ^ "\n")
      else (print "FAIL pem_bundle_updater\n"; OS.Process.exit OS.Process.failure)
    end
end

val () = PemBundleUpdater.main ()
