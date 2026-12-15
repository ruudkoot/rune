{-# LANGUAGE Haskell2010, NoMultilineStrings #-}
-- MultilineStrings on by -X, off by the header, the last step: `""""""` is
-- three empty strings, here three patterns.
module Main (main) where

g :: String -> String -> String -> Int
g """""" = 3

main :: IO ()
main = print (g "" "" "")
