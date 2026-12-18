{-# LANGUAGE Haskell2010, MultiParamTypeClasses, FlexibleContexts #-}
module Main (main) where
import Conv

same :: Convert a b => a -> b -> b -> Bool
same x y z = convert x == y && y == z

-- no instance matches `Convert [a] b` yet: its context is inferred
twice x = convert [x, x]

main :: IO ()
main = do
  print (convert (3 :: Int) :: Bool)
  print (convert "four" :: Int)
  print (convert [0, 1 :: Int] :: [Bool])
  putStrLn (describe "hello")
  putStrLn (describe [True, False])
  putStrLn (showSource (7 :: Int) False)
  print (same (2 :: Int) True True)
  print (twice (0 :: Int) :: [Bool])
