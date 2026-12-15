{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- GHC defaults RealFloat for b alone and gives r f's type; rhc's group has one context (R21), so RealFloat of
-- r's variable, which b's type lacks, is defaulted for the group, a Double, and f's signature is refused.
-- Without the name Rule 1 keeps the group monomorphic and this prints (1.7881393e-7,3.3306690738754696e-16)
f :: RealFloat a => Integer -> a
f m = r
  where b = floatDigits r
        r = encodeFloat m (negate b)
main :: IO ()
main = print (f 3 :: Float, f 3 :: Double)
