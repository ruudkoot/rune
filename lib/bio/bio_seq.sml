(* Immutable biological sequences, IUPAC DNA/RNA/Protein alphabets, 2-bit/4-bit
   encodings, Phred qualities, all NCBI genetic code tables, ORFs, k-mers,
   ntHash, minimizers, and open syncmers. *)

(* Implements: BIO_SEQ *)
structure BioSeq :> BIO_SEQ =
struct
  datatype alphabet =
      Dna
    | Rna
    | Protein
    | Custom

  datatype qual_encoding =
      Phred33
    | Phred64
    | Solexa64

  type seq = {
    alpha : alphabet,
    data : Word8Vector.vector
  }

  type dna2bit = {
    len : int,
    bytes : Word8Vector.vector
  }

  type qual = Word8Vector.vector

  type genetic_code = {
    id : int,
    name : string,
    aa : string,
    stops : string,
    starts : string
  }

  type orf = {
    frame : int,
    span : BioCoord.span,
    strand : BioCoord.strand,
    protein : seq,
    hasStop : bool
  }

  type kmer_hit = {
    pos : int,
    hash : Word64.word,
    code : Word64.word,
    isReverse : bool
  }

  type composition = {
    length : int,
    counts : (char * int) list,
    gcContent : real,
    nFraction : real,
    cpgObservedExpected : real
  }

  fun alphaError (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.Alphabet,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun argError (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.InvalidArgument,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun fmtError (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.Format,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  (* ---- Alphabet validation ---- *)

  fun isDnaUpper #"A" = true | isDnaUpper #"C" = true | isDnaUpper #"G" = true
    | isDnaUpper #"T" = true | isDnaUpper #"R" = true | isDnaUpper #"Y" = true
    | isDnaUpper #"S" = true | isDnaUpper #"W" = true | isDnaUpper #"K" = true
    | isDnaUpper #"M" = true | isDnaUpper #"B" = true | isDnaUpper #"D" = true
    | isDnaUpper #"H" = true | isDnaUpper #"V" = true | isDnaUpper #"N" = true
    | isDnaUpper #"-" = true | isDnaUpper #"." = true | isDnaUpper _ = false

  fun isRnaUpper #"A" = true | isRnaUpper #"C" = true | isRnaUpper #"G" = true
    | isRnaUpper #"U" = true | isRnaUpper #"R" = true | isRnaUpper #"Y" = true
    | isRnaUpper #"S" = true | isRnaUpper #"W" = true | isRnaUpper #"K" = true
    | isRnaUpper #"M" = true | isRnaUpper #"B" = true | isRnaUpper #"D" = true
    | isRnaUpper #"H" = true | isRnaUpper #"V" = true | isRnaUpper #"N" = true
    | isRnaUpper #"-" = true | isRnaUpper #"." = true | isRnaUpper _ = false

  fun isProtUpper #"A" = true | isProtUpper #"C" = true | isProtUpper #"D" = true
    | isProtUpper #"E" = true | isProtUpper #"F" = true | isProtUpper #"G" = true
    | isProtUpper #"H" = true | isProtUpper #"I" = true | isProtUpper #"K" = true
    | isProtUpper #"L" = true | isProtUpper #"M" = true | isProtUpper #"N" = true
    | isProtUpper #"P" = true | isProtUpper #"Q" = true | isProtUpper #"R" = true
    | isProtUpper #"S" = true | isProtUpper #"T" = true | isProtUpper #"V" = true
    | isProtUpper #"W" = true | isProtUpper #"Y" = true | isProtUpper #"B" = true
    | isProtUpper #"Z" = true | isProtUpper #"J" = true | isProtUpper #"U" = true
    | isProtUpper #"O" = true | isProtUpper #"X" = true | isProtUpper #"*" = true
    | isProtUpper #"-" = true | isProtUpper #"." = true | isProtUpper _ = false

  fun alphaName Dna = "Dna"
    | alphaName Rna = "Rna"
    | alphaName Protein = "Protein"
    | alphaName Custom = "Custom"

  fun normalizeByte (alpha : alphabet, b : Word8.word, idx : int) : Word8.word =
    let
      val c = Byte.byteToChar b
    in
      case alpha of
        Custom =>
          let val code = Char.ord c in
            if code >= 32 andalso code <= 126 then b
            else alphaError ("INVALID_CUSTOM_BYTE", "non-printable byte at index " ^ Int.toString idx)
          end
      | _ =>
          let
            val uc = Ascii.toUpperChar c
            val ok =
              case alpha of
                Dna => isDnaUpper uc
              | Rna => isRnaUpper uc
              | Protein => isProtUpper uc
              | Custom => true
          in
            if ok then Byte.charToByte uc
            else alphaError ("INVALID_SYMBOL", "invalid " ^ alphaName alpha ^ " symbol '" ^ Char.toString c ^ "' at index " ^ Int.toString idx)
          end
    end

  fun fromBytes (alpha : alphabet) (bv : Word8Vector.vector) : seq =
    let
      val n = Word8Vector.length bv
      val data = Word8Vector.tabulate (n, fn i => normalizeByte (alpha, Word8Vector.sub (bv, i), i))
    in
      {alpha = alpha, data = data}
    end

  fun fromString (alpha : alphabet) (s : string) : seq =
    fromBytes alpha (Byte.stringToBytes s)

  fun fromStringLenient (alpha : alphabet) (s : string) : seq =
    let
      val n = String.size s
      val buf = ByteBuf.new n
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i) in
            if Ascii.isSpace c then loop (i + 1)
            else
              let
                val b = normalizeByte (alpha, Byte.charToByte c, i)
              in
                ByteBuf.pushByte (buf, b);
                loop (i + 1)
              end
          end
      val () = loop 0
    in
      {alpha = alpha, data = ByteBuf.toVector buf}
    end

  fun alphabetOf (s : seq) : alphabet = #alpha s
  fun length (s : seq) : int = Word8Vector.length (#data s)
  fun sub (s : seq, i : int) : char = Byte.byteToChar (Word8Vector.sub (#data s, i))

  fun slice (s : seq, start : int, len : int) : seq =
    let
      val sl = Word8VectorSlice.slice (#data s, start, SOME len)
    in
      {alpha = #alpha s, data = Word8VectorSlice.vector sl}
    end

  fun concat (alpha : alphabet, seqs : seq list) : seq =
    let
      fun check (s : seq) =
        if #alpha s = alpha then #data s
        else alphaError ("ALPHABET_MISMATCH", "cannot concatenate " ^ alphaName (#alpha s) ^ " into " ^ alphaName alpha)
    in
      {alpha = alpha, data = Word8Vector.concat (List.map check seqs)}
    end

  fun toString (s : seq) : string = Byte.bytesToString (#data s)
  fun toBytes (s : seq) : Word8Vector.vector = #data s

  (* ---- IUPAC, Complement, Transcription ---- *)

  fun iupacMask (c : char) : int =
    case Ascii.toUpperChar c of
      #"A" => 1 | #"C" => 2 | #"G" => 4 | #"T" => 8 | #"U" => 8
    | #"R" => 5 | #"Y" => 10 | #"S" => 6 | #"W" => 9 | #"K" => 12 | #"M" => 3
    | #"B" => 14 | #"D" => 13 | #"H" => 11 | #"V" => 7 | #"N" => 15
    | _ => 0

  fun iupacMatches (a : char, b : char) : bool =
    Word.andb (Word.fromInt (iupacMask a), Word.fromInt (iupacMask b)) <> 0w0

  fun compByte (isRna : bool) (b : Word8.word) : Word8.word =
    let
      val c = Byte.byteToChar b
      val tChar = if isRna then #"U" else #"T"
      val out =
        case c of
          #"A" => tChar
        | #"T" => #"A"
        | #"U" => #"A"
        | #"C" => #"G"
        | #"G" => #"C"
        | #"R" => #"Y"
        | #"Y" => #"R"
        | #"S" => #"S"
        | #"W" => #"W"
        | #"K" => #"M"
        | #"M" => #"K"
        | #"B" => #"V"
        | #"V" => #"B"
        | #"D" => #"H"
        | #"H" => #"D"
        | #"N" => #"N"
        | #"-" => #"-"
        | #"." => #"."
        | _ => c
    in
      Byte.charToByte out
    end

  fun checkNuc (opName : string, alpha : alphabet) : bool =
    case alpha of
      Dna => false
    | Rna => true
    | _ => alphaError ("NOT_NUCLEOTIDE", opName ^ " requires Dna or Rna sequence, got " ^ alphaName alpha)

  fun complement (s : seq) : seq =
    let
      val isRna = checkNuc ("complement", #alpha s)
      val d = #data s
      val n = Word8Vector.length d
    in
      {alpha = #alpha s, data = Word8Vector.tabulate (n, fn i => compByte isRna (Word8Vector.sub (d, i)))}
    end

  fun reverseComplement (s : seq) : seq =
    let
      val isRna = checkNuc ("reverseComplement", #alpha s)
      val d = #data s
      val n = Word8Vector.length d
    in
      {alpha = #alpha s, data = Word8Vector.tabulate (n, fn i => compByte isRna (Word8Vector.sub (d, n - 1 - i)))}
    end

  fun transcribe (s : seq) : seq =
    if #alpha s <> Dna then
      alphaError ("NOT_DNA", "transcribe requires Dna sequence, got " ^ alphaName (#alpha s))
    else
      let
        val d = #data s
        val n = Word8Vector.length d
        val uByte = Byte.charToByte #"U"
        val tByte = Byte.charToByte #"T"
      in
        {alpha = Rna, data = Word8Vector.tabulate (n, fn i =>
          let val b = Word8Vector.sub (d, i)
          in if b = tByte then uByte else b end)}
      end

  fun backTranscribe (s : seq) : seq =
    if #alpha s <> Rna then
      alphaError ("NOT_RNA", "backTranscribe requires Rna sequence, got " ^ alphaName (#alpha s))
    else
      let
        val d = #data s
        val n = Word8Vector.length d
        val uByte = Byte.charToByte #"U"
        val tByte = Byte.charToByte #"T"
      in
        {alpha = Dna, data = Word8Vector.tabulate (n, fn i =>
          let val b = Word8Vector.sub (d, i)
          in if b = uByte then tByte else b end)}
      end

  (* ---- All 33 NCBI Genetic Code Tables ---- *)
  (* Order of 64 codons: Base1 in TCAG, Base2 in TCAG, Base3 in TCAG. *)

  val ncbiTables : genetic_code list = [
    {id = 1, name = "Standard",
     aa     = "FFLLSSSSYY**CC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**--*-------------------------------------------------",
     starts = "---M---------------M---------------M----------------------------"},
    {id = 2, name = "Vertebrate Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWLLLLPPPPHHQQRRRRIIMMTTTTNNKKSS**VVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------**----------------",
     starts = "--------------------------------MMMM---------------M------------"},
    {id = 3, name = "Yeast Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWTTTTPPPPHHQQRRRRIIMMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "----------------------------------MM---------------M------------"},
    {id = 4, name = "Mold Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "--MM---------------M------------MMMM---------------M------------"},
    {id = 5, name = "Invertebrate Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWLLLLPPPPHHQQRRRRIIMMTTTTNNKKSSSSVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "---M----------------------------MMMM---------------M------------"},
    {id = 6, name = "Ciliate Nuclear",
     aa     = "FFLLSSSSYYQQCC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "--------------*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 9, name = "Echinoderm Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWLLLLPPPPHHQQRRRRIIIMTTTTNNNKSSSSVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "-----------------------------------M---------------M------------"},
    {id = 10, name = "Euplotid Nuclear",
     aa     = "FFLLSSSSYY**CCCWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 11, name = "Bacterial",
     aa     = "FFLLSSSSYY**CC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**--*-------------------------------------------------",
     starts = "---M---------------M------------MMMM---------------M------------"},
    {id = 12, name = "Alternative Yeast Nuclear",
     aa     = "FFLLSSSSYY**CC*WLLLSPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**--*-------------------------------------------------",
     starts = "-------------------M---------------M----------------------------"},
    {id = 13, name = "Ascidian Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWLLLLPPPPHHQQRRRRIIMMTTTTNNKKSSGGVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "---M------------------------------MM---------------M------------"},
    {id = 14, name = "Alternative Flatworm Mitochondrial",
     aa     = "FFLLSSSSYYY*CCWWLLLLPPPPHHQQRRRRIIIMTTTTNNNKSSSSVVVVAAAADDEEGGGG",
     stops  = "-----------*----------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 15, name = "Blepharisma Macronuclear",
     aa     = "FFLLSSSSYY*QCC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------*---*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 16, name = "Chlorophycean Mitochondrial",
     aa     = "FFLLSSSSYY*LCC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------*---*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 21, name = "Trematode Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWLLLLPPPPHHQQRRRRIIMMTTTTNNNKSSSSVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "-----------------------------------M---------------M------------"},
    {id = 22, name = "Scenedesmus obliquus Mitochondrial",
     aa     = "FFLLSS*SYY*LCC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "------*---*---*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 23, name = "Thraustochytrium Mitochondrial",
     aa     = "FF*LSSSSYY**CC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "--*-------**--*-------------------------------------------------",
     starts = "--------------------------------M--M---------------M------------"},
    {id = 24, name = "Pterobranchia Mitochondrial",
     aa     = "FFLLSSSSYY**CCWWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSSKVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "---M---------------M---------------M---------------M------------"},
    {id = 25, name = "Candidate Division SR1",
     aa     = "FFLLSSSSYY**CCGWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "---M-------------------------------M---------------M------------"},
    {id = 26, name = "Pachysolen tannophilus Nuclear",
     aa     = "FFLLSSSSYY**CC*WLLLAPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**--*-------------------------------------------------",
     starts = "-------------------M---------------M----------------------------"},
    {id = 27, name = "Karyorelict Nuclear",
     aa     = "FFLLSSSSYYQQCCWWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "--------------*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 28, name = "Condylostoma Nuclear",
     aa     = "FFLLSSSSYYQQCCWWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**--*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 29, name = "Mesodinium Nuclear",
     aa     = "FFLLSSSSYYYYCC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "--------------*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 30, name = "Peritrich Nuclear",
     aa     = "FFLLSSSSYYEECC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "--------------*-------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 31, name = "Blastocrithidia Nuclear",
     aa     = "FFLLSSSSYYEECCWWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------**----------------------------------------------------",
     starts = "-----------------------------------M----------------------------"},
    {id = 32, name = "Balanophoraceae Plastid",
     aa     = "FFLLSSSSYY*WCC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG",
     stops  = "----------*---*-------------------------------------------------",
     starts = "---M---------------M------------MMMM---------------M------------"},
    {id = 33, name = "Cephalodiscidae Mitochondrial",
     aa     = "FFLLSSSSYYY*CCWWLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSSKVVVVAAAADDEEGGGG",
     stops  = "-----------*----------------------------------------------------",
     starts = "---M---------------M---------------M---------------M------------"}
  ]

  fun geneticCode (id : int) : genetic_code =
    case List.find (fn t => #id t = id) ncbiTables of
      SOME t => t
    | NONE => argError ("UNKNOWN_GENETIC_CODE", "unknown NCBI genetic code ID " ^ Int.toString id)

  val standardCode : genetic_code = geneticCode 1

  fun geneticCodeInfo (gc : genetic_code) : {id : int, name : string} =
    {id = #id gc, name = #name gc}

  (* TCAG base index: T/U=0, C=1, A=2, G=3 *)
  fun tcagIdx (b : Word8.word) : int =
    case Byte.byteToChar b of
      #"T" => 0 | #"U" => 0
    | #"C" => 1
    | #"A" => 2
    | #"G" => 3
    | _ => ~1

  fun tcagMaskBits (b : Word8.word) : int =
    case Byte.byteToChar b of
      #"T" => 1 | #"U" => 1
    | #"C" => 2
    | #"A" => 4
    | #"G" => 8
    | #"Y" => 3 | #"W" => 5 | #"K" => 9 | #"M" => 6 | #"S" => 10 | #"R" => 12
    | #"B" => 11 | #"D" => 13 | #"H" => 7 | #"V" => 14 | #"N" => 15
    | _ => 0

  fun translateCodon (gc : genetic_code, b0 : Word8.word, b1 : Word8.word, b2 : Word8.word) : char * bool * bool =
    let
      val i0 = tcagIdx b0
      val i1 = tcagIdx b1
      val i2 = tcagIdx b2
    in
      if i0 >= 0 andalso i1 >= 0 andalso i2 >= 0 then
        let
          val idx = i0 * 16 + i1 * 4 + i2
          val aaChar = String.sub (#aa gc, idx)
          val isStop = (String.sub (#stops gc, idx) = #"*")
          val isStart = (String.sub (#starts gc, idx) = #"M")
        in
          (aaChar, isStop, isStart)
        end
      else
        let
          val m0 = tcagMaskBits b0
          val m1 = tcagMaskBits b1
          val m2 = tcagMaskBits b2
        in
          if m0 = 0 orelse m1 = 0 orelse m2 = 0 then (#"X", false, false)
          else
            let
              val commonAa = ref NONE
              val allStop = ref true
              val allStart = ref true
              val mixed = ref false
              fun hasBit (m, k) = Word.andb (Word.fromInt m, Word.<< (0w1, Word.fromInt k)) <> 0w0
              fun loop0 k0 =
                if k0 >= 4 orelse (!mixed andalso not (!allStop) andalso not (!allStart)) then ()
                else if not (hasBit (m0, k0)) then loop0 (k0 + 1)
                else
                  let
                    fun loop1 k1 =
                      if k1 >= 4 orelse (!mixed andalso not (!allStop) andalso not (!allStart)) then ()
                      else if not (hasBit (m1, k1)) then loop1 (k1 + 1)
                      else
                        let
                          fun loop2 k2 =
                            if k2 >= 4 orelse (!mixed andalso not (!allStop) andalso not (!allStart)) then ()
                            else if not (hasBit (m2, k2)) then loop2 (k2 + 1)
                            else
                              let
                                val idx = k0 * 16 + k1 * 4 + k2
                                val c = String.sub (#aa gc, idx)
                                val st = (String.sub (#stops gc, idx) = #"*")
                                val sr = (String.sub (#starts gc, idx) = #"M")
                              in
                                if not st then allStop := false else ();
                                if not sr then allStart := false else ();
                                case !commonAa of
                                  NONE => commonAa := SOME c
                                | SOME prev => if prev <> c then mixed := true else ();
                                loop2 (k2 + 1)
                              end
                        in
                          loop2 0;
                          loop1 (k1 + 1)
                        end
                  in
                    loop1 0;
                    loop0 (k0 + 1)
                  end
              val () = loop0 0
              val resChar =
                if !mixed then #"X"
                else case !commonAa of SOME c => c | NONE => #"X"
            in
              (resChar, !allStop, !allStart)
            end
        end
    end

  fun translate {code : genetic_code, toStop : bool, cds : bool} (s : seq) : seq =
    let
      val _ = checkNuc ("translate", #alpha s)
      val d = #data s
      val n = Word8Vector.length d
    in
      if cds then
        if n = 0 orelse n mod 3 <> 0 then
          fmtError ("INVALID_CDS_LENGTH", "CDS length must be a positive multiple of 3, got " ^ Int.toString n)
        else
          let
            val numCodons = n div 3
            val buf = ByteBuf.new numCodons
            fun go i =
              if i >= numCodons then ()
              else
                let
                  val off = i * 3
                  val (aaChar, isStop, isStart) =
                    translateCodon (code, Word8Vector.sub (d, off), Word8Vector.sub (d, off + 1), Word8Vector.sub (d, off + 2))
                in
                  if i = 0 then
                    if not isStart then
                      fmtError ("INVALID_START_CODON", "first codon is not a start codon in genetic code " ^ Int.toString (#id code))
                    else if i = numCodons - 1 then
                      fmtError ("MISSING_STOP_CODON", "CDS has only one codon and lacks a stop codon")
                    else
                      (ByteBuf.pushByte (buf, Byte.charToByte #"M"); go (i + 1))
                  else if i = numCodons - 1 then
                    if not isStop then
                      fmtError ("MISSING_STOP_CODON", "final codon is not a stop codon in genetic code " ^ Int.toString (#id code))
                    else ()
                  else if aaChar = #"*" then
                    fmtError ("INTERNAL_STOP_CODON", "in-frame stop codon at codon index " ^ Int.toString i)
                  else
                    (ByteBuf.pushByte (buf, Byte.charToByte aaChar); go (i + 1))
                end
            val () = go 0
          in
            {alpha = Protein, data = ByteBuf.toVector buf}
          end
      else
        let
          val numCodons = n div 3
          val buf = ByteBuf.new numCodons
          fun go i =
            if i >= numCodons then ()
            else
              let
                val off = i * 3
                val (aaChar, isStop, _) =
                  translateCodon (code, Word8Vector.sub (d, off), Word8Vector.sub (d, off + 1), Word8Vector.sub (d, off + 2))
              in
                if toStop andalso isStop then ()
                else (ByteBuf.pushByte (buf, Byte.charToByte aaChar); go (i + 1))
              end
          val () = go 0
        in
          {alpha = Protein, data = ByteBuf.toVector buf}
        end
    end

  fun findOrfs {code : genetic_code, minAminoAcids : int, bothStrands : bool, requireStart : bool} (s : seq) : orf list =
    let
      val _ = checkNuc ("findOrfs", #alpha s)
      val minAa = Int.max (0, minAminoAcids)
      val n = length s
      val results = DynArray.new (16, {
        frame = 1,
        span = BioCoord.pointZero (Int64.fromInt 0),
        strand = BioCoord.Plus,
        protein = {alpha = Protein, data = Word8Vector.fromList []},
        hasStop = false
      })

      fun scanStrand (seqData : Word8Vector.vector, strand : BioCoord.strand) : unit =
        let
          val isRev = (strand = BioCoord.Minus)
          fun scanFrame (fOff : int) : unit =
            let
              val frameNum = if isRev then ~(fOff + 1) else (fOff + 1)
              val buf = ByteBuf.new 64
              fun emitOrf (startOff : int, stopOff : int, hasStop : bool) : unit =
                let
                  val aaLen = ByteBuf.length buf
                in
                  if aaLen >= minAa andalso aaLen > 0 then
                    let
                      val (gStart, gStop) =
                        if isRev then (n - stopOff, n - startOff)
                        else (startOff, stopOff)
                      val sp = BioCoord.fromZeroHalfOpen {start = Int64.fromInt gStart, stop = Int64.fromInt gStop}
                      val prot = {alpha = Protein, data = ByteBuf.toVector buf}
                    in
                      DynArray.push (results, {
                        frame = frameNum,
                        span = sp,
                        strand = strand,
                        protein = prot,
                        hasStop = hasStop
                      })
                    end
                  else ()
                end

              fun scan (pos : int, inOrf : bool, orfStart : int) : unit =
                if pos + 3 > n then
                  if inOrf then emitOrf (orfStart, pos, false) else ()
                else
                  let
                    val (aaChar, _, isStart) =
                      translateCodon (code,
                                      Word8Vector.sub (seqData, pos),
                                      Word8Vector.sub (seqData, pos + 1),
                                      Word8Vector.sub (seqData, pos + 2))
                  in
                    if not inOrf then
                      if aaChar = #"*" then
                        scan (pos + 3, false, 0)
                      else if requireStart then
                        if isStart then
                          (ByteBuf.clear buf;
                           ByteBuf.pushByte (buf, Byte.charToByte #"M");
                           scan (pos + 3, true, pos))
                        else scan (pos + 3, false, 0)
                      else
                        (ByteBuf.clear buf;
                         ByteBuf.pushByte (buf, Byte.charToByte aaChar);
                         scan (pos + 3, true, pos))
                    else
                      if aaChar = #"*" then
                        (emitOrf (orfStart, pos + 3, true);
                         ByteBuf.clear buf;
                         scan (pos + 3, false, 0))
                      else
                        (ByteBuf.pushByte (buf, Byte.charToByte aaChar);
                         scan (pos + 3, true, orfStart))
                  end
            in
              scan (fOff, false, 0)
            end
        in
          scanFrame 0;
          scanFrame 1;
          scanFrame 2
        end

      val () = scanStrand (#data s, BioCoord.Plus)
      val () =
        if bothStrands then
          let val rc = reverseComplement s
          in scanStrand (#data rc, BioCoord.Minus) end
        else ()
    in
      DynArray.toList results
    end

  fun composition (s : seq) : composition =
    let
      val d = #data s
      val n = Word8Vector.length d
      val countsArr = Array.array (256, 0)
      val cpgCount = ref 0
      val prevC = ref false
      val cByte = Byte.charToByte #"C"
      val gByte = Byte.charToByte #"G"
      fun loop i =
        if i >= n then ()
        else
          let
            val b = Word8Vector.sub (d, i)
            val bi = Word8.toInt b
          in
            Array.update (countsArr, bi, Array.sub (countsArr, bi) + 1);
            if !prevC andalso b = gByte then cpgCount := !cpgCount + 1 else ();
            prevC := (b = cByte);
            loop (i + 1)
          end
      val () = loop 0
      fun gather (i, acc) =
        if i < 0 then acc
        else
          let val cnt = Array.sub (countsArr, i) in
            if cnt > 0 then gather (i - 1, (Char.chr i, cnt) :: acc)
            else gather (i - 1, acc)
          end
      val counts = gather (255, [])
      val cntC = Array.sub (countsArr, Char.ord #"C")
      val cntG = Array.sub (countsArr, Char.ord #"G")
      val cntN = Array.sub (countsArr, Char.ord #"N")
      val gc = if n = 0 then 0.0 else Real.fromInt (cntC + cntG) / Real.fromInt n
      val nf = if n = 0 then 0.0 else Real.fromInt cntN / Real.fromInt n
      val cpgOe =
        if n < 2 orelse cntC = 0 orelse cntG = 0 then 0.0
        else (Real.fromInt (!cpgCount) * Real.fromInt n) / (Real.fromInt cntC * Real.fromInt cntG)
    in
      {
        length = n,
        counts = counts,
        gcContent = gc,
        nFraction = nf,
        cpgObservedExpected = cpgOe
      }
    end

  (* ---- Compact 2-Bit DNA & 4-Bit BAM Packing ---- *)

  fun acgtVal (b : Word8.word) : int =
    case Byte.byteToChar b of
      #"A" => 0
    | #"C" => 1
    | #"G" => 2
    | #"T" => 3
    | _ => ~1

  fun packDna2Bit (s : seq) : dna2bit =
    if #alpha s <> Dna then
      alphaError ("NOT_DNA", "packDna2Bit requires Dna sequence, got " ^ alphaName (#alpha s))
    else
      let
        val d = #data s
        val n = Word8Vector.length d
        val nBytes = (n + 3) div 4
        val buf = ByteBuf.new nBytes
        fun packByte i =
          if i >= n then ()
          else
            let
              fun getBit off =
                if i + off >= n then 0
                else
                  let val v = acgtVal (Word8Vector.sub (d, i + off)) in
                    if v < 0 then
                      alphaError ("NON_ACGT_2BIT", "packDna2Bit requires unambiguous A/C/G/T, got '" ^ Char.toString (Byte.byteToChar (Word8Vector.sub (d, i + off))) ^ "'")
                    else v
                  end
              val b0 = getBit 0
              val b1 = getBit 1
              val b2 = getBit 2
              val b3 = getBit 3
              val w = b0 * 64 + b1 * 16 + b2 * 4 + b3
            in
              ByteBuf.pushIntByte (buf, w);
              packByte (i + 4)
            end
        val () = packByte 0
      in
        {len = n, bytes = ByteBuf.toVector buf}
      end

  fun unpackDna2Bit ({len, bytes} : dna2bit) : seq =
    let
      val acgt = "ACGT"
      val data = Word8Vector.tabulate (len, fn i =>
        let
          val b = Word8.toInt (Word8Vector.sub (bytes, i div 4))
          val shift = (3 - (i mod 4)) * 2
          val code = Word.toInt (Word.andb (Word.>> (Word.fromInt b, Word.fromInt shift), 0w3))
        in
          Byte.charToByte (String.sub (acgt, code))
        end)
    in
      {alpha = Dna, data = data}
    end

  fun dna2BitLength ({len, ...} : dna2bit) : int = len

  val bamAlphabet = "=ACMGRSVTWYHKDBN"

  fun bamNibbleOfChar (c : char) : int =
    case c of
      #"=" => 0 | #"A" => 1 | #"C" => 2 | #"M" => 3
    | #"G" => 4 | #"R" => 5 | #"S" => 6 | #"V" => 7
    | #"T" => 8 | #"W" => 9 | #"Y" => 10 | #"H" => 11
    | #"K" => 12 | #"D" => 13 | #"B" => 14 | #"N" => 15
    | #"-" => 15 | #"." => 15
    | _ => ~1

  fun packBam4Bit (s : seq) : Word8Vector.vector =
    if #alpha s <> Dna then
      alphaError ("NOT_DNA", "packBam4Bit requires Dna sequence, got " ^ alphaName (#alpha s))
    else
      let
        val d = #data s
        val n = Word8Vector.length d
        val nBytes = (n + 1) div 2
        val buf = ByteBuf.new nBytes
        fun nibAt i =
          if i >= n then 0
          else
            let
              val c = Byte.byteToChar (Word8Vector.sub (d, i))
              val v = bamNibbleOfChar c
            in
              if v < 0 then 15 else v
            end
        fun go i =
          if i >= n then ()
          else
            let
              val hi = nibAt i
              val lo = nibAt (i + 1)
            in
              ByteBuf.pushIntByte (buf, hi * 16 + lo);
              go (i + 2)
            end
        val () = go 0
      in
        ByteBuf.toVector buf
      end

  fun unpackBam4Bit (bytes : Word8Vector.vector, baseCount : int) : seq =
    let
      val needed = if baseCount <= 0 then 0 else (baseCount + 1) div 2
    in
      if baseCount < 0 then
        fmtError ("NEGATIVE_BAM_SEQ", "BAM baseCount must be >= 0")
      else if Word8Vector.length bytes < needed then
        fmtError ("TRUNCATED_BAM_SEQ", "BAM sequence bytes shorter than expected")
      else
        let
          val data = Word8Vector.tabulate (baseCount, fn i =>
            let
              val b = Word8.toInt (Word8Vector.sub (bytes, i div 2))
              val nib = if i mod 2 = 0 then b div 16 else b mod 16
            in
              Byte.charToByte (String.sub (bamAlphabet, nib))
            end)
        in
          {alpha = Dna, data = data}
        end
    end

  (* ---- Phred Quality Scores ---- *)

  fun solexaToPhred (qSol : int) : int =
    let
      val p = Math.pow (10.0, Real.fromInt qSol / 10.0)
      val ph = Real.round (10.0 * Math.log10 (1.0 + p))
    in
      if ph < 0 then 0 else if ph > 93 then 93 else ph
    end

  fun phredToSolexa (qPhred : int) : int =
    if qPhred <= 1 then ~5
    else
      let
        val p = Math.pow (10.0, Real.fromInt qPhred / 10.0) - 1.0
        val sol = if p <= 0.0 then ~5 else Real.round (10.0 * Math.log10 p)
      in
        if sol < ~5 then ~5 else if sol > 62 then 62 else sol
      end

  fun qualFromString (enc : qual_encoding) (s : string) : qual =
    let
      val n = String.size s
      val buf = ByteBuf.new n
      fun go i =
        if i >= n then ()
        else
          let
            val code = Char.ord (String.sub (s, i))
            val q =
              case enc of
                Phred33 =>
                  if code >= 33 andalso code <= 126 then code - 33
                  else alphaError ("INVALID_QUAL", "Phred33 byte out of range 33..126 at index " ^ Int.toString i)
              | Phred64 =>
                  if code >= 64 andalso code <= 126 then code - 64
                  else alphaError ("INVALID_QUAL", "Phred64 byte out of range 64..126 at index " ^ Int.toString i)
              | Solexa64 =>
                  if code >= 59 andalso code <= 126 then solexaToPhred (code - 64)
                  else alphaError ("INVALID_QUAL", "Solexa64 byte out of range 59..126 at index " ^ Int.toString i)
          in
            ByteBuf.pushIntByte (buf, q);
            go (i + 1)
          end
      val () = go 0
    in
      ByteBuf.toVector buf
    end

  fun qualFromPhred (v : Word8Vector.vector) : qual =
    let
      val n = Word8Vector.length v
      fun check i =
        if i >= n then ()
        else
          let val q = Word8.toInt (Word8Vector.sub (v, i)) in
            if q > 93 then
              alphaError ("INVALID_PHRED", "raw Phred score " ^ Int.toString q ^ " exceeds 93 at index " ^ Int.toString i)
            else check (i + 1)
          end
      val () = check 0
    in
      v
    end

  fun qualToString (enc : qual_encoding) (q : qual) : string =
    let
      val n = Word8Vector.length q
      val cb = CharBuf.new n
      fun go i =
        if i >= n then ()
        else
          let
            val v = Word8.toInt (Word8Vector.sub (q, i))
            val code =
              case enc of
                Phred33 => (if v > 93 then 93 else v) + 33
              | Phred64 => (if v > 62 then 62 else v) + 64
              | Solexa64 => phredToSolexa v + 64
          in
            CharBuf.pushChar (cb, Char.chr code);
            go (i + 1)
          end
      val () = go 0
    in
      CharBuf.toString cb
    end

  fun qualToPhred (q : qual) : Word8Vector.vector = q
  fun qualLength (q : qual) : int = Word8Vector.length q

  fun phredToErrorProb (q : int) : real =
    Math.pow (10.0, ~(Real.fromInt q) / 10.0)

  fun errorProbToPhred (p : real) : int =
    if Real.isNan p then
      argError ("NAN_ERROR_PROB", "errorProbToPhred received NaN")
    else if p <= 0.0 then 93
    else if p >= 1.0 then 0
    else
      let val q = Real.round (~10.0 * Math.log10 p) in
        if q < 0 then 0 else if q > 93 then 93 else q
      end

  fun expectedErrors (q : qual) : real =
    let
      val n = Word8Vector.length q
      fun loop (i, acc) =
        if i >= n then acc
        else
          let val qi = Word8.toInt (Word8Vector.sub (q, i)) in
            loop (i + 1, acc + phredToErrorProb qi)
          end
    in
      loop (0, 0.0)
    end

  fun meanQual (q : qual) : real =
    let
      val n = Word8Vector.length q
    in
      if n = 0 then 0.0
      else
        let
          val meanErr = expectedErrors q / Real.fromInt n
        in
          if meanErr <= 0.0 then 93.0 else ~10.0 * Math.log10 meanErr
        end
    end

  fun trimMott {cutoff : int} (q : qual) : int * int =
    let
      val n = Word8Vector.length q
      val curSum = ref 0
      val curStart = ref 0
      val bestSum = ref 0
      val bestStart = ref 0
      val bestStop = ref 0
      fun loop i =
        if i >= n then ()
        else
          let
            val qi = Word8.toInt (Word8Vector.sub (q, i))
            val s = !curSum + (qi - cutoff)
          in
            if s < 0 then
              (curSum := 0; curStart := i + 1)
            else
              (curSum := s;
               if s > !bestSum orelse (s = !bestSum andalso (i + 1 - !curStart) > (!bestStop - !bestStart)) then
                 (bestSum := s; bestStart := !curStart; bestStop := i + 1)
               else ());
            loop (i + 1)
          end
      val () = loop 0
    in
      (!bestStart, !bestStop)
    end

  (* ---- K-mers, ntHash, Minimizers & Syncmers ---- *)

  fun base2Bit (b : Word8.word) : int =
    case Byte.byteToChar b of
      #"A" => 0
    | #"C" => 1
    | #"G" => 2
    | #"T" => 3
    | #"U" => 3
    | _ => ~1

  fun kmers {k : int, canonical : bool} (s : seq) : kmer_hit vector =
    let
      val _ = checkNuc ("kmers", #alpha s)
      val () =
        if k < 1 orelse k > 32 then
          argError ("INVALID_KMER_K", "kmers requires 1 <= k <= 32, got " ^ Int.toString k)
        else ()
      val d = #data s
      val n = Word8Vector.length d
      val mask : Word64.word =
        if k = 32 then 0wxFFFFFFFFFFFFFFFF : Word64.word
        else Word64.- (Word64.<< (0w1 : Word64.word, Word.fromInt (2 * k)), 0w1 : Word64.word)
      val revShift = Word.fromInt (2 * (k - 1))
      val hits = DynArray.new (Int.max (1, n - k + 1), {
        pos = 0, hash = 0w0 : Word64.word, code = 0w0 : Word64.word, isReverse = false
      })
      fun loop (i : int, run : int, fwd : Word64.word, rev : Word64.word) : unit =
        if i >= n then ()
        else
          let val b = base2Bit (Word8Vector.sub (d, i)) in
            if b < 0 then
              loop (i + 1, 0, 0w0 : Word64.word, 0w0 : Word64.word)
            else
              let
                val wb = Word64.fromInt b
                val wcb = Word64.fromInt (3 - b)
                val fwd' = Word64.orb (Word64.andb (Word64.<< (fwd, 0w2), mask), wb)
                val rev' = Word64.orb (Word64.>> (rev, 0w2), Word64.<< (wcb, revShift))
                val run' = run + 1
              in
                if run' >= k then
                  let
                    val pos = i - k + 1
                    val isRev = canonical andalso Word64.< (rev', fwd')
                    val code = if isRev then rev' else fwd'
                  in
                    DynArray.push (hits, {pos = pos, hash = code, code = code, isReverse = isRev});
                    loop (i + 1, run', fwd', rev')
                  end
                else
                  loop (i + 1, run', fwd', rev')
              end
          end
      val () = loop (0, 0, 0w0 : Word64.word, 0w0 : Word64.word)
    in
      DynArray.toVector hits
    end

  (* Mohamadi et al. (2016) ntHash base seed constants *)
  val ntSeedA : Word64.word = 0wx3c8bfbb395c60474 : Word64.word
  val ntSeedC : Word64.word = 0wx3193c18562a02b4c : Word64.word
  val ntSeedG : Word64.word = 0wx20323ed082572324 : Word64.word
  val ntSeedT : Word64.word = 0wx295549f54be24456 : Word64.word

  fun ntBaseSeed (0) = ntSeedA
    | ntBaseSeed (1) = ntSeedC
    | ntBaseSeed (2) = ntSeedG
    | ntBaseSeed (_) = ntSeedT

  fun rol64 (w : Word64.word, r : int) : Word64.word =
    let val r' = r mod 64 in
      if r' = 0 then w
      else
        Word64.orb (Word64.<< (w, Word.fromInt r'),
                    Word64.>> (w, Word.fromInt (64 - r')))
    end

  fun ror64 (w : Word64.word, r : int) : Word64.word =
    let val r' = r mod 64 in
      if r' = 0 then w
      else
        Word64.orb (Word64.>> (w, Word.fromInt r'),
                    Word64.<< (w, Word.fromInt (64 - r')))
    end

  fun ntHash {k : int, canonical : bool} (s : seq) : kmer_hit vector =
    let
      val _ = checkNuc ("ntHash", #alpha s)
      val () =
        if k < 1 then
          argError ("INVALID_NTHASH_K", "ntHash requires k >= 1, got " ^ Int.toString k)
        else ()
      val d = #data s
      val n = Word8Vector.length d
      val track2Bit = (k <= 32)
      val mask : Word64.word =
        if not track2Bit then 0w0 : Word64.word
        else if k = 32 then 0wxFFFFFFFFFFFFFFFF : Word64.word
        else Word64.- (Word64.<< (0w1 : Word64.word, Word.fromInt (2 * k)), 0w1 : Word64.word)
      val revShift = if track2Bit then Word.fromInt (2 * (k - 1)) else 0w0
      val hits = DynArray.new (Int.max (1, n - k + 1), {
        pos = 0, hash = 0w0 : Word64.word, code = 0w0 : Word64.word, isReverse = false
      })

      fun initWindow (start : int) : (Word64.word * Word64.word * Word64.word * Word64.word * int) =
        let
          fun go (j, fwd, rev, codeF, codeR) =
            if j >= k then (fwd, rev, codeF, codeR, start + k)
            else
              let val b = base2Bit (Word8Vector.sub (d, start + j)) in
                if b < 0 then
                  (0w0 : Word64.word, 0w0 : Word64.word, 0w0 : Word64.word, 0w0 : Word64.word, ~(start + j + 1))
                else
                  let
                    val hs = ntBaseSeed b
                    val hc = ntBaseSeed (3 - b)
                    val fwd' = Word64.xorb (fwd, rol64 (hs, k - 1 - j))
                    val rev' = Word64.xorb (rev, rol64 (hc, j))
                    val (cf', cr') =
                      if track2Bit then
                        (Word64.orb (Word64.andb (Word64.<< (codeF, 0w2), mask), Word64.fromInt b),
                         Word64.orb (Word64.>> (codeR, 0w2), Word64.<< (Word64.fromInt (3 - b), revShift)))
                      else (codeF, codeR)
                  in
                    go (j + 1, fwd', rev', cf', cr')
                  end
              end
        in
          go (0, 0w0 : Word64.word, 0w0 : Word64.word, 0w0 : Word64.word, 0w0 : Word64.word)
        end

      fun emitHit (pos, fwd, rev, codeF, codeR) =
        let
          val isRev = canonical andalso Word64.< (rev, fwd)
          val h = if isRev then rev else fwd
          val c = if not track2Bit then 0w0 : Word64.word else if isRev then codeR else codeF
        in
          DynArray.push (hits, {pos = pos, hash = h, code = c, isReverse = isRev})
        end

      fun roll (i : int, fwd : Word64.word, rev : Word64.word, codeF : Word64.word, codeR : Word64.word) : unit =
        if i >= n then ()
        else
          let val inB = base2Bit (Word8Vector.sub (d, i)) in
            if inB < 0 then
              scanFrom (i + 1)
            else
              let
                val outB = base2Bit (Word8Vector.sub (d, i - k))
                val fwd' =
                  Word64.xorb (
                    Word64.xorb (rol64 (fwd, 1), rol64 (ntBaseSeed outB, k)),
                    ntBaseSeed inB)
                val rev' =
                  Word64.xorb (
                    Word64.xorb (ror64 (rev, 1), ror64 (ntBaseSeed (3 - outB), 1)),
                    rol64 (ntBaseSeed (3 - inB), k - 1))
                val (cf', cr') =
                  if track2Bit then
                    (Word64.orb (Word64.andb (Word64.<< (codeF, 0w2), mask), Word64.fromInt inB),
                     Word64.orb (Word64.>> (codeR, 0w2), Word64.<< (Word64.fromInt (3 - inB), revShift)))
                  else (codeF, codeR)
                val pos = i - k + 1
              in
                emitHit (pos, fwd', rev', cf', cr');
                roll (i + 1, fwd', rev', cf', cr')
              end
          end

      and scanFrom (start : int) : unit =
        if start + k > n then ()
        else
          let
            val (fwd, rev, cf, cr, nextPos) = initWindow start
          in
            if nextPos < 0 then
              scanFrom (~nextPos)
            else
              (emitHit (start, fwd, rev, cf, cr);
               roll (start + k, fwd, rev, cf, cr))
          end

      val () = scanFrom 0
    in
      DynArray.toVector hits
    end

  fun minimizers {k : int, w : int, canonical : bool} (s : seq) : kmer_hit vector =
    let
      val () =
        if k < 1 orelse w < 1 then
          argError ("INVALID_MINIMIZER_PARAMS", "minimizers requires k >= 1 and w >= 1")
        else ()
      val km = ntHash {k = k, canonical = canonical} s
      val m = Vector.length km
    in
      if m = 0 then Vector.fromList []
      else if w = 1 then km
      else
        let
          val dummy = Vector.sub (km, 0)
          val out = DynArray.new (Int.max (1, m div w + 1), dummy)
          (* Circular buffer monotonic deque holding at most w elements *)
          val dqCap = w + 2
          val dq = Array.array (dqCap, dummy)
          val head = ref 0
          val tail = ref 0
          fun dqEmpty () = (!head = !tail)
          fun decIdx idx = if idx = 0 then dqCap - 1 else idx - 1
          fun incIdx idx = if idx + 1 >= dqCap then 0 else idx + 1
          fun popBackWhile (curHash : Word64.word) =
            if dqEmpty () then ()
            else
              let
                val bIdx = decIdx (!tail)
                val backHit = Array.sub (dq, bIdx)
              in
                if Word64.>= (#hash backHit, curHash) then
                  (tail := bIdx; popBackWhile curHash)
                else ()
              end
          fun pushBack (hit : kmer_hit) =
            (Array.update (dq, !tail, hit); tail := incIdx (!tail))
          fun popFrontExpired (minPos : int) =
            if dqEmpty () then ()
            else
              let val frontHit = Array.sub (dq, !head) in
                if #pos frontHit < minPos then
                  (head := incIdx (!head); popFrontExpired minPos)
                else ()
              end
          fun loop (i : int, prevPos : int, runLen : int, lastEmittedPos : int) : unit =
            if i >= m then ()
            else
              let
                val cur = Vector.sub (km, i)
                val curPos = #pos cur
                val run' =
                  if i = 0 orelse curPos <> prevPos + 1 then
                    (head := 0; tail := 0; 1)
                  else runLen + 1
              in
                popFrontExpired (curPos - w + 1);
                popBackWhile (#hash cur);
                pushBack cur;
                if run' >= w then
                  let
                    val frontHit = Array.sub (dq, !head)
                    val fp = #pos frontHit
                  in
                    if fp <> lastEmittedPos then
                      (DynArray.push (out, frontHit);
                       loop (i + 1, curPos, run', fp))
                    else
                      loop (i + 1, curPos, run', lastEmittedPos)
                  end
                else
                  loop (i + 1, curPos, run', lastEmittedPos)
              end
          val () = loop (0, ~2, 0, ~1)
        in
          DynArray.toVector out
        end
    end

  fun openSyncmers {k : int, s : int, t : int, canonical : bool} (seqVal : seq) : kmer_hit vector =
    let
      val _ = checkNuc ("openSyncmers", #alpha seqVal)
      val () =
        if s < 1 orelse s >= k orelse t < 0 orelse t > k - s then
          argError ("INVALID_SYNCMER_PARAMS",
                    "openSyncmers requires 1 <= s < k and 0 <= t <= k - s")
        else ()
      val km = ntHash {k = k, canonical = canonical} seqVal
      val sm = ntHash {k = s, canonical = canonical} seqVal
      val nk = Vector.length km
      val ns = Vector.length sm
    in
      if nk = 0 orelse ns = 0 then Vector.fromList []
      else
        let
          val w = k - s + 1
          val dummy = Vector.sub (km, 0)
          val out = DynArray.new (Int.max (1, nk div w + 1), dummy)
          val dqCap = w + 2
          val dq = Array.array (dqCap, Vector.sub (sm, 0))
          val head = ref 0
          val tail = ref 0
          fun dqEmpty () = (!head = !tail)
          fun decIdx idx = if idx = 0 then dqCap - 1 else idx - 1
          fun incIdx idx = if idx + 1 >= dqCap then 0 else idx + 1
          fun popBackWhile (curHash : Word64.word) =
            if dqEmpty () then ()
            else
              let
                val bIdx = decIdx (!tail)
                val backHit = Array.sub (dq, bIdx)
              in
                if Word64.> (#hash backHit, curHash) then
                  (tail := bIdx; popBackWhile curHash)
                else ()
              end
          fun pushBack (hit : kmer_hit) =
            (Array.update (dq, !tail, hit); tail := incIdx (!tail))
          fun popFrontExpired (minPos : int) =
            if dqEmpty () then ()
            else
              let val frontHit = Array.sub (dq, !head) in
                if #pos frontHit < minPos then
                  (head := incIdx (!head); popFrontExpired minPos)
                else ()
              end
          fun rightmostMinPos (minHash : Word64.word) : int =
            let
              fun scan (idx : int, bestPos : int) : int =
                if idx = !tail then bestPos
                else
                  let val h = Array.sub (dq, idx) in
                    if #hash h = minHash then scan (incIdx idx, #pos h)
                    else bestPos
                  end
              val h0 = Array.sub (dq, !head)
            in
              scan (incIdx (!head), #pos h0)
            end

          fun advanceSmer (si : int, targetEnd : int, prevSPos : int, sRun : int) : int * int * int =
            if si >= ns then (si, prevSPos, sRun)
            else
              let
                val sh = Vector.sub (sm, si)
                val sp = #pos sh
              in
                if sp > targetEnd then (si, prevSPos, sRun)
                else
                  let
                    val sRun' =
                      if si = 0 orelse sp <> prevSPos + 1 then
                        (head := 0; tail := 0; 1)
                      else sRun + 1
                  in
                    popFrontExpired (sp - w + 1);
                    popBackWhile (#hash sh);
                    pushBack sh;
                    advanceSmer (si + 1, targetEnd, sp, sRun')
                  end
              end

          fun loop (ki : int, si : int, prevSPos : int, sRun : int) : unit =
            if ki >= nk then ()
            else
              let
                val kh = Vector.sub (km, ki)
                val kPos = #pos kh
                val targetEnd = kPos + k - s
                val (si', prevSPos', sRun') = advanceSmer (si, targetEnd, prevSPos, sRun)
              in
                if prevSPos' = targetEnd andalso sRun' >= w andalso not (dqEmpty ()) then
                  let
                    val minS = Array.sub (dq, !head)
                    val (minPos, wantPos) =
                      if canonical andalso #isReverse kh then
                        (rightmostMinPos (#hash minS), kPos + (k - s - t))
                      else (#pos minS, kPos + t)
                  in
                    if minPos = wantPos then DynArray.push (out, kh) else ();
                    loop (ki + 1, si', prevSPos', sRun')
                  end
                else
                  loop (ki + 1, si', prevSPos', sRun')
              end
          val () = loop (0, 0, ~2, 0)
        in
          DynArray.toVector out
        end
    end
end
