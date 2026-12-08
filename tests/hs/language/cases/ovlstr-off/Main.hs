-- X1's probe (results/E6/X1-probes/ovlstr.hs) without OverloadedStrings: a
-- string literal is a String, and C's instance at lists takes it (3)
module Main where
class C a where
  c :: a -> Int
instance C [b] where
  c = length
main :: IO ()
main = print (c "abc")
