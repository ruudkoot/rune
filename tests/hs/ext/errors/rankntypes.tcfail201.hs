-- GHC's testsuite, typecheck/should_fail/tcfail201, one of the 17 of the haskell2010
-- roadmap's E12 for RankNTypes (T5). GHC refuses it: "Couldn't match expected type `a' with actual type `HsDoc id0'".
{-# LANGUAGE RankNTypes #-}


-- Claus reported by email that
-- GHCi, version 6.9.20080217 loops on this program
-- http://www.haskell.org/pipermail/cvs-ghc/2008-June/043173.html
-- So I'm adding it to the test suite so that we'll see it if it happens again

module Foo where

data HsDoc id
  = DocEmpty
  | DocParagraph (HsDoc id)

gfoldl' :: (forall a b . c (a -> b) -> a -> c b) -> (forall g . g -> c g) -> a -> c a
gfoldl' k z hsDoc = case hsDoc of
                          DocEmpty                  -> z DocEmpty
--                        (DocParagraph hsDoc)      -> z DocParagraph `k` hsDoc





