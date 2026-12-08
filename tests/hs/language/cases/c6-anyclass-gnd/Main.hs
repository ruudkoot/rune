module Main (main) where
class C a where
  c :: a -> String
  c _ = "default"
instance C Int where
  c _ = "int"
newtype N = N Int deriving (C)
main :: IO ()
main = putStrLn (c (N 1))
