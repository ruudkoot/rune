-- rows: lib.databits.inst.bitsinteger
-- Report 2010 15: Integer's Bits, two's complement of unbounded width: .&., .|., xor, the shifts, testBit,
-- complement, setBit and clearBit over 240 pairs of Integers of every size to 256 bits and both signs, from a fixed
-- stream; GHC 9.4.7 prints the same 240 lines.
module Main (main) where

import Data.Bits

-- a deterministic stream of Integers of every size and sign
lcg :: Integer -> Integer
lcg s = (s * 6364136223846793005 + 1442695040888963407) `mod` 18446744073709551616

values :: [Integer]
values = go 12345 (300 :: Int)
  where go _ 0 = []
        go s n = let s1 = lcg s; s2 = lcg s1; s3 = lcg s2
                     size = fromInteger (s1 `mod` 5)
                     mag = foldr (\k acc -> acc * 18446744073709551616 + k) 0 (take size (iterate lcg s2))
                     v = if s3 `mod` 2 == 0 then mag else negate mag - s3 `mod` 7
                 in v : go s3 (n - 1)

main :: IO ()
main = do
  let pairs = zip values (drop 1 values)
  mapM_ (\(x, y) -> print (x .&. y, x .|. y, x `xor` y)) (take 120 pairs)
  mapM_ (\(x, i) -> print (x `shiftL` i, x `shiftR` i, x `shift` (negate i), testBit x i, complement x, setBit x i, clearBit x i))
        (take 120 (zip values (map (\v -> fromInteger (v `mod` 150)) (drop 7 values))))
