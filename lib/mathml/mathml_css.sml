(* MathML Core CSS property registry and cascade defaults over `CssCascade`. *)
structure MathmlCss :> MATHML_CSS =
struct
  val mathmlSpecs : CssCascade.property_spec list = [
    {name = "math-style", inherited = true, initial = "compact"},
    {name = "math-shift", inherited = true, initial = "normal"},
    {name = "math-depth", inherited = true, initial = "0"},
    {name = "direction",  inherited = true, initial = "ltr"}
  ]

  val mathmlRegistry : CssCascade.registry =
    CssCascade.registerAll mathmlSpecs CssCascade.coreRegistry

  val defaultMathmlConfig : CssCascade.config = {
    registry = mathmlRegistry,
    media = #media CssCascade.defaultConfig,
    matchEnv = CssSelect.defaultMatchEnv,
    userAgentSheets = [],
    authorSheets = [],
    importResolver = NONE,
    presAttrNames = fn _ => []
  }
end
