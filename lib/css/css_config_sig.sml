(* Configuration presets, DoS resource bounds, and formatting options for
   `lib/css` parsers, streaming decoders, and lossless CST editors.

   Area: XML and Web *)
signature CSS_CONFIG =
sig
  (* Policy for invalid selectors or malformed stylesheet constructs. *)
  datatype error_recovery =
      Lenient (* W3C CSS Syntax 3 error recovery (drops invalid rules). *)
    | Strict  (* Raises `CssPos.CssError` on malformed rules or selectors. *)

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxInputBytes : int option,
    maxTokens : int option,
    maxRules : int option,
    maxDepth : int option,
    maxSelectors : int option
  }

  (* Formatting options for structured and streaming CSS serialization. *)
  type emit_config = {
    indent : int,
    width : int,
    minify : bool,
    lineEnding : string
  }

  (* Abstract CSS parser, streaming, and CST configuration. *)
  type config

  (* Default W3C lenient CSS configuration with safe resource bounds. *)
  val default : config

  (* Strict configuration raising `CssPos.CssError` on invalid rules or selectors. *)
  val strict : config

  (* Safe default resource bounds (`maxInputBytes`, `maxTokens`, `maxRules`, `maxDepth`, `maxSelectors`). *)
  val defaultLimits : limits

  (* Unbounded resource configuration for trusted streaming inputs. *)
  val unlimited : limits

  (* Default 2-space indented emission configuration (width 80, LF). *)
  val defaultEmit : emit_config

  (* Compact minified emission configuration (`minify = true`, `indent = 0`). *)
  val compactEmit : emit_config

  (* Indented pretty-print emission configuration (`indent = 2`, `width = 80`). *)
  val prettyEmit : emit_config

  (* `withErrorRecovery r cfg` selects error recovery policy `r`. *)
  val withErrorRecovery : error_recovery -> config -> config

  (* `withLimits lim cfg` installs resource bounds `lim`. *)
  val withLimits : limits -> config -> config

  (* `withSourceName name cfg` attaches an optional source filename or label for diagnostics. *)
  val withSourceName : string option -> config -> config

  (* `errorRecoveryOf cfg` returns the error recovery policy of `cfg`.

     Example: `CssConfig.errorRecoveryOf CssConfig.default = CssConfig.Lenient` *)
  val errorRecoveryOf : config -> error_recovery

  (* `limitsOf cfg` returns the resource limits of `cfg`. *)
  val limitsOf : config -> limits

  (* `sourceNameOf cfg` returns the optional source label of `cfg`. *)
  val sourceNameOf : config -> string option
end
