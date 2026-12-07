{-# LANGUAGE Haskell2010, NoPostfixOperators #-}
-- PostfixOperators on by -X, off by the header, the last step.
module Main (main) where

op :: Int -> Int -> Int
op a = a `seq` id

-- 3.5's left section, a function, which `seq` passes
main :: IO ()
main = putStrLn (((undefined :: Int) `op`) `seq` "whnf")
