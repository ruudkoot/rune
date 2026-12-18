(* OpenType binary table facade for lib/font: bounds-checked big-endian
   16-bit accessors via Binary, and shared GDEF/GSUB/GPOS/MATH/post helpers
   delegated to lib/opentype (OpenTypeLayout and OpenTypeMath). *)
structure FontOtTables =
struct
  fun inBounds (v : Word8Vector.vector, off : int, n : int) : bool =
    let val len = Word8Vector.length v
    in off >= 0 andalso n >= 0 andalso off <= len andalso n <= len - off end

  fun u16 (v : Word8Vector.vector, off : int) : int =
    if inBounds (v, off, 2) then Binary.getU16BE (v, off) else 0

  fun i16 (v : Word8Vector.vector, off : int) : int =
    if inBounds (v, off, 2) then Binary.getI16BE (v, off) else 0

  (* ---- Shared OpenType Layout & post queries (delegated to OpenTypeLayout) ---- *)

  val lookupCoverage = OpenTypeLayout.lookupCoverage
  val lookupClassDef = OpenTypeLayout.lookupClassDef

  type gdef_info = OpenTypeLayout.gdef_info
  val readGdef = OpenTypeLayout.readGdef

  fun gdefGlyphClass (gdef : gdef_info, gid : int) : int =
    case OpenTypeLayout.gdefGlyphClass (gdef, gid) of
      OpenTypeLayout.ClassUnassigned => 0
    | OpenTypeLayout.ClassBase => 1
    | OpenTypeLayout.ClassLigature => 2
    | OpenTypeLayout.ClassMark => 3
    | OpenTypeLayout.ClassComponent => 4

  val gdefMarkAttachClass = OpenTypeLayout.gdefMarkAttachClass
  val gdefInMarkGlyphSet = OpenTypeLayout.gdefInMarkGlyphSet
  val collectActiveLookups = OpenTypeLayout.collectActiveLookups
  val readOpticalSizeFromGpos = OpenTypeLayout.opticalSizeFromGpos
  val isFixedPitch = OpenTypeLayout.isFixedPitch

  (* ---- ISO/IEC 14496-22 section 6.3.6 OpenType MATH table (delegated to OpenTypeMath) ---- *)

  type math_constants = OpenTypeMath.math_constants
  type glyph_variant = OpenTypeMath.glyph_variant
  type glyph_part = OpenTypeMath.glyph_part
  type glyph_assembly = OpenTypeMath.glyph_assembly
  type glyph_construction = OpenTypeMath.glyph_construction
  datatype math_kern_corner = datatype OpenTypeMath.math_kern_corner
  type math_table = OpenTypeMath.math_table

  val fallbackMathConstants = OpenTypeMath.fallbackConstants
  val readMathTable = OpenTypeMath.readMathTable
  val mathItalicCorrection = OpenTypeMath.italicCorrection
  val mathTopAccentAttachment = OpenTypeMath.topAccentAttachment
  val mathIsExtendedShape = OpenTypeMath.isExtendedShape
  val mathKern = OpenTypeMath.kern
  val mathConstruction = OpenTypeMath.construction
  val buildMathTable = OpenTypeMath.buildMathTable
end
