-- X1's probe (results/E6/X1-probes/strictdata.hs) without StrictData: T's
-- field is lazy, and f never evaluates it (1)
module Main where
data T = T Int
f :: T -> Int
f (T _) = 1
main :: IO ()
main = print (f (T undefined))
