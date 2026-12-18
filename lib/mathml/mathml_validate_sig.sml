(* Multi-profile W3C MathML validator combining embedded normative RELAX NG
   schemas (`lib/relaxng`) with semantic arity, `<share>` cycle, MathML 4.0
   `intent`/`$arg`, and unsafe-`href` checks.

   Area: XML and Web

   See also: `MATHML_TYPES`, `MATHML_INTENT`, `RELAX_NG` *)
signature MATHML_VALIDATE =
sig
  (* Validation diagnostic severity. *)
  datatype severity = Error | Warning

  (* Structured validation diagnostic. *)
  type diagnostic = {
    severity : severity,
    code : string,
    path : string,
    message : string
  }

  (* `validate profile doc` validates `doc` against `profile` (`MathmlCore`, `Mathml3Presentation`, `Mathml3StrictContent`, `Mathml3Full`, `Mathml4`). *)
  val validate : MathmlTypes.profile -> MathmlTypes.document -> diagnostic list

  (* `validateXml profile xmlDoc` validates raw `xmlDoc` against the embedded RELAX NG schema for `profile` plus semantic checks. *)
  val validateXml : MathmlTypes.profile -> Xml.document -> diagnostic list

  (* `isValid profile doc` returns `true` iff `validate profile doc` reports zero `Error` diagnostics.

     Example: `MathmlValidate.isValid MathmlTypes.MathmlCore (MathmlXml.parse "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><mi>a</mi><mi>b</mi></mfrac></math>")` *)
  val isValid : MathmlTypes.profile -> MathmlTypes.document -> bool
end
