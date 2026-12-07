-- Without BlockArguments a `do` block is an argument only in parentheses
-- (3.3's fexp takes aexps).
-- GHC 9.4.7 refuses it too.
module Main (main) where

when' :: Bool -> IO () -> IO ()
when' b act = if b then act else return ()

main :: IO ()
main = when' True do
  putStrLn "in a do block"
