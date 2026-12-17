-- Foreign.Marshal's four modules over C (the haskell2010 roadmap's M16): an array that withArrayLen marshals sorted
-- in place by C's qsort with a Haskell comparator; C's frexp writing through the pointer with gives, made a pure
-- function by unsafeLocalState; a C string of newArray0's read back by C's strlen and peekArray0; copyArray and
-- moveArray, C's memcpy and memmove, between blocks of allocaArray and malloc; C's results checked by throwIfNeg and
-- throwIfNull; maybeWith's nullPtr given to C; and the identities of Rune's foreign layer that alloca's blocks take
-- all released afterwards, an exception's way out among them. Each way prints the same: compiled to both VMs and on
-- Core's interpreter.
module Main (main) where

import Data.Int (Int16, Int32, Int64)
import Data.Word (Word8)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal
import Foreign.C.Types (CInt(..), CSize(..), CTime(..))
import System.IO.Error (catch)
import FfiProbe (liveResources)

type Cmp = Ptr Int32 -> Ptr Int32 -> IO CInt
foreign import ccall "stdlib.h qsort" c_qsort :: Ptr Int32 -> CSize -> CSize -> FunPtr Cmp -> IO ()
foreign import ccall "wrapper" mkCmp :: Cmp -> IO (FunPtr Cmp)
foreign import ccall unsafe "math.h frexp" c_frexp :: Double -> Ptr CInt -> IO Double
foreign import ccall unsafe "string.h strlen" c_strlen :: Ptr Word8 -> IO CSize
foreign import ccall unsafe "string.h strchr" c_strchr :: Ptr Word8 -> CInt -> IO (Ptr Word8)
foreign import ccall unsafe "stdlib.h abs" c_abs :: CInt -> IO CInt
foreign import ccall unsafe "string.h strcmp" c_strcmp :: Ptr Word8 -> Ptr Word8 -> IO CInt
foreign import ccall unsafe "time.h time" c_time :: Ptr CTime -> IO CTime

compareInt32 :: Cmp
compareInt32 a b = do
  x <- peek a
  y <- peek b
  return (fromIntegral (fromEnum (compare x y)) - 1)

frexp :: Double -> (Double, CInt)
frexp x = unsafeLocalState (with 0 (\e -> c_frexp x e >>= \m -> peek e >>= \n -> return (m, n)))

main :: IO ()
main = do
  -- qsort over withArrayLen's array
  cmp <- mkCmp compareInt32
  sorted <- withArrayLen [5, -3, 9, 1, 7, -2, 8] (\n p -> c_qsort p (fromIntegral n) 4 cmp >> peekArray n p)
  print sorted
  freeHaskellFunPtr cmp
  -- frexp through with, pure
  print (map frexp [1, 8, 0.375, -40])
  -- a C string of newArray0, read by C
  s <- newArray0 0 (map (fromIntegral . fromEnum) "marshal")
  c_strlen s >>= print
  r <- c_strchr s (fromIntegral (fromEnum 's'))
  print (r `minusPtr` s)
  peekArray0 0 r >>= print . map (toEnum . fromIntegral :: Word8 -> Char)
  free s
  -- copyArray and moveArray: memcpy and memmove
  m <- mallocArray 6 :: IO (Ptr Int64)
  pokeArray m [10, 20, 30, 40, 50, 60]
  copied <- allocaArray 6 (\a -> copyArray a m 6 >> moveArray (advancePtr a 1) a 4 >> peekArray 6 a)
  print copied
  moveBytes m (m `plusPtr` 16) 32
  peekArray 6 m >>= print
  free m
  -- C's results through throwIfNeg and throwIfNull
  throwIfNeg (\n -> "negative " ++ show n) (c_abs (-12)) >>= print
  throwIfNeg_ (const "strcmp: less") (withArray0 0 [97] (\a -> withArray0 0 [98] (c_strcmp a)))
    `catch` (\e -> putStrLn ("raised: " ++ show e))
  void (throwIfNull "no such character" (withArray0 0 [104, 105] (\p -> c_strchr p 122)))
    `catch` (\e -> putStrLn ("raised: " ++ show e))
  -- maybeWith: nullPtr to time(), a pointer to it
  t0 <- maybeWith with (Nothing :: Maybe CTime) c_time
  t1 <- maybeWith with (Just 0) (\p -> c_time p >>= \t -> peek p >>= \u -> return (t == u))
  print (t0 > 1000000000, t1)
  -- the identities alloca takes: all released, an exception's way out among them
  liveA <- liveResources
  withArray [1, 2, 3 :: Int] (\_ -> ioError (userError "out of withArray")) `catch` (\e -> putStrLn ("raised: " ++ show e))
  allocaArray 4 (\a -> pokeArray a [1, 2, 3, 4 :: Int16] >> peekArray 4 a) >>= print
  liveB <- liveResources
  print (liveB - liveA)
