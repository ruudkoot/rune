-- Module Data.Char, chapter 16 of the Haskell 2010 Report, which prints no
-- code for it: rhc's library of Haskell 98's Char, with 2010's changes and
-- base 4.3's predicates over the general category, as provenance.tsv says.
-- A modified version of the Report and of 98's code, which does not define
-- Haskell 2010: LICENSE says what was changed.

module Data.Char (
    Char, String,
    isControl, isSpace, isLower, isUpper, isAlpha, isAlphaNum, isPrint,
    isDigit, isOctDigit, isHexDigit,
    isLetter, isMark, isNumber, isPunctuation, isSymbol, isSeparator,
    isAscii, isLatin1, isAsciiUpper, isAsciiLower,
    GeneralCategory(UppercaseLetter, LowercaseLetter, TitlecaseLetter,
                    ModifierLetter, OtherLetter, NonSpacingMark,
                    SpacingCombiningMark, EnclosingMark, DecimalNumber,
                    LetterNumber, OtherNumber, ConnectorPunctuation,
                    DashPunctuation, OpenPunctuation, ClosePunctuation,
                    InitialQuote, FinalQuote, OtherPunctuation, MathSymbol,
                    CurrencySymbol, ModifierSymbol, OtherSymbol, Space,
                    LineSeparator, ParagraphSeparator, Control, Format,
                    Surrogate, PrivateUse, NotAssigned),
    generalCategory,
    toUpper, toLower, toTitle,
    digitToInt,
    ord, chr,
    showLitChar, lexLitChar, readLitChar,
    intToDigit
    ) where

import Numeric (readDec, readOct, lexDigits, readHex)
import UnicodePrims (primUnicodeGeneralCategory, primUnicodeIsWhiteSpace,
                     primUnicodeToUpper, primUnicodeToLower, primUnicodeToTitle)
                     -- the runtime's (CoreRuntime), lib/unicode's tables

-- The general categories of Unicode, "in the order they are listed in the
-- Unicode standard" (16.2), which is lib/unicode's and the runtime's
-- numbering, 0 for Lu to 29 for Cn. Its Ix instance is Data.Ix's, so that
-- Data.Ix stays out of the Prelude's unit (D23).
data GeneralCategory
   = UppercaseLetter       -- Lu: Letter, Uppercase
   | LowercaseLetter       -- Ll: Letter, Lowercase
   | TitlecaseLetter       -- Lt: Letter, Titlecase
   | ModifierLetter        -- Lm: Letter, Modifier
   | OtherLetter           -- Lo: Letter, Other
   | NonSpacingMark        -- Mn: Mark, Non-Spacing
   | SpacingCombiningMark  -- Mc: Mark, Spacing Combining
   | EnclosingMark         -- Me: Mark, Enclosing
   | DecimalNumber         -- Nd: Number, Decimal
   | LetterNumber          -- Nl: Number, Letter
   | OtherNumber           -- No: Number, Other
   | ConnectorPunctuation  -- Pc: Punctuation, Connector
   | DashPunctuation       -- Pd: Punctuation, Dash
   | OpenPunctuation       -- Ps: Punctuation, Open
   | ClosePunctuation      -- Pe: Punctuation, Close
   | InitialQuote          -- Pi: Punctuation, Initial quote
   | FinalQuote            -- Pf: Punctuation, Final quote
   | OtherPunctuation      -- Po: Punctuation, Other
   | MathSymbol            -- Sm: Symbol, Math
   | CurrencySymbol        -- Sc: Symbol, Currency
   | ModifierSymbol        -- Sk: Symbol, Modifier
   | OtherSymbol           -- So: Symbol, Other
   | Space                 -- Zs: Separator, Space
   | LineSeparator         -- Zl: Separator, Line
   | ParagraphSeparator    -- Zp: Separator, Paragraph
   | Control               -- Cc: Other, Control
   | Format                -- Cf: Other, Format
   | Surrogate             -- Cs: Other, Surrogate
   | PrivateUse            -- Co: Other, Private Use
   | NotAssigned           -- Cn: Other, Not Assigned
   deriving (Eq, Ord, Enum, Bounded, Read, Show)

generalCategory :: Char -> GeneralCategory
generalCategory c = toEnum (primUnicodeGeneralCategory c)

