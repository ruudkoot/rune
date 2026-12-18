(* HTML parser configuration and DoS resource limits. *)

(* Implements: HTML_CONFIG *)
structure HtmlConfig :> HTML_CONFIG =
struct
  type limits = {
    maxElementDepth : int option,
    maxTokenBytes : int option,
    maxAttributes : int option,
    maxNodes : int option,
    maxInputBytes : int option,
    maxErrors : int option
  }

  datatype config = Config of {
    scripting : bool,
    strictErrors : bool,
    collectErrors : bool,
    encoding : WhatwgEncoding.encoding option,
    fallbackEncoding : WhatwgEncoding.encoding,
    allowMetaEncodingChange : bool,
    preserveComments : bool,
    baseUri : string option,
    sourceName : string option,
    limits : limits
  }

  val defaultLimits : limits = {
    maxElementDepth = SOME 512,
    maxTokenBytes = SOME 16777216, (* 16 MiB *)
    maxAttributes = SOME 1000,
    maxNodes = SOME 1000000,
    maxInputBytes = NONE,
    maxErrors = SOME 1000
  }

  val unlimited : limits = {
    maxElementDepth = NONE,
    maxTokenBytes = NONE,
    maxAttributes = NONE,
    maxNodes = NONE,
    maxInputBytes = NONE,
    maxErrors = NONE
  }

  val default : config = Config {
    scripting = true,
    strictErrors = false,
    collectErrors = true,
    encoding = NONE,
    fallbackEncoding = WhatwgEncoding.Utf8,
    allowMetaEncodingChange = true,
    preserveComments = true,
    baseUri = NONE,
    sourceName = NONE,
    limits = defaultLimits
  }

  fun update f (Config c) = Config (f c)

  fun withScripting b = update (fn c => {scripting = b, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = #sourceName c, limits = #limits c})
  fun withStrictErrors b = update (fn c => {scripting = #scripting c, strictErrors = b, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = #sourceName c, limits = #limits c})
  fun withCollectErrors b = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = b, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = #sourceName c, limits = #limits c})
  fun withEncoding e = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = e, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = #sourceName c, limits = #limits c})
  fun withFallbackEncoding e = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = e, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = #sourceName c, limits = #limits c})
  fun withAllowMetaEncodingChange b = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = b, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = #sourceName c, limits = #limits c})
  fun withPreserveComments b = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = b, baseUri = #baseUri c, sourceName = #sourceName c, limits = #limits c})
  fun withBaseUri u = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = u, sourceName = #sourceName c, limits = #limits c})
  fun withSourceName s = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = s, limits = #limits c})
  fun withLimits l = update (fn c => {scripting = #scripting c, strictErrors = #strictErrors c, collectErrors = #collectErrors c, encoding = #encoding c, fallbackEncoding = #fallbackEncoding c, allowMetaEncodingChange = #allowMetaEncodingChange c, preserveComments = #preserveComments c, baseUri = #baseUri c, sourceName = #sourceName c, limits = l})

  fun scriptingOf (Config c) = #scripting c
  fun strictErrorsOf (Config c) = #strictErrors c
  fun collectErrorsOf (Config c) = #collectErrors c
  fun encodingOf (Config c) = #encoding c
  fun fallbackEncodingOf (Config c) = #fallbackEncoding c
  fun allowMetaEncodingChangeOf (Config c) = #allowMetaEncodingChange c
  fun preserveCommentsOf (Config c) = #preserveComments c
  fun baseUriOf (Config c) = #baseUri c
  fun sourceNameOf (Config c) = #sourceName c
  fun limitsOf (Config c) = #limits c
end
