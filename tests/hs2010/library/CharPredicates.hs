-- Data.Char's predicates over every code point (the haskell2010 roadmap's M13; D26): each as chapter 16 gives it, over
-- generalCategory: isUpper is Lu or Lt (16.1), isAlpha is isLetter, isAlphaNum letters and numbers (the prose, not
-- base's marks: D26), isPrint all but Zl, Zp and the C categories, isControl Cc; isSpace is Unicode's White_Space
-- property (D26's (ii)), so true of U+0085, U+2028 and U+2029, where GHC's base answers false (E1's n07a_isspace).
-- Prints, for each predicate, the code points where it disagrees with its definition (none), then isSpace's set, and
-- toTitle against toUpper at eight code points. It runs on the VM, compiled at -O2: Core's interpreter takes too long
-- over the 1,114,112 code points.
module Main (main) where

import Data.Char

-- Unicode's White_Space (PropList.txt), 25 code points, unchanged since Unicode 6.3
whiteSpace :: [Char]
whiteSpace = ['\x09' .. '\x0d'] ++ ['\x20', '\x85', '\xa0', '\x1680'] ++ ['\x2000' .. '\x200a']
             ++ ['\x2028', '\x2029', '\x202f', '\x205f', '\x3000']

letter, mark, number, punctuation, symbol, separator, unprintable :: [GeneralCategory]
letter      = [UppercaseLetter, LowercaseLetter, TitlecaseLetter, ModifierLetter, OtherLetter]
mark        = [NonSpacingMark, SpacingCombiningMark, EnclosingMark]
number      = [DecimalNumber, LetterNumber, OtherNumber]
punctuation = [ConnectorPunctuation, DashPunctuation, OpenPunctuation, ClosePunctuation, InitialQuote, FinalQuote,
               OtherPunctuation]
symbol      = [MathSymbol, CurrencySymbol, ModifierSymbol, OtherSymbol]
separator   = [Space, LineSeparator, ParagraphSeparator]
unprintable = [LineSeparator, ParagraphSeparator, Control, Format, Surrogate, PrivateUse, NotAssigned]

-- each predicate, and its definition over the code point and its category
checks :: [(String, Char -> Bool, Char -> GeneralCategory -> Bool)]
checks =
  [ ("isControl", isControl, \_ g -> g == Control)
  , ("isSpace", isSpace, \c _ -> c `elem` whiteSpace)
  , ("isLower", isLower, \_ g -> g == LowercaseLetter)
  , ("isUpper", isUpper, \_ g -> g `elem` [UppercaseLetter, TitlecaseLetter])
  , ("isAlpha", isAlpha, \_ g -> g `elem` letter)
  , ("isAlphaNum", isAlphaNum, \_ g -> g `elem` (letter ++ number))
  , ("isPrint", isPrint, \_ g -> not (g `elem` unprintable))
  , ("isDigit", isDigit, \c _ -> c >= '0' && c <= '9')
  , ("isOctDigit", isOctDigit, \c _ -> c >= '0' && c <= '7')
  , ("isHexDigit", isHexDigit, \c _ -> c `elem` "0123456789abcdefABCDEF")
  , ("isLetter", isLetter, \_ g -> g `elem` letter)
  , ("isMark", isMark, \_ g -> g `elem` mark)
  , ("isNumber", isNumber, \_ g -> g `elem` number)
  , ("isPunctuation", isPunctuation, \_ g -> g `elem` punctuation)
  , ("isSymbol", isSymbol, \_ g -> g `elem` symbol)
  , ("isSeparator", isSeparator, \_ g -> g `elem` separator)
  , ("isAscii", isAscii, \c _ -> c < '\x80')
  , ("isLatin1", isLatin1, \c _ -> c < '\x100')
  , ("isAsciiUpper", isAsciiUpper, \c _ -> c >= 'A' && c <= 'Z')
  , ("isAsciiLower", isAsciiLower, \c _ -> c >= 'a' && c <= 'z')
  ]

-- one pass over the code points, each one's category asked once: the code points where a predicate disagrees with
-- its definition (the first 200, by predicate), and those isSpace holds of
scan :: Int -> Int -> [(Int, Int)] -> [Int] -> ([(Int, Int)], [Int])
scan i n bad spaces
  | i > 0x10FFFF = (reverse bad, reverse spaces)
  | otherwise =
      let c = toEnum i
          g = generalCategory c
          wrong = [(k, i) | (k, (_, p, q)) <- zip [0 ..] checks, p c /= q c g]
          n' = n + length wrong
          bad' = if null wrong || n >= 200 then bad else reverse wrong ++ bad
          spaces' = if isSpace c then i : spaces else spaces
      in n' `seq` bad' `seq` spaces' `seq` scan (i + 1) n' bad' spaces'

main :: IO ()
main = do
  let (bad, spaces) = scan 0 0 [] []
  mapM_ (\(k, (name, _, _)) -> putStrLn (name ++ ": " ++ show (take 5 [i | (j, i) <- bad, j == k])))
        (zip [0 :: Int ..] checks)
  putStrLn ("isSpace holds of " ++ show spaces)
  putStrLn ("U+0085, U+2028, U+2029: " ++ show (map isSpace "\x85\x2028\x2029"))
  -- toTitle, Unicode's simple title case: U+01C4, U+01C5 and U+01C6 all U+01C5; Georgian's U+10D0 itself, where its
  -- upper case is U+1C90
  putStrLn ("toTitle: " ++ show (map (fromEnum . toTitle) "az\x01C4\x01C5\x01C6\x10D0\x1F80\xDF"))
  putStrLn ("toUpper: " ++ show (map (fromEnum . toUpper) "az\x01C4\x01C5\x01C6\x10D0\x1F80\xDF"))
