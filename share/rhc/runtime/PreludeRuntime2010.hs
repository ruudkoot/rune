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
    Ptr(Ptr), FunPtr(FunPtr)
  ) where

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

-- The pointers of Haskell 2010's FFI, basic foreign types (8.4.2), which
-- Foreign.Ptr exports abstractly (31): here a resource's identity of Rune's
-- foreign layer, 0 for none, as the family CorePrimFfi passes them (the
-- haskell2010 roadmap's M15; M16 makes them addresses, D29).
newtype Ptr a     =  Ptr Int
newtype FunPtr a  =  FunPtr Int
