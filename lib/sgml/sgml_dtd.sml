(* Unexported opaque wrapper allowing internal lib/sgml modules to construct
   and inspect `SgmlDtd.dtd` while keeping it abstract to external clients. *)
structure SgmlDtdRep :>
sig
  type dtd
  val wrap : SgmlModel.dtd_data -> dtd
  val unwrap : dtd -> SgmlModel.dtd_data
end =
struct
  type dtd = SgmlModel.dtd_data
  fun wrap d = d
  fun unwrap d = d
end

(* Full ISO 8879 DTD & LPD representation and standalone compilation. *)
structure SgmlDtd : SGML_DTD =
struct
  datatype attr_type = datatype SgmlModel.attr_type
  datatype default_decl = datatype SgmlModel.default_decl
  type attr_decl = SgmlModel.attr_decl
  datatype tag_min = datatype SgmlModel.tag_min
  datatype content_particle = datatype SgmlModel.content_particle
  datatype content_spec = datatype SgmlModel.content_spec
  type element_decl = SgmlModel.element_decl
  datatype internal_entity_kind = datatype SgmlModel.internal_entity_kind
  datatype external_entity_kind = datatype SgmlModel.external_entity_kind
  type external_id = SgmlModel.external_id
  datatype entity_value = datatype SgmlModel.entity_value
  type entity_decl = SgmlModel.entity_decl
  type notation_decl = SgmlModel.notation_decl
  type shortref_map = SgmlModel.shortref_map
  datatype link_kind = datatype SgmlModel.link_kind
  type link_rule = SgmlModel.link_rule
  type linktype_decl = SgmlModel.linktype_decl

  type dtd = SgmlDtdRep.dtd

  val empty : dtd = SgmlDtdRep.wrap SgmlModel.emptyDtdData

  fun parseDtd (cfg : SgmlConfig.config) (src : string) : dtd =
    SgmlDtdRep.wrap (SgmlDtdParse.parseStandaloneDtd (cfg, SgmlConfig.declOf cfg, src))

  fun doctypeName d = #doctypeName (SgmlDtdRep.unwrap d)
  fun elements d = StringMap.listItems (#elements (SgmlDtdRep.unwrap d))
  fun lookupElement (d, gi) = StringMap.find (#elements (SgmlDtdRep.unwrap d), gi)

  fun attlistOf (d, gi) =
    let
      val raw = SgmlDtdRep.unwrap d
      val base =
        case StringMap.find (#attlists raw, gi) of
          SOME xs => xs
        | NONE => #implicitAttlist raw
    in
      SgmlDtdParse.mergeAttlists (base, #allAttlist raw)
    end

  fun generalEntities d = StringMap.listItems (#generalEntities (SgmlDtdRep.unwrap d))
  fun parameterEntities d = StringMap.listItems (#parameterEntities (SgmlDtdRep.unwrap d))
  fun defaultEntity d = #defaultEntity (SgmlDtdRep.unwrap d)
  fun notations d = StringMap.listItems (#notations (SgmlDtdRep.unwrap d))
  fun shortrefMaps d = StringMap.listItems (#shortrefMaps (SgmlDtdRep.unwrap d))
  fun useMapOf (d, gi) = StringMap.find (#useMaps (SgmlDtdRep.unwrap d), gi)
  fun linktypes d = StringMap.listItems (#linktypes (SgmlDtdRep.unwrap d))
  fun capacityTotals d = #capacityTotals (SgmlDtdRep.unwrap d)
end
