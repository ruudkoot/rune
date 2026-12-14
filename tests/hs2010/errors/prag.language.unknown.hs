{-# LANGUAGE Haskell2010, FooBar #-}
-- Report 2010 12.3: a language feature the implementation does not recognise makes any use of the file fail with an
-- error: FooBar is no name rhc knows.
module Main (main) where

main :: IO ()
main = print 1
