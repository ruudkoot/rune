-- Chapter 8's examples of the Haskell 2010 Report over the library's Foreign.C.Types (the haskell2010 roadmap's M16b):
-- strlen, whose result is a CSize (T10:6936-6937), and sin over CDouble (T10:6945-6946), each import as the chapter
-- writes it, the C types marshalled as their representations through their exported constructors (D32's (i)). The
-- string is written into memory by hand, Latin-1's codes and a NUL, until M16c's Foreign.C.String. GHC 9.4.7 prints
-- the same.
module Main (main) where

import Prelude hiding (sin)
import qualified Prelude
import Foreign.C.Types
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc

foreign import ccall "string.h strlen"
   cstrlen     :: Ptr CChar -> IO CSize

foreign import ccall "math.h sin"
   sin         :: CDouble -> CDouble

-- a C string of the characters' codes and a NUL, for the action
withCString :: String -> (Ptr CChar -> IO a) -> IO a
withCString s act =
  allocaBytes (length s + 1) (\p -> do
    sequence_ [pokeElemOff p i (fromIntegral (fromEnum c)) | (i, c) <- zip [0 ..] s]
    pokeElemOff p (length s) 0
    act p)

main :: IO ()
main = do
  n <- withCString "Haskell 2010" cstrlen
  print n
  print (n + 1, n * 2, fromIntegral n :: Int, toInteger (maxBound `asTypeOf` n) > 0)
  m <- withCString "" cstrlen
  print (m, m == 0)
  -- C's sin against the Prelude's, the CDouble a Double's
  print (sin 0, sin (pi / 2), sin 0.5 == realToFrac (Prelude.sin (0.5 :: Double)))
  print (map sin [0, 1, 2], case sin 1 of CDouble d -> d == Prelude.sin 1)
