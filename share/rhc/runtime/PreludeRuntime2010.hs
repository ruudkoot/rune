-- Module PreludeRuntime2010: rhc's, not the Report's, the part of the
-- runtime layer that the 2010 library alone has (the haskell2010 roadmap's
-- D25, split where the editions differ: PreludeRuntime is the part both
-- libraries share, 98's file as it is). It is in the Prelude's unit, and a
-- program cannot import it (2010's overlay ov.prelude.imports).
--
-- What 2010's PreludeIO needs of System.IO (D23's cycle): interact's and
-- getLine's names, which System.IO re-exports, and the instances of Handle
-- its Eq IOError needs, so that System.IO, and Data.Ix with it, stay out of
-- the Prelude's unit. Their code is 98's IO's
-- (share/rhc/haskell98/IO.hs), BufferMode's declaration both Reports'.

module PreludeRuntime2010 (
    BufferMode(NoBuffering, LineBuffering, BlockBuffering),
    stdin, stdout, stderr,
    hSetBuffering, hGetLine,
    int_andb, int_orb, int_xorb, int_notb, int_lsl, int_lsr, int_asr,
    Word, Word64,
    word_add, word_sub, word_mul, word_div, word_mod, word_neg,
    word_andb, word_orb, word_xorb, word_notb, word_lsl, word_lsr,
    word_eq, word_ne, word_lt, word_le, word_gt, word_ge,
    word_from_int, word_to_int_x,
    word64_add, word64_sub, word64_mul, word64_div, word64_mod, word64_neg,
    word64_andb, word64_orb, word64_xorb, word64_notb,
    word64_lsl, word64_lsr, word64_asr,
    word64_eq, word64_ne, word64_lt, word64_le, word64_gt, word64_ge,
    word64_from_int, word64_to_int, word64_to_int_x,
    int64_lt, int64_le, int64_gt, int64_ge,
    int64_quot, int64_rem, int64_div, int64_mod,
    bits64, minus64, low32, count64, rotate64,
    interleave,
    h_set_size, h_is_terminal, h_get_echo, h_set_echo,
    Ptr(Ptr), FunPtr(FunPtr),
    rtCatchAll, rtOnExit, rtExit, rtMain
  ) where

import Prelude hiding (catch)              -- this module's catch is Core's (below)
import PreludeRuntime                      -- Handle, IOError's details (rhc's)

-- Handle's and HandlePosn's Eq and Show, 98's IO's (98's ov.io.handles,
-- ov.io.misprints): here, in the Prelude's unit, since PreludeIO's Eq
-- IOError compares the handles errors are about, and System.IO is not in
-- that unit (D23)
instance Eq Handle where
    h == h'          =  primHandleEq h h'
instance Show Handle where
    showsPrec _ h    =  showString (primHandleShow h)

instance Eq HandlePosn where
    HandlePosn h p == HandlePosn h' p' = h == h' && p == p'
instance Show HandlePosn where
    showsPrec _ (HandlePosn h p) = showString (primHandleShow h) . showString " at position " . shows p

data BufferMode  =  NoBuffering | LineBuffering
                 |  BlockBuffering (Maybe Int)
                    deriving (Eq, Ord, Read, Show)

stdin, stdout, stderr :: Handle
stdin                 =  primStdin
stdout                =  primStdout
stderr                =  primStderr

hSetBuffering         :: Handle  -> BufferMode -> IO ()
hSetBuffering h NoBuffering     =  primHSetBuffering h 0 0
hSetBuffering h LineBuffering   =  primHSetBuffering h 1 0
hSetBuffering h (BlockBuffering m) =
    case m of
      Nothing            -> primHSetBuffering h 2 0
      Just n | n > 0     -> primHSetBuffering h 2 n
             | otherwise -> ioError (primMakeIOError IllegalOperation "hSetBuffering: the size of a block is not positive" (Just h) Nothing)

hGetLine              :: Handle -> IO String
hGetLine              =  primHGetLine

-- Core's int bit primitives (the haskell2010 roadmap's D22's B, landed in
-- M11 with D21's wrapping ones): two's complement bits of the 63-bit Int;
-- a shift of 63 or more, or by a negative count, gives 0 (int_lsl,
-- int_lsr) or 0 or -1 by the sign (int_asr)
int_andb, int_orb, int_xorb, int_lsl, int_lsr, int_asr
                  :: Int -> Int -> Int
int_notb          :: Int -> Int

-- Word and Word64, Core's types (the haskell2010 roadmap's D22): the VM's
-- word, 63 bits, and its Word64.word; Data.Word exports them, and Int64 is
-- a Word64's bits (Data.Int)
data Word
data Word64

-- Core's word primitives (D22), the VM's of the same names: modulo 2^63;
-- div and mod unsigned, Div for a divisor of 0; a shift's count a Word,
-- below 63 (Data.Word guards it); word_from_int and word_to_int_x the same
-- 63 bits, read as a Word or as an Int
word_add, word_sub, word_mul, word_div, word_mod,
  word_andb, word_orb, word_xorb, word_lsl, word_lsr
                  :: Word -> Word -> Word
word_neg, word_notb
                  :: Word -> Word
word_eq, word_ne, word_lt, word_le, word_gt, word_ge
                  :: Word -> Word -> Bool
word_from_int     :: Int -> Word
word_to_int_x     :: Word -> Int

