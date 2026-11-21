-- Sparrow: a small web stack. The root holds what every unit shares: the byte character Char and its strings.
--
-- Bytes are Str: what sockets carry, what digests and wire messages are made of, and whatever a client sent,
-- until it has been checked. Char has all 256 values a byte can hold, where Character has the 128 of ASCII.
-- Text is Str_UTF8, a type of its own, so bytes become text only through a conversion: use the checked ones in
-- Sparrow.Encoding. Parsers and decoders are total: bad input yields Valid = False, never an exception.

package Sparrow is

  type Char is (NUL,       SOH,       STX,       ETX,       EOT,       ENQ,       ACK,       BEL,
               BS,        HT,        LF,        VT,        FF,        CR,        SO,        SI,
               DLE,       DC1,       DC2,       DC3,       DC4,       NAK,       SYN,       ETB,
               CAN,       EM,        SUB,       ESC,       FS,        GS,        RS,        US,
               ' ',       '!',       '"',       '#',       '$',       '%',       '&',       ''',
               '(',       ')',       '*',       '+',       ',',       '-',       '.',       '/',
               '0',       '1',       '2',       '3',       '4',       '5',       '6',       '7',
               '8',       '9',       ':',       ';',       '<',       '=',       '>',       '?',
               '@',       'A',       'B',       'C',       'D',       'E',       'F',       'G',
               'H',       'I',       'J',       'K',       'L',       'M',       'N',       'O',
               'P',       'Q',       'R',       'S',       'T',       'U',       'V',       'W',
               'X',       'Y',       'Z',       '[',       '\',       ']',       '^',       '_',
               '`',       'a',       'b',       'c',       'd',       'e',       'f',       'g',
               'h',       'i',       'j',       'k',       'l',       'm',       'n',       'o',
               'p',       'q',       'r',       's',       't',       'u',       'v',       'w',
               'x',       'y',       'z',       '{',       '|',       '}',       '~',       DEL,
               Byte_128,  Byte_129,  Byte_130,  Byte_131,  Byte_132,  Byte_133,  Byte_134,  Byte_135,
               Byte_136,  Byte_137,  Byte_138,  Byte_139,  Byte_140,  Byte_141,  Byte_142,  Byte_143,
               Byte_144,  Byte_145,  Byte_146,  Byte_147,  Byte_148,  Byte_149,  Byte_150,  Byte_151,
               Byte_152,  Byte_153,  Byte_154,  Byte_155,  Byte_156,  Byte_157,  Byte_158,  Byte_159,
               Byte_160,  Byte_161,  Byte_162,  Byte_163,  Byte_164,  Byte_165,  Byte_166,  Byte_167,
               Byte_168,  Byte_169,  Byte_170,  Byte_171,  Byte_172,  Byte_173,  Byte_174,  Byte_175,
               Byte_176,  Byte_177,  Byte_178,  Byte_179,  Byte_180,  Byte_181,  Byte_182,  Byte_183,
               Byte_184,  Byte_185,  Byte_186,  Byte_187,  Byte_188,  Byte_189,  Byte_190,  Byte_191,
               Byte_192,  Byte_193,  Byte_194,  Byte_195,  Byte_196,  Byte_197,  Byte_198,  Byte_199,
               Byte_200,  Byte_201,  Byte_202,  Byte_203,  Byte_204,  Byte_205,  Byte_206,  Byte_207,
               Byte_208,  Byte_209,  Byte_210,  Byte_211,  Byte_212,  Byte_213,  Byte_214,  Byte_215,
               Byte_216,  Byte_217,  Byte_218,  Byte_219,  Byte_220,  Byte_221,  Byte_222,  Byte_223,
               Byte_224,  Byte_225,  Byte_226,  Byte_227,  Byte_228,  Byte_229,  Byte_230,  Byte_231,
               Byte_232,  Byte_233,  Byte_234,  Byte_235,  Byte_236,  Byte_237,  Byte_238,  Byte_239,
               Byte_240,  Byte_241,  Byte_242,  Byte_243,  Byte_244,  Byte_245,  Byte_246,  Byte_247,
               Byte_248,  Byte_249,  Byte_250,  Byte_251,  Byte_252,  Byte_253,  Byte_254,  Byte_255);
  for Char'Size use 8;

  type Long is range -2**63..2**63 - 1;

  -- The whole numbers nearest Item: below, above, and toward zero
  function Floor      (Item : Long_Float) return Long_Float;
  function Ceiling    (Item : Long_Float) return Long_Float;
  function Truncation (Item : Long_Float) return Long_Float;

  type Str      is array (Positive range <>) of Char;
  type Str_UTF8 is new Str;

  Version : constant Str := "0.1.0-dev";

end;
