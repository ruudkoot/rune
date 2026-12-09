-- rows: mod.imp.list.trailing mod.imp.empty mod.imp.as.varid mod.imp.qualified.varid mod.imp.hiding.varid
-- Report 2010 5.2, 5.3: an export list and an import list may end with a comma; an import declaration may be empty; as,
-- qualified and hiding are varids, special only in an import declaration. Haskell 2010's copy of
-- tests/hs/accept/mod.exp.trailing, Data.Char for 98's Char, which keeps 98's program from 2010.
module Main (main,) where { ; import Data.Char (ord,) ; ; import qualified Data.Char as C hiding (chr) ;
as :: Int ; as = 1 ; qualified :: Int ; qualified = 2 ; hiding :: Int ; hiding = 3 ;
main :: IO () ; main = print (as + qualified + hiding + ord 'a') }
