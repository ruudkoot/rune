-- rows: lib.datachar.data.char lib.datachar.inst.boundedchar lib.datachar.inst.enumchar lib.datachar.inst.eqchar lib.datachar.inst.ixchar lib.datachar.inst.ordchar lib.datachar.inst.readchar lib.datachar.inst.showchar lib.datachar.type.string lib.datachar.export.isletter lib.datachar.export.ismark lib.datachar.export.isnumber lib.datachar.export.ispunctuation lib.datachar.export.isseparator lib.datachar.export.issymbol lib.datachar.isletter lib.datachar.ismark lib.datachar.isnumber lib.datachar.ispunctuation lib.datachar.isseparator lib.datachar.issymbol lib.datachar.export.isasciilower lib.datachar.export.isasciiupper lib.datachar.isasciilower lib.datachar.isasciiupper lib.datachar.data.generalcategory lib.datachar.export.generalcategory.h2010 lib.datachar.inst.boundedgeneralcategory lib.datachar.inst.enumgeneralcategory lib.datachar.inst.eqgeneralcategory lib.datachar.inst.ixgeneralcategory lib.datachar.inst.ordgeneralcategory lib.datachar.inst.readgeneralcategory lib.datachar.inst.showgeneralcategory lib.datachar.export.totitle lib.datachar.totitle
-- Report 2010 16: Data.Char exports Char and String with Char's instances, GeneralCategory with its constructors in
-- the Report's order and its instances, generalCategory, the predicates over it, isAsciiUpper and isAsciiLower, and
-- toTitle, each with the meaning its prose gives, taken through `C.` so that they are Data.Char's exports.
module Main (main) where

import qualified Data.Char as C
import Data.Ix (range, index, inRange)

main :: IO ()
main = do
  let s = "a" :: C.String
      c = 'x' :: C.Char
  print (minBound :: C.Char, fromEnum (maxBound :: C.Char), succ c, [c .. 'z'], c == 'x', c < 'y', compare c 'a')
  print (range ('a', 'd'), index ('a', 'z') c, inRange ('a', 'f') c, read "'q'" :: C.Char, show '\n', s)
  print (map C.generalCategory "Aa\x01C5\x02B0\x05D0\x0300\x0903\x20DD\&0\x2160\xBD_-([)\xAB\xBB!+$^\xA9 \x2028\x2029\n\xAD")
  print (C.generalCategory '\xD800', C.generalCategory '\xE000', C.generalCategory '\x0378')
  print ([minBound .. maxBound :: C.GeneralCategory] == [C.UppercaseLetter .. C.NotAssigned], length [C.UppercaseLetter ..])
  print (map fromEnum [C.UppercaseLetter, C.Space, C.NotAssigned], toEnum 8 :: C.GeneralCategory, succ C.Control)
  print (C.Format == C.Format, C.Format < C.Surrogate, maximum [C.Space, C.Control], read "MathSymbol" :: C.GeneralCategory)
  print (range (C.LowercaseLetter, C.ModifierLetter), index (C.UppercaseLetter, C.NotAssigned) C.Space,
         inRange (C.Space, C.Control) C.Format)
  print (map C.isLetter "a1 \x05D0", map C.isMark "a\x0300\x0903", map C.isNumber "1\x2160\xBD\&a")
  print (map C.isPunctuation "_-([)\xAB!a", map C.isSymbol "+$^\xA9\&a", map C.isSeparator " \x2028\x2029\na")
  print (map C.isAsciiUpper "AZaz\xC0", map C.isAsciiLower "AZaz\xE0")
  print (map C.toTitle "az\x01C4\x01C5\x01C6\x10D0", map C.toUpper "\x01C6\x10D0")