-- Character-testing operations
isControl, isSpace, isLower, isUpper, isAlpha, isAlphaNum, isPrint,
 isDigit, isOctDigit, isHexDigit, isLetter, isMark, isNumber,
 isPunctuation, isSymbol, isSeparator, isAscii, isLatin1,
 isAsciiUpper, isAsciiLower :: Char -> Bool

isControl c              =  c < ' ' || c >= '\DEL' && c <= '\x9f'

-- Unicode's White_Space property (D26's (ii)): the five controls of the
-- text, the separators of category Zs, and U+0085, U+2028 and U+2029;
-- Latin-1's answered here, the rest by lib/unicode's table
isSpace c
  | c <= '\xff'          =  c == ' ' || c >= '\t' && c <= '\r' || c == '\x85' || c == '\xa0'
  | otherwise            =  primUnicodeIsWhiteSpace c

isLower c                =  generalCategory c == LowercaseLetter

isUpper c                =  case generalCategory c of
                              UppercaseLetter -> True
                              TitlecaseLetter -> True
                              _               -> False

isAlpha                  =  isLetter

-- letters and numbers, as the prose says, not base's marks too (D26)
isAlphaNum c             =  isLetter c || isNumber c

isPrint c                =  case generalCategory c of
                              LineSeparator      -> False
                              ParagraphSeparator -> False
                              Control            -> False
                              Format             -> False
                              Surrogate          -> False
                              PrivateUse         -> False
                              NotAssigned        -> False
                              _                  -> True

isDigit c                =  c >= '0' && c <= '9'

isOctDigit c             =  c >= '0' && c <= '7'

isHexDigit c             =  isDigit c || c >= 'A' && c <= 'F' ||
                                         c >= 'a' && c <= 'f'

isLetter c               =  case generalCategory c of
                              UppercaseLetter -> True
                              LowercaseLetter -> True
                              TitlecaseLetter -> True
                              ModifierLetter  -> True
                              OtherLetter     -> True
                              _               -> False

isMark c                 =  case generalCategory c of
                              NonSpacingMark       -> True
                              SpacingCombiningMark -> True
                              EnclosingMark        -> True
                              _                    -> False

isNumber c               =  case generalCategory c of
                              DecimalNumber -> True
                              LetterNumber  -> True
                              OtherNumber   -> True
                              _             -> False

isPunctuation c          =  case generalCategory c of
                              ConnectorPunctuation -> True
                              DashPunctuation      -> True
                              OpenPunctuation      -> True
                              ClosePunctuation     -> True
                              InitialQuote         -> True
                              FinalQuote           -> True
                              OtherPunctuation     -> True
                              _                    -> False

isSymbol c               =  case generalCategory c of
                              MathSymbol     -> True
                              CurrencySymbol -> True
                              ModifierSymbol -> True
                              OtherSymbol    -> True
                              _              -> False

isSeparator c            =  case generalCategory c of
                              Space              -> True
                              LineSeparator      -> True
                              ParagraphSeparator -> True
                              _                  -> False

isAscii c                =  c < '\x80'

isLatin1 c               =  c <= '\xff'

isAsciiUpper c           =  c >= 'A' && c <= 'Z'

isAsciiLower c           =  c >= 'a' && c <= 'z'


-- Digit conversion operations
digitToInt :: Char -> Int
digitToInt c
  | isDigit c            =  fromEnum c - fromEnum '0'
  | c >= 'a' && c <= 'f' =  fromEnum c - fromEnum 'a' + 10
  | c >= 'A' && c <= 'F' =  fromEnum c - fromEnum 'A' + 10
  | otherwise            =  error "Char.digitToInt: not a digit"

intToDigit :: Int -> Char
intToDigit i
  | i >= 0  && i <=  9   =  toEnum (fromEnum '0' + i)
  | i >= 10 && i <= 15   =  toEnum (fromEnum 'a' + i - 10)
  | otherwise            =  error "Char.intToDigit: not a digit"


-- Case-changing operations
toUpper :: Char -> Char
toUpper =  primUnicodeToUpper

toLower :: Char -> Char
toLower =  primUnicodeToLower

toTitle :: Char -> Char
toTitle =  primUnicodeToTitle

-- Character code functions
ord  :: Char -> Int
ord  =  fromEnum

chr  :: Int  -> Char
chr  =  toEnum

-- Text functions
readLitChar          :: ReadS Char
readLitChar ('\\':s) =  readEsc s
readLitChar (c:s)    =  [(c,s)]

