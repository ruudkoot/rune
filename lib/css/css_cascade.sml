(* Implements: CSS_CASCADE *)
structure CssCascade : CSS_CASCADE =
struct
  type property_spec = CssCascadeCore.property_spec
  type registry = CssCascadeCore.registry

  val emptyRegistry = CssCascadeCore.emptyRegistry
  val coreRegistry = CssCascadeCore.coreRegistry
  val register = CssCascadeCore.register
  val registerAll = CssCascadeCore.registerAll
  val lookupProperty = CssCascadeCore.lookupProperty

  type config = CssCascadeCore.config
  val defaultConfig = CssCascadeCore.defaultConfig

  type computed_style = CssCascadeCore.computed_style
  val get = CssCascadeCore.get
  val getCustom = CssCascadeCore.getCustom
  val allCustom = CssCascadeCore.allCustom
  val allProperties = CssCascadeCore.allProperties
  val toList = CssCascadeCore.toList
  val resolveVars = CssCascadeCore.resolveVars
end
