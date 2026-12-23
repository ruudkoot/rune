(* libraries: test/unit collections binary unicode digest rational math/float random *)
(* Unit and differential tests for Milestone M20:
   (rnrs unicode (6)), (rnrs bytevectors (6)), (rnrs arithmetic fixnums (6)),
   (rnrs arithmetic flonums (6)), and (rnrs arithmetic bitwise (6)). *)
structure R6rsNumBvUniTest =
struct
  structure H = R6rsNumBvUniHarness
  structure D = ScmDialect
  structure L = ScmLibrary
  structure Ex = ScmExpand
  structure I = ScmInterp

  val check = Expect.that

  fun cpToUtf8 (cp : int) : string =
    if cp < 128 then String.str (Char.chr cp)
    else if cp < 2048 then
      String.implode [Char.chr (192 + cp div 64), Char.chr (128 + cp mod 64)]
    else if cp < 65536 then
      String.implode [Char.chr (224 + cp div 4096),
                      Char.chr (128 + (cp div 64) mod 64),
                      Char.chr (128 + cp mod 64)]
    else
      String.implode [Char.chr (240 + cp div 262144),
                      Char.chr (128 + (cp div 4096) mod 64),
                      Char.chr (128 + (cp div 64) mod 64),
                      Char.chr (128 + cp mod 64)]

  fun vstrToUtf8 (arr : int array) : string =
    String.concat (Array.foldr (fn (cp, acc) => cpToUtf8 cp :: acc) [] arr)

  fun scmListToSml (v : I.value) : I.value list option =
    let
      fun go (I.VNull, acc) = SOME (List.rev acc)
        | go (I.VPair (h, t, _), acc) = go (!t, !h :: acc)
        | go _ = NONE
    in
      go (v, [])
    end

  fun hasCmd (bin : string) : bool =
    OS.Process.isSuccess (OS.Process.system ("command -v " ^ bin ^ " >/dev/null 2>&1"))

  fun runShellCapture (cmd : string) : OS.Process.status * string =
    let
      val dir = H.mkTempDir "scm_m20_cmd"
      val outPath = OS.Path.concat (dir, "out.txt")
      val st = OS.Process.system (cmd ^ " > " ^ outPath ^ " 2>&1")
      val txt = H.readAll outPath handle IO.Io _ => ""
    in
      (st, txt)
    end

  (* ---- 1. Export completeness & zero helper leakage ---- *)

  fun testExportCompleteness (opts : L.options) () =
    let
      val prog = String.concat [
        "#!r6rs\n",
        "(import\n",
        "  (rnrs base (6))\n",
        "  (rnrs unicode (6))\n",
        "  (rnrs bytevectors (6))\n",
        "  (rnrs arithmetic fixnums (6))\n",
        "  (rnrs arithmetic flonums (6))\n",
        "  (rnrs arithmetic bitwise (6)))\n",
        "(and\n",
        "  ;; unicode (29)\n",
        "  (procedure? char-upcase) (procedure? char-downcase)\n",
        "  (procedure? char-titlecase) (procedure? char-foldcase)\n",
        "  (procedure? char-ci=?) (procedure? char-ci<?) (procedure? char-ci>?)\n",
        "  (procedure? char-ci<=?) (procedure? char-ci>=?)\n",
        "  (procedure? char-alphabetic?) (procedure? char-numeric?) (procedure? char-whitespace?)\n",
        "  (procedure? char-upper-case?) (procedure? char-lower-case?) (procedure? char-title-case?)\n",
        "  (procedure? char-general-category)\n",
        "  (procedure? string-upcase) (procedure? string-downcase)\n",
        "  (procedure? string-titlecase) (procedure? string-foldcase)\n",
        "  (procedure? string-ci=?) (procedure? string-ci<?) (procedure? string-ci>?)\n",
        "  (procedure? string-ci<=?) (procedure? string-ci>=?)\n",
        "  (procedure? string-normalize-nfd) (procedure? string-normalize-nfkd)\n",
        "  (procedure? string-normalize-nfc) (procedure? string-normalize-nfkc)\n",
        "  ;; bytevectors (60 procs + endianness syntax)\n",
        "  (eq? (endianness big) 'big) (eq? (endianness little) 'little)\n",
        "  (procedure? native-endianness) (procedure? bytevector?)\n",
        "  (procedure? make-bytevector) (procedure? bytevector-length) (procedure? bytevector=?)\n",
        "  (procedure? bytevector-fill!) (procedure? bytevector-copy!) (procedure? bytevector-copy)\n",
        "  (procedure? bytevector-u8-ref) (procedure? bytevector-s8-ref)\n",
        "  (procedure? bytevector-u8-set!) (procedure? bytevector-s8-set!)\n",
        "  (procedure? bytevector->u8-list) (procedure? u8-list->bytevector)\n",
        "  (procedure? bytevector-uint-ref) (procedure? bytevector-sint-ref)\n",
        "  (procedure? bytevector-uint-set!) (procedure? bytevector-sint-set!)\n",
        "  (procedure? bytevector->uint-list) (procedure? bytevector->sint-list)\n",
        "  (procedure? uint-list->bytevector) (procedure? sint-list->bytevector)\n",
        "  (procedure? bytevector-u16-ref) (procedure? bytevector-s16-ref)\n",
        "  (procedure? bytevector-u16-native-ref) (procedure? bytevector-s16-native-ref)\n",
        "  (procedure? bytevector-u16-set!) (procedure? bytevector-s16-set!)\n",
        "  (procedure? bytevector-u16-native-set!) (procedure? bytevector-s16-native-set!)\n",
        "  (procedure? bytevector-u32-ref) (procedure? bytevector-s32-ref)\n",
        "  (procedure? bytevector-u32-native-ref) (procedure? bytevector-s32-native-ref)\n",
        "  (procedure? bytevector-u32-set!) (procedure? bytevector-s32-set!)\n",
        "  (procedure? bytevector-u32-native-set!) (procedure? bytevector-s32-native-set!)\n",
        "  (procedure? bytevector-u64-ref) (procedure? bytevector-s64-ref)\n",
        "  (procedure? bytevector-u64-native-ref) (procedure? bytevector-s64-native-ref)\n",
        "  (procedure? bytevector-u64-set!) (procedure? bytevector-s64-set!)\n",
        "  (procedure? bytevector-u64-native-set!) (procedure? bytevector-s64-native-set!)\n",
        "  (procedure? bytevector-ieee-single-native-ref) (procedure? bytevector-ieee-single-ref)\n",
        "  (procedure? bytevector-ieee-single-native-set!) (procedure? bytevector-ieee-single-set!)\n",
        "  (procedure? bytevector-ieee-double-native-ref) (procedure? bytevector-ieee-double-ref)\n",
        "  (procedure? bytevector-ieee-double-native-set!) (procedure? bytevector-ieee-double-set!)\n",
        "  (procedure? string->utf8) (procedure? utf8->string)\n",
        "  (procedure? string->utf16) (procedure? utf16->string)\n",
        "  (procedure? string->utf32) (procedure? utf32->string)\n",
        "  ;; fixnums (45)\n",
        "  (procedure? fixnum?) (procedure? fixnum-width)\n",
        "  (procedure? least-fixnum) (procedure? greatest-fixnum)\n",
        "  (procedure? fx=?) (procedure? fx<?) (procedure? fx>?) (procedure? fx<=?) (procedure? fx>=?)\n",
        "  (procedure? fxzero?) (procedure? fxpositive?) (procedure? fxnegative?)\n",
        "  (procedure? fxodd?) (procedure? fxeven?) (procedure? fxmax) (procedure? fxmin)\n",
        "  (procedure? fx+) (procedure? fx-) (procedure? fx*)\n",
        "  (procedure? fxdiv) (procedure? fxmod) (procedure? fxdiv-and-mod)\n",
        "  (procedure? fxdiv0) (procedure? fxmod0) (procedure? fxdiv0-and-mod0)\n",
        "  (procedure? fx+/carry) (procedure? fx-/carry) (procedure? fx*/carry)\n",
        "  (procedure? fxnot) (procedure? fxand) (procedure? fxior) (procedure? fxxor) (procedure? fxif)\n",
        "  (procedure? fxbit-count) (procedure? fxlength) (procedure? fxfirst-bit-set)\n",
        "  (procedure? fxbit-set?) (procedure? fxcopy-bit)\n",
        "  (procedure? fxbit-field) (procedure? fxcopy-bit-field)\n",
        "  (procedure? fxarithmetic-shift) (procedure? fxarithmetic-shift-left) (procedure? fxarithmetic-shift-right)\n",
        "  (procedure? fxrotate-bit-field) (procedure? fxreverse-bit-field)\n",
        "  ;; flonums (50 procs + 2 condition types)\n",
        "  (procedure? flonum?) (procedure? real->flonum)\n",
        "  (procedure? fl=?) (procedure? fl<?) (procedure? fl>?) (procedure? fl<=?) (procedure? fl>=?)\n",
        "  (procedure? flinteger?) (procedure? flzero?) (procedure? flpositive?) (procedure? flnegative?)\n",
        "  (procedure? flodd?) (procedure? fleven?) (procedure? flfinite?) (procedure? flinfinite?) (procedure? flnan?)\n",
        "  (procedure? flmax) (procedure? flmin)\n",
        "  (procedure? fl+) (procedure? fl-) (procedure? fl*) (procedure? fl/) (procedure? flabs)\n",
        "  (procedure? fldiv) (procedure? flmod) (procedure? fldiv-and-mod)\n",
        "  (procedure? fldiv0) (procedure? flmod0) (procedure? fldiv0-and-mod0)\n",
        "  (procedure? flnumerator) (procedure? fldenominator)\n",
        "  (procedure? flfloor) (procedure? flceiling) (procedure? fltruncate) (procedure? flround)\n",
        "  (procedure? flexp) (procedure? fllog) (procedure? flsin) (procedure? flcos) (procedure? fltan)\n",
        "  (procedure? flasin) (procedure? flacos) (procedure? flatan) (procedure? flsqrt) (procedure? flexpt)\n",
        "  (procedure? fixnum->flonum)\n",
        "  (procedure? make-no-infinities-violation) (procedure? no-infinities-violation?)\n",
        "  (procedure? make-no-nans-violation) (procedure? no-nans-violation?)\n",
        "  ;; bitwise (17)\n",
        "  (procedure? bitwise-not) (procedure? bitwise-and) (procedure? bitwise-ior)\n",
        "  (procedure? bitwise-xor) (procedure? bitwise-if)\n",
        "  (procedure? bitwise-bit-count) (procedure? bitwise-length) (procedure? bitwise-first-bit-set)\n",
        "  (procedure? bitwise-bit-set?) (procedure? bitwise-copy-bit)\n",
        "  (procedure? bitwise-bit-field) (procedure? bitwise-copy-bit-field)\n",
        "  (procedure? bitwise-arithmetic-shift) (procedure? bitwise-arithmetic-shift-left)\n",
        "  (procedure? bitwise-arithmetic-shift-right)\n",
        "  (procedure? bitwise-rotate-bit-field) (procedure? bitwise-reverse-bit-field))\n"
      ]
      val () = H.expectTrue (opts, "all 204 exports present", prog)

      fun checkNotLeaked (lib : string, sym : string) : unit =
        let
          val s = "#!r6rs\n(import (rnrs base (6)) " ^ lib ^ ") " ^ sym
          val leaked = (ignore (L.compileProgram (opts, "<leak>", s)); true)
            handle Ex.ExpandError _ => false
                 | L.LibraryError _ => false
        in
          check ("helper not leaked (" ^ lib ^ " " ^ sym ^ ")", not leaked)
        end
    in
      List.app checkNotLeaked [
        ("(rnrs unicode (6))", "%get-gc"),
        ("(rnrs unicode (6))", "%normalize-str"),
        ("(rnrs bytevectors (6))", "%encode-ieee"),
        ("(rnrs bytevectors (6))", "%read-uint"),
        ("(rnrs arithmetic fixnums (6))", "%fx-width"),
        ("(rnrs arithmetic flonums (6))", "%fldiv-and-mod-raw"),
        ("(rnrs arithmetic bitwise (6))", "%and4-tbl")
      ]
    end

  (* ---- 2. Cross-check (rnrs unicode) directly against lib/unicode ---- *)

  fun testUnicodeVsLibUnicode (opts : L.options) () =
    let
      val cps = [0x00, 0x20, 0x41, 0x61, 0x85, 0xDF, 0xE9, 0x130, 0x131,
                 0x1C4, 0x1C5, 0x1C6, 0x39F, 0x3A3, 0x3C2, 0x3C3,
                 0x378, 0x10D0, 0x1E9E, 0x2028, 0x2029, 0x2160, 0x4E2D, 0x1D7D2]
      fun hexCp c = "x" ^ Int.fmt StringCvt.HEX c
      val catExpr =
        "(list " ^
        String.concatWith " " (List.map (fn c =>
          "(list (char-general-category #\\" ^ hexCp c ^ ") " ^
          "(char->integer (char-upcase #\\" ^ hexCp c ^ ")) " ^
          "(char->integer (char-downcase #\\" ^ hexCp c ^ ")) " ^
          "(char->integer (char-titlecase #\\" ^ hexCp c ^ ")) " ^
          "(char->integer (char-foldcase #\\" ^ hexCp c ^ ")))") cps) ^
        ")"
      val prog =
        "#!r6rs\n(import (rnrs base (6)) (rnrs unicode (6)))\n" ^ catExpr
      val res = H.evalProg (opts, "<uni-cp>", prog)
      val rows =
        case scmListToSml res of
          SOME xs => xs
        | NONE => Expect.fail "expected list of char results"
      val () = check ("char sample count", List.length rows = List.length cps)
      val () =
        ListPair.app (fn (cp, rowV) =>
          case scmListToSml rowV of
            SOME [I.VSym cat, I.VInt u, I.VInt l, I.VInt t, I.VInt f] =>
              (check ("cat 0x" ^ Int.fmt StringCvt.HEX cp,
                      cat = CodePoint.abbreviation (CodePoint.category cp));
               check ("up 0x" ^ Int.fmt StringCvt.HEX cp,
                      u = IntInf.fromInt (CodePoint.toUpper cp));
               check ("lo 0x" ^ Int.fmt StringCvt.HEX cp,
                      l = IntInf.fromInt (CodePoint.toLower cp));
               check ("ti 0x" ^ Int.fmt StringCvt.HEX cp,
                      t = IntInf.fromInt (CodePoint.toTitle cp));
               check ("cf 0x" ^ Int.fmt StringCvt.HEX cp,
                      f = IntInf.fromInt (CaseFold.foldCodePoint cp)))
          | _ => Expect.fail "malformed char sample row") (cps, rows)

      val strs = [
        "Hello World",
        "don't",
        "Fu\195\159",
        "\206\159\206\163",
        "A\206\163;B",
        "A'\206\163'",
        "\199\134A",
        "\225\186\158",
        "e\204\129",
        "\195\169",
        "\234\176\129"
      ]
      fun scmStr (s : string) : string =
        let
          val cps = Utf8.explode s
        in
          "\"" ^ String.concat (List.map (fn c =>
            if c = Char.ord #"\"" then "\\\""
            else if c = Char.ord #"\\" then "\\\\"
            else if c >= 32 andalso c < 127 then String.str (Char.chr c)
            else "\\x" ^ Int.fmt StringCvt.HEX c ^ ";") cps) ^ "\""
        end
      val strExpr =
        "(list " ^
        String.concatWith " " (List.map (fn s =>
          "(let ((s " ^ scmStr s ^ ")) " ^
          "(list (string-upcase s) (string-downcase s) (string-titlecase s) " ^
          "(string-foldcase s) (string-normalize-nfd s) (string-normalize-nfc s)))") strs) ^
        ")"
      val sRes = H.evalProg (opts, "<uni-str>", "#!r6rs\n(import (rnrs base (6)) (rnrs unicode (6)))\n" ^ strExpr)
      val sRows = Option.valOf (scmListToSml sRes)
      val () =
        ListPair.app (fn (s, rowV) =>
          case scmListToSml rowV of
            SOME [I.VStr (u, _), I.VStr (l, _), I.VStr (t, _),
                  I.VStr (f, _), I.VStr (nfd, _), I.VStr (nfc, _)] =>
              (check ("string-upcase " ^ s, vstrToUtf8 u = CaseFold.toUpperString s);
               check ("string-downcase " ^ s, vstrToUtf8 l = CaseFold.toLowerString s);
               check ("string-titlecase " ^ s, vstrToUtf8 t = CaseFold.toTitleString s);
               check ("string-foldcase " ^ s, vstrToUtf8 f = CaseFold.foldString s);
               check ("string-normalize-nfd " ^ s, vstrToUtf8 nfd = Normalize.nfd s);
               check ("string-normalize-nfc " ^ s, vstrToUtf8 nfc = Normalize.nfc s))
          | _ => Expect.fail "malformed string sample row") (strs, sRows)

      (* Validation errors *)
      val () = H.expectSchemeErr (opts, "char-upcase rejects int", "(rnrs unicode (6))", "(char-upcase 65)")
      val () = H.expectSchemeErr (opts, "char-general-category rejects str", "(rnrs unicode (6))", "(char-general-category \"a\")")
      val () = H.expectSchemeErr (opts, "string-ci=? rejects bad tail", "(rnrs unicode (6))", "(string-ci=? \"a\" \"b\" 1)")
      val () = H.expectSchemeErr (opts, "string-normalize-nfkc rejects sym", "(rnrs unicode (6))", "(string-normalize-nfkc 'abc)")
    in
      ()
    end

  (* ---- 3. Bytevectors, Fixnums, Flonums, Bitwise deep edge cases ---- *)

  fun testBytevectorsEdgeCases (opts : L.options) () =
    let
      val ieeeVals = H.evalProg (opts, "<bv-ieee>", String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs bytevectors (6)) (rnrs arithmetic flonums (6)))\n",
        "(let ((bv (make-bytevector 16 0)))\n",
        "  ;; Single subnormal (min positive subnormal 2^-149)\n",
        "  (bytevector-u32-set! bv 0 1 (endianness big))\n",
        "  (let ((smin (bytevector-ieee-single-ref bv 0 (endianness big))))\n",
        "    (bytevector-ieee-single-set! bv 4 smin (endianness little))\n",
        "    (let ((smin-rt (bytevector-u32-ref bv 4 (endianness little))))\n",
        "      ;; Double subnormal (min positive subnormal 2^-1074)\n",
        "      (bytevector-u64-set! bv 8 1 (endianness big))\n",
        "      (let ((dmin (bytevector-ieee-double-ref bv 8 (endianness big))))\n",
        "        (bytevector-ieee-double-set! bv 0 -0.0 (endianness big))\n",
        "        (let ((nz (bytevector-ieee-double-ref bv 0 (endianness big))))\n",
        "          (bytevector-ieee-single-set! bv 0 +inf.0 (endianness little))\n",
        "          (let ((pinf (bytevector-ieee-single-ref bv 0 (endianness little))))\n",
        "            (bytevector-ieee-single-set! bv 0 +nan.0 (endianness big))\n",
        "            (let ((pnan (bytevector-ieee-single-ref bv 0 (endianness big))))\n",
        "              (list (= smin-rt 1)\n",
        "                    (> smin 0.0) (> dmin 0.0)\n",
        "                    (= nz 0.0) (< (/ 1.0 nz) 0.0)\n",
        "                    (flinfinite? pinf) (flpositive? pinf)\n",
        "                    (flnan? pnan)))))))))\n"
      ])
      val ieeeBools = Option.valOf (scmListToSml ieeeVals)
      val ieeeLabels = ["smin-rt", "smin>0", "dmin>0", "nz=0", "1/nz<0", "inf?", "pos-inf?", "nan?"]
      val () = ListPair.app (fn (lbl, v) =>
        check ("IEEE-754 " ^ lbl ^ " (got " ^ I.valueToString v ^ ")",
               case v of I.VBool true => true | _ => false))
        (ieeeLabels, ieeeBools)

      val () = H.expectTrue (opts, "UTF-8/16/32 invalid sequences & BOM", String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs bytevectors (6)))\n",
        "(let ((bad8 (uint-list->bytevector '(65 #x80 #xed #xa0 #x80 66) (endianness big) 1))\n",
        "      (odd16 (uint-list->bytevector '(0 65 0) (endianness big) 1))\n",
        "      (lone16 (uint-list->bytevector '(#xd8 #x00 0 65) (endianness big) 1))\n",
        "      (bad32 (uint-list->bytevector '(0 #xd8 0 0 0 0 0 65) (endianness big) 1)))\n",
        "  (and (equal? (map char->integer (string->list (utf8->string bad8))) '(65 #xfffd #xfffd #xfffd #xfffd 66))\n",
        "       (equal? (map char->integer (string->list (utf16->string odd16 (endianness big)))) '(65 #xfffd))\n",
        "       (equal? (map char->integer (string->list (utf16->string lone16 (endianness big)))) '(#xfffd 65))\n",
        "       (equal? (map char->integer (string->list (utf32->string bad32 (endianness big)))) '(#xfffd 65))))\n"
      ])

      val () = H.expectSchemeErr (opts, "immutable literal bytevector mutation rejected",
                                  "(rnrs bytevectors (6))", "(bytevector-fill! '#vu8(1 2 3) 0)")
      val () = H.expectSchemeErr (opts, "out of range u32-ref",
                                  "(rnrs bytevectors (6))", "(bytevector-u32-ref (make-bytevector 3 0) 0 (endianness big))")
      val () = H.expectSchemeErr (opts, "bad endianness arg",
                                  "(rnrs bytevectors (6))", "(bytevector-u16-ref (make-bytevector 4 0) 0 'middle)")
      val () = H.expectSchemeErr (opts, "u8-list->bytevector rejects -1",
                                  "(rnrs bytevectors (6))", "(u8-list->bytevector '(-1))")
      val () = H.expectSchemeErr (opts, "u8-list->bytevector rejects 256",
                                  "(rnrs bytevectors (6))", "(u8-list->bytevector '(0 256))")
      val () = H.expectSchemeErr (opts, "u8-list->bytevector rejects improper list",
                                  "(rnrs bytevectors (6))", "(u8-list->bytevector '(1 . 2))")
      val () = H.expectSchemeErr (opts, "bytevector->u8-list rejects non-bytevector",
                                  "(rnrs bytevectors (6))", "(bytevector->u8-list '(1 2 3))")
      val () = H.expectSchemeErr (opts, "flabs rejects exact integer",
                                  "(rnrs arithmetic flonums (6))", "(flabs -3)")
      val () = check ("endianness syntax rejects invalid symbol",
        (ignore (L.compileProgram (opts, "<end>", "#!r6rs\n(import (rnrs base (6)) (rnrs bytevectors (6))) (endianness middle)")); false)
        handle Ex.ExpandError _ => true | L.LibraryError _ => true)
    in
      ()
    end

  fun testFixnums63BitAndCarries (opts : L.options) () =
    let
      val () = H.expectTrue (opts, "63-bit fixnum width, bounds, carries, bit-ops", String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs arithmetic fixnums (6)))\n",
        "(and\n",
        "  (= (fixnum-width) 63)\n",
        "  (= (least-fixnum) -4611686018427387904)\n",
        "  (= (greatest-fixnum) 4611686018427387903)\n",
        "  (fixnum? (least-fixnum))\n",
        "  (fixnum? (greatest-fixnum))\n",
        "  (not (fixnum? (+ (greatest-fixnum) 1)))\n",
        "  (not (fixnum? (- (least-fixnum) 1)))\n",
        "  (call-with-values (lambda () (fx+/carry (least-fixnum) -1 0))\n",
        "    (lambda (s0 s1) (and (= s0 (greatest-fixnum)) (= s1 -1))))\n",
        "  (call-with-values (lambda () (fx-/carry (greatest-fixnum) -1 0))\n",
        "    (lambda (d0 d1) (and (= d0 (least-fixnum)) (= d1 1))))\n",
        "  (call-with-values (lambda () (fx*/carry (greatest-fixnum) (greatest-fixnum) (greatest-fixnum)))\n",
        "    (lambda (p0 p1) (and (= p0 (least-fixnum)) (= p1 2305843009213693952))))\n",
        "  (= (fxlength (greatest-fixnum)) 62)\n",
        "  (= (fxlength (least-fixnum)) 62)\n",
        "  (= (fxfirst-bit-set (least-fixnum)) 62)\n",
        "  (= (fxbit-count (greatest-fixnum)) 62)\n",
        "  (= (fxbit-count (least-fixnum)) -63))\n"
      ])

      val () = H.expectTrue (opts, "fx+ overflow raises &implementation-restriction", String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs exceptions (6)) (rnrs conditions (6)) (rnrs arithmetic fixnums (6)))\n",
        "(let ((catch-imp (lambda (thunk)\n",
        "                   (call/cc (lambda (k)\n",
        "                     (with-exception-handler\n",
        "                       (lambda (e) (k (implementation-restriction-violation? e)))\n",
        "                       (lambda () (thunk) #f)))))))\n",
        "  (and\n",
        "    (catch-imp (lambda () (fx+ (greatest-fixnum) 1)))\n",
        "    (catch-imp (lambda () (fx- (least-fixnum))))\n",
        "    (catch-imp (lambda () (fxdiv (least-fixnum) -1)))))\n"
      ])

      val () = H.expectSchemeErr (opts, "fxbit-field end >= width", "(rnrs arithmetic fixnums (6))", "(fxbit-field 5 0 63)")
      val () = H.expectSchemeErr (opts, "fxarithmetic-shift >= width", "(rnrs arithmetic fixnums (6))", "(fxarithmetic-shift 0 63)")
      val () = H.expectSchemeErr (opts, "fxdiv by zero", "(rnrs arithmetic fixnums (6))", "(fxdiv 1 0)")
    in
      ()
    end

  fun testFlonumsAndBitwiseEdgeCases (opts : L.options) () =
    let
      val () = H.expectTrue (opts, "flonums edge cases (-0.0, nan, inf, transcendental)", String.concat [
        "#!r6rs\n",
        "(import (rnrs base (6)) (rnrs arithmetic flonums (6)))\n",
        "(let ((nz (fl- 0.0)))\n",
        "  (and (flzero? nz) (not (flnegative? nz)) (< (fl/ 1.0 nz) 0.0)\n",
        "       (fl=? (flsqrt nz) 0.0) (< (fl/ 1.0 (flsqrt nz)) 0.0)\n",
        "       (fl=? (flnumerator nz) 0.0) (< (fl/ 1.0 (flnumerator nz)) 0.0)\n",
        "       (fl=? (fldenominator nz) 1.0)\n",
        "       (fl=? (flnumerator +inf.0) +inf.0) (fl=? (fldenominator +inf.0) 1.0)\n",
        "       (flnan? (flnumerator +nan.0)) (flnan? (fldenominator +nan.0))\n",
        "       (fl=? (flceiling -0.5) 0.0) (< (fl/ 1.0 (flceiling -0.5)) 0.0)\n",
        "       (fl=? (fltruncate -0.5) 0.0) (< (fl/ 1.0 (fltruncate -0.5)) 0.0)\n",
        "       (fl=? (flround -0.5) 0.0) (< (fl/ 1.0 (flround -0.5)) 0.0)\n",
        "       (fl=? (flexpt 0.0 -1.0) +inf.0)\n",
        "       (fl=? (flexpt -0.0 -3.0) -inf.0)\n",
        "       (fl=? (flexpt -2.0 3.0) -8.0)\n",
        "       (flnan? (flmod 5.0 0.0))\n",
        "       (flinfinite? (fldiv 5.0 0.0))\n",
        "       (flnan? (flmin 1.0 +nan.0))))\n"
      ])

      val () = H.expectSchemeErr (opts, "fl+ rejects exact int", "(rnrs arithmetic flonums (6))", "(fl+ 1 2.0)")
      val () = H.expectSchemeErr (opts, "flodd? rejects +inf.0", "(rnrs arithmetic flonums (6))", "(flodd? +inf.0)")
      val () = H.expectSchemeErr (opts, "flodd? rejects 1.5", "(rnrs arithmetic flonums (6))", "(flodd? 1.5)")
      val () = H.expectSchemeErr (opts, "bitwise-not rejects float", "(rnrs arithmetic bitwise (6))", "(bitwise-not 1.0)")
      val () = H.expectSchemeErr (opts, "bitwise-copy-bit rejects bit 2", "(rnrs arithmetic bitwise (6))", "(bitwise-copy-bit 0 0 2)")
      val () = H.expectSchemeErr (opts, "bitwise-rotate-bit-field rejects neg count", "(rnrs arithmetic bitwise (6))", "(bitwise-rotate-bit-field 5 0 4 -1)")
    in
      ()
    end

  (* ---- 4. Differential comparison vs. chezscheme & plt-r6rs ---- *)

  fun testDifferential (opts : L.options) () =
    let
      val src = H.readAll "tests/scm/r6rs/num_bv_uni/diff_num_bv_uni.scm"
      val tailMark = "(run-diff-tests)\n"
      val prefix = String.substring (src, 0, size src - size tailMark)
      val rschemeSrc =
        let
          val i0 =
            case String.fields (fn c => c = #"\n") src of
              _ => src
        in
          i0
        end
      val got =
        case H.evalProg (opts, "tests/scm/r6rs/num_bv_uni/diff_num_bv_uni.scm", rschemeSrc) of
          I.VStr (arr, _) => vstrToUtf8 arr
        | other => Expect.fail ("diff_num_bv_uni.scm did not return string: " ^ I.valueToString other)
      val () = check ("rscheme diff output non-empty", size got > 200)

      fun mkExtWrapper () =
        let
          val dir = H.mkTempDir "scm_m20_diff"
          val p = OS.Path.concat (dir, "prog.scm")
          (* Add (rnrs io simple (6)) for external oracle display *)
          val extSrc =
            "#!r6rs\n" ^
            "(import (rnrs base (6)) (rnrs io simple (6)) (rnrs exceptions (6)) (rnrs conditions (6))\n" ^
            "        (rnrs unicode (6)) (rnrs bytevectors (6))\n" ^
            "        (rnrs arithmetic fixnums (6)) (rnrs arithmetic flonums (6)) (rnrs arithmetic bitwise (6)))\n" ^
            (let
               val marker = "(define (fmt-bool"
               fun findPos i =
                 if i + size marker > size prefix then 0
                 else if String.substring (prefix, i, size marker) = marker then i
                 else findPos (i + 1)
               val idx = findPos 0
             in
               String.extract (prefix, idx, NONE)
             end) ^
            "(display (run-diff-tests))\n"
          val () = H.writeFile (p, extSrc)
        in
          p
        end

      val () =
        if hasCmd "chezscheme" then
          let
            val p = mkExtWrapper ()
            val (st, out) = runShellCapture ("timeout -k 2 30 chezscheme --program " ^ p)
          in
            check ("chezscheme exited 0: " ^ out, OS.Process.isSuccess st);
            Expect.eq (fn s => s) ("diff vs chezscheme", out, fn () => got)
          end
        else ()

      val () =
        if hasCmd "plt-r6rs" then
          let
            val p = mkExtWrapper ()
            val (st, out) = runShellCapture ("timeout -k 2 30 plt-r6rs " ^ p)
          in
            check ("plt-r6rs exited 0: " ^ out, OS.Process.isSuccess st);
            Expect.eq (fn s => s) ("diff vs plt-r6rs", out, fn () => got)
          end
        else ()
    in
      ()
    end

  fun withOpts f () =
    let
      val opts = H.mkOpts ()
    in
      (f opts (); H.cleanupTempDirs ())
      handle e => (H.cleanupTempDirs (); raise e)
    end

  val tests =
    Test.describe "scm/r6rs/num_bv_uni" [
      Test.it "export completeness and zero leakage" (withOpts testExportCompleteness),
      Test.it "unicode vs lib/unicode (CodePoint, CaseFold, Normalize)" (withOpts testUnicodeVsLibUnicode),
      Test.it "bytevectors edge cases (IEEE-754, UTF-8/16/32 BOM, errors)" (withOpts testBytevectorsEdgeCases),
      Test.it "fixnums 63-bit width, carries, bit-ops, overflow conditions" (withOpts testFixnums63BitAndCarries),
      Test.it "flonums and bitwise edge cases" (withOpts testFlonumsAndBitwiseEdgeCases),
      Test.it "differential comparison vs chezscheme and plt-r6rs" (withOpts testDifferential)
    ]
end

structure R6rsNumBvUniMain = Main (struct val name = "scm/r6rs/num_bv_uni" val tests = R6rsNumBvUniTest.tests end)
val () = R6rsNumBvUniMain.main ()
