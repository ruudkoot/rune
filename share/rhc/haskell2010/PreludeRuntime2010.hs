-- Module PreludeRuntime2010: rhc's, not the Report's, the part of the
-- runtime layer that the 2010 library alone has (the haskell2010 roadmap's
-- D25, split where the editions differ: PreludeRuntime is the part both
-- libraries share, 98's file as it is). It is in the Prelude's unit, and a
-- program cannot import it. A draft here until M12 moves the layer to the
-- directory both libraries name (overlay ov.prelude.imports).
--
-- What 2010's PreludeIO needs of System.IO (D23's cycle): interact's and
-- getLine's names, which System.IO re-exports, so that System.IO, and
-- Data.Ix with it, stay out of the Prelude's unit. Their code is 98's IO's
-- (share/rhc/haskell98/IO.hs), BufferMode's declaration both Reports'.

module PreludeRuntime2010 (
    BufferMode(NoBuffering, LineBuffering, BlockBuffering),
    stdin, stdout, stderr,
    hSetBuffering, hGetLine
  ) where

import PreludeRuntime                      -- Handle, IOError's details (rhc's)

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
