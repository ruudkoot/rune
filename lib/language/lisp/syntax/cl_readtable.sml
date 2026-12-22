(* Programmable ANSI Common Lisp Chapter 2/23 readtables.

   Implements: CL_READTABLE *)
structure ClReadtable :> CL_READTABLE =
struct
  datatype syntax_trait =
      Constituent
    | Whitespace
    | SingleEscape
    | MultipleEscape
    | TerminatingMacro
    | NonTerminatingMacro

  datatype readtable_case =
      Upcase
    | Downcase
    | Preserve
    | Invert

  datatype 'd macro_result =
      MacroNoValue
    | MacroValue of 'd

  datatype std_macro =
      StdLParen
    | StdRParen
    | StdQuote
    | StdSemicolon
    | StdString
    | StdBackquote
    | StdComma
    | StdDispatch

  datatype std_dispatch =
      DispSharpQuote
    | DispLParen
    | DispStar
    | DispColon
    | DispDot
    | DispRadix of int
    | DispComplex
    | DispArray
    | DispStruct
    | DispPathname
    | DispLabelDef
    | DispLabelRef
    | DispFeature of bool
    | DispBlockComment
    | DispChar
    | DispUnknown

  type 'd stream_ops = {
    peekChar : unit -> int option,
    readChar : unit -> int option,
    unreadChar : int -> unit,
    read : unit -> 'd,
    readPreservingWhitespace : unit -> 'd,
    readDelimitedList : int * bool -> 'd list,
    readSuppress : unit -> bool,
    span : unit -> ClSource.span
  }

  datatype 'd macro_handler =
      BuiltinMacro of std_macro
    | UserMacro of ('d stream_ops * int -> 'd macro_result)

  datatype 'd dispatch_handler =
      BuiltinDispatch of std_dispatch
    | UserDispatch of ('d stream_ops * int * IntInf.int option -> 'd macro_result)

  type 'd readtable = {
    caseMode : readtable_case ref,
    traits : syntax_trait IntMap.map ref,
    macros : 'd macro_handler IntMap.map ref,
    dispatch : 'd dispatch_handler IntMap.map IntMap.map ref,
    isStd : bool ref
  }

  exception ReadtableError of string

  fun stdTraitAscii (cp : int) : syntax_trait =
    case cp of
      9 => Whitespace      (* Tab *)
    | 10 => Whitespace     (* Newline / LF *)
    | 12 => Whitespace     (* Page / FF *)
    | 13 => Whitespace     (* Return / CR *)
    | 32 => Whitespace     (* Space *)
    | 34 => TerminatingMacro     (* " *)
    | 35 => NonTerminatingMacro  (* # *)
    | 39 => TerminatingMacro     (* ' *)
    | 40 => TerminatingMacro     (* ( *)
    | 41 => TerminatingMacro     (* ) *)
    | 44 => TerminatingMacro     (* , *)
    | 59 => TerminatingMacro     (* ; *)
    | 92 => SingleEscape         (* \ *)
    | 96 => TerminatingMacro     (* backquote *)
    | 124 => MultipleEscape      (* | *)
    | _ => Constituent

  val baseTraits : syntax_trait IntMap.map =
    let
      fun add (cp, m) =
        let val t = stdTraitAscii cp in
          case t of
            Constituent => m
          | _ => IntMap.insert (m, cp, t)
        end
      fun loop (cp, m) =
        if cp > 127 then m
        else loop (cp + 1, add (cp, m))
    in
      loop (0, IntMap.empty)
    end

  fun makeStdMacros () : 'd macro_handler IntMap.map =
    List.foldl
      (fn ((cp, h), m) => IntMap.insert (m, cp, h))
      IntMap.empty
      [
        (34, BuiltinMacro StdString),      (* " *)
        (35, BuiltinMacro StdDispatch),    (* # *)
        (39, BuiltinMacro StdQuote),       (* ' *)
        (40, BuiltinMacro StdLParen),      (* ( *)
        (41, BuiltinMacro StdRParen),      (* ) *)
        (44, BuiltinMacro StdComma),       (* , *)
        (59, BuiltinMacro StdSemicolon),   (* ; *)
        (96, BuiltinMacro StdBackquote)    (* backquote *)
      ]

  fun makeStdSharpSubtable () : 'd dispatch_handler IntMap.map =
    List.foldl
      (fn ((cp, h), m) => IntMap.insert (m, cp, h))
      IntMap.empty
      [
        (39, BuiltinDispatch DispSharpQuote),        (* #' *)
        (40, BuiltinDispatch DispLParen),            (* #( *)
        (42, BuiltinDispatch DispStar),              (* #* *)
        (58, BuiltinDispatch DispColon),             (* #: *)
        (46, BuiltinDispatch DispDot),               (* #. *)
        (66, BuiltinDispatch (DispRadix 2)),         (* #B *)
        (79, BuiltinDispatch (DispRadix 8)),         (* #O *)
        (88, BuiltinDispatch (DispRadix 16)),        (* #X *)
        (82, BuiltinDispatch (DispRadix 0)),         (* #R *)
        (67, BuiltinDispatch DispComplex),           (* #C *)
        (65, BuiltinDispatch DispArray),             (* #A *)
        (83, BuiltinDispatch DispStruct),            (* #S *)
        (80, BuiltinDispatch DispPathname),          (* #P *)
        (61, BuiltinDispatch DispLabelDef),          (* #= *)
        (35, BuiltinDispatch DispLabelRef),          (* ## *)
        (43, BuiltinDispatch (DispFeature true)),    (* #+ *)
        (45, BuiltinDispatch (DispFeature false)),   (* #- *)
        (124, BuiltinDispatch DispBlockComment),     (* #| *)
        (92, BuiltinDispatch DispChar),              (* #\ *)
        (41, BuiltinDispatch DispUnknown),           (* #) *)
        (60, BuiltinDispatch DispUnknown),           (* #< *)
        (9, BuiltinDispatch DispUnknown),            (* #Tab *)
        (10, BuiltinDispatch DispUnknown),           (* #Newline *)
        (12, BuiltinDispatch DispUnknown),           (* #Page *)
        (13, BuiltinDispatch DispUnknown),           (* #Return *)
        (32, BuiltinDispatch DispUnknown)            (* #Space *)
      ]

  fun standardReadtable () : 'd readtable =
    {
      caseMode = ref Upcase,
      traits = ref baseTraits,
      macros = ref (makeStdMacros ()),
      dispatch = ref (IntMap.insert (IntMap.empty, 35, makeStdSharpSubtable ())),
      isStd = ref true
    }

  fun copyReadtable (rtOpt : 'd readtable option) : 'd readtable =
    case rtOpt of
      NONE => standardReadtable ()
    | SOME rt =>
        {
          caseMode = ref (!(#caseMode rt)),
          traits = ref (!(#traits rt)),
          macros = ref (!(#macros rt)),
          dispatch = ref (!(#dispatch rt)),
          isStd = ref (!(#isStd rt))
        }

  fun copyReadtableInto (fromOpt : 'd readtable option, toRt : 'd readtable) : 'd readtable =
    let
      val src =
        case fromOpt of
          NONE => standardReadtable ()
        | SOME rt => rt
      val cm = !(#caseMode src)
      val tr = !(#traits src)
      val mc = !(#macros src)
      val dp = !(#dispatch src)
      val std = !(#isStd src)
    in
      #caseMode toRt := cm;
      #traits toRt := tr;
      #macros toRt := mc;
      #dispatch toRt := dp;
      #isStd toRt := std;
      toRt
    end

  fun isStandard (rt : 'd readtable) : bool =
    !(#isStd rt)

  fun readtableCase (rt : 'd readtable) : readtable_case =
    !(#caseMode rt)

  fun setReadtableCase (rt : 'd readtable, mode : readtable_case) : unit =
    (#caseMode rt := mode;
     if mode <> Upcase then #isStd rt := false else ())

  fun isAsciiDigit (cp : int) : bool =
    cp >= 48 andalso cp <= 57

  fun hasUpperCase (cp : int) : bool =
    CodePoint.toLower cp <> cp

  fun hasLowerCase (cp : int) : bool =
    CodePoint.toUpper cp <> cp

  fun applyCase (mode : readtable_case, chars : (int * bool) list) : string =
    let
      val buf = CharBuf.new (List.length chars)
      fun emit cp = CharBuf.pushString (buf, Utf8.encode cp)
    in
      case mode of
        Preserve =>
          List.app (fn (cp, _) => emit cp) chars
      | Upcase =>
          List.app
            (fn (cp, esc) => emit (if esc then cp else CodePoint.toUpper cp))
            chars
      | Downcase =>
          List.app
            (fn (cp, esc) => emit (if esc then cp else CodePoint.toLower cp))
            chars
      | Invert =>
          let
            fun scan ([], seenU, seenL) = (seenU, seenL)
              | scan ((cp, esc) :: rest, seenU, seenL) =
                  if esc then scan (rest, seenU, seenL)
                  else scan (rest,
                             seenU orelse hasUpperCase cp,
                             seenL orelse hasLowerCase cp)
            val (seenU, seenL) = scan (chars, false, false)
          in
            if seenU andalso not seenL then
              List.app
                (fn (cp, esc) => emit (if esc then cp else CodePoint.toLower cp))
                chars
            else if seenL andalso not seenU then
              List.app
                (fn (cp, esc) => emit (if esc then cp else CodePoint.toUpper cp))
                chars
            else
              List.app (fn (cp, _) => emit cp) chars
          end;
      CharBuf.toString buf
    end

  fun syntaxTrait (rt : 'd readtable, cp : int) : syntax_trait =
    case IntMap.find (!(#traits rt), cp) of
      SOME t => t
    | NONE => Constituent

  fun isInvalidConstituent (cp : int) : bool =
    (cp >= 0 andalso cp <= 32)
    orelse cp = 127

  fun isDispatchMacroChar (rt : 'd readtable, cp : int) : bool =
    IntMap.member (!(#dispatch rt), cp)

  fun getMacroCharacter (rt : 'd readtable, cp : int) : 'd macro_handler option * bool =
    let
      val tr = syntaxTrait (rt, cp)
      val nonTerm = (tr = NonTerminatingMacro)
    in
      case tr of
        TerminatingMacro => (IntMap.find (!(#macros rt), cp), false)
      | NonTerminatingMacro => (IntMap.find (!(#macros rt), cp), nonTerm)
      | _ => (NONE, false)
    end

  fun setMacroCharacter (rt : 'd readtable, cp : int, handler : 'd macro_handler, nonTerm : bool) : unit =
    let
      val tr = if nonTerm then NonTerminatingMacro else TerminatingMacro
    in
      #isStd rt := false;
      #traits rt := IntMap.insert (!(#traits rt), cp, tr);
      #macros rt := IntMap.insert (!(#macros rt), cp, handler);
      case handler of
        BuiltinMacro StdDispatch => ()
      | _ => #dispatch rt := IntMap.remove (!(#dispatch rt), cp)
    end

  fun clearMacroCharacter (rt : 'd readtable, cp : int) : unit =
    (
      #isStd rt := false;
      #traits rt := IntMap.insert (!(#traits rt), cp, Constituent);
      #macros rt := IntMap.remove (!(#macros rt), cp);
      #dispatch rt := IntMap.remove (!(#dispatch rt), cp)
    )

  fun makeDispatchMacroCharacter (rt : 'd readtable, cp : int, nonTerm : bool) : unit =
    let
      val tr = if nonTerm then NonTerminatingMacro else TerminatingMacro
    in
      #isStd rt := false;
      #traits rt := IntMap.insert (!(#traits rt), cp, tr);
      #macros rt := IntMap.insert (!(#macros rt), cp, BuiltinMacro StdDispatch);
      if IntMap.member (!(#dispatch rt), cp) then ()
      else #dispatch rt := IntMap.insert (!(#dispatch rt), cp, IntMap.empty)
    end

  fun checkDispatchSubchar (rt : 'd readtable, dispCp : int, subCp : int, opName : string)
    : 'd dispatch_handler IntMap.map * int =
    case IntMap.find (!(#dispatch rt), dispCp) of
      NONE =>
        raise ReadtableError (opName ^ ": character code " ^ Int.toString dispCp ^ " is not a dispatch macro character")
    | SOME subTable =>
        if isAsciiDigit subCp then
          raise ReadtableError (opName ^ ": decimal digit cannot be a dispatch subcharacter")
        else
          (subTable, CodePoint.toUpper subCp)

  fun getDispatchMacroCharacter (rt : 'd readtable, dispCp : int, subCp : int) : 'd dispatch_handler option =
    let
      val (subTable, key) = checkDispatchSubchar (rt, dispCp, subCp, "get-dispatch-macro-character")
    in
      IntMap.find (subTable, key)
    end

  fun setDispatchMacroCharacter (rt : 'd readtable, dispCp : int, subCp : int, handlerOpt : 'd dispatch_handler option) : unit =
    let
      val (subTable, key) = checkDispatchSubchar (rt, dispCp, subCp, "set-dispatch-macro-character")
      val nextSub =
        case handlerOpt of
          NONE => IntMap.remove (subTable, key)
        | SOME h => IntMap.insert (subTable, key, h)
    in
      #isStd rt := false;
      #dispatch rt := IntMap.insert (!(#dispatch rt), dispCp, nextSub)
    end

  fun setSyntaxFromChar (toRt : 'd readtable, toCp : int, fromRt : 'd readtable, fromCp : int) : unit =
    let
      val tr = syntaxTrait (fromRt, fromCp)
    in
      #isStd toRt := false;
      #traits toRt := IntMap.insert (!(#traits toRt), toCp, tr);
      (case IntMap.find (!(#macros fromRt), fromCp) of
         SOME h => #macros toRt := IntMap.insert (!(#macros toRt), toCp, h)
       | NONE => #macros toRt := IntMap.remove (!(#macros toRt), toCp));
      case IntMap.find (!(#dispatch fromRt), fromCp) of
        SOME subTable => #dispatch toRt := IntMap.insert (!(#dispatch toRt), toCp, subTable)
      | NONE => #dispatch toRt := IntMap.remove (!(#dispatch toRt), toCp)
    end
end
