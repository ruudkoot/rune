-- Report 2010 12.3: LANGUAGE is a file-header pragma, before the module keyword; any number of file-header pragmas,
-- with comments before (these lines and the block below), between and after them.
{- a block
   comment -}
{-# LANGUAGE Haskell2010 #-} -- a comment after the first
{-# LANGUAGE
      PatternGuards #-}
{- and one between the pragmas and the module -}
{-# LANGUAGE EmptyDataDecls #-}
module Main (main) where

data Void

main :: IO ()
main = print (case Just (2 :: Int) of { m | Just n <- m, n > 1 -> n; _ -> 0 })
