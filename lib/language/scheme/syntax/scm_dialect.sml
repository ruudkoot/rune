(* Implements: SCM_DIALECT *)
structure ScmDialect :> SCM_DIALECT =
struct
  datatype std =
      Ieee1178
    | R4rs
    | R5rs
    | R6rs
    | R7rsSmall

  datatype phasing =
      Explicit
    | Implicit

  type ext_flags = {srfi : int list, r4rsMacros : bool}

  type config = {std : std, phasing : phasing, exts : ext_flags}

  fun stdName Ieee1178 = "ieee"
    | stdName R4rs = "r4rs"
    | stdName R5rs = "r5rs"
    | stdName R6rs = "r6rs"
    | stdName R7rsSmall = "r7rs-small"

  fun parseStd "ieee" = SOME Ieee1178
    | parseStd "r4rs" = SOME R4rs
    | parseStd "r5rs" = SOME R5rs
    | parseStd "r6rs" = SOME R6rs
    | parseStd "r7rs-small" = SOME R7rsSmall
    | parseStd _ = NONE

  val emptyExts : ext_flags = {srfi = [], r4rsMacros = false}

  val defaultConfig : config = {
    std = R7rsSmall,
    phasing = Explicit,
    exts = emptyExts
  }

  fun configFor (s : std) : config = {
    std = s,
    phasing = Explicit,
    exts = emptyExts
  }

  fun hasSrfi ({exts, ...} : config, n : int) : bool =
    List.exists (fn x => x = n) (#srfi exts)

  fun isCaseFoldDefault Ieee1178 = true
    | isCaseFoldDefault R4rs = true
    | isCaseFoldDefault R5rs = true
    | isCaseFoldDefault R6rs = false
    | isCaseFoldDefault R7rsSmall = false

  fun supportsBlockComments R6rs = true
    | supportsBlockComments R7rsSmall = true
    | supportsBlockComments _ = false

  fun supportsDatumComments R6rs = true
    | supportsDatumComments R7rsSmall = true
    | supportsDatumComments _ = false

  fun supportsBrackets R6rs = true
    | supportsBrackets _ = false

  fun supportsPipeSymbol R7rsSmall = true
    | supportsPipeSymbol _ = false

  fun supportsDatumLabels R7rsSmall = true
    | supportsDatumLabels _ = false

  fun supportsLongBool R7rsSmall = true
    | supportsLongBool _ = false

  fun supportsInfnan R6rs = true
    | supportsInfnan R7rsSmall = true
    | supportsInfnan _ = false
end
