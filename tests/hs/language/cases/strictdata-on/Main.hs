{-# LANGUAGE StrictData #-}
-- X1's probe under StrictData: T's field is strict, so `T undefined` is a
-- bottom, as GHC's is ("Prelude.undefined")
module Main where
data T = T Int
f :: T -> Int
f (T _) = 1
main :: IO ()
main = print (f (T undefined))
