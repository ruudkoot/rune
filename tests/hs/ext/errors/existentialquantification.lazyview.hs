-- ExistentialQuantification under M19f's patterns: a lazy pattern whose
-- view takes an existential constructor apart is refused as a lazy
-- pattern of one is; GHC 9.4.7 refuses it too ("An existential or GADT
-- data constructor cannot be used inside a lazy (~) pattern").
module Main (main) where

data T = forall a. Show a => MkT a

wrap :: Int -> T
wrap = MkT

f :: Int -> String
f ~(wrap -> MkT x) = show x

main :: IO ()
main = putStrLn (f 1)