readEsc          :: ReadS Char
readEsc ('a':s)  = [('\a',s)]
readEsc ('b':s)  = [('\b',s)]
readEsc ('f':s)  = [('\f',s)]
readEsc ('n':s)  = [('\n',s)]
readEsc ('r':s)  = [('\r',s)]
readEsc ('t':s)  = [('\t',s)]
readEsc ('v':s)  = [('\v',s)]
readEsc ('\\':s) = [('\\',s)]
readEsc ('"':s)  = [('"',s)]
readEsc ('\'':s) = [('\'',s)]
readEsc ('^':c:s) | c >= '@' && c <= '_'
                 = [(chr (ord c - ord '@'), s)]
readEsc s@(d:_) | isDigit d
                 = [(chr n, t) | (n,t) <- readDec s]
readEsc ('o':s)  = [(chr n, t) | (n,t) <- readOct s]
readEsc ('x':s)  = [(chr n, t) | (n,t) <- readHex s]
readEsc s@(c:_) | isUpper c
                 = let table = ('\DEL', "DEL") : asciiTab
                   in case [(c,s') | (c, mne) <- table,
                                     ([],s') <- [match mne s]]
                      of (pr:_) -> [pr]
                         []     -> []
readEsc _        = []

match                         :: (Eq a) => [a] -> [a] -> ([a],[a])
match (x:xs) (y:ys) | x == y  =  match xs ys
match xs     ys               =  (xs,ys)

showLitChar               :: Char -> ShowS
showLitChar c | c > '\DEL' =  showChar '\\' .
                              protectEsc isDigit (shows (ord c))
showLitChar '\DEL'         =  showString "\\DEL"
showLitChar '\\'           =  showString "\\\\"
showLitChar c | c >= ' '   =  showChar c
showLitChar '\a'           =  showString "\\a"
showLitChar '\b'           =  showString "\\b"
showLitChar '\f'           =  showString "\\f"
showLitChar '\n'           =  showString "\\n"
showLitChar '\r'           =  showString "\\r"
showLitChar '\t'           =  showString "\\t"
showLitChar '\v'           =  showString "\\v"
showLitChar '\SO'          =  protectEsc (== 'H') (showString "\\SO")
showLitChar c              =  showString ('\\' : asciiName c)

protectEsc p f             = f . cont
                             where cont s@(c:_) | p c = "\\&" ++ s
                                   cont s             = s

-- The names of the characters '\NUL' to ' ', a list where 98's code has an
-- Array, so that Data.Array stays out of the Prelude's unit (D23)
asciiTab :: [(Char, String)]
asciiTab = zip ['\NUL' .. ' ']
           ["NUL", "SOH", "STX", "ETX", "EOT", "ENQ", "ACK", "BEL",
            "BS",  "HT",  "LF",  "VT",  "FF",  "CR",  "SO",  "SI",
            "DLE", "DC1", "DC2", "DC3", "DC4", "NAK", "SYN", "ETB",
            "CAN", "EM",  "SUB", "ESC", "FS",  "GS",  "RS",  "US",
            "SP"]

asciiName :: Char -> String
asciiName c = case lookup c asciiTab of
                Just mne -> mne
                Nothing  -> error "Data.Char.showLitChar: no name"

lexLitChar          :: ReadS String
lexLitChar ('\\':s) =  map (prefix '\\') (lexEsc s)
        where
          lexEsc (c:s)     | c `elem` "abfnrtv\\\"'" = [([c],s)]
          lexEsc ('^':c:s) | c >= '@' && c <= '_'    = [(['^',c],s)]

          -- Numeric escapes, of a digit at least, as readEsc reads them (98's R154)
          lexEsc ('o':s@(d:_)) | isOctDigit d = [prefix 'o' (span isOctDigit s)]
          lexEsc ('x':s@(d:_)) | isHexDigit d = [prefix 'x' (span isHexDigit s)]
          lexEsc s@(d:_)   | isDigit d = [span isDigit s]

          -- A mnemonic of readEsc's table, the first that matches, as
          -- readEsc takes it (98's R154)
          lexEsc s@(c:_)   | isUpper c =
                             case [(mne,s') | mne <- "DEL" : map snd asciiTab,
                                              ([],s') <- [match mne s]] of
                               (pr:_) -> [pr]
                               []     -> []
          lexEsc _                     = []

          prefix c (t,s) = (c:t, s)

lexLitChar (c:s)    =  [([c],s)]
lexLitChar ""       =  []
