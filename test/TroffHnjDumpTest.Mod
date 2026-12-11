MODULE TroffHnjDumpTest;
(* Tests of TroffHnj against the C: it loads each dictionary, and prints
   the levels Hyphenate gives each word of a list, as tools/hnjdump, the
   C oracle, prints them from upstream's hyphen.c (patched with the
   differences the user agreed to, tools/hnjdump.patch). Its expected
   output, TroffHnjDumpTest.expected, is hnjdump's, made on atla by
   tools/mkhnjdump, which runs it over the same dictionaries and lists,
   in the same order.

   The dictionaries are upstream's seven, each with its word list
   (test/hnj/<lang>.words, made by tools/mkhnjwords), and test/hnj's
   own: edge.dic, the reading's corners (long lines, several patterns
   on a line, comments, blanks, CR, NUL, a digit before a leading
   "."); empty.dic, no bytes at all; cset.dic, its first line alone;
   and nosuch.dic, which isn't there; each with edge.words.

   It runs in build/test, and reads the build tree's data
   (../lib/poroff) and test/hnj (../../test/hnj).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffInput, UnixErrors, H := TroffHnj, S := RoffStrings;

CONST
  Data = "../lib/poroff/doctools/hyphen/hyph_";
  Tests = "../../test/hnj/";
  EdgeWords = "../../test/hnj/edge.words";

(* As hnjdump name dict words *)
PROCEDURE Dump(name, dict, words: ARRAY OF CHAR);
  VAR d: H.Dict; r: RoffInput.Reader; err: UnixErrors.Error;
    line, hb: S.String; len: LONGINT;
BEGIN
  Out.String("dict "); Out.String(name); Out.Ln;
  d := H.Load(dict);
  IF d = NIL THEN Out.String("can't load"); Out.Ln; RETURN END;
  IF ~RoffInput.Open(words, r, err) THEN
    Out.String("no "); Out.String(words); Out.Ln; RETURN
  END;
  line := NIL;
  WHILE RoffInput.ReadLine(r, line, len) DO
    IF line[len - 1] = 0AX THEN DEC(len); line[len] := 0X END;
    NEW(hb, len + 1);
    H.Hyphenate(d, line^, len, hb^);
    Out.String(line^); Out.Char(" "); Out.String(hb^); Out.Ln
  END;
  RoffInput.Close(r)
END Dump;

PROCEDURE Lang(lang: ARRAY OF CHAR);
  VAR dict, words: S.String;
BEGIN
  dict := S.Concat3(Data, lang, ".dic");
  words := S.Concat3(Tests, lang, ".words");
  Dump(lang, dict^, words^)
END Lang;

PROCEDURE Edge(name: ARRAY OF CHAR);
  VAR dict: S.String;
BEGIN
  dict := S.Concat(Tests, name);
  Dump(name, dict^, EdgeWords)
END Edge;

BEGIN
  Lang("de_DE"); Lang("de_DE@traditional"); Lang("en_US"); Lang("fr_FR");
  Lang("it_IT"); Lang("la_VA"); Lang("nl_NL");
  Edge("edge.dic"); Edge("empty.dic"); Edge("cset.dic");
  Edge("nosuch.dic")
END TroffHnjDumpTest.
