(* ISO/IEC 19757-2 RELAX NG Name Classes with exact Boolean algebra
   (`contains`, `overlap`, `isInfinite`) and human-readable formatting.

   Area: XML and Web *)
signature RNG_NAME_CLASS =
sig
  (* A simplified RELAX NG name class (ISO/IEC 19757-2 section 6.1). *)
  datatype name_class =
      NcAnyName
    | NcAnyNameExcept of name_class
    | NcNsName of string
    | NcNsNameExcept of string * name_class
    | NcName of {uri : string, localName : string}
    | NcChoice of name_class * name_class

  (* `contains (nc, {uri, localName})` is whether expanded name `(uri, localName)`
     belongs to `nc`.

     Example: `contains (NcAnyNameExcept (NcNsName "urn:a"), {uri = "urn:b", localName = "x"})` *)
  val contains : name_class * {uri : string, localName : string} -> bool

  (* `overlap (nc1, nc2)` is `true` iff any expanded name matches both `nc1`
     and `nc2`.

     Exact witness-point decision procedure for sections 7.3 and 7.4.

     Example: `not (overlap (NcNsName "urn:a", NcAnyNameExcept (NcNsName "urn:a")))` *)
  val overlap : name_class * name_class -> bool

  (* `isInfinite nc` is `true` iff `nc` matches infinitely many distinct
     expanded names (required by section 7.3 for attributes inside `<oneOrMore>`).

     Example: `isInfinite (NcNsName "urn:a") andalso not (isInfinite (NcName {uri = "", localName = "id"}))` *)
  val isInfinite : name_class -> bool

  (* `equal (a, b)` is structural equality on name classes.

     Example: `equal (NcAnyName, NcAnyName)` *)
  val equal : name_class * name_class -> bool

  (* `format nc` renders `nc` in readable RELAX NG Compact Syntax for diagnostics.

     Example: `format (NcName {uri = "", localName = "book"}) = "book"` *)
  val format : name_class -> string
end
