(* Immutable configuration and sandboxed directory resolver for lib/relaxng
   (docs/plans/lib/relaxng.md, M2).

   Implements: RNG_CONFIG *)
structure RngConfig :> RNG_CONFIG =
struct
  datatype schema_syntax = SyntaxAuto | SyntaxXml | SyntaxCompact

  datatype resolved_schema =
      ResolvedXml of Xml.document
    | ResolvedCompact of {source : string, baseUri : string option}
    | ResolvedBytes of {bytes : Word8Vector.vector, syntax : schema_syntax, baseUri : string option}

  type limits = {
    maxIncludeDepth : int,
    maxPatternNodes : int,
    maxMemoEntries : int,
    maxListTokens : int,
    maxTextBytes : int,
    maxIdEntries : int,
    maxErrors : int
  }

  type config = {
    datatypeRegistry : RngDatatype.registry,
    schemaResolver : (string -> resolved_schema option) option,
    xmlConfig : XmlConfig.config,
    checkIdIdref : bool,
    applyDefaultValues : bool,
    limits : limits,
    baseUri : string option
  }

  val defaultLimits : limits = {
    maxIncludeDepth = 64,
    maxPatternNodes = 250000,
    maxMemoEntries = 65536,
    maxListTokens = 100000,
    maxTextBytes = 16 * 1024 * 1024,
    maxIdEntries = 200000,
    maxErrors = 256
  }

  val default : config = {
    datatypeRegistry = RngDatatype.defaultRegistry,
    schemaResolver = NONE,
    xmlConfig = XmlConfig.default,
    checkIdIdref = false,
    applyDefaultValues = false,
    limits = defaultLimits,
    baseUri = NONE
  }

  fun withDatatypeRegistry r (c : config) : config =
    {datatypeRegistry = r, schemaResolver = #schemaResolver c, xmlConfig = #xmlConfig c,
     checkIdIdref = #checkIdIdref c, applyDefaultValues = #applyDefaultValues c,
     limits = #limits c, baseUri = #baseUri c}

  fun withDatatypeLibrary lib (c : config) : config =
    withDatatypeRegistry (RngDatatype.register (#datatypeRegistry c, lib)) c

  fun withSchemaResolver f (c : config) : config =
    {datatypeRegistry = #datatypeRegistry c, schemaResolver = SOME f, xmlConfig = #xmlConfig c,
     checkIdIdref = #checkIdIdref c, applyDefaultValues = #applyDefaultValues c,
     limits = #limits c, baseUri = #baseUri c}

  fun stripFileScheme (u : string) : string option =
    if CharVector.exists (fn c => c = #"\000") u then NONE
    else if String.isPrefix "file://" u then
      let val rest = String.extract (u, 7, NONE)
      in SOME (Option.getOpt (Uri.percentDecode rest, rest)) end
    else
      (* Reject any non-file URI scheme such as http:, https:, ftp: *)
      let
        val n = size u
        fun hasOtherScheme i =
          if i >= n then false
          else
            let val c = String.sub (u, i)
            in
              if c = #":" then i > 0
              else if c = #"/" orelse c = #"\\" then false
              else if Ascii.isAlphaNum c orelse c = #"+" orelse c = #"-" orelse c = #"." then hasOtherScheme (i + 1)
              else false
            end
      in
        if hasOtherScheme 0 then NONE
        else SOME (Option.getOpt (Uri.percentDecode u, u))
      end

  fun normalizePath (p : string) : string =
    let
      val parts = String.fields (fn c => c = #"/" orelse c = #"\\") p
      val isAbs = size p > 0 andalso String.sub (p, 0) = #"/"
      fun step (seg, acc) =
        if seg = "" orelse seg = "." then acc
        else if seg = ".." then
          (case acc of
             [] => if isAbs then [] else [".."]
           | ".." :: _ => ".." :: acc
           | _ :: rest => rest)
        else seg :: acc
      val norm = List.rev (List.foldl step [] parts)
      val body = String.concatWith "/" norm
    in
      if isAbs then "/" ^ body else body
    end

  fun isUnderDir (rootDir : string, candidate : string) : bool =
    let
      val r = normalizePath rootDir
      val c = normalizePath candidate
      val rSlash = if String.isSuffix "/" r then r else r ^ "/"
    in
      c = r orelse String.isPrefix rSlash c
    end

  fun readFileBytesBounded (maxBytesOpt : int option, path : string) : Word8Vector.vector option =
    let
      val szOk =
        case maxBytesOpt of
          NONE => true
        | SOME lim =>
            Position.<= (OS.FileSys.fileSize path, Position.fromInt lim)
    in
      if not szOk then NONE
      else SOME (FileIo.readBytes path)
    end
    handle IO.Io _ => NONE
         | OS.SysErr _ => NONE

  fun withDirectoryResolver (dir : string) (c : config) : config =
    let
      val absDir =
        (OS.FileSys.fullPath dir) handle OS.SysErr _ => normalizePath dir
      val maxBytesOpt = #maxInputBytes (XmlConfig.limitsOf (#xmlConfig c))
      fun resolve (href : string) : resolved_schema option =
        case stripFileScheme href of
          NONE => NONE
        | SOME stripped =>
            let
              val target =
                if size stripped > 0 andalso String.sub (stripped, 0) = #"/" then
                  normalizePath stripped
                else
                  normalizePath (absDir ^ "/" ^ stripped)
            in
              if not (isUnderDir (absDir, target)) then NONE
              else
                let
                  val realTargetOpt =
                    (SOME (OS.FileSys.fullPath target)) handle OS.SysErr _ => NONE
                in
                  case realTargetOpt of
                    NONE => NONE
                  | SOME realTarget =>
                      if not (isUnderDir (absDir, realTarget)) then NONE
                      else
                        case readFileBytesBounded (maxBytesOpt, realTarget) of
                          NONE => NONE
                        | SOME bv =>
                            let
                              val syn =
                                if String.isSuffix ".rnc" realTarget then SyntaxCompact
                                else if String.isSuffix ".rng" realTarget orelse String.isSuffix ".xml" realTarget then SyntaxXml
                                else SyntaxAuto
                            in
                              SOME (ResolvedBytes {bytes = bv, syntax = syn, baseUri = SOME ("file://" ^ realTarget)})
                            end
                end
            end
    in
      withSchemaResolver resolve c
    end

  fun withXmlConfig xc (c : config) : config =
    {datatypeRegistry = #datatypeRegistry c, schemaResolver = #schemaResolver c, xmlConfig = xc,
     checkIdIdref = #checkIdIdref c, applyDefaultValues = #applyDefaultValues c,
     limits = #limits c, baseUri = #baseUri c}

  fun withDtdCompatibility b (c : config) : config =
    {datatypeRegistry = #datatypeRegistry c, schemaResolver = #schemaResolver c, xmlConfig = #xmlConfig c,
     checkIdIdref = b, applyDefaultValues = b,
     limits = #limits c, baseUri = #baseUri c}

  fun withCheckIdIdref b (c : config) : config =
    {datatypeRegistry = #datatypeRegistry c, schemaResolver = #schemaResolver c, xmlConfig = #xmlConfig c,
     checkIdIdref = b, applyDefaultValues = #applyDefaultValues c,
     limits = #limits c, baseUri = #baseUri c}

  fun withApplyDefaultValues b (c : config) : config =
    {datatypeRegistry = #datatypeRegistry c, schemaResolver = #schemaResolver c, xmlConfig = #xmlConfig c,
     checkIdIdref = #checkIdIdref c, applyDefaultValues = b,
     limits = #limits c, baseUri = #baseUri c}

  fun withLimits lim (c : config) : config =
    {datatypeRegistry = #datatypeRegistry c, schemaResolver = #schemaResolver c, xmlConfig = #xmlConfig c,
     checkIdIdref = #checkIdIdref c, applyDefaultValues = #applyDefaultValues c,
     limits = lim, baseUri = #baseUri c}

  fun withBaseUri bu (c : config) : config =
    {datatypeRegistry = #datatypeRegistry c, schemaResolver = #schemaResolver c, xmlConfig = #xmlConfig c,
     checkIdIdref = #checkIdIdref c, applyDefaultValues = #applyDefaultValues c,
     limits = #limits c, baseUri = bu}

  fun datatypeRegistryOf (c : config) = #datatypeRegistry c
  fun schemaResolverOf (c : config) = #schemaResolver c
  fun xmlConfigOf (c : config) = #xmlConfig c
  fun dtdCompatibilityOf (c : config) = #checkIdIdref c orelse #applyDefaultValues c
  fun checkIdIdrefOf (c : config) = #checkIdIdref c
  fun applyDefaultValuesOf (c : config) = #applyDefaultValues c
  fun limitsOf (c : config) = #limits c
  fun baseUriOf (c : config) = #baseUri c
end