-- Core's word64 primitives (D22), the VM's of the same names: modulo 2^64;
-- div and mod unsigned, Div for a divisor of 0; lsl and lsr 0 for a count
-- of 64 or more; word64_from_int sign-extends; word64_to_int an Int of a
-- value below 2^62, word64_to_int_x of the bits read signed, Overflow past
-- Int's range
word64_add, word64_sub, word64_mul, word64_div, word64_mod,
  word64_andb, word64_orb, word64_xorb
                  :: Word64 -> Word64 -> Word64
word64_neg, word64_notb
                  :: Word64 -> Word64
word64_lsl, word64_lsr, word64_asr
                  :: Word64 -> Word -> Word64
word64_eq, word64_ne, word64_lt, word64_le, word64_gt, word64_ge
                  :: Word64 -> Word64 -> Bool
word64_from_int   :: Int -> Word64
word64_to_int, word64_to_int_x
                  :: Word64 -> Int

-- Core's int64 primitives over a Word64's bits read signed (D22): the VM's
-- int64 ones, of word64_to_int64's; quot and div Div for a divisor of 0,
-- and Overflow for minBound by -1, which Data.Int never gives them
int64_lt, int64_le, int64_gt, int64_ge
                  :: Word64 -> Word64 -> Bool
int64_quot, int64_rem, int64_div, int64_mod
                  :: Word64 -> Word64 -> Word64

-- Word64's helpers, for Data.Int's Int64 and Data.Word's Word64: the 64 bits
-- of an Integer, modulo 2^64; -1 and 2^32 - 1; a shift's count as a Word,
-- 64 for one past the width or negative, where word64_lsl and word64_lsr
-- give 0; a rotation left, modulo 64
bits64 :: Integer -> Word64
bits64 n
  | n >= toInteger (minBound :: Int) && n <= toInteger (maxBound :: Int)
              =  word64_from_int (fromInteger n)
  | otherwise =  case (n `mod` 18446744073709551616) `divMod` 4294967296 of
                   (h, l) -> word64_orb (word64_lsl (word64_from_int (fromInteger h)) (word_from_int 32))
                                        (word64_from_int (fromInteger l))

minus64, low32 :: Word64
minus64  =  word64_from_int (-1)
low32    =  word64_from_int 4294967295

count64 :: Int -> Word
count64 i = word_from_int (if i >= 0 && i < 64 then i else 64)

rotate64 :: Word64 -> Int -> Word64
rotate64 x i = case i `mod` 64 of
                 0 -> x
                 k -> word64_orb (word64_lsl x (word_from_int k)) (word64_lsr x (word_from_int (64 - k)))

-- an action whose value is a suspension that runs it (D25): PreludeRuntime's
-- primitive, declared again here for System.IO's fixIO, as 98's exports stay
interleave        :: IO a -> IO a

-- Core's primitives of a handle's file and terminal (the io family's,
-- M14): its size set, 0 or -1; whether it is a terminal's; its echo, 1, 0
-- or -1, and set, 0 or -1; sys_errno saying why where one fails
h_set_size        :: Int -> Int -> IO Int
h_is_terminal     :: Int -> IO Bool
h_get_echo        :: Int -> IO Int
h_set_echo        :: Int -> Bool -> IO Int

-- The pointers of Haskell 2010's FFI, basic foreign types (8.4.2), which
-- Foreign.Ptr exports abstractly (35): a native address, a Word64's 64
-- bits, 0 for C's NULL, as the family CorePrimFfi passes them and D29's
-- primitives read and write at them (the haskell2010 roadmap's M16).
newtype Ptr a     =  Ptr Word64
newtype FunPtr a  =  FunPtr Word64

-- ---- the end of the program (the haskell2010 roadmap's D30, M16) ----

-- Core's catch, which sees every exception, where the Prelude's sees an
-- IOError alone (R36): what the end of the program runs is run whatever
-- the program raised
catch             :: IO a -> (IOError -> IO a) -> IO a
rtCatchAll        :: IO a -> (IOError -> IO a) -> IO a
rtCatchAll        =  catch

-- a handle's buffer written, the runtime's primitive, declared again here
h_flush           :: Int -> IO ()

-- What runs when the program ends, the newest first: Foreign.ForeignPtr
-- registers its finalizers' run (rtOnExit). rtExit runs each, taken from
-- the list before it runs, so that each runs once, after the standard
-- output is flushed, so that what the program wrote comes before what a
-- finalizer's C writes; what one raises is dropped. Core's main runs the
-- program's main under rtMain where the program has Foreign.ForeignPtr's
-- module (RhcDesugar.atExit), and exitWith runs rtExit before it ends the
-- program; an end that is the VM's own (a fatal error, a signal) runs
-- none.
rtAtExit          :: Ref [IO ()]
rtAtExit          =  unsafe_perform_io (ref_new [])

rtOnExit          :: IO () -> IO ()
rtOnExit a        =  ref_get rtAtExit >>= \as -> ref_set rtAtExit (a : as)

rtExit            :: IO ()
rtExit            =  h_flush 1 >> run
  where
    run = ref_get rtAtExit >>= \as ->
          case as of
            []       -> return ()
            (a : as') -> ref_set rtAtExit as' >> catch a (\_ -> return ()) >> run

rtMain            :: IO a -> IO a
rtMain m          =  catch m (\e -> rtExit >> ioError e) >>= \r -> rtExit >> return r
