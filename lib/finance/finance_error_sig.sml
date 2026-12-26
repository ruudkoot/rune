(* Structured diagnostic error codes and exception for `lib/finance`, replacing
   unstructured `Money.FinanceError of string` under Rune's canonical
   `<Lib>Error` convention.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `Error`; OpenGamma Strata `IllegalArgumentException` /
   `MarketDataNotFoundException`. *)
signature FINANCE_ERROR =
sig
  (* Diagnostic error classification for pricing, curves, markets, risk, and XVA. *)
  datatype error_code =
      InvalidCurrency      (* Unknown, malformed, or mismatched ISO-4217 currency code. *)
    | InvalidAmount        (* Non-finite, negative-where-positive-required, or overflowing monetary amount. *)
    | InvalidDate          (* Invalid schedule, maturity, or valuation date ordering. *)
    | InvalidCurve         (* Non-monotone pillars, invalid discount factor, or curve bootstrap failure. *)
    | InvalidSurface       (* Arbitrage-violating or malformed volatility surface / SABR parameters. *)
    | MissingMarketData    (* Required discount curve, credit curve, FX rate, or vol surface absent. *)
    | InvalidContract      (* Malformed derivative instrument, leg, or barrier specification. *)
    | ConvergenceFailure   (* Root-finder, curve bootstrapper, or PDE/calibration solver failed to converge. *)
    | LimitExceeded        (* Scenario cell, grid date, path count, or LSM degree limit exceeded. *)
    | UnsupportedOperation (* Unsupported pricing model, exercise style, or convention combination. *)

  (* Structured error payload carried by `Error`. *)
  type info = {code : error_code, message : string}

  (* Uniform structured exception raised across `lib/finance`. *)
  exception Error of info

  (* `codeToString code` returns the canonical human-readable name of `code`.

     Example: `codeToString InvalidCurrency = "InvalidCurrency"` *)
  val codeToString : error_code -> string

  (* `format info` formats `info` as `"[<codeToString>] <message>"`.

     Example: `format {code = InvalidDate, message = "bad"} = "[InvalidDate] bad"` *)
  val format : info -> string

  (* `fail (code, msg)` raises `Error {code = code, message = msg}`.

     Raises: `Error` unconditionally. *)
  val fail : error_code * string -> 'a
end
