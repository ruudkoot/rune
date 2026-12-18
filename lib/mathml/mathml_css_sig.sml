(* MathML Core CSS property registry and cascade defaults over `CssCascade`
   (docs/plans/lib/mathml.md).

   Area: XML and Web *)
signature MATHML_CSS =
sig
  (* CSS property registry extending `CssCascade.coreRegistry` with MathML Core
     inherited styling properties (`math-style`, `math-shift`, `math-depth`,
     `direction`).

     Example: `case CssCascade.lookupProperty (MathmlCss.mathmlRegistry, "math-style") of SOME s => #inherited s andalso #initial s = "compact" | NONE => false` *)
  val mathmlRegistry : CssCascade.registry

  (* Default cascade configuration for MathML documents using `mathmlRegistry`.

     Example: `not (Option.isSome (#importResolver MathmlCss.defaultMathmlConfig))` *)
  val defaultMathmlConfig : CssCascade.config
end
