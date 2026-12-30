(* Full ISO 8879:1986 + Amd 1 + TC1 (Annex J) + TC2 (Annex K WebSGML)
   SGML Declaration parser, serializer, and curated built-in declarations. *)
structure SgmlDecl :> SGML_DECL =
struct
  datatype desc_target =
      BaseChar of int
    | Unused
    | LiteralDesc of string

  type desc_range = {
    first : int,
    count : int,
    target : desc_target
  }

  type baseset_block = {
    publicId : string,
    ranges : desc_range list
  }

  type charset = baseset_block list

  datatype capacity =
      CapacityNone
    | CapacityPublic of string
    | CapacityTable of (string * int) list

  datatype scope = ScopeDocument | ScopeInstance

  datatype shunchar =
      ShuncharNone
    | ShuncharSpec of {controls : bool, chars : int list}

  datatype function_class =
      FunChar | MsiChar | MsoChar | MssChar | SepChar

  type function_set = {
    re : int,
    rs : int,
    space : int,
    extras : (string * function_class * int) list
  }

  type code_range = int * int

  type naming = {
    lcnmstrt : int list,
    ucnmstrt : int list,
    lcnmchar : int list,
    ucnmchar : int list,
    namestrtRanges : code_range list,
    namecharRanges : code_range list,
    generalCaseFold : bool,
    entityCaseFold : bool
  }

  datatype delim_role =
      AND | COM | CRO | DSC | DSO | DTGC | DTGO | ERO | ETAGO
    | GRPC | GRPO | HCRO | LIT | LITA | MDC | MDO | MINUS | MSC
    | NESTC | NET | OPT | OR | PERO | PIC | PIO | PLUS | REFC
    | REP | RNI | SEQ | STAGO | TAGC | VI

  type delim_set = {
    general : (delim_role * string) list,
    shortrefNone : bool,
    shortrefAdd : string list
  }

  datatype quantity =
      QuantityNone
    | QuantityTable of (string * int) list

  type syntax = {
    publicId : string option,
    shunchar : shunchar,
    charset : charset,
    functions : function_set,
    naming : naming,
    delims : delim_set,
    reservedNames : (string * string) list,
    quantity : quantity,
    switches : (int * int) list,
    syntaxEntities : (string * int) list
  }

  datatype netenabl = NetNone | NetImmed | NetAll
  datatype imply_element = ImplyElemNo | ImplyElemYes | ImplyElemAnyOther
  datatype validity_mode = ValidityType | ValidityNoAssert
  datatype ent_ref_mode = EntRefAny | EntRefInternal | EntRefNone

  type shorttag_spec = {
    startEmpty : bool,
    startUnclosed : bool,
    startNetenabl : netenabl,
    endEmpty : bool,
    endUnclosed : bool,
    attrDefault : bool,
    attrOmitName : bool,
    attrValue : bool
  }

  type implydef_spec = {
    attlist : bool,
    doctype : bool,
    element : imply_element,
    entity : bool,
    notation : bool
  }

  type features = {
    datatag : bool,
    omittag : bool,
    rank : bool,
    shorttag : shorttag_spec,
    emptynrm : bool,
    implydef : implydef_spec,
    linkSimple : int option,
    linkImplicit : bool,
    linkExplicit : int option,
    concur : int option,
    subdoc : int option,
    formal : bool,
    urn : bool,
    keepRsRe : bool,
    validity : validity_mode,
    entitiesRef : ent_ref_mode,
    entitiesIntegral : bool
  }

  type decl = {
    isoVersion : string,
    charset : charset,
    capacity : capacity,
    scope : scope,
    syntax : syntax,
    features : features,
    appinfo : string option,
    seeAlso : string list
  }

  (* ---- Reference Concrete Syntax tables (ISO 8879:1986 Clause 13.4) ---- *)

  val refGeneralDelims : (delim_role * string) list = [
    (AND, "&"), (COM, "--"), (CRO, "&#"), (DSC, "]"), (DSO, "["),
    (DTGC, "]"), (DTGO, "["), (ERO, "&"), (ETAGO, "</"), (GRPC, ")"),
    (GRPO, "("), (LIT, "\""), (LITA, "'"), (MDC, ">"), (MDO, "<!"),
    (MINUS, "-"), (MSC, "]]"), (NET, "/"), (OPT, "?"), (OR, "|"),
    (PERO, "%"), (PIC, ">"), (PIO, "<?"), (PLUS, "+"), (REFC, ";"),
    (REP, "*"), (RNI, "#"), (SEQ, ","), (STAGO, "<"), (TAGC, ">"),
    (VI, "=")
  ]

  val refCapacity : (string * int) list = [
    ("TOTALCAP", 35000), ("ENTCAP", 35000), ("ENTCHCAP", 35000),
    ("ELEMCAP", 35000), ("GRPCAP", 35000), ("EXGRPCAP", 35000),
    ("EXNMCAP", 35000), ("ATTCAP", 35000), ("ATTCHCAP", 35000),
    ("AVGRPCAP", 35000), ("NOTCAP", 35000), ("NOTCHCAP", 35000),
    ("IDCAP", 35000), ("IDREFCAP", 35000), ("MAPCAP", 35000),
    ("LKSETCAP", 35000), ("LKNMCAP", 35000)
  ]

  val refQuantity : (string * int) list = [
    ("ATTCNT", 40), ("ATTSPLEN", 960), ("BSEQLEN", 960),
    ("DTAGLEN", 16), ("DTEMPLEN", 16), ("ENTLVL", 16),
    ("GRPCNT", 32), ("GRPGTCNT", 96), ("GRPLVL", 16),
    ("LITLEN", 240), ("NAMELEN", 8), ("NORMSEP", 2),
    ("PILEN", 240), ("TAGLEN", 960), ("TAGLVL", 24)
  ]

  val iso646PublicId =
    "ISO 646:1983//CHARSET International Reference Version (IRV)//ESC 2/5 4/0"

  val ucs4PublicId =
    "ISO Registration Number 177//CHARSET ISO/IEC 10646-1:1993 UCS-4 with implementation level 3//ESC 2/5 2/15 4/6"

  val refCharset : charset = [{
    publicId = iso646PublicId,
    ranges = [
      {first = 0, count = 9, target = Unused},
      {first = 9, count = 2, target = BaseChar 9},
      {first = 11, count = 2, target = Unused},
      {first = 13, count = 1, target = BaseChar 13},
      {first = 14, count = 18, target = Unused},
      {first = 32, count = 95, target = BaseChar 32},
      {first = 127, count = 1, target = Unused}
    ]
  }]

  val ucs4Charset : charset = [{
    publicId = ucs4PublicId,
    ranges = [
      {first = 0, count = 9, target = Unused},
      {first = 9, count = 2, target = BaseChar 9},
      {first = 11, count = 2, target = Unused},
      {first = 13, count = 1, target = BaseChar 13},
      {first = 14, count = 18, target = Unused},
      {first = 32, count = 95, target = BaseChar 32},
      {first = 127, count = 1, target = Unused},
      {first = 128, count = 32, target = Unused},
      {first = 160, count = 55136, target = BaseChar 160},
      {first = 55296, count = 2048, target = Unused},
      {first = 57344, count = 8190, target = BaseChar 57344},
      {first = 65534, count = 2, target = Unused},
      {first = 65536, count = 1048576, target = BaseChar 65536}
    ]
  }]

  val refSyntaxCharset : charset = [{
    publicId = iso646PublicId,
    ranges = [{first = 0, count = 128, target = BaseChar 0}]
  }]

  val refFunctions : function_set = {
    re = 13, rs = 10, space = 32,
    extras = [("TAB", SepChar, 9)]
  }

  val refNaming : naming = {
    lcnmstrt = [], ucnmstrt = [],
    lcnmchar = [Char.ord #".", Char.ord #"-"],
    ucnmchar = [Char.ord #".", Char.ord #"-"],
    namestrtRanges = [], namecharRanges = [],
    generalCaseFold = true,
    entityCaseFold = false
  }

  val refShunchar : shunchar =
    ShuncharSpec {
      controls = true,
      chars = [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,
               21,22,23,24,25,26,27,28,29,30,31,127,255]
    }

  val refSyntax : syntax = {
    publicId = NONE,
    shunchar = refShunchar,
    charset = refSyntaxCharset,
    functions = refFunctions,
    naming = refNaming,
    delims = {general = refGeneralDelims, shortrefNone = false, shortrefAdd = []},
    reservedNames = [],
    quantity = QuantityTable refQuantity,
    switches = [],
    syntaxEntities = []
  }

  val shorttagAllNo : shorttag_spec = {
    startEmpty = false, startUnclosed = false, startNetenabl = NetNone,
    endEmpty = false, endUnclosed = false,
    attrDefault = false, attrOmitName = false, attrValue = false
  }

  val shorttagAllYes : shorttag_spec = {
    startEmpty = true, startUnclosed = true, startNetenabl = NetAll,
    endEmpty = true, endUnclosed = true,
    attrDefault = true, attrOmitName = true, attrValue = true
  }

  val implydefAllNo : implydef_spec = {
    attlist = false, doctype = false, element = ImplyElemNo,
    entity = false, notation = false
  }

  val refFeatures : features = {
    datatag = false, omittag = false, rank = false,
    shorttag = shorttagAllNo, emptynrm = false, implydef = implydefAllNo,
    linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
    concur = NONE, subdoc = NONE, formal = false, urn = false,
    keepRsRe = false, validity = ValidityType,
    entitiesRef = EntRefAny, entitiesIntegral = false
  }

  fun overrideAssoc (base : (string * int) list, overrides : (string * int) list) =
    let
      fun setOne ((k, v), acc) =
        let
          fun loop [] = [(k, v)]
            | loop ((k0, v0) :: rest) =
                if k0 = k then (k, v) :: rest else (k0, v0) :: loop rest
        in loop acc
        end
    in
      List.foldl setOne base overrides
    end

  fun overrideDelim (base : (delim_role * string) list, overrides : (delim_role * string) list) =
    let
      fun setOne ((k, v), acc) =
        let
          fun loop [] = [(k, v)]
            | loop ((k0, v0) :: rest) =
                if k0 = k then (k, v) :: rest else (k0, v0) :: loop rest
        in loop acc
        end
    in
      List.foldl setOne base overrides
    end

  val reference : decl = {
    isoVersion = "ISO 8879:1986",
    charset = refCharset,
    capacity = CapacityTable refCapacity,
    scope = ScopeDocument,
    syntax = refSyntax,
    features = refFeatures,
    appinfo = NONE,
    seeAlso = []
  }

  val basic : decl = {
    isoVersion = "ISO 8879:1986",
    charset = ucs4Charset,
    capacity = CapacityNone,
    scope = ScopeDocument,
    syntax = {
      publicId = NONE,
      shunchar = refShunchar,
      charset = refSyntaxCharset,
      functions = refFunctions,
      naming = {
        lcnmstrt = [], ucnmstrt = [],
        lcnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_", Char.ord #":"],
        ucnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_", Char.ord #":"],
        namestrtRanges = [], namecharRanges = [],
        generalCaseFold = true, entityCaseFold = false
      },
      delims = {
        general = overrideDelim (refGeneralDelims, [(HCRO, "&#x")]),
        shortrefNone = false,
        shortrefAdd = []
      },
      reservedNames = [],
      quantity = QuantityNone,
      switches = [],
      syntaxEntities = []
    },
    features = {
      datatag = false, omittag = true, rank = false,
      shorttag = shorttagAllYes, emptynrm = false, implydef = implydefAllNo,
      linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
      concur = NONE, subdoc = NONE, formal = true, urn = false,
      keepRsRe = false, validity = ValidityType,
      entitiesRef = EntRefAny, entitiesIntegral = false
    },
    appinfo = NONE,
    seeAlso = []
  }

  val openspImplied : decl = {
    isoVersion = "ISO 8879:1986",
    charset = ucs4Charset,
    capacity = CapacityNone,
    scope = ScopeDocument,
    syntax = {
      publicId = NONE,
      shunchar = refShunchar,
      charset = refSyntaxCharset,
      functions = refFunctions,
      naming = {
        lcnmstrt = [], ucnmstrt = [],
        lcnmchar = [Char.ord #"-", Char.ord #".", Char.ord #"_", Char.ord #":"],
        ucnmchar = [Char.ord #"-", Char.ord #".", Char.ord #"_", Char.ord #":"],
        namestrtRanges = [], namecharRanges = [],
        generalCaseFold = true, entityCaseFold = false
      },
      delims = {
        general = overrideDelim (refGeneralDelims, [(HCRO, "&#x")]),
        shortrefNone = false,
        shortrefAdd = []
      },
      reservedNames = [],
      quantity = QuantityTable (overrideAssoc (refQuantity, [
        ("ATTCNT", 99999999), ("ATTSPLEN", 99999999), ("DTEMPLEN", 24000),
        ("ENTLVL", 99999999), ("GRPCNT", 99999999), ("GRPGTCNT", 99999999),
        ("GRPLVL", 99999999), ("LITLEN", 24000), ("NAMELEN", 99999999),
        ("PILEN", 24000), ("TAGLEN", 99999999), ("TAGLVL", 99999999)
      ])),
      switches = [],
      syntaxEntities = []
    },
    features = {
      datatag = false, omittag = true, rank = true,
      shorttag = shorttagAllYes, emptynrm = false, implydef = implydefAllNo,
      linkSimple = SOME 1000, linkImplicit = true, linkExplicit = SOME 1,
      concur = NONE, subdoc = SOME 99999999, formal = true, urn = false,
      keepRsRe = false, validity = ValidityType,
      entitiesRef = EntRefAny, entitiesIntegral = false
    },
    appinfo = NONE,
    seeAlso = []
  }

  val html4 : decl = {
    isoVersion = "ISO 8879:1986 (WWW)",
    charset = ucs4Charset,
    capacity = CapacityTable (overrideAssoc (refCapacity, [
      ("TOTALCAP", 150000), ("GRPCAP", 150000), ("ENTCAP", 150000)
    ])),
    scope = ScopeDocument,
    syntax = {
      publicId = NONE,
      shunchar = ShuncharSpec {
        controls = true,
        chars = [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,
                 21,22,23,24,25,26,27,28,29,30,31,127]
      },
      charset = refSyntaxCharset,
      functions = refFunctions,
      naming = {
        lcnmstrt = [], ucnmstrt = [],
        lcnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_", Char.ord #":"],
        ucnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_", Char.ord #":"],
        namestrtRanges = [], namecharRanges = [],
        generalCaseFold = true, entityCaseFold = false
      },
      delims = {
        general = overrideDelim (refGeneralDelims, [(HCRO, "&#x")]),
        shortrefNone = false,
        shortrefAdd = []
      },
      reservedNames = [],
      quantity = QuantityTable (overrideAssoc (refQuantity, [
        ("ATTCNT", 60), ("ATTSPLEN", 65536), ("LITLEN", 65536),
        ("NAMELEN", 65536), ("PILEN", 65536), ("TAGLVL", 100),
        ("TAGLEN", 65536), ("GRPGTCNT", 150), ("GRPCNT", 64)
      ])),
      switches = [],
      syntaxEntities = []
    },
    features = {
      datatag = false, omittag = true, rank = false,
      shorttag = shorttagAllYes, emptynrm = false, implydef = implydefAllNo,
      linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
      concur = NONE, subdoc = NONE, formal = true, urn = false,
      keepRsRe = false, validity = ValidityType,
      entitiesRef = EntRefAny, entitiesIntegral = false
    },
    appinfo = NONE,
    seeAlso = []
  }

  val docbook4 : decl = {
    isoVersion = "ISO 8879:1986",
    charset = [
      {publicId = iso646PublicId,
       ranges = #ranges (hd refCharset)},
      {publicId = "ISO Registration Number 100//CHARSET ECMA-94 Right Part of Latin Alphabet Nr. 1//ESC 2/13 4/1",
       ranges = [
         {first = 128, count = 32, target = Unused},
         {first = 160, count = 96, target = BaseChar 32}
       ]}
    ],
    capacity = CapacityTable (overrideAssoc (refCapacity, [
      ("TOTALCAP", 99000000), ("ATTCAP", 1000000), ("ATTCHCAP", 1000000),
      ("AVGRPCAP", 1000000), ("ELEMCAP", 1000000), ("ENTCAP", 1000000),
      ("ENTCHCAP", 1000000), ("GRPCAP", 1000000), ("IDCAP", 32000000),
      ("IDREFCAP", 32000000)
    ])),
    scope = ScopeDocument,
    syntax = {
      publicId = NONE,
      shunchar = ShuncharSpec {
        controls = true,
        chars = List.tabulate (32, fn i => i) @ [127] @ List.tabulate (32, fn i => 128 + i)
      },
      charset = refSyntaxCharset,
      functions = refFunctions,
      naming = {
        lcnmstrt = [], ucnmstrt = [],
        lcnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_"],
        ucnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_"],
        namestrtRanges = [], namecharRanges = [],
        generalCaseFold = true, entityCaseFold = false
      },
      delims = {general = refGeneralDelims, shortrefNone = false, shortrefAdd = []},
      reservedNames = [],
      quantity = QuantityTable (overrideAssoc (refQuantity, [
        ("ATTCNT", 256), ("GRPCNT", 253), ("GRPGTCNT", 253),
        ("LITLEN", 8092), ("NAMELEN", 44), ("TAGLVL", 100)
      ])),
      switches = [],
      syntaxEntities = []
    },
    features = {
      datatag = false, omittag = false, rank = false,
      shorttag = shorttagAllYes, emptynrm = false, implydef = implydefAllNo,
      linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
      concur = NONE, subdoc = NONE, formal = true, urn = false,
      keepRsRe = false, validity = ValidityType,
      entitiesRef = EntRefAny, entitiesIntegral = false
    },
    appinfo = NONE,
    seeAlso = []
  }

  val iso15445 : decl = {
    isoVersion = "ISO 8879:1986 (WWW)",
    charset = ucs4Charset,
    capacity = CapacityTable (overrideAssoc (refCapacity, [
      ("TOTALCAP", 150000), ("GRPCAP", 150000), ("ENTCAP", 150000)
    ])),
    scope = ScopeDocument,
    syntax = #syntax html4,
    features = {
      datatag = false, omittag = true, rank = false,
      shorttag = shorttagAllYes, emptynrm = false, implydef = implydefAllNo,
      linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
      concur = NONE, subdoc = NONE, formal = true, urn = false,
      keepRsRe = false, validity = ValidityType,
      entitiesRef = EntRefAny, entitiesIntegral = false
    },
    appinfo = NONE,
    seeAlso = ["ISO/IEC 15445:2000//DOCUMENT HyperText Markup Language//EN"]
  }

  val xml10 : decl = {
    isoVersion = "ISO 8879:1986 (WWW)",
    charset = ucs4Charset,
    capacity = CapacityNone,
    scope = ScopeDocument,
    syntax = {
      publicId = NONE,
      shunchar = ShuncharNone,
      charset = [{publicId = ucs4PublicId, ranges = [{first = 0, count = 1114112, target = BaseChar 0}]}],
      functions = refFunctions,
      naming = {
        lcnmstrt = [], ucnmstrt = [], lcnmchar = [], ucnmchar = [],
        namestrtRanges = [(58, 58), (95, 95), (192, 214), (216, 246), (248, 767),
                          (880, 893), (895, 8191), (8204, 8205), (8304, 8591),
                          (11264, 12271), (12289, 55295), (63744, 64975),
                          (65008, 65533), (65536, 983039)],
        namecharRanges = [(45, 46), (48, 57), (183, 183), (768, 879), (8255, 8256)],
        generalCaseFold = false,
        entityCaseFold = false
      },
      delims = {
        general = overrideDelim (refGeneralDelims, [
          (HCRO, "&#x"), (NESTC, "/"), (NET, ">"), (PIC, "?>")
        ]),
        shortrefNone = true,
        shortrefAdd = []
      },
      reservedNames = [],
      quantity = QuantityNone,
      switches = [],
      syntaxEntities = [("amp", 38), ("lt", 60), ("gt", 62), ("quot", 34), ("apos", 39)]
    },
    features = {
      datatag = false, omittag = false, rank = false,
      shorttag = {
        startEmpty = false, startUnclosed = false, startNetenabl = NetImmed,
        endEmpty = false, endUnclosed = false,
        attrDefault = true, attrOmitName = false, attrValue = false
      },
      emptynrm = true,
      implydef = {
        attlist = true, doctype = false, element = ImplyElemYes,
        entity = false, notation = true
      },
      linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
      concur = NONE, subdoc = NONE, formal = false, urn = false,
      keepRsRe = true, validity = ValidityNoAssert,
      entitiesRef = EntRefAny, entitiesIntegral = true
    },
    appinfo = NONE,
    seeAlso = ["ISO 8879//NOTATION Extensible Markup Language (XML) 1.0//EN"]
  }

  val webSgml : decl = {
    isoVersion = "ISO 8879:1986 (WWW)",
    charset = ucs4Charset,
    capacity = CapacityNone,
    scope = ScopeDocument,
    syntax = {
      publicId = NONE,
      shunchar = ShuncharNone,
      charset = [{publicId = ucs4PublicId, ranges = [{first = 0, count = 1114112, target = BaseChar 0}]}],
      functions = refFunctions,
      naming = {
        lcnmstrt = [], ucnmstrt = [],
        lcnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_", Char.ord #":"],
        ucnmchar = [Char.ord #".", Char.ord #"-", Char.ord #"_", Char.ord #":"],
        namestrtRanges = #namestrtRanges (#naming (#syntax xml10)),
        namecharRanges = #namecharRanges (#naming (#syntax xml10)),
        generalCaseFold = false,
        entityCaseFold = false
      },
      delims = {
        general = overrideDelim (refGeneralDelims, [
          (HCRO, "&#x"), (NESTC, "/"), (NET, ">"), (PIC, "?>")
        ]),
        shortrefNone = false,
        shortrefAdd = []
      },
      reservedNames = [],
      quantity = QuantityNone,
      switches = [],
      syntaxEntities = [("amp", 38), ("lt", 60), ("gt", 62), ("quot", 34), ("apos", 39)]
    },
    features = {
      datatag = false, omittag = true, rank = false,
      shorttag = {
        startEmpty = true, startUnclosed = true, startNetenabl = NetImmed,
        endEmpty = true, endUnclosed = true,
        attrDefault = true, attrOmitName = true, attrValue = true
      },
      emptynrm = true,
      implydef = {
        attlist = true, doctype = true, element = ImplyElemYes,
        entity = false, notation = true
      },
      linkSimple = NONE, linkImplicit = false, linkExplicit = NONE,
      concur = NONE, subdoc = SOME 16, formal = true, urn = false,
      keepRsRe = false, validity = ValidityNoAssert,
      entitiesRef = EntRefAny, entitiesIntegral = false
    },
    appinfo = NONE,
    seeAlso = []
  }

  (* ---- Accessors & modifiers ---- *)

  fun isoVersionOf (d : decl) = #isoVersion d
  fun charsetOf (d : decl) = #charset d
  fun capacityOf (d : decl) = #capacity d
  fun scopeOf (d : decl) = #scope d
  fun syntaxOf (d : decl) = #syntax d
  fun featuresOf (d : decl) = #features d
  fun appinfoOf (d : decl) = #appinfo d
  fun seeAlsoOf (d : decl) = #seeAlso d

  fun withFeatures f (d : decl) = {
    isoVersion = #isoVersion d, charset = #charset d, capacity = #capacity d,
    scope = #scope d, syntax = #syntax d, features = f,
    appinfo = #appinfo d, seeAlso = #seeAlso d
  }

  fun withSyntax s (d : decl) = {
    isoVersion = #isoVersion d, charset = #charset d, capacity = #capacity d,
    scope = #scope d, syntax = s, features = #features d,
    appinfo = #appinfo d, seeAlso = #seeAlso d
  }

  fun withScope sc (d : decl) = {
    isoVersion = #isoVersion d, charset = #charset d, capacity = #capacity d,
    scope = sc, syntax = #syntax d, features = #features d,
    appinfo = #appinfo d, seeAlso = #seeAlso d
  }

  fun withAppinfo a (d : decl) = {
    isoVersion = #isoVersion d, charset = #charset d, capacity = #capacity d,
    scope = #scope d, syntax = #syntax d, features = #features d,
    appinfo = a, seeAlso = #seeAlso d
  }

  (* ---- Delimiter, naming & case-folding helpers ---- *)

  fun delimOf (syn : syntax, role : delim_role) : string option =
    let
      fun find [] = NONE
        | find ((r, s) :: rest) = if r = role then SOME s else find rest
    in
      find (#general (#delims syn))
    end

  fun inIntList (x : int, xs : int list) =
    case xs of
      [] => false
    | y :: rest => x = y orelse inIntList (x, rest)

  fun inRanges (x : int, rs : code_range list) =
    case rs of
      [] => false
    | (lo, hi) :: rest => (x >= lo andalso x <= hi) orelse inRanges (x, rest)

  fun isAsciiLetter cp =
    (cp >= 65 andalso cp <= 90) orelse (cp >= 97 andalso cp <= 122)

  fun isAsciiDigit cp = cp >= 48 andalso cp <= 57

  fun isNameStart (syn : syntax, cp : int) : bool =
    let val nm = #naming syn
    in
      isAsciiLetter cp
      orelse inIntList (cp, #lcnmstrt nm)
      orelse inIntList (cp, #ucnmstrt nm)
      orelse inRanges (cp, #namestrtRanges nm)
    end

  fun isNameChar (syn : syntax, cp : int) : bool =
    let val nm = #naming syn
    in
      isNameStart (syn, cp)
      orelse isAsciiDigit cp
      orelse inIntList (cp, #lcnmchar nm)
      orelse inIntList (cp, #ucnmchar nm)
      orelse inRanges (cp, #namecharRanges nm)
    end

  fun foldWith (nm : naming, doFold : bool) (s : string) : string =
    if not doFold then s
    else
      let
        val n = String.size s
        val noExtraMap = null (#lcnmstrt nm) andalso
                         (null (#lcnmchar nm) orelse #lcnmchar nm = #ucnmchar nm)
        (* Fast path: pure ASCII with no lowercase ASCII letters and no custom fold table *)
        fun checkAlreadyFolded i =
          if i >= n then true
          else
            let val b = Char.ord (String.sub (s, i))
            in
              if b >= 128 then false
              else if b >= 97 andalso b <= 122 then false
              else checkAlreadyFolded (i + 1)
            end
      in
        if noExtraMap andalso checkAlreadyFolded 0 then s
        else
          let
            (* Pairwise LCNMSTRT->UCNMSTRT and LCNMCHAR->UCNMCHAR plus ASCII a-z -> A-Z *)
            fun mapCp cp =
              if cp >= 97 andalso cp <= 122 then cp - 32
              else if noExtraMap then cp
              else
                let
                  fun lookup ([], _) = NONE
                    | lookup (_, []) = NONE
                    | lookup (l :: ls, u :: us) =
                        if l = cp then SOME u else lookup (ls, us)
                in
                  case lookup (#lcnmstrt nm, #ucnmstrt nm) of
                    SOME u => u
                  | NONE =>
                      (case lookup (#lcnmchar nm, #ucnmchar nm) of
                         SOME u => u
                       | NONE => cp)
                end
            val buf = CharBuf.new n
            fun loop i =
              if i >= n then CharBuf.toString buf
              else
                let val b = Char.ord (String.sub (s, i))
                in
                  if b < 128 then
                    let val cp' = mapCp b
                    in
                      if cp' < 128 then CharBuf.pushChar (buf, Char.chr cp')
                      else CharBuf.pushString (buf, Utf8.encode cp');
                      loop (i + 1)
                    end
                  else
                    let
                      val (cp, w) = Utf8.next (s, i)
                      val cp' = mapCp cp
                    in
                      if cp' < 128 then CharBuf.pushChar (buf, Char.chr cp')
                      else CharBuf.pushString (buf, Utf8.encode cp');
                      loop (i + w)
                    end
                end
          in
            loop 0
          end
      end

  fun foldGeneralName (syn : syntax) =
    foldWith (#naming syn, #generalCaseFold (#naming syn))

  fun foldEntityName (syn : syntax) =
    foldWith (#naming syn, #entityCaseFold (#naming syn))

  (* ---- Delimiter role name tables ---- *)

  val roleNames : (string * delim_role) list = [
    ("AND", AND), ("COM", COM), ("CRO", CRO), ("DSC", DSC), ("DSO", DSO),
    ("DTGC", DTGC), ("DTGO", DTGO), ("ERO", ERO), ("ETAGO", ETAGO),
    ("GRPC", GRPC), ("GRPO", GRPO), ("HCRO", HCRO), ("LIT", LIT),
    ("LITA", LITA), ("MDC", MDC), ("MDO", MDO), ("MINUS", MINUS),
    ("MSC", MSC), ("NESTC", NESTC), ("NET", NET), ("OPT", OPT),
    ("OR", OR), ("PERO", PERO), ("PIC", PIC), ("PIO", PIO), ("PLUS", PLUS),
    ("REFC", REFC), ("REP", REP), ("RNI", RNI), ("SEQ", SEQ),
    ("STAGO", STAGO), ("TAGC", TAGC), ("VI", VI)
  ]

  fun roleFromName s =
    let
      val u = Ascii.toUpper s
      fun find [] = NONE
        | find ((k, r) :: rest) = if k = u then SOME r else find rest
    in find roleNames
    end

  fun nameOfRole r =
    let
      fun find [] = "UNKNOWN"
        | find ((k, r0) :: rest) = if r0 = r then k else find rest
    in find roleNames
    end

  (* ---- SGML Declaration Parser (`<!SGML ...>`) ---- *)

  datatype tok =
      TWord of string * SgmlPos.pos
    | TLit of string * SgmlPos.pos
    | TClose of SgmlPos.pos
    | TEof of SgmlPos.pos

  fun declError (pos, code, msg) =
    raise SgmlPos.SgmlError {
      category = SgmlPos.Declaration,
      code = code,
      message = msg,
      span = SgmlPos.spanAt (NONE, pos),
      context = NONE
    }

  (* Expand decimal/hex numeric char refs inside SGML parameter literals
     (e.g. `HCRO "&#38;#x"` -> `"&#x"` per ISO 8879 Clause 13.4.6). *)
  fun expandParamLiteral (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun parseDec (i, acc) =
        if i < n andalso Ascii.isDigit (String.sub (s, i)) then
          let
            val d = Char.ord (String.sub (s, i)) - 48
            val next = if acc > 0x10FFFF then 0x110000 else acc * 10 + d
          in parseDec (i + 1, next)
          end
        else (acc, i)
      fun loop i =
        if i >= n then CharBuf.toString buf
        else if String.sub (s, i) = #"&" andalso i + 2 < n andalso String.sub (s, i + 1) = #"#"
                andalso Ascii.isDigit (String.sub (s, i + 2)) then
          let
            val (cp, j) = parseDec (i + 2, 0)
            val j' = if j < n andalso String.sub (s, j) = #";" then j + 1 else j
          in
            if Utf8.isScalar cp then CharBuf.pushString (buf, Utf8.encode cp)
            else CharBuf.pushString (buf, String.substring (s, i, j' - i));
            loop j'
          end
        else
          (CharBuf.pushChar (buf, String.sub (s, i)); loop (i + 1))
    in
      loop 0
    end

  fun tokenizeDecl (src : string) : tok list =
    let
      val n = String.size src
      fun advancePos (p : SgmlPos.pos, c : char) : SgmlPos.pos =
        if c = #"\n" then {byteOffset = IntInf.+ (#byteOffset p, IntInf.fromInt 1), bitOffset = 0, line = #line p + 1, column = 1}
        else {byteOffset = IntInf.+ (#byteOffset p, IntInf.fromInt 1), bitOffset = 0, line = #line p, column = #column p + 1}

      fun skipWsAndComments (i, p) =
        if i >= n then (i, p)
        else
          let val c = String.sub (src, i)
          in
            if Ascii.isSpace c then
              skipWsAndComments (i + 1, advancePos (p, c))
            else if c = #"-" andalso i + 1 < n andalso String.sub (src, i + 1) = #"-" then
              let
                fun skipCom (j, q) =
                  if j >= n then declError (p, "UNCLOSED-COM", "unterminated comment in SGML declaration")
                  else if String.sub (src, j) = #"-" andalso j + 1 < n andalso String.sub (src, j + 1) = #"-" then
                    skipWsAndComments (j + 2, advancePos (advancePos (q, #"-"), #"-"))
                  else
                    skipCom (j + 1, advancePos (q, String.sub (src, j)))
              in
                skipCom (i + 2, advancePos (advancePos (p, #"-"), #"-"))
              end
            else (i, p)
          end

      fun readLit (qch, i, p, startP) =
        let
          val buf = CharBuf.new 32
          fun loop (j, q) =
            if j >= n then declError (startP, "UNCLOSED-LIT", "unterminated literal in SGML declaration")
            else
              let val c = String.sub (src, j)
              in
                if c = qch then (CharBuf.toString buf, j + 1, advancePos (q, c))
                else (CharBuf.pushChar (buf, c); loop (j + 1, advancePos (q, c)))
              end
        in
          loop (i, p)
        end

      fun isWordChar c =
        not (Ascii.isSpace c) andalso c <> #">" andalso c <> #"\"" andalso c <> #"'"

      fun readWord (i, p) =
        let
          val buf = CharBuf.new 16
          fun loop (j, q) =
            if j >= n then (CharBuf.toString buf, j, q)
            else
              let val c = String.sub (src, j)
              in
                if c = #"-" andalso j + 1 < n andalso String.sub (src, j + 1) = #"-" then
                  (CharBuf.toString buf, j, q)
                else if isWordChar c then
                  (CharBuf.pushChar (buf, c); loop (j + 1, advancePos (q, c)))
                else
                  (CharBuf.toString buf, j, q)
              end
        in
          loop (i, p)
        end

      fun loop (i, p, acc) =
        let val (i1, p1) = skipWsAndComments (i, p)
        in
          if i1 >= n then List.rev (TEof p1 :: acc)
          else
            let val c = String.sub (src, i1)
            in
              if c = #">" then
                List.rev (TEof (advancePos (p1, c)) :: TClose p1 :: acc)
              else if c = #"\"" orelse c = #"'" then
                let val (lit, i2, p2) = readLit (c, i1 + 1, advancePos (p1, c), p1)
                in loop (i2, p2, TLit (lit, p1) :: acc)
                end
              else
                let val (w, i2, p2) = readWord (i1, p1)
                in loop (i2, p2, TWord (w, p1) :: acc)
                end
            end
        end
    in
      loop (0, SgmlPos.start, [])
    end

  fun isAllDigits s =
    String.size s > 0 andalso CharVector.all Ascii.isDigit s

  fun parseIntToken (w, p) =
    if not (isAllDigits w) then
      declError (p, "BAD-INT", "expected non-negative integer, got " ^ w)
    else
      ((case Int.fromString w of
          SOME v => if v >= 0 then v else declError (p, "NEG-INT", "expected non-negative integer, got " ^ w)
        | NONE => declError (p, "BAD-INT", "expected integer, got " ^ w))
       handle Overflow => declError (p, "INT-OVERFLOW", "integer overflow in SGML declaration: " ^ w))

  fun parseRangeOrInt (w, p) : code_range option =
    let
      val parts = String.fields (fn c => c = #"-") w
    in
      case parts of
        [a] =>
          if isAllDigits a then SOME (let val v = parseIntToken (a, p) in (v, v) end)
          else NONE
      | [a, b] =>
          if isAllDigits a andalso isAllDigits b then
            let
              val lo = parseIntToken (a, p)
              val hi = parseIntToken (b, p)
            in
              if hi >= lo then SOME (lo, hi)
              else declError (p, "BAD-RANGE", "invalid character range " ^ w)
            end
          else NONE
      | _ => NONE
    end

  fun parse (src : string) : decl =
    let
      val toksRef = ref (tokenizeDecl src)
      fun peek () =
        case !toksRef of
          t :: _ => t
        | [] => TEof SgmlPos.start
      fun bump () =
        case !toksRef of
          t :: rest => (toksRef := rest; t)
        | [] => TEof SgmlPos.start

      fun peekWordU () =
        case peek () of
          TWord (w, _) => SOME (Ascii.toUpper w)
        | _ => NONE

      fun expectWord expected =
        case bump () of
          TWord (w, p) =>
            if Ascii.eqIgnoreCase (w, expected) then ()
            else declError (p, "EXPECT-KW", "expected " ^ expected ^ ", got " ^ w)
        | TLit (l, p) => declError (p, "EXPECT-KW", "expected " ^ expected ^ ", got literal \"" ^ l ^ "\"")
        | TClose p => declError (p, "EXPECT-KW", "expected " ^ expected ^ ", got '>'")
        | TEof p => declError (p, "EOF", "unexpected end of SGML declaration expecting " ^ expected)

      fun expectLit () =
        case bump () of
          TLit (l, _) => l
        | TWord (w, p) => declError (p, "EXPECT-LIT", "expected literal, got " ^ w)
        | TClose p => declError (p, "EXPECT-LIT", "expected literal, got '>'")
        | TEof p => declError (p, "EOF", "unexpected EOF expecting literal")

      fun expectInt () =
        case bump () of
          TWord (w, p) => parseIntToken (w, p)
        | TLit (l, p) => declError (p, "EXPECT-INT", "expected integer, got literal \"" ^ l ^ "\"")
        | TClose p => declError (p, "EXPECT-INT", "expected integer, got '>'")
        | TEof p => declError (p, "EOF", "unexpected EOF expecting integer")

      fun expectYesNo () =
        case bump () of
          TWord (w, p) =>
            let val u = Ascii.toUpper w
            in
              if u = "YES" then true
              else if u = "NO" then false
              else declError (p, "EXPECT-YN", "expected YES or NO, got " ^ w)
            end
        | TLit (_, p) => declError (p, "EXPECT-YN", "expected YES or NO")
        | TClose p => declError (p, "EXPECT-YN", "expected YES or NO")
        | TEof p => declError (p, "EOF", "expected YES or NO")

      fun expectYesNoOptInt () : int option =
        if expectYesNo () then
          case peek () of
            TWord (w, p) =>
              if isAllDigits w then (ignore (bump ()); SOME (parseIntToken (w, p)))
              else SOME 1
          | _ => SOME 1
        else NONE

      fun isIntWord w =
        String.size w > 0 andalso CharVector.all Ascii.isDigit w

      fun parseCharsetBlocks acc =
        case peekWordU () of
          SOME "BASESET" =>
            let
              val _ = bump ()
              val pubId = expectLit ()
              val _ = expectWord "DESCSET"
              fun readRanges racc =
                case peek () of
                  TWord (w, p) =>
                    if isIntWord w then
                      let
                        val _ = bump ()
                        val first = parseIntToken (w, p)
                        val count = expectInt ()
                        val target =
                          case bump () of
                            TWord (tw, tp) =>
                              if Ascii.eqIgnoreCase (tw, "UNUSED") then Unused
                              else BaseChar (parseIntToken (tw, tp))
                          | TLit (tl, _) => LiteralDesc tl
                          | TClose tp => declError (tp, "DESCSET", "expected DESCSET target")
                          | TEof tp => declError (tp, "EOF", "unexpected EOF in DESCSET")
                      in
                        readRanges ({first = first, count = count, target = target} :: racc)
                      end
                    else List.rev racc
                | _ => List.rev racc
              val ranges = readRanges []
            in
              parseCharsetBlocks ({publicId = pubId, ranges = ranges} :: acc)
            end
        | _ => List.rev acc

      fun parseCapacity () =
        let val _ = expectWord "CAPACITY"
        in
          case bump () of
            TWord (w, p) =>
              let val u = Ascii.toUpper w
              in
                if u = "NONE" then CapacityNone
                else if u = "PUBLIC" then CapacityPublic (expectLit ())
                else if u = "SGMLREF" then
                  let
                    fun readPairs acc =
                      case peekWordU () of
                        SOME kw =>
                          if kw = "SCOPE" then List.rev acc
                          else
                            let
                              val _ = bump ()
                              val v = expectInt ()
                            in readPairs ((kw, v) :: acc)
                            end
                      | _ => List.rev acc
                  in
                    CapacityTable (overrideAssoc (refCapacity, readPairs []))
                  end
                else declError (p, "CAPACITY", "invalid CAPACITY keyword " ^ w)
              end
          | TLit (_, p) => declError (p, "CAPACITY", "expected NONE, PUBLIC, or SGMLREF")
          | TClose p => declError (p, "CAPACITY", "unexpected '>' in CAPACITY")
          | TEof p => declError (p, "EOF", "unexpected EOF in CAPACITY")
        end

      fun parseScope () =
        let val _ = expectWord "SCOPE"
        in
          case bump () of
            TWord (w, p) =>
              let val u = Ascii.toUpper w
              in
                if u = "DOCUMENT" then ScopeDocument
                else if u = "INSTANCE" then ScopeInstance
                else declError (p, "SCOPE", "expected DOCUMENT or INSTANCE, got " ^ w)
              end
          | TLit (_, p) => declError (p, "SCOPE", "expected DOCUMENT or INSTANCE")
          | TClose p => declError (p, "SCOPE", "expected DOCUMENT or INSTANCE")
          | TEof p => declError (p, "EOF", "unexpected EOF in SCOPE")
        end

      fun parseSyntax () : syntax =
        let val _ = expectWord "SYNTAX"
        in
          case peekWordU () of
            SOME "PUBLIC" =>
              let
                val _ = bump ()
                val pubId = expectLit ()
                val switches =
                  case peekWordU () of
                    SOME "SWITCHES" =>
                      let
                        val _ = bump ()
                        fun readSw acc =
                          case peek () of
                            TWord (w, _) =>
                              if isIntWord w then
                                let val a = expectInt (); val b = expectInt ()
                                in readSw ((a, b) :: acc)
                                end
                              else List.rev acc
                          | _ => List.rev acc
                      in readSw []
                      end
                  | _ => []
              in
                {
                  publicId = SOME pubId,
                  shunchar = #shunchar refSyntax,
                  charset = #charset refSyntax,
                  functions = #functions refSyntax,
                  naming = #naming refSyntax,
                  delims = #delims refSyntax,
                  reservedNames = #reservedNames refSyntax,
                  quantity = #quantity refSyntax,
                  switches = switches,
                  syntaxEntities = []
                }
              end
          | _ =>
              let
                val _ = expectWord "SHUNCHAR"
                val shunchar =
                  case peekWordU () of
                    SOME "NONE" => (ignore (bump ()); ShuncharNone)
                  | _ =>
                      let
                        fun readShun (ctrls, acc) =
                          case peek () of
                            TWord (w, p) =>
                              if Ascii.eqIgnoreCase (w, "CONTROLS") then
                                (ignore (bump ()); readShun (true, acc))
                              else if isIntWord w then
                                (ignore (bump ()); readShun (ctrls, parseIntToken (w, p) :: acc))
                              else (ctrls, List.rev acc)
                          | _ => (ctrls, List.rev acc)
                        val (ctrls, cs) = readShun (false, [])
                      in ShuncharSpec {controls = ctrls, chars = cs}
                      end

                val synCharset = parseCharsetBlocks []

                val _ = expectWord "FUNCTION"
                fun readFuncs (re, rs, sp, extras) =
                  case peekWordU () of
                    SOME "NAMING" => {re = re, rs = rs, space = sp, extras = List.rev extras}
                  | SOME "RE" => (ignore (bump ()); readFuncs (expectInt (), rs, sp, extras))
                  | SOME "RS" => (ignore (bump ()); readFuncs (re, expectInt (), sp, extras))
                  | SOME "SPACE" => (ignore (bump ()); readFuncs (re, rs, expectInt (), extras))
                  | SOME fname =>
                      let
                        val _ = bump ()
                        val cls =
                          case bump () of
                            TWord (cw, cp) =>
                              (case Ascii.toUpper cw of
                                 "FUNCHAR" => FunChar
                               | "MSICHAR" => MsiChar
                               | "MSOCHAR" => MsoChar
                               | "MSSCHAR" => MssChar
                               | "SEPCHAR" => SepChar
                               | _ => declError (cp, "FUNC-CLASS", "unknown function class " ^ cw))
                          | _ => declError (SgmlPos.start, "FUNC-CLASS", "expected function class")
                        val code = expectInt ()
                      in
                        readFuncs (re, rs, sp, (fname, cls, code) :: extras)
                      end
                  | NONE => {re = re, rs = rs, space = sp, extras = List.rev extras}
                val funcs = readFuncs (13, 10, 32, [])

                val _ = expectWord "NAMING"
                fun readNameItems (charsAcc, rangesAcc) =
                  case peek () of
                    TLit (l, _) =>
                      let
                        val _ = bump ()
                        val cps = Utf8.explode (expandParamLiteral l)
                      in readNameItems (List.revAppend (cps, charsAcc), rangesAcc)
                      end
                  | TWord (w, p) =>
                      (case parseRangeOrInt (w, p) of
                         SOME r => (ignore (bump ()); readNameItems (charsAcc, r :: rangesAcc))
                       | NONE => (List.rev charsAcc, List.rev rangesAcc))
                  | _ => (List.rev charsAcc, List.rev rangesAcc)

                fun readNaming (lstrtR, ustrtR, lcharR, ucharR, nsRangesR, ncRangesR, gFold, eFold) =
                  case peekWordU () of
                    SOME "DELIM" =>
                      {lcnmstrt = List.rev lstrtR, ucnmstrt = List.rev ustrtR,
                       lcnmchar = List.rev lcharR, ucnmchar = List.rev ucharR,
                       namestrtRanges = List.rev nsRangesR, namecharRanges = List.rev ncRangesR,
                       generalCaseFold = gFold, entityCaseFold = eFold}
                  | SOME "LCNMSTRT" =>
                      let val _ = bump (); val (cs, rs) = readNameItems ([], [])
                      in readNaming (List.revAppend (cs, lstrtR), ustrtR, lcharR, ucharR,
                                     List.revAppend (rs, nsRangesR), ncRangesR, gFold, eFold)
                      end
                  | SOME "UCNMSTRT" =>
                      let val _ = bump (); val (cs, rs) = readNameItems ([], [])
                      in readNaming (lstrtR, List.revAppend (cs, ustrtR), lcharR, ucharR,
                                     List.revAppend (rs, nsRangesR), ncRangesR, gFold, eFold)
                      end
                  | SOME "NAMESTRT" =>
                      let val _ = bump (); val (cs, rs) = readNameItems ([], [])
                          val extraR = List.map (fn c => (c, c)) cs
                      in readNaming (lstrtR, ustrtR, lcharR, ucharR,
                                     List.revAppend (rs, List.revAppend (extraR, nsRangesR)), ncRangesR, gFold, eFold)
                      end
                  | SOME "LCNMCHAR" =>
                      let val _ = bump (); val (cs, rs) = readNameItems ([], [])
                      in readNaming (lstrtR, ustrtR, List.revAppend (cs, lcharR), ucharR,
                                     nsRangesR, List.revAppend (rs, ncRangesR), gFold, eFold)
                      end
                  | SOME "UCNMCHAR" =>
                      let val _ = bump (); val (cs, rs) = readNameItems ([], [])
                      in readNaming (lstrtR, ustrtR, lcharR, List.revAppend (cs, ucharR),
                                     nsRangesR, List.revAppend (rs, ncRangesR), gFold, eFold)
                      end
                  | SOME "NAMECHAR" =>
                      let val _ = bump (); val (cs, rs) = readNameItems ([], [])
                          val extraR = List.map (fn c => (c, c)) cs
                      in readNaming (lstrtR, ustrtR, lcharR, ucharR,
                                     nsRangesR, List.revAppend (rs, List.revAppend (extraR, ncRangesR)), gFold, eFold)
                      end
                  | SOME "NAMECASE" =>
                      let
                        val _ = bump ()
                        val _ = expectWord "GENERAL"
                        val gf = expectYesNo ()
                        val _ = expectWord "ENTITY"
                        val ef = expectYesNo ()
                      in readNaming (lstrtR, ustrtR, lcharR, ucharR, nsRangesR, ncRangesR, gf, ef)
                      end
                  | SOME "ADDED" => (ignore (bump ()); readNaming (lstrtR, ustrtR, lcharR, ucharR, nsRangesR, ncRangesR, gFold, eFold))
                  | SOME "UNSPECIFIED" => (ignore (bump ()); readNaming (lstrtR, ustrtR, lcharR, ucharR, nsRangesR, ncRangesR, gFold, eFold))
                  | SOME kw => declError (SgmlPos.start, "NAMING", "unexpected keyword in NAMING: " ^ kw)
                  | NONE =>
                      {lcnmstrt = List.rev lstrtR, ucnmstrt = List.rev ustrtR,
                       lcnmchar = List.rev lcharR, ucnmchar = List.rev ucharR,
                       namestrtRanges = List.rev nsRangesR, namecharRanges = List.rev ncRangesR,
                       generalCaseFold = gFold, entityCaseFold = eFold}
                val namingVal = readNaming ([], [], [], [], [], [], true, false)

                val _ = expectWord "DELIM"
                val _ = expectWord "GENERAL"
                val genBase =
                  case peekWordU () of
                    SOME "SGMLREF" => (ignore (bump ()); refGeneralDelims)
                  | SOME "NONE" => (ignore (bump ()); [])
                  | _ => refGeneralDelims
                fun readGenDelims acc =
                  case peek () of
                    TWord (w, p) =>
                      if Ascii.eqIgnoreCase (w, "SHORTREF") orelse Ascii.eqIgnoreCase (w, "NAMES") then
                        List.rev acc
                      else
                        (case roleFromName w of
                           SOME role =>
                             let
                               val _ = bump ()
                               val lit = expandParamLiteral (expectLit ())
                             in readGenDelims ((role, lit) :: acc)
                             end
                         | NONE => declError (p, "DELIM-ROLE", "unknown delimiter role " ^ w))
                  | _ => List.rev acc
                val genOverrides = readGenDelims []
                val (srNone, srAdd) =
                  case peekWordU () of
                    SOME "SHORTREF" =>
                      let
                        val _ = bump ()
                        val isNone =
                          case peekWordU () of
                            SOME "SGMLREF" => (ignore (bump ()); false)
                          | SOME "NONE" => (ignore (bump ()); true)
                          | _ => false
                        fun readSr acc =
                          case peek () of
                            TLit (l, _) => (ignore (bump ()); readSr (expandParamLiteral l :: acc))
                          | _ => List.rev acc
                      in (isNone, readSr [])
                      end
                  | _ => (false, [])

                val _ = expectWord "NAMES"
                val _ =
                  case peekWordU () of
                    SOME "SGMLREF" => ignore (bump ())
                  | _ => ()
                fun readNames acc =
                  case peekWordU () of
                    SOME kw =>
                      if kw = "QUANTITY" then List.rev acc
                      else
                        let
                          val _ = bump ()
                          val newName =
                            case bump () of
                              TWord (nw, _) => nw
                            | TLit (nl, _) => nl
                            | _ => declError (SgmlPos.start, "NAMES", "expected replacement reserved name")
                        in readNames ((kw, newName) :: acc)
                        end
                  | NONE => List.rev acc
                val rnames = readNames []

                val _ = expectWord "QUANTITY"
                val qty =
                  case peekWordU () of
                    SOME "NONE" => (ignore (bump ()); QuantityNone)
                  | SOME "SGMLREF" =>
                      let
                        val _ = bump ()
                        fun readQty acc =
                          case peekWordU () of
                            SOME kw =>
                              if kw = "ENTITIES" orelse kw = "FEATURES" then List.rev acc
                              else
                                let val _ = bump (); val v = expectInt ()
                                in readQty ((kw, v) :: acc)
                                end
                          | NONE => List.rev acc
                      in QuantityTable (overrideAssoc (refQuantity, readQty []))
                      end
                  | _ => QuantityTable refQuantity

                val synEnts =
                  case peekWordU () of
                    SOME "ENTITIES" =>
                      let
                        val _ = bump ()
                        fun readEnts acc =
                          case peek () of
                            TLit (ename, _) =>
                              let val _ = bump (); val code = expectInt ()
                              in readEnts ((ename, code) :: acc)
                              end
                          | _ => List.rev acc
                      in readEnts []
                      end
                  | _ => []
              in
                {
                  publicId = NONE,
                  shunchar = shunchar,
                  charset = synCharset,
                  functions = funcs,
                  naming = namingVal,
                  delims = {
                    general = overrideDelim (genBase, genOverrides),
                    shortrefNone = srNone,
                    shortrefAdd = srAdd
                  },
                  reservedNames = rnames,
                  quantity = qty,
                  switches = [],
                  syntaxEntities = synEnts
                }
              end
        end

      fun parseShorttag () : shorttag_spec =
        case peekWordU () of
          SOME "YES" => (ignore (bump ()); shorttagAllYes)
        | SOME "NO" => (ignore (bump ()); shorttagAllNo)
        | _ =>
            let
              fun loop (st : shorttag_spec) =
                case peekWordU () of
                  SOME "STARTTAG" =>
                    let
                      val _ = bump ()
                      fun readStart (se, su, sn) =
                        case peekWordU () of
                          SOME "EMPTY" => (ignore (bump ()); readStart (expectYesNo (), su, sn))
                        | SOME "UNCLOSED" => (ignore (bump ()); readStart (se, expectYesNo (), sn))
                        | SOME "NETENABL" =>
                            let
                              val _ = bump ()
                              val ne =
                                case bump () of
                                  TWord (w, p) =>
                                    (case Ascii.toUpper w of
                                       "NO" => NetNone
                                     | "IMMEDNET" => NetImmed
                                     | "ALL" => NetAll
                                     | _ => declError (p, "NETENABL", "invalid NETENABL " ^ w))
                                | _ => declError (SgmlPos.start, "NETENABL", "expected NETENABL value")
                            in readStart (se, su, ne)
                            end
                        | _ => (se, su, sn)
                      val (se, su, sn) = readStart (#startEmpty st, #startUnclosed st, #startNetenabl st)
                    in
                      loop {startEmpty = se, startUnclosed = su, startNetenabl = sn,
                            endEmpty = #endEmpty st, endUnclosed = #endUnclosed st,
                            attrDefault = #attrDefault st, attrOmitName = #attrOmitName st,
                            attrValue = #attrValue st}
                    end
                | SOME "ENDTAG" =>
                    let
                      val _ = bump ()
                      fun readEnd (ee, eu) =
                        case peekWordU () of
                          SOME "EMPTY" => (ignore (bump ()); readEnd (expectYesNo (), eu))
                        | SOME "UNCLOSED" => (ignore (bump ()); readEnd (ee, expectYesNo ()))
                        | _ => (ee, eu)
                      val (ee, eu) = readEnd (#endEmpty st, #endUnclosed st)
                    in
                      loop {startEmpty = #startEmpty st, startUnclosed = #startUnclosed st,
                            startNetenabl = #startNetenabl st,
                            endEmpty = ee, endUnclosed = eu,
                            attrDefault = #attrDefault st, attrOmitName = #attrOmitName st,
                            attrValue = #attrValue st}
                    end
                | SOME "ATTRIB" =>
                    let
                      val _ = bump ()
                      fun readAttr (ad, ao, av) =
                        case peekWordU () of
                          SOME "DEFAULT" => (ignore (bump ()); readAttr (expectYesNo (), ao, av))
                        | SOME "OMITNAME" => (ignore (bump ()); readAttr (ad, expectYesNo (), av))
                        | SOME "VALUE" => (ignore (bump ()); readAttr (ad, ao, expectYesNo ()))
                        | _ => (ad, ao, av)
                      val (ad, ao, av) = readAttr (#attrDefault st, #attrOmitName st, #attrValue st)
                    in
                      loop {startEmpty = #startEmpty st, startUnclosed = #startUnclosed st,
                            startNetenabl = #startNetenabl st,
                            endEmpty = #endEmpty st, endUnclosed = #endUnclosed st,
                            attrDefault = ad, attrOmitName = ao, attrValue = av}
                    end
                | _ => st
            in
              loop shorttagAllNo
            end

      fun parseImplydef () : implydef_spec =
        let
          fun loop (im : implydef_spec) =
            case peekWordU () of
              SOME "ATTLIST" =>
                (ignore (bump ());
                 loop {attlist = expectYesNo (), doctype = #doctype im,
                       element = #element im, entity = #entity im, notation = #notation im})
            | SOME "DOCTYPE" =>
                (ignore (bump ());
                 loop {attlist = #attlist im, doctype = expectYesNo (),
                       element = #element im, entity = #entity im, notation = #notation im})
            | SOME "ELEMENT" =>
                let
                  val _ = bump ()
                  val ev =
                    case bump () of
                      TWord (w, p) =>
                        (case Ascii.toUpper w of
                           "NO" => ImplyElemNo
                         | "YES" => ImplyElemYes
                         | "ANYOTHER" => ImplyElemAnyOther
                         | _ => declError (p, "IMPLYDEF", "invalid IMPLYDEF ELEMENT " ^ w))
                    | _ => declError (SgmlPos.start, "IMPLYDEF", "expected ELEMENT mode")
                in
                  loop {attlist = #attlist im, doctype = #doctype im,
                        element = ev, entity = #entity im, notation = #notation im}
                end
            | SOME "ENTITY" =>
                (ignore (bump ());
                 loop {attlist = #attlist im, doctype = #doctype im,
                       element = #element im, entity = expectYesNo (), notation = #notation im})
            | SOME "NOTATION" =>
                (ignore (bump ());
                 loop {attlist = #attlist im, doctype = #doctype im,
                       element = #element im, entity = #entity im, notation = expectYesNo ()})
            | _ => im
        in
          loop implydefAllNo
        end

      fun parseFeatures () : features =
        let
          val _ = expectWord "FEATURES"
          val _ = expectWord "MINIMIZE"
          val _ = expectWord "DATATAG"
          val datatag = expectYesNo ()
          val _ = expectWord "OMITTAG"
          val omittag = expectYesNo ()
          val _ = expectWord "RANK"
          val rank = expectYesNo ()
          val _ = expectWord "SHORTTAG"
          val shorttag = parseShorttag ()
          val emptynrm =
            case peekWordU () of
              SOME "EMPTYNRM" => (ignore (bump ()); expectYesNo ())
            | _ => false
          val implydef =
            case peekWordU () of
              SOME "IMPLYDEF" => (ignore (bump ()); parseImplydef ())
            | _ => implydefAllNo

          val _ = expectWord "LINK"
          val _ = expectWord "SIMPLE"
          val linkSimple = expectYesNoOptInt ()
          val _ = expectWord "IMPLICIT"
          val linkImplicit = expectYesNo ()
          val _ = expectWord "EXPLICIT"
          val linkExplicit = expectYesNoOptInt ()

          val _ = expectWord "OTHER"
          val _ = expectWord "CONCUR"
          val concur = expectYesNoOptInt ()
          val _ = expectWord "SUBDOC"
          val subdoc = expectYesNoOptInt ()
          val _ = expectWord "FORMAL"
          val formal = expectYesNo ()

          fun readOtherTc2 (urn, keepRsRe, validity, entRef, entInt) =
            case peekWordU () of
              SOME "URN" => (ignore (bump ()); readOtherTc2 (expectYesNo (), keepRsRe, validity, entRef, entInt))
            | SOME "KEEPRSRE" => (ignore (bump ()); readOtherTc2 (urn, expectYesNo (), validity, entRef, entInt))
            | SOME "VALIDITY" =>
                let
                  val _ = bump ()
                  val v =
                    case bump () of
                      TWord (w, p) =>
                        (case Ascii.toUpper w of
                           "TYPE" => ValidityType
                         | "NOASSERT" => ValidityNoAssert
                         | _ => declError (p, "VALIDITY", "invalid VALIDITY " ^ w))
                    | _ => declError (SgmlPos.start, "VALIDITY", "expected VALIDITY value")
                in readOtherTc2 (urn, keepRsRe, v, entRef, entInt)
                end
            | SOME "ENTITIES" =>
                let
                  val _ = bump ()
                  fun readEntOpts (er, ei) =
                    case peekWordU () of
                      SOME "REF" =>
                        let
                          val _ = bump ()
                          val r =
                            case bump () of
                              TWord (w, p) =>
                                (case Ascii.toUpper w of
                                   "ANY" => EntRefAny
                                 | "INTERNAL" => EntRefInternal
                                 | "NONE" => EntRefNone
                                 | _ => declError (p, "ENT-REF", "invalid ENTITIES REF " ^ w))
                            | _ => declError (SgmlPos.start, "ENT-REF", "expected ENTITIES REF value")
                        in readEntOpts (r, ei)
                        end
                    | SOME "INTEGRAL" => (ignore (bump ()); readEntOpts (er, expectYesNo ()))
                    | _ => (er, ei)
                  val (er, ei) = readEntOpts (entRef, entInt)
                in readOtherTc2 (urn, keepRsRe, validity, er, ei)
                end
            | _ => (urn, keepRsRe, validity, entRef, entInt)

          val (urn, keepRsRe, validity, entRef, entInt) =
            readOtherTc2 (false, false, ValidityType, EntRefAny, false)
        in
          {
            datatag = datatag, omittag = omittag, rank = rank,
            shorttag = shorttag, emptynrm = emptynrm, implydef = implydef,
            linkSimple = linkSimple, linkImplicit = linkImplicit, linkExplicit = linkExplicit,
            concur = concur, subdoc = subdoc, formal = formal,
            urn = urn, keepRsRe = keepRsRe, validity = validity,
            entitiesRef = entRef, entitiesIntegral = entInt
          }
        end

      val _ = expectWord "<!SGML"
      val isoVer = expectLit ()
      val _ = expectWord "CHARSET"
      val cs = parseCharsetBlocks []
      val cap = parseCapacity ()
      val sc = parseScope ()
      val syn = parseSyntax ()
      val feat = parseFeatures ()
      val appinfo =
        case peekWordU () of
          SOME "APPINFO" =>
            let val _ = bump ()
            in
              case bump () of
                TWord (w, p) =>
                  if Ascii.eqIgnoreCase (w, "NONE") then NONE
                  else declError (p, "APPINFO", "expected NONE or literal in APPINFO")
              | TLit (l, _) => SOME l
              | _ => declError (SgmlPos.start, "APPINFO", "expected APPINFO value")
            end
        | _ => NONE
      val seeAlso =
        case peekWordU () of
          SOME "SEEALSO" =>
            let
              val _ = bump ()
              fun readLits acc =
                case peek () of
                  TLit (l, _) => (ignore (bump ()); readLits (l :: acc))
                | _ => List.rev acc
            in readLits []
            end
        | _ => []
      val _ =
        case bump () of
          TClose _ => ()
        | TWord (w, p) => declError (p, "EXPECT-CLOSE", "expected '>' closing SGML declaration, got " ^ w)
        | TLit (l, p) => declError (p, "EXPECT-CLOSE", "expected '>' closing SGML declaration, got \"" ^ l ^ "\"")
        | TEof p => declError (p, "EOF", "unterminated SGML declaration")
    in
      {
        isoVersion = isoVer,
        charset = cs,
        capacity = cap,
        scope = sc,
        syntax = syn,
        features = feat,
        appinfo = appinfo,
        seeAlso = seeAlso
      }
    end

  (* ---- Serializer (`toString`) ---- *)

  fun quoteLit s =
    let
      val hasD = CharVector.exists (fn c => c = #"\"") s
      val hasS = CharVector.exists (fn c => c = #"'") s
    in
      if not hasD then "\"" ^ s ^ "\""
      else if not hasS then "'" ^ s ^ "'"
      else
        "\"" ^ String.translate (fn #"\"" => "&#34;" | c => String.str c) s ^ "\""
    end

  fun escapeDelimLit s =
    let
      val buf = CharBuf.new (String.size s + 4)
      val n = String.size s
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #"&" andalso i + 1 < n andalso String.sub (s, i + 1) = #"#" then
              (CharBuf.pushString (buf, "&#38;#"); loop (i + 2))
            else
              (CharBuf.pushChar (buf, c); loop (i + 1))
          end
    in
      quoteLit (loop 0)
    end

  fun yn b = if b then "YES" else "NO"

  fun fmtCharset (cs : charset) =
    String.concatWith "\n" (List.map (fn {publicId, ranges} =>
      "  BASESET " ^ quoteLit publicId ^ "\n  DESCSET\n" ^
      String.concatWith "\n" (List.map (fn {first, count, target} =>
        "    " ^ Int.toString first ^ " " ^ Int.toString count ^ " " ^
        (case target of
           BaseChar b => Int.toString b
         | Unused => "UNUSED"
         | LiteralDesc l => quoteLit l)) ranges)) cs)

  fun fmtRanges (rs : code_range list) =
    String.concatWith " " (List.map (fn (lo, hi) =>
      if lo = hi then Int.toString lo else Int.toString lo ^ "-" ^ Int.toString hi) rs)

  fun toString (d : decl) : string =
    let
      val capStr =
        case #capacity d of
          CapacityNone => "CAPACITY NONE"
        | CapacityPublic p => "CAPACITY PUBLIC " ^ quoteLit p
        | CapacityTable kvs =>
            "CAPACITY SGMLREF" ^
            String.concat (List.map (fn (k, v) => "\n  " ^ k ^ " " ^ Int.toString v) kvs)
      val scopeStr =
        case #scope d of
          ScopeDocument => "SCOPE DOCUMENT"
        | ScopeInstance => "SCOPE INSTANCE"
      val syn = #syntax d
      val synStr =
        case #publicId syn of
          SOME pid =>
            "SYNTAX PUBLIC " ^ quoteLit pid ^
            (case #switches syn of
               [] => ""
             | sws => " SWITCHES " ^ String.concatWith " "
                        (List.map (fn (a, b) => Int.toString a ^ " " ^ Int.toString b) sws))
        | NONE =>
            let
              val shun =
                case #shunchar syn of
                  ShuncharNone => "  SHUNCHAR NONE"
                | ShuncharSpec {controls, chars} =>
                    "  SHUNCHAR" ^ (if controls then " CONTROLS" else "") ^
                    String.concat (List.map (fn c => " " ^ Int.toString c) chars)
              val f = #functions syn
              val fnClassStr = fn FunChar => "FUNCHAR" | MsiChar => "MSICHAR"
                                | MsoChar => "MSOCHAR" | MssChar => "MSSCHAR"
                                | SepChar => "SEPCHAR"
              val funcs =
                "  FUNCTION\n    RE " ^ Int.toString (#re f) ^
                "\n    RS " ^ Int.toString (#rs f) ^
                "\n    SPACE " ^ Int.toString (#space f) ^
                String.concat (List.map (fn (nm, cls, code) =>
                  "\n    " ^ nm ^ " " ^ fnClassStr cls ^ " " ^ Int.toString code) (#extras f))
              val nm = #naming syn
              fun cpsToLit cps = quoteLit (Utf8.implode cps)
              val namingStr =
                "  NAMING\n    LCNMSTRT " ^ cpsToLit (#lcnmstrt nm) ^
                "\n    UCNMSTRT " ^ cpsToLit (#ucnmstrt nm) ^
                (if null (#namestrtRanges nm) then ""
                 else "\n    NAMESTRT " ^ fmtRanges (#namestrtRanges nm)) ^
                "\n    LCNMCHAR " ^ cpsToLit (#lcnmchar nm) ^
                "\n    UCNMCHAR " ^ cpsToLit (#ucnmchar nm) ^
                (if null (#namecharRanges nm) then ""
                 else "\n    NAMECHAR " ^ fmtRanges (#namecharRanges nm)) ^
                "\n    NAMECASE GENERAL " ^ yn (#generalCaseFold nm) ^
                " ENTITY " ^ yn (#entityCaseFold nm)
              val dl = #delims syn
              val delimStr =
                "  DELIM\n    GENERAL SGMLREF" ^
                String.concat (List.map (fn (r, s) =>
                  "\n      " ^ nameOfRole r ^ " " ^ escapeDelimLit s) (#general dl)) ^
                "\n    SHORTREF " ^ (if #shortrefNone dl then "NONE" else "SGMLREF") ^
                String.concat (List.map (fn s => " " ^ escapeDelimLit s) (#shortrefAdd dl))
              val namesStr =
                "  NAMES SGMLREF" ^
                String.concat (List.map (fn (a, b) => " " ^ a ^ " " ^ b) (#reservedNames syn))
              val qtyStr =
                case #quantity syn of
                  QuantityNone => "  QUANTITY NONE"
                | QuantityTable kvs =>
                    "  QUANTITY SGMLREF" ^
                    String.concat (List.map (fn (k, v) => "\n    " ^ k ^ " " ^ Int.toString v) kvs)
              val entStr =
                case #syntaxEntities syn of
                  [] => ""
                | es =>
                    "\n  ENTITIES" ^
                    String.concat (List.map (fn (k, v) =>
                      "\n    " ^ quoteLit k ^ " " ^ Int.toString v) es)
            in
              "SYNTAX\n" ^ shun ^ "\n" ^ fmtCharset (#charset syn) ^ "\n" ^
              funcs ^ "\n" ^ namingStr ^ "\n" ^ delimStr ^ "\n" ^
              namesStr ^ "\n" ^ qtyStr ^ entStr
            end
      val ft = #features d
      val st = #shorttag ft
      val isSimpleYes =
        #startEmpty st andalso #startUnclosed st andalso #startNetenabl st = NetAll
        andalso #endEmpty st andalso #endUnclosed st
        andalso #attrDefault st andalso #attrOmitName st andalso #attrValue st
      val isSimpleNo =
        not (#startEmpty st) andalso not (#startUnclosed st) andalso #startNetenabl st = NetNone
        andalso not (#endEmpty st) andalso not (#endUnclosed st)
        andalso not (#attrDefault st) andalso not (#attrOmitName st) andalso not (#attrValue st)
      val netStr = case #startNetenabl st of NetNone => "NO" | NetImmed => "IMMEDNET" | NetAll => "ALL"
      val stStr =
        if isSimpleYes then "YES"
        else if isSimpleNo then "NO"
        else
          "\n      STARTTAG EMPTY " ^ yn (#startEmpty st) ^
          " UNCLOSED " ^ yn (#startUnclosed st) ^
          " NETENABL " ^ netStr ^
          "\n      ENDTAG EMPTY " ^ yn (#endEmpty st) ^
          " UNCLOSED " ^ yn (#endUnclosed st) ^
          "\n      ATTRIB DEFAULT " ^ yn (#attrDefault st) ^
          " OMITNAME " ^ yn (#attrOmitName st) ^
          " VALUE " ^ yn (#attrValue st)
      val im = #implydef ft
      val hasImply =
        #attlist im orelse #doctype im orelse #element im <> ImplyElemNo
        orelse #entity im orelse #notation im
      val imElemStr =
        case #element im of
          ImplyElemNo => "NO" | ImplyElemYes => "YES" | ImplyElemAnyOther => "ANYOTHER"
      val imStr =
        if not hasImply then ""
        else
          "\n    IMPLYDEF ATTLIST " ^ yn (#attlist im) ^
          " DOCTYPE " ^ yn (#doctype im) ^
          " ELEMENT " ^ imElemStr ^
          " ENTITY " ^ yn (#entity im) ^
          " NOTATION " ^ yn (#notation im)
      fun optIntYn NONE = "NO"
        | optIntYn (SOME n) = "YES " ^ Int.toString n
      val tc2Other =
        (if #urn ft then "\n    URN YES" else "") ^
        (if #keepRsRe ft then "\n    KEEPRSRE YES" else "") ^
        (case #validity ft of ValidityType => "" | ValidityNoAssert => "\n    VALIDITY NOASSERT") ^
        (if #entitiesRef ft <> EntRefAny orelse #entitiesIntegral ft then
           "\n    ENTITIES REF " ^
           (case #entitiesRef ft of EntRefAny => "ANY" | EntRefInternal => "INTERNAL" | EntRefNone => "NONE") ^
           " INTEGRAL " ^ yn (#entitiesIntegral ft)
         else "")
      val featStr =
        "FEATURES\n  MINIMIZE\n    DATATAG " ^ yn (#datatag ft) ^
        "\n    OMITTAG " ^ yn (#omittag ft) ^
        "\n    RANK " ^ yn (#rank ft) ^
        "\n    SHORTTAG " ^ stStr ^
        (if #emptynrm ft then "\n    EMPTYNRM YES" else "") ^
        imStr ^
        "\n  LINK\n    SIMPLE " ^ optIntYn (#linkSimple ft) ^
        "\n    IMPLICIT " ^ yn (#linkImplicit ft) ^
        "\n    EXPLICIT " ^ optIntYn (#linkExplicit ft) ^
        "\n  OTHER\n    CONCUR " ^ optIntYn (#concur ft) ^
        "\n    SUBDOC " ^ optIntYn (#subdoc ft) ^
        "\n    FORMAL " ^ yn (#formal ft) ^
        tc2Other
      val appStr =
        case #appinfo d of
          NONE => "APPINFO NONE"
        | SOME s => "APPINFO " ^ quoteLit s
      val seeStr =
        case #seeAlso d of
          [] => ""
        | xs => "\nSEEALSO " ^ String.concatWith " " (List.map quoteLit xs)
    in
      "<!SGML " ^ quoteLit (#isoVersion d) ^ "\nCHARSET\n" ^
      fmtCharset (#charset d) ^ "\n" ^ capStr ^ "\n" ^ scopeStr ^ "\n" ^
      synStr ^ "\n" ^ featStr ^ "\n" ^ appStr ^ seeStr ^ "\n>"
    end
end
