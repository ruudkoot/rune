(* Implements: ASN1_CONFIG *)
structure Asn1Config :> ASN1_CONFIG =
struct
  datatype encoding_rule =
      Der
    | Ber
    | Cer
    | Oer
    | Coer
    | Uper
    | Cuper
    | Aper
    | Caper
    | Xer
    | Cxer
    | Jer

  datatype trailing_policy =
      RejectTrailing
    | AllowTrailing

  datatype pem_mode =
      PemStrict
    | PemLenient

  type limits = {
    maxDepth : int option,
    maxLengthBytes : int option,
    maxChildren : int option,
    maxOidArcs : int option,
    maxFragments : int option,
    maxPemBlocks : int option,
    maxInputBytes : int option,
    maxSchemaExpansion : int option
  }

  type emit_config = {
    indent : int,
    width : int,
    pemLineWidth : int,
    hexUppercase : bool,
    resolveOidNames : bool,
    lineEnding : string
  }

  type config = {
    rule : encoding_rule,
    trailing : trailing_policy,
    pemMode : pem_mode,
    strictStrings : bool,
    utcTimePivot : int,
    limits : limits,
    source : string option
  }

  val defaultLimits : limits = {
    maxDepth = SOME 256,
    maxLengthBytes = SOME 16777216,    (* 16 MiB *)
    maxChildren = SOME 131072,
    maxOidArcs = SOME 128,
    maxFragments = SOME 4096,
    maxPemBlocks = SOME 4096,
    maxInputBytes = SOME 67108864,     (* 64 MiB *)
    maxSchemaExpansion = SOME 16384
  }

  val unlimited : limits = {
    maxDepth = SOME 512,
    maxLengthBytes = NONE,
    maxChildren = NONE,
    maxOidArcs = SOME 1024,
    maxFragments = NONE,
    maxPemBlocks = NONE,
    maxInputBytes = NONE,
    maxSchemaExpansion = SOME 65536
  }

  val defaultEmit : emit_config = {
    indent = 2,
    width = 80,
    pemLineWidth = 64,
    hexUppercase = true,
    resolveOidNames = true,
    lineEnding = "\n"
  }

  fun forRule r : config = {
    rule = r,
    trailing = RejectTrailing,
    pemMode = PemStrict,
    strictStrings = true,
    utcTimePivot = 1950,
    limits = defaultLimits,
    source = NONE
  }

  val der = forRule Der
  val default = der
  val ber = forRule Ber
  val cer = forRule Cer

  fun withRule r (c : config) : config =
    {rule = r, trailing = #trailing c, pemMode = #pemMode c,
     strictStrings = #strictStrings c, utcTimePivot = #utcTimePivot c,
     limits = #limits c, source = #source c}

  fun withTrailing p (c : config) : config =
    {rule = #rule c, trailing = p, pemMode = #pemMode c,
     strictStrings = #strictStrings c, utcTimePivot = #utcTimePivot c,
     limits = #limits c, source = #source c}

  fun withPemMode m (c : config) : config =
    {rule = #rule c, trailing = #trailing c, pemMode = m,
     strictStrings = #strictStrings c, utcTimePivot = #utcTimePivot c,
     limits = #limits c, source = #source c}

  fun withStrictStrings b (c : config) : config =
    {rule = #rule c, trailing = #trailing c, pemMode = #pemMode c,
     strictStrings = b, utcTimePivot = #utcTimePivot c,
     limits = #limits c, source = #source c}

  fun withUtcTimePivot y (c : config) : config =
    {rule = #rule c, trailing = #trailing c, pemMode = #pemMode c,
     strictStrings = #strictStrings c, utcTimePivot = y,
     limits = #limits c, source = #source c}

  fun withLimits lim (c : config) : config =
    {rule = #rule c, trailing = #trailing c, pemMode = #pemMode c,
     strictStrings = #strictStrings c, utcTimePivot = #utcTimePivot c,
     limits = lim, source = #source c}

  fun withSourceName src (c : config) : config =
    {rule = #rule c, trailing = #trailing c, pemMode = #pemMode c,
     strictStrings = #strictStrings c, utcTimePivot = #utcTimePivot c,
     limits = #limits c, source = src}

  fun ruleOf (c : config) = #rule c
  fun trailingOf (c : config) = #trailing c
  fun pemModeOf (c : config) = #pemMode c
  fun strictStringsOf (c : config) = #strictStrings c
  fun utcTimePivotOf (c : config) = #utcTimePivot c
  fun limitsOf (c : config) = #limits c
  fun sourceNameOf (c : config) = #source c
end
