(* Static HTML Living Standard conformance validator.

   Checks document structure, content models, transparent models, forbidden
   descendants, attribute types, duplicate IDs, obsolete features, and
   microsyntaxes.

   Area: XML and Web *)
signature HTML_VALIDATE =
sig
  (* Severity of a validation diagnostic. *)
  datatype severity =
      Error
    | Warning
    | Info

  (* Category of a validation diagnostic. *)
  datatype category =
      Structure
    | ContentModel
    | Attribute
    | DuplicateId
    | Obsolete
    | Microsyntax
    | QuirksMode

  (* A validation diagnostic reporting a conformance violation or warning. *)
  type diagnostic = {
    severity : severity,
    category : category,
    code : string,
    path : string,
    element : string option,
    message : string
  }

  (* Configuration options controlling which conformance checks are enabled. *)
  type options = {
    checkQuirks : bool,
    checkContentModels : bool,
    checkAttributes : bool,
    checkDuplicateIds : bool,
    checkObsolete : bool,
    checkMicrosyntaxes : bool,
    allowCustomElements : bool
  }

  (* Default validation options with all conformance checks enabled.

     Example: `#checkQuirks HtmlValidate.defaultOptions andalso #checkContentModels HtmlValidate.defaultOptions` *)
  val defaultOptions : options

  (* `validate doc` validates document `doc` against HTML Living Standard rules using `defaultOptions`.

     Content models follow the standard as of December 2026, customizable
     select included: a `select` holds an optional leading `button`, then
     `option`, `optgroup`, `hr`, `div`, `noscript`, `script` and `template`;
     an `optgroup` an optional leading `legend`, then `option`, `div`,
     `noscript`, `script` and `template`; an `option` phrasing content or
     `div`, or no elements when it has a `label`. A `selectedcontent` outside
     the `button` child of a `select` is the error `misplaced-selectedcontent`;
     its children are not checked, since the parser fills it with a clone of
     the selected option.

     Example: `List.null (HtmlValidate.validate (Html.parse "<!DOCTYPE html><html><head><title>T</title></head><body><p>Hi</p></body></html>"))` *)
  val validate : Html.document -> diagnostic list

  (* `validateWith options doc` validates document `doc` using the specified `options`.

     Example: `List.null (HtmlValidate.validateWith HtmlValidate.defaultOptions (Html.parse "<!DOCTYPE html><html><head><title>T</title></head><body><p>Hi</p></body></html>"))` *)
  val validateWith : options -> Html.document -> diagnostic list

  (* `validateElement options elem` validates element `elem` and its subtree using the given `options`.

     Example: `case Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} "<p>Hi</p>" of [Html.Element e] => List.null (HtmlValidate.validateElement HtmlValidate.defaultOptions e) | _ => false` *)
  val validateElement : options -> Html.element -> diagnostic list

  (* `validateFragment options {contextTag} nodes` validates child `nodes` within context element `contextTag`.

     Example: `List.null (HtmlValidate.validateFragment HtmlValidate.defaultOptions {contextTag = "body"} (Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} "<p>Hi</p>"))` *)
  val validateFragment : options -> {contextTag : string} -> Html.node list -> diagnostic list

  (* `isValid doc` evaluates to `true` iff `validate doc` produces zero diagnostics with `severity = Error`.

     Example: `HtmlValidate.isValid (Html.parse "<!DOCTYPE html><html><head><title>T</title></head><body><p>Hi</p></body></html>")` *)
  val isValid : Html.document -> bool

  (* `formatDiagnostic diag` formats `diag` as a human-readable diagnostic string.

     Example: `String.size (HtmlValidate.formatDiagnostic {severity = HtmlValidate.Error, category = HtmlValidate.Structure, code = "missing-title", path = "html > head", element = SOME "head", message = "missing title"}) > 0` *)
  val formatDiagnostic : diagnostic -> string
end
