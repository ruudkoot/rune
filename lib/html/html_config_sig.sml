(* Abstract parser and processor configuration with DoS resource limits and
   WHATWG parameter controls.

   Area: XML and Web *)
signature HTML_CONFIG =
sig
  (* Configurable resource limits protecting against algorithmic complexity
     and unbounded memory consumption. `NONE` indicates no limit. *)
  type limits = {
    maxElementDepth : int option,
    maxTokenBytes : int option,
    maxAttributes : int option,
    maxNodes : int option,
    maxInputBytes : int option,
    maxErrors : int option
  }

  (* An immutable HTML processor configuration. *)
  type config

  (* Default parser configuration adhering to WHATWG browser defaults.

     Includes scripting enabled, non-strict error recovery, error collection,
     meta encoding changes allowed, UTF-8 fallback, and standard DoS limits.

     Example: `HtmlConfig.scriptingOf HtmlConfig.default = true andalso HtmlConfig.strictErrorsOf HtmlConfig.default = false` *)
  val default : config

  (* Default DoS resource bounds: maxElementDepth 512, maxTokenBytes 16 MiB,
     maxAttributes 1000, maxNodes 1,000,000, maxErrors 1000.

     Example: `case #maxElementDepth HtmlConfig.defaultLimits of SOME n => n = 512 | NONE => false` *)
  val defaultLimits : limits

  (* Resource limits with every cap disabled (`NONE`), for trusted inputs.

     Example: `case #maxElementDepth HtmlConfig.unlimited of NONE => true | SOME _ => false` *)
  val unlimited : limits

  (* `withScripting b cfg` sets whether scripting is enabled (affecting `<noscript>` handling).

     Example: `HtmlConfig.scriptingOf (HtmlConfig.withScripting false HtmlConfig.default) = false` *)
  val withScripting : bool -> config -> config

  (* `withStrictErrors b cfg` enables or disables raising `HtmlPos.HtmlError` on parse errors.

     Example: `HtmlConfig.strictErrorsOf (HtmlConfig.withStrictErrors true HtmlConfig.default) = true` *)
  val withStrictErrors : bool -> config -> config

  (* `withCollectErrors b cfg` enables or disables collecting non-fatal parse errors in memory.

     Example: `HtmlConfig.collectErrorsOf (HtmlConfig.withCollectErrors false HtmlConfig.default) = false` *)
  val withCollectErrors : bool -> config -> config

  (* `withEncoding encOpt cfg` specifies an explicit transport character encoding override.

     Example: `case HtmlConfig.encodingOf (HtmlConfig.withEncoding (SOME WhatwgEncoding.Utf8) HtmlConfig.default) of SOME WhatwgEncoding.Utf8 => true | _ => false` *)
  val withEncoding : WhatwgEncoding.encoding option -> config -> config

  (* `withFallbackEncoding enc cfg` specifies the fallback encoding when sniffing is inconclusive.

     Example: `HtmlConfig.fallbackEncodingOf (HtmlConfig.withFallbackEncoding WhatwgEncoding.Windows1252 HtmlConfig.default) = WhatwgEncoding.Windows1252` *)
  val withFallbackEncoding : WhatwgEncoding.encoding -> config -> config

  (* `withAllowMetaEncodingChange allow cfg` enables late `<meta>` encoding changes.

     Follows WHATWG §13.2.3.4 (default: true). The parser buffers input bytes
     up to the end of `<head>` or 1,024 bytes (bounded by `maxTokenBytes`). If
     the stream is non-seekable and cannot be rewound after processing
     non-ASCII bytes, the encoding switch is ignored, parsing continues under
     the current encoding, and an `HtmlPos.error` with category `Encoding` and
     code `"late-meta-encoding-ignored"` is emitted.

     Example: `HtmlConfig.allowMetaEncodingChangeOf (HtmlConfig.withAllowMetaEncodingChange false HtmlConfig.default) = false` *)
  val withAllowMetaEncodingChange : bool -> config -> config

  (* `withPreserveComments b cfg` sets whether comments are retained in the DOM.

     Example: `HtmlConfig.preserveCommentsOf (HtmlConfig.withPreserveComments false HtmlConfig.default) = false` *)
  val withPreserveComments : bool -> config -> config

  (* `withBaseUri uriOpt cfg` sets the document base URI for relative link resolution.

     Example: `case HtmlConfig.baseUriOf (HtmlConfig.withBaseUri (SOME "https://example.com/") HtmlConfig.default) of SOME "https://example.com/" => true | _ => false` *)
  val withBaseUri : string option -> config -> config

  (* `withSourceName srcOpt cfg` sets the source file or document label for error reporting.

     Example: `case HtmlConfig.sourceNameOf (HtmlConfig.withSourceName (SOME "index.html") HtmlConfig.default) of SOME "index.html" => true | _ => false` *)
  val withSourceName : string option -> config -> config

  (* `withLimits lims cfg` updates the resource bounds of `cfg`.

     Example: `case #maxAttributes (HtmlConfig.limitsOf (HtmlConfig.withLimits HtmlConfig.unlimited HtmlConfig.default)) of NONE => true | SOME _ => false` *)
  val withLimits : limits -> config -> config

  (* `scriptingOf cfg` is whether scripting is enabled in `cfg`. *)
  val scriptingOf : config -> bool

  (* `strictErrorsOf cfg` is whether parse errors raise `HtmlPos.HtmlError`. *)
  val strictErrorsOf : config -> bool

  (* `collectErrorsOf cfg` is whether parse errors are accumulated. *)
  val collectErrorsOf : config -> bool

  (* `encodingOf cfg` is the explicit transport encoding of `cfg`. *)
  val encodingOf : config -> WhatwgEncoding.encoding option

  (* `fallbackEncodingOf cfg` is the fallback encoding of `cfg`. *)
  val fallbackEncodingOf : config -> WhatwgEncoding.encoding

  (* `allowMetaEncodingChangeOf cfg` is whether late `<meta>` encoding changes are permitted. *)
  val allowMetaEncodingChangeOf : config -> bool

  (* `preserveCommentsOf cfg` is whether comments are retained in `cfg`. *)
  val preserveCommentsOf : config -> bool

  (* `baseUriOf cfg` is the document base URI in `cfg`. *)
  val baseUriOf : config -> string option

  (* `sourceNameOf cfg` is the source name in `cfg`. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` is the resource limits record in `cfg`. *)
  val limitsOf : config -> limits
end
