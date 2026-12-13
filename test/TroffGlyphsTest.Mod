MODULE TroffGlyphsTest;
(* Tests of TroffGlyphs, characters by name, number and Unicode code
   (setch, setabs, postchar, un2tr, setuc0), and its requests,
   .fallback and .hidechar: \(xx, \[name], \C'name', \N'n', \U'x',
   PostScript glyph names in AFM fonts, the special fonts and the
   fallbacks searched for a character not on the current font, UTF-8
   input, the spaces and hyphens un2tr makes of their Unicode codes,
   groff's names under .nr .g 1 (\[uXXXX], \[charN]), the "missing
   glyph" and "no glyph available" warnings, \( in .tc's and .lc's
   arguments, c of a special character in .if, and hyphenation of
   words with letters above 7FH and .hcode of them: troff's ditroff, its
   messages and its exit status, compared byte for byte with the
   reference troff's.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-10), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's, apart from n0.tr's, hw.tr's,
   hw2.tr's, n2.tr's and neg.tr's, and the "no glyph" messages,
   which are poroff's, checked by hand:

   - n0.tr: the C reads fitab[f][-32] to fitab[f][-1] for \N'0' to
     \N'31' on an AFM font (t6.c:256, t10.c:735), and the reference
     crashes (decision 11). poroff takes them for characters not on
     the font, as wide as a space, put out as N0 and so on.
   - hw.tr: .hcode of letters to special characters, then .hw. The
     C's maplow takes tr2un of the code twice (n8.c:424-425), the
     second reading a-umlaut's Unicode code as a troff one, and the
     reference breaks none of the words, not even "prexlude", whose
     exception it was given. poroff takes tr2un once, as alph does
     (PLAN.md, Phase 7.5, chunk 5), and breaks "prexlude" alone, by
     its exception ("prex-lude"). hw0.tr, the same without .hw, is
     the reference's. hw2.tr is the same with .hcode of e acute to
     \[eacute]: the reference breaks the word by its digrams
     ("reorgani-zation"), poroff by the exception ("re-organization").
   - n2.tr and neg.tr: \N of a negative code. The C checks only the
     top, so \N'-1' is the device's extra name ("Chy"), \N'-2' its
     last, and lower codes other characters and then motions (after
     \N'-300', "V-8376607"). poroff gives an error and sets nothing,
     as groff does (the user's choice #3b, PLAN.md, Phase 7.7, chunk
     1); the rest of each is the reference's.
   - The reference prints "no glyph available for %U" with the %U as
     it is (PLAN.md, "Upstream bugs"); poroff prints the code, as
     U+263A (the user's choice #1b).
   - a.tr, b.tr and g1.tr: \[uXXXX] and \[charNNN]. The C reads them
     only under .nr .g 1, \[uXXXX] with four hex digits and
     \[charNNN] only to 127; otherwise they are missing glyphs, set
     as nothing. poroff reads them always, with four to six hex
     digits, and \[charNNN] to 255 as the Latin-1 character, as groff
     does (the user's choice #2b, PLAN.md, Phase 9.1, chunk 5), so
     that a.tr's first \[u00E9], \[char65] and \[char200] are é, A
     and È, the \[char200]s under .nr .g 1 are È, and \[u263A],
     \[u1F600] and \[char128] are "no glyph available" for their
     codes, as \U's are. The other messages are the reference's.

   "%C3%A9" and the like are UTF-8 bytes, "%2A" an asterisk next to a
   parenthesis, "%25" a percent sign:

     a.tr:
     .ww
     \(em\(hy\[em]\C|em|\(lq\(rq x\[lq]
     \N|65|\N|300|\N|5000| \(zz \[zzz] \Cxzzx
     \[u00E9] \[char65] \[char200] %C3%A9 %C3%BC \U|e9| \U|263A| %E2%98%BA \[uni263A] \[aq] \(aq
     \[em
     .br
     .do xflag 3
     .nr .g 1
     \[u00E9] \[char65] \[char200] \[uni00E9] \[eacute] \(%2Aa \[*a]
     b.tr:
     .do xflag 3
     .warn +char +input +delim
     \[u263A] x \U|263A| %E2%98%BA \[uni263A] \(zz \[zzz] \Cxzzx \[em
     .br
     .do xflag 3
     .nr .g 1
     \[u263A] \[char200] \[uni00E9] \[eacute] \U|1F600|
     n0.tr:
     .nf
     a\N'0'b\N'1'c\N'31'd\N'32'e
     .ft S
     a\N'0'b
     n1.tr:
     .do xflag 3
     .warn +char +delim
     .nf
     \(em\(hy\(bu\(sq\(ru\(rg\(co\(de\(fm\(ct\(dg\(dd\(sc\(%2A*\(pl\(mi\(eq
     \(%2Aa\(%2Ab\(%2Ag\(%2AD\(%2AW\(<=\(>=\(!=\(sr\(if\(->\(<-\(lh\(rh\(br\(ul
     \[Aacute]\[ydieresis]\[florin]\[section]\[endash]\[bullet]\[em]\[alpha]
     \C'em'\C|Aacute|\Cxbulletx \C'zz' \(zz\[zzz]
     \(lq x\(rq \[lq] y \[rq] \C'lq'
     \f2\(em\[Aacute]\(%2Aa\f3\(em\[Aacute]\(%2Aa\f5\(em\[Aacute]\fP\fP\fP
     \s14\(em\[Aacute]\(%2Aa\s0
     .ft CW
     \(hy\(em\[Aacute]\(%2Aa\(bu
     .ft
     \(e
     \(
     \[em
     \[
     \C'em
     \C
     \[\(em]
     .do xflag 0
     \[em] old
     .do xflag 3
     \[aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa]
     .tm \(em\[Aacute]
     .ds S \(em\[Aacute]x
     \*S
     .tm w=\w'\(em' \w'\[Aacute]' \w'\(%2Aa' \w'\(zz'
     n2.tr:
     .do xflag 3
     .warn +char +delim +number
     .nf
     \N'65'\N'97'\N'32'\N'126'\N'200'\N'300'\N'1000'\N'5000'
     \N'-1' \N'abc' \N'65 \N|66|\N
     \f(CW\N'65'\N'200'\fP \fS\N'97'\N'100'\fP
     .tm \N'65'
     .tm w=\w'\N'65''
     u1.tr:
     .do xflag 3
     .warn +char +input
     .nf
     %C3%A0%C3%A9%C3%AE%C3%B5%C3%BC%C3%BF%C3%B1%C3%A7%C3%9F %C3%80%C3%89%C3%8E%C3%95%C3%9C%C5%B8%C3%91%C3%87 %C2%A1%C2%BF%C2%AB%C2%BB%C2%B0%C2%B1%C3%97%C3%B7%C2%BC%C2%BD%C2%BE%C2%B5%C2%B6%C2%A7
     %CE%B1%CE%B2%CE%B3%CE%B4%CE%A9%CE%A3%CF%80 %E2%88%91%E2%88%9A%E2%88%9E%E2%89%A4%E2%89%A5%E2%89%A0%E2%88%88%E2%88%80%E2%88%83%E2%88%82%E2%88%87 %E2%86%92%E2%86%90%E2%86%91%E2%86%93%E2%87%92 %E2%84%A2%C2%A9%C2%AE %E2%80%93%E2%80%94%E2%80%9C%E2%80%9D%E2%80%98%E2%80%99%E2%80%9E%E2%80%A2%E2%80%A6%E2%82%AC %E2%80%B0 %E2%80%B2%E2%80%B3 %EF%AC%81%EF%AC%82
     a%E2%80%82b%E2%80%83c%E2%80%84d%E2%80%85e%E2%80%86f%E2%80%87g%E2%80%88h%E2%80%89i%E2%80%8Aj%C2%A0k l m n
     a b c d e f g h i j k l m
     a%C2%ADb%E2%80%90c%E2%80%A7d%E2%81%A0e
     \U'1'x\U'7'x\U'1F'x\U'7F'x\U'41'\U'27'\U'60'\U'2D'\U'E9'\U'1F600'\U'4E00'x
     %E4%B8%AD%E6%96%87 %F0%9F%98%80 %C7%85 %D0%80
     .tm %C3%A9\U'E9'
     .tm w=\w'%C3%A9' \w'%E2%88%91' \w'%E4%B8%AD'
     .ft I
     %C3%A0%C3%A9%C3%AE%C3%B5 %CE%B1%CE%B2 %E2%88%91%E2%88%9A
     .ft CW
     %C3%A0%C3%A9%C3%AE%C3%B5 %CE%B1%CE%B2 %E2%88%91%E2%88%9A
     .ft
     u2.tr:
     .do xflag 3
     .ll 0.6i
     r%C3%A9organization
     .br
     %C3%9Cnderstanding
     .br
     na%C3%AFvet%C3%A9 accommodating
     .br
     .hcode %C3%9Cu
     %C3%9Cnderstanding
     .br
     f1.tr:
     .do xflag 3
     .warn +char
     .nf
     .ft CW
     \(%2Aa\[Aacute]\(bu x
     .fallback CW I
     \(%2Aa\[Aacute]\(bu x
     .fallback CW ZZ I
     .fallback 5 3 2
     \(%2Aa\[Aacute]\(bu x
     .fallback
     .fallback CW
     \(%2Aa\[Aacute]\(bu x
     .fallback ZZ R
     .fallback 99 R
     .fallback R CW
     .ft R
     \(%2Aa\(em x
     .hidechar S \(%2Aa
     .ft R
     \(%2Aa\(em x
     h1.tr:
     .do xflag 3
     .warn +char
     .nf
     e\(em\[Aacute]%C3%A9\N'65'\(%2Aa x
     .hidechar R e \(em \[Aacute] %C3%A9 \N'65' \(%2Aa
     e\(em\[Aacute]%C3%A9\N'65'\(%2Aa x
     .hidechar
     .hidechar ZZ a
     .hidechar I
     .hidechar 3 b
     \f3abc\fP
     .fallback R I
     .hidechar R x
     xyz
     .ft CW
     .hidechar CW \(hy
     a\(hyb
     g1.tr:
     .do xflag 3
     .warn +char
     .nr .g 1
     .nf
     \[u00E9]\[u00e9]\[u0041]\[u263A]\[u1F600]\[u12]\[uFFFF] x
     \[char65]\[char97]\[char127]\[char128]\[char0]\[char32]\[charx] x
     \[uni00E9] \[eacute] \[e aa] \[em] \(em \[lq]\[rq]
     \N'65'\N'200' \U'E9'
     c1.tr:
     .do xflag 3
     .nf
     .ta 1i 2i
     .tc \(em
     a%09b%09c
     .tc \(ru
     a%09b%09c
     .lc \(bu
     a\a%09b
     .tc
     .lc
     .if c\(em yes em
     .if !c\(zz no zz
     .if c\[Aacute] yes Aacute
     .if c\N'65' yes N65
     .if c%C3%A9 yes eacute
     .ie c\(%2Aa yes alpha
     .el no alpha
     hw0.tr:
     .do xflag 3
     .ll 0.3i
     .hcode x\[adieresis] y\[odieresis] z\[udieresis]
     prexlude
     .br
     prezlude
     .br
     preylude
     .br
     hw.tr:
     .do xflag 3
     .ll 0.3i
     .hcode x\[adieresis] y\[odieresis] z\[udieresis]
     .hw prex-lude
     prexlude
     .br
     prezlude
     .br
     preylude
     .br
     hw2.tr:
     .do xflag 3
     .ll 0.6i
     .hcode %C3%A9\[eacute]
     .hw r%C3%A9-organization
     r%C3%A9organization
     .br
     neg.tr:
     .nf
     A\N'-1'B\N'-2'C\N'-300'D\N'65'E *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs;

CONST
  Scenarios = 15;
  Max = 8192;  (* a document's bytes *)
  FontDir = "../lib/poroff/doctools/font";  (* from build/test *)

VAR
  buf: ARRAY Max OF CHAR;  (* the document being made *)
  len: INTEGER;

PROCEDURE Begin;
BEGIN
  len := 0
END Begin;

(* Adds a line to the document: %XX a byte *)
PROCEDURE Add(s: ARRAY OF CHAR);
VAR k: INTEGER;

  PROCEDURE Hex(c: CHAR): INTEGER;
  BEGIN
    IF c <= "9" THEN RETURN ORD(c) - ORD("0") END;
    RETURN ORD(c) - ORD("A") + 10
  END Hex;

BEGIN
  k := 0;
  WHILE s[k] # 0X DO
    IF s[k] = "%" THEN
      buf[len] := CHR(Hex(s[k + 1]) * 16 + Hex(s[k + 2])); INC(k, 2);
      INC(len)
    ELSE buf[len] := s[k]; INC(len)
    END;
    INC(k)
  END;
  buf[len] := 0AX; INC(len)
END Add;

(* Adds s with no newline after it *)
PROCEDURE Add0(s: ARRAY OF CHAR);
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE s[k] # 0X DO buf[len] := s[k]; INC(len); INC(k) END
END Add0;

PROCEDURE Save(name: ARRAY OF CHAR);
VAR fd, done: LONGINT; err: UnixErrors.Error; ok: BOOLEAN;
BEGIN
  ok := UnixFiles.OpenWrite(name, {UnixFiles.create, UnixFiles.truncate},
    1A4H, fd, err);
  ASSERT(ok);
  ok := UnixFiles.Write(fd, buf, 0, len, done, err);
  ASSERT(ok & (done = len));
  UnixFiles.Close(fd)
END Save;

PROCEDURE Remove(name: ARRAY OF CHAR);
VAR err: UnixErrors.Error;
BEGIN
  IF ~UnixFiles.Remove(name, err) THEN
    RoffOut.String(err.text); RoffOut.Ln
  END
END Remove;

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("a.tr", s)
  | 2: COPY("b.tr", s)
  | 3: COPY("n0.tr", s)
  | 4: COPY("n1.tr", s)
  | 5: COPY("n2.tr", s)
  | 6: COPY("u1.tr", s)
  | 7: COPY("u2.tr", s)
  | 8: COPY("f1.tr", s)
  | 9: COPY("h1.tr", s)
  | 10: COPY("g1.tr", s)
  | 11: COPY("c1.tr", s)
  | 12: COPY("hw0.tr", s)
  | 13: COPY("hw.tr", s)
  | 14: COPY("hw2.tr", s)
  | 15: COPY("neg.tr", s)
  END
END File;

(* A child: troff over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  I.Init("ps");
  TroffTypeset.Init;
  IF ~W.Init(RoffStrings.New(FontDir), "ps") THEN RoffDiag.Exit(1) END;
  O.Init; Dt.Init; L.Init; Fi.Init; Tb.Init; Hy.Init; Pg.Init; G.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents, written to the working directory *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".ww");
  Add("\(em\(hy\[em]\C|em|\(lq\(rq x\[lq]");
  Add("\N|65|\N|300|\N|5000| \(zz \[zzz] \Cxzzx");
  Add("\[u00E9] \[char65] \[char200] %C3%A9 %C3%BC \U|e9| \U|263A| %E2%98%BA \[uni263A] \[aq] \(aq");
  Add("\[em");
  Add(".br");
  Add(".do xflag 3");
  Add(".nr .g 1");
  Add("\[u00E9] \[char65] \[char200] \[uni00E9] \[eacute] \(*a \[*a]");
  Save("a.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char +input +delim");
  Add("\[u263A] x \U|263A| %E2%98%BA \[uni263A] \(zz \[zzz] \Cxzzx \[em");
  Add(".br");
  Add(".do xflag 3");
  Add(".nr .g 1");
  Add("\[u263A] \[char200] \[uni00E9] \[eacute] \U|1F600|");
  Save("b.tr");
  Begin;
  Add(".nf");
  Add("a\N'0'b\N'1'c\N'31'd\N'32'e");
  Add(".ft S");
  Add("a\N'0'b");
  Save("n0.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char +delim");
  Add(".nf");
  Add("\(em\(hy\(bu\(sq\(ru\(rg\(co\(de\(fm\(ct\(dg\(dd\(sc\(**\(pl\(mi\(eq");
  Add("\(*a\(*b\(*g\(*D\(*W\(<=\(>=\(!=\(sr\(if\(->\(<-\(lh\(rh\(br\(ul");
  Add("\[Aacute]\[ydieresis]\[florin]\[section]\[endash]\[bullet]\[em]\[alpha]");
  Add("\C'em'\C|Aacute|\Cxbulletx \C'zz' \(zz\[zzz]");
  Add("\(lq x\(rq \[lq] y \[rq] \C'lq'");
  Add("\f2\(em\[Aacute]\(*a\f3\(em\[Aacute]\(*a\f5\(em\[Aacute]\fP\fP\fP");
  Add("\s14\(em\[Aacute]\(*a\s0");
  Add(".ft CW");
  Add("\(hy\(em\[Aacute]\(*a\(bu");
  Add(".ft");
  Add("\(e");
  Add("\(");
  Add("\[em");
  Add("\[");
  Add("\C'em");
  Add("\C");
  Add("\[\(em]");
  Add(".do xflag 0");
  Add("\[em] old");
  Add(".do xflag 3");
  Add("\[aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa]");
  Add(".tm \(em\[Aacute]");
  Add(".ds S \(em\[Aacute]x");
  Add("\*S");
  Add(".tm w=\w'\(em' \w'\[Aacute]' \w'\(*a' \w'\(zz'");
  Save("n1.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char +delim +number");
  Add(".nf");
  Add("\N'65'\N'97'\N'32'\N'126'\N'200'\N'300'\N'1000'\N'5000'");
  Add("\N'-1' \N'abc' \N'65 \N|66|\N");
  Add("\f(CW\N'65'\N'200'\fP \fS\N'97'\N'100'\fP");
  Add(".tm \N'65'");
  Add(".tm w=\w'\N'65''");
  Save("n2.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char +input");
  Add(".nf");
  Add("%C3%A0%C3%A9%C3%AE%C3%B5%C3%BC%C3%BF%C3%B1%C3%A7%C3%9F %C3%80%C3%89%C3%8E%C3%95%C3%9C%C5%B8%C3%91%C3%87 %C2%A1%C2%BF%C2%AB%C2%BB%C2%B0%C2%B1%C3%97%C3%B7%C2%BC%C2%BD%C2%BE%C2%B5%C2%B6%C2%A7");
  Add("%CE%B1%CE%B2%CE%B3%CE%B4%CE%A9%CE%A3%CF%80 %E2%88%91%E2%88%9A%E2%88%9E%E2%89%A4%E2%89%A5%E2%89%A0%E2%88%88%E2%88%80%E2%88%83%E2%88%82%E2%88%87 %E2%86%92%E2%86%90%E2%86%91%E2%86%93%E2%87%92 %E2%84%A2%C2%A9%C2%AE %E2%80%93%E2%80%94%E2%80%9C%E2%80%9D%E2%80%98%E2%80%99%E2%80%9E%E2%80%A2%E2%80%A6%E2%82%AC %E2%80%B0 %E2%80%B2%E2%80%B3 %EF%AC%81%EF%AC%82");
  Add("a%E2%80%82b%E2%80%83c%E2%80%84d%E2%80%85e%E2%80%86f%E2%80%87g%E2%80%88h%E2%80%89i%E2%80%8Aj%C2%A0k l m n");
  Add("a b c d e f g h i j k l m");
  Add("a%C2%ADb%E2%80%90c%E2%80%A7d%E2%81%A0e");
  Add("\U'1'x\U'7'x\U'1F'x\U'7F'x\U'41'\U'27'\U'60'\U'2D'\U'E9'\U'1F600'\U'4E00'x");
  Add("%E4%B8%AD%E6%96%87 %F0%9F%98%80 %C7%85 %D0%80");
  Add(".tm %C3%A9\U'E9'");
  Add(".tm w=\w'%C3%A9' \w'%E2%88%91' \w'%E4%B8%AD'");
  Add(".ft I");
  Add("%C3%A0%C3%A9%C3%AE%C3%B5 %CE%B1%CE%B2 %E2%88%91%E2%88%9A");
  Add(".ft CW");
  Add("%C3%A0%C3%A9%C3%AE%C3%B5 %CE%B1%CE%B2 %E2%88%91%E2%88%9A");
  Add(".ft");
  Save("u1.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 0.6i");
  Add("r%C3%A9organization");
  Add(".br");
  Add("%C3%9Cnderstanding");
  Add(".br");
  Add("na%C3%AFvet%C3%A9 accommodating");
  Add(".br");
  Add(".hcode %C3%9Cu");
  Add("%C3%9Cnderstanding");
  Add(".br");
  Save("u2.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char");
  Add(".nf");
  Add(".ft CW");
  Add("\(*a\[Aacute]\(bu x");
  Add(".fallback CW I");
  Add("\(*a\[Aacute]\(bu x");
  Add(".fallback CW ZZ I");
  Add(".fallback 5 3 2");
  Add("\(*a\[Aacute]\(bu x");
  Add(".fallback");
  Add(".fallback CW");
  Add("\(*a\[Aacute]\(bu x");
  Add(".fallback ZZ R");
  Add(".fallback 99 R");
  Add(".fallback R CW");
  Add(".ft R");
  Add("\(*a\(em x");
  Add(".hidechar S \(*a");
  Add(".ft R");
  Add("\(*a\(em x");
  Save("f1.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char");
  Add(".nf");
  Add("e\(em\[Aacute]%C3%A9\N'65'\(*a x");
  Add(".hidechar R e \(em \[Aacute] %C3%A9 \N'65' \(*a");
  Add("e\(em\[Aacute]%C3%A9\N'65'\(*a x");
  Add(".hidechar");
  Add(".hidechar ZZ a");
  Add(".hidechar I");
  Add(".hidechar 3 b");
  Add("\f3abc\fP");
  Add(".fallback R I");
  Add(".hidechar R x");
  Add("xyz");
  Add(".ft CW");
  Add(".hidechar CW \(hy");
  Add("a\(hyb");
  Save("h1.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char");
  Add(".nr .g 1");
  Add(".nf");
  Add("\[u00E9]\[u00e9]\[u0041]\[u263A]\[u1F600]\[u12]\[uFFFF] x");
  Add("\[char65]\[char97]\[char127]\[char128]\[char0]\[char32]\[charx] x");
  Add("\[uni00E9] \[eacute] \[e aa] \[em] \(em \[lq]\[rq]");
  Add("\N'65'\N'200' \U'E9'");
  Save("g1.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nf");
  Add(".ta 1i 2i");
  Add(".tc \(em");
  Add("a%09b%09c");
  Add(".tc \(ru");
  Add("a%09b%09c");
  Add(".lc \(bu");
  Add("a\a%09b");
  Add(".tc");
  Add(".lc");
  Add(".if c\(em yes em");
  Add(".if !c\(zz no zz");
  Add(".if c\[Aacute] yes Aacute");
  Add(".if c\N'65' yes N65");
  Add(".if c%C3%A9 yes eacute");
  Add(".ie c\(*a yes alpha");
  Add(".el no alpha");
  Save("c1.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 0.3i");
  Add(".hcode x\[adieresis] y\[odieresis] z\[udieresis]");
  Add("prexlude");
  Add(".br");
  Add("prezlude");
  Add(".br");
  Add("preylude");
  Add(".br");
  Save("hw0.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 0.3i");
  Add(".hcode x\[adieresis] y\[odieresis] z\[udieresis]");
  Add(".hw prex-lude");
  Add("prexlude");
  Add(".br");
  Add("prezlude");
  Add(".br");
  Add("preylude");
  Add(".br");
  Save("hw.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 0.6i");
  Add(".hcode %C3%A9\[eacute]");
  Add(".hw r%C3%A9-organization");
  Add("r%C3%A9organization");
  Add(".br");
  Save("hw2.tr");
  Begin;
  Add(".nf");
  Add("A\N'-1'B\N'-2'C\N'-300'D\N'65'E");
  Save("neg.tr");
END Documents;

PROCEDURE Parent;
VAR k: INTEGER; s: ARRAY 16 OF CHAR; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  Documents;
  self := RoffArgs.Get(0);
  FOR k := 1 TO Scenarios DO
    File(k, s);
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    UnixProcesses.SetInput(cmd, UnixProcesses.null);
    RoffOut.String(s); RoffOut.Ln; RoffOut.Flush;
    IF UnixProcesses.Start(cmd, p, err) THEN
      IF UnixProcesses.Wait(p, err) THEN
        IF p.exited THEN RoffOut.String("status ")
        ELSE RoffOut.String("signal ")
        END;
        RoffOut.Int(p.status)
      ELSE RoffOut.String(err.text)
      END
    ELSE RoffOut.String(err.text)
    END;
    RoffOut.Ln
  END;
  FOR k := 1 TO Scenarios DO File(k, s); Remove(s) END;
  RoffOut.Flush
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("troff");
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffGlyphsTest.
