(* Structural ASN.1 diff and atomic patch engine for TLV, value, and CST trees.

   Supports `Add`, `Remove`, `Replace`, `Move`, `Copy`, and `Test` over
   `Asn1.tlv`, `Asn1.value`, and lossless `Asn1Doc.doc` trees.

   Area: Data formats *)
signature ASN1_PATCH =
sig
  (* A single structural ASN.1 patch operation targeting a concrete `Asn1Path.path`. *)
  datatype operation =
      Add of {path : Asn1Path.path, tlv : Asn1.tlv}
    | Remove of {path : Asn1Path.path}
    | Replace of {path : Asn1Path.path, tlv : Asn1.tlv}
    | Move of {from : Asn1Path.path, path : Asn1Path.path}
    | Copy of {from : Asn1Path.path, path : Asn1Path.path}
    | Test of {path : Asn1Path.path, tlv : Asn1.tlv}

  (* An ordered sequence of patch operations applied atomically. *)
  type patch = operation list

  (* `apply (p, t)` applies patch `p` to raw TLV tree `t`.

     Raises: `Asn1Pos.Asn1Error` (`Path`) if any target/source path or `Test` assertion fails.

     Example: `let val a = Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1Build.int 1]) val b = Asn1.toTlv Asn1Config.der (Asn1.Sequence [Asn1Build.int 2]) val p = Asn1Patch.diff (a, b) in Asn1.equalTlv (Asn1Patch.apply (p, a), b) end` *)
  val apply : patch * Asn1.tlv -> Asn1.tlv

  (* `diff (beforeTlv, afterTlv)` computes a minimal structural TLV patch transforming `beforeTlv` into `afterTlv`. *)
  val diff : Asn1.tlv * Asn1.tlv -> patch

  (* `applyDoc (p, d)` applies patch `p` losslessly to `d`, preserving untouched spans.

     Raises: `Asn1Pos.Asn1Error` (`Path`) on invalid target path or failed `Test` assertion. *)
  val applyDoc : patch * Asn1Doc.doc -> Asn1Doc.doc

  (* `diffDoc (beforeDoc, afterDoc)` computes a structural patch transforming `beforeDoc` into `afterDoc`. *)
  val diffDoc : Asn1Doc.doc * Asn1Doc.doc -> patch

  (* `applyValue cfg (p, v)` applies patch `p` to `Asn1.value` `v` under `cfg`.

     Raises: `Asn1Pos.Asn1Error` on path failure or invalid TLV decoding. *)
  val applyValue : Asn1Config.config -> patch * Asn1.value -> Asn1.value

  (* `diffValue cfg (beforeVal, afterVal)` computes a structural patch between values under `cfg`. *)
  val diffValue : Asn1Config.config -> Asn1.value * Asn1.value -> patch
end
