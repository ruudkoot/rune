-- Report 2010 16: module Data.Char exports GeneralCategory, with its thirty constructors: an import that lists the
-- type and each constructor compiles, and each is used.
module Main (main) where

import Data.Char (GeneralCategory (UppercaseLetter, LowercaseLetter, TitlecaseLetter, ModifierLetter, OtherLetter,
                                   NonSpacingMark, SpacingCombiningMark, EnclosingMark, DecimalNumber, LetterNumber,
                                   OtherNumber, ConnectorPunctuation, DashPunctuation, OpenPunctuation,
                                   ClosePunctuation, InitialQuote, FinalQuote, OtherPunctuation, MathSymbol,
                                   CurrencySymbol, ModifierSymbol, OtherSymbol, Space, LineSeparator,
                                   ParagraphSeparator, Control, Format, Surrogate, PrivateUse, NotAssigned))

categories :: [GeneralCategory]
categories = [UppercaseLetter, LowercaseLetter, TitlecaseLetter, ModifierLetter, OtherLetter, NonSpacingMark,
              SpacingCombiningMark, EnclosingMark, DecimalNumber, LetterNumber, OtherNumber, ConnectorPunctuation,
              DashPunctuation, OpenPunctuation, ClosePunctuation, InitialQuote, FinalQuote, OtherPunctuation,
              MathSymbol, CurrencySymbol, ModifierSymbol, OtherSymbol, Space, LineSeparator, ParagraphSeparator,
              Control, Format, Surrogate, PrivateUse, NotAssigned]

main :: IO ()
main = return ()
