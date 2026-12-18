-- rows: lex.modid.hier lex.qual.hier lex.qual.hier.con
-- Report 2010 2.4 and 5: modid -> {conid .} conid. The module Data.Thing is the file Data/Thing.hs (D18), and with
-- `import qualified Data.Thing as T.Thing`, `T.Thing.twice` is one qvarid, `T.Thing.Box` one qconid and
-- `Data.Thing.<+>` one qvarsym, each qualified by a dotted module name.
module Main (main) where

import qualified Data.Thing as T.Thing
import qualified Data.Thing
import Data.Thing (thing)

main :: IO ()
main = print (thing, T.Thing.twice 21, T.Thing.unbox (T.Thing.Box 'x'), 1 Data.Thing.<+> 2)
