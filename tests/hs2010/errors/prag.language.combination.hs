{-# LANGUAGE Haskell2010, Trustworthy #-}
{-# LANGUAGE Unsafe #-}
-- Report 2010 12.3: a combination of features the implementation cannot support fails with an error: Safe Haskell's
-- Trustworthy and Unsafe exclude each other.
module Main (main) where

main :: IO ()
main = print 1
