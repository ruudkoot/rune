(* Rendering is kept separate from UCD validation and the reference model. *)
structure GenerateUnicodeRender =
struct
  open GenerateUnicodeBase
  fun normal cfg directory (model:GenerateUnicodeNormal.model) checked =
    let val canonical= #canonical model
        val index=Array.array (top,~1) val ()=List.app (fn ((cp,_),i) => Array.update (index,cp,i)) (ListPair.zip (canonical,List.tabulate (length canonical,fn i => i)))
        (* A composition's first point need not itself be decomposable. *)
        val primary=let val result=ref [] in rangeEach 0 (top-1) (fn a => List.app (fn (b,cp) => result:=(a,b,cp):: !result) (Array.sub (#comp model,a)));
                sorted (fn ((a,b,_),(c,d,_)) => a<c orelse (a=c andalso b<d)) (!result) end
        fun mapping [] _ acc=List.rev acc | mapping ((cp,m)::rest) previous acc=
              mapping rest cp ((if length m>1 then List.nth (m,1) else 0)::hd m::(cp-previous)::acc)
        val qc=merge (List.mapPartial (fn (a,b,f) => if hd f="NFC_QC" then SOME (a,b,case List.nth (f,1) of "N" => 1 | "M" => 2 | _ => raise Failed "invalid NFC quick check") else NONE) (records (directory ^ "/DerivedNormalizationProps.txt")))
        val classes=List.filter (fn (_,_,v) => v<>0) (runs (fn c => Array.sub (#ccc model,c)) top)
        fun minimum xs=List.foldl Int.min (hd xs) (tl xs)
        val data=[header cfg true "The canonical decompositions, the combining classes and the quick\n   check of normalisation (lib/unicode/normalize.sml), UAX #15." ["UnicodeData.txt","CompositionExclusions.txt","DerivedNormalizationProps.txt"]] @
             beginModule cfg "UnicodeNormalizeData" @
             ["  (* no code point below the first of these has a canonical decomposition,\n     a combining class other than 0, an NFC_Quick_Check other than Yes, or\n     is the second of a primary composite: what ASCII and Latin-1 need of\n     no table *)",
              "  val firstDecomposed = 0x" ^ hx (#1 (hd canonical)),"  val firstCombining = 0x" ^ hx (#1 (hd classes)),"  val firstQuickCheck = 0x" ^ hx (#1 (hd qc)),"  val firstSecond = 0x" ^ hx (minimum (List.map #2 primary)),"",text (field "NUMBERS" cfg),
              "  (* decompositions, each written as three numbers: the distance of its\n     code point from the one before, the first code point it maps to,\n     and the second (0 where it maps to one); built as the triples code\n     point, first, second *)\n  fun decompositions (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, prev, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let val c = prev + Vector.sub (v, i)\n          in go (i + 3, c, Vector.sub (v, i + 2) :: Vector.sub (v, i + 1) :: c :: acc) end\n    in\n      go (0, 0, [])\n    end\n",
              numberTable "combiningClass" (deltaRanges classes) "Canonical_Combining_Class other than 0: lo, hi, class" "ranges","",
              numberTable "decomposition" (mapping canonical 0 []) "the canonical decomposition mappings, but Hangul's: code point,\n     first, second (0 for a singleton), in order of code point" "decompositions","",
              numberTable "composition" (List.map (fn (_,_,cp) => Array.sub (index,cp)) primary) "the primary composites, but Hangul's: the index in decomposition of\n     each mapping to two code points that composes again, in order of\n     first and second" "numbers","",
              numberTable "quickCheck" (deltaRanges qc) "NFC_Quick_Check: lo, hi, 1 for No, 2 for Maybe" "ranges","end",""]
        val summary="ccc " ^ Int.toString (length classes) ^ " ranges, decomposition " ^ Int.toString (length canonical) ^ ", composition " ^ Int.toString (length primary) ^ ", quick check " ^ Int.toString (length qc) ^ " ranges; NormalizationTest " ^ Int.toString checked ^ " lines checked"
    in (String.concatWith "\n" data,summary) end
  fun widths cfg directory =
    let val categories=records (directory ^ "/DerivedGeneralCategory.txt")
        val emoji=records (directory ^ "/emoji-data.txt")
        fun select names rows=List.mapPartial (fn (a,b,f) => if List.exists (fn name => name=hd f) names then SOME (a,b,0) else NONE) rows
        val zero=subtract (select ["Mn","Me","Cf"] categories) [(0xAD,0xAD)] @ [(0x1160,0x11FF,0),(0xD7B0,0xD7FF,0)]
        val control=select ["Cc"] categories
        val wide=subtract (merge (select ["W","F"] (records (directory ^ "/EastAsianWidth.txt")) @ select ["Emoji_Presentation"] emoji)) (List.map (fn (a,b,_) => (a,b)) (merge zero))
        val data=[header cfg false "The display widths of code points (lib/unicode/display_width.sml)." ["DerivedGeneralCategory.txt","EastAsianWidth.txt","emoji-data.txt"]] @ beginModule cfg "UnicodeWidthData" @
              [text (field "ONCE" cfg),vector "zero" (pairs (merge zero)) "nonspacing, enclosing and format marks; conjoining jamo","",vector "control" (pairs (merge control)) "the control characters, C0 and C1","",vector "wide" (pairs (merge wide)) "East Asian Wide and Fullwidth, and emoji presentation","end",""]
    in (String.concatWith "\n" data,[length (merge zero),length (merge control),length (merge wide)]) end
  fun graphemes cfg directory =
    let val gcb=List.map text (array (field "GCB" cfg)) val incb=List.map text (array (field "INCB" cfg))
        fun index names value=let fun loop [] _=raise Failed ("unknown Unicode property " ^ value) | loop (first::rest) i=if first=value then i else loop rest (i+1) in loop names 0 end
        val breaks=merge (List.map (fn (a,b,f) => (a,b,index gcb (hd f))) (records (directory ^ "/GraphemeBreakProperty.txt")))
        val pict=merge (List.mapPartial (fn (a,b,f) => if hd f="Extended_Pictographic" then SOME (a,b,0) else NONE) (records (directory ^ "/emoji-data.txt")))
        val conj=merge (List.mapPartial (fn (a,b,f) => if hd f="InCB" then SOME (a,b,index incb (List.nth (f,1))) else NONE) (records (directory ^ "/DerivedCoreProperties.txt")))
        fun labels names=ListPair.map (fn (name,i) => Int.toString i ^ " " ^ name) (names,List.tabulate (length names,fn i => i))
        val names=labels gcb
        val rows=List.tabulate (3,fn group => String.concatWith ", " (List.filter (fn s => s<>"") (ListPair.map (fn (label,i) => if i div 5=group then label else "") (names,List.tabulate (length names,fn i => i)))))
        val data=[header cfg false "The properties of grapheme clusters (lib/unicode/grapheme.sml)." ["GraphemeBreakProperty.txt","emoji-data.txt","DerivedCoreProperties.txt"]] @ beginModule cfg "UnicodeGraphemeData" @
             [text (field "ONCE" cfg),"  (* Grapheme_Cluster_Break, a value of each range:\n     " ^ String.concatWith "\n     " rows ^ " *)",vector "breakProperty" (triples breaks) "lo, hi, value","",vector "pictographic" (pairs pict) "Extended_Pictographic","", "  (* Indic_Conjunct_Break: " ^ String.concatWith ", " (labels incb) ^ " *)",vector "conjunct" (triples conj) "lo, hi, value","end",""]
    in (String.concatWith "\n" data,[length breaks,length pict,length conj]) end
  (* The general categories, the simple case mappings and the property
     White_Space of code points (lib/unicode/code_point.sml, D21 of
     docs/plans/language/haskell98.md, D26 of haskell2010.md). The
     categories come from DerivedGeneralCategory.txt, the mappings from
     UnicodeData.txt and White_Space from PropList.txt, and
     tests/lib/unicode/code_point.sml reads UnicodeData.txt's categories
     instead, so that two files of the UCD check each other. *)
  fun codePoints cfg directory =
    let val names=List.map text (array (field "CATEGORIES" cfg))
        fun index name=let fun loop [] _=raise Failed ("unknown Unicode general category " ^ name) | loop (x::xs) i=if x=name then i else loop xs (i+1) in loop names 0 end
        val unassigned=index "Cn"
        val ()=need (length names=30 andalso unassigned=29,"the general categories are 30, Cn the last")
        val category=Array.array (top,unassigned)
        val ()=List.app (fn (a,b,f) => rangeEach a b (fn c => Array.update (category,c,index (hd f)))) (records (directory ^ "/DerivedGeneralCategory.txt"))
        val ranges=List.filter (fn (_,_,v) => v<>unassigned) (runs (fn c => Array.sub (category,c)) top)
        val latin1=String.implode (List.tabulate (256,fn c => Char.chr (48+Array.sub (category,c))))
        (* fields 12 to 14 of UnicodeData.txt; an empty titlecase is the
           uppercase (UAX #44, 5.3), and a mapping to the code point itself
           is no mapping *)
        val upper=ref [] val lower=ref [] val title=ref []
        fun mapping s=if s="" then NONE else SOME (hex s)
        fun add c (r,SOME m)=if m<>c then r:=(c,m):: !r else () | add _ (_,NONE)=()
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f=14,"invalid UnicodeData.txt record at " ^ hx c)
                  val u=mapping (List.nth (f,11)) val l=mapping (List.nth (f,12))
                  val t=case mapping (List.nth (f,13)) of NONE => u | t => t
              in add c (upper,u);add c (lower,l);add c (title,t) end) (records (directory ^ "/UnicodeData.txt"))
        (* runs lo, hi, step, d of mappings c to c + d, the code points
           step apart, step 1 or 2 *)
        fun caseRuns pairs =
          let fun loop [] acc=List.rev acc
                | loop ((c,m)::rest) []=loop rest [(c,c,1,m-c)]
                | loop ((c,m)::rest) ((lo,hi,step,d)::acc)=
                    if m-c=d andalso (c-hi=step orelse (lo=hi andalso c-hi=2)) then loop rest ((lo,c,c-hi,d)::acc)
                    else loop rest ((c,c,1,m-c)::(lo,hi,step,d)::acc)
          in loop (sorted (fn ((a,_),(b,_)) => a<b) pairs) [] end
        fun zigzag d=if d>=0 then 2*d else ~2*d-1
        fun encode rows =
          let fun loop [] _ acc=List.rev acc | loop ((lo,hi,step,d)::rest) next acc=
                   (need (lo>=next andalso hi>=lo,"overlapping Unicode case runs");loop rest (hi+1) (zigzag d::step::(hi-lo)::(lo-next)::acc))
          in loop rows 0 [] end
        val (ups,lows,titles)=(caseRuns (!upper),caseRuns (!lower),caseRuns (!title))
        val white=merge (List.mapPartial (fn (a,b,f) => if hd f="White_Space" then SOME (a,b,0) else NONE) (records (directory ^ "/PropList.txt")))
        (* ranges, each written as the distance of its first code point
           from the end of the one before and its length less one *)
        fun encodeSpans rows=let fun loop [] _ acc=List.rev acc | loop ((lo,hi,_)::rest) next acc=loop rest (hi+1) ((hi-lo)::(lo-next)::acc) in loop rows 0 [] end
        val labels=ListPair.map (fn (name,i) => Int.toString i ^ " " ^ name) (names,List.tabulate (length names,fn i => i))
        val rows=List.tabulate (3,fn group => String.concatWith ", " (List.take (List.drop (labels,10*group),10)))
        val runsDecoder="  (* runs of case mappings, each written as four numbers: the distance of\n     its first code point from the end of the run before it, the distance\n     to its last, the step between its code points (1 or 2), and the\n     distance d of each code point's mapping from it, written as 2 d, or\n     as ~2 d - 1 where d is below 0; built as the quadruples lo, hi, step,\n     d *)\n  fun runs (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun distance e = if e mod 2 = 0 then e div 2 else ~ ((e + 1) div 2)\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 4, hi + 1, distance (Vector.sub (v, i + 3)) :: Vector.sub (v, i + 2) :: hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n"
        val data=[headerBy "bin/rune-generate unicode" cfg true "The general categories, the simple case mappings and the property\n   White_Space of code points (lib/unicode/code_point.sml)." ["DerivedGeneralCategory.txt","UnicodeData.txt","PropList.txt"]] @ beginModule cfg "UnicodeCodePointData" @
             [text (field "NUMBERS" cfg),runsDecoder,
              "  (* ranges of code points, each written as two numbers: the distance of\n     its first code point from the end of the range before it, and its\n     length less one; built as the pairs lo, hi *)\n  fun spans (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 2, hi + 1, hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n",
              "  (* General_Category, a value of each code point:\n     " ^ String.concatWith ",\n     " rows ^ " *)","",
              stringTable "latin1" latin1 "the value of each code point below 0x100, as the character \"0\" plus\n     the value","",
              numberTable "category" (deltaRanges ranges) "the values other than Cn's: lo, hi, value" "ranges","",
              numberTable "upper" (encode ups) "Simple_Uppercase_Mapping where it is not the code point itself" "runs","",
              numberTable "lower" (encode lows) "Simple_Lowercase_Mapping where it is not the code point itself" "runs","",
              numberTable "title" (encode titles) "Simple_Titlecase_Mapping where it is not the code point itself" "runs","",
              numberTable "whiteSpace" (encodeSpans white) "White_Space: lo, hi" "spans","end",""]
        fun count r=Int.toString (length (!r))
        val summary="general category " ^ Int.toString (length ranges) ^ " ranges; simple case mappings: upper " ^ count upper ^ " in " ^ Int.toString (length ups) ^ " runs, lower " ^ count lower ^ " in " ^ Int.toString (length lows) ^ " runs, title " ^ count title ^ " in " ^ Int.toString (length titles) ^ " runs; White_Space " ^ Int.toString (length white) ^ " ranges"
    in (String.concatWith "\n" data,summary) end
  fun caseFold cfg directory =
    let val simpleUpper=Array.tabulate (top,fn i => i)
        val simpleLower=Array.tabulate (top,fn i => i)
        val simpleTitle=Array.tabulate (top,fn i => i)
        fun mapping s=if s="" then NONE else SOME (hex s)
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f=14,"invalid UnicodeData.txt record at " ^ hx c)
                  val u=case mapping (List.nth (f,11)) of NONE => c | SOME m => m
                  val l=case mapping (List.nth (f,12)) of NONE => c | SOME m => m
                  val t=case mapping (List.nth (f,13)) of NONE => u | SOME m => m
              in Array.update (simpleUpper,c,u);Array.update (simpleLower,c,l);Array.update (simpleTitle,c,t) end) (records (directory ^ "/UnicodeData.txt"))
        val simpleFold=ref [] val fullFold=ref []
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f>=2,"invalid CaseFolding.txt record at " ^ hx c)
                  val status=hd f
                  val targets=List.map hex (String.tokens Char.isSpace (List.nth (f,1)))
              in case status of
                   "T" => ()
                 | "C" => (need (length targets=1,"invalid CaseFolding C record at " ^ hx c);
                           need (c>=0x80 orelse (c>=0x41 andalso c<=0x5A andalso hd targets=c+32),"unexpected ASCII CaseFolding at " ^ hx c);
                           simpleFold:=(c,hd targets):: !simpleFold)
                 | "S" => (need (length targets=1 andalso c>=0x80,"invalid CaseFolding S record at " ^ hx c);
                           simpleFold:=(c,hd targets):: !simpleFold)
                 | "F" => (need ((length targets=2 orelse length targets=3) andalso c>=0x80,"invalid CaseFolding F record at " ^ hx c);
                           fullFold:=(c,targets):: !fullFold)
                 | _ => raise Failed ("unknown CaseFolding status " ^ status ^ " at " ^ hx c) end)
              (records (directory ^ "/CaseFolding.txt"))
        val spLower=ref [] val spTitle=ref [] val spUpper=ref []
        val ()=List.app (fn (c,c',f) =>
              let val ()=need (c=c' andalso length f>=4,"invalid SpecialCasing.txt record at " ^ hx c)
                  val lo=List.map hex (String.tokens Char.isSpace (List.nth (f,0)))
                  val ti=List.map hex (String.tokens Char.isSpace (List.nth (f,1)))
                  val up=List.map hex (String.tokens Char.isSpace (List.nth (f,2)))
                  val cond=List.nth (f,3)
                  fun checkLen xs=need (length xs>=1 andalso length xs<=3 andalso List.all (fn x => x>0) xs,"invalid SpecialCasing target at " ^ hx c)
              in if cond="" then
                   (need (c>=0x80,"unexpected ASCII SpecialCasing at " ^ hx c);
                    checkLen lo;checkLen ti;checkLen up;
                    if lo<>[Array.sub (simpleLower,c)] then spLower:=(c,lo):: !spLower else ();
                    if ti<>[Array.sub (simpleTitle,c)] then spTitle:=(c,ti):: !spTitle else ();
                    if up<>[Array.sub (simpleUpper,c)] then spUpper:=(c,up):: !spUpper else ())
                 else if String.isPrefix "lt" cond orelse String.isPrefix "tr" cond orelse String.isPrefix "az" cond then ()
                 else need (c=0x03A3 andalso cond="Final_Sigma" andalso lo=[0x03C2],"unsupported language-insensitive SpecialCasing condition at " ^ hx c) end)
              (records (directory ^ "/SpecialCasing.txt"))
        val cased=Word8Array.array (top,0w0)
        val caseIgnorable=Word8Array.array (top,0w0)
        val ()=List.app (fn (lo,hi,f) =>
              case hd f of
                "Cased" => rangeEach lo hi (fn c => Word8Array.update (cased,c,0w1))
              | "Case_Ignorable" => rangeEach lo hi (fn c => Word8Array.update (caseIgnorable,c,0w1))
              | _ => ()) (records (directory ^ "/DerivedCoreProperties.txt"))
        val ()=rangeEach 0 0x7F (fn c =>
              let val wantCased=(c>=0x41 andalso c<=0x5A) orelse (c>=0x61 andalso c<=0x7A)
                  val wantCI=c=0x27 orelse c=0x2E orelse c=0x3A orelse c=0x5E orelse c=0x60
              in need ((Word8Array.sub (cased,c)<>0w0)=wantCased,"unexpected ASCII Cased at " ^ hx c);
                 need ((Word8Array.sub (caseIgnorable,c)<>0w0)=wantCI,"unexpected ASCII Case_Ignorable at " ^ hx c) end)
        val casedRanges=spans (fn c => Word8Array.sub (cased,c)<>0w0)
        val ciRanges=spans (fn c => Word8Array.sub (caseIgnorable,c)<>0w0)
        fun caseRuns pairs =
          let fun loop [] acc=List.rev acc
                | loop ((c,m)::rest) []=loop rest [(c,c,1,m-c)]
                | loop ((c,m)::rest) ((lo,hi,step,d)::acc)=
                    if m-c=d andalso (c-hi=step orelse (lo=hi andalso c-hi=2)) then loop rest ((lo,c,c-hi,d)::acc)
                    else loop rest ((c,c,1,m-c)::(lo,hi,step,d)::acc)
          in loop (sorted (fn ((a,_),(b,_)) => a<b) pairs) [] end
        fun zigzag d=if d>=0 then 2*d else ~2*d-1
        fun encodeRuns rows =
          let fun loop [] _ acc=List.rev acc | loop ((lo,hi,step,d)::rest) next acc=
                   (need (lo>=next andalso hi>=lo,"overlapping Unicode case folding runs");loop rest (hi+1) (zigzag d::step::(hi-lo)::(lo-next)::acc))
          in loop rows 0 [] end
        fun deltaPairs rows =
          let fun loop [] _ acc=List.rev acc | loop ((lo,hi,_)::rest) next acc=
                   (need (lo>=next andalso hi>=lo,"overlapping Unicode property ranges");loop rest (hi+1) ((hi-lo)::(lo-next)::acc))
          in loop rows 0 [] end
        fun encodeMappings rows =
          let fun loop [] _ acc=List.rev acc
                | loop ((cp,ms)::rest) prev acc=
                    let val ()=need (cp>prev,"duplicate or unsorted SpecialCasing/CaseFolding key at " ^ hx cp)
                        val c1=List.nth (ms,0)
                        val c2=if length ms>=2 then List.nth (ms,1) else 0
                        val c3=if length ms>=3 then List.nth (ms,2) else 0
                    in loop rest cp (c3::c2::c1::(cp-prev)::acc) end
          in loop (sorted (fn ((a,_),(b,_)) => a<b) rows) 0 [] end
        val sfRuns=caseRuns (!simpleFold)
        val runsDecoder="  (* runs of simple case foldings, each written as four numbers: the\n     distance of its first code point from the end of the run before it,\n     the distance to its last, the step between its code points (1 or 2),\n     and the distance d of each code point's mapping from it, written as\n     2 d, or as ~2 d - 1 where d is below 0; built as the quadruples lo,\n     hi, step, d *)\n  fun runs (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun distance e = if e mod 2 = 0 then e div 2 else ~ ((e + 1) div 2)\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 4, hi + 1, distance (Vector.sub (v, i + 3)) :: Vector.sub (v, i + 2) :: hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n"
        val pairsDecoder="  (* pairs, each written as two numbers: the distance of its first code\n     point from the end of the range before it, and its length less one;\n     built as the pairs lo, hi *)\n  fun pairs (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, next, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let\n            val lo = next + Vector.sub (v, i)\n            val hi = lo + Vector.sub (v, i + 1)\n          in\n            go (i + 2, hi + 1, hi :: lo :: acc)\n          end\n    in\n      go (0, 0, [])\n    end\n"
        val mappingsDecoder="  (* multi-code-point case mappings, each written as four numbers: the\n     distance of its code point from the one before, and up to three\n     mapped code points (0 where unused); built as quadruples code point,\n     c1, c2, c3 *)\n  fun mappings (s : string) () : int vector =\n    let\n      val v = numbers s ()\n      fun go (i, prev, acc) =\n        if i >= Vector.length v then Vector.fromList (rev acc)\n        else\n          let val c = prev + Vector.sub (v, i)\n          in go (i + 4, c, Vector.sub (v, i + 3) :: Vector.sub (v, i + 2) :: Vector.sub (v, i + 1) :: c :: acc) end\n    in\n      go (0, 0, [])\n    end\n"
        val data=[headerBy "bin/rune-generate unicode" cfg true "Full case folding (C+S+F), unconditional special casing, and the\n   Cased and Case_Ignorable properties (lib/unicode/case_fold.sml)." ["CaseFolding.txt","SpecialCasing.txt","DerivedCoreProperties.txt","UnicodeData.txt"]] @ beginModule cfg "UnicodeCaseFoldData" @
             [text (field "NUMBERS" cfg),runsDecoder,pairsDecoder,mappingsDecoder,
              numberTable "simpleFold" (encodeRuns sfRuns) "CaseFolding.txt statuses C and S: lo, hi, step, d" "runs","",
              numberTable "fullFold" (encodeMappings (!fullFold)) "CaseFolding.txt status F: code point, c1, c2, c3" "mappings","",
              numberTable "specialLower" (encodeMappings (!spLower)) "unconditional SpecialCasing.txt lowercase mappings differing from UnicodeData.txt" "mappings","",
              numberTable "specialTitle" (encodeMappings (!spTitle)) "unconditional SpecialCasing.txt titlecase mappings differing from UnicodeData.txt" "mappings","",
              numberTable "specialUpper" (encodeMappings (!spUpper)) "unconditional SpecialCasing.txt uppercase mappings differing from UnicodeData.txt" "mappings","",
              numberTable "cased" (deltaPairs casedRanges) "Cased property ranges: lo, hi" "pairs","",
              numberTable "caseIgnorable" (deltaPairs ciRanges) "Case_Ignorable property ranges: lo, hi" "pairs","end",""]
        val summary="case folding: simple " ^ Int.toString (length (!simpleFold)) ^ " in " ^ Int.toString (length sfRuns) ^ " runs, full " ^ Int.toString (length (!fullFold)) ^ "; special casing: lower " ^ Int.toString (length (!spLower)) ^ ", title " ^ Int.toString (length (!spTitle)) ^ ", upper " ^ Int.toString (length (!spUpper)) ^ "; Cased " ^ Int.toString (length casedRanges) ^ " ranges, Case_Ignorable " ^ Int.toString (length ciRanges) ^ " ranges"
    in (String.concatWith "\n" data,summary) end
end
