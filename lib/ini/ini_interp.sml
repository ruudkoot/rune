(* Cycle-safe, depth- and byte-bounded variable interpolation (Basic and
   Extended) for INI values (docs/plans/lib/ini.md, M4). *)

(* Implements: INI_INTERP *)
structure IniInterp :> INI_INTERP =
struct
  type lookup = string option * string -> string option

  type options = {
    mode : IniConfig.interpolation_mode,
    maxDepth : int,
    maxExpandedBytes : int,
    fallback : lookup option
  }

  val basicOptions : options = {
    mode = IniConfig.BasicInterpolation,
    maxDepth = 10,
    maxExpandedBytes = 1048576,
    fallback = NONE
  }

  val extendedOptions : options = {
    mode = IniConfig.ExtendedInterpolation,
    maxDepth = 10,
    maxExpandedBytes = 1048576,
    fallback = NONE
  }

  fun optionsFromConfig (cfg : IniConfig.config) : options =
    let
      val lim = IniConfig.limitsOf cfg
    in
      {
        mode = IniConfig.interpolationOf cfg,
        maxDepth = Option.getOpt (#maxInterpolationDepth lim, 10),
        maxExpandedBytes = Option.getOpt (#maxExpandedBytes lim, 1048576),
        fallback = NONE
      }
    end

  fun interpErr (cat, code, msg, ctx) =
    raise IniPos.IniError {
      category = cat,
      code = code,
      message = msg,
      span = IniPos.emptySpan,
      context = ctx
    }

  fun resolveKey (lookup : lookup, fallback : lookup option, secOpt : string option, k : string) : string option =
    case lookup (secOpt, k) of
      SOME v => SOME v
    | NONE =>
        (case fallback of
           SOME fb => fb (secOpt, k)
         | NONE => NONE)

  fun expand (opts : options) (lookup : lookup) ({section, key, raw} : {section : string, key : string, raw : string}) : string =
    case #mode opts of
      IniConfig.NoInterpolation => raw
    | mode =>
        let
          val maxDepth = #maxDepth opts
          val maxBytes = #maxExpandedBytes opts
          val maxExpansions =
            if maxBytes >= 0 then Int.max (1024, Int.min (maxBytes, 65536))
            else 1000000
          val fb = #fallback opts
          val totalOut = ref 0
          val totalExpansions = ref 0

          fun chargeExpansion (curSec : string, curKey : string) : unit =
            let
              val next = !totalExpansions + 1
            in
              if next > maxExpansions then
                interpErr (IniPos.Limit, "I006",
                           "interpolation expansion count exceeds limit (" ^ Int.toString maxExpansions ^ ")",
                           SOME (curSec ^ "." ^ curKey))
              else totalExpansions := next
            end

          fun addChecked (buf : CharBuf.t, s : string) : unit =
            let
              val slen = String.size s
            in
              if maxBytes >= 0 andalso slen > maxBytes - !totalOut then
                interpErr (IniPos.Limit, "I005",
                           "expanded value exceeds maxExpandedBytes (" ^ Int.toString maxBytes ^ ")",
                           SOME (section ^ "." ^ key))
              else (totalOut := !totalOut + slen; CharBuf.pushString (buf, s))
            end

          fun addCharChecked (buf : CharBuf.t, c : char) : unit =
            if maxBytes >= 0 andalso 1 > maxBytes - !totalOut then
              interpErr (IniPos.Limit, "I005",
                         "expanded value exceeds maxExpandedBytes (" ^ Int.toString maxBytes ^ ")",
                         SOME (section ^ "." ^ key))
            else (totalOut := !totalOut + 1; CharBuf.pushChar (buf, c))

          fun normPair (s : string, k : string) = (s, Ascii.toLower k)

          fun expandInto (buf : CharBuf.t, curSec : string, curKey : string, text : string,
                          depth : int, active : (string * string) list) : unit =
            let
              val () =
                if depth > maxDepth then
                  interpErr (IniPos.Limit, "I004",
                             "interpolation depth exceeds maxDepth (" ^ Int.toString maxDepth ^ ")",
                             SOME (curSec ^ "." ^ curKey))
                else ()
              val n = String.size text
              fun findChar (ch : char, i : int) : int option =
                if i >= n then NONE
                else if String.sub (text, i) = ch then SOME i
                else findChar (ch, i + 1)

              fun loopBasic i =
                if i >= n then ()
                else
                  let val c = String.sub (text, i)
                  in
                    if c <> #"%" then (addCharChecked (buf, c); loopBasic (i + 1))
                    else if i + 1 >= n then
                      interpErr (IniPos.InterpolationSyntax, "I001",
                                 "dangling '%' in BasicInterpolation", SOME (curSec ^ "." ^ curKey))
                    else
                      let val nx = String.sub (text, i + 1)
                      in
                        if nx = #"%" then (addCharChecked (buf, #"%"); loopBasic (i + 2))
                        else if nx = #"(" then
                          case findChar (#")", i + 2) of
                            NONE =>
                              interpErr (IniPos.InterpolationSyntax, "I001",
                                         "unclosed '%(' in BasicInterpolation", SOME (curSec ^ "." ^ curKey))
                          | SOME closeIdx =>
                              if closeIdx + 1 >= n orelse String.sub (text, closeIdx + 1) <> #"s" then
                                interpErr (IniPos.InterpolationSyntax, "I001",
                                           "expected 's' after '%(...)' in BasicInterpolation", SOME (curSec ^ "." ^ curKey))
                              else
                                let
                                  val refKey = String.substring (text, i + 2, closeIdx - i - 2)
                                  val () =
                                    if String.size refKey = 0 then
                                      interpErr (IniPos.InterpolationSyntax, "I001",
                                                 "empty key name in '%()s'", SOME (curSec ^ "." ^ curKey))
                                    else ()
                                  val tag = normPair (curSec, refKey)
                                  val () =
                                    if List.exists (fn p => p = tag) active then
                                      interpErr (IniPos.InterpolationCycle, "I002",
                                                 "cyclic interpolation involving '" ^ refKey ^ "'",
                                                 SOME (curSec ^ "." ^ curKey))
                                    else ()
                                  val targetRaw =
                                    case resolveKey (lookup, fb, NONE, refKey) of
                                      SOME v => v
                                    | NONE =>
                                        interpErr (IniPos.InterpolationMissing, "I003",
                                                   "missing interpolation key '" ^ refKey ^ "'",
                                                   SOME (curSec ^ "." ^ curKey))
                                in
                                  chargeExpansion (curSec, curKey);
                                  expandInto (buf, curSec, refKey, targetRaw, depth + 1, tag :: active);
                                  loopBasic (closeIdx + 2)
                                end
                        else
                          interpErr (IniPos.InterpolationSyntax, "I001",
                                     "'%' must be followed by '%' or '(' in BasicInterpolation",
                                     SOME (curSec ^ "." ^ curKey))
                      end
                  end

              fun loopExtended i =
                if i >= n then ()
                else
                  let val c = String.sub (text, i)
                  in
                    if c <> #"$" then (addCharChecked (buf, c); loopExtended (i + 1))
                    else if i + 1 >= n then
                      interpErr (IniPos.InterpolationSyntax, "I001",
                                 "dangling '$' in ExtendedInterpolation", SOME (curSec ^ "." ^ curKey))
                    else
                      let val nx = String.sub (text, i + 1)
                      in
                        if nx = #"$" then (addCharChecked (buf, #"$"); loopExtended (i + 2))
                        else if nx = #"{" then
                          case findChar (#"}", i + 2) of
                            NONE =>
                              interpErr (IniPos.InterpolationSyntax, "I001",
                                         "unclosed '${' in ExtendedInterpolation", SOME (curSec ^ "." ^ curKey))
                          | SOME closeIdx =>
                              let
                                val body = String.substring (text, i + 2, closeIdx - i - 2)
                                val () =
                                  if String.size body = 0 orelse CharVector.exists (fn ch => ch = #"{") body then
                                    interpErr (IniPos.InterpolationSyntax, "I001",
                                               "malformed '${...}' in ExtendedInterpolation",
                                               SOME (curSec ^ "." ^ curKey))
                                  else ()
                                fun findColon j =
                                  if j >= String.size body then NONE
                                  else if String.sub (body, j) = #":" then SOME j
                                  else findColon (j + 1)
                                val (secOpt, effSec, refKey) =
                                  case findColon 0 of
                                    NONE =>
                                      let val sOpt = if curSec = section then NONE else SOME curSec
                                      in (sOpt, curSec, body) end
                                  | SOME ci =>
                                      let
                                        val sName = String.substring (body, 0, ci)
                                        val kName = String.substring (body, ci + 1, String.size body - ci - 1)
                                      in
                                        if String.size sName = 0 orelse String.size kName = 0 then
                                          interpErr (IniPos.InterpolationSyntax, "I001",
                                                     "empty section or key in '${" ^ body ^ "}'",
                                                     SOME (curSec ^ "." ^ curKey))
                                        else if CharVector.exists (fn ch => ch = #":") kName then
                                          interpErr (IniPos.InterpolationSyntax, "I001",
                                                     "more than one ':' in '${" ^ body ^ "}'",
                                                     SOME (curSec ^ "." ^ curKey))
                                        else (SOME sName, sName, kName)
                                      end
                                val tag = normPair (effSec, refKey)
                                val () =
                                  if List.exists (fn p => p = tag) active then
                                    interpErr (IniPos.InterpolationCycle, "I002",
                                               "cyclic interpolation involving '" ^ effSec ^ ":" ^ refKey ^ "'",
                                               SOME (curSec ^ "." ^ curKey))
                                  else ()
                                val targetRaw =
                                  case resolveKey (lookup, fb, secOpt, refKey) of
                                    SOME v => v
                                  | NONE =>
                                      interpErr (IniPos.InterpolationMissing, "I003",
                                                 "missing interpolation key '" ^ body ^ "'",
                                                 SOME (curSec ^ "." ^ curKey))
                              in
                                chargeExpansion (curSec, curKey);
                                expandInto (buf, effSec, refKey, targetRaw, depth + 1, tag :: active);
                                loopExtended (closeIdx + 1)
                              end
                        else
                          interpErr (IniPos.InterpolationSyntax, "I001",
                                     "'$' must be followed by '$' or '{' in ExtendedInterpolation",
                                     SOME (curSec ^ "." ^ curKey))
                      end
                  end
            in
              case mode of
                IniConfig.BasicInterpolation => loopBasic 0
              | IniConfig.ExtendedInterpolation => loopExtended 0
              | IniConfig.NoInterpolation => addChecked (buf, text)
            end

          val out = CharBuf.new 64
          val () = expandInto (out, section, key, raw, 0, [normPair (section, key)])
        in
          CharBuf.toString out
        end

  fun escapeChar (target : char, s : string) : string =
    let
      val buf = CharBuf.new 64
      val n = String.size s
      fun loop i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = target then (CharBuf.pushChar (buf, target); CharBuf.pushChar (buf, target))
            else CharBuf.pushChar (buf, c);
            loop (i + 1)
          end
    in
      loop 0
    end

  fun escapeBasic s = escapeChar (#"%", s)
  fun escapeExtended s = escapeChar (#"$", s)
end
