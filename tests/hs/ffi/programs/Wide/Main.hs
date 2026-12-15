-- Int64 and Word64, 8.4.2's basic foreign types of 64 bits, passed to C and back whole (the haskell2010 roadmap's M16,
-- where M15 refused them), and the 63-bit Int and Word through memory by the lead's ruling (docs/rhc.md): a peek of 64
-- stored bits into an Int or a Word wraps modulo 2^63, as Int's arithmetic does, and a poke writes the 63-bit value
-- sign-extended (zero-extended for Word), so that poke then peek is the identity. A callback of 64-bit arguments and
-- results, and of a pointer argument and result, through a wrapper's FunPtr called by a dynamic import.
module Main (main) where

import Data.Int (Int64)
import Data.Word (Word, Word64)
import Foreign.Ptr
import Foreign.Storable
import Foreign.Marshal.Alloc
import Foreign.C.Types (CSize(..))

foreign import ccall "stdlib.h llabs" llabs64 :: Int64 -> Int64
foreign import ccall "stdlib.h llabs" llabsInt :: Int -> Int
foreign import ccall "sys/auxv.h getauxval" getauxval :: Word64 -> IO Word64
foreign import ccall "string.h memcpy" memcpy :: Ptr a -> Ptr b -> CSize -> IO (Ptr a)

type Mix = Int64 -> Word64 -> IO Word64
foreign import ccall "wrapper" mkMix :: Mix -> IO (FunPtr Mix)
foreign import ccall "dynamic" callMix :: FunPtr Mix -> Mix

type Step = Ptr Word64 -> Int -> IO (Ptr Word64)
foreign import ccall "wrapper" mkStep :: Step -> IO (FunPtr Step)
foreign import ccall "dynamic" callStep :: FunPtr Step -> Step

main :: IO ()
main = do
  -- llabs of 64 bits: past 2^62 and at Int64's extremes
  print (llabs64 (-9223372036854775807), llabs64 (-4611686018427387905), llabs64 9223372036854775807)
  -- an Int's 63 bits sign-extended to C's 64, and C's 64 bits back modulo 2^63
  print (llabsInt (-4611686018427387904), llabsInt 4611686018427387903)
  getauxval 6 >>= print   -- AT_PAGESZ
  -- Storable's round trips at 64 bits
  p <- mallocBytes 32 :: IO (Ptr Word64)
  poke p 18446744073709551615
  poke (castPtr p `plusPtr` 8) (minBound :: Int64)
  a <- peek p
  b <- peekByteOff p 8 :: IO Int64
  print (a, b)
  -- the ruling: an Int and a Word poked then peeked are themselves
  mapM_ (\n -> poke (castPtr p) n >> (peek (castPtr p) :: IO Int) >>= \m -> print (n, m == n))
        [minBound, -1, 0, 1, maxBound :: Int]
  mapM_ (\w -> poke (castPtr p) w >> (peek (castPtr p) :: IO Word) >>= \v -> print (w, v == w))
        [0, 1, maxBound :: Word]
  -- and their 64 bits: an Int's sign-extended, a Word's zero-extended
  poke (castPtr p) (minBound :: Int) >> (peek p >>= print)
  poke (castPtr p) (maxBound :: Word) >> (peek p >>= print)
  -- a value of C's past 2^62, copied by memcpy, peeked as an Int and a Word: modulo 2^63
  poke (p `plusPtr` 16) (4611686018427387911 :: Word64)
  _ <- memcpy p (p `plusPtr` 16) 8
  (peek (castPtr p) :: IO Int) >>= print
  poke (p `plusPtr` 16) (9223372036854775813 :: Word64)
  _ <- memcpy p (p `plusPtr` 16) 8
  (peek (castPtr p) :: IO Int) >>= print
  (peek (castPtr p) :: IO Word) >>= print
  -- a callback of 64-bit arguments and result
  mix <- mkMix (\i w -> return (fromIntegral i * 2 + w))
  callMix mix (-3) 18446744073709551615 >>= print
  callMix mix 4611686018427387905 1 >>= print
  freeHaskellFunPtr mix
  -- a callback given a pointer and giving one: the element's address after the one it is given
  step <- mkStep (\q k -> peekElemOff q k >>= \v -> print v >> return (q `plusPtr` 8))
  poke p 7 >> pokeElemOff p 1 8
  q <- callStep step p 1
  print (q `minusPtr` p)
  r <- callStep step q 0
  print (r `minusPtr` p)
  freeHaskellFunPtr step
  free p
