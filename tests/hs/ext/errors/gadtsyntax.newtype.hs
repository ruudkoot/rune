-- GADTSyntax: a `newtype` of two constructors; GHC 9.4.7 refuses it too.
module Main (main) where

newtype N a where
  A :: a -> N a
  B :: a -> N a

main :: IO ()
main = print 1
