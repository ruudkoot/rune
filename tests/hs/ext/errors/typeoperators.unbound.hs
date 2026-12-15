-- TypeOperators: an operator of a type is a name in scope like any other;
-- one no module declares is refused. GHC 9.4.7 refuses it too.
module Main (main) where

pair :: Int :-: Bool
pair = undefined

main :: IO ()
main = return ()
