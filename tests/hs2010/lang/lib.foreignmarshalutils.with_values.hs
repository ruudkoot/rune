-- rows: lib.foreignmarshalutils.copybytes lib.foreignmarshalutils.frombool lib.foreignmarshalutils.maybenew lib.foreignmarshalutils.maybepeek lib.foreignmarshalutils.maybewith lib.foreignmarshalutils.movebytes lib.foreignmarshalutils.new lib.foreignmarshalutils.tobool lib.foreignmarshalutils.withmany
-- Report 2010 34: Foreign.Marshal.Utils, base 4.3's (the haskell2010 roadmap's M16). new and with marshal a value
-- into a block malloc and alloca give, with's passing on what its action raises; fromBool and toBool at several
-- types, every value but 0 True; maybeNew, maybeWith and maybePeek with nullPtr for Nothing; withMany nesting with
-- over a list; copyBytes and moveBytes, C's memcpy and memmove, the second over overlapping areas both ways and a
-- size of 0 copying nothing. GHC 9.4.7 prints the same.
module Main (main) where

import Data.Int (Int32, Int64)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc (free, mallocBytes, allocaBytes)
import Foreign.Marshal.Utils
import System.IO.Error (catch, ioeGetErrorString)

bytes :: Ptr Word8 -> IO [Word8]
bytes p = mapM (peekElemOff p) [0 .. 7]

main :: IO ()
main = do
  -- new and with
  p <- new (42 :: Int64)
  peek p >>= print
  free p
  with (2.5 :: Double) (\q -> peek q >>= \d -> return (d, q /= nullPtr)) >>= print
  with 'x' (\q -> poke q 'y' >> peek q) >>= print
  with (1 :: Int) (\_ -> ioError (userError "raised in with")) `catch` (putStrLn . ioeGetErrorString)
  -- fromBool and toBool
  print (fromBool True :: Int, fromBool False :: Double, fromBool True :: Word8, fromBool True :: Integer)
  print (map toBool [0, 1, -1, 256 :: Int], toBool (0.5 :: Double), toBool (0 :: Word8), toBool (2 ^ 70 :: Integer))
  -- Maybe's values
  a <- maybeNew new (Just (7 :: Int32))
  b <- maybeNew new (Nothing :: Maybe Int32)
  print (a /= nullPtr, b == nullPtr)
  maybePeek peek a >>= print
  maybePeek peek b >>= print
  free a
  maybeWith with (Just (9 :: Int)) (maybePeek peek) >>= print
  maybeWith with (Nothing :: Maybe Int) (maybePeek peek) >>= print
  -- withMany
  withMany with [1, 2, 3 :: Int] (\ps -> mapM peek ps >>= \xs -> return (length ps, xs)) >>= print
  withMany with ([] :: [Int]) (\ps -> return (length ps)) >>= print
  -- copyBytes and moveBytes
  src <- mallocBytes 8
  mapM_ (\i -> pokeElemOff src i (fromIntegral (i + 1))) [0 .. 7]
  allocaBytes 8 $ \dst -> do
    copyBytes dst src 8
    bytes dst >>= print
    pokeElemOff dst 0 (99 :: Word8)
    copyBytes dst src 0
    bytes dst >>= print
  moveBytes (src `plusPtr` 2) src 5
  bytes src >>= print
  moveBytes src (src `plusPtr` 3) 5
  bytes src >>= print
  free src
