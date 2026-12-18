-- Report 2010 2.4: modid -> {conid .} conid, so `M.Just.negate` is the variable `negate` qualified by the module
-- name `M.Just`, one lexeme, where Haskell 98 reads the constructor `M.Just`, then `.`, then `negate`
-- (tests/hs/accept/lex.qual.twodots); and `M.Just.Just` is the constructor `Just` qualified by it.
module Main (main) where

import qualified Prelude as M.Just
import Prelude

main :: IO ()
main = print (M.Just.negate 1 :: Int, M.Just.Just 'x')
