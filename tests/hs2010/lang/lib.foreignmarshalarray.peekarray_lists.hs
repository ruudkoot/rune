-- rows: lib.foreignmarshalarray.advanceptr lib.foreignmarshalarray.allocaarray lib.foreignmarshalarray.allocaarray0 lib.foreignmarshalarray.copyarray lib.foreignmarshalarray.lengtharray0 lib.foreignmarshalarray.mallocarray lib.foreignmarshalarray.mallocarray0 lib.foreignmarshalarray.movearray lib.foreignmarshalarray.newarray lib.foreignmarshalarray.newarray0 lib.foreignmarshalarray.peekarray0 lib.foreignmarshalarray.pokearray lib.foreignmarshalarray.pokearray0 lib.foreignmarshalarray.reallocarray lib.foreignmarshalarray.reallocarray0 lib.foreignmarshalarray.witharray lib.foreignmarshalarray.witharray0 lib.foreignmarshalarray.witharraylen lib.foreignmarshalarray.witharraylen0
-- Report 2010 32: Foreign.Marshal.Array, base 4.3's over Foreign.Marshal.Alloc and Foreign.Marshal.Utils (the
-- haskell2010 roadmap's M16). A list through memory and back at several types; a length of 0 or less read as no
-- elements; advancePtr by elements; reallocArray keeping the contents; the 0 variants' one more element, its
-- terminator written and found; withArray and its kin over a block alloca gives, which an exception passes;
-- copyArray, and moveArray over overlapping areas both ways; and a long array read in constant stack. GHC 9.4.7
-- prints the same.
module Main (main) where

import Data.Int (Int16, Int32)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc (free)
import Foreign.Marshal.Array
import System.IO.Error (catch, ioeGetErrorString)

main :: IO ()
main = do
  -- newArray, peekArray and pokeArray
  p <- newArray [1, -2, 3, 40000 :: Int32]
  peekArray 4 p >>= print
  peekArray 0 p >>= print
  peekArray (-1) p >>= print
  print (advancePtr p 3 `minusPtr` p, advancePtr p (-1) `minusPtr` p)
  peek (advancePtr p 2) >>= print
  pokeArray p [7, 8]
  peekArray 4 p >>= print
  q <- reallocArray p 8
  pokeArray (advancePtr q 4) [5, 6, 7, 8]
  peekArray 8 q >>= print
  free q
  m <- mallocArray 3 :: IO (Ptr Double)
  mapM_ (\i -> pokeElemOff m i (fromIntegral i / 4)) [0 .. 2]
  peekArray 3 m >>= print
  free m
  -- the 0 variants: one more element, the terminator
  z <- newArray0 0 [104, 105, 33 :: Word8]
  lengthArray0 0 z >>= print
  peekArray0 0 z >>= print
  peekArray 4 z >>= print
  z' <- reallocArray0 z 5
  pokeArray0 0 z' [1, 2, 3, 4, 5]
  peekArray0 0 z' >>= print
  free z'
  m0 <- mallocArray0 2 :: IO (Ptr Int16)
  pokeArray0 (-1) m0 [10, 20]
  peekArray 3 m0 >>= print
  lengthArray0 20 m0 >>= print
  free m0
  -- withArray and its kin, allocaArray and allocaArray0
  withArray "abc" (peekArray 3) >>= print
  withArrayLen [1.5, 2.5 :: Float] (\n s -> peekArray n s >>= \xs -> return (n, xs)) >>= print
  withArray0 '\0' "hello" (lengthArray0 '\0') >>= print
  withArrayLen0 (0 :: Int) [3, 2, 1] (\n s -> peekArray (n + 1) s >>= \xs -> return (n, xs)) >>= print
  withArray ([] :: [Int]) (\s -> return (s /= nullPtr)) >>= print
  allocaArray 5 (\a -> pokeArray a [1 .. 5 :: Int] >> peekArray 5 a) >>= print
  allocaArray0 3 (\a -> pokeArray0 maxBound a [1, 2, 3 :: Int] >> peekArray0 maxBound a) >>= print
  withArray [1, 2 :: Int] (\_ -> ioError (userError "raised in withArray")) `catch` (putStrLn . ioeGetErrorString)
  -- copyArray, then moveArray forward and back over its own elements
  withArray [1 .. 8 :: Int16] $ \src ->
    allocaArray 8 $ \dst -> do
      copyArray dst src 8
      peekArray 8 dst >>= print
      moveArray (advancePtr src 2) src 5
      peekArray 8 src >>= print
      moveArray src (advancePtr src 3) 5
      peekArray 8 src >>= print
  -- a long array
  l <- newArray [1 .. 20000 :: Int]
  xs <- peekArray 20000 l
  print (length xs, sum xs, last xs)
  free l
