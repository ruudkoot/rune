{-# LANGUAGE Haskell2010 #-}
-- a client without RankNTypes: it writes no polytype, and passes its
-- arguments to the imported ones'
module Main (main) where
import Poly

three :: Nat
three = case two of Nat n -> Nat (\s z -> s (n s z))

main :: IO ()
main = do
  print (both id)
  print (toInt two, toInt three)
  putStrLn (showAll (\x -> "<" ++ show x ++ ">") 4 False)
  print (konst 1 'k', both (konst 2))
  print (twice (+ 3) (1 :: Int), twice not True)
